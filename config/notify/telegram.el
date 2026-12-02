;;; $DOOMDIR/config/notify/telegram.el -*- lexical-binding: t; -*-
;; Notifications of Telegram (config/telegram.el). Loaded from config/notify.el.
;; A message telega would notify of, by telega's own rule
;; (`telega-notifications-msg-notify-p': its chat not muted on Telegram, which
;; your phone shares, or it mentions you; not seen; not open in a chat you're
;; looking at), of the kind its chat is: a private chat's, a mention of you
;; (or a reply to you) in a group, any other in a group or channel you haven't
;; muted. Never one of yours, nor one older than a minute (Emacs waking up
;; with a backlog). Who, where, what (the preview only if the chat shows
;; previews); a click shows the message in its chat.
;;
;; telega's own notifications (telega-notifications-mode: D-Bus, Linux only)
;; stay off: these are on macOS too.

(defvar telega-notifications-delay)
(defvar telega-inserter-for-msg-notification)
(declare-function telega-msg-chat "telega-msg")
(declare-function telega-msg-match-p "telega-match")
(declare-function telega-chat-match-p "telega-match")
(declare-function telega-chat-get "telega-chat")
(declare-function telega-chat-title "telega-chat")
(declare-function telega-chat--goto-msg "telega-chat")
(declare-function telega-chat-notification-setting "telega-notifications")
(declare-function telega-notifications-msg-notify-p "telega-notifications")
(declare-function telega-msg-sender "telega-msg")
(declare-function telega-msg-sender-title "telega-msg")
(declare-function telega-time-seconds "telega-util")

;; THE KINDS (see config/notify.el)
(+my/notify-define 'telegram-message "Telegram" "A Telegram message in a private chat")
(+my/notify-define 'telegram-mention "Telegram" "A Telegram message mentioning you, or replying to you, in a group")
(+my/notify-define 'telegram-chat "Telegram" "A Telegram message in a group or channel you haven't muted")

(defvar +my/notify-telegram-length 200
  "A notification's text at most: its message cut there.")

(defun +my/notify-telegram--kind (msg)
  "MSG's kind of notification: its chat's (see above)."
  (let ((chat (telega-msg-chat msg)))
    (cond ((telega-chat-match-p chat '(type private secret bot)) 'telegram-message)
          ((plist-get msg :contains_unread_mention) 'telegram-mention)
          (t 'telegram-chat))))

(defun +my/notify-telegram--what (msg)
  "What MSG says, as telega's notifications put it (a photo's caption, a
voice note's length...); else its text."
  (or (ignore-errors
        (with-temp-buffer
          (funcall telega-inserter-for-msg-notification msg)
          (buffer-substring-no-properties (point-min) (point-max))))
      (plist-get (plist-get (plist-get msg :content) :text) :text)
      ""))

(defun +my/notify-telegram--text (msg kind)
  "MSG as a notification of KIND says it: who, where (not for a private
chat), what (or that there's a message, when its chat shows no previews)."
  (let* ((chat (telega-msg-chat msg))
         (sender (or (ignore-errors (telega-msg-sender-title (telega-msg-sender msg)))
                     (telega-chat-title chat)))
         (what (if (telega-chat-notification-setting chat :show_preview)
                   (replace-regexp-in-string "[ \t\n]+" " " (string-trim (+my/notify-telegram--what msg)))
                 "a new message")))
    (format "%s%s: %s" sender
            (if (eq kind 'telegram-message) "" (format " in %s" (telega-chat-title chat)))
            (truncate-string-to-width what +my/notify-telegram-length nil nil "…"))))

(defun +my/notify-telegram--show (msg)
  "Notify of MSG if telega's rule still says so (seen meanwhile: not)."
  (when (telega-notifications-msg-notify-p msg)
    (let ((kind (+my/notify-telegram--kind msg))
          (chat-id (plist-get msg :chat_id))
          (msg-id (plist-get msg :id)))
      (+my/notify kind (+my/notify-telegram--text msg kind)
                  :action (lambda () (telega-chat--goto-msg (telega-chat-get chat-id) msg-id 'highlight))))))

(defun +my/notify-telegram--message (msg)
  "A message came in (in `telega-chat-post-message-hook'): notified, after
telega's delay (read on another device meanwhile: not), if it's one to."
  (unless (or (plist-get msg :is_outgoing)
              (telega-msg-match-p msg 'ignored)
              (> (- (telega-time-seconds) (plist-get msg :date)) 60))
    (if (> telega-notifications-delay 0)
        (run-with-timer telega-notifications-delay nil #'+my/notify-telegram--show msg)
      (+my/notify-telegram--show msg))))

(add-hook 'telega-chat-post-message-hook #'+my/notify-telegram--message)
