;;; $DOOMDIR/config/telegram/away.el -*- lexical-binding: t; -*-
;; Telegram while you're away (config/presence.el): back at Emacs, what went
;; meanwhile (config/telegram.el, WHILE YOU'RE AWAY). Loaded from
;; config/telegram.el.
;;
;; From the moment you're away (or quiet) to the one you're back, what the
;; bot sent you (config/telegram/bot.el) is counted: back, a notice in the
;; buffer you're in says how much went, how much you answered on Telegram,
;; and what still waits; "Show" lists them, each opening what it's about.

(defvar +my/telegram-answered-kinds nil
  "The kinds of notifications (config/notify.el) Telegram answers itself,
with buttons (a permission, a question: config/telegram/answers.el, crews',
workflows'): the relay (config/notify/relay.el) leaves them to it.")

(defvar +my/telegram-away--since nil
  "When you went away (`float-time'), while you are; nil while here.")

(defvar +my/telegram-away--last nil
  "What the bot sent while you were last away: (HANDLE . ENTRY) each.")

(defun +my/telegram-away--presence-h (old new)
  "Your presence changed (`+my/presence-change-functions'): away, counted
from now; back, what went said."
  (cond ((and (eq old 'here) (memq new '(away quiet)))
         (setq +my/telegram-away--since (float-time)))
        ((and (eq new 'here) +my/telegram-away--since)
         (let ((since +my/telegram-away--since))
           (setq +my/telegram-away--since nil)
           (when (fboundp '+my/telegram-bot-sent-since)
             (+my/telegram-away--summary (+my/telegram-bot-sent-since since)))))))

(add-hook '+my/presence-change-functions #'+my/telegram-away--presence-h)

(defun +my/telegram-away--waiting-p (entry)
  "Non-nil if ENTRY (a message sent) still waits for you: its buttons not
pressed, not answered in Emacs."
  (and (plist-get entry :values) (not (plist-get entry :answered))))

(defun +my/telegram-away-summary-text (sent)
  "SENT (what went, `+my/telegram-bot-sent-since') as the notice says it, or
nil if nothing went."
  (when sent
    (let ((answered (seq-count (lambda (s) (eq (plist-get (cdr s) :answered) 'telegram)) sent))
          (waiting (seq-count (lambda (s) (+my/telegram-away--waiting-p (cdr s))) sent)))
      (concat (format "While you were away: %d sent to Telegram" (length sent))
              (if (> answered 0) (format ", %d answered there" answered) "")
              (if (> waiting 0) (format ", %d still waiting" waiting) "")))))

(defun +my/telegram-away--summary (sent)
  "Back at Emacs: a notice of what went (SENT), in the buffer you're in."
  (setq +my/telegram-away--last sent)
  (when-let* ((text (+my/telegram-away-summary-text sent)))
    (with-current-buffer (window-buffer (selected-window))
      (+my/banner-show 'telegram-away text
                       :type (if (seq-some (lambda (s) (+my/telegram-away--waiting-p (cdr s))) sent) 'warning 'info)
                       :actions '(("Show" . +my/telegram-away-show))))))

(defun +my/telegram-away-show ()
  "What the bot sent while you were last away: each, when, and whether
it's answered; RET (or a click) on one opens what it's about."
  (interactive)
  (when (fboundp '+my/banner-close)
    (ignore-errors (+my/banner-close 'telegram-away)))
  (with-current-buffer (get-buffer-create "*Telegram: while you were away*")
    (let ((inhibit-read-only t))
      (erase-buffer)
      (insert (propertize "Sent to Telegram while you were away\n\n" 'face 'bold))
      (if (not +my/telegram-away--last)
          (insert "Nothing.\n")
        (pcase-dolist (`(,_handle . ,entry) +my/telegram-away--last)
          (let ((line (format "%s  %-18s %s"
                              (format-time-string "%H:%M" (plist-get entry :time))
                              (pcase (plist-get entry :answered)
                                ('telegram "answered there")
                                ('emacs "answered here")
                                (_ (if (plist-get entry :values) "still waiting" "told")))
                              (concat (if (plist-get entry :label) (format "%s: " (plist-get entry :label)) "")
                                      (car (split-string (or (plist-get entry :text) "") "\n")))))
                (open (plist-get entry :open)))
            (if open
                (insert-text-button line 'action (lambda (_) (funcall open)) 'follow-link t)
              (insert line))
            (insert "\n")))))
    (special-mode)
    (goto-char (point-min))
    (pop-to-buffer (current-buffer))))
