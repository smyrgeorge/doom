;;; $DOOMDIR/config/telegram/agent.el -*- lexical-binding: t; -*-
;; cmd/telegram, answered here (config/telegram.el, FOR YOUR AGENTS).
;; Loaded from config/telegram.el.
;;
;; cmd/telegram writes a folder: request (its lines: the operation, its
;; folder, --file, --photo, --multiple, --timeout, the agent's session),
;; text (the message or the
;; question), options (one a line), and asks Emacs (emacsclient --eval
;; "(+my/telegram-agent-request DIR)", nothing quoted but the folder). Emacs
;; answers at once (presence), once Telegram has the message (send), or
;; once you answered (ask): out (what it prints), err (why not), then status
;; (last: cmd/telegram waits for it).
;; The bot's token never leaves Emacs. Sessions are told about it while the
;; bot is set up. From a session: its label on top (config/telegram/
;; sessions.el), your reply to it its next prompt; from a crew's agent, its
;; crew linked to a group (config/telegram/groups.el): in its topic there,
;; your reply to it as yours there; from a script: its project's name.

(defvar +my/telegram--agent-sent nil
  "When cmd/telegram sent its last messages (`float-time'), the latest first.")

(defun +my/telegram--agent-read (file)
  (when (file-readable-p file)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents file))
      (buffer-string))))

