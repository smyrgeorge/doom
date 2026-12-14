;;; $DOOMDIR/config/telegram/modeline.el -*- lexical-binding: t; -*-
;; Telegram's unread count in the mode line (config/telegram.el,
;; NOTIFICATIONS AND THE MODE LINE). Loaded from config/telegram.el.
;;
;; Worked out when telega's counts change (TDLib's updates of the unread
;; chats, of a chat's mentions; telega ready, its chats fetched), not as the
;; mode line is drawn; the mode lines redrawn only when its text changed;
;; gone once telega is killed. telega's own (telega-mode-line-mode) stays
;; off: this one in this config's way, as the other apps'.

(defvar telega--unread-chat-count)
(defvar telega--chats)
(declare-function telega-server-live-p "telega-server")

(defvar +my/telegram--mode-line ""
  "What the mode line shows of Telegram (see above).")
(put '+my/telegram--mode-line 'risky-local-variable t)

;; The chats mentioning you: counted over all of telega's chats once (telega
;; ready, its chats fetched), then kept from each update of a chat's mentions
;; (and each chat telega gets later), not counted again over all chats.
(defvar +my/telegram--mention-chats (make-hash-table)
  "The chats with mentions of you unread: their ids (see above).")

(defun +my/telegram--mention-chat (id mentions)
  "Chat ID has MENTIONS of you unread (nil: none)."
  (if (and mentions (> mentions 0))
      (puthash id t +my/telegram--mention-chats)
    (remhash id +my/telegram--mention-chats)))

(defun +my/telegram--unread-counts ()
  "(CHATS MENTIONS): the chats with unread messages, not muted; those with
mentions of you unread."
  (list (or (plist-get telega--unread-chat-count :unread_unmuted_count) 0)
        (hash-table-count +my/telegram--mention-chats)))

(defun +my/telegram-update-mode-line (&rest _)
  "Work out Telegram's part of the mode line again (see above): the mode
lines redrawn only when it changed."
  (let ((text (if (not (and +my/telegram-mode-line (featurep 'telega) (telega-server-live-p)))
                  ""
                (pcase-let ((`(,chats ,mentions) (+my/telegram--unread-counts)))
                  (let ((parts (delq nil (list (and (> mentions 0) (propertize (format "@%d" mentions) 'face 'warning))
                                               (and (> chats 0) (format "%d" chats))))))
                    (if (not parts)
                        ""
                      (propertize (concat " Telegram " (string-join parts " ") " ")
                                  'help-echo "Telegram: chats unread (not muted), mentions of you (mouse-1: the chat list)"
                                  'mouse-face 'mode-line-highlight
                                  'local-map (make-mode-line-mouse-map 'mouse-1 #'+my/telegram-open))))))))
    (unless (equal text +my/telegram--mode-line)
      (setq +my/telegram--mode-line text)
      (force-mode-line-update t))))

(defun +my/telegram--count-mentions-h (&rest _)
  "telega ready, its chats fetched: the chats mentioning you counted over
all its chats, then the mode line (see above)."
  (clrhash +my/telegram--mention-chats)
  (maphash (lambda (id chat) (+my/telegram--mention-chat id (plist-get chat :unread_mention_count)))
           telega--chats)
  (+my/telegram-update-mode-line))

(defun +my/telegram--mentions-a (event &rest _)
  "A chat's mentions of you changed (EVENT, TDLib's update): that chat
alone, then the mode line (see above)."
  (+my/telegram--mention-chat (plist-get event :chat_id) (plist-get event :unread_mention_count))
  (+my/telegram-update-mode-line))

(defun +my/telegram--new-chat-h (chat)
  "telega got CHAT (`telega-chat-created-hook'): counted if it mentions you."
  (let ((mentions (plist-get chat :unread_mention_count)))
    (when (and mentions (> mentions 0))
      (+my/telegram--mention-chat (plist-get chat :id) mentions)
      (+my/telegram-update-mode-line))))

(advice-add 'telega--on-updateUnreadChatCount :after #'+my/telegram-update-mode-line)
(advice-add 'telega--on-updateChatUnreadMentionCount :after #'+my/telegram--mentions-a)
(dolist (hook '(telega-ready-hook telega-chats-fetched-hook))
  (add-hook hook #'+my/telegram--count-mentions-h))
(add-hook 'telega-chat-created-hook #'+my/telegram--new-chat-h)

(defun +my/telegram--mode-line-off-h ()
  "telega killed (`telega-kill-hook'): its part of the mode line gone at once.
Not worked out again: its server's process, just killed, still counts as
running then (Emacs sees it exit later), and the counts were kept. The chats
mentioning you forgotten: counted again once it runs again."
  (clrhash +my/telegram--mention-chats)
  (setq +my/telegram--mode-line "")
  (force-mode-line-update t))

(add-hook 'telega-kill-hook #'+my/telegram--mode-line-off-h)

(unless (memq '+my/telegram--mode-line global-mode-string)
  (setq global-mode-string (append global-mode-string '(+my/telegram--mode-line))))
