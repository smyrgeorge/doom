;;; tests/unit/test-telegram-crew.el -*- lexical-binding: t; -*-
;; config/telegram.el's YOUR AGENTS ON TELEGRAM and config/telegram/crew.el:
;; Agent workspace Telegram loaded, its mode on, set as this config chose
;; (its files in Doom's data folder, its token in the keyring, your presence
;; config/presence.el's and told of each change, voice notes by voice input,
;; cmd/telegram as the agent command, /tmp's files too); your agents told
;; where their replies read in Telegram are written of; cmd/telegram, the
;; script, through emacsclient to this Emacs (its request answered by a
;; stand-in: the package's own tests answer it in full).

(+test-load "config/emacs" "config/presence" "config/telegram")

(defvar agent-workspace-telegram-mode)
(defvar agent-workspace-telegram-bot-file)
(defvar agent-workspace-telegram-groups-file)
(defvar agent-workspace-telegram-bot-token-get-function)
(defvar agent-workspace-telegram-bot-token-save-function)
(defvar agent-workspace-telegram-bot-token-delete-function)
(defvar agent-workspace-telegram-bot-token-read-function)
(defvar agent-workspace-telegram-presence-function)
(defvar agent-workspace-telegram-presence-set-function)
(defvar agent-workspace-telegram-voice-transcribe-function)
(defvar agent-workspace-telegram-voice-missing-function)
(defvar agent-workspace-telegram-agent-command)
(defvar agent-workspace-telegram-agent-folders)

;; ====== THE PACKAGE, SET ======

(ert-deftest telegram-crew/the-package-on-set-as-this-config-chose ()
  "Loaded, its mode on; its files in Doom's data folder, where they always
were; its token in the keyring; your presence config/presence.el's, each
change told; voice notes transcribed by voice input; cmd/telegram the
command agents are told, /tmp's files sent too."
  (should (featurep 'agent-workspace-telegram))
  (should agent-workspace-telegram-mode)
  (should (equal agent-workspace-telegram-bot-file (expand-file-name "telegram-bot.eld" doom-data-dir)))
  (should (equal agent-workspace-telegram-groups-file (expand-file-name "telegram-groups.eld" doom-data-dir)))
  (should (eq agent-workspace-telegram-bot-token-get-function #'+my/keyring-get))
  (should (eq agent-workspace-telegram-bot-token-save-function #'+my/keyring-save))
  (should (eq agent-workspace-telegram-bot-token-delete-function #'+my/keyring-delete))
  (should (eq agent-workspace-telegram-bot-token-read-function #'+my/keyring-read-secret))
  (should (eq agent-workspace-telegram-presence-function #'+my/presence-info))
  (should (eq agent-workspace-telegram-presence-set-function #'+my/presence-set))
  (should (memq #'agent-workspace-telegram-presence-changed +my/presence-change-functions))
  (should (eq agent-workspace-telegram-voice-transcribe-function #'+my/voice-transcribe-file))
  (should (eq agent-workspace-telegram-voice-missing-function #'+my/voice-missing))
  (should (equal agent-workspace-telegram-agent-command (expand-file-name "cmd/telegram" doom-user-dir)))
  (should (equal agent-workspace-telegram-agent-folders '("/tmp/"))))

(ert-deftest telegram-crew/presence-changes-reach-the-package ()
  "config/presence.el's changes reach the package's hook, (OLD NEW) each."
  (let ((told nil)
        (+my/presence-change-functions (list #'agent-workspace-telegram-presence-changed)))
    (dlet ((agent-workspace-telegram-presence-change-functions
            (list (lambda (old new) (push (list old new) told)))))
      (unwind-protect
          (progn (+my/presence-set 'away)
                 (+my/presence-set 'here))
        (+my/presence-set 'here)))
    (should (equal (reverse told) '((here away) (away here))))))

;; ====== REPLIES READ IN TELEGRAM ======

(ert-deftest telegram-crew/agents-told-the-writing-style-s-section ()
  "An agent the package tells of Telegram is told too where its replies
read there are written of: the writing style's section, which says it."
  (should (memq #'+my/telegram-crew-style agent-workspace-context-functions))
  (cl-letf (((symbol-function 'agent-workspace-telegram-agent-context) (lambda (_agent) "Your crew has a Telegram group")))
    (should (string-search "the writing style's section Replies read in Telegram" (+my/telegram-crew-style 'ada))))
  (cl-letf (((symbol-function 'agent-workspace-telegram-agent-context) #'ignore))
    (should-not (+my/telegram-crew-style 'ada)))
  (with-temp-buffer
    (insert-file-contents (expand-file-name "skills/writing-style/SKILL.md" +test-root))
    (should (re-search-forward "^## Replies read in Telegram$" nil t))
    (should (search-forward "(it starts with `[Telegram]`)" nil t))))

;; ====== CMD/TELEGRAM ======

(defun +test-telegram-crew--answer (dir)
  "A stand-in for the package's request handler: DIR's request (its
operation and text, its session) answered at once, as the package does:
out, err, then status."
  (let* ((request (with-temp-buffer
                    (insert-file-contents (expand-file-name "request" dir))
                    (split-string (buffer-string) "\n")))
         (op (nth 0 request))
         (session (nth 6 request))
         (text (with-temp-buffer (insert-file-contents (expand-file-name "text" dir)) (buffer-string))))
    (if (and (equal op "send") (string-empty-p session))
        (progn (write-region "" nil (expand-file-name "out" dir) nil 'silent)
               (write-region "Only a crew's agents reach the user on Telegram" nil (expand-file-name "err" dir) nil 'silent)
               (write-region "1" nil (expand-file-name "status" dir) nil 'silent))
      (write-region (format "%s %s\n" op text) nil (expand-file-name "out" dir) nil 'silent)
      (write-region "" nil (expand-file-name "err" dir) nil 'silent)
      (write-region "0" nil (expand-file-name "status" dir) nil 'silent))
    t))

(ert-deftest telegram-crew/cmd-telegram-through-emacsclient ()
  "cmd/telegram, the script: its request through emacsclient to this test's
Emacs server, answered by the package's handler; its output and exit
status; a wrong use, 2; an Emacs without the package, 3; no Emacs, 3."
  (skip-unless (executable-find "emacsclient"))
  (+test-with-server socket
    (let ((script (expand-file-name "cmd/telegram" +test-root))
          (use-socket socket))
      (cl-flet ((run (&rest args)
                  (let* ((out (generate-new-buffer " *cmd out*"))
                         (err (generate-new-buffer " *cmd err*"))
                         (process-environment (cons (concat "EMACS_SOCKET_NAME=" use-socket) process-environment))
                         (errors (make-pipe-process :name "cmd-telegram-errors" :buffer err :noquery t :sentinel #'ignore))
                         (process (make-process :name "cmd-telegram" :buffer out :command (cons script args)
                                                :stderr errors :connection-type 'pipe :noquery t :sentinel #'ignore))
                         (end (+ (float-time) 30)))
                    (while (and (process-live-p process) (< (float-time) end))
                      (accept-process-output nil 0.05))
                    (while (accept-process-output errors 0.05))
                    (prog1 (list (process-exit-status process)
                                 (with-current-buffer out (buffer-string))
                                 (with-current-buffer err (buffer-string)))
                      (kill-buffer out) (kill-buffer err)))))
        (cl-letf (((symbol-function 'agent-workspace-telegram-agent-request) #'+test-telegram-crew--answer))
          (let ((process-environment (cons "AGENT_UI_SESSION=" process-environment)))
            (should (equal (car (run "send" "Build green")) 1)))
          (let ((process-environment (cons "AGENT_UI_SESSION=ada · builder" process-environment)))
            (should (equal (run "send" "Build green") '(0 "send Build green\n" ""))))
          (should (equal (car (run "presence")) 0))
          (should (= (car (run "ask")) 2))
          (should (= (car (run "frob")) 2))
          (should (= (car (run "send" "--timeout" "soon" "x")) 2)))
        (cl-letf (((symbol-function 'agent-workspace-telegram-agent-request) nil))
          (pcase-let ((`(,status ,_ ,message) (run "presence")))
            (should (= status 3))
            (should (string-search "without Agent workspace Telegram" message))))
        (setq use-socket "/nonexistent/socket")
        (should (= (car (run "presence")) 3))))))
