;;; tests/unit/test-telegram-agent.el -*- lexical-binding: t; -*-
;; config/telegram/agent.el and cmd/telegram, on the stand-in Telegram and
;; crew (tests/helper-telegram.el), its group linked, the bot paired, from
;; ada's session: send (to ada's topic, a reply there to ada; a file of the
;; project or the temp folder, not another; nothing while quiet; at most a
;; few a minute), ask (while away: options, several, a text written in the
;; topic, no answer in time; while here: refused), presence; anyone but a
;; linked crew's agent refused; what a crew's agent is told (how to answer
;; a message from Telegram, marked [Telegram]: short). The script
;; itself through emacsclient to this test's Emacs: its output, its exit
;; status, a wrong use, no Emacs.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-telegram-agent--group (plist-get +test-telegram-group :id))

(defmacro +test-telegram-agent (&rest body)
  "BODY with the stand-in crew linked, ada's session `ada-session' (Agent
UI's \"ada · builder\"), you away."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil)
           (+my/telegram--agent-sent nil)
           (ada-session (+test-buffer "ada · builder")))
       (with-current-buffer ada-session
         (setq major-mode 'agent-shell-mode)
         (setq-local agent-ui-session "ada · builder"))
       (plist-put (+test-telegram-crew-agent "ada") :buffer ada-session)
       (+test-telegram-crew-link)
       (+my/presence-set 'away)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)
         (kill-buffer ada-session)))))

