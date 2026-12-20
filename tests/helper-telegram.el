;;; tests/helper-telegram.el -*- lexical-binding: t; -*-
;; A stand-in Telegram for the tests: no network, no account, ever. Two
;; halves, as this config talks to Telegram two ways (docs/telegram.md):
;;
;; THE BOT API (the bot the agents reach you through): its HTTPS calls go
;; through `+my/telegram-bot-http-function' (METHOD PARAMS CALLBACK), bound
;; here to `+test-telegram-bot-http', which answers them as Telegram does,
;; later (as curl would): getMe, getUpdates (held until an update is fed:
;; long polling), sendMessage, editMessageText, editMessageReplyMarkup,
;; answerCallbackQuery, sendDocument, sendPhoto, setMyCommands,
;; deleteMyCommands, getFile,
;; deleteMessage, createForumTopic, editForumTopic, deleteForumTopic,
;; setMessageReaction, setMySettings, getChat, getChatMember, leaveChat,
;; closeForumTopic, reopenForumTopic, unpinChatMessage; each call
;; recorded. A message deleted (deleteMessage) is gone: its edit not found.
;; A group's latest pinned message (`+test-telegram-bot-pinned') is in its
;; getChat. Groups
;; (`+test-telegram-bot-groups': a crew's, `+test-telegram-group', topics on,
;; the bot an admin with Manage Topics as `+test-telegram-bot-member' says):
;; messages fed there (`+test-telegram-bot-message' :chat), the bot added or
;; removed (`+test-telegram-bot-membership'); messages sent to a topic
;; carry it, and yours in one (`+test-telegram-bot-message' :thread) too.
;; Updates fed by the test: a message from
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
;; would: the login's steps as `+my/telegram-standin-auth' says, the chats
;; (`+my/telegram-standin-chats', sent as updateNewChat on loadChats), their users,
;; their history, a message sent; anything else "ok". Events fed by the test
;; (`+my/telegram-standin-event', `+my/telegram-standin-message'), handled before they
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

(defconst +test-telegram-group
  '(:id -1001500 :type "supergroup" :title "Crew proj" :is_forum t)
  "A group of yours, its topics on: a crew's.")

(defconst +test-telegram-other-group
  '(:id -1001600 :type "supergroup" :title "Other" :is_forum t)
  "Another group of yours, topics on.")

(defvar +test-telegram-bot-groups (list +test-telegram-group +test-telegram-other-group)
  "The groups the stand-in knows (getChat), as Telegram describes them.")

(defvar +test-telegram-bot-member '(:status "administrator" :can_manage_topics t)
  "The bot's membership in the groups (getChatMember), its :user added.")

(defvar +test-telegram-bot-pinned nil
  "Each group's latest pinned message: ((CHAT . MESSAGE-ID)...).")

(defvar +test-telegram-bot-deleted nil
  "The messages deleted (deleteMessage): ((CHAT . MESSAGE-ID)...).")

(defvar +test-telegram-bot-calls nil
  "The Bot API calls made, the latest first: (METHOD . PARAMS).")

(defvar +test-telegram-bot-sent nil
  "The messages the bot sent (sendMessage, sendDocument, sendPhoto), the
latest first: their PARAMS, with :message_id the one given.")

(defvar +test-telegram-bot-topics nil
  "Non-nil: the bot has topics on (getMe's has_topics_enabled).")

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
    (cond ((equal id (plist-get +test-telegram-you :id))
           (list :id id :type "private" :first_name "Me" :username "me"))
          ((seq-find (lambda (chat) (equal (plist-get chat :id) id)) +test-telegram-bot-groups))
          (t (list :id id :type "private")))))

(defun +test-telegram-bot--message (params &rest extra)
  "A message the bot sent with PARAMS, as Telegram returns it."
  (append (list :message_id (cl-incf +test-telegram-bot--message-id)
                :from +test-telegram-bot-me
                :chat (+test-telegram-bot--chat params)
                :date (cl-incf +test-telegram-bot--date))
          extra
          (and (plist-get params :message_thread_id)
               (list :message_thread_id (plist-get params :message_thread_id) :is_topic_message t))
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
    ("getMe" (+test-telegram-bot--ok (append +test-telegram-bot-me
                                             (and +test-telegram-bot-topics (list :has_topics_enabled t)))))
    ("createForumTopic"
     (+test-telegram-bot--ok (list :message_thread_id (cl-incf +test-telegram-bot--message-id)
                                   :name (plist-get params :name) :icon_color (or (plist-get params :icon_color) 7322096))))
    ("setMySettings"
     (when (plist-member params :has_topics_enabled)
       (setq +test-telegram-bot-topics (plist-get params :has_topics_enabled)))
     (+test-telegram-bot--ok t))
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
     (if (member (cons (plist-get params :chat_id) (plist-get params :message_id)) +test-telegram-bot-deleted)
         (list :ok nil :error_code 400 :description "Bad Request: message to edit not found")
       (+test-telegram-bot--ok (+test-telegram-bot--message params))))
    ("deleteMessage"
     (push (cons (plist-get params :chat_id) (plist-get params :message_id)) +test-telegram-bot-deleted)
     (+test-telegram-bot--ok t))
    ("unpinChatMessage"
     (setf (alist-get (plist-get params :chat_id) +test-telegram-bot-pinned nil t #'equal) nil)
     (+test-telegram-bot--ok t))
    ((or "answerCallbackQuery" "setMyCommands" "deleteMyCommands" "editForumTopic" "setMessageReaction"
         "deleteForumTopic" "leaveChat" "closeForumTopic" "reopenForumTopic")
     (+test-telegram-bot--ok t))
    ("getChat"
     (if-let* ((chat (seq-find (lambda (chat) (equal (plist-get chat :id) (plist-get params :chat_id)))
                               +test-telegram-bot-groups)))
         (+test-telegram-bot--ok (append chat
                                         (when-let* ((pinned (alist-get (plist-get chat :id) +test-telegram-bot-pinned
                                                                        nil nil #'equal)))
                                           (list :pinned_message (list :message_id pinned :chat chat)))))
       (list :ok nil :error_code 400 :description "Bad Request: chat not found")))
    ("getChatMember"
     (+test-telegram-bot--ok (append (list :user (if (equal (plist-get params :user_id) (plist-get +test-telegram-bot-me :id))
                                                    +test-telegram-bot-me
                                                  (list :id (plist-get params :user_id))))
                                     +test-telegram-bot-member)))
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

(cl-defun +test-telegram-bot-message (text &key (from +test-telegram-you) reply-to voice thread chat extra)
  "Feed a message TEXT to the bot from FROM (you): a reply to REPLY-TO (a
message's id the bot sent), a voice note when VOICE (its seconds), in topic
THREAD (not a reply: as Telegram's apps send it, a reply to the topic's
first message), in CHAT (a group, as Telegram describes it; nil: FROM's
chat with the bot), with EXTRA (a plist: more of the message). The
update."
  (+test-telegram-bot-feed
   (list :message
         (append (list :message_id (cl-incf +test-telegram-bot--message-id)
                       :from from
                       :chat (or chat (list :id (plist-get from :id) :type "private" :first_name (plist-get from :first_name)))
                       :date (cl-incf +test-telegram-bot--date))
                 extra
                 (and text (list :text text))
                 (and thread (list :message_thread_id thread :is_topic_message t))
                 (and thread (not reply-to)
                      (list :reply_to_message
                            (list :message_id thread :from from
                                  :chat (or chat (list :id (plist-get from :id) :type "private"))
                                  :message_thread_id thread
                                  :forum_topic_created (list :name "topic" :icon_color 7322096))))
                 (and voice (list :voice (list :file_id (format "voice%d" +test-telegram-bot--message-id)
                                               :file_unique_id "v" :duration voice :mime_type "audio/ogg")))
                 (and reply-to
                      (list :reply_to_message
                            (let ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) reply-to))
                                                  +test-telegram-bot-sent)))
                              (list :message_id reply-to :from +test-telegram-bot-me
                                    :chat (or chat (list :id (plist-get from :id) :type "private"))
                                    :text (or (plist-get sent :text) "")))))))))

(cl-defun +test-telegram-bot-press (data message-id &key (from +test-telegram-you) chat thread)
  "Feed a button pressed: its DATA, on the bot's message MESSAGE-ID (in
CHAT, a group; nil: FROM's chat with the bot), in topic THREAD (nil: the
one it was sent to, if any). The update."
  (let* ((sent (seq-find (lambda (params) (equal (plist-get params :message_id) message-id))
                         +test-telegram-bot-sent))
         (thread (or thread (plist-get sent :message_thread_id))))
    (+test-telegram-bot-feed
     (list :callback_query
           (list :id (format "cb%d" (1+ +test-telegram-bot--update-id))
                 :from from
                 :message (append (list :message_id message-id :from +test-telegram-bot-me
                                        :chat (or chat (list :id (plist-get from :id) :type "private"))
                                        :text (or (plist-get sent :text) ""))
                                  (and thread (list :message_thread_id thread :is_topic_message t)))
                 :chat_instance "1"
                 :data data)))))

