;;; tests/unit/test-telegram-standin.el -*- lexical-binding: t; -*-
;; tests/helper-telegram.el, the stand-in Telegram, works as the other tests
;; rely on: telega started on its stand-in server, logged in (its chats
;; loaded) or through the login's steps, a message fed reaching telega,
;; telega's sends answered. (The bot's stand-in is Agent workspace
;; Telegram's, tested there.)

(+test-load "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar telega--auth-state)
(defvar telega--chats)

;; ====== TELEGA ======

(ert-deftest telegram-standin/telega-starts-logged-in ()
  "telega on the stand-in server, logged in: ready, its chats loaded and
in its root buffer."
  (+test-telegram-with
    (+test-telega-start)
    (should (equal telega--auth-state "Ready"))
    (should (equal (telega-chat-title (telega-chat-get 101)) "Alice"))
    (should (+my/telegram-standin-requests-of "setTdlibParameters"))
    (+test-telegram-wait (lambda () (with-current-buffer telega-root-buffer-name
                                      (string-search "Emacs people" (buffer-string))))
                         "the chat list")))

(ert-deftest telegram-standin/telega-chats-before-all-loaded ()
  "loadChats answered as TDLib answers it: the account's chats first, then
all loaded (404). telega's work once all its chats are fetched
\(`telega-chats-fetched-hook') sees every one of them (doom-ucdi: the 404
came first, the hook ran over none)."
  (+test-telegram-with
    (let* ((seen 'never)
           (hook (lambda ()
                   (setq seen (mapcar (lambda (chat) (plist-get chat :id))
                                      (hash-table-values telega--chats))))))
      (add-hook 'telega-chats-fetched-hook hook)
      (unwind-protect
          (progn
            (+test-telega-start)
            (+test-telegram-wait (lambda () (not (eq seen 'never))) "telega-chats-fetched-hook"))
        (remove-hook 'telega-chats-fetched-hook hook))
      (dolist (chat +my/telegram-standin-chats)
        (should (member (plist-get chat :id) seen))))))

(ert-deftest telegram-standin/telega-login-steps ()
  "Not logged in: the phone number, the code, the two-step password, as
TDLib asks for them, then ready."
  (+test-telegram-with
    (setq +my/telegram-standin-auth "WaitPhoneNumber"
          +my/telegram-standin-password "secret")
    (let ((asked nil))
      (cl-letf (((symbol-function 'read-string)
                 (lambda (prompt &rest _) (push prompt asked)
                   (if (string-search "phone" prompt) "+15550000" "12345")))
                ((symbol-function 'password-read) (lambda (prompt &rest _) (push prompt asked) "secret"))
                ((symbol-function 'executable-find) (lambda (program &rest _) (unless (equal program "qrencode") program))))
        (+test-telega-start)
        (+test-telegram-wait (lambda () (equal telega--auth-state "Ready")) "logged in"))
      (should (equal (plist-get (car (+my/telegram-standin-requests-of "setAuthenticationPhoneNumber")) :phone_number)
                     "+15550000"))
      (should (equal (plist-get (car (+my/telegram-standin-requests-of "checkAuthenticationCode")) :code) "12345"))
      (should (equal (plist-get (car (+my/telegram-standin-requests-of "checkAuthenticationPassword")) :password) "secret"))
      (should (= (length asked) 3)))))

(ert-deftest telegram-standin/telega-messages-in-and-out ()
  "A message fed reaches telega (its chat's last message); one telega sends
is answered, kept in the history, recorded."
  (+test-telegram-with
    (+test-telega-start)
    (let ((message (+my/telegram-standin-message 101 "Ping from Alice" :sender 101)))
      (+test-telegram-wait (lambda () (equal (plist-get (plist-get (telega-chat-get 101) :last_message) :id)
                                             (plist-get message :id)))
                           "the last message"))
    (telega--sendMessage (telega-chat-get 101) (list :@type "inputMessageText"
                                                    :text (list :@type "formattedText" :text "Pong" :entities [])))
    (+test-telegram-settle)
    (should (equal (plist-get (plist-get (plist-get (car (+my/telegram-standin-requests-of "sendMessage")) :input_message_content)
                                         :text)
                              :text)
                   "Pong"))
    (should (equal (plist-get (plist-get (plist-get (car (alist-get 101 +my/telegram-standin-messages)) :content) :text) :text)
                   "Pong"))))

(ert-deftest telegram-standin/telega-reads-any-character ()
  "A message past ASCII (a crew's \"·\", a list's \"•\", an emoji) reaches
telega as it was, as from telega-server (its \\uXXXX escapes), not as its
bytes."
  (+test-telegram-with
    (+test-telega-start)
    (let ((text "crew · shop: • done 🟣"))
      (+my/telegram-standin-message 101 text :sender 101)
      (+test-telegram-wait (lambda () (equal (plist-get (plist-get (plist-get (plist-get (telega-chat-get 101) :last_message)
                                                                               :content)
                                                                    :text)
                                                         :text)
                                              text))
                           "the text as it was"))))
