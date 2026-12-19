;;; tests/unit/test-telegram-commands.el -*- lexical-binding: t; -*-
;; config/telegram/commands.el, on the stand-in Telegram and crew (tests/
;; helper-telegram.el), the bot paired: /status (what waits for you, sent
;; again with its buttons; each crew, its group, its agents; your
;; presence), /away, /quiet, /here, /help, an unknown command; the commands
;; registered with Telegram.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-telegram-commands (&rest body)
  "BODY on the stand-in Telegram, the bot paired, from here."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+my/presence-change-functions nil))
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

(ert-deftest telegram-commands/back-at-emacs-no-notice ()
  "Away, the bot sending you an answer and a question meanwhile; back:
Telegram's own reactions to your presence show no notice of what went
there (no \"While you were away\")."
  (let ((telegram (seq-filter (lambda (function) (string-prefix-p "+my/telegram" (symbol-name function)))
                              +my/presence-change-functions))
        (notices nil))
    (+test-telegram-commands
      (let ((+my/presence-change-functions telegram))
        (cl-letf (((symbol-function '+my/banner-show) (lambda (id &rest _) (push id notices))))
          (+test-telegram-commands--say "/away")
          (let ((before (length +test-telegram-bot-sent)))
            (+my/telegram-bot-send "Done: the tests pass.")
            (+my/telegram-bot-send "Allow npm install?" :buttons '(("Allow")))
            (+test-telegram-wait (lambda () (= (length +test-telegram-bot-sent) (+ before 2))) "both sent"))
          (should (string-prefix-p "Here:" (+test-telegram-commands--say "/here")))
          (should (eq (+my/presence) 'here))
          (+test-telegram-settle 0.05)
          (should-not notices))))))

;; ====== /STATUS ======

(ert-deftest telegram-commands/status ()
  "What waits for you, sent again below with its buttons (the earlier
one's gone); each crew open, its group, its agents; your presence."
  (+test-telegram-crew
    (let ((+my/presence-change-functions nil)
          (waits t))
      (+my/presence-set 'here)
      (cl-letf (((symbol-function 'agent-workspace-state-text)
                 (lambda (agent) (if (equal (plist-get agent :name) "ada") "working" "at the desk"))))
        (+my/telegram-bot-send "Allow npm install?" :buttons '(("Allow")) :still (lambda () waits))
        (+my/telegram-bot-send "Answered already" :buttons '(("Yes")) :still (lambda () nil))
        (+test-telegram-wait (lambda () (= (length +test-telegram-bot-sent) 2)) "both sent")
        (let ((first-id (plist-get (car (last +test-telegram-bot-sent)) :message_id))
              (text (+test-telegram-commands--say "/status")))
          (should (string-prefix-p "Waiting on you: 1 (sent again below)." text))
          (should (string-search "crew · proj (no group: /link in one):\n• ada (builder): working\n• ken (reviewer): at the desk" text))
          (should (string-suffix-p "You: here." text))
          (+test-telegram-wait (lambda () (equal (plist-get (+test-telegram-bot-last-sent) :text) "Allow npm install?"))
                               "sent again")
          (should (plist-get (+test-telegram-bot-last-sent) :reply_markup))
          (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the first one's gone")
          (should (equal (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :message_id) first-id)))
        (+test-telegram-crew-link)
        (should (string-search "crew · proj (Crew proj):" (+my/telegram-status-text nil)))))))

(ert-deftest telegram-commands/status-no-crew ()
  (+test-telegram-commands
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (string-prefix-p "No crew is open in Emacs." (+my/telegram-status-text nil))))))

;; ====== /HELP, UNKNOWN, REGISTERED ======

(ert-deftest telegram-commands/help-unknown-registered ()
  "/help lists them; an unknown one: said; registered with Telegram when the
bot starts."
  (+test-telegram-commands
    (let ((help (+test-telegram-commands--say "/help")))
      (dolist (command '("/status" "/pulse" "/away" "/quiet" "/here" "/help"))
        (should (string-search command help))))
    (should (equal (+test-telegram-commands--say "/launch") "Emacs doesn't know that command."))
    (let ((registered (car (+test-telegram-bot-calls-of "setMyCommands"))))
      (should registered)
      (should (equal (mapcar (lambda (c) (plist-get c :command)) (plist-get registered :commands))
                     '("status" "pulse" "away" "quiet" "here" "help"))))))
