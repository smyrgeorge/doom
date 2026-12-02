;;; tests/unit/test-telegram-agent.el -*- lexical-binding: t; -*-
;; config/telegram/agent.el and cmd/telegram, on the stand-in Telegram
;; (tests/helper-telegram.el), the bot paired: send (a message; a file of
;; the project or the temp folder, not another; nothing while quiet; at
;; most a few a minute), ask (while away: options, several, a reply's
;; text, no answer in time; while here: refused), presence; what a session
;; is told. The script itself through emacsclient to this test's Emacs: its
;; output, its exit status, a wrong use, no Emacs.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-telegram-agent (&rest body)
  "BODY on the stand-in Telegram, the bot paired, you away."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+my/presence-change-functions nil)
           (+my/telegram--agent-sent nil))
       (+my/presence-set 'away)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)))))

(cl-defun +test-telegram-agent--request (op &key (cwd default-directory) (file "") (photo "") multiple (timeout 600) text options (session ""))
  "A request folder as cmd/telegram writes it."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/cmd-") t))))
    (with-temp-file (expand-file-name "request" dir)
      (insert (format "%s\n%s\n%s\n%s\n%s\n%s\n%s\n" op cwd file photo (if multiple "multiple" "") timeout session)))
    (with-temp-file (expand-file-name "text" dir) (insert (or text "")))
    (when options
      (with-temp-file (expand-file-name "options" dir) (insert (string-join options "\n") "\n")))
    dir))

(defun +test-telegram-agent--answer (dir)
  "DIR's answer: (STATUS OUT ERR), once its status is there."
  (+test-telegram-wait (lambda () (file-exists-p (expand-file-name "status" dir))) "the answer")
  (cl-flet ((read (name) (with-temp-buffer (insert-file-contents (expand-file-name name dir)) (buffer-string))))
    (list (string-to-number (read "status")) (read "out") (read "err"))))

(defun +test-telegram-agent--press (label)
  (let* ((params (+test-telegram-bot-last-sent))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id))
    (+test-telegram-settle 0.1)))

;; ====== SEND ======