(cl-defun +test-telegram-bot-membership (chat status &key (from +test-telegram-you) (old "left"))
  "Feed the bot's membership in CHAT (a group) changed from OLD to STATUS
\(member, administrator, left, kicked), by FROM. The update."
  (+test-telegram-bot-feed
   (list :my_chat_member
         (list :chat chat :from from :date (cl-incf +test-telegram-bot--date)
               :old_chat_member (list :user +test-telegram-bot-me :status old)
               :new_chat_member (list :user +test-telegram-bot-me :status status)))))

(defun +test-telegram-bot-sent-to (chat &optional thread)
  "The PARAMS of the messages the bot sent to CHAT (an id), in THREAD if
given, the oldest first."
  (reverse (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) chat)
                                             (or (not thread) (equal (plist-get params :message_thread_id) thread))))
                       +test-telegram-bot-sent)))

(defun +test-telegram-bot-calls-of (method)
  "The PARAMS of each call of METHOD, the oldest first."
  (nreverse (mapcar #'cdr (seq-filter (lambda (call) (equal (car call) method)) +test-telegram-bot-calls))))

(defun +test-telegram-bot-last-sent ()
  "The PARAMS of the last message the bot sent."
  (car +test-telegram-bot-sent))

(defconst +test-telegram-phone '((3 . 7) (2 . 14) (1 . 30))
  "What a phone shows of a button uncut, by how many share its row:
\((COUNT . COLUMNS)...). A third of its width cut \"📄 raf2.9.2\".")

(defun +test-telegram-fits-a-phone (markup)
  "MARKUP's buttons (a message's reply_markup), checked to read uncut on a
phone (`+test-telegram-phone'): each label's width against its row's
share, no more than three a row. Their labels, row after row."
  (let ((rows (mapcar (lambda (row) (mapcar (lambda (button) (plist-get button :text)) row))
                      (plist-get markup :inline_keyboard))))
    (dolist (row rows)
      (should (<= (length row) 3))
      (dolist (label row)
        (should (<= (string-width label) (alist-get (length row) +test-telegram-phone)))))
    rows))

(defun +test-telegram-bot-polling-p ()
  "Non-nil if a getUpdates is waiting (the bot polls)."
  (and +test-telegram-bot--polling t))

(defun +test-telegram-bot-handled ()
  "Wait until the bot has handled every update fed so far: its getUpdates'
offset past the last one (set as each is handled, in the same turn)."
  (+test-telegram-wait (lambda () (> +my/telegram-bot--offset +test-telegram-bot--update-id))
                       "the bot handling the updates fed"))

(defun +test-telegram-bot--reset ()
  (setq +test-telegram-bot-calls nil
        +test-telegram-bot-sent nil
        +test-telegram-bot-pinned nil
        +test-telegram-bot-deleted nil
        +test-telegram-bot-updates nil
        +test-telegram-bot-replies nil
        +test-telegram-bot-unknown nil
        +test-telegram-bot-topics nil
        +test-telegram-bot--polling nil
        +test-telegram-bot--update-id 100
        +test-telegram-bot--message-id 1000))

;; ====== TELEGA ======
;; The stand-in itself: examples/telegram/stand-in.el (the example uses it too).

(load (expand-file-name "examples/telegram/stand-in" +test-root) nil t)

(defun +test-telega-start ()
  "Start telega on the stand-in server (`M-x telega', not shown). Logged in
already (`+my/telegram-standin-auth' \"Ready\"): waits until its chats are loaded."
  (require 'telega)
  (telega t)
  (when (equal +my/telegram-standin-auth "Ready")
    (+test-telega-wait-chats)))

(defun +test-telega-wait-chats ()
  "Wait until telega has the stand-in account's chats."
  (+test-telegram-wait (lambda () (telega-chat-get (plist-get (car +my/telegram-standin-chats) :id) 'offline))
                       "telega's chats"))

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
(defvar +my/telegram-bot-qrencode-program)
(defvar +my/telegram-bot--ignored-chats)
(defvar +my/telegram-groups--links)
(defvar +my/telegram-groups--read)
(defvar +my/telegram-groups-file)
(defvar +my/telegram-crew-topics--waiting)
(defvar +my/telegram-crew-topics--refused)
(defvar +my/telegram-crew-link--waiting)
(defvar +my/telegram-crew-link--groups)
(defvar +my/telegram-crew-live--quitting)
(defvar +my/telegram-crew-live)
(defvar +my/telegram-crew-agents)
(defvar +my/telegram-crew-monitors)
(defvar +my/telegram-crew-activity)
(defvar +my/telegram-crew-agents--answers)
(defvar +my/telegram-crew-requests)
(defvar +my/telegram-crew-requests--waiting)
(defvar +my/telegram-crew-issues)
(defvar +my/telegram-crew-issues--data)
(defvar +my/telegram-crew-issues--started)
(defvar +my/telegram-crew-issues--asking)
(defvar +my/telegram-crew-pulse)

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

(defun +test-telegram-bot-setup-code ()
  "Set the bot up on the stand-in (`+my/telegram-bot-setup'): the pairing's
code, from the link *Telegram bot* shows (not popped up)."
  (let (code)
    (cl-letf (((symbol-function 'pop-to-buffer)
               (lambda (buffer &rest _)
                 (with-current-buffer buffer
                   (goto-char (point-min))
                   (re-search-forward "https://t\\.me/[A-Za-z0-9_]+\\?start=\\([A-Za-z0-9_-]+\\)")
                   (setq code (match-string 1))))))
      (+my/telegram-bot-setup +test-telegram-bot-token)
      (+test-telegram-wait (lambda () code) "the pairing's link shown"))
    code))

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
          +my/telegram-bot-ignored nil
          +my/telegram-bot--ignored-chats nil)
    (clrhash +my/telegram-bot--handles)
    (clrhash +my/telegram-bot--by-message))
  (when (boundp '+my/telegram-crew-topics--waiting)
    (clrhash +my/telegram-crew-topics--waiting)
    (setq +my/telegram-crew-topics--refused nil))
  (when (boundp '+my/telegram-crew-link--waiting)
    (setq +my/telegram-crew-link--waiting nil
          +my/telegram-crew-link--groups nil))
  (when (boundp '+my/telegram-crew-live--quitting)
    (setq +my/telegram-crew-live--quitting nil))
  (when (fboundp '+my/telegram-crew-live--forget)
    (+my/telegram-crew-live--forget))
  (when (fboundp '+my/telegram-crew-listing--forget-all)
    (+my/telegram-crew-listing--forget-all))
  (when (boundp '+my/telegram--hands)
    (clrhash +my/telegram--hands))
  (when (boundp '+my/telegram-crew-agents--answers)
    (clrhash +my/telegram-crew-agents--answers))
  (when (boundp '+my/telegram-crew-requests--waiting)
    (clrhash +my/telegram-crew-requests--waiting))
  (when (boundp '+my/telegram-crew-threads--laid-out)
    (clrhash +my/telegram-crew-threads--laid-out))
  (when (boundp '+my/telegram-crew-issues--data)
    (clrhash +my/telegram-crew-issues--data)
    (clrhash +my/telegram-crew-issues--started)
    (setq +my/telegram-crew-issues--asking nil))
  (when (fboundp '+my/telegram-crew-pulse--forgotten-h)
    (+my/telegram-crew-pulse--forgotten-h))
  (when (boundp '+my/telegram-groups--links)
    (setq +my/telegram-groups--links nil
          +my/telegram-groups--read nil)
    (when (file-exists-p +my/telegram-groups-file) (delete-file +my/telegram-groups-file))))

;; ====== A CREW ======
;; The agent-workspace package stood in for (config/agent-workspace.el): a
;; crew in /proj/, its agents plists (:name :role :colour :project :state
;; :branch :loop :events...), changed in place by the test; what it's asked
;; recorded. Waking an agent whose role is in `+test-telegram-crew-full'
;; refused, as at its max; looping one with :no-labels, refused.

(defvar +test-telegram-crew-agents nil "The stand-in crew's agents, in order.")

(defvar +test-telegram-crew-done nil
  "What the crew was asked, the latest first: (send NAME TEXT ARGS...),
\(room :kind ...).")

(defvar +test-telegram-crew-full nil
  "Roles at their max in the stand-in crew: waking one of theirs refused.")

(defvar +test-telegram-crew-submitted-function nil
  "Called with (AGENT TEXT) as the stand-in agent-workspace-send submits
TEXT to AGENT (not working): within the call, as agent-shell's
input-submitted comes.")

(defun +test-telegram-crew-agent (name)
  "The stand-in crew's agent NAME."
  (seq-find (lambda (agent) (equal (plist-get agent :name) name)) +test-telegram-crew-agents))

(defun +test-telegram-crew--recipients (_project text)
  "Who TEXT goes to, as the room's compose line says: #NAME, #ROLE (the
first free), #all (those awake): (AGENTS . MESSAGE), or (nil . WHY)."
  (if (not (string-match "\\`#\\([a-z][a-z0-9-]*\\)\\s-*" text))
      (cons nil "Say who: #name, #role or #all")
    (let ((name (match-string 1 text))
          (message (string-trim (substring text (match-end 0)))))
      (cond ((equal name "all")
             (cons (seq-filter (lambda (agent) (not (memq (plist-get agent :state) '(home asleep))))
                               +test-telegram-crew-agents)
                   message))
            ((+test-telegram-crew-agent name) (cons (list (+test-telegram-crew-agent name)) message))
            ((seq-find (lambda (agent) (equal (plist-get agent :role) name)) +test-telegram-crew-agents)
             (cons (list (seq-find (lambda (agent) (equal (plist-get agent :role) name)) +test-telegram-crew-agents))
                   message))
            (t (cons nil (format "No agent or role %s" name)))))))

(defmacro +test-telegram-crew (&rest body)
  "BODY on the stand-in Telegram, the bot paired, a crew in /proj/: ada
\(builder, blue) and ken (reviewer, magenta), at their desks; its group
not linked yet (`+test-telegram-crew-link')."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+test-telegram-crew-agents
            (list (list :name "ada" :role "builder" :colour "blue" :project "/proj/" :state 'desk)
                  (list :name "ken" :role "reviewer" :colour "magenta" :project "/proj/" :state 'desk)))
           (+test-telegram-crew-done nil)
           (+test-telegram-crew-full nil)
           (inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () '("/proj/")))
                 ((symbol-function 'agent-workspace-agents)
                  (lambda (&optional project) (and (equal project "/proj/") +test-telegram-crew-agents)))
                 ;; Its roles' order: as they were made (ada the builder
                 ;; first, then ken the reviewer).
                 ((symbol-function 'agent-workspace-agents-by-role)
                  (lambda (&optional project) (and (equal project "/proj/") +test-telegram-crew-agents)))
                 ((symbol-function 'agent-workspace-agent)
                  (lambda (name &optional project) (and (equal project "/proj/") (+test-telegram-crew-agent name))))
                 ((symbol-function 'agent-workspace-agent-name) (lambda (agent) (plist-get agent :name)))
                 ((symbol-function 'agent-workspace-agent-role) (lambda (agent) (plist-get agent :role)))
                 ((symbol-function 'agent-workspace-agent-colour) (lambda (agent) (plist-get agent :colour)))
                 ((symbol-function 'agent-workspace-agent-project) (lambda (agent) (plist-get agent :project)))
                 ((symbol-function 'agent-workspace-agent-state) (lambda (agent) (plist-get agent :state)))
                 ((symbol-function 'agent-workspace-agent-since) (lambda (agent) (plist-get agent :since)))
                 ((symbol-function 'agent-workspace-agent-error) (lambda (agent) (plist-get agent :error)))
                 ((symbol-function 'agent-workspace-agent-issue) (lambda (agent) (plist-get agent :issue)))
                 ((symbol-function 'agent-workspace-agent-issue-title) (lambda (agent) (plist-get agent :issue-title)))
                 ((symbol-function 'agent-workspace-agent-loop) (lambda (agent) (plist-get agent :loop)))
                 ((symbol-function 'agent-workspace-agent-branch) (lambda (agent) (plist-get agent :branch)))
                 ((symbol-function 'agent-workspace-inbox-count) (lambda (agent) (or (plist-get agent :events) 0)))
                 ((symbol-function 'agent-workspace-sleep)
                  (lambda (agent)
                    (push (list 'sleep (plist-get agent :name)) +test-telegram-crew-done)
                    (plist-put agent :state 'asleep)))
                 ((symbol-function 'agent-workspace-wake)
                  (lambda (agent)
                    (when (member (plist-get agent :role) +test-telegram-crew-full)
                      (user-error "1 %s runs already, as many as the role allows" (plist-get agent :role)))
                    (push (list 'wake (plist-get agent :name)) +test-telegram-crew-done)
                    (plist-put agent :state 'waking)))
                 ((symbol-function 'agent-workspace-loop-set)
                  (lambda (agent on &optional _why)
                    (when (and on (plist-get agent :no-labels))
                      (user-error "%s's role, %s, has no labels: no issue is its to take"
                                  (plist-get agent :name) (plist-get agent :role)))
                    (push (list 'loop (plist-get agent :name) (and on t)) +test-telegram-crew-done)
                    (plist-put agent :loop (and on t))))
                 ((symbol-function 'agent-workspace-agent-buffer) (lambda (agent) (plist-get agent :buffer)))
                 ((symbol-function 'agent-workspace-live-p)
                  (lambda (agent) (not (memq (plist-get agent :state) '(home asleep)))))
                 ((symbol-function 'agent-workspace-buffer-agent)
                  (lambda (&optional buffer)
                    (seq-find (lambda (agent) (eq (plist-get agent :buffer) (or buffer (current-buffer))))
                              +test-telegram-crew-agents)))
                 ((symbol-function 'agent-workspace-agent-ask) (lambda (agent) (plist-get agent :ask)))
                 ;; Its hand's key while it's raised, as agent-workspace's.
                 ((symbol-function 'agent-workspace-hand-key)
                  (lambda (agent) (and (eq (plist-get agent :state) 'hand) (plist-get (plist-get agent :ask) :key))))
                 ((symbol-function 'agent-workspace-state-text) (lambda (agent) (plist-get (plist-get agent :ask) :text)))
                 ;; Its ask's :options (a question's), else a permission's.
                 ((symbol-function 'agent-workspace-hand-options)
                  (lambda (agent)
                    (mapcar (lambda (label) (cons label #'ignore))
                            (or (plist-get (plist-get agent :ask) :options) '("Allow" "Reject" "Go to it")))))
                 ;; A question in its session takes your words if its ask
                 ;; says :takes-text.
                 ((symbol-function 'agent-workspace-hand-takes-text-p)
                  (lambda (agent)
                    (and (eq (plist-get agent :state) 'hand) (plist-get (plist-get agent :ask) :takes-text) t)))
                 ;; Answered, its hand lowered within the call (as agent-
                 ;; shell's elicitation-response can do it).
                 ((symbol-function 'agent-workspace-hand-answer-text)
                  (lambda (agent text &optional key)
                    (when (and key (not (equal key (plist-get (plist-get agent :ask) :key))))
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (unless (plist-get (plist-get agent :ask) :takes-text)
                      (user-error "%s asks nothing a text answers (%s): nothing answered"
                                  (plist-get agent :name) (plist-get (plist-get agent :ask) :text)))
                    (push (list 'answer-text (plist-get agent :name) text) +test-telegram-crew-done)
                    (plist-put agent :state 'working)
                    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working)))
                 ((symbol-function 'agent-workspace-hand-answer)
                  (lambda (agent label key)
                    (unless (equal key (plist-get (plist-get agent :ask) :key))
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (push (list 'answer (plist-get agent :name) label) +test-telegram-crew-done)))
                 ;; Its ask's :questions (agent-workspace-hand-questions'
                 ;; plists); answered or declined all at once, with its
                 ;; key, its hand lowered within the call.
                 ((symbol-function 'agent-workspace-hand-questions)
                  (lambda (agent)
                    (and (eq (plist-get agent :state) 'hand) (plist-get (plist-get agent :ask) :questions))))
                 ((symbol-function 'agent-workspace-hand-answer-questions)
                  (lambda (agent answers &optional key)
                    (when (and key (not (equal key (plist-get (plist-get agent :ask) :key))))
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (dolist (question (plist-get (plist-get agent :ask) :questions))
                      (unless (cdr (assoc (plist-get question :key) answers))
                        (user-error "No answer to \"%s\": nothing answered" (plist-get question :title))))
                    (push (list 'answer-questions (plist-get agent :name) answers) +test-telegram-crew-done)
                    (plist-put agent :state 'working)
                    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working)))
                 ((symbol-function 'agent-workspace-hand-decline-questions)
                  (lambda (agent &optional key)
                    (when (and key (not (equal key (plist-get (plist-get agent :ask) :key))))
                      (user-error "%s no longer asks that: nothing declined" (plist-get agent :name)))
                    (push (list 'decline-questions (plist-get agent :name)) +test-telegram-crew-done)
                    (plist-put agent :state 'working)
                    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand 'working)))
                 ((symbol-function 'agent-workspace-restart)
                  (lambda (agent)
                    (push (list 'restart (plist-get agent :name)) +test-telegram-crew-done)
                    (plist-put agent :state 'desk)))
                 ((symbol-function 'agent-workspace-interrupt)
                  (lambda (agent)
                    (when (memq (plist-get agent :state) '(home asleep))
                      (user-error "%s is %s" (plist-get agent :name) (plist-get agent :state)))
                    (push (list 'interrupt (plist-get agent :name)) +test-telegram-crew-done)))
                 ((symbol-function 'agent-workspace-recipients) #'+test-telegram-crew--recipients)
                 ((symbol-function 'agent-workspace-send)
                  (lambda (agent text &rest args)
                    (when (memq (plist-get agent :state) '(home asleep))
                      (user-error "%s is %s" (plist-get agent :name) (plist-get agent :state)))
                    (push (append (list 'send (plist-get agent :name) text) args) +test-telegram-crew-done)
                    (if (memq (plist-get agent :state) '(working hand))
                        'queued
                      ;; Submitted at once, as agent-shell does: its turn
                      ;; starts within the call.
                      (when +test-telegram-crew-submitted-function
                        (funcall +test-telegram-crew-submitted-function agent text))
                      'sent)))
                 ((symbol-function 'agent-workspace-room-post)
                  (lambda (_project &rest entry) (push (cons 'room entry) +test-telegram-crew-done))))
         (provide 'agent-workspace-core)
         ,@body))))

(defun +test-telegram-crew-link ()
  "The stand-in crew linked to `+test-telegram-group': each agent's topic
made."
  (+my/telegram-groups--link "/proj/" +test-telegram-group nil)
  (+test-telegram-wait (lambda () (= (length (+my/telegram-group-topics "/proj/")) (length +test-telegram-crew-agents)))
                       "the agents' topics"))

(defun +test-telegram-crew-raise (name key text &rest ask)
  "Agent NAME raises its hand (its ask KEY saying TEXT, with ASK: :kind
question, :options its labels, :takes-text, :canvas...): its state hand,
the hooks told."
  (let ((agent (+test-telegram-crew-agent name)))
    (plist-put agent :ask (append (list :key key :text text) ask))
    (let ((old (plist-get agent :state)))
      (plist-put agent :state 'hand)
      (run-hook-with-args 'agent-workspace-state-change-functions agent old 'hand))))

(defun +test-telegram-crew-thread (name)
  "Agent NAME's topic in the stand-in crew's group."
  (plist-get (cdr (assoc name (+my/telegram-group-topics "/proj/"))) :thread))

;; ====== ITS AGENTS' SESSIONS ======
;; agent-shell stood in for: the subscriptions to a session's events kept
;; (`agent-shell-subscribe-to'), its events fired by the test.

(defvar +test-telegram-subscribed nil
  "agent-shell's subscriptions made: (BUFFER EVENT HANDLER), the latest first.")

(defun +test-telegram-session-fire (buffer event &rest data)
  "agent-shell's EVENT in BUFFER, with DATA (a plist): to its subscribers."
  (let ((event-data (cl-loop for (key value) on data by #'cddr collect (cons key value))))
    (pcase-dolist (`(,b ,e ,handler) (reverse +test-telegram-subscribed))
      (when (and (eq b buffer) (eq e event))
        (funcall handler (list (cons :event event) (cons :data event-data)))))))

(defmacro +test-telegram-crew-sessions (&rest body)
  "BODY with the stand-in crew linked, its agents' sessions `ada-session'
and `ken-session' watched (agent-shell stood in for: a prompt sent is
submitted at once), you away (`+my/presence-change-functions' none)."
  (declare (indent 0))
  `(let ((+test-telegram-subscribed nil)
         (+test-telegram-crew-submitted-function
          (lambda (agent text)
            (when (plist-get agent :buffer)
              (+test-telegram-session-fire (plist-get agent :buffer) 'input-submitted :prompt text)))))
     (cl-letf (((symbol-function 'agent-shell-subscribe-to)
                (cl-function (lambda (&key shell-buffer event on-event &allow-other-keys)
                               (push (list shell-buffer event on-event) +test-telegram-subscribed)))))
       (+test-telegram-crew
         (let ((+my/presence-change-functions nil))
           (+my/presence-set 'here)
           (+test-telegram-crew-link)
           (let ((ada-session (+test-buffer "ada · builder"))
                 (ken-session (+test-buffer "ken · reviewer")))
             (plist-put (+test-telegram-crew-agent "ada") :buffer ada-session)
             (plist-put (+test-telegram-crew-agent "ken") :buffer ken-session)
             (dolist (buffer (list ada-session ken-session))
               (with-current-buffer buffer (+my/telegram-crew-talk--watch-h)))
             (+my/presence-set 'away)
             (unwind-protect (progn ,@body)
               (+my/presence-set 'here)
               (clrhash +my/telegram--hands)
               (kill-buffer ada-session)
               (kill-buffer ken-session))))))))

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
     (+my/telegram-standin--reset)
     (setq +test-telegram-keyring nil)
     (dlet ((+my/telegram-bot-http-function #'+test-telegram-bot-http)
            ;; No live message under a turn's prompt: a test of them
            ;; turns them on.
            (+my/telegram-crew-live nil)
            ;; No Agents topic in a linked group: a test of it turns it
            ;; on.
            (+my/telegram-crew-agents nil)
            ;; No Monitors topic either: a test of it turns it on.
            (+my/telegram-crew-monitors nil)
            ;; No Activity topic either (the feed in General): a test of
            ;; it turns it on.
            (+my/telegram-crew-activity nil)
            ;; No Requests topic either: a test of it turns it on.
            (+my/telegram-crew-requests nil)
            ;; No Issues topic either: a test of it turns it on.
            (+my/telegram-crew-issues nil)
            ;; No Pulse topic either: a test of it turns it on.
            (+my/telegram-crew-pulse nil)
            ;; No qrencode run: a test wanting the pairing's QR code gives
            ;; its stand-in.
            (+my/telegram-bot-qrencode-program "+test-no-qrencode")
            (telega-directory (file-name-as-directory (make-temp-file (+test-tmp-file "telega/dir-") t))))
       (dlet ((telega-server-libs-prefix (expand-file-name "tdlib/" telega-directory)))
         (cl-letf (((symbol-function '+my/keyring-get) #'+test-telegram--keyring-get)
                   ((symbol-function '+my/keyring-save) #'+test-telegram--keyring-save)
                   ((symbol-function '+my/keyring-delete) #'+test-telegram--keyring-delete)
                   ;; Nothing reaches the network: no URL fetched.
                   ((symbol-function 'url-retrieve)
                    (lambda (url &rest _) (push url +test-telegram-bot-unknown) nil)))
           (+my/telegram-standin-on)
           (unwind-protect
               (progn ,@body
                      (should-not +test-telegram-bot-unknown))
             (+my/telegram-standin--stop)
             (+my/telegram-standin-off)
             (+test-telegram-bot--reset-module)
             (+test-telegram-bot--reset)))))))

(provide 'helper-telegram)
