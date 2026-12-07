;;; $DOOMDIR/examples/telegram.el -*- lexical-binding: t; -*-
;; Example: Telegram in Emacs (config/telegram.el, docs/telegram.md). M-x
;; +my/example-telegram runs telega on a made-up account, offline: no login,
;; nothing sent to Telegram (its server is examples/telegram/stand-in.el's;
;; your session, its keyring entries and a telega of yours are left alone).
;; It opens the chat list (as SPC o m does, here in the window you're in),
;; and beside it the chat with your bot, where an agent's permission waits
;; with its buttons, as it reaches you while you're away; a moment later
;; Maya's message arrives (its notification while Emacs isn't in front, the
;; mode line's count). Try: RET on another chat, C-j / C-k its messages, r on
;; one to reply, i to write. Closing the chat list ends it.

(defvar telega-root-buffer-name)
(defvar telega-ready-hook)
(declare-function telega "telega")
(declare-function telega-server-live-p "telega-server")
(declare-function telega-server--proc "telega-server")
(declare-function telega-chat-get "telega-chat")
(declare-function telega-chat--pop-to-buffer "telega-chat")
(declare-function telega-chatbuf--get-create "telega-chat")

;; ====== THE ACCOUNT ======

(defconst +my/example-telegram--bot-id 777001 "The example's bot (its chat's id too).")

(defun +my/example-telegram--account ()
  "The example's account, for the stand-in: its users, chats and messages."
  (let* ((bot (append (+my/telegram-standin-user +my/example-telegram--bot-id "Emacs" "my_emacs_bot")
                      '(:type (:@type "userTypeBot" :can_join_groups nil :can_read_all_group_messages nil
                                      :is_inline nil :inline_query_placeholder ""))))
         (now (truncate (float-time)))
         (permission (append (+my/telegram-standin-new-message
                              +my/example-telegram--bot-id
                              "Claude Agent @ shop wants your permission: Bash\n\nnpm install"
                              :sender +my/example-telegram--bot-id :date (- now 60))
                             (list :reply_markup
                                   (list :@type "replyMarkupInlineKeyboard"
                                         :rows (vector (vconcat (mapcar (lambda (label)
                                                                          (list :@type "inlineKeyboardButton" :text label
                                                                                :type (list :@type "inlineKeyboardButtonTypeCallback"
                                                                                            :data (base64-encode-string label))))
                                                                        '("Allow" "Always" "Reject")))))))))
    (setq +my/telegram-standin-users (list bot
                                           (+my/telegram-standin-user 201 "Maya" "maya")
                                           (+my/telegram-standin-user 202 "Leo" "leo"))
          +my/telegram-standin-chats
          (list (+my/telegram-standin-chat +my/example-telegram--bot-id "Emacs" :user-id +my/example-telegram--bot-id
                                           :order 400 :unread 1)
                (+my/telegram-standin-chat 201 "Maya" :user-id 201 :order 300)
                (+my/telegram-standin-chat -1002 "Emacs people" :type 'group :order 200 :unread 3)
                (+my/telegram-standin-chat 202 "Leo" :user-id 202 :order 100))
          +my/telegram-standin-messages
          (list (cons +my/example-telegram--bot-id
                      (list permission
                            (+my/telegram-standin-new-message +my/example-telegram--bot-id
                                                              "Claude Agent @ shop: the tests pass"
                                                              :sender +my/example-telegram--bot-id :date (- now 600))))
                (cons 201 (list (+my/telegram-standin-new-message 201 "Lunch at one?" :sender 201 :date (- now 3600))))
                (cons -1002 (list (+my/telegram-standin-new-message -1002 "Who's tried telega's new dashboard?"
                                                                    :sender 202 :date (- now 900))))
                (cons 202 (list (+my/telegram-standin-new-message 202 "Sent you the slides" :sender 202
                                                                  :date (- now 86400))))))))

;; ====== RUNNING IT ======

(defvar +my/example-telegram--ready nil "Non-nil once it's drawn (the screenshots wait).")

(defun +my/example-telegram-ready ()
  "Non-nil once the example's chats are shown."
  +my/example-telegram--ready)

(defun +my/example-telegram--wait (predicate seconds)
  "Wait until PREDICATE is non-nil, SECONDS at most; its value."
  (let ((end (+ (float-time) seconds)) value)
    (while (and (not (setq value (funcall predicate))) (< (float-time) end))
      (accept-process-output nil 0.05))
    value))

(defun +my/example-telegram--end ()
  "The example closed (its chat list): its stand-in off, the database's
encryption (keyring) back on."
  (+my/telegram-standin-off)
  (add-hook 'telega-ready-hook #'+my/telegram--encrypt-database-h))

(defun +my/example-telegram--closed ()
  "Its chat list killed: its stand-in server to stop without a word, then
`+my/example-telegram--end'. telega kills its server after this (its chat
list's own hook, `telega-root--killed', runs after this one): its sentinel
said \"[1]telega-server: hangup\" a moment later, over what came next (the
next example's words in the echo area)."
  (when-let* ((proc (telega-server--proc)))
    (set-process-sentinel proc #'ignore))
  (+my/example-telegram--end))

(defun +my/example-telegram ()
  "Telegram on a made-up account, offline (see examples/telegram.el)."
  (interactive)
  (require 'telega)
  (when (telega-server-live-p)
    (user-error "telega is running: the example needs it to itself (M-x telega-kill, then again)"))
  (load (expand-file-name "telegram/stand-in" +my/examples-dir) nil t)
  (setq +my/example-telegram--ready nil)
  (+my/telegram-standin--reset)
  (+my/example-telegram--account)
  ;; Your keyring left alone: no key made for a made-up database.
  (remove-hook 'telega-ready-hook #'+my/telegram--encrypt-database-h)
  (+my/telegram-standin-on)
  (+my/example-alone)
  ;; Started from the temp folder: telega's server's buffer takes the
  ;; current one's folder, which needn't be there (an example's own).
  (let ((default-directory temporary-file-directory))
    (telega t))
  ;; The chat list in the window you're in (the example's), its chat in a
  ;; pane beside it.
  (switch-to-buffer telega-root-buffer-name)
  (unless (+my/example-telegram--wait (lambda () (telega-chat-get +my/example-telegram--bot-id 'offline)) 10)
    (+my/example-telegram--end)
    (user-error "The example's chats didn't come"))
  (with-current-buffer telega-root-buffer-name
    (add-hook 'kill-buffer-hook #'+my/example-telegram--closed nil t))
  (let ((chat (telega-chat--pop-to-buffer (telega-chat-get +my/example-telegram--bot-id))))
    ;; Ready once its history is shown (it comes after the chat opens).
    (+my/example-telegram--wait (lambda () (with-current-buffer chat
                                             (string-search "npm install" (buffer-string))))
                                10))
  (setq +my/example-telegram--ready t)
  (message "Telegram, offline: a made-up account. Closing the chat list ends it.")
  (run-at-time 2 nil (lambda ()
                       (when +my/telegram-standin--on
                         (+my/telegram-standin-message 201 "Are you joining the call? Leo's sharing the demo"
                                                       :sender 201)))))
