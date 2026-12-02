;;; $DOOMDIR/config/notify/relay.el -*- lexical-binding: t; -*-
;; While you're away, notifications to Telegram (config/notify.el, WHILE
;; YOU'RE AWAY). Loaded from config/notify.el.
;;
;; Every notification asked for comes here (`+my/notify-functions'). One of
;; `+my/notify-relay-kinds', while you're away (config/presence.el) and the
;; bot has you (config/telegram/bot.el), goes to Telegram: titled by its
;; agent, a press on it (in Emacs, once back) opening what it's about. Not
;; a kind Telegram answers itself, with buttons (`+my/telegram-answers-p',
;; config/telegram/answers.el). The first at once; more within
;; `+my/notify-relay-batch' seconds wait, then go together, one line each.

(defvar +my/notify-relay--pending nil
  "Waiting to go together: (TEXT OPEN SESSION), the latest first.")
(defvar +my/notify-relay--timer nil "The current window's end, while one is open.")

(defun +my/notify-relay-p (kind)
  "Non-nil if a notification of KIND goes to Telegram now."
  (and (memq kind +my/notify-relay-kinds)
       (not (and (fboundp '+my/telegram-answers-p) (+my/telegram-answers-p kind)))
       (fboundp '+my/presence) (eq (+my/presence) 'away)
       (fboundp '+my/telegram-bot-paired-p) (+my/telegram-bot-paired-p)))

(defun +my/notify-relay--text (kind text title)
  "How notification TEXT of KIND says it on Telegram: its title first."
  (format "%s: %s" (or title (car (alist-get kind +my/notify-kinds)) "Emacs") text))

(defun +my/notify-relay--open (plist)
  "What opens a notification's subject (its :action, else its :buffer), or nil."
  (let ((action (plist-get plist :action))
        (buffer (plist-get plist :buffer)))
    (cond (action action)
          ((buffer-live-p buffer) (lambda () (pop-to-buffer buffer))))))

(defun +my/notify-relay--session (plist)
  "The agent session a notification is from (its :buffer, a session), or
nil: a reply to it on Telegram goes to that session."
  (let ((buffer (plist-get plist :buffer)))
    (and (buffer-live-p buffer)
         (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'agent-shell-mode)
         buffer)))

(defun +my/notify-relay--h (kind text plist)
  "A notification asked for (in `+my/notify-functions'): to Telegram if it's
one to (`+my/notify-relay-p'), at once or with the window's others."
  (when (+my/notify-relay-p kind)
    (let ((line (+my/notify-relay--text kind text (plist-get plist :title)))
          (open (+my/notify-relay--open plist)))
      (if +my/notify-relay--timer
          (push (list line open (+my/notify-relay--session plist)) +my/notify-relay--pending)
        (+my/telegram-bot-send line :open open
                               :about (append (list :relayed kind)
                                              (when-let* ((session (+my/notify-relay--session plist)))
                                                (list :session session))))
        (setq +my/notify-relay--timer (run-at-time +my/notify-relay-batch nil #'+my/notify-relay--flush))))))

(defun +my/notify-relay--flush ()
  "The window's end: what waited goes, one message, and a new window opens;
nothing did (or you're back): the window closes."
  (setq +my/notify-relay--timer nil)
  (let ((pending (nreverse +my/notify-relay--pending)))
    (setq +my/notify-relay--pending nil)
    (when (and pending
               (fboundp '+my/presence) (eq (+my/presence) 'away)
               (fboundp '+my/telegram-bot-paired-p) (+my/telegram-bot-paired-p))
      (if (cdr pending)
          (+my/telegram-bot-send (mapconcat (lambda (entry) (concat "• " (car entry))) pending "\n")
                                 :about '(:relayed))
        (+my/telegram-bot-send (car (car pending)) :open (nth 1 (car pending))
                               :about (append '(:relayed) (and (nth 2 (car pending)) (list :session (nth 2 (car pending)))))))
      (setq +my/notify-relay--timer (run-at-time +my/notify-relay-batch nil #'+my/notify-relay--flush)))))

(add-hook '+my/notify-functions #'+my/notify-relay--h)