(cl-defun +test-telegram-agent--request (op &key (cwd default-directory) (file "") (photo "") multiple (timeout 600) text options (session "ada · builder"))
  "A request folder as cmd/telegram writes it, from SESSION (Agent UI's
name; \"\": none, a script)."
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

(defun +test-telegram-agent--last ()
  "The last message the bot sent the crew's group: its params, waited for."
  (+test-telegram-wait (lambda () (+test-telegram-bot-sent-to +test-telegram-agent--group (+test-telegram-crew-thread "ada")))
                       "sent to ada's topic")
  (car (last (+test-telegram-bot-sent-to +test-telegram-agent--group))))

(defun +test-telegram-agent--press (label)
  (let* ((params (+test-telegram-agent--last))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

;; ====== SEND ======

(ert-deftest telegram-agent/send ()
  "Sent to ada's topic (no label: the topic says who); a reply to it goes
to ada."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "send" :text "The deploy is done")))
      (+my/telegram-agent-request dir)
      (should (equal (+test-telegram-agent--answer dir) '(0 "sent\n" "")))
      (let ((sent (+test-telegram-agent--last)))
        (should (equal (plist-get sent :text) "The deploy is done"))
        (should (equal (plist-get sent :message_thread_id) (+test-telegram-crew-thread "ada")))
        (+test-telegram-bot-message "thanks" :chat +test-telegram-group :reply-to (plist-get sent :message_id)
                                    :thread (+test-telegram-crew-thread "ada"))
        (+test-telegram-wait (lambda () (assq 'send +test-telegram-crew-done)) "to ada")
        (should (equal (assq 'send +test-telegram-crew-done) '(send "ada" "[Telegram] thanks" :submit t)))))))

(ert-deftest telegram-agent/only-a-linked-crew-s-agent ()
  "A script, another session, a crew not linked: send and ask refused;
presence answered."
  (+test-telegram-agent
    (let ((other (+test-buffer "Claude")))
      (with-current-buffer other
        (setq major-mode 'agent-shell-mode)
        (setq-local agent-ui-session "Claude"))
      (unwind-protect
          (dolist (session '("" "Claude"))
            (dolist (op '("send" "ask"))
              (let ((dir (+test-telegram-agent--request op :text "hi" :session session)))
                (+my/telegram-agent-request dir)
                (pcase-let ((`(,status ,_ ,err) (+test-telegram-agent--answer dir)))
                  (should (= status 1))
                  (should (string-prefix-p "Only a crew's agents reach the user on Telegram" err))))))
        (kill-buffer other)))
    (let ((dir (+test-telegram-agent--request "presence" :session "")))
      (+my/telegram-agent-request dir)
      (should (equal (car (+test-telegram-agent--answer dir)) 0)))
    (+my/telegram-groups--unlink "/proj/")
    (let ((dir (+test-telegram-agent--request "send" :text "hi")))
      (+my/telegram-agent-request dir)
      (should (string-prefix-p "Only a crew's agents" (nth 2 (+test-telegram-agent--answer dir)))))
    (should-not (seq-some (lambda (params) (equal (plist-get params :text) "hi")) +test-telegram-bot-sent))))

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

;; ====== ASK ======

(ert-deftest telegram-agent/ask-with-options ()
  "Its options as buttons; the one pressed printed; the message settled."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "ask" :text "Deploy now?" :options '("yes" "later"))))
      (+my/telegram-agent-request dir)
      (+test-telegram-agent--last)
      (should-not (file-exists-p (expand-file-name "status" dir)))
      (+test-telegram-agent--press "later")
      (should (equal (+test-telegram-agent--answer dir) '(0 "later\n" ""))))))

(ert-deftest telegram-agent/ask-several-or-free ()
  "--multiple: picks, then Done, a line each; no options: your reply's text."
  (+test-telegram-agent
    (let ((dir (+test-telegram-agent--request "ask" :text "Which checks?" :options '("lint" "tests" "e2e") :multiple t)))
      (+my/telegram-agent-request dir)
      (+test-telegram-agent--last)
      (+test-telegram-agent--press "tests")
      (+test-telegram-agent--press "e2e")
      (+test-telegram-agent--press "Done")
      (should (equal (+test-telegram-agent--answer dir) '(0 "tests\ne2e\n" ""))))
    (let ((dir (+test-telegram-agent--request "ask" :text "What should the release be called?")))
      (+my/telegram-agent-request dir)
      (+test-telegram-wait (lambda () (string-search "release" (or (plist-get (+test-telegram-agent--last) :text) "")))
                           "asked")
      ;; Written in ada's topic, not a reply: the question waiting takes it.
      (+test-telegram-bot-message "Aurora" :chat +test-telegram-group :thread (+test-telegram-crew-thread "ada"))
      (should (equal (+test-telegram-agent--answer dir) '(0 "Aurora\n" "")))
      (should-not (assq 'send +test-telegram-crew-done)))))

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
    (let ((ada (+test-telegram-crew-agent "ada")))
      (should (string-search "cmd/telegram send TEXT" (+my/telegram-agent-context ada)))
      (should (memq #'+my/telegram-agent-context agent-workspace-context-functions))
      ;; A message from Telegram, marked: its reply written for a phone, the
      ;; rule itself said, and the writing style's section it names there.
      (let ((context (+my/telegram-agent-context ada)))
        (should (string-search "A message that starts with [Telegram] came from there" context))
        (should (string-search "keep the whole reply to about five short lines" context))
        (should (string-search "use no tables, diagrams or canvas" context))
        (should (string-search "the writing style's section Replies read in Telegram" context)))
      (with-temp-buffer
        (insert-file-contents (expand-file-name "skills/writing-style/SKILL.md" +test-root))
        (should (re-search-forward "^## Replies read in Telegram$" nil t))
        (should (search-forward "(it starts with `[Telegram]`)" nil t)))
      (cl-letf (((symbol-function '+my/telegram-group) #'ignore))
        (should-not (+my/telegram-agent-context ada))))
    ;; cmd/telegram's path, this config's (`+my/telegram-agent-command');
    ;; none (agent.el's default), the agent told only how to answer.
    (let ((ada (+test-telegram-crew-agent "ada")))
      (should (equal +my/telegram-agent-command (expand-file-name "cmd/telegram" doom-user-dir)))
      (should (string-search (concat (abbreviate-file-name +my/telegram-agent-command) " ask QUESTION")
                             (+my/telegram-agent-context ada)))
      (let ((+my/telegram-agent-command nil))
        (let ((context (+my/telegram-agent-context ada)))
          (should (string-suffix-p "ask the usual way." context))
          (should-not (string-search "cmd/telegram" context)))))
    (cl-letf (((symbol-function '+my/telegram-bot-paired-p) #'ignore))
      (should-not (+my/telegram-agent-context (+test-telegram-crew-agent "ada")))
      (let ((dir (+test-telegram-agent--request "send" :text "hi")))
        (+my/telegram-agent-request dir)
        (should (string-search "isn't set up" (nth 2 (+test-telegram-agent--answer dir))))))))

;; ====== THE SCRIPT ======

(ert-deftest telegram-agent/cmd-telegram-through-emacsclient ()
  "cmd/telegram, the script: its request through emacsclient to this test's
Emacs server; its output and exit status; a wrong use, 2; no Emacs, 3."
  (skip-unless (executable-find "emacsclient"))
  (+test-telegram-agent
    (+test-with-server socket
      (let ((script (expand-file-name "cmd/telegram" +test-root))
            (use-socket socket))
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
          (should (equal (car (run "send" "Build green")) 1))
          (let ((process-environment (cons "AGENT_UI_SESSION=ada · builder" process-environment)))
            (should (equal (run "send" "Build green") '(0 "sent\n" ""))))
          (should (equal (plist-get (+test-telegram-agent--last) :text) "Build green"))
          (should (equal (run "presence") '(0 "away\n" "")))
          (should (= (car (run "ask")) 2))
          (should (= (car (run "frob")) 2))
          (should (= (car (run "send" "--timeout" "soon" "x")) 2))
          (setq use-socket "/nonexistent/socket")
          (should (= (car (run "presence")) 3)))))))
