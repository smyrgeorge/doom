;;; tests/unit/test-agent-shell-telegram.el -*- lexical-binding: t; -*-
;; config/agent-shell/telegram.el, on the stand-in Telegram
;; (tests/helper-telegram.el): a message into the agent's prompt, not sent:
;; who, where (not for a private chat), when, its link (a group's), its text
;; quoted, the message it replies to; the messages marked in a chat, oldest
;; first; to the project's session, else the one used last; none: said. The
;; keys.

(+test-load "config/agent-shell" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +test-agent-shell-telegram--inserted nil
  "What `agent-shell-insert' was asked: (TEXT . SHELL), latest first.")

(defmacro +test-agent-shell-telegram (&rest body)
  "BODY on the stand-in Telegram, telega started, a session buffer
\(`session') the project's, what goes into prompts recorded."
  (declare (indent 0))
  `(+test-telegram-with
     ;; agent-shell loaded first: its functions stood in for would be its own
     ;; again once it loaded.
     (require 'agent-shell)
     (+test-telega-start)
     (let ((+test-agent-shell-telegram--inserted nil)
           (session (+test-buffer "Claude Agent @ project")))
       (cl-letf (((symbol-function 'agent-shell--shell-buffer) (lambda (&rest _) session))
                 ((symbol-function 'agent-shell-insert)
                  (cl-function (lambda (&key text shell-buffer &allow-other-keys)
                                 (push (cons text shell-buffer) +test-agent-shell-telegram--inserted)))))
         (unwind-protect (progn ,@body)
           (kill-buffer session))))))

(defun +test-agent-shell-telegram--time (msg)
  (format-time-string "%Y-%m-%d %H:%M" (seconds-to-time (plist-get msg :date))))

;; ====== WHAT GOES INTO THE PROMPT ======

(ert-deftest agent-shell-telegram/a-private-chat-s-message ()
  (+test-agent-shell-telegram
    (let ((msg (+my/telegram-standin-message 101 "The build is red\nsince this morning" :sender 101)))
      (should (equal (+my/agent-shell-telegram--text msg)
                     (format "Telegram message from Alice, %s:\n\n> The build is red\n> since this morning\n"
                             (+test-agent-shell-telegram--time msg)))))))

(ert-deftest agent-shell-telegram/a-group-s-reply-with-its-link ()
  "A group's message: where, its link (TDLib's), the message it replies to
\(asked of TDLib when telega hasn't it)."
  (+test-agent-shell-telegram
    (let* ((original (+my/telegram-standin-message -1001 "I deployed v2" :sender 101))
           (msg (+my/telegram-standin-message -1001 "It broke the login page" :sender 102
                                      :reply-to (plist-get original :id))))
      (push '("getMessageLink" . (:@type "messageLink" :link "https://t.me/c/1001/42" :is_public nil))
            +my/telegram-standin-replies)
      (let ((text (+my/agent-shell-telegram--text msg)))
        (should (string-prefix-p (format "Telegram message from Bob in Emacs people, %s (https://t.me/c/1001/42):\n\n> It broke the login page\n"
                                         (+test-agent-shell-telegram--time msg))
                                 text))
        (should (string-search (format "\nIn reply to Alice, %s:\n\n> I deployed v2\n"
                                       (+test-agent-shell-telegram--time original))
                               text))))))

;; ====== INTO THE PROMPT ======

(ert-deftest agent-shell-telegram/the-message-at-point ()
  "The message at point, into the project's session's prompt."
  (+test-agent-shell-telegram
    (let ((msg (+my/telegram-standin-message 101 "Look at this" :sender 101)))
      (with-temp-buffer
        (cl-letf (((symbol-function 'telega-msg-at) (lambda (&rest _) msg))
                  ((symbol-function 'derived-mode-p) (lambda (&rest modes) (memq 'telega-chat-mode modes))))
          (+my/agent-shell-telegram-send)))
      (should (string-search "> Look at this" (caar +test-agent-shell-telegram--inserted)))
      (should (eq (cdar +test-agent-shell-telegram--inserted) session)))))

(ert-deftest agent-shell-telegram/the-messages-marked ()
  "Messages marked in the chat: all of them, oldest first, one prompt."
  (+test-agent-shell-telegram
    (let ((first (+my/telegram-standin-message 101 "First" :sender 101 :date 1000))
          (second (+my/telegram-standin-message 101 "Second" :sender 101 :date 2000)))
      (with-temp-buffer
        (setq-local telega-chatbuf--marked-messages (list second first))
        (+my/agent-shell-telegram-send))
      (let ((text (caar +test-agent-shell-telegram--inserted)))
        (should (< (string-search "> First" text) (string-search "> Second" text)))))))

(ert-deftest agent-shell-telegram/the-session-used-last-or-none ()
  "No session in the project: the one used last; none at all: said."
  (+test-agent-shell-telegram
    (let ((other (+test-buffer "Claude Agent @ elsewhere")))
      (with-current-buffer other (setq major-mode 'agent-shell-mode))
      (unwind-protect
          (cl-letf (((symbol-function 'agent-shell--shell-buffer) #'ignore))
            (should (eq (+my/agent-shell-telegram--session) other)))
        (kill-buffer other))
      (cl-letf (((symbol-function 'agent-shell--shell-buffer) #'ignore))
        (should-error (+my/agent-shell-telegram--session) :type 'user-error)))))

(ert-deftest agent-shell-telegram/no-message-here ()
  (+test-agent-shell-telegram
    (with-temp-buffer
      (should-error (+my/agent-shell-telegram-send) :type 'user-error))))

;; ====== THE KEYS ======

(ert-deftest agent-shell-telegram/keys ()
  "C-c C-t and SPC m a in a chat (C-c C-a is telega's: attach)."
  (require 'telega-chat)
  (should (eq (lookup-key telega-chat-mode-map (kbd "C-c C-t")) #'+my/agent-shell-telegram-send))
  (should (eq (lookup-key telega-chat-mode-map (kbd "C-c C-a")) #'telega-chatbuf-attach)))
