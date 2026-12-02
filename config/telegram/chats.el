;;; $DOOMDIR/config/telegram/chats.el -*- lexical-binding: t; -*-
;; Telegram's chat list and chats in panes (config/telegram.el, CHATS).
;; Loaded from config/telegram.el.

(defvar telega-root-buffer-name)
(declare-function telega "telega")
(declare-function telega-server-live-p "telega-server")
(declare-function telega-completing-read-chat "telega-completions")
(declare-function telega-chat--pop-to-buffer "telega-chat")
(declare-function evil-insert-state "evil-states")

;; THE CHAT LIST
(defun +my/telegram-open ()
  "Telegram's chat list (SPC o m), in its pane: a new one, where tiling puts
it, or the one showing it already. telega started first if it isn't (its
server not installed: said, with the way to install it)."
  (interactive)
  (require 'telega)
  (telega t)
  (pop-to-buffer telega-root-buffer-name))

;; A CHAT BY NAME
(defun +my/telegram-open-chat ()
  "A chat picked by name (SPC o M), shown. telega not running yet: started,
its chat list shown, to pick from once it's loaded."
  (interactive)
  (require 'telega)
  (if (not (telega-server-live-p))
      (progn (+my/telegram-open)
             (message "Telegram is starting: SPC o M again once its chats are there"))
    (telega-chat--pop-to-buffer (telega-completing-read-chat "Chat: "))))

;; WRITING
(defun +my/telegram-write ()
  "Write at the chat's prompt (A, on a message too): its end, in insert state."
  (interactive)
  (goto-char (point-max))
  (evil-insert-state))
