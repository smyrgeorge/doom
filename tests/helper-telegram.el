;;; tests/helper-telegram.el -*- lexical-binding: t; -*-
;; A stand-in Telegram for the tests: no network, no account, ever. Two
;; halves, as this config talks to Telegram two ways (docs/telegram.md):
;;
;; THE BOT API (the bot the agents reach you through): its HTTPS calls go
;; through `+my/telegram-bot-http-function' (METHOD PARAMS CALLBACK), bound
;; here to `+test-telegram-bot-http', which answers them as Telegram does,
;; later (as curl would): getMe, getUpdates (held until an update is fed:
;; long polling), sendMessage, editMessageText, editMessageReplyMarkup,
;; answerCallbackQuery, sendDocument, sendPhoto, setMyCommands, getFile,
;; deleteMessage; each call recorded. Updates fed by the test: a message from
;; you (`+test-telegram-bot-message'), a button pressed
;; (`+test-telegram-bot-press'). Errors on demand (`+test-telegram-bot-replies':
;; 401 a revoked token, 429 with retry_after, the network down). A method it
;; doesn't know fails the test.
;;
;; TELEGA (your account, in Emacs): telega runs as it is, its server cat (no
;; TDLib): what telega sends is caught (`telega-server--send'), never written
;; to it; the stand-in's answers are, in TDLib's way ("event N\nSEXP\n"), and
;; come back as the server's output, through telega's own filter (its
;; parsing, its dispatch), in order: telega waiting for an answer
;; (accept-process-output) gets it at once, as from TDLib. Answered as TDLib
;; would: the login's steps as `+test-telega-auth' says, the chats
;; (`+test-telega-chats', sent as updateNewChat on loadChats), their users,
;; their history, a message sent; anything else "ok". Events fed by the test
;; (`+test-telega-event', `+test-telega-message'), handled before they
;; return. Each request recorded.
;;
;; THE KEYRING: config/emacs/keyring.el's functions stood in for, in memory
;; (`+test-telegram-keyring').
;;
;; `+test-telegram-with' runs a test's body with all of it, everything
;; emptied before and after; `+test-telega-start' starts telega in it.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;; ====== THE BOT API ======

(defvar +my/telegram-bot-http-function)

(defconst +test-telegram-bot-token "123456:AAStandInTokenOfTheBotForTheTests_42xyz"
  "The stand-in bot's token (as @BotFather's look).")

(defconst +test-telegram-bot-me
  '(:id 777000 :is_bot t :first_name "Emacs" :username "stand_in_emacs_bot")
  "The bot, as getMe says.")

(defconst +test-telegram-you
  '(:id 4242 :is_bot nil :first_name "Me" :username "me" :language_code "en")
  "You, as Telegram sends a message's sender.")

(defconst +test-telegram-stranger
  '(:id 6666 :is_bot nil :first_name "Stranger" :username "stranger")
  "Someone else writing to the bot.")

(defvar +test-telegram-bot-calls nil
  "The Bot API calls made, the latest first: (METHOD . PARAMS).")

(defvar +test-telegram-bot-sent nil
  "The messages the bot sent (sendMessage, sendDocument, sendPhoto), the
latest first: their PARAMS, with :message_id the one given.")

(defvar +test-telegram-bot-updates nil
  "Updates fed, not taken by a getUpdates yet: oldest first.")

(defvar +test-telegram-bot-replies nil
  "(METHOD . REPLY), tried before the stand-in's own: REPLY a response plist
\(:ok nil :error_code 401 :description \"Unauthorized\"), `network-error'
\(curl failing: no response), or a function of PARAMS returning either. Used
once each, unless REPLY is a function.")

(defvar +test-telegram-bot-unknown nil
  "Methods the stand-in doesn't know that were called: the test fails.")

(defvar +test-telegram-bot--polling nil
  "The getUpdates waiting for an update: (OFFSET . CALLBACK), or nil.")

(defvar +test-telegram-bot--update-id 100 "The last update's id.")
(defvar +test-telegram-bot--message-id 1000 "The last message's id.")
(defvar +test-telegram-bot--date 1800000000 "The last message's date.")

(defun +test-telegram-bot--respond (callback response)
  "Give RESPONSE to CALLBACK later, as curl's answer would come."
  (run-at-time 0 nil callback response))

(defun +test-telegram-bot--ok (result)
  (list :ok t :result result))

(defun +test-telegram-bot--chat (params)
  "The chat PARAMS' :chat_id names, as Telegram describes it."
  (let ((id (plist-get params :chat_id)))
    (if (equal id (plist-get +test-telegram-you :id))
        (list :id id :type "private" :first_name "Me" :username "me")
      (list :id id :type "private"))))

(defun +test-telegram-bot--message (params &rest extra)
  "A message the bot sent with PARAMS, as Telegram returns it."
  (append (list :message_id (cl-incf +test-telegram-bot--message-id)
                :from +test-telegram-bot-me
                :chat (+test-telegram-bot--chat params)
                :date (cl-incf +test-telegram-bot--date))
          extra
          (and (plist-get params :text) (list :text (plist-get params :text)))
          (and (plist-get params :caption) (list :caption (plist-get params :caption)))
          (and (plist-get params :reply_markup) (list :reply_markup (plist-get params :reply_markup)))))

(defun +test-telegram-bot--take-updates (offset)
  "The updates fed whose id is OFFSET or more (Telegram forgets the older)."
  (setq +test-telegram-bot-updates
        (seq-filter (lambda (update) (>= (plist-get update :update_id) (or offset 0)))
                    +test-telegram-bot-updates))
  (prog1 +test-telegram-bot-updates
    (setq +test-telegram-bot-updates nil)))

(defun +test-telegram-bot--answer (method params)
  "The stand-in's own answer to METHOD with PARAMS: a response plist, or
`hold' (getUpdates with nothing to give: long polling)."
  (pcase method
    ("getMe" (+test-telegram-bot--ok +test-telegram-bot-me))
    ("getUpdates"
     (let ((updates (+test-telegram-bot--take-updates (plist-get params :offset))))
       (if updates (+test-telegram-bot--ok updates) 'hold)))
    ((or "sendMessage" "sendDocument" "sendPhoto")
     (let ((message (+test-telegram-bot--message
                     params
                     (pcase method
                       ("sendDocument" (list :document (list :file_id "doc" :file_name (file-name-nondirectory (format "%s" (plist-get params :document))))))
                       ("sendPhoto" (list :photo (vector (list :file_id "photo" :width 640 :height 480))))))))
       (push (plist-put (copy-sequence params) :message_id (plist-get message :message_id))
             +test-telegram-bot-sent)
       (+test-telegram-bot--ok message)))
    ((or "editMessageText" "editMessageReplyMarkup")
     (+test-telegram-bot--ok (+test-telegram-bot--message params)))
    ((or "answerCallbackQuery" "setMyCommands" "deleteMessage")
     (+test-telegram-bot--ok t))
    ("getFile"
     (+test-telegram-bot--ok (list :file_id (plist-get params :file_id) :file_unique_id "u"
                                   :file_size 1234 :file_path (format "voice/%s.oga" (plist-get params :file_id)))))
    (_ (push method +test-telegram-bot-unknown)
       (list :ok nil :error_code 404 :description (format "Not Found: stand-in doesn't know %s" method)))))

(defun +test-telegram-bot-http (method params callback)
  "The Bot API, stood in for: METHOD with PARAMS answered to CALLBACK later
\(see THE BOT API above)."
  (push (cons method params) +test-telegram-bot-calls)
  (let* ((override (assoc method +test-telegram-bot-replies))
         (reply (cond ((null override) (+test-telegram-bot--answer method params))
                      ((functionp (cdr override)) (funcall (cdr override) params))
                      (t (setq +test-telegram-bot-replies (delq override +test-telegram-bot-replies))
                         (cdr override)))))
    (pcase reply
      ('hold (setq +test-telegram-bot--polling (cons (plist-get params :offset) callback)))
      ('network-error (+test-telegram-bot--respond callback nil))
      (_ (+test-telegram-bot--respond callback reply)))))

(defun +test-telegram-bot-feed (update)
  "Feed UPDATE (its :update_id given): to the getUpdates waiting, if any."
  (let ((update (append (list :update_id (cl-incf +test-telegram-bot--update-id)) update)))
    (setq +test-telegram-bot-updates (append +test-telegram-bot-updates (list update)))
    (when-let* ((polling +test-telegram-bot--polling))
      (setq +test-telegram-bot--polling nil)
      (+test-telegram-bot--respond (cdr polling)
                                   (+test-telegram-bot--ok (+test-telegram-bot--take-updates (car polling)))))
    update))

(cl-defun +test-telegram-bot-message (text &key (from +test-telegram-you) reply-to voice)
  "Feed a message TEXT to the bot from FROM (you): a reply to REPLY-TO (a
message's id the bot sent), a voice note when VOICE (its seconds). The update."
  (+test-telegram-bot-feed
   (list :message
         (append (list :message_id (cl-incf +test-telegram-bot--message-id)
                       :from from
                       :chat (list :id (plist-get from :id) :type "private" :first_name (plist-get from :first_name))
                       :date (cl-incf +test-telegram-bot--date))
                 (and text (list :text text))
                 (and voice (list :voice (list :file_id (format "voice%d" +test-telegram-bot--message-id)
                                               :file_unique_id "v" :duration voice :mime_type "audio/ogg")))
                 (and reply-to
                      (list :reply_to_message
                            (let ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) reply-to))
                                                  +test-telegram-bot-sent)))
                              (list :message_id reply-to :from +test-telegram-bot-me
                                    :chat (list :id (plist-get from :id) :type "private")
                                    :text (or (plist-get sent :text) "")))))))))

(cl-defun +test-telegram-bot-press (data message-id &key (from +test-telegram-you))
  "Feed a button pressed: its DATA, on the bot's message MESSAGE-ID. The update."
  (let ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) message-id))
                        +test-telegram-bot-sent)))
    (+test-telegram-bot-feed
     (list :callback_query
           (list :id (format "cb%d" (1+ +test-telegram-bot--update-id))
                 :from from
                 :message (list :message_id message-id :from +test-telegram-bot-me
                                :chat (list :id (plist-get from :id) :type "private")
                                :text (or (plist-get sent :text) ""))
                 :chat_instance "1"
                 :data data)))))

(defun +test-telegram-bot-calls-of (method)
  "The PARAMS of each call of METHOD, the oldest first."
  (nreverse (mapcar #'cdr (seq-filter (lambda (call) (equal (car call) method)) +test-telegram-bot-calls))))

(defun +test-telegram-bot-last-sent ()
  "The PARAMS of the last message the bot sent."
  (car +test-telegram-bot-sent))

(defun +test-telegram-bot-polling-p ()
  "Non-nil if a getUpdates is waiting (the bot polls)."
  (and +test-telegram-bot--polling t))

(defun +test-telegram-bot--reset ()
  (setq +test-telegram-bot-calls nil
        +test-telegram-bot-sent nil
        +test-telegram-bot-updates nil
        +test-telegram-bot-replies nil
        +test-telegram-bot-unknown nil
        +test-telegram-bot--polling nil
        +test-telegram-bot--update-id 100
        +test-telegram-bot--message-id 1000))

;; ====== TELEGA ======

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

(defvar +test-telega-auth "Ready"
  "Where TDLib's login is when telega starts: \"Ready\" (logged in),
\"WaitPhoneNumber\", then \"WaitCode\" (and \"WaitPassword\" after the code
when `+test-telega-password' is set).")

(defvar +test-telega-password nil
  "The two-step password the stand-in account has, or nil.")

(defconst +test-telega-me
  '(:@type "user" :id 4242 :first_name "Me" :last_name "" :usernames (:@type "usernames" :active_usernames ["me"] :editable_username "me")
           :phone_number "15550000" :status (:@type "userStatusOnline" :expires 1900000000)
           :type (:@type "userTypeRegular"))
  "You, in the stand-in account.")

(defvar +test-telega-users nil "The account's users (TDLib's user objects).")
(defvar +test-telega-chats nil "The account's chats (TDLib's chat objects).")
(defvar +test-telega-messages nil
  "Each chat's messages: (CHAT-ID . MESSAGES), the newest first, as
getChatHistory gives them.")

(defvar +test-telega-requests nil
  "What telega sent its server, the latest first (plists, unpacked).")

(defvar +test-telega-replies nil
  "(TYPE . REPLY), tried before the stand-in's own: REPLY a TDLib object, or
a function of the request returning one (nil: no answer).")

(defvar +test-telega--message-id 5000 "The last message's id (TDLib's).")
(defvar +test-telega--server-script nil "The stand-in server's script.")

(defun +test-telega-user (id first-name &optional username)
  "A TDLib user object."
  (list :@type "user" :id id :first_name first-name :last_name ""
        :usernames (if username
                       (list :@type "usernames" :active_usernames (vector username) :editable_username username)
                     nil)
        :status (list :@type "userStatusRecently") :type (list :@type "userTypeRegular")))

(cl-defun +test-telega-chat (id title &key user-id (order 100) (type 'private) (unread 0) (mentions 0) muted)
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

(cl-defun +test-telega-new-message (chat-id text &key (sender 4242) outgoing reply-to mention date)
  "A TDLib message object in CHAT-ID: TEXT from SENDER (a user's id),
OUTGOING if yours, replying to REPLY-TO (a message's id), MENTION: it
mentions you; sent at DATE (default: now). Its id new."
  (list :@type "message" :id (cl-incf +test-telega--message-id) :chat_id chat-id
        :sender_id (list :@type "messageSenderUser" :user_id sender)
        :is_outgoing (and outgoing t) :date (or date (truncate (float-time)))
        :contains_unread_mention (and mention t)
        :reply_to (and reply-to (list :@type "messageReplyToMessage" :chat_id chat-id :message_id reply-to))
        :content (list :@type "messageText"
                       :text (list :@type "formattedText" :text text :entities []))))

(defvar +test-telega--sync-id 900000000 "The last sync's @extra.")

(defun +test-telega--server-script ()
  "A script standing for telega-server: cat, what it's given its output."
  (unless (and +test-telega--server-script (file-exists-p +test-telega--server-script))
    (setq +test-telega--server-script (make-temp-file (+test-tmp-file "telega/server-") nil ".sh"))
    (with-temp-file +test-telega--server-script
      (insert "#!/bin/sh\nexec cat\n"))
    (set-file-modes +test-telega--server-script #o755))
  +test-telega--server-script)

(defun +test-telega--deliver (object &optional command)
  "OBJECT from the stand-in server: written to it, back as its output."
  (let ((proc (telega-server--proc))
        (text (let ((print-circle nil) (print-level nil) (print-length nil))
                (prin1-to-string object))))
    (when (process-live-p proc)
      (process-send-string proc (format "%s %d\n%s\n" (or command "event")
                                        (string-bytes (encode-coding-string text 'utf-8)) text)))))

(defun +test-telega--sync ()
  "Wait until what was delivered so far is handled: a last answer delivered
whose callback says so."
  (let ((proc (telega-server--proc))
        (extra (cl-incf +test-telega--sync-id))
        (done nil)
        (end (+ (float-time) 5)))
    (when (process-live-p proc)
      (puthash extra (lambda (_) (setq done t)) telega-server--callbacks)
      (+test-telega--deliver (list :@type "ok" :@extra extra))
      (while (and (not done) (< (float-time) end))
        (accept-process-output proc 0.05)))))

(defun +test-telega-event (event)
  "Deliver EVENT (a TDLib update) to telega; handled when this returns."
  (+test-telega--deliver event)
  (+test-telega--sync))

(defun +test-telega--auth-event (state)
  (list :@type "updateAuthorizationState"
        :authorization_state (append (list :@type (concat "authorizationState" state))
                                     (when (equal state "WaitPassword")
                                       (list :password_hint "")))))

(defun +test-telega--scope-settings (scope)
  "TDLib's notification settings of SCOPE (private chats, groups, channels):
not muted, previews shown."
  (list :@type "updateScopeNotificationSettings"
        :scope (list :@type scope)
        :notification_settings (list :@type "scopeNotificationSettings" :mute_for 0 :sound_id "0"
                                     :show_preview t :use_default_mute_stories t
                                     :disable_pinned_message_notifications nil
                                     :disable_mention_notifications nil)))

(defun +test-telega--introduce (chat)
  "CHAT as TDLib introduces it: a group's or channel's supergroup first
\(you a member of it), then the chat."
  (when-let* ((supergroup (plist-get (plist-get chat :type) :supergroup_id)))
    (+test-telega--then
     (list :@type "updateSupergroup"
           :supergroup (list :@type "supergroup" :id supergroup :date 0
                             :status (list :@type "chatMemberStatusMember")
                             :member_count 10 :is_channel (plist-get (plist-get chat :type) :is_channel)))))
  (+test-telega--then (list :@type "updateNewChat" :chat chat)))

(defun +test-telega-add-chat (chat)
  "Add CHAT to the account, introduced to telega as TDLib would."
  (setq +test-telega-chats (append +test-telega-chats (list chat)))
  (let ((+test-telega--then nil))
    (+test-telega--introduce chat)
    (dolist (event +test-telega--then)
      (+test-telega--deliver event)))
  (+test-telega--sync))

(defun +test-telega--chat-history (request)
  (let* ((messages (alist-get (plist-get request :chat_id) +test-telega-messages))
         (from (plist-get request :from_message_id))
         (messages (if (and from (> from 0))
                       (seq-filter (lambda (message) (< (plist-get message :id) from)) messages)
                     messages))
         (messages (seq-take messages (or (plist-get request :limit) 50))))
    (list :@type "messages" :total_count (length messages) :messages (vconcat messages))))

(defun +test-telega--answer (request)
  "The stand-in's own answer to REQUEST (a TDLib function), and the events
it causes, delivered later. Nil: no answer."
  (let ((type (plist-get request :@type)))
    (pcase type
      ("setTdlibParameters"
       (+test-telega--then (+test-telega--auth-event +test-telega-auth))
       '(:@type "ok"))
      ("setAuthenticationPhoneNumber"
       (+test-telega--then (+test-telega--auth-event "WaitCode"))
       '(:@type "ok"))
      ("checkAuthenticationCode"
       (+test-telega--then (+test-telega--auth-event (if +test-telega-password "WaitPassword" "Ready")))
       '(:@type "ok"))
      ("checkAuthenticationPassword"
       (if (equal (plist-get request :password) +test-telega-password)
           (progn (+test-telega--then (+test-telega--auth-event "Ready"))
                  '(:@type "ok"))
         '(:@type "error" :code 400 :message "PASSWORD_HASH_INVALID")))
      ("logOut"
       (+test-telega--then (+test-telega--auth-event "LoggingOut"))
       (+test-telega--then (+test-telega--auth-event "Closed"))
       '(:@type "ok"))
      ("getMe" +test-telega-me)
      ("getUser" (or (seq-find (lambda (user) (equal (plist-get user :id) (plist-get request :user_id)))
                               (cons +test-telega-me +test-telega-users))
                     '(:@type "error" :code 404 :message "Not Found")))
      ("getChat" (or (seq-find (lambda (chat) (equal (plist-get chat :id) (plist-get request :chat_id)))
                               +test-telega-chats)
                     '(:@type "error" :code 404 :message "Not Found")))
      ("loadChats"
       ;; The main list's chats, each as TDLib sends them, then: all loaded.
       (when (equal (plist-get (plist-get request :chat_list) :@type) "chatListMain")
         (dolist (scope '("notificationSettingsScopePrivateChats" "notificationSettingsScopeGroupChats"
                          "notificationSettingsScopeChannelChats"))
           (+test-telega--then (+test-telega--scope-settings scope)))
         (dolist (user (cons +test-telega-me +test-telega-users))
           (+test-telega--then (list :@type "updateUser" :user user)))
         (dolist (chat +test-telega-chats)
           (+test-telega--introduce chat)))
       '(:@type "error" :code 404 :message "Not Found"))
      ("getChatHistory" (+test-telega--chat-history request))
      ("getMessage"
       (or (seq-find (lambda (message) (equal (plist-get message :id) (plist-get request :message_id)))
                     (alist-get (plist-get request :chat_id) +test-telega-messages))
           '(:@type "error" :code 404 :message "Not Found")))
      ("sendMessage"
       (let* ((content (plist-get request :input_message_content))
              (text (plist-get (plist-get content :text) :text))
              (message (+test-telega-new-message (plist-get request :chat_id) (or text "")
                                                 :outgoing t
                                                 :reply-to (plist-get (plist-get request :reply_to) :message_id))))
         (push message (alist-get (plist-get request :chat_id) +test-telega-messages))
         (+test-telega--then (list :@type "updateNewMessage" :message message))
         message))
      ((or "getOption") '(:@type "optionValueEmpty"))
      (_ '(:@type "ok")))))

(defvar +test-telega--then nil
  "The events the request being answered causes: delivered after its answer.")

(defun +test-telega--then (event)
  "EVENT, caused by the request being answered: delivered after its answer."
  (setq +test-telega--then (append +test-telega--then (list event))))

(defun +test-telega--send (sexp &optional _command)
  "Stands for `telega-server--send': SEXP recorded and answered, then the
events it causes delivered (see TELEGA above)."
  (let* ((request (telega--tl-unpack (copy-tree sexp)))
         (extra (plist-get request :@extra))
         (override (assoc (plist-get request :@type) +test-telega-replies))
         (+test-telega--then nil)
         (reply (if override
                    (if (functionp (cdr override)) (funcall (cdr override) request) (cdr override))
                  (+test-telega--answer request))))
    (push request +test-telega-requests)
    (when reply
      (+test-telega--deliver (append (list :@extra extra) (copy-tree reply))))
    (dolist (event +test-telega--then)
      (+test-telega--deliver event))))

(defun +test-telega-requests-of (type)
  "The requests of TYPE telega sent, the oldest first."
  (nreverse (seq-filter (lambda (request) (equal (plist-get request :@type) type)) +test-telega-requests)))

(cl-defun +test-telega-message (chat-id text &rest keys)
  "Feed a new message TEXT in CHAT-ID (KEYS as `+test-telega-new-message'):
kept in its history, sent as TDLib's updateNewMessage. The message."
  (let ((message (apply #'+test-telega-new-message chat-id text keys)))
    (push message (alist-get chat-id +test-telega-messages))
    (+test-telega-event (list :@type "updateNewMessage" :message message))
    (+test-telega-event (list :@type "updateChatLastMessage" :chat_id chat-id :last_message message
                              :positions (plist-get (seq-find (lambda (chat) (equal (plist-get chat :id) chat-id))
                                                              +test-telega-chats)
                                                    :positions)))
    message))

(defun +test-telega--default-account ()
  "The stand-in account's users, chats and messages, set afresh."
  (setq +test-telega-users (list (+test-telega-user 101 "Alice" "alice")
                                 (+test-telega-user 102 "Bob" "bob"))
        +test-telega-chats (list (+test-telega-chat 101 "Alice" :user-id 101 :order 300 :unread 1)
                                 (+test-telega-chat 102 "Bob" :user-id 102 :order 200)
                                 (+test-telega-chat -1001 "Emacs people" :type 'group :order 100))
        +test-telega-messages (list (cons 101 (list (+test-telega-new-message 101 "Hi! Are you there?" :sender 101)))
                                    (cons 102 (list (+test-telega-new-message 102 "See you tomorrow" :sender 102)))
                                    (cons -1001 (list (+test-telega-new-message -1001 "Who's using telega?" :sender 102))))))

(defun +test-telega--reset ()
  (setq +test-telega-auth "Ready"
        +test-telega-password nil
        +test-telega-requests nil
        +test-telega-replies nil
        +test-telega--message-id 5000)
  (+test-telega--default-account))

(defun +test-telega--started-a (&rest _)
  "telega started its server: TDLib's first words, its version and that it
waits for its parameters. After `telega-server--start'."
  (+test-telega-event '(:@type "updateOption" :name "version"
                               :value (:@type "optionValueString" :value "1.8.70")))
  (+test-telega-event (+test-telega--auth-event "WaitTdlibParameters")))

(defun +test-telega-start ()
  "Start telega on the stand-in server (`M-x telega', not shown). Logged in
already (`+test-telega-auth' \"Ready\"): waits until its chats are loaded."
  (require 'telega)
  (telega t)
  (when (equal +test-telega-auth "Ready")
    (+test-telega-wait-chats)))

(defun +test-telega-wait-chats ()
  "Wait until telega has the stand-in account's chats."
  (+test-telegram-wait (lambda () (telega-chat-get (plist-get (car +test-telega-chats) :id) 'offline))
                       "telega's chats"))

(defun +test-telega--stop ()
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

;; ====== THE KEYRING ======
;; config/emacs/keyring.el's functions stood in for: no test reaches the
;; system's keyring (macOS's Keychain, the Secret Service).

(defvar +test-telegram-keyring nil
  "What the stand-in keyring holds: ((HOST USER PORT) . SECRET).")

(cl-defun +test-telegram--keyring-get (&key host user port)
  (cdr (assoc (list host user port) +test-telegram-keyring)))

(cl-defun +test-telegram--keyring-save (&key host user port secret)
  (setf (alist-get (list host user port) +test-telegram-keyring nil nil #'equal) secret)
  t)

(cl-defun +test-telegram--keyring-delete (&key host user port)
  (prog1 (and (assoc (list host user port) +test-telegram-keyring) t)
    (setq +test-telegram-keyring (seq-remove (lambda (entry) (equal (car entry) (list host user port)))
                                             +test-telegram-keyring))))

;; ====== THE BOT, SET UP ======

(defvar +my/telegram-bot-file)
(defvar +my/telegram-bot--token)
(defvar +my/telegram-bot--pairing)
(defvar +my/telegram-bot--pairing-read)
(defvar +my/telegram-bot--code)
(defvar +my/telegram-bot--offset)
(defvar +my/telegram-bot--handles)
(defvar +my/telegram-bot--by-message)
(defvar +my/telegram-bot--queue)
(defvar +my/telegram-bot--sent-times)
(defvar +my/telegram-bot--queue-timer)
(defvar +my/telegram-bot-ignored)

(defun +test-telegram-bot-paired ()
  "The bot set up (its token in the stand-in keyring) and paired with you,
polling the stand-in."
  (+my/telegram-bot--save-pairing (list :bot "stand_in_emacs_bot" :bot-id 777000
                                        :user-id 4242 :chat-id 4242 :name "Me"))
  (+test-telegram--keyring-save :host "api.telegram.org" :user "stand_in_emacs_bot"
                                :secret +test-telegram-bot-token)
  (setq +my/telegram-bot--token nil)
  (+my/telegram-bot-start)
  (+test-telegram-wait #'+test-telegram-bot-polling-p "the bot polling"))

(defun +test-telegram-bot--reset-module ()
  "The bot module's state (config/telegram/bot.el) emptied, if it's loaded:
not polling, no pairing (its file gone), no message sent."
  (when (fboundp '+my/telegram-bot-stop)
    (+my/telegram-bot-stop)
    (when (timerp +my/telegram-bot--queue-timer) (cancel-timer +my/telegram-bot--queue-timer))
    (when (file-exists-p +my/telegram-bot-file) (delete-file +my/telegram-bot-file))
    (+my/telegram-bot--clear-queue)
    (setq +my/telegram-bot--token nil
          +my/telegram-bot--pairing nil
          +my/telegram-bot--pairing-read nil
          +my/telegram-bot--code nil
          +my/telegram-bot--offset 0
          +my/telegram-bot--queue nil
          +my/telegram-bot--sent-times nil
          +my/telegram-bot--queue-timer nil
          +my/telegram-bot-ignored nil)
    (clrhash +my/telegram-bot--handles)
    (clrhash +my/telegram-bot--by-message)))

;; ====== BOTH ======

(defun +test-telegram-wait (predicate &optional what seconds)
  "Wait until PREDICATE is non-nil (at most SECONDS, 5), timers and processes
running meanwhile; its value. Never: the test fails, saying WHAT."
  (let ((end (+ (float-time) (or seconds 5)))
        value)
    (while (and (not (setq value (funcall predicate)))
                (< (float-time) end))
      (accept-process-output nil 0.01))
    (or value (ert-fail (list "Waited in vain" (or what predicate))))))

(defun +test-telegram-settle (&optional seconds)
  "Let timers and processes run for SECONDS (0.05): what's due delivered."
  (let ((end (+ (float-time) (or seconds 0.05))))
    (while (< (float-time) end)
      (accept-process-output nil 0.01))))

(defmacro +test-telegram-with (&rest body)
  "BODY with the stand-in Telegram (see above): the Bot API's calls answered
by it, telega's server stood in for, telega-directory a folder of the
test's; everything emptied before and after, telega stopped. A method or
URL the stand-in doesn't know fails the test. telega is loaded first: its
functions stood in for would be its own again once it loaded."
  (declare (indent 0))
  `(progn
     (require 'telega)
     (+test-telegram-bot--reset)
     (+test-telegram-bot--reset-module)
     (+test-telega--reset)
     (setq +test-telegram-keyring nil)
     (dlet ((+my/telegram-bot-http-function #'+test-telegram-bot-http)
            (telega-directory (file-name-as-directory (make-temp-file (+test-tmp-file "telega/dir-") t))))
       (dlet ((telega-server-libs-prefix (expand-file-name "tdlib/" telega-directory)))
         (cl-letf (((symbol-function 'telega-server--ensure-build) #'ignore)
                   ((symbol-function 'telega-server--process-command)
                    (lambda (&rest _) (+test-telega--server-script)))
                   ((symbol-function 'telega-server--send) #'+test-telega--send)
                   ((symbol-function '+my/keyring-get) #'+test-telegram--keyring-get)
                   ((symbol-function '+my/keyring-save) #'+test-telegram--keyring-save)
                   ((symbol-function '+my/keyring-delete) #'+test-telegram--keyring-delete)
                   ;; Nothing reaches the network: no URL fetched.
                   ((symbol-function 'url-retrieve)
                    (lambda (url &rest _) (push url +test-telegram-bot-unknown) nil)))
           (advice-add 'telega-server--start :after #'+test-telega--started-a)
           (unwind-protect
               (progn ,@body
                      (should-not +test-telegram-bot-unknown))
             (advice-remove 'telega-server--start #'+test-telega--started-a)
             (+test-telega--stop)
             (+test-telegram-bot--reset-module)
             (+test-telegram-bot--reset)))))))

(provide 'helper-telegram)
