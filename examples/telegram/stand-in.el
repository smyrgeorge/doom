;;; $DOOMDIR/examples/telegram/stand-in.el -*- lexical-binding: t; -*-
;; A stand-in Telegram account for telega (config/telegram.el), offline: no
;; TDLib, no network, no account. The Telegram example (examples/telegram.el)
;; runs on it, and so do the tests (tests/helper-telegram.el).
;;
;; telega runs as it is, its server cat: what telega sends is caught
;; (`telega-server--send'), never written to it; the stand-in's answers are,
;; in TDLib's way ("event N\nSEXP\n"), and come back as the server's output,
;; through telega's own filter (its parsing, its dispatch), in order: telega
;; waiting for an answer (accept-process-output) gets it at once, as from
;; TDLib. Answered as TDLib would: TDLib's first words as its server starts
;; (its version, waiting for its parameters), the login's steps as
;; `+my/telegram-standin-auth' says, the chats (`+my/telegram-standin-chats',
;; their groups' supergroups, the notification scopes, sent on loadChats),
;; their users, their history, a message sent; anything else "ok". Events
;; fed (`+my/telegram-standin-event', `+my/telegram-standin-message'),
;; handled before they return. Each request recorded.
;;
;; Only while it's on (`+my/telegram-standin-on'): telega's server
;; functions are advised, and do their own work again once it's off; a
;; telega of yours is never answered by it.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)


(defvar telega-directory)
(defvar telega-server-libs-prefix)
(defvar telega--auth-state)
(defvar telega-root-buffer-name)
(defvar telega-server--buffer)
(defvar telega-server--callbacks)
(declare-function telega "telega")
(declare-function telega-server--proc "telega-server")
(declare-function telega-server--filter "telega-server")
(declare-function telega-server-kill "telega-server")
(declare-function telega--tl-unpack "telega-core")
(declare-function telega-root--buffer "telega-root")
(declare-function telega-chat-get "telega-chat")

