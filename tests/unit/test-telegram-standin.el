;;; tests/unit/test-telegram-standin.el -*- lexical-binding: t; -*-
;; tests/helper-telegram.el, the stand-in Telegram, works as the other tests
;; rely on: the Bot API's calls answered later, getUpdates held until an
;; update is fed, errors on demand, an unknown method failing the test;
;; telega started on its stand-in server, logged in (its chats loaded) or
;; through the login's steps, a message fed reaching telega, telega's sends
;; answered.

(+test-load "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +my/telegram-bot-http-function)
(defvar telega--auth-state)
(defvar telega--chats)

(defun +test-telegram-standin--call (method &optional params)
  "Call METHOD with PARAMS through the Bot API's function; its response."
  (let (response (done nil))
    (funcall +my/telegram-bot-http-function method params
             (lambda (r) (setq response r done t)))
    (+test-telegram-wait (lambda () done) method)
    response))

;; ====== THE BOT API ======

(ert-deftest telegram-standin/bot-answers-later ()
  "Answered after the call returns (as curl's would), recorded."
  (+test-telegram-with
    (let (response)
      (funcall +my/telegram-bot-http-function "getMe" nil (lambda (r) (setq response r)))
      (should-not response)
      (+test-telegram-wait (lambda () response))
      (should (equal response (list :ok t :result +test-telegram-bot-me)))
      (should (equal +test-telegram-bot-calls '(("getMe")))))))

(ert-deftest telegram-standin/bot-long-polling ()
  "getUpdates waits for an update; fed, it's answered with it; an offset
past it, never again."
  (+test-telegram-with
    (let (response)
      (funcall +my/telegram-bot-http-function "getUpdates" '(:offset 0 :timeout 50)
               (lambda (r) (setq response r)))
      (+test-telegram-settle)
      (should-not response)
      (should (+test-telegram-bot-polling-p))
      (let ((update (+test-telegram-bot-message "hello")))
        (+test-telegram-wait (lambda () response))
        (should (equal (plist-get response :result) (list update)))
        (should (equal (plist-get (plist-get (car (plist-get response :result)) :message) :text) "hello"))
        (setq response nil)
        (+test-telegram-bot-message "again")
        (should (equal (mapcar (lambda (u) (plist-get (plist-get u :message) :text))
                               (plist-get (+test-telegram-standin--call
                                           "getUpdates" (list :offset (1+ (plist-get update :update_id))))
                                          :result))
                       '("again")))))))

(ert-deftest telegram-standin/bot-sends-replies-and-presses ()
  "A message sent gets an id; a reply to it, a button pressed on it, carry
it."
  (+test-telegram-with
    (let* ((sent (plist-get (+test-telegram-standin--call
                             "sendMessage" '(:chat_id 4242 :text "Allow?"
                                                      :reply_markup (:inline_keyboard [[(:text "Yes" :callback_data "y")]])))
                            :result))
           (id (plist-get sent :message_id)))
      (should (integerp id))
      (should (equal (plist-get (+test-telegram-bot-last-sent) :text) "Allow?"))
      (let ((reply (+test-telegram-bot-message "no" :reply-to id))
            (press (+test-telegram-bot-press "y" id)))
        (should (equal (plist-get (plist-get (plist-get reply :message) :reply_to_message) :message_id) id))
        (should (equal (plist-get (plist-get press :callback_query) :data) "y"))
        (should (equal (plist-get (plist-get (plist-get press :callback_query) :message) :message_id) id))))))

(ert-deftest telegram-standin/bot-errors-on-demand ()
  "A reply set for a method: once (a revoked token), or always (a function);
the network down: no response."
  (+test-telegram-with
    (push '("getMe" . (:ok nil :error_code 401 :description "Unauthorized")) +test-telegram-bot-replies)
    (should (equal (plist-get (+test-telegram-standin--call "getMe") :error_code) 401))
    (should (plist-get (+test-telegram-standin--call "getMe") :ok))
    (push '("getMe" . network-error) +test-telegram-bot-replies)
    (should-not (+test-telegram-standin--call "getMe"))))

(ert-deftest telegram-standin/bot-unknown-method-fails-the-test ()
  (let ((result (ert-run-test (make-ert-test :body (lambda ()
                                                     (+test-telegram-with
                                                       (+test-telegram-standin--call "launchRocket")))))))
    (should (ert-test-failed-p result))))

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
