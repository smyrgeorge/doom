;;; $DOOMDIR/config/telegram/bot-http.el -*- lexical-binding: t; -*-
;; The bot's calls to Telegram's Bot API (config/telegram.el, THE BOT): curl,
;; asynchronous, never waited for. Loaded from config/telegram.el.
;;
;; A call's URL holds the bot's token (https://api.telegram.org/botTOKEN/
;; METHOD), and a command line's arguments are visible to every program
;; (ps): curl reads its whole configuration from its stdin (-K -), the URL
;; and the request's body in it, nothing on its command line. Its answer
;; (JSON) parsed to a plist for the caller; no answer (the network down,
;; curl failing): nil. The token never in anything said (`+my/telegram-bot-
;; redact').
;;
;; Every call goes through `+my/telegram-bot-http-function' (METHOD PARAMS
;; CALLBACK): the tests' stand-in Telegram answers there.

(defvar +my/telegram-bot-curl-program "curl"
  "The curl run for the bot's calls (the tests use a stand-in).")

(defvar +my/telegram-bot--token nil
  "The bot's token, read from the keyring once, held in memory only.")

(defvar +my/telegram-bot-http-function #'+my/telegram-bot--curl
  "How the bot calls the Bot API: a function of (METHOD PARAMS CALLBACK),
calling CALLBACK later with Telegram's answer (a plist: :ok, :result,
:error_code, :description, :parameters), or nil when none came.")

(defun +my/telegram-bot-redact (text)
  "TEXT without the bot's token: [redacted] in its place."
  (if (and (stringp text) +my/telegram-bot--token (not (string-empty-p +my/telegram-bot--token)))
      (string-replace +my/telegram-bot--token "[redacted]" text)
    text))

(defun +my/telegram-bot--curl-quote (value)
  "VALUE as curl's configuration quotes it: in double quotes, its \\, \",
newlines, returns and tabs escaped."
  (concat "\""
          (replace-regexp-in-string
           "[\\\\\"\n\r\t]"
           (lambda (char)
             (pcase char ("\\" "\\\\") ("\"" "\\\"") ("\n" "\\n") ("\r" "\\r") ("\t" "\\t")))
           value t t)
          "\""))

