;;; $DOOMDIR/config/telegram/bot.el -*- lexical-binding: t; -*-
;; The bot: Emacs's line to you on Telegram (config/telegram.el, THE BOT).
;; Loaded from config/telegram.el.
;;
;; WHO IT TALKS TO: the bot you made (its token kept: host api.telegram.org,
;; user its name; `+my/telegram-bot-token-get-function') and you, paired
;; once: your Telegram user and chat ids, with the bot's name and id, in
;; `+my/telegram-bot-file' (no secret). Anyone else writing to it is
;; ignored, never answered.
;;
;; RECEIVING: long polling (getUpdates, `+my/telegram-bot-poll-timeout'), a
;; call at a time, again as soon as one answers; the network down: again
;; after a while, longer each time (`+my/telegram-bot-retries'); the token
;; refused (401): stopped, said once. Your messages go to
;; `+my/telegram-bot-message-functions' with what the message they reply to
;; was about; a button pressed, to the callback of the message it's on.
;;
;; SENDING: `+my/telegram-bot-send' (text, buttons, a file or a photo, what
;; it's about, a callback for its buttons, a label on top; to your chat
;; with it, or a linked group's topic), queued, at most
;; `+my/telegram-bot-rate' a minute (Telegram's own limit: a 429's
;; retry_after, waited for). It returns a handle: `+my/telegram-bot-edit'
;; changes the message later (a question answered in Emacs meanwhile: its
;; buttons gone). Buttons laid out to read whole on a phone: as many a row
;; as it shows uncut (`+my/telegram-bot-per-row'), a label too long for a
;; row of its own cut (`+my/telegram-bot-short-labels').
;;
;; GROUPS (config/telegram/groups.el): your message in a linked group's
;; topic is about what the topic is (`+my/telegram-bot-group-thread-about-
;; function'); what the bot says while handling it goes to that topic
;; too.

(defvar +my/telegram-bot--pairing nil
  "Who the bot talks to: (:bot NAME :bot-id ID :user-id ID :chat-id ID
:name FIRST-NAME), read from `+my/telegram-bot-file'; :user-id nil while not
paired yet.")
(defvar +my/telegram-bot--pairing-read nil "Non-nil once the file was read.")
(defvar +my/telegram-bot--code nil
  "The pairing's code while it waits: (:code CODE :until TIME :wrong WHO),
WHO those who sent a wrong one, the latest first.")

(defvar +my/telegram-bot-qrencode-program "qrencode"
  "The qrencode run to draw the pairing's link as a QR code (the tests use a
stand-in).")

(defvar +my/telegram-bot--polling nil "Non-nil while the bot polls.")
(defvar +my/telegram-bot--generation 0
  "Bumped when polling stops: an answer to an earlier call is dropped.")
(defvar +my/telegram-bot--offset 0 "The next update's id (getUpdates' offset).")
(defvar +my/telegram-bot--failures 0 "Calls failed in a row (the network down).")
(defvar +my/telegram-bot--poll-timer nil "The next poll, when waiting to retry.")

(defvar +my/telegram-bot--next 0 "The last handle given.")
(defvar +my/telegram-bot--handles (make-hash-table)
  "Each message sent, by handle: (:about :callback :values :chat
:message-id :text).")
(defvar +my/telegram-bot--by-message (make-hash-table :test #'equal)
  "Each message sent's handle, by its chat and Telegram message id (an id
is its chat's own): (CHAT . ID).")
(defvar +my/telegram-bot--queue nil "Calls waiting for the rate: (METHOD PARAMS DONE).")
(defvar +my/telegram-bot--sent-times nil "When the last calls went, the latest first.")
(defvar +my/telegram-bot--queue-timer nil "The queue's next turn, when waiting.")
(defvar +my/telegram-bot--sending 0
  "Bumped when the queue is cleared (the bot forgotten): a call waiting to be
sent again (after a 429) is dropped.")

(defvar +my/telegram-bot-ignored nil
  "Updates from someone else than you, the latest first (their sender and
text): ignored, never answered.")

(defvar +my/telegram-bot-message-functions nil
  "Functions called with (MESSAGE ABOUT) for each message of yours to the
bot: MESSAGE Telegram's (a plist: :text, :voice, :reply_to_message...),
ABOUT what the message it replies to was about (nil: no reply, or one to a
message sent before Emacs started). The first returning non-nil took it;
none did: the bot says how to answer.")

(defvar +my/telegram-bot--reply-thread nil
  "The topic of your message (or button) being handled: what the bot says
meanwhile goes there.")

(defvar +my/telegram-bot--reply-chat nil
  "The group of your message (or button) being handled, nil in your chat
with the bot: what the bot says meanwhile goes there.")

(defvar +my/telegram-bot-button-functions nil
  "Functions called with (DATA CHAT MESSAGE-ID) for a button of yours
pressed whose data isn't a sent message's handle (KEY:INDEX): buttons
that work whenever pressed, after Emacs restarts too (an agent's card's,
config/telegram/crew-cards.el; a monitor's message's, crew-monitors.el).
The first returning non-nil took it; what the bot says meanwhile goes
where the message is. A string returned: the press's popup, on your
phone (`+my/telegram-bot-popup').")

(defvar +my/telegram-bot--popup nil
  "Non-nil while a button's press is answered with a popup
\(`+my/telegram-bot-popup'): a cons whose cdr is what the bot says
meanwhile, the latest first, kept for it rather than sent.")

(defconst +my/telegram-bot--popup-max 200
  "The characters a press's popup shows at most (Telegram's
answerCallbackQuery's text).")

(defvar +my/telegram-bot-group-functions nil
  "Functions called with a group's chat id: non-nil if it's linked, a chat
the bot hears you in besides yours with it (config/telegram/groups.el).")

(defvar +my/telegram-bot-unlinked-message-functions nil
  "Functions called with your MESSAGE in a group not linked: the first
returning non-nil took it (/link); none did, it's ignored.")

(defvar +my/telegram-bot-group-thread-about-function nil
  "Function called with (CHAT THREAD): what your message in topic THREAD of
linked group CHAT, not a reply, is about, or nil.")

(defvar +my/telegram-bot-group-thread-failed-functions nil
  "Functions called with (CHAT THREAD DESCRIPTION) when Telegram refused a
message to topic THREAD of group CHAT. The message is sent again to the
group's General.")

(defvar +my/telegram-bot-membership-functions nil
  "Functions called with (CHAT FROM STATUS OLD) when you add the bot to a
group, change its rights or remove it, or it can't write there any more:
CHAT Telegram's (a plist), FROM who did it (nil: unknown), STATUS its new
one, OLD its one before (member, administrator, left, kicked; nil:
unknown). Added by anyone else, it leaves.")

(defvar +my/telegram-bot-chat-changed-functions nil
  "Functions called with (MESSAGE), Telegram's own message saying a group
the bot is in changed, whoever did it: renamed (its :new_chat_title), or
made a supergroup, its id a new one (its :migrate_to_chat_id; turning a
basic group's topics on does it).")

(defvar +my/telegram-bot--ignored-chats nil
  "The chats whose messages were ignored and said so: said once each.")

(defvar +my/telegram-bot-forgotten-functions nil
  "Functions called with no argument once the bot is forgotten
\(`+my/telegram-bot-forget'): what they kept of it, gone too.")

(defvar +my/telegram-bot-paired-functions nil
  "Functions called with no argument once you're paired.")

(defvar +my/telegram-bot-started-functions nil
  "Functions called with no argument when the bot starts polling, set up
and paired (its commands registered: config/telegram/commands.el).")

;; WHAT IT TAKES FROM WHAT'S AROUND IT: your presence, where its token is
;; kept. Options, set by whoever loads it (config/telegram.el).
(defvar +my/telegram-presence-function nil
  "Function called with no argument: your presence, a plist (:state STATE
:since TIME :note NOTE :until TIME), STATE here, away or quiet; when it
began, away's note (\"back at 15:00\"), quiet's end. nil: not known,
taken as neither here nor away: no answer or hand forwarded by itself,
the topics' messages kept up to date.")

(defvar +my/telegram-presence-set-function nil
  "Function setting your presence, called with (STATE &key NOTE UNTIL BY):
STATE here, away or quiet, away's NOTE, quiet's UNTIL (a time), BY
`telegram' (/away, /quiet, /here from your phone). nil: those commands
say your presence isn't kept here.")

(defvar +my/telegram-presence-change-functions nil
  "Functions called with (OLD NEW) when your presence changes (here, away,
quiet), once told by `+my/telegram-presence-changed'.")

(defvar +my/telegram-bot-token-get-function #'+my/telegram-bot-auth-source-get
  "Function called with (:host HOST :user USER), returning the secret kept
for them, or nil: the bot's token (HOST api.telegram.org, USER the bot's
name). Its default reads auth-source (`auth-sources').")

(defvar +my/telegram-bot-token-save-function #'+my/telegram-bot-auth-source-save
  "Function called with (:host HOST :user USER :secret SECRET): SECRET kept
for them, replacing one kept; an error if it couldn't. Its default,
auth-source's first source that can write (a file, the Secret Service),
which can't replace one: said.")

(defvar +my/telegram-bot-token-delete-function #'+my/telegram-bot-auth-source-delete
  "Function called with (:host HOST :user USER): their secret no longer
kept. Its default, auth-source's (few of its sources can delete: then
said, to do by hand).")

(defvar +my/telegram-bot-token-read-function #'read-passwd
  "Function called with (PROMPT CONFIRM) asking you for the bot's token,
unseen as it's typed (`read-passwd''s arguments).")

;; WHO IT TALKS TO
(defun +my/telegram-bot-pairing ()
  "Who the bot talks to (see `+my/telegram-bot--pairing'), or nil."
  (unless +my/telegram-bot--pairing-read
    (setq +my/telegram-bot--pairing-read t
          +my/telegram-bot--pairing
          (and (file-readable-p +my/telegram-bot-file)
               (ignore-errors
                 (with-temp-buffer
                   (insert-file-contents +my/telegram-bot-file)
                   (read (current-buffer)))))))
  +my/telegram-bot--pairing)

(defun +my/telegram-bot--save-pairing (pairing)
  "Remember PAIRING (no secret in it)."
  (setq +my/telegram-bot--pairing pairing
        +my/telegram-bot--pairing-read t)
  (make-directory (file-name-directory +my/telegram-bot-file) t)
  (with-temp-file +my/telegram-bot-file
    (insert ";; The Telegram bot and who it talks to (config/telegram/bot.el): no secret.\n")
    (prin1 pairing (current-buffer))
    (insert "\n")))

(defun +my/telegram-bot-id ()
  "The bot's Telegram user id, or nil."
  (plist-get (+my/telegram-bot-pairing) :bot-id))

(defun +my/telegram-bot-paired-p ()
  "Non-nil once the bot has you: set up and paired."
  (and (plist-get (+my/telegram-bot-pairing) :user-id) t))

(defun +my/telegram-bot--token-get ()
  "The bot's token: from memory, else where it's kept (then held)."
  (or +my/telegram-bot--token
      (when-let* ((bot (plist-get (+my/telegram-bot-pairing) :bot)))
        (setq +my/telegram-bot--token
              (funcall +my/telegram-bot-token-get-function :host "api.telegram.org" :user bot)))))

(defun +my/telegram-bot--you-p (user)
  "Non-nil if USER (Telegram's, a plist) is you."
  (and user (equal (plist-get user :id) (plist-get (+my/telegram-bot-pairing) :user-id))))

(defun +my/telegram-bot-chat ()
  "Your chat with the bot (its id), or nil."
  (plist-get (+my/telegram-bot-pairing) :chat-id))

(defun +my/telegram-bot-group-p (chat)
  "Non-nil if CHAT (an id) is a linked group: the bot hears you there."
  (and chat (not (equal chat (+my/telegram-bot-chat)))
       (run-hook-with-args-until-success '+my/telegram-bot-group-functions chat)
       t))

(defun +my/telegram-bot--message-key (chat id)
  "Message ID of CHAT (nil: yours with the bot), as
`+my/telegram-bot--by-message' keys it: an id is its chat's own."
  (cons (or chat (+my/telegram-bot-chat)) id))

;; ITS TOKEN, KEPT: by default in auth-source, host api.telegram.org, user
;; the bot's name, port 443 (a file of auth-source's asks for one). Read in
;; any of `auth-sources'; saved in the first that can write (a file there
;; already, the Secret Service); deleted where it can (neither its files
;; nor macOS's Keychain nor the Secret Service can: said, to do by hand).
(defvar auth-sources)
(defvar auth-source-netrc-cache)
(declare-function auth-source-search "auth-source")
(declare-function auth-source-delete "auth-source")
(declare-function auth-source-forget+ "auth-source")

(cl-defun +my/telegram-bot-auth-source-get (&key host user)
  "The secret auth-source keeps for USER at HOST (`auth-sources'), or nil."
  (require 'auth-source)
  (let ((secret (plist-get (car (auth-source-search :host host :user user :max 1 :require '(:secret)))
                           :secret)))
    (if (functionp secret) (funcall secret) secret)))

(cl-defun +my/telegram-bot-auth-source-save (&key host user secret)
  "SECRET kept for USER at HOST by auth-source: in the first of
`auth-sources' that can write (a file there already, the Secret Service;
not macOS's Keychain, which auth-source can't write), asked first as
`auth-source-save-behavior' says. A user error if it didn't take (read
back to check): none could write, or one kept for them already stays
\(auth-source can't replace it)."
  (require 'auth-source)
  (auth-source-forget+ :host host :user user)
  (dlet ((auth-sources (seq-remove (lambda (source) (string-search "macos-keychain" (format "%s" source)))
                                   auth-sources)))
    (let* ((found (car (auth-source-search :host host :user user :port "443" :secret secret
                                           :max 1 :create t)))
           (save (plist-get found :save-function)))
      (when (functionp save)
        (funcall save))))
  (auth-source-forget+ :host host :user user)
  ;; Its files' contents are kept by their modification time: the file
  ;; just written, on a disk counting whole seconds (HFS), would read as
  ;; it was.
  (setq auth-source-netrc-cache nil)
  (unless (equal (+my/telegram-bot-auth-source-get :host host :user user) secret)
    (user-error "Not kept: none of auth-source's sources could write it (a file there already can), or one kept for %s at %s stays (delete it first)"
                user host))
  t)

(cl-defun +my/telegram-bot-auth-source-delete (&key host user)
  "The secret auth-source keeps for USER at HOST deleted, where its source
can; non-nil if it's gone. Still there: said, a warning, to delete by
hand."
  (require 'auth-source)
  ;; A source that can't delete fails an assertion.
  (ignore-errors (auth-source-delete :host host :user user))
  (auth-source-forget+ :host host :user user)
  (if (not (+my/telegram-bot-auth-source-get :host host :user user))
      t
    (display-warning 'telegram (format "The secret for %s at %s is still in auth-source (%s): delete it there by hand"
                                       user host (string-join (mapcar (lambda (source) (format "%s" source)) auth-sources) ", ")))
    nil))

;; YOUR PRESENCE: `+my/telegram-presence-function''s.
(defun +my/telegram-presence-info ()
  "Your presence: (:state STATE :since TIME :note NOTE :until TIME), or nil
when it isn't known (see `+my/telegram-presence-function')."
  (and +my/telegram-presence-function (funcall +my/telegram-presence-function)))

(defun +my/telegram-presence ()
  "Where you are: here, away or quiet; nil when it isn't known."
  (plist-get (+my/telegram-presence-info) :state))

(defun +my/telegram-presence-changed (old new)
  "Your presence changed from OLD to NEW (here, away, quiet): each of
`+my/telegram-presence-change-functions' told, one failing said, the others
told still. Whoever keeps your presence calls it."
  (run-hook-wrapped '+my/telegram-presence-change-functions
                    (lambda (function)
                      (condition-case err
                          (funcall function old new)
                        (error (message "Telegram: %s failed: %s" function (error-message-string err))))
                      nil)))

;; RECEIVING
(defun +my/telegram-bot-polling-p ()
  "Non-nil while the bot polls."
  +my/telegram-bot--polling)

(defun +my/telegram-bot-start ()
  "Start polling, if the bot is set up (its token there)."
  (interactive)
  (when (and (not +my/telegram-bot--polling) (+my/telegram-bot--token-get))
    (setq +my/telegram-bot--polling t
          +my/telegram-bot--failures 0)
    (+my/telegram-bot--poll)
    (when (+my/telegram-bot-paired-p)
      (run-hooks '+my/telegram-bot-started-functions))))

(defun +my/telegram-bot-stop ()
  "Stop polling: an answer still on its way is dropped."
  (interactive)
  (setq +my/telegram-bot--polling nil)
  (cl-incf +my/telegram-bot--generation)
  (when (timerp +my/telegram-bot--poll-timer)
    (cancel-timer +my/telegram-bot--poll-timer)
    (setq +my/telegram-bot--poll-timer nil)))

(defun +my/telegram-bot--poll ()
  "Ask for the updates after the last one, waiting for some (long polling)."
  (setq +my/telegram-bot--poll-timer nil)
  (when +my/telegram-bot--polling
    (let ((generation +my/telegram-bot--generation))
      (+my/telegram-bot-call
       "getUpdates" (list :offset +my/telegram-bot--offset
                          :timeout +my/telegram-bot-poll-timeout
                          :allowed_updates ["message" "callback_query" "my_chat_member"])
       (lambda (answer)
         (when (and +my/telegram-bot--polling (= generation +my/telegram-bot--generation))
           (+my/telegram-bot--polled answer)))))))

(defun +my/telegram-bot--poll-later (seconds)
  (setq +my/telegram-bot--poll-timer (run-at-time seconds nil #'+my/telegram-bot--poll)))

(defun +my/telegram-bot--polled (answer)
  "ANSWER to getUpdates: its updates handled, then the next poll."
  (cond
   ((null answer)
    (let ((delay (nth (min +my/telegram-bot--failures (1- (length +my/telegram-bot-retries)))
                      +my/telegram-bot-retries)))
      (cl-incf +my/telegram-bot--failures)
      (+my/telegram-bot--poll-later delay)))
   ((plist-get answer :ok)
    (setq +my/telegram-bot--failures 0)
    (dolist (update (plist-get answer :result))
      (setq +my/telegram-bot--offset (max +my/telegram-bot--offset (1+ (plist-get update :update_id))))
      (condition-case err
          (+my/telegram-bot--update update)
        (error (message "Telegram bot: an update not handled: %s"
                        (+my/telegram-bot-redact (error-message-string err))))))
    (+my/telegram-bot--poll-later 0))
   ((eql (plist-get answer :error_code) 401)
    (+my/telegram-bot-stop)
    (setq +my/telegram-bot--token nil)
    (display-warning 'telegram "Telegram refused the bot's token (revoked?): M-x +my/telegram-bot-setup"
                     :error))
   ((eql (plist-get answer :error_code) 429)
    (+my/telegram-bot--poll-later (or (plist-get (plist-get answer :parameters) :retry_after) 5)))
   (t
    (message "Telegram bot: %s" (+my/telegram-bot-redact (or (plist-get answer :description) "an error")))
    (cl-incf +my/telegram-bot--failures)
    (+my/telegram-bot--poll-later (car (last +my/telegram-bot-retries))))))

(defun +my/telegram-bot--update (update)
  "One UPDATE: a message, a button pressed, or the bot added to a group or
removed."
  (cond ((plist-get update :message) (+my/telegram-bot--message (plist-get update :message)))
        ((plist-get update :callback_query) (+my/telegram-bot--press (plist-get update :callback_query)))
        ((plist-get update :my_chat_member) (+my/telegram-bot--membership (plist-get update :my_chat_member)))))

(defun +my/telegram-bot--who (from)
  "FROM (Telegram's user, a plist) as Emacs says it: their username, else
first name, and id."
  (format "%s, id %s" (or (plist-get from :username) (plist-get from :first_name) "?") (plist-get from :id)))

(defun +my/telegram-bot--ignore (from text chat)
  "Someone else wrote, in CHAT (Telegram's): kept in
`+my/telegram-bot-ignored', unanswered; said, in a group once."
  (push (list :from from :text text :chat (plist-get chat :id)) +my/telegram-bot-ignored)
  (if (equal (plist-get chat :type) "private")
      (message "Telegram bot: a message from someone else (%s) ignored" (+my/telegram-bot--who from))
    (+my/telegram-bot--ignore-chat chat)))

(defun +my/telegram-bot--ignore-chat (chat)
  "CHAT's messages (Telegram's chat: a group not linked, others' in a
group) ignored: said once."
  (unless (member (plist-get chat :id) +my/telegram-bot--ignored-chats)
    (push (plist-get chat :id) +my/telegram-bot--ignored-chats)
    (message "Telegram bot: messages in %s ignored (only yours, in your chat with it and in linked groups, are heard)"
             (or (plist-get chat :title) (plist-get chat :id)))))

(defconst +my/telegram-bot--content-keys
  '(:text :caption :voice :audio :photo :document :video :video_note :sticker :animation
    :location :venue :contact :poll :dice)
  "A message's keys saying it has something in it: without one, it's
Telegram's own (a member added, a topic made, a message pinned).")

(defun +my/telegram-bot--content-p (message)
  "Non-nil if MESSAGE has something in it (not one of Telegram's own)."
  (seq-some (lambda (key) (plist-member message key)) +my/telegram-bot--content-keys))

(defun +my/telegram-bot--start-code (text)
  "The code TEXT gives with /start (what the pairing's link sends, or
typed), or nil: a bare /start has none."
  (and (string-match "\\`/start\\(?:@[A-Za-z0-9_]+\\)?[ \t]+\\([^ \t\n]+\\)\\'" text)
       (match-string 1 text)))

(defun +my/telegram-bot--message (message)
  "A MESSAGE to the bot: the pairing's code, yours (in your chat with it,
or in a linked group), or someone else's. In a group not linked, yours
only for /link (`+my/telegram-bot-unlinked-message-functions')."
  (let* ((from (plist-get message :from))
         (text (string-trim (or (plist-get message :text) "")))
         (chat (plist-get message :chat))
         (chat-id (plist-get chat :id)))
    (cond
     ((and +my/telegram-bot--code (equal (plist-get chat :type) "private")
           (+my/telegram-bot--start-code text))
      (+my/telegram-bot--pairing-try from chat-id (+my/telegram-bot--start-code text)))
     ;; A group renamed, or made a supergroup (a new id): whoever did it,
     ;; the bot itself too (it names a crew's group).
     ((or (plist-get message :new_chat_title) (plist-get message :migrate_to_chat_id))
      (run-hook-with-args '+my/telegram-bot-chat-changed-functions message))
     ;; Its own (a topic made or renamed, with topics on): nothing to it.
     ((and from (equal (plist-get from :id) (+my/telegram-bot-id))))
     ((not (+my/telegram-bot--you-p from))
      (+my/telegram-bot--ignore from text chat))
     ;; Telegram's own (a member added, a topic made...): nothing to it.
     ((not (+my/telegram-bot--content-p message)))
     ((equal chat-id (+my/telegram-bot-chat))
      (+my/telegram-bot--yours message nil))
     ((+my/telegram-bot-group-p chat-id)
      (+my/telegram-bot--yours message chat-id))
     ((member (plist-get chat :type) '("group" "supergroup"))
      (let ((+my/telegram-bot--reply-chat chat-id)
            (+my/telegram-bot--reply-thread (plist-get message :message_thread_id)))
        (unless (run-hook-with-args-until-success '+my/telegram-bot-unlinked-message-functions message)
          (+my/telegram-bot--ignore-chat chat))))
     (t (+my/telegram-bot--ignore-chat chat)))))

(defun +my/telegram-bot--yours (message group)
  "Your MESSAGE, in your chat with the bot (GROUP nil) or in linked GROUP
\(its id): to `+my/telegram-bot-message-functions', with what the message
it replies to, or its topic, is about; what the bot says meanwhile goes
where you wrote. None took it: the bot says how to reach an agent."
  (let* ((text (string-trim (or (plist-get message :text) "")))
         (thread (plist-get message :message_thread_id))
         (replied (+my/telegram-bot--replied message))
         (handle (and replied (gethash (+my/telegram-bot--message-key group replied) +my/telegram-bot--by-message)))
         (about (cond (handle (plist-get (gethash handle +my/telegram-bot--handles) :about))
                      ((or (not thread) replied (not group)) nil)
                      (+my/telegram-bot-group-thread-about-function
                       (funcall +my/telegram-bot-group-thread-about-function group thread))))
         (+my/telegram-bot--reply-chat group)
         (+my/telegram-bot--reply-thread thread))
    (unless (run-hook-with-args-until-success '+my/telegram-bot-message-functions message about)
      (+my/telegram-bot-say
       (cond ((and (not replied) (string-prefix-p "/" text)) "Emacs doesn't know that command.")
             ((and (not replied) group) "To reach an agent, write in its topic.")
             ((not replied)
              "Your agents are in their crews' groups: write to one in its topic there. Here: /status, /away, /quiet, /here, /help.")
             ((not handle)
              "That message is from before Emacs started: its agent can't get your reply.")
             (t "That message takes no answer: it only told you something."))))))

(defun +my/telegram-bot--replied (message)
  "The id of the message MESSAGE replies to, or nil. In a topic, the topic's
own first message (Telegram's way of saying which topic) isn't one."
  (when-let* ((reply (plist-get message :reply_to_message)))
    (unless (or (plist-get reply :forum_topic_created)
                (equal (plist-get reply :message_id) (plist-get message :message_thread_id)))
      (plist-get reply :message_id))))

(defun +my/telegram-bot--pairing-try (from chat-id code)
  "FROM, in CHAT-ID, sent CODE with /start while the pairing's code waits:
paired if it's that code; else a wrong one, counted (anyone may try: the
code says who you are), and at `+my/telegram-bot-pairing-tries' the code
dropped. The code expired: dropped."
  (let ((waiting +my/telegram-bot--code))
    (cond
     ((time-less-p (plist-get waiting :until) nil)
      (setq +my/telegram-bot--code nil)
      (message "Telegram bot: the pairing's code expired: M-x +my/telegram-bot-setup"))
     ((equal code (plist-get waiting :code))
      (+my/telegram-bot--pair from chat-id))
     (t
      (let* ((wrong (cons (+my/telegram-bot--who from) (plist-get waiting :wrong)))
             (tries (length wrong)))
        (setq +my/telegram-bot--code (plist-put waiting :wrong wrong))
        (if (< tries +my/telegram-bot-pairing-tries)
            (message "Telegram bot: a wrong pairing code from %s (%d of %d)"
                     (car wrong) tries +my/telegram-bot-pairing-tries)
          (setq +my/telegram-bot--code nil)
          (display-warning
           'telegram
           (format "The bot's pairing code was dropped after %d wrong ones (from %s): M-x +my/telegram-bot-setup makes a new one"
                   tries (string-join (delete-dups (reverse wrong)) "; "))
           :warning)))))))

(defun +my/telegram-bot--pair (from chat-id)
  "You (FROM, in CHAT-ID) sent the pairing's code: paired, the window
showing its QR code closed."
  (setq +my/telegram-bot--code nil)
  (+my/telegram-bot--save-pairing
   (append (list :user-id (plist-get from :id) :chat-id chat-id :name (plist-get from :first_name))
           (cl-loop for key in '(:bot :bot-id)
                    append (list key (plist-get (+my/telegram-bot-pairing) key)))))
  (+my/telegram-bot--close-setup)
  (+my/telegram-bot-say "Paired. Your crews' agents reach you in their groups: M-x +my/telegram-crew-link in Emacs links a crew to one.")
  (message "Telegram bot: paired with %s" (or (plist-get from :first_name) "you"))
  (run-hooks '+my/telegram-bot-paired-functions))

(defun +my/telegram-bot--close-setup ()
  "*Telegram bot* (the pairing's QR code and link), its code spent: closed."
  (+my/telegram-bot--close-buffer "*Telegram bot*"))

(defun +my/telegram-bot--close-buffer (name)
  "Buffer NAME (a QR code and its link, its code spent): its windows quit
\(a pane made for it closes, another shows what it showed before), the
buffer killed."
  (when-let* ((buffer (get-buffer name)))
    (dolist (window (get-buffer-window-list buffer nil t))
      (quit-window t window))
    (when (buffer-live-p buffer)
      (kill-buffer buffer))))

(defun +my/telegram-bot-popup (function)
  "FUNCTION called (no argument) for a button pressed, in a function of
`+my/telegram-bot-button-functions': what the bot says meanwhile
\(`+my/telegram-bot-say') shown as the press's popup on your phone, not
sent as a message. What that function returns: the popup's text, or t
when nothing was said."
  (let ((+my/telegram-bot--popup (list 'popup)))
    (funcall function)
    (if (cdr +my/telegram-bot--popup)
        (string-join (reverse (cdr +my/telegram-bot--popup)) " ")
      t)))

(defun +my/telegram-bot-popup-p ()
  "Non-nil while what the bot says goes to a press's popup
\(`+my/telegram-bot-popup')."
  (and +my/telegram-bot--popup t))

(defun +my/telegram-bot--popup-text (text)
  "TEXT as a press's popup shows it: cut to `+my/telegram-bot--popup-max'
characters, an ellipsis ending it if cut."
  (if (> (length text) +my/telegram-bot--popup-max)
      (concat (substring text 0 (1- +my/telegram-bot--popup-max)) "…")
    text))

(defun +my/telegram-bot--press-own (query)
  "QUERY's button, its data not a handle's (KEY:INDEX): taken by
`+my/telegram-bot-button-functions', what the bot says meanwhile going
where its message is; what the one that took it returned (a string: its
popup), nil if none did."
  (let* ((data (or (plist-get query :data) ""))
         (message (plist-get query :message))
         (chat (plist-get (plist-get message :chat) :id)))
    (and (not (string-match-p "\\`[0-9]+:[0-9]+\\'" data))
         (let ((+my/telegram-bot--reply-chat (unless (equal chat (+my/telegram-bot-chat)) chat))
               (+my/telegram-bot--reply-thread (plist-get message :message_thread_id)))
           (run-hook-with-args-until-success '+my/telegram-bot-button-functions
                                             data chat (plist-get message :message_id))))))

(defun +my/telegram-bot--press (query)
  "A button pressed (QUERY), by you, on a message the bot sent: acknowledged
at once (its spinner stopped); its message's callback called with the
button's value and what the message is about, what the bot says
meanwhile going where the message is. Its data not a handle's: to
`+my/telegram-bot-button-functions', acknowledged with the popup the one
that took it returned, if any. A message from before Emacs started:
said, its buttons gone. Anyone else's press: nothing."
  (when (+my/telegram-bot--you-p (plist-get query :from))
    (pcase-let* ((`(,key ,index) (mapcar #'string-to-number (split-string (or (plist-get query :data) "") ":")))
                 (entry (gethash key +my/telegram-bot--handles))
                 (message-id (plist-get (plist-get query :message) :message_id))
                 (chat (plist-get (plist-get (plist-get query :message) :chat) :id))
                 (took (+my/telegram-bot--press-own query)))
      (cond
       (took
        (+my/telegram-bot-call "answerCallbackQuery"
                               (append (list :callback_query_id (plist-get query :id))
                                       (and (stringp took) (list :text (+my/telegram-bot--popup-text took))))))
       ((not (and entry (equal (plist-get entry :message-id) message-id)
                  (equal (plist-get entry :chat) chat)))
        (+my/telegram-bot-call "answerCallbackQuery"
                               (list :callback_query_id (plist-get query :id)
                                     :text "From before Emacs started: answer it in Emacs."))
        (+my/telegram-bot-call "editMessageReplyMarkup" (list :chat_id chat :message_id message-id)))
       (t
        (+my/telegram-bot-call "answerCallbackQuery" (list :callback_query_id (plist-get query :id)))
        (when-let* ((callback (plist-get entry :callback)))
          (let ((+my/telegram-bot--reply-chat (unless (equal chat (+my/telegram-bot-chat)) chat))
                (+my/telegram-bot--reply-thread (plist-get entry :thread)))
            (funcall callback (nth index (plist-get entry :values)) (plist-get entry :about)))))))))

(defun +my/telegram-bot--membership (change)
  "The bot added to a chat or removed from it (CHANGE: Telegram's
my_chat_member). Newly in a group or channel by anyone but you, or in a
channel at all: it leaves, said. Else told
`+my/telegram-bot-membership-functions'. Your chat with it (you blocked
it, or not): nothing."
  (let* ((chat (plist-get change :chat))
         (from (plist-get change :from))
         (in '("member" "administrator" "creator" "restricted"))
         (status (plist-get (plist-get change :new_chat_member) :status))
         (old (plist-get (plist-get change :old_chat_member) :status))
         (added (and (member status in) (not (member old in)))))
    (cond ((equal (plist-get chat :type) "private"))
          ((and (member status in)
                (or (equal (plist-get chat :type) "channel")
                    (and added (not (+my/telegram-bot--you-p from)))))
           (+my/telegram-bot-call "leaveChat" (list :chat_id (plist-get chat :id)) #'ignore)
           (message "Telegram bot: added to %s by %s: left it (only you add it, and only to groups)"
                    (or (plist-get chat :title) (plist-get chat :id)) (+my/telegram-bot--who from)))
          (t (run-hook-with-args '+my/telegram-bot-membership-functions chat from status old)))))

;; SENDING
(defun +my/telegram-bot--escape (text)
  "TEXT with <, > and & escaped, for Telegram's HTML."
  (replace-regexp-in-string "[<>&]" (lambda (c) (pcase c ("<" "&lt;") (">" "&gt;") ("&" "&amp;"))) text t t))

(defun +my/telegram-bot-html (text &optional label)
  "TEXT as Telegram's HTML: <, > and & escaped; Markdown's code blocks
\(```) and tables (in aligned columns) as preformatted text, headings
\(# to ######) in bold, inline code (`x`) and bold (**x**) as theirs.
TEXT laid out already (`+my/telegram-bot--layout') or not. LABEL: in
bold, on its own line above it."
  (let ((text (mapconcat
               (pcase-lambda (`(,kind . ,part))
                 (let ((part (+my/telegram-bot--escape (substring-no-properties part))))
                   (pcase kind
                     ((or 'code 'table) (concat "<pre>" part "</pre>"))
                     ('heading (concat "<b>" part "</b>"))
                     (_ (replace-regexp-in-string
                         "\\*\\*\\([^*\n]+\\)\\*\\*" "<b>\\1</b>"
                         (replace-regexp-in-string "`\\([^`\n]+\\)`" "<code>\\1</code>" part t)
                         t)))))
               (+my/telegram-bot--parts (+my/telegram-bot--layout text))
               "")))
    (if label
        (concat "<b>" (+my/telegram-bot--escape label) "</b>" (if (string-empty-p text) "" "\n") text)
      text)))

;; Markdown laid out for Telegram: a code block's text, a table in aligned
;; columns, a heading's text, each marked (a text property) as what it
;; shows as, so a message cut in pieces (`+my/telegram-bot--chunks') shows
;; each piece of it as the whole would: a table's columns the same in each.

(defun +my/telegram-bot--mark (kind text)
  "TEXT marked as a block of KIND (code, table, heading or text): one of
its own, its marks not those of the block beside it."
  (propertize text '+my/telegram-bot-block (list kind)))

(defun +my/telegram-bot--parts (text)
  "TEXT in parts, each a block (`+my/telegram-bot--mark') or what isn't
marked: (KIND . PART), KIND nil where not marked."
  (let ((pos 0) parts)
    (while (< pos (length text))
      (let ((next (next-single-property-change pos '+my/telegram-bot-block text (length text))))
        (push (cons (car (get-text-property pos '+my/telegram-bot-block text)) (substring text pos next)) parts)
        (setq pos next)))
    (nreverse parts)))

(defun +my/telegram-bot--layout (text)
  "TEXT's Markdown laid out for Telegram, its parts marked: a code block's
text alone, a table in aligned columns, a heading's text, the rest as
typed. What's laid out already stays as it is."
  (let ((bol t))
    (mapconcat (pcase-lambda (`(,kind . ,part))
                 (prog1 (if kind part (+my/telegram-bot--lay-out-markdown (substring-no-properties part) bol))
                   (setq bol (string-suffix-p "\n" part))))
               (+my/telegram-bot--parts text)
               "")))

(defun +my/telegram-bot--lay-out-markdown (text bol)
  "TEXT (Markdown) laid out: its code blocks, then, outside them, its
tables and headings. BOL: TEXT begins a line."
  (let ((start 0) parts)
    (while (string-match "```[a-zA-Z0-9_+-]*\n?\\(\\(?:.\\|\n\\)*?\\)\n?```" text start)
      (let ((code (match-string 1 text)) (from (match-beginning 0)) (end (match-end 0)))
        (push (+my/telegram-bot--lay-out-lines (substring text start from) bol) parts)
        (push (+my/telegram-bot--mark 'code code) parts)
        (setq start end bol nil)))
    (push (+my/telegram-bot--lay-out-lines (substring text start) bol) parts)
    (apply #'concat (nreverse parts))))

(defun +my/telegram-bot--lay-out-lines (text bol)
  "TEXT (Markdown, no code block in it) laid out: a table or a heading
starting at a line's start (its first line's only if BOL) as such, the
rest as text."
  (let* ((lines (vconcat (split-string text "\n")))
         (i (if bol 0 1))
         (pos (if bol 0 (1+ (length (aref lines 0)))))
         (start 0)
         parts)
    (while (< i (length lines))
      (let* ((heading (+my/telegram-bot--heading (aref lines i)))
             (table (unless heading (+my/telegram-bot--table lines i)))
             (count (if table (cdr table) 1))
             (end (+ pos (length (aref lines i)))))
        (when (or heading table)
          (cl-loop for k from (1+ i) below (+ i count)
                   do (cl-incf end (1+ (length (aref lines k)))))
          (when (< start pos)
            (push (+my/telegram-bot--mark 'text (substring text start pos)) parts))
          (push (if heading (+my/telegram-bot--mark 'heading heading) (+my/telegram-bot--mark 'table (car table)))
                parts)
          (setq start end))
        (setq pos (1+ end) i (+ i count))))
    (when (< start (length text))
      (push (+my/telegram-bot--mark 'text (substring text start)) parts))
    (apply #'concat (nreverse parts))))

(defun +my/telegram-bot--plain (markdown)
  "MARKDOWN's inline code (`x`) and bold (**x**) as plain text."
  (replace-regexp-in-string "`\\([^`\n]+\\)`\\|\\*\\*\\([^*\n]+\\)\\*\\*"
                            (lambda (match) (or (match-string 1 match) (match-string 2 match)))
                            markdown t t))

(defun +my/telegram-bot--heading (line)
  "LINE's text, its inline markup plain, if it's a Markdown heading (# to
######, then a space); else nil."
  (when (string-match "\\` \\{0,3\\}#\\{1,6\\}[ \t]+\\(.*?\\)\\(?:[ \t]+#+\\)?[ \t]*\\'" line)
    (let ((heading (match-string 1 line)))
      (unless (string-empty-p heading)
        (+my/telegram-bot--plain heading)))))

(defun +my/telegram-bot--table-cells (line)
  "LINE's cells (a Markdown table's row): split at its |s (not \\|), the
outer ones dropped, each trimmed, \\| in it as |."
  (let* ((line (string-trim line))
         (line (if (string-prefix-p "|" line) (substring line 1) line))
         (line (if (and (string-suffix-p "|" line) (not (string-suffix-p "\\|" line)))
                   (substring line 0 -1)
                 line))
         (start 0) (from 0) cells)
    (while (string-match "\\\\.\\||" line from)
      (when (equal (match-string 0 line) "|")
        (push (substring line start (match-beginning 0)) cells)
        (setq start (match-end 0)))
      (setq from (match-end 0)))
    (push (substring line start) cells)
    (mapcar (lambda (cell) (string-replace "\\|" "|" (string-trim cell))) (nreverse cells))))

(defun +my/telegram-bot--table (lines i)
  "The Markdown table whose header is LINES' I-th (LINES a vector): its
lines laid out and how many of LINES it takes, (TEXT . COUNT); nil if
none starts there. Its rows: the lines after its rule with a | in them."
  (when (and (< (1+ i) (length lines))
             (string-search "|" (aref lines i))
             (string-search "|" (aref lines (1+ i)))
             (string-match-p "\\`[ \t]*|?[ \t]*:?-+:?[ \t]*\\(?:|[ \t]*:?-+:?[ \t]*\\)*|?[ \t]*\\'"
                             (aref lines (1+ i))))
    (let ((header (+my/telegram-bot--table-cells (aref lines i)))
          (rule (+my/telegram-bot--table-cells (aref lines (1+ i))))
          (j (+ i 2))
          rows)
      (when (= (length header) (length rule))
        (while (and (< j (length lines)) (string-search "|" (aref lines j)))
          (push (+my/telegram-bot--table-cells (aref lines j)) rows)
          (cl-incf j))
        (cons (+my/telegram-bot--table-text
               header
               (mapcar (lambda (cell)
                         (cond ((string-match-p "\\`:.*:\\'" cell) 'center)
                               ((string-suffix-p ":" cell) 'right)))
                       rule)
               (nreverse rows))
              (- j i))))))

(defun +my/telegram-bot--table-text (header aligns rows)
  "A table's HEADER and ROWS (lists of cells, in Markdown) in columns
padded to line up (by `string-width'), each aligned as ALIGNS says (nil
left, right or center), a ─ line under the header, two spaces between
columns. A row's cells beyond the header's dropped, missing ones empty;
their inline markup plain."
  (let* ((rows (mapcar (lambda (row)
                         (mapcar #'+my/telegram-bot--plain
                                 (seq-take (append row (make-list (length header) "")) (length header))))
                       (cons header rows)))
         (widths (apply #'cl-mapcar (lambda (&rest cells) (apply #'max (mapcar #'string-width cells))) rows))
         (line (lambda (cells)
                 (string-trim-right
                  (string-join (cl-mapcar (lambda (cell width align)
                                            (let* ((gap (- width (string-width cell)))
                                                   (left (pcase align ('right gap) ('center (/ gap 2)) (_ 0))))
                                              (concat (make-string left ?\s) cell (make-string (- gap left) ?\s))))
                                          cells widths aligns)
                               "  ")))))
    (string-join (append (list (funcall line (car rows))
                               (string-join (mapcar (lambda (width) (make-string width ?─)) widths) "  "))
                         (mapcar line (cdr rows)))
                 "\n")))

(defun +my/telegram-bot--chunks (text size)
  "TEXT cut in pieces of SIZE characters at most, at a line's end where it
can be."
  (let (chunks)
    (while (> (length text) size)
      (let* ((cut (or (cl-position ?\n text :end size :from-end t) size))
             (cut (if (< cut (/ size 2)) size cut)))
        (push (substring text 0 cut) chunks)
        (setq text (string-trim-left (substring text cut) "\n"))))
    (nreverse (cons text chunks))))

;; Buttons that fit a phone. Telegram gives each button of a row an equal
;; share of its width and cuts its label to one line, with "…".
(defconst +my/telegram-bot-row-widths '((3 . 7) (2 . 14) (1 . 30))
  "What a phone shows of a button's label uncut, by how many buttons share
its row: ((COUNT . COLUMNS)...), the most first. A third of its width
cuts \"📄 raf2.9.2\"; wider than its whole width, cut alone too.")

(defun +my/telegram-bot-per-row (labels)
  "How many of the buttons of LABELS go in a row: as many as a phone shows
uncut (`+my/telegram-bot-row-widths'), by the widest; none fits, one."
  (let ((widest (apply #'max 0 (mapcar #'string-width labels))))
    (or (car (seq-find (lambda (entry) (<= widest (cdr entry))) +my/telegram-bot-row-widths))
        1)))

(defun +my/telegram-bot-short-labels (labels)
  "LABELS as their buttons show them, each uncut on a phone: as it is if it
fits a row of its own (`+my/telegram-bot-row-widths'), else cut to fit,
\"…\" at its end; cut alike another, numbered (\"2. \", its place in
LABELS) before it's cut, so each still tells its option from the others."
  (let* ((width (alist-get 1 +my/telegram-bot-row-widths))
         (cut (lambda (label) (if (<= (string-width label) width)
                                  label
                                (concat (string-trim-right (truncate-string-to-width label (1- width))) "…"))))
         (shorts (mapcar cut labels)))
    (seq-map-indexed (lambda (short index)
                       (let ((label (nth index labels)))
                         (if (and (not (equal short label))
                                  (> (seq-count (apply-partially #'equal short) shorts) 1))
                             (funcall cut (format "%d. %s" (1+ index) label))
                           short)))
                     shorts)))

(defun +my/telegram-bot--keyboard (key buttons)
  "BUTTONS (rows of LABEL, (LABEL . VALUE), or (LABEL :url URL): a link it
opens, nothing pressed) as an inline keyboard, each button's data
KEY:INDEX; and their values, in order (a link's none). (KEYBOARD . VALUES)."
  (let ((index -1) values)
    (cons (list :inline_keyboard
                (mapcar (lambda (row)
                          (mapcar (lambda (button)
                                    (let ((label (if (consp button) (car button) button))
                                          (value (if (consp button) (cdr button) button)))
                                      (if (eq (car-safe value) :url)
                                          (list :text label :url (cadr value))
                                        (push value values)
                                        (list :text label :callback_data (format "%d:%d" key (cl-incf index))))))
                                  row))
                        buttons))
          (nreverse values))))

(cl-defun +my/telegram-bot-send (text &key buttons file photo about callback still label takes-text sent chat thread reply-to)
  "Send TEXT to you (its Markdown as `+my/telegram-bot-html' shows it):
with BUTTONS (rows of LABEL, (LABEL . VALUE), or (LABEL :url URL): a
link), a FILE or a PHOTO (a path; TEXT its caption), ABOUT what it's
about (a reply to it gets it), CALLBACK called with (VALUE ABOUT) when a
button is pressed, STILL a function saying whether what it asks still
waits (/status: config/telegram/commands.el), LABEL a line in bold on top
\(who it's from), TAKES-TEXT non-nil if a reply's text answers it (in a
topic, what you write there does, while it waits), SENT called once
Telegram answered: with nil (it has it all), or why not, CHAT a group to
send it to (its id; nil: your chat with the bot), THREAD its topic there
\(nil: its General, or, while the bot answers you there, where you wrote),
REPLY-TO the id of a message there it replies to. A handle (for
`+my/telegram-bot-edit')."
  (unless (+my/telegram-bot-paired-p)
    (user-error "The Telegram bot isn't set up: M-x +my/telegram-bot-setup"))
  (let* ((key (cl-incf +my/telegram-bot--next))
         (keyboard (and buttons (+my/telegram-bot--keyboard key buttons)))
         (deliver (lambda (thread)
                    (+my/telegram-bot--deliver key thread (or text "") (or file photo) (and photo t) keyboard))))
    (puthash key (list :about about :callback callback :values (cdr keyboard) :text text
                       :label label :time (float-time) :answered nil :buttons buttons :still still
                       :takes-text takes-text :sent sent :chat (or chat (+my/telegram-bot-chat))
                       :reply-to reply-to)
             +my/telegram-bot--handles)
    (funcall deliver (or thread (and (equal chat +my/telegram-bot--reply-chat) +my/telegram-bot--reply-thread)))
    key))

(defun +my/telegram-bot--shown-label (entry)
  "The label ENTRY's message shows on top: its own, unless it's in a topic
\(whose name says it)."
  (and (not (plist-get entry :thread)) (plist-get entry :label)))

(defun +my/telegram-bot--thread-refused-p (answer)
  "Non-nil if ANSWER (Telegram's, an error) refuses a message's topic."
  (and answer (not (plist-get answer :ok))
       (string-match-p "thread\\|topic" (downcase (or (plist-get answer :description) "")))))

(defun +my/telegram-bot--deliver (key thread text attachment photo keyboard)
  "KEY's message sent: TEXT, with ATTACHMENT (a PHOTO or a file), KEYBOARD
on its last part; to THREAD (a topic), else the chat itself, its label on
top. Refused in its topic: told (`+my/telegram-bot-group-thread-failed-
functions'), then sent to the chat itself."
  (when-let* ((entry (gethash key +my/telegram-bot--handles)))
    (plist-put entry :thread thread)
    (let* ((label (+my/telegram-bot--shown-label entry))
           (chat (plist-get entry :chat))
           (where (append (list :chat_id chat)
                          (and thread (list :message_thread_id thread))))
           ;; Laid out before it's cut: a table cut in two keeps its columns.
           (chunks (+my/telegram-bot--chunks (+my/telegram-bot--layout text) (if attachment 1000 4000)))
           (calls (append
                   (when attachment
                     (list (list (if photo "sendPhoto" "sendDocument")
                                 (append where (list (if photo :photo :document) (list :file attachment))
                                         (unless (and (string-empty-p (car chunks)) (not label))
                                           (list :caption (+my/telegram-bot-html (car chunks) label) :parse_mode "HTML"))))))
                   (seq-map-indexed
                    (lambda (chunk index)
                      (list "sendMessage" (append where
                                                  (list :text (+my/telegram-bot-html chunk (and (= index 0) (not attachment) label))
                                                        :parse_mode "HTML" :link_preview_options '(:is_disabled t)))))
                    (if attachment (cdr chunks) chunks))))
           (last-call (car (last calls)))
           (left (length calls))
           (again nil))
      (when keyboard
        (setcar (cdr last-call) (append (cadr last-call) (list :reply_markup (car keyboard)))))
      (when-let* ((reply-to (plist-get entry :reply-to)))
        (setcar (cdar calls) (append (cadar calls) (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t)))))
      (dolist (call calls)
        (+my/telegram-bot--enqueue
         (car call) (cadr call)
         (lambda (answer)
           (cond
            ((and thread (+my/telegram-bot--thread-refused-p answer))
             (unless again
               (setq again t)
               (run-hook-with-args '+my/telegram-bot-group-thread-failed-functions
                                   chat thread (plist-get answer :description))
               (+my/telegram-bot--deliver key nil text attachment photo keyboard)))
            ((not (plist-get answer :ok))
             (+my/telegram-bot--sent-said entry (+my/telegram-bot-redact
                                                 (or (plist-get answer :description) "no answer from Telegram (the network?)"))))
            (t
             (when (= (cl-decf left) 0)
               (+my/telegram-bot--sent-said entry nil))
             (when-let* ((id (plist-get (plist-get answer :result) :message_id)))
               (puthash (+my/telegram-bot--message-key chat id) key +my/telegram-bot--by-message)
               (plist-put entry :message-id id)
               ;; An edit asked before it had its id: now.
               (when-let* ((pending (plist-get entry :pending)))
                 (plist-put entry :pending nil)
                 (apply #'+my/telegram-bot-edit key pending)))))))))))

(defun +my/telegram-bot--sent-said (entry why)
  "ENTRY's message sent (WHY nil) or not (WHY): its :sent told, once."
  (when-let* ((sent (plist-get entry :sent)))
    (plist-put entry :sent nil)
    (funcall sent why)))

(defun +my/telegram-bot-react (message emoji)
  "EMOJI (one of Telegram's reactions) on your MESSAGE."
  (+my/telegram-bot--enqueue "setMessageReaction"
                             (list :chat_id (plist-get (plist-get message :chat) :id)
                                   :message_id (plist-get message :message_id)
                                   :reaction (list (list :type "emoji" :emoji emoji)))
                             #'ignore))

(defun +my/telegram-bot-waiting-text (thread &optional chat)
  "The latest message in topic THREAD of CHAT (a group's id; nil: your chat
with the bot) whose reply's text answers it and that still waits (not
answered, its :still saying so): its handle, or nil."
  (let ((chat (or chat (+my/telegram-bot-chat)))
        found)
    (maphash (lambda (handle entry)
               (when (and (eql (plist-get entry :thread) thread) (equal (plist-get entry :chat) chat)
                          (plist-get entry :takes-text)
                          (not (plist-get entry :answered))
                          (or (not (plist-get entry :still)) (ignore-errors (funcall (plist-get entry :still))))
                          (or (not found) (> handle found)))
                 (setq found handle)))
             +my/telegram-bot--handles)
    found))

(defun +my/telegram-bot-say (text)
  "Send TEXT to you, about nothing: where you wrote, while the bot answers
you, else in your chat with it. While a press is answered with a popup
\(`+my/telegram-bot-popup'): in that popup, nothing sent."
  (if +my/telegram-bot--popup
      (progn (push text (cdr +my/telegram-bot--popup)) nil)
    (+my/telegram-bot-send text :chat +my/telegram-bot--reply-chat)))

(cl-defun +my/telegram-bot-edit (handle text &key buttons)
  "Change the message of HANDLE to TEXT, with BUTTONS (none: its buttons
gone). Not sent yet (no id from Telegram): changed once it is."
  (let ((entry (gethash handle +my/telegram-bot--handles)))
    (when entry
      (let ((id (plist-get entry :message-id)))
        (if (not id)
            (plist-put entry :pending (list text :buttons buttons))
          (let ((keyboard (and buttons (+my/telegram-bot--keyboard handle buttons))))
            (plist-put entry :values (cdr keyboard))
            ;; Sent again as it is now (`+my/telegram-bot-resend').
            (plist-put entry :buttons buttons)
            (plist-put entry :text text)
            (+my/telegram-bot--enqueue
             "editMessageText"
             (append (list :chat_id (plist-get entry :chat) :message_id id
                           :text (+my/telegram-bot-html text (+my/telegram-bot--shown-label entry)) :parse_mode "HTML")
                     (and keyboard (list :reply_markup (car keyboard))))
             #'ignore)))))))

(defun +my/telegram-bot-drop-buttons (handle)
  "HANDLE's message's buttons gone, its text as it is (a press on one
then calls nothing)."
  (when-let* ((entry (gethash handle +my/telegram-bot--handles))
              (id (plist-get entry :message-id)))
    (plist-put entry :values nil)
    (plist-put entry :buttons nil)
    (plist-put entry :callback nil)
    (+my/telegram-bot--enqueue "editMessageReplyMarkup" (list :chat_id (plist-get entry :chat) :message_id id)
                               #'ignore)))

(defun +my/telegram-bot-message-id (handle)
  "The Telegram id of HANDLE's message (a part's, if cut in pieces: the
last answered), once sent; else nil."
  (plist-get (gethash handle +my/telegram-bot--handles) :message-id))

(defun +my/telegram-bot-resend (handle)
  "Send HANDLE's message again, at the bottom of the chat, with its buttons
\(its earlier one's gone, \"asked again below\"): the same handle, a press
on it as on the first."
  (when-let* ((entry (gethash handle +my/telegram-bot--handles))
              (old (plist-get entry :message-id)))
    (let ((keyboard (and (plist-get entry :buttons) (+my/telegram-bot--keyboard handle (plist-get entry :buttons))))
          (chat (plist-get entry :chat)))
      (+my/telegram-bot--enqueue
       "editMessageText"
       (list :chat_id chat :message_id old
             :text (+my/telegram-bot-html (format "%s\n\n(asked again below)" (plist-get entry :text))
                                          (+my/telegram-bot--shown-label entry))
             :parse_mode "HTML")
       #'ignore)
      (+my/telegram-bot--enqueue
       "sendMessage"
       (append (list :chat_id chat :text (+my/telegram-bot-html (plist-get entry :text) (+my/telegram-bot--shown-label entry))
                     :parse_mode "HTML")
               (and (plist-get entry :thread) (list :message_thread_id (plist-get entry :thread)))
               (and keyboard (list :reply_markup (car keyboard))))
       (lambda (answer)
         (when-let* ((id (plist-get (plist-get answer :result) :message_id)))
           (remhash (+my/telegram-bot--message-key chat old) +my/telegram-bot--by-message)
           (puthash (+my/telegram-bot--message-key chat id) handle +my/telegram-bot--by-message)
           (plist-put entry :message-id id)))))))

(defun +my/telegram-bot-waiting ()
  "The messages sent that still wait for you (their buttons not pressed, not
answered in Emacs, what they ask still waiting: their :still): their
handles, the oldest first."
  (let (waiting)
    (maphash (lambda (handle entry)
               (when (and (plist-get entry :values) (not (plist-get entry :answered))
                          (or (not (plist-get entry :still))
                              (ignore-errors (funcall (plist-get entry :still)))))
                 (push (cons (plist-get entry :time) handle) waiting)))
             +my/telegram-bot--handles)
    (mapcar #'cdr (sort waiting (lambda (a b) (< (car a) (car b)))))))

(defun +my/telegram-bot-handle-thread (handle)
  "The topic HANDLE's message went to (its id), or nil: its chat itself."
  (plist-get (gethash handle +my/telegram-bot--handles) :thread))

(defun +my/telegram-bot-topic-waiting (chat thread)
  "The messages sent to topic THREAD of group CHAT that still wait for you
\(their buttons not pressed, or a reply's text answering them; not
answered, what they ask still waiting: their :still): their handles."
  (let (waiting)
    (maphash (lambda (handle entry)
               (when (and (eql (plist-get entry :thread) thread) (equal (plist-get entry :chat) chat)
                          (or (plist-get entry :values) (plist-get entry :takes-text))
                          (not (plist-get entry :answered))
                          (or (not (plist-get entry :still))
                              (ignore-errors (funcall (plist-get entry :still)))))
                 (push handle waiting)))
             +my/telegram-bot--handles)
    (sort waiting #'<)))

(defun +my/telegram-bot-move (handle thread &optional label)
  "HANDLE's message sent again in topic THREAD of its chat (nil: its
General), LABEL on top there if it had none, with its buttons: its topic
deleted, its message with it. The same handle: a press on it, or a reply
to it, as on the first."
  (when-let* ((entry (gethash handle +my/telegram-bot--handles)))
    (unless (plist-get entry :label)
      (plist-put entry :label label))
    (plist-put entry :reply-to nil)
    (+my/telegram-bot--deliver handle thread (or (plist-get entry :text) "") nil nil
                               (and (plist-get entry :buttons)
                                    (+my/telegram-bot--keyboard handle (plist-get entry :buttons))))))

(defun +my/telegram-bot-handle-text (handle)
  "The text HANDLE's message was sent (or last edited) with (its label
not in it: kept by edits)."
  (plist-get (gethash handle +my/telegram-bot--handles) :text))

(defun +my/telegram-bot-answered (handle how)
  "HANDLE's message answered in Emacs (HOW: \"answered in Emacs\"): said
under its text, its buttons gone, so it isn't answered twice."
  (when-let* ((text (+my/telegram-bot-handle-text handle)))
    (+my/telegram-bot-mark-answered handle 'emacs)
    (+my/telegram-bot-edit handle (format "%s\n\n— %s" text how))))

(defun +my/telegram-bot-mark-answered (handle where)
  "HANDLE's message answered, WHERE: emacs or telegram."
  (when-let* ((entry (gethash handle +my/telegram-bot--handles)))
    (plist-put entry :answered where)))

(defun +my/telegram-bot-settled (handle text)
  "HANDLE's message settled from Telegram: TEXT under it, its buttons gone."
  (+my/telegram-bot-mark-answered handle 'telegram)
  (+my/telegram-bot-edit handle (format "%s\n\n✓ %s" (+my/telegram-bot-handle-text handle) text)))

;; THE RATE
(defun +my/telegram-bot--enqueue (method params done)
  "METHOD with PARAMS, queued for the rate; DONE gets the answer once
sent."
  (setq +my/telegram-bot--queue (append +my/telegram-bot--queue (list (list method params done))))
  (unless +my/telegram-bot--queue-timer
    (+my/telegram-bot--drain)))

(defun +my/telegram-bot--drain ()
  "Send what's queued, as the rate allows; the rest when it allows it."
  (setq +my/telegram-bot--queue-timer nil)
  (let ((go t))
    (while (and go +my/telegram-bot--queue)
      (let* ((now (float-time))
             (recent (seq-filter (lambda (time) (> time (- now +my/telegram-bot-rate-window)))
                                 +my/telegram-bot--sent-times)))
        (setq +my/telegram-bot--sent-times recent)
        (if (>= (length recent) +my/telegram-bot-rate)
            (setq go nil
                  +my/telegram-bot--queue-timer
                  (run-at-time (max 0.01 (- (+ (car (last recent)) +my/telegram-bot-rate-window) now))
                               nil #'+my/telegram-bot--drain))
          (pcase-let ((`(,method ,params ,done) (pop +my/telegram-bot--queue)))
            (push now +my/telegram-bot--sent-times)
            (+my/telegram-bot-call method params
                                   (lambda (answer) (+my/telegram-bot--sent method params done answer)))))))))

(defun +my/telegram-bot--clear-queue ()
  "Nothing more sent: the queue emptied, its wait and any retry dropped."
  (cl-incf +my/telegram-bot--sending)
  (when (timerp +my/telegram-bot--queue-timer)
    (cancel-timer +my/telegram-bot--queue-timer))
  (setq +my/telegram-bot--queue nil
        +my/telegram-bot--queue-timer nil))

(defun +my/telegram-bot--sent (method params done answer)
  "ANSWER to METHOD with PARAMS: DONE told; too many (429): again after its
retry_after; another error: said."
  (cond ((eql (plist-get answer :error_code) 429)
         (let ((sending +my/telegram-bot--sending))
           (run-at-time (or (plist-get (plist-get answer :parameters) :retry_after) 5) nil
                        (lambda ()
                          (when (= sending +my/telegram-bot--sending)
                            (+my/telegram-bot--enqueue method params done))))))
        ((and answer (not (plist-get answer :ok)))
         (message "Telegram bot: %s failed: %s" method
                  (+my/telegram-bot-redact (or (plist-get answer :description) "?")))
         ;; A group it can't write to any more (removed, the group gone).
         (let ((chat (plist-get params :chat_id)))
           (when (and (eql (plist-get answer :error_code) 403) chat (not (equal chat (+my/telegram-bot-chat))))
             (run-hook-with-args '+my/telegram-bot-membership-functions (list :id chat) nil "kicked" nil)))
         (funcall done answer))
        (t (funcall done answer))))

;; SETTING IT UP
(defun +my/telegram-bot-setup (token)
  "Set up the bot (Emacs's line to you, see config/telegram.el): its TOKEN
\(from @BotFather in Telegram: /newbot) checked and kept
\(`+my/telegram-bot-token-save-function'); then a link to open (or its QR
code to scan) and Start in Telegram, which pairs you."
  (interactive (list (funcall +my/telegram-bot-token-read-function
                              "Your bot's token (in Telegram, @BotFather: /newbot, then its token): " nil)))
  (let ((token (string-trim token)))
    (unless (string-match-p "\\`[0-9]+:[A-Za-z0-9_-]\\{30,\\}\\'" token)
      (user-error "Not a bot's token (digits, a colon, then letters): @BotFather gives it"))
    (+my/telegram-bot-stop)
    (let ((+my/telegram-bot--token token))
      (+my/telegram-bot-call
       "getMe" nil
       (lambda (answer)
         (if (not (plist-get answer :ok))
             (message "Telegram bot: that token was refused: %s"
                      (or (plist-get answer :description) "no answer (the network?)"))
           (+my/telegram-bot--set-up token (plist-get answer :result))))))))

(defun +my/telegram-bot--new-code ()
  "A new pairing code: 24 random bytes (the system's) as 32 of base64url's
characters, those a Telegram link's /start carries."
  (base64url-encode-string (+my/telegram-bot--random-bytes 24) t))

(defun +my/telegram-bot--random-bytes (n)
  "N random bytes, the system's (/dev/urandom), as a unibyte string: for
secrets (Emacs's `random' isn't made for them)."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (let ((coding-system-for-read 'binary))
      (call-process "head" nil t nil "-c" (number-to-string n) "/dev/urandom"))
    (unless (= (buffer-size) n)
      (error "No random bytes from /dev/urandom"))
    (buffer-string)))

(defun +my/telegram-bot--qr (text)
  "TEXT as a QR code to insert (qrencode, TEXT on its stdin, not on its
command line): an image where Emacs shows SVG, else lines of text, dark on
light; nil without qrencode."
  (when-let* ((program (executable-find +my/telegram-bot-qrencode-program)))
    (let ((svg (and (display-images-p) (image-type-available-p 'svg)))
          (coding-system-for-read 'utf-8)
          (coding-system-for-write 'utf-8))
      (with-temp-buffer
        (insert text)
        (when (eq 0 (call-process-region (point-min) (point-max) program t t nil
                                         "-t" (if svg "SVG" "UTF8") "-m" "2" "-o" "-"))
          (if svg
              ;; Big enough for a phone's camera (qrencode's own size is
              ;; about 110 pixels).
              (create-image (buffer-string) 'svg t :width 280)
            (propertize (buffer-string) 'face '(:foreground "black" :background "white"))))))))

(defun +my/telegram-bot--set-up (token bot)
  "TOKEN is BOT's (getMe's): kept, then the pairing's link shown, and its
QR code: opened, Telegram sends the bot /start CODE."
  (let* ((name (plist-get bot :username))
         (code (+my/telegram-bot--new-code))
         (link (format "https://t.me/%s?start=%s" name code))
         (qr (+my/telegram-bot--qr link)))
    (funcall +my/telegram-bot-token-save-function :host "api.telegram.org" :user name :secret token)
    (setq +my/telegram-bot--token token
          +my/telegram-bot--code (list :code code :until (time-add nil (* 60 10)) :wrong nil))
    (+my/telegram-bot--save-pairing (list :bot name :bot-id (plist-get bot :id)))
    (+my/telegram-bot-start)
    (with-current-buffer (get-buffer-create "*Telegram bot*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize "The Telegram bot\n\n" 'face 'bold)
                (format "Its token is kept. Now pair @%s with your Telegram account, within 10 minutes:\n" name)
                (if qr "scan this with your phone, or open the link, then press Start in Telegram.\n\n"
                  "open the link, then press Start in Telegram.\n\n"))
        (cond ((stringp qr) (insert qr "\n"))
              (qr (insert "    ") (insert-image qr "[QR code]") (insert "\n\n")))
        (insert "    ")
        (insert-text-button link 'action (lambda (_) (browse-url link)) 'follow-link t
                            'help-echo "Open it in Telegram, then press Start")
        (insert "\n\nOr send it this, from your account:\n\n"
                (propertize (format "    /start %s\n\n" code) 'face 'success)
                "The sender becomes the only one it talks to; anyone else is ignored.\n"))
      (special-mode)
      (goto-char (point-min))
      (pop-to-buffer (current-buffer)))))

(defun +my/telegram-bot-forget ()
  "Forget the bot: its token no longer kept, who it talks to deleted,
polling stopped. Revoke the token in Telegram too (@BotFather: /revoke)."
  (interactive)
  (when (y-or-n-p "Forget the Telegram bot (its token, who it talks to)? ")
    (+my/telegram-bot-stop)
    (+my/telegram-bot--clear-queue)
    (when-let* ((bot (plist-get (+my/telegram-bot-pairing) :bot)))
      (funcall +my/telegram-bot-token-delete-function :host "api.telegram.org" :user bot))
    (when (file-exists-p +my/telegram-bot-file)
      (delete-file +my/telegram-bot-file))
    (run-hooks '+my/telegram-bot-forgotten-functions)
    (setq +my/telegram-bot--token nil
          +my/telegram-bot--pairing nil
          +my/telegram-bot--code nil)
    (message "Telegram bot forgotten: revoke its token in Telegram too (@BotFather: /revoke)")))

;; STARTING
(defun +my/telegram-bot-start-h ()
  "Once Emacs has started and been idle a while: polling, if the bot is set
up."
  (run-with-idle-timer 3 nil (lambda ()
                               (when (+my/telegram-bot-paired-p)
                                 (+my/telegram-bot-start)))))

(add-hook 'emacs-startup-hook #'+my/telegram-bot-start-h)
