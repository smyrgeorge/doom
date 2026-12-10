;;; tests/unit/test-notify-relay.el -*- lexical-binding: t; -*-
;; config/notify/relay.el and config/telegram/away.el, on the stand-in
;; Telegram (tests/helper-telegram.el), the bot paired: every notification
;; through `+my/notify-functions'; while you're away (not here, not quiet),
;; a kind of `+my/notify-relay-kinds' goes to Telegram (not one Telegram
;; answers itself), titled by its agent; the first at once, more in the
;; window together; back at Emacs, a notice of what went, its list.

(+test-load "config/emacs" "config/presence" "config/notify" "config/telegram" "config/agent-shell")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-notify-relay (&rest body)
  "BODY on the stand-in Telegram, the bot paired, from here; the relay's
window closed before and after; Emacs taken as in front (nothing on the
desktop)."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (cl-flet ((reset ()
                 (when (timerp +my/notify-relay--timer) (cancel-timer +my/notify-relay--timer))
                 (setq +my/notify-relay--timer nil +my/notify-relay--pending nil)
                 (let ((+my/presence-change-functions nil)) (+my/presence-set 'here))
                 (setq +my/telegram-away--since nil +my/presence--grace 0)))
       (reset)
       (cl-letf (((symbol-function '+my/notify-emacs-in-front-p) (lambda () t)))
         (unwind-protect (progn ,@body)
           (reset))))))

(defun +test-notify-relay--texts ()
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-calls-of "sendMessage")))

;; ====== EVERY NOTIFICATION ======