(ert-deftest telegram-agent/send ()
  "Sent; from no session (a script): its project's name on top."
  (+test-telegram-agent
    (let* ((project (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/shop-") t)))
           (dir (+test-telegram-agent--request "send" :text "The deploy is done" :cwd project)))
      (+my/telegram-agent-request dir)
      (should (equal (+test-telegram-agent--answer dir) '(0 "sent\n" "")))
      (+test-telegram-wait (lambda () +test-telegram-bot-sent) "sent")
      (should (equal (plist-get (+test-telegram-bot-last-sent) :text)
                     (format "<b>%s (a script)</b>\nThe deploy is done"
                             (file-name-nondirectory (directory-file-name project))))))))

(ert-deftest telegram-agent/send-answered-once-telegram-has-it ()
  "send answers once Telegram took the message (its file read by then);
refused, exit 1 with Telegram's reason."
  (+test-telegram-agent
    (let* ((photo (make-temp-file (+test-tmp-file "telegram/shot-") nil ".png"))
           (dir (+test-telegram-agent--request "send" :text "The chart" :photo photo)))
      (setq +test-telegram-bot-replies
            (list (cons "sendPhoto" '(:ok nil :error_code 400 :description "Bad Request: IMAGE_PROCESS_FAILED"))))
      (let ((inhibit-message t))
        (+my/telegram-agent-request dir))
      (should-not (file-exists-p (expand-file-name "status" dir)))
      (should (equal (+test-telegram-agent--answer dir)
                     '(1 "" "Telegram didn't take it: Bad Request: IMAGE_PROCESS_FAILED"))))))

(ert-deftest telegram-agent/a-file-of-the-project-or-temp-only ()
  (+test-telegram-agent
    (let* ((project (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/project-") t)))
           (inside (expand-file-name "shot.png" project))
           (outside (expand-file-name "~/.ssh/id_rsa")))
      (make-directory (expand-file-name ".git" project))
      (write-region "png" nil inside nil 'silent)
      (let ((dir (+test-telegram-agent--request "send" :cwd project :photo inside :text "What I see")))
        (+my/telegram-agent-request dir)
        (should (= (car (+test-telegram-agent--answer dir)) 0))
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "sendPhoto")) "the photo"))
      (let ((dir (+test-telegram-agent--request "send" :cwd project :file outside :text "x")))
        (+my/telegram-agent-request dir)
        (pcase-let ((`(,status ,_ ,err) (+test-telegram-agent--answer dir)))
          (should (= status 1))
          (should (string-search "only a file of this project or of the temp folder" err)))))))

(ert-deftest telegram-agent/nothing-while-quiet-nor-too-many ()
  (+test-telegram-agent
    (+my/presence-set 'quiet :until (+my/presence-parse-until "08:00"))
    (let ((dir (+test-telegram-agent--request "send" :text "hi")))
      (+my/telegram-agent-request dir)
      (pcase-let ((`(,status ,_ ,err) (+test-telegram-agent--answer dir)))
        (should (= status 1))
        (should (string-search "quiet until 08:00" err))))
    (+my/presence-set 'away)
    (let ((+my/telegram-agent-rate 2))
      (dotimes (_ 2) (+my/telegram-agent-request (+test-telegram-agent--request "send" :text "hi")))
      (let ((dir (+test-telegram-agent--request "send" :text "once more")))
        (+my/telegram-agent-request dir)
        (should (string-search "at most 2 a minute" (nth 2 (+test-telegram-agent--answer dir))))))))

(ert-deftest telegram-agent/a-reply-reaches-the-session-that-sent ()
  "Sent from a session (its AGENT_UI_SESSION): your reply is that session's
next prompt with +my/telegram-control prompt, said it may not with answer;
a session not found: not guessed, the message takes no answer."
  (+test-telegram-agent
    (let ((session (+test-buffer "Claude"))
          (other (+test-buffer "Claude<2>"))
          prompted)
      (dolist (buffer (list session other))
        (with-current-buffer buffer
          (setq major-mode 'agent-shell-mode)
          (setq-local agent-ui-session (buffer-name buffer))))
      (unwind-protect
          (cl-letf (((symbol-function '+my/telegram--prompt) (lambda (buffer text) (push (list buffer text) prompted))))
            (let ((dir (+test-telegram-agent--request "send" :text "The chart" :session "Claude")))
              (+my/telegram-agent-request dir)
              (+test-telegram-agent--answer dir))
            (+test-telegram-wait (lambda () +test-telegram-bot-sent) "sent")
            (should (string-match-p "\\`<b>🟣 Claude\\( · [^<]+\\)?</b>\nThe chart\\'"
                                    (plist-get (+test-telegram-bot-last-sent) :text)))
            (let ((id (plist-get (+test-telegram-bot-last-sent) :message_id))
                  (+my/telegram-control 'answer))
              (+test-telegram-bot-message "nice chart" :reply-to id)
              (+test-telegram-wait (lambda () (string-search "not prompt them" (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                                   "may not prompt")
              (setq +my/telegram-control 'prompt)
              (+test-telegram-bot-message "nice chart" :reply-to id)
              (+test-telegram-wait (lambda () prompted) "prompted")
              (should (equal prompted (list (list session "nice chart")))))
            ;; A session not found (nor guessed): the reply goes nowhere, said so.
            (let ((dir (+test-telegram-agent--request "send" :text "From nowhere" :session "Nobody")))
              (+my/telegram-agent-request dir)
              (+test-telegram-agent--answer dir))
            (+test-telegram-wait (lambda () (string-suffix-p "\nFrom nowhere" (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                                 "sent from nowhere")
            (+test-telegram-bot-message "hello?" :reply-to (plist-get (+test-telegram-bot-last-sent) :message_id))
            (+test-telegram-wait (lambda () (string-search "takes no answer" (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                                 "takes no answer"))
        (kill-buffer session)
        (kill-buffer other)))))

;; ====== ASK ======

(ert-deftest telegram-agent/ask-with-options ()
  "Its options as buttons; the one pressed printed; the message settled."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "ask" :text "Deploy now?" :options '("yes" "later"))))
      (+my/telegram-agent-request dir)
      (+test-telegram-wait (lambda () +test-telegram-bot-sent) "asked")
      (should-not (file-exists-p (expand-file-name "status" dir)))
      (+test-telegram-agent--press "later")
      (should (equal (+test-telegram-agent--answer dir) '(0 "later\n" ""))))))

(ert-deftest telegram-agent/ask-several-or-free ()
  "--multiple: picks, then Done, a line each; no options: your reply's text."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "ask" :text "Which checks?" :options '("lint" "tests" "e2e") :multiple t)))
      (+my/telegram-agent-request dir)
      (+test-telegram-wait (lambda () +test-telegram-bot-sent) "asked")
      (+test-telegram-agent--press "tests")
      (+test-telegram-agent--press "e2e")
      (+test-telegram-agent--press "Done")
      (should (equal (+test-telegram-agent--answer dir) '(0 "tests\ne2e\n" ""))))
    (let ((dir (+test-telegram-agent--request "ask" :text "What should the release be called?")))
      (+my/telegram-agent-request dir)
      (+test-telegram-wait (lambda () (string-search "release" (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                           "asked")
      (+test-telegram-bot-message "Aurora" :reply-to (plist-get (+test-telegram-bot-last-sent) :message_id))
      (should (equal (+test-telegram-agent--answer dir) '(0 "Aurora\n" ""))))))

(ert-deftest telegram-agent/ask-unanswered-in-time ()
  "No answer in its time: the message says so (cmd/telegram stops waiting)."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "ask" :text "Still there?" :options '("yes") :timeout 0)))
      (+my/telegram-agent-request dir)
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "said")
      (should (string-search "not answered in time" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))
      (should-not (file-exists-p (expand-file-name "status" dir))))))

(ert-deftest telegram-agent/ask-refused-while-here ()
  (+test-telegram-agent
    (+my/presence-set 'here)
    (let ((dir (+test-telegram-agent--request "ask" :text "Deploy?")))
      (+my/telegram-agent-request dir)
      (pcase-let ((`(,status ,_ ,err) (+test-telegram-agent--answer dir)))
        (should (= status 1))
        (should (string-search "ask them the usual way" err))))))

;; ====== PRESENCE, NOT SET UP, CONTEXT ======

(ert-deftest telegram-agent/presence-not-set-up-told ()
  (+test-telegram-agent
    (+my/presence-set 'away :note "back at 15:00")
    (let ((dir (+test-telegram-agent--request "presence")))
      (+my/telegram-agent-request dir)
      (should (equal (+test-telegram-agent--answer dir) '(0 "away (back at 15:00)\n" ""))))
    (should (string-search "cmd/telegram send TEXT" (+my/telegram-agent-context)))
    (should (memq #'+my/telegram-agent-context +my/agent-shell-context-functions))
    (cl-letf (((symbol-function '+my/telegram-bot-paired-p) #'ignore))
      (should-not (+my/telegram-agent-context))
      (let ((dir (+test-telegram-agent--request "send" :text "hi")))
        (+my/telegram-agent-request dir)
        (should (string-search "isn't set up" (nth 2 (+test-telegram-agent--answer dir))))))))

;; ====== THE SCRIPT ======

(ert-deftest telegram-agent/cmd-telegram-through-emacsclient ()
  "cmd/telegram, the script: its request through emacsclient to this test's
Emacs server; its output and exit status; a wrong use, 2; no Emacs, 3."
  (skip-unless (executable-find "emacsclient"))
  (require 'server)
  (+test-telegram-agent
    (let* ((server-name (format "doom-test-telegram-%d" (emacs-pid)))
           (socket (expand-file-name server-name (or server-socket-dir (temporary-file-directory))))
           (script (expand-file-name "cmd/telegram" +test-root))
           (use-socket socket))
      (server-start)
      (unwind-protect
          (cl-flet ((run (&rest args)
                      (let* ((out (generate-new-buffer " *cmd out*"))
                             (err (generate-new-buffer " *cmd err*"))
                             (process-environment (cons (concat "EMACS_SOCKET_NAME=" use-socket) process-environment))
                             (errors (make-pipe-process :name "cmd-telegram-errors" :buffer err :noquery t :sentinel #'ignore))
                             (process (make-process :name "cmd-telegram" :buffer out :command (cons script args)
                                                    :stderr errors :connection-type 'pipe :noquery t :sentinel #'ignore)))
                        (+test-telegram-wait (lambda () (not (process-live-p process))) "cmd/telegram" 30)
                        (while (accept-process-output errors 0.05))
                        (prog1 (list (process-exit-status process)
                                     (with-current-buffer out (buffer-string))
                                     (with-current-buffer err (buffer-string)))
                          (kill-buffer out) (kill-buffer err)))))
            (should (equal (run "send" "Build green") '(0 "sent\n" "")))
            (+test-telegram-wait (lambda () +test-telegram-bot-sent) "sent")
            (should (string-suffix-p " (a script)</b>\nBuild green" (plist-get (+test-telegram-bot-last-sent) :text)))
            (should (equal (run "presence") '(0 "away\n" "")))
            (should (= (car (run "ask")) 2))
            (should (= (car (run "frob")) 2))
            (should (= (car (run "send" "--timeout" "soon" "x")) 2))
            (setq use-socket "/nonexistent/socket")
            (should (= (car (run "presence")) 3)))
        (server-force-delete)))))
