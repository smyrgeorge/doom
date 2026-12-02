;;; tests/unit/test-telegram-commands.el -*- lexical-binding: t; -*-
;; config/telegram/commands.el, on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired: /status (what waits for you, sent again
;; with its buttons; your sessions; your presence), /away, /quiet, /here,
;; /to (a session's next prompt, only with +my/telegram-control prompt),
;; /help, an unknown command; the commands registered with Telegram.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-telegram-commands (&rest body)
  "BODY on the stand-in Telegram, the bot paired, from here."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+my/telegram-control 'answer)
           (+my/presence-change-functions nil))
       (+my/presence-set 'here)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)))))

(defun +test-telegram-commands--say (command)
  "Send COMMAND to the bot; what it answers (its last message's text)."
  (let ((before (length +test-telegram-bot-sent)))
    (+test-telegram-bot-message command)
    (+test-telegram-wait (lambda () (> (length +test-telegram-bot-sent) before)) command)
    (+test-telegram-settle 0.05)
    (plist-get (nth (- (length +test-telegram-bot-sent) before 1) +test-telegram-bot-sent) :text)))

;; ====== YOUR PRESENCE ======

(ert-deftest telegram-commands/away-quiet-here ()
  (+test-telegram-commands
    (should (equal (+test-telegram-commands--say "/away back at 15:00") "Away (back at 15:00): what needs you comes here."))
    (should (eq (+my/presence) 'away))
    (should (equal (plist-get (+my/presence-info) :note) "back at 15:00"))
    (should (eq (plist-get (+my/presence-info) :by) 'telegram))
    (should (string-prefix-p "Quiet until 08:00" (+test-telegram-commands--say "/quiet 08:00")))
    (should (eq (+my/presence) 'quiet))
    (should (string-prefix-p "Until when?" (+test-telegram-commands--say "/quiet someday")))
    (should (string-prefix-p "Here:" (+test-telegram-commands--say "/here")))
    (should (eq (+my/presence) 'here))))

;; ====== /STATUS ======

(ert-deftest telegram-commands/status ()
  "What waits for you, sent again below with its buttons (the earlier
one's gone); your sessions; your presence."
  (+test-telegram-commands
    (let ((session (+test-buffer "Claude Agent @ shop"))
          (waits t))
      (unwind-protect
          (progn
            (with-current-buffer session
              (setq major-mode 'agent-shell-mode)
              (setq-local agent-shell--state (list (cons :tool-calls nil))))
            (cl-letf (((symbol-function 'shell-maker-busy) (lambda () t)))
              (+my/telegram-bot-send "Allow npm install?" :buttons '(("Allow"))
                                     :still (lambda () waits))
              (+my/telegram-bot-send "Answered already" :buttons '(("Yes")) :still (lambda () nil))
              (+test-telegram-wait (lambda () (= (length +test-telegram-bot-sent) 2)) "both sent")
              (let ((first-id (plist-get (car (last +test-telegram-bot-sent)) :message_id))
                    (text (+test-telegram-commands--say "/status")))
                (should (string-prefix-p "Waiting on you: 1 (sent again below)." text))
                (should (string-match-p "Sessions:\n1\\. 🟣 Claude Agent @ shop\\( · [^:]+\\)?: working" text))
                (should (string-suffix-p "You: here." text))
                (+test-telegram-wait (lambda () (equal (plist-get (+test-telegram-bot-last-sent) :text) "Allow npm install?"))
                                     "sent again")
                (should (plist-get (+test-telegram-bot-last-sent) :reply_markup))
                (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the first one's gone")
                (should (equal (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :message_id) first-id)))))
        (kill-buffer session)))))

(ert-deftest telegram-commands/status-nothing-running ()
  (+test-telegram-commands
    (cl-letf (((symbol-function 'buffer-list) (lambda (&rest _) nil)))
      (should (string-prefix-p "No agent is running." (+my/telegram-status-text nil))))))

;; ====== /TO ======

(ert-deftest telegram-commands/to-a-session ()
  "/to NAME TEXT: with prompt, the session whose name has NAME gets it;
with answer, said it may not; nobody: said."
  (+test-telegram-commands
    (let ((session (+test-buffer "Claude Agent @ shop"))
          prompted)
      (unwind-protect
          (progn
            (with-current-buffer session (setq major-mode 'agent-shell-mode))
            (should (string-search "not prompt them" (+test-telegram-commands--say "/to shop run the tests")))
            (setq +my/telegram-control 'prompt)
            (cl-letf (((symbol-function '+my/telegram--prompt) (lambda (buffer text) (push (list buffer text) prompted))))
              (should (string-prefix-p "→ 🟣 Claude Agent @ shop" (+test-telegram-commands--say "/to shop run the tests")))
              (should (equal prompted (list (list session "run the tests"))))
              (should (equal (+test-telegram-commands--say "/to nobody hi") "No session, agent or role nobody."))
              (should (string-prefix-p "Say who and what" (+test-telegram-commands--say "/to")))))
        (kill-buffer session)))))

;; ====== /HELP, UNKNOWN, REGISTERED ======

(ert-deftest telegram-commands/help-unknown-registered ()
  "/help lists them; an unknown one: said; registered with Telegram when the
bot starts."
  (+test-telegram-commands
    (let ((help (+test-telegram-commands--say "/help")))
      (dolist (command '("/status" "/away" "/quiet" "/here" "/to" "/help"))
        (should (string-search command help))))
    (should (equal (+test-telegram-commands--say "/launch") "Emacs doesn't know that command."))
    (let ((registered (car (+test-telegram-bot-calls-of "setMyCommands"))))
      (should registered)
      (should (equal (mapcar (lambda (c) (plist-get c :command)) (plist-get registered :commands))
                     '("status" "away" "quiet" "here" "to" "clean" "help"))))))