(defun +my/telegram--agent-done (dir status &optional out err)
  "The request in DIR answered: OUT, ERR (the token redacted), then STATUS
\(last: cmd/telegram waits for it). Its folder gone (cmd/telegram stopped
waiting): nothing."
  (when (file-directory-p dir)
    (let ((coding-system-for-write 'utf-8))
      (write-region (or out "") nil (expand-file-name "out" dir) nil 'silent)
      (write-region (+my/telegram-bot-redact (or err "")) nil (expand-file-name "err" dir) nil 'silent)
      (write-region (number-to-string status) nil (expand-file-name "status.tmp" dir) nil 'silent))
    (rename-file (expand-file-name "status.tmp" dir) (expand-file-name "status" dir) t)))

(defun +my/telegram--agent-file-allowed-p (file cwd)
  "Non-nil if FILE (from cmd/telegram run in CWD) may be sent: a file of
its project's folder (its git root, else CWD) or of the temp folder."
  (let ((file (file-truename (expand-file-name file cwd)))
        (roots (list (file-truename (or (locate-dominating-file cwd ".git") cwd))
                     (file-truename temporary-file-directory)
                     (file-truename (or (getenv "TMPDIR") "/tmp/"))
                     "/tmp/" "/private/tmp/")))
    (and (file-regular-p file)
         (seq-some (lambda (root) (file-in-directory-p file root)) roots)
         file)))

(defun +my/telegram--agent-session (name)
  "The session cmd/telegram was run from: the one Agent UI names NAME (its
AGENT_UI_SESSION), or nil. Never guessed (by folder): a reply would go to
another agent."
  (and (stringp name) (not (string-empty-p name))
       (seq-find (lambda (buffer)
                   (and (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'agent-shell-mode)
                        (local-variable-p 'agent-ui-session buffer)
                        (equal (buffer-local-value 'agent-ui-session buffer) name)))
                 (buffer-list))))

(defun +my/telegram--agent-from (session cwd)
  "Who a cmd/telegram message says it's from: SESSION's label (its buffer,
`:session'), else CWD's project as a script's (`:label')."
  (if session
      (list :session session)
    (list :label (format "%s (a script)" (+my/telegram-project-name cwd)))))

(defun +my/telegram--agent-where (session cwd then)
  "Where cmd/telegram's message goes, to THEN as (FROM ABOUT): FROM
`+my/telegram-bot-send''s arguments saying where and from whom, ABOUT what
a reply to it is about. A crew's agent's SESSION, its crew linked: its
topic there (its agent); another SESSION: its own; else a script of CWD's
project."
  (let ((agent (and session (featurep 'agent-workspace-core) (fboundp '+my/telegram-crew--agent-of)
                    (+my/telegram-crew--agent-of session))))
    (if agent
        (+my/telegram--crew-where agent (lambda (where) (funcall then where (list :agent agent))))
      (funcall then (+my/telegram--agent-from session cwd) (and session (list :session session))))))

(defun +my/telegram--agent-refusal (op)
  "Why cmd/telegram's OP isn't done now, or nil."
  (cond ((not (+my/telegram-bot-paired-p))
         "The user's Telegram bot isn't set up (M-x +my/telegram-bot-setup)")
        ((and (fboundp '+my/presence) (eq (+my/presence) 'quiet) (memq op '(send ask)))
         (format "The user is quiet until %s: nothing reaches them till then"
                 (format-time-string "%H:%M" (plist-get (+my/presence-info) :until))))
        ((and (eq op 'ask) (fboundp '+my/presence) (eq (+my/presence) 'here))
         "The user is at Emacs: ask them the usual way (AskUserQuestion, or a question on your canvas)")
        ((and (memq op '(send ask))
              (>= (length (seq-filter (lambda (time) (> time (- (float-time) 60))) +my/telegram--agent-sent))
                  +my/telegram-agent-rate))
         (format "Too many messages: at most %d a minute" +my/telegram-agent-rate))))

(defun +my/telegram-agent-request (dir)
  "cmd/telegram's request in DIR (see above): answered, or waiting for the
user's answer. Returns at once."
  (condition-case err
      (pcase-let* ((`(,op ,cwd ,file ,photo ,multiple ,timeout ,session)
                    (split-string (or (+my/telegram--agent-read (expand-file-name "request" dir)) "") "\n"))
                   (op (intern op))
                   (text (or (+my/telegram--agent-read (expand-file-name "text" dir)) ""))
                   (options (split-string (or (+my/telegram--agent-read (expand-file-name "options" dir)) "") "\n" t))
                   (refusal (+my/telegram--agent-refusal op)))
        (cond
         ((eq op 'presence)
          (let ((info (and (fboundp '+my/presence-info) (+my/presence-info))))
            (+my/telegram--agent-done
             dir 0 (concat (symbol-name (or (plist-get info :state) 'here))
                           (if (plist-get info :note) (format " (%s)" (plist-get info :note)) "")
                           (if (plist-get info :until) (format " (until %s)" (format-time-string "%H:%M" (plist-get info :until))) "")
                           "\n"))))
         (refusal (+my/telegram--agent-done dir 1 nil refusal))
         ((eq op 'send)
          (let* ((path (if (string-empty-p file) photo file))
                 (allowed (and (not (string-empty-p path)) (+my/telegram--agent-file-allowed-p path cwd))))
            (if (and (not (string-empty-p path)) (not allowed))
                (+my/telegram--agent-done dir 1 nil (format "%s: only a file of this project or of the temp folder" path))
              (push (float-time) +my/telegram--agent-sent)
              ;; Answered once Telegram has it (the file read by then): a
              ;; refusal said.
              (+my/telegram--agent-where
               (+my/telegram--agent-session session) cwd
               (lambda (from about)
                 (apply #'+my/telegram-bot-send text
                        :about about
                        :file (and allowed (string-empty-p photo) allowed)
                        :photo (and allowed (not (string-empty-p photo)) allowed)
                        :sent (lambda (why)
                                (if why
                                    (+my/telegram--agent-done dir 1 nil (format "Telegram didn't take it: %s" why))
                                  (+my/telegram--agent-done dir 0 "sent\n")))
                        from))))))
         ((eq op 'ask)
          (push (float-time) +my/telegram--agent-sent)
          (+my/telegram--agent-where
           (+my/telegram--agent-session session) cwd
           (lambda (from _about)
             (+my/telegram--agent-ask dir text options (equal multiple "multiple") (string-to-number timeout) from))))
         (t (+my/telegram--agent-done dir 2 nil (format "No command %s" op)))))
    (error (+my/telegram--agent-done dir 1 nil (error-message-string err))))
  t)

;; ASK
(defun +my/telegram--agent-ask (dir question options multiple timeout from)
  "Ask QUESTION with OPTIONS (several with MULTIPLE), or for your reply's
text, FROM who asks (`+my/telegram--agent-from'): the answer into DIR once
given; none in TIMEOUT seconds, the message says so."
  (let* ((picked nil)
         (answered nil)
         (handle nil)
         (answer (lambda (lines shown)
                   (unless answered
                     (setq answered t)
                     (+my/telegram--settled handle shown)
                     (+my/telegram--agent-done dir 0 (concat (string-join lines "\n") "\n"))))))
    (setq handle
          (apply
           #'+my/telegram-bot-send
           (concat question
                   (cond ((not options) "\n\nReply to this message with your answer.")
                         (multiple "\n\nPick, then Done.")
                         (t "")))
           :buttons (and options (append (mapcar (lambda (option) (list (cons option option))) options)
                                         (and multiple (list (list (cons "Done" :done))))))
           :about (list :agent-ask (lambda (text) (funcall answer (list text) text)))
           :takes-text (not options)
           :still (lambda () (not answered))
           :callback (lambda (value _about)
                       (cond ((not multiple) (funcall answer (list value) value))
                             ((eq value :done)
                              (if picked (funcall answer picked (string-join picked ", "))
                                (+my/telegram-bot-say "Pick one first.")))
                             (t (setq picked (if (member value picked) (delete value picked)
                                               (append picked (list value)))))))
           from))
    (run-at-time timeout nil
                 (lambda ()
                   (unless answered
                     (setq answered t)
                     (+my/telegram-bot-answered handle "not answered in time"))))))

(defun +my/telegram--agent-reply-h (message about)
  "Your reply to cmd/telegram's question (ABOUT :agent-ask): its answer.
Non-nil if taken (`+my/telegram-bot-message-functions')."
  (when-let* ((answer (plist-get about :agent-ask)))
    (let ((text (string-trim (or (plist-get message :text) ""))))
      (unless (string-empty-p text)
        (funcall answer text))
      t)))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram--agent-reply-h)

;; WHAT A SESSION IS TOLD
(defun +my/telegram-agent-context ()
  "With the bot set up: cmd/telegram, for a session (else nil)."
  (when (+my/telegram-bot-paired-p)
    (format "To reach the user on Telegram on purpose, when they asked you to, or with a file worth their seeing \
\(a screenshot, a chart, a log): %s send TEXT [--file PATH | --photo PATH]; %s ask QUESTION [--option A]... \
\[--multiple] [--timeout SECONDS] while they're away (it waits, then prints their answer); %s presence. \
Your questions and permissions in this session reach them there by themselves while they're away: ask the usual way."
            (abbreviate-file-name (expand-file-name "cmd/telegram" doom-user-dir))
            (abbreviate-file-name (expand-file-name "cmd/telegram" doom-user-dir))
            (abbreviate-file-name (expand-file-name "cmd/telegram" doom-user-dir)))))

(add-hook '+my/agent-shell-context-functions #'+my/telegram-agent-context t)
