;;; $DOOMDIR/config/telegram/modeline.el -*- lexical-binding: t; -*-
;; Telegram's unread count in the mode line (config/telegram.el,
;; NOTIFICATIONS AND THE MODE LINE). Loaded from config/telegram.el.
;;
;; Worked out when telega's counts change (TDLib's updates of the unread
;; chats, of a chat's mentions; telega ready, its chats fetched), not as the
;; mode line is drawn; gone once telega is killed. telega's own (telega-mode-line-mode) stays
;; off: this one in this config's way, as the other apps'.

(defvar telega--unread-chat-count)
(defvar telega--chats)
(declare-function telega-server-live-p "telega-server")
(declare-function telega-filter-chats "telega-filter")

(defvar +my/telegram--mode-line ""
  "What the mode line shows of Telegram (see above).")
(put '+my/telegram--mode-line 'risky-local-variable t)

(defun +my/telegram--unread-counts ()
  "(CHATS MENTIONS): the chats with unread messages, not muted; those with
mentions of you unread."
  (list (or (plist-get telega--unread-chat-count :unread_unmuted_count) 0)
        ;; All its chats (telega's `telega-chats-list', a macro).
        (length (telega-filter-chats (hash-table-values telega--chats) '(mention)))))

(defun +my/telegram-update-mode-line (&rest _)
  "Work out Telegram's part of the mode line again (see above)."
  (setq +my/telegram--mode-line
        (if (not (and +my/telegram-mode-line (featurep 'telega) (telega-server-live-p)))
            ""
          (pcase-let ((`(,chats ,mentions) (+my/telegram--unread-counts)))
            (let ((parts (delq nil (list (and (> mentions 0) (propertize (format "@%d" mentions) 'face 'warning))
                                         (and (> chats 0) (format "%d" chats))))))
              (if (not parts)
                  ""
                (propertize (concat " Telegram " (string-join parts " ") " ")
                            'help-echo "Telegram: chats unread (not muted), mentions of you (mouse-1: the chat list)"
                            'mouse-face 'mode-line-highlight
                            'local-map (make-mode-line-mouse-map 'mouse-1 #'+my/telegram-open)))))))
  (force-mode-line-update t))

(dolist (event '(telega--on-updateUnreadChatCount telega--on-updateChatUnreadMentionCount))
  (advice-add event :after #'+my/telegram-update-mode-line))
(dolist (hook '(telega-ready-hook telega-chats-fetched-hook))
  (add-hook hook #'+my/telegram-update-mode-line))

(defun +my/telegram--mode-line-off-h ()
  "telega killed (`telega-kill-hook'): its part of the mode line gone at once.
Not worked out again: its server's process, just killed, still counts as
running then (Emacs sees it exit later), and the counts were kept."
  (setq +my/telegram--mode-line "")
  (force-mode-line-update t))

(add-hook 'telega-kill-hook #'+my/telegram--mode-line-off-h)

(unless (memq '+my/telegram--mode-line global-mode-string)
  (setq global-mode-string (append global-mode-string '(+my/telegram--mode-line))))