(ert-deftest notify-relay/every-notification-to-the-hook ()
  "Shown or not (Emacs in front, its kind off): the hook gets it."
  (let (got)
    (let ((+my/notify-functions (list (lambda (kind text plist) (push (list kind text (plist-get plist :title)) got))))
          (+my/notify-off '(agent-shell-message)))
      (+my/notify 'agent-shell-message "the tests pass" :title "Claude"))
    (should (equal got '((agent-shell-message "the tests pass" "Claude")))))
  (should (memq #'+my/notify-relay--h (default-value '+my/notify-functions))))

;; ====== TO TELEGRAM ======

(ert-deftest notify-relay/while-away-to-telegram ()
  "Away: to the bot, titled by its agent. Here, quiet: nothing."
  (+test-notify-relay
    (+my/notify 'agent-shell-message "doom: the tests pass" :title "Claude")
    (+test-telegram-settle 0.1)
    (should-not (+test-notify-relay--texts))
    (+my/presence-set 'quiet :until (time-add nil 3600))
    (+my/notify 'agent-shell-message "doom: the tests pass" :title "Claude")
    (+test-telegram-settle 0.1)
    (should-not (+test-notify-relay--texts))
    (+my/presence-set 'away)
    (+my/notify 'agent-shell-message "doom: the tests pass" :title "Claude")
    (+test-telegram-wait #'+test-notify-relay--texts "sent")
    (should (equal (+test-notify-relay--texts) '("Claude: doom: the tests pass")))))

(ert-deftest notify-relay/only-its-kinds ()
  "Not a kind of +my/notify-relay-kinds (a turn done, a query done), nor one
Telegram answers itself, nor with the bot not set up."
  (+test-notify-relay
    (+my/presence-set 'away)
    (+my/notify 'agent-shell-turn-done "doom finished")
    (+my/notify 'database-query-done "42 rows")
    (+my/notify 'agent-shell-permission "doom needs your permission")
    (cl-letf (((symbol-function '+my/telegram-bot-paired-p) #'ignore))
      (+my/notify 'agent-shell-message "unpaired"))
    (+test-telegram-settle 0.1)
    (should-not (+test-notify-relay--texts))))

(ert-deftest notify-relay/more-together ()
  "The first at once; more within the window: together at its end, a line
each."
  (+test-notify-relay
    (let ((+my/notify-relay-batch 0.2))
      (+my/presence-set 'away)
      (+my/notify 'agent-workspace-stuck "ada (builder) is stuck" :title "Agent crew")
      (+my/notify 'agent-workspace-message "bob (reviewer): looks good" :title "Agent crew")
      (+my/notify 'agent-workflow-message "doom-a1b, build: the tests pass" :title "Agent workflow")
      (+test-telegram-wait #'+test-notify-relay--texts "the first")
      (should (= (length (+test-notify-relay--texts)) 1))
      (+test-telegram-wait (lambda () (= (length (+test-notify-relay--texts)) 2)) "the others")
      (should (equal (cadr (+test-notify-relay--texts))
                     "• Agent crew: bob (reviewer): looks good\n• Agent workflow: doom-a1b, build: the tests pass")))))

(ert-deftest notify-relay/from-a-session-its-session ()
  "A notification from a session (its :buffer): sent with that session, so
a reply to it goes there."
  (+test-notify-relay
    (let ((session (+test-buffer "Claude Agent @ shop")))
      (unwind-protect
          (progn
            (with-current-buffer session (setq major-mode 'agent-shell-mode))
            (+my/presence-set 'away)
            (+my/notify 'agent-shell-message "shop: done" :title "Claude" :buffer session)
            (+test-telegram-wait #'+test-notify-relay--texts "sent")
            (let ((handle (+test-telegram-wait
                           (lambda () (gethash (+my/telegram-bot--message-key nil (plist-get (+test-telegram-bot-last-sent) :message_id))
                                                     +my/telegram-bot--by-message))
                           "its handle")))
              (should (eq (plist-get (plist-get (gethash handle +my/telegram-bot--handles) :about) :session) session))
              ;; Its label on top, not its title.
              (should (string-match-p "\\`<b>🟣 Claude Agent @ shop\\( · [^<]+\\)?</b>\nshop: done\\'"
                                      (plist-get (+test-telegram-bot-last-sent) :text)))))
        (kill-buffer session)))))

;; ====== BACK AT EMACS ======

(ert-deftest notify-relay/back-at-emacs-what-went ()
  "Back: a notice in the buffer you're in, how much went, what waits;
\"Show\" lists them, each opening what it's about."
  (+test-notify-relay
    (let (shown opened)
      (+my/presence-set 'away)
      (+my/telegram-bot-send "Allow npm install?" :buttons '(("Allow")) :open (lambda () (setq opened t)))
      (+my/telegram-bot-mark-answered (+my/telegram-bot-send "A question" :buttons '(("Yes"))) 'telegram)
      (+my/telegram-bot-send "the tests pass")
      (cl-letf (((symbol-function '+my/banner-show) (lambda (id text &rest args) (push (list id text args) shown))))
        (+my/presence-set 'here))
      (should (equal (nth 1 (car shown)) "While you were away: 3 sent to Telegram, 1 answered there, 1 still waiting"))
      (should (equal (plist-get (nth 2 (car shown)) :type) 'warning))
      (save-window-excursion
        (+my/telegram-away-show)
        (with-current-buffer "*Telegram: while you were away*"
          (should (string-search "still waiting      Allow npm install?" (buffer-string)))
          (should (string-search "answered there     A question" (buffer-string)))
          (goto-char (point-min))
          (search-forward "Allow npm")
          (push-button)
          (should opened))
        (kill-buffer "*Telegram: while you were away*")))))

(ert-deftest notify-relay/nothing-went-nothing-said ()
  (+test-notify-relay
    (let (shown)
      (+my/presence-set 'away)
      (cl-letf (((symbol-function '+my/banner-show) (lambda (&rest args) (push args shown))))
        (+my/presence-set 'here))
      (should-not shown))))

;; ====== YOUR AGENT IS TOLD ======

(ert-deftest notify-relay/a-session-told-it-reaches-you ()
  "With the bot set up, a session is told what it asks reaches you on
Telegram while you're away; not without it."
  (+test-telegram-with
    (should-not (string-search "Telegram" (+my/agent-shell-presence-context)))
    (+test-telegram-bot-paired)
    (should (string-search "reach them on Telegram" (+my/agent-shell-presence-context)))))

(ert-deftest notify-relay/telegram-only-told ()
  "+my/telegram-control tell: what Telegram would answer goes as the rest,
told."
  (+test-notify-relay
    (+my/presence-set 'away)
    (let ((+my/telegram-control 'tell))
      (+my/notify 'agent-shell-permission "doom needs your permission: Bash" :title "Claude"))
    (+test-telegram-wait #'+test-notify-relay--texts "sent")
    (should (equal (+test-notify-relay--texts) '("Claude: doom needs your permission: Bash")))))
