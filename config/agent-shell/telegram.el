;;; $DOOMDIR/config/agent-shell/telegram.el -*- lexical-binding: t; -*-
;; A Telegram message into your agent's prompt (see TELEGRAM FOR THE AGENT in
;; config/agent-shell.el): C-c C-t or SPC m a on it in a chat, or on the
;; messages marked there. Loaded from config/agent-shell.el.

(declare-function agent-shell--shell-buffer "agent-shell")
(declare-function agent-shell-insert "agent-shell")
(declare-function telega-msg-at "telega-msg")
(declare-function telega-msg-chat "telega-msg")
(declare-function telega-msg-get "telega-msg")
(declare-function telega-msg-sender "telega-msg")
(declare-function telega-msg-sender-title "telega-msg")
(declare-function telega-msg--content-file "telega-msg")
(declare-function telega-file--downloaded-p "telega-core")
(declare-function telega-file--path "telega-core")
(declare-function telega-chat-title "telega-chat")
(declare-function telega-chat-match-p "telega-match")
(declare-function telega--getMessageLink "telega-tdlib")
(declare-function telega--getMessage "telega-tdlib")

(defun +my/agent-shell-telegram--time (msg)
  (format-time-string "%Y-%m-%d %H:%M" (seconds-to-time (or (plist-get msg :date) 0))))

(defun +my/agent-shell-telegram--quote (text)
  "TEXT quoted, as Markdown: each line after \"> \"."
  (mapconcat (lambda (line) (concat "> " line)) (split-string (string-trim text) "\n") "\n"))

(defun +my/agent-shell-telegram--sender (msg)
  (or (ignore-errors (telega-msg-sender-title (telega-msg-sender msg)))
      "someone"))

(defun +my/agent-shell-telegram--link (msg)
  "MSG's link, where Telegram has one (a group's or channel's), or nil."
  (when (telega-chat-match-p (telega-msg-chat msg) '(type supergroup channel))
    (let ((link (ignore-errors (telega--getMessageLink msg))))
      (and (stringp link) (string-prefix-p "https://" link) link))))

(defun +my/agent-shell-telegram--file (msg)
  "MSG's file, as the prompt says it: its path once downloaded, else how to
get it; nil if it has none."
  (when-let* ((file (ignore-errors (telega-msg--content-file msg))))
    (if (telega-file--downloaded-p file)
        (format "Its file: %s" (telega-file--path file))
      "Its file isn't downloaded yet (S on it in the chat saves it to Downloads).")))

(defun +my/agent-shell-telegram--message (chat id)
  "CHAT's message ID: from telega's cache, else asked of TDLib; nil if it's
gone."
  (or (ignore-errors (telega-msg-get chat id))
      (let ((msg (ignore-errors (telega--getMessage (plist-get chat :id) id))))
        (and (equal (plist-get msg :@type) "message") msg))))

(defun +my/agent-shell-telegram--text (msg)
  "MSG as it goes into the prompt: who, where (not for a private chat),
when, its link; its text quoted; its file; the message it replies to."
  (let* ((chat (telega-msg-chat msg))
         (private (telega-chat-match-p chat '(type private secret bot)))
         (reply-to (plist-get msg :reply_to))
         (original (and reply-to
                        (equal (plist-get reply-to :chat_id) (plist-get msg :chat_id))
                        (+my/agent-shell-telegram--message chat (plist-get reply-to :message_id))))
         (file (+my/agent-shell-telegram--file msg)))
    (concat (format "Telegram message from %s%s, %s%s:\n\n"
                    (+my/agent-shell-telegram--sender msg)
                    (if private "" (format " in %s" (telega-chat-title chat)))
                    (+my/agent-shell-telegram--time msg)
                    (if-let* ((link (+my/agent-shell-telegram--link msg))) (format " (%s)" link) ""))
            (+my/agent-shell-telegram--quote (+my/telegram-message-text msg))
            "\n"
            (if file (concat "\n" file "\n") "")
            (if original
                (format "\nIn reply to %s, %s:\n\n%s\n"
                        (+my/agent-shell-telegram--sender original)
                        (+my/agent-shell-telegram--time original)
                        (+my/agent-shell-telegram--quote (+my/telegram-message-text original)))
              ""))))

(defun +my/agent-shell-telegram--messages-here ()
  "The messages marked in this chat (oldest first), else the one at point;
nil if none."
  (or (sort (copy-sequence (bound-and-true-p telega-chatbuf--marked-messages))
            (lambda (a b) (< (plist-get a :date) (plist-get b :date))))
      (when-let* ((msg (and (derived-mode-p 'telega-chat-mode) (telega-msg-at (point)))))
        (list msg))))

(defun +my/agent-shell-telegram--session ()
  "The session the messages go to: the project's here, else the one used
last; an error if there's none."
  (require 'agent-shell)
  (or (agent-shell--shell-buffer :no-create t :no-error t)
      (seq-find (lambda (buffer) (with-current-buffer buffer (derived-mode-p 'agent-shell-mode)))
                (buffer-list))
      (user-error "No agent session: SPC o c starts one")))

(defun +my/agent-shell-telegram-send ()
  "The Telegram message at point, or the messages marked in the chat, into
the prompt of your agent's session (see TELEGRAM FOR THE AGENT in
config/agent-shell.el); not sent."
  (interactive)
  (let ((messages (or (+my/agent-shell-telegram--messages-here)
                      (user-error "No Telegram message here"))))
    (agent-shell-insert :text (mapconcat #'+my/agent-shell-telegram--text messages "\n")
                        :shell-buffer (+my/agent-shell-telegram--session))))