(defun +my/telegram-bot--json-value (value)
  "VALUE as `json-serialize' takes it: lists of objects or rows (a button
keyboard's) as arrays, nil as false."
  (cond ((null value) :false)
        ((eq value t) t)
        ((and (consp value) (keywordp (car value)))
         (cl-loop for (key val) on value by #'cddr
                  append (list key (+my/telegram-bot--json-value val))))
        ((consp value) (vconcat (mapcar #'+my/telegram-bot--json-value value)))
        ((vectorp value) (vconcat (mapcar #'+my/telegram-bot--json-value value)))
        (t value)))

(defun +my/telegram-bot--files (params)
  "PARAMS' files: (KEY . PATH) for each value (:file PATH)."
  (cl-loop for (key val) on params by #'cddr
           when (and (consp val) (eq (car val) :file))
           collect (cons key (cadr val))))

(defun +my/telegram-bot--curl-config (method params timeout)
  "curl's configuration for METHOD with PARAMS: its URL, its body (JSON;
multipart when a value is a file, (:file PATH)), at most TIMEOUT seconds."
  (let ((files (+my/telegram-bot--files params)))
    (concat
     (format "url = %s\n" (+my/telegram-bot--curl-quote
                           (format "https://api.telegram.org/bot%s/%s" +my/telegram-bot--token method)))
     "silent\nshow-error\n"
     (format "max-time = %d\n" timeout)
     (if files
         (cl-loop for (key val) on params by #'cddr
                  concat (let ((name (substring (symbol-name key) 1)))
                           (if (and (consp val) (eq (car val) :file))
                               (format "form = %s\n" (+my/telegram-bot--curl-quote
                                                      (format "%s=@%s" name (expand-file-name (cadr val)))))
                             (format "form-string = %s\n"
                                     (+my/telegram-bot--curl-quote
                                      (format "%s=%s" name (if (stringp val) val
                                                             (json-serialize (+my/telegram-bot--json-value val)))))))))
       (concat "header = \"Content-Type: application/json\"\n"
               (format "data-binary = %s\n"
                       (+my/telegram-bot--curl-quote
                        (if params (json-serialize (+my/telegram-bot--json-value params)) "{}"))))))))

(defun +my/telegram-bot--parse (text)
  "Telegram's answer TEXT (JSON) as a plist (true t, false and null nil);
nil if it isn't JSON."
  (ignore-errors
    (json-parse-string text :object-type 'plist :array-type 'list :null-object nil :false-object nil)))

(defun +my/telegram-bot--curl (method params callback)
  "Call METHOD with PARAMS through curl (see above); CALLBACK gets the answer
\(a plist), or nil when none came. getUpdates waits up to its :timeout."
  (let* ((timeout (+ 10 (or (plist-get params :timeout) 20)))
         (buffer (generate-new-buffer " *telegram-bot-call*"))
         (process (make-process
                   :name "telegram-bot-call" :buffer buffer
                   :command (list +my/telegram-bot-curl-program "-K" "-")
                   :connection-type 'pipe :noquery t
                   :coding '(utf-8 . utf-8)
                   :stderr (get-buffer-create " *telegram-bot-curl-errors*")
                   :sentinel (lambda (process _event)
                               (unless (process-live-p process)
                                 (let ((answer (and (eq (process-status process) 'exit)
                                                    (with-current-buffer (process-buffer process)
                                                      (+my/telegram-bot--parse (buffer-string))))))
                                   (kill-buffer (process-buffer process))
                                   (funcall callback answer)))))))
    (process-send-string process (+my/telegram-bot--curl-config method params timeout))
    (process-send-eof process)
    process))

(defun +my/telegram-bot-call (method params &optional callback)
  "Call the Bot API's METHOD with PARAMS (a plist; a file's value (:file
PATH)); CALLBACK, if any, gets the answer (a plist, or nil)."
  (funcall +my/telegram-bot-http-function method params (or callback #'ignore)))

;; DOWNLOADING
;; A file Telegram keeps (a voice note you sent): getFile gives its path,
;; then its URL (https://api.telegram.org/file/botTOKEN/PATH) holds the
;; token too: curl reads it from its stdin, as a call's; it writes the file.

(defvar +my/telegram-bot-download-function #'+my/telegram-bot--curl-download
  "How the bot downloads a file Telegram keeps: a function of (PATH DEST
CALLBACK), PATH getFile's, CALLBACK called with nil once DEST has it, else
with why not (the tests use a stand-in).")

(defconst +my/telegram-bot-download-limit (* 20 1024 1024)
  "The biggest file a bot may download, in bytes (Telegram's limit).")

(defun +my/telegram-bot--curl-download (path dest callback)
  "Download Telegram's file PATH to DEST through curl, its configuration on
its stdin; CALLBACK gets nil once done, else why not."
  (let* ((errors (generate-new-buffer " *telegram-bot-download-errors*"))
         ;; Its errors through a pipe of their own, nothing added to them
         ;; (the default sentinel's "Process ... finished").
         (pipe (make-pipe-process :name "telegram-bot-download errors" :buffer errors
                                  :sentinel #'ignore :noquery t :coding 'utf-8))
         (process (make-process
                   :name "telegram-bot-download" :buffer nil
                   :command (list +my/telegram-bot-curl-program "-K" "-")
                   :connection-type 'pipe :noquery t
                   :coding '(utf-8 . utf-8)
                   :stderr pipe
                   :sentinel (lambda (process _event)
                               (unless (process-live-p process)
                                 ;; All of its errors read, then the pipe gone
                                 ;; before its buffer.
                                 (let ((until (+ (float-time) 2)))
                                   (while (and (process-live-p pipe) (< (float-time) until))
                                     (accept-process-output pipe 0.05)))
                                 (delete-process pipe)
                                 (let ((why (unless (and (eq (process-status process) 'exit)
                                                         (= (process-exit-status process) 0)
                                                         (file-exists-p dest))
                                              (let ((said (string-trim (with-current-buffer errors (buffer-string)))))
                                                (+my/telegram-bot-redact (if (string-empty-p said) "curl failed" said))))))
                                   (kill-buffer errors)
                                   (funcall callback why)))))))
    (process-send-string
     process
     (concat (format "url = %s\n" (+my/telegram-bot--curl-quote
                                   (format "https://api.telegram.org/file/bot%s/%s" +my/telegram-bot--token path)))
             "silent\nshow-error\nfail\nmax-time = 120\n"
             (format "output = %s\n" (+my/telegram-bot--curl-quote (expand-file-name dest)))))
    (process-send-eof process)
    process))

(defun +my/telegram-bot-download (file-id dest callback)
  "Download the file Telegram keeps as FILE-ID to DEST; CALLBACK gets nil
once done, else why not (too big for a bot, gone, the network)."
  (+my/telegram-bot-call
   "getFile" (list :file_id file-id)
   (lambda (answer)
     (let ((file (plist-get answer :result)))
       (cond ((not (plist-get file :file_path))
              (funcall callback (or (plist-get answer :description) "Telegram didn't give the file")))
             ((> (or (plist-get file :file_size) 0) +my/telegram-bot-download-limit)
              (funcall callback "too big for a bot to download (20 MB at most)"))
             (t (funcall +my/telegram-bot-download-function (plist-get file :file_path) dest callback)))))))