(defvar +my/telegram-standin-auth "Ready"
  "Where TDLib's login is when telega starts: \"Ready\" (logged in),
\"WaitPhoneNumber\", then \"WaitCode\" (and \"WaitPassword\" after the code
when `+my/telegram-standin-password' is set).")

(defvar +my/telegram-standin-password nil
  "The two-step password the stand-in account has, or nil.")

(defconst +my/telegram-standin-me
  '(:@type "user" :id 4242 :first_name "Me" :last_name "" :usernames (:@type "usernames" :active_usernames ["me"] :editable_username "me")
           :phone_number "15550000" :status (:@type "userStatusOnline" :expires 1900000000)
           :type (:@type "userTypeRegular"))
  "You, in the stand-in account.")

(defvar +my/telegram-standin-users nil "The account's users (TDLib's user objects).")
(defvar +my/telegram-standin-chats nil "The account's chats (TDLib's chat objects).")
(defvar +my/telegram-standin-messages nil
  "Each chat's messages: (CHAT-ID . MESSAGES), the newest first, as
getChatHistory gives them.")

(defvar +my/telegram-standin-requests nil
  "What telega sent its server, the latest first (plists, unpacked).")

(defvar +my/telegram-standin-replies nil
  "(TYPE . REPLY), tried before the stand-in's own: REPLY a TDLib object, or
a function of the request returning one (nil: no answer).")

(defvar +my/telegram-standin--message-id 5000 "The last message's id (TDLib's).")
(defvar +my/telegram-standin--server-script nil "The stand-in server's script.")

(defun +my/telegram-standin-user (id first-name &optional username)
  "A TDLib user object."
  (list :@type "user" :id id :first_name first-name :last_name ""
        :usernames (if username
                       (list :@type "usernames" :active_usernames (vector username) :editable_username username)
                     nil)
        :status (list :@type "userStatusRecently") :type (list :@type "userTypeRegular")))

(cl-defun +my/telegram-standin-chat (id title &key user-id (order 100) (type 'private) (unread 0) (mentions 0) muted)
  "A TDLib chat object: a private chat with USER-ID, a group (TYPE group) or
a channel (TYPE channel), in the main list at ORDER; UNREAD messages,
MENTIONS of you, MUTED or not."
  (list :@type "chat" :id id :title title
        :type (pcase type
                ('private (list :@type "chatTypePrivate" :user_id user-id))
                ('group (list :@type "chatTypeSupergroup" :supergroup_id (- id) :is_channel nil))
                ('channel (list :@type "chatTypeSupergroup" :supergroup_id (- id) :is_channel t)))
        :positions (vector (list :@type "chatPosition" :list (list :@type "chatListMain")
                                 :order (number-to-string order) :is_pinned nil))
        :unread_count unread :unread_mention_count mentions :unread_reaction_count 0
        :last_read_inbox_message_id 0 :last_read_outbox_message_id 0
        :notification_settings (list :@type "chatNotificationSettings"
                                     :use_default_mute_for nil :mute_for (if muted 2147483647 0)
                                     :use_default_sound t :sound_id "0"
                                     :use_default_show_preview t :show_preview t)
        :permissions (list :@type "chatPermissions" :can_send_basic_messages t)
        :is_marked_as_unread nil :has_scheduled_messages nil
        :can_be_deleted_only_for_self t :default_disable_notification nil))

(cl-defun +my/telegram-standin-new-message (chat-id text &key (sender 4242) outgoing reply-to mention date)
  "A TDLib message object in CHAT-ID: TEXT from SENDER (a user's id),
OUTGOING if yours, replying to REPLY-TO (a message's id), MENTION: it
mentions you; sent at DATE (default: now). Its id new."
  (list :@type "message" :id (cl-incf +my/telegram-standin--message-id) :chat_id chat-id
        :sender_id (list :@type "messageSenderUser" :user_id sender)
        :is_outgoing (and outgoing t) :date (or date (truncate (float-time)))
        :contains_unread_mention (and mention t)
        :reply_to (and reply-to (list :@type "messageReplyToMessage" :chat_id chat-id :message_id reply-to))
        :content (list :@type "messageText"
                       :text (list :@type "formattedText" :text text :entities []))))

(defvar +my/telegram-standin--sync-id 900000000 "The last sync's @extra.")

(defun +my/telegram-standin--server-script ()
  "A script standing for telega-server: cat, what it's given its output."
  (unless (and +my/telegram-standin--server-script (file-exists-p +my/telegram-standin--server-script))
    (setq +my/telegram-standin--server-script (make-temp-file "telega-standin-server-" nil ".sh"))
    (with-temp-file +my/telegram-standin--server-script
      (insert "#!/bin/sh\nexec cat\n"))
    (set-file-modes +my/telegram-standin--server-script #o755))
  +my/telegram-standin--server-script)

(defun +my/telegram-standin--ascii (text)
  "TEXT (a printed object) with its non-ASCII characters escaped, \\uXXXX
\(\\UXXXXXXXX past the BMP), as telega-server writes them: telega reads its
output as bytes, a string's escapes making its characters."
  (replace-regexp-in-string
   "[^\0-\177]"
   (lambda (char)
     (let ((code (string-to-char char)))
       (format (if (> code #xFFFF) "\\U%08X" "\\u%04X") code)))
   text t t))

(defun +my/telegram-standin--deliver (object &optional command)
  "OBJECT from the stand-in server: written to it, back as its output."
  (let ((proc (telega-server--proc))
        (text (+my/telegram-standin--ascii
               (let ((print-circle nil) (print-level nil) (print-length nil))
                 (prin1-to-string object)))))
    (when (process-live-p proc)
      (process-send-string proc (format "%s %d\n%s\n" (or command "event") (length text) text)))))

(defun +my/telegram-standin--sync ()
  "Wait until what was delivered so far is handled: a last answer delivered
whose callback says so."
  (let ((proc (telega-server--proc))
        (extra (cl-incf +my/telegram-standin--sync-id))
        (done nil)
        (end (+ (float-time) 5)))
    (when (process-live-p proc)
      (puthash extra (lambda (_) (setq done t)) telega-server--callbacks)
      (+my/telegram-standin--deliver (list :@type "ok" :@extra extra))
      (while (and (not done) (< (float-time) end))
        (accept-process-output proc 0.05)))))

(defun +my/telegram-standin-event (event)
  "Deliver EVENT (a TDLib update) to telega; handled when this returns."
  (+my/telegram-standin--deliver event)
  (+my/telegram-standin--sync))

(defun +my/telegram-standin--auth-event (state)
  (list :@type "updateAuthorizationState"
        :authorization_state (append (list :@type (concat "authorizationState" state))
                                     (when (equal state "WaitPassword")
                                       (list :password_hint "")))))

(defun +my/telegram-standin--scope-settings (scope)
  "TDLib's notification settings of SCOPE (private chats, groups, channels):
not muted, previews shown."
  (list :@type "updateScopeNotificationSettings"
        :scope (list :@type scope)
        :notification_settings (list :@type "scopeNotificationSettings" :mute_for 0 :sound_id "0"
                                     :show_preview t :use_default_mute_stories t
                                     :disable_pinned_message_notifications nil
                                     :disable_mention_notifications nil)))

(defun +my/telegram-standin--introduce (chat)
  "CHAT as TDLib introduces it: a group's or channel's supergroup first
\(you a member of it), then the chat."
  (when-let* ((supergroup (plist-get (plist-get chat :type) :supergroup_id)))
    (+my/telegram-standin--then
     (list :@type "updateSupergroup"
           :supergroup (list :@type "supergroup" :id supergroup :date 0
                             :status (list :@type "chatMemberStatusMember")
                             :member_count 10 :is_channel (plist-get (plist-get chat :type) :is_channel)))))
  ;; Its newest message as its last, as TDLib has it: telega loads a chat's
  ;; history only up to there.
  (let ((last (car (alist-get (plist-get chat :id) +my/telegram-standin-messages))))
    (+my/telegram-standin--then (list :@type "updateNewChat"
                                      :chat (if last (plist-put (copy-sequence chat) :last_message last) chat)))))

(defun +my/telegram-standin-add-chat (chat)
  "Add CHAT to the account, introduced to telega as TDLib would."
  (setq +my/telegram-standin-chats (append +my/telegram-standin-chats (list chat)))
  (let ((+my/telegram-standin--then nil))
    (+my/telegram-standin--introduce chat)
    (dolist (event +my/telegram-standin--then)
      (+my/telegram-standin--deliver event)))
  (+my/telegram-standin--sync))

(defun +my/telegram-standin--chat-history (request &optional found)
  "A chat's history (getChatHistory; searchChatMessages, FOUND, its found
messages), newest first, as TDLib: from its :from_message_id (it too; 0, the
newest), older ones, at most :limit."
  (let* ((messages (alist-get (plist-get request :chat_id) +my/telegram-standin-messages))
         (from (plist-get request :from_message_id))
         (messages (if (and from (> from 0))
                       (seq-filter (lambda (message) (<= (plist-get message :id) from)) messages)
                     messages))
         (messages (seq-take messages (or (plist-get request :limit) 50))))
    (if found
        (list :@type "foundChatMessages" :total_count (length messages) :messages (vconcat messages)
              :next_from_message_id 0)
      (list :@type "messages" :total_count (length messages) :messages (vconcat messages)))))

(defun +my/telegram-standin--answer (request)
  "The stand-in's own answer to REQUEST (a TDLib function), and the events
it causes, delivered later. Nil: no answer."
  (let ((type (plist-get request :@type)))
    (pcase type
      ("setTdlibParameters"
       (+my/telegram-standin--then (+my/telegram-standin--auth-event +my/telegram-standin-auth))
       '(:@type "ok"))
      ("setAuthenticationPhoneNumber"
       (+my/telegram-standin--then (+my/telegram-standin--auth-event "WaitCode"))
       '(:@type "ok"))
      ("checkAuthenticationCode"
       (+my/telegram-standin--then (+my/telegram-standin--auth-event (if +my/telegram-standin-password "WaitPassword" "Ready")))
       '(:@type "ok"))
      ("checkAuthenticationPassword"
       (if (equal (plist-get request :password) +my/telegram-standin-password)
           (progn (+my/telegram-standin--then (+my/telegram-standin--auth-event "Ready"))
                  '(:@type "ok"))
         '(:@type "error" :code 400 :message "PASSWORD_HASH_INVALID")))
      ("logOut"
       (+my/telegram-standin--then (+my/telegram-standin--auth-event "LoggingOut"))
       (+my/telegram-standin--then (+my/telegram-standin--auth-event "Closed"))
       '(:@type "ok"))
      ("getMe" +my/telegram-standin-me)
      ("getUser" (or (seq-find (lambda (user) (equal (plist-get user :id) (plist-get request :user_id)))
                               (cons +my/telegram-standin-me +my/telegram-standin-users))
                     '(:@type "error" :code 404 :message "Not Found")))
      ("getChat" (or (seq-find (lambda (chat) (equal (plist-get chat :id) (plist-get request :chat_id)))
                               +my/telegram-standin-chats)
                     '(:@type "error" :code 404 :message "Not Found")))
      ("loadChats"
       ;; The main list's chats, each as TDLib sends them, then: all loaded.
       ;; Delivered before that answer, not after it as other events are:
       ;; TDLib sends a loadChats' chats before answering it, and telega
       ;; does its work on all its chats (`telega-chats-fetched-hook') on
       ;; the answer.
       (when (equal (plist-get (plist-get request :chat_list) :@type) "chatListMain")
         (let ((+my/telegram-standin--then nil))
           (dolist (scope '("notificationSettingsScopePrivateChats" "notificationSettingsScopeGroupChats"
                            "notificationSettingsScopeChannelChats"))
             (+my/telegram-standin--then (+my/telegram-standin--scope-settings scope)))
           (dolist (user (cons +my/telegram-standin-me +my/telegram-standin-users))
             (+my/telegram-standin--then (list :@type "updateUser" :user user)))
           (dolist (chat +my/telegram-standin-chats)
             (+my/telegram-standin--introduce chat))
           (dolist (event +my/telegram-standin--then)
             (+my/telegram-standin--deliver event))))
       '(:@type "error" :code 404 :message "Not Found"))
      ("getChatHistory" (+my/telegram-standin--chat-history request))
      ("searchChatMessages"
       ;; The whole history; a filter (its pinned messages...): none here.
       (if (member (plist-get (plist-get request :filter) :@type) '(nil "searchMessagesFilterEmpty"))
           (+my/telegram-standin--chat-history request 'found)
         '(:@type "foundChatMessages" :total_count 0 :messages [] :next_from_message_id 0)))
      ("getMessage"
       (or (seq-find (lambda (message) (equal (plist-get message :id) (plist-get request :message_id)))
                     (alist-get (plist-get request :chat_id) +my/telegram-standin-messages))
           '(:@type "error" :code 404 :message "Not Found")))
      ("sendMessage"
       (let* ((content (plist-get request :input_message_content))
              (text (plist-get (plist-get content :text) :text))
              (message (+my/telegram-standin-new-message (plist-get request :chat_id) (or text "")
                                                 :outgoing t
                                                 :reply-to (plist-get (plist-get request :reply_to) :message_id))))
         (push message (alist-get (plist-get request :chat_id) +my/telegram-standin-messages))
         (+my/telegram-standin--then (list :@type "updateNewMessage" :message message))
         message))
      ((or "getOption") '(:@type "optionValueEmpty"))
      (_ '(:@type "ok")))))

(defvar +my/telegram-standin--then nil
  "The events the request being answered causes: delivered after its answer.")

(defun +my/telegram-standin--then (event)
  "EVENT, caused by the request being answered: delivered after its answer."
  (setq +my/telegram-standin--then (append +my/telegram-standin--then (list event))))

(defun +my/telegram-standin--send (sexp &optional _command)
  "Stands for `telega-server--send': SEXP recorded and answered, then the
events it causes delivered (see TELEGA above)."
  (let* ((request (telega--tl-unpack (copy-tree sexp)))
         (extra (plist-get request :@extra))
         (override (assoc (plist-get request :@type) +my/telegram-standin-replies))
         (+my/telegram-standin--then nil)
         (reply (if override
                    (if (functionp (cdr override)) (funcall (cdr override) request) (cdr override))
                  (+my/telegram-standin--answer request))))
    (push request +my/telegram-standin-requests)
    (when reply
      (+my/telegram-standin--deliver (append (list :@extra extra) (copy-tree reply))))
    (dolist (event +my/telegram-standin--then)
      (+my/telegram-standin--deliver event))))

(defun +my/telegram-standin-requests-of (type)
  "The requests of TYPE telega sent, the oldest first."
  (nreverse (seq-filter (lambda (request) (equal (plist-get request :@type) type)) +my/telegram-standin-requests)))

(cl-defun +my/telegram-standin-message (chat-id text &rest keys)
  "Feed a new message TEXT in CHAT-ID (KEYS as `+my/telegram-standin-new-message'):
kept in its history, sent as TDLib's updateNewMessage. The message."
  (let ((message (apply #'+my/telegram-standin-new-message chat-id text keys)))
    (push message (alist-get chat-id +my/telegram-standin-messages))
    (+my/telegram-standin-event (list :@type "updateNewMessage" :message message))
    (+my/telegram-standin-event (list :@type "updateChatLastMessage" :chat_id chat-id :last_message message
                              :positions (plist-get (seq-find (lambda (chat) (equal (plist-get chat :id) chat-id))
                                                              +my/telegram-standin-chats)
                                                    :positions)))
    message))

(defun +my/telegram-standin--default-account ()
  "The stand-in account's users, chats and messages, set afresh."
  (setq +my/telegram-standin-users (list (+my/telegram-standin-user 101 "Alice" "alice")
                                 (+my/telegram-standin-user 102 "Bob" "bob"))
        +my/telegram-standin-chats (list (+my/telegram-standin-chat 101 "Alice" :user-id 101 :order 300 :unread 1)
                                 (+my/telegram-standin-chat 102 "Bob" :user-id 102 :order 200)
                                 (+my/telegram-standin-chat -1001 "Emacs people" :type 'group :order 100))
        +my/telegram-standin-messages (list (cons 101 (list (+my/telegram-standin-new-message 101 "Hi! Are you there?" :sender 101)))
                                    (cons 102 (list (+my/telegram-standin-new-message 102 "See you tomorrow" :sender 102)))
                                    (cons -1001 (list (+my/telegram-standin-new-message -1001 "Who's using telega?" :sender 102))))))

(defun +my/telegram-standin--reset ()
  (setq +my/telegram-standin-auth "Ready"
        +my/telegram-standin-password nil
        +my/telegram-standin-requests nil
        +my/telegram-standin-replies nil
        +my/telegram-standin--message-id 5000)
  (+my/telegram-standin--default-account))

(defun +my/telegram-standin--started-a (&rest _)
  "telega started its server: TDLib's first words, its version and that it
waits for its parameters. After `telega-server--start'."
  (+my/telegram-standin-event '(:@type "updateOption" :name "version"
                               :value (:@type "optionValueString" :value "1.8.70")))
  (+my/telegram-standin-event (+my/telegram-standin--auth-event "WaitTdlibParameters")))

(defun +my/telegram-standin--stop ()
  "telega stopped: its server, its root and chat buffers gone. Its server's
process deleted, not only its buffer killed: until Emacs saw it exit, it was
still running, and the next test's telega took it for its own."
  (when (featurep 'telega)
    (let ((proc (telega-server--proc)))
      (when (get-buffer telega-root-buffer-name)
        (let ((kill-buffer-query-functions nil))
          (kill-buffer telega-root-buffer-name)))
      (ignore-errors (telega-server-kill))
      (when (processp proc)
        (delete-process proc)))))

;; ON AND OFF
(defvar +my/telegram-standin--on nil "Non-nil while the stand-in answers for telega.")

(defun +my/telegram-standin--send-a (fn sexp &optional command)
  "Around `telega-server--send': the stand-in's, while it's on."
  (if +my/telegram-standin--on (+my/telegram-standin--send sexp command) (funcall fn sexp command)))

(defun +my/telegram-standin--command-a (fn &rest flags)
  "Around `telega-server--process-command': the stand-in's server, while on."
  (if +my/telegram-standin--on (+my/telegram-standin--server-script) (apply fn flags)))

(defun +my/telegram-standin--build-a (fn)
  "Around `telega-server--ensure-build': nothing to build, while on."
  (unless +my/telegram-standin--on (funcall fn)))

(defun +my/telegram-standin--started-h (&rest _)
  "After `telega-server--start': TDLib's first words, while on."
  (when +my/telegram-standin--on (+my/telegram-standin--started-a)))

(defun +my/telegram-standin-on ()
  "The stand-in answers for telega (telega loaded first: its functions are
advised once there)."
  (require 'telega)
  (setq +my/telegram-standin--on t)
  (advice-add 'telega-server--send :around #'+my/telegram-standin--send-a)
  (advice-add 'telega-server--process-command :around #'+my/telegram-standin--command-a)
  (advice-add 'telega-server--ensure-build :around #'+my/telegram-standin--build-a)
  (advice-add 'telega-server--start :after #'+my/telegram-standin--started-h))

(defun +my/telegram-standin-off ()
  "The stand-in answers no more: telega's own functions do their work."
  (setq +my/telegram-standin--on nil)
  (advice-remove 'telega-server--send #'+my/telegram-standin--send-a)
  (advice-remove 'telega-server--process-command #'+my/telegram-standin--command-a)
  (advice-remove 'telega-server--ensure-build #'+my/telegram-standin--build-a)
  (advice-remove 'telega-server--start #'+my/telegram-standin--started-h))

(provide 'telegram-standin)
