;;; $DOOMDIR/config/telegram/crew-listing.el -*- lexical-binding: t; -*-
;; A listing topic in a crew's group: the Agents topic (crew-agents.el), the
;; Monitors topic (crew-monitors.el), each defined with
;; `+my/telegram-crew-listing-define'. Loaded from config/telegram.el,
;; before them. The Activity topic (crew-room.el) is one without items: the
;; topic alone (made, kept, given its icon, closed and reopened), its lines
;; sent by crew-room.el.
;;
;; In a linked group (config/telegram/groups.el), a topic of its own (its
;; title, its :icon if it has one): made with its first message, closed when
;; the crew closes, reopened when it's back; the same topic after Emacs
;; restarts (kept with the link, under its own key). A topic made without
;; its icon (before the listing had one) given it as the bot starts or this
;; is loaded, at Emacs too, its messages kept. In it, a message per item of
;; the crew (an agent, a monitor), in the crew's order, never pinned, posted
;; without a notification, with its buttons if it has any. An item added:
;; its message, at the end; gone: deleted.
;;
;; EDITED WHILE YOU'RE AWAY (config/presence.el: away or quiet, as an edit
;; never notifies): an item's change edits its message, every :tick
;; seconds too if the listing has one (for how long). Back at Emacs: each
;; edited once, as it is then, ending with "not updated since HH:MM:
;; you're at Emacs", and no longer edited; away again, each brought up to
;; date at once. A listing with :stamp ends each message with "no change
;; since HH:MM" meanwhile: when its text last changed (kept with it, an
;; edit for its footer alone aside), its day too if not today (18 Dec
;; 08:52).
;;
;; BATCHED: at most one edit a message every :interval seconds, showing the
;; item as it is then; one on its way, the next waits for it. Nothing
;; changed (its text as last sent, kept with the link, its stamp aside):
;; no edit. While the bot's queue is longer than `+my/telegram-crew-
;; backlog', none goes (the next shows the latest): your answers and
;; hands first.
;;
;; LOADED INTO A RUNNING EMACS (scripts/config-reload.sh), its bot started:
;; each linked crew's messages brought up to date at once, in the crew's
;; order, as when the bot starts (the same ones, edited if changed). A
;; listing with :prune: the messages of items gone meanwhile deleted
;; (`+my/telegram-crew-listing-prune', which its file calls as a crew
;; opens too).
;;
;; AN ITEM ENDED (`+my/telegram-crew-listing-end': a temporary monitor):
;; its message edited once more to say so, its buttons gone, ending with
;; "this message is deleted at HH:MM"; kept with the link till then (not
;; pruned), deleted then, after Emacs restarts too (as its crew opens or the
;; bot starts, once that time has come). The item back meanwhile (made
;; again, the same key): that message is its again, edited.
;;
;; THE CREW CLOSED: each message edited to end with "not updated since
;; HH:MM: its crew is closed in Emacs", its buttons gone (an ended one's
;; left as it is); the topic closed. Back (Emacs started again too): the
;; topic reopened, each message (the same ones, kept by the item's key with
;; the link) brought up to date.
;;
;; GONE IN TELEGRAM: a message deleted there (its edit not found), posted
;; again; the topic deleted (a message to it refused), made again with its
;; messages. Telegram refusing to make it (the bot no longer an admin, the
;; group's topics off): said once in Emacs, nothing goes to General, not
;; asked again until the group is linked again, an agent's topic is made
;; there, or the bot starts.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function +my/presence "presence")

(defvar +my/telegram-crew-listings nil
  "The listing topics, in the order they were defined: (NAME . PLIST)...
PLIST what `+my/telegram-crew-listing-define' was given, and its calls:
:runs, each message's, by its item's handle (a plist: :timer its next
look's, :busy non-nil while a call of it is on its way, :again non-nil
\(now: at once) if its item changed meanwhile, :force non-nil to edit it
while you're at Emacs too, :sent when it was last sent, a `float-time');
:waiting, the crews whose topic is being made or reopened (PROJECT → the
functions waiting for it); :refused, the groups where Telegram refused to
make it, said once each; :iconing, the topics (CHAT . THREAD) whose icon
was asked for, not given yet; :ticker, while you're away, each message
looked at again every :tick seconds; :endings, the messages of items
ended, their deletion's timer by (PROJECT . KEY).")

(defun +my/telegram-crew-listing-define (name &rest props)
  "The listing topic NAME (a symbol), as PROPS say:
:title, its topic's name; :icon, its topic's icon, a custom emoji's id
\(a string, one of Telegram's topic icons: getForumTopicIconStickers),
nil for Telegram's own; :prop, its key in the group's link
\(groups.el); :on, a function: non-nil if linked crews have it (its
package there, its variable on); :interval, a function: the seconds
between two edits of a message, at least; :tick, the seconds between two
looks at each message while you're away, nil for none; :test, its
handles' (`eq' by default); :handles, a function of a project: its
items' handles, in order (none ever: the topic alone, what follows not
needed); :key, a function of a handle: its item's name in the topic, a
string; :project, a function of a handle: its project;
:member-p, a function of a handle: non-nil if its item is still in its
crew; :body, a function of a handle and the group's chat: its message's
text (Telegram's HTML), nil if it's gone; :keyboard, nil or a function of
a handle: its message's buttons (an inline keyboard, nil for none);
:stamp, non-nil: \"no change since HH:MM\" under each message meanwhile
\(when its text last changed); :prune, non-nil: brought up to date at
once, the messages of items gone deleted
\(see `+my/telegram-crew-listing-prune'). Defined again (its file loaded
again): its calls kept."
  (let* ((was (alist-get name +my/telegram-crew-listings))
         (listing (append props
                          (list :runs (or (plist-get was :runs)
                                          (make-hash-table :test (or (plist-get props :test) #'eq)))
                                :waiting (or (plist-get was :waiting) (make-hash-table :test #'equal))
                                :endings (or (plist-get was :endings) (make-hash-table :test #'equal))
                                :refused (plist-get was :refused)
                                :iconing (plist-get was :iconing)
                                :ticker (plist-get was :ticker)))))
    (if was
        (setcdr (assq name +my/telegram-crew-listings) listing)
      (setq +my/telegram-crew-listings (append +my/telegram-crew-listings (list (cons name listing)))))
    name))

(defun +my/telegram-crew-listing--get (listing prop)
  "PROP of LISTING (its name)."
  (plist-get (alist-get listing +my/telegram-crew-listings) prop))

(defun +my/telegram-crew-listing--set (listing prop value)
  "PROP of LISTING (its name) now VALUE."
  (plist-put (alist-get listing +my/telegram-crew-listings) prop value))

(defun +my/telegram-crew-listing--call (listing prop &rest args)
  "LISTING's function PROP called with ARGS."
  (apply (+my/telegram-crew-listing--get listing prop) args))

;; KEPT WITH THE LINK
(defun +my/telegram-crew-listing-kept (listing project)
  "PROJECT's LISTING topic as kept: (:thread ID :closed BOOL :icon ICON
:messages ((KEY :id ID :text TEXT :footer KIND :buttons MARKUP :changed
TIME :ending WHEN)...)), ICON the icon it was given (nil: Telegram's
own), TEXT a message's text as last sent without its footer, KIND that
footer's (nil, here, closed, ending), MARKUP its buttons as last sent (an
inline keyboard, nil for none), TIME when that text was first sent (a
`float-time'), WHEN when it's deleted, its item ended (a `float-time';
none for an item still there)."
  (+my/telegram-group-listing project (+my/telegram-crew-listing--get listing :prop)))

(defun +my/telegram-crew-listing--keep (listing project prop value)
  "PROP of PROJECT's LISTING topic now VALUE, kept."
  (+my/telegram-group-set-listing project (+my/telegram-crew-listing--get listing :prop)
                                  (plist-put (copy-sequence (+my/telegram-crew-listing-kept listing project))
                                             prop value)))

(defun +my/telegram-crew-listing-message (listing project key)
  "The message of PROJECT's item KEY in its LISTING topic: (:id ID :text
TEXT :footer KIND :buttons MARKUP :changed TIME), or nil."
  (cdr (assoc key (plist-get (+my/telegram-crew-listing-kept listing project) :messages))))

(defun +my/telegram-crew-listing-put (listing project key message)
  "The message of PROJECT's item KEY in its LISTING topic now MESSAGE (nil:
none), kept."
  (let ((messages (assoc-delete-all key (copy-sequence (plist-get (+my/telegram-crew-listing-kept listing project)
                                                                  :messages)))))
    (+my/telegram-crew-listing--keep listing project :messages
                                     (if message (append messages (list (cons key message))) messages))))

(defun +my/telegram-crew-listing-topic-p (chat thread &optional listing)
  "Non-nil if THREAD is a listing topic of linked group CHAT (LISTING's,
if given)."
  (when-let* ((thread)
              (project (+my/telegram-group-crew chat)))
    (seq-some (lambda (each)
                (equal (plist-get (+my/telegram-crew-listing-kept each project) :thread) thread))
              (if listing (list listing) (mapcar #'car +my/telegram-crew-listings)))))

(defun +my/telegram-crew-listing-key-of (listing project id)
  "The key of PROJECT's item whose message in its LISTING topic is ID, or
nil."
  (car (seq-find (lambda (message) (equal (plist-get (cdr message) :id) id))
                 (plist-get (+my/telegram-crew-listing-kept listing project) :messages))))

;; ITS TEXT
(defun +my/telegram-crew-listing--time (time)
  "TIME (a `float-time') as a footer says it: 08:52 today, else 18 Dec
08:52."
  (format-time-string (if (equal (format-time-string "%F" time) (format-time-string "%F")) "%H:%M" "%-d %b %H:%M")
                      time))

(defun +my/telegram-crew-listing--footer (listing footer time)
  "The footer under a message of LISTING: FOOTER (here, closed) why it's
no longer updated; ending (its item ended), TIME when it's deleted; nil,
its stamp if it has one: TIME when its text last changed. TIME a
`float-time', said 08:52 today, else 18 Dec 08:52."
  (let ((now (format-time-string "%H:%M")))
    (pcase footer
      ('here (format "\n\n<i>not updated since %s: you're at Emacs</i>" now))
      ('closed (format "\n\n<i>not updated since %s: its crew is closed in Emacs</i>" now))
      ('ending (format "\n\n<i>this message is deleted at %s</i>" (+my/telegram-crew-listing--time time)))
      (_ (if (+my/telegram-crew-listing--get listing :stamp)
             (format "\n\n<i>no change since %s</i>" (+my/telegram-crew-listing--time time))
           "")))))

(defun +my/telegram-crew-listing--changed (kept text)
  "When a message's text last changed, sent now as TEXT, KEPT its message
as kept (nil: none): KEPT's time if TEXT is its text, else now."
  (or (and (equal text (plist-get kept :text)) (plist-get kept :changed))
      (float-time)))

(defun +my/telegram-crew-listing--markup (listing handle)
  "The buttons of HANDLE's message in its LISTING topic: an inline
keyboard, or nil if it has none."
  (when-let* ((keyboard (+my/telegram-crew-listing--get listing :keyboard)))
    (funcall keyboard handle)))

(defun +my/telegram-crew-listing--buttons (markup)
  "MARKUP (an inline keyboard, nil for none) as a call's params:
\(:reply_markup MARKUP), or nil."
  (and markup (list :reply_markup markup)))

;; WHEN
(defun +my/telegram-crew-listing-on-p (listing)
  "Non-nil if linked crews have their LISTING topic: on, the bot paired."
  (and (featurep 'agent-workspace-core) (+my/telegram-bot-paired-p)
       (+my/telegram-crew-listing--call listing :on)))

(defun +my/telegram-crew-listing--live-p ()
  "Non-nil if the messages are kept up to date: you're away (or quiet)."
  (not (and (fboundp '+my/presence) (eq (+my/presence) 'here))))

(defun +my/telegram-crew-listing--handles (listing &optional project)
  "LISTING's handles in PROJECT's crew (default: every crew open in Emacs),
those of crews linked to a group."
  (and (featurep 'agent-workspace-core)
       (mapcan (lambda (crew)
                 (and (+my/telegram-group crew)
                      (copy-sequence (+my/telegram-crew-listing--call listing :handles crew))))
               (if project
                   (and (member project (agent-workspace-crews)) (list project))
                 (agent-workspace-crews)))))

(defun +my/telegram-crew-listing--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches
REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

;; THE TOPIC
(defun +my/telegram-crew-listing-topic (listing project then)
  "PROJECT's LISTING topic, to THEN as (CHAT THREAD): made first if it has
none, reopened if closed, given its icon if it hasn't it. THREAD nil:
Telegram refused (once refused, not asked again until the group is linked
again, an agent's topic is made there or the bot starts), or the crew
isn't linked."
  (let* ((chat (+my/telegram-group project))
         (kept (and chat (+my/telegram-crew-listing-kept listing project)))
         (thread (plist-get kept :thread))
         (waiting (+my/telegram-crew-listing--get listing :waiting)))
    (cond ((not chat) (funcall then nil nil))
          ((and thread (not (plist-get kept :closed)))
           (+my/telegram-crew-listing--icon listing project)
           (funcall then chat thread))
          ((and (not thread) (member chat (+my/telegram-crew-listing--get listing :refused))) (funcall then chat nil))
          ((gethash project waiting) (push then (gethash project waiting)))
          (t (puthash project (list then) waiting)
             (if thread
                 (+my/telegram-crew-listing--reopen listing project chat thread)
               (+my/telegram-crew-listing--make listing project chat))))))

(defun +my/telegram-crew-listing--ready (listing project chat thread)
  "PROJECT's LISTING topic THREAD in CHAT ready (nil: refused): given its
icon if it hasn't it, those waiting told."
  (let* ((table (+my/telegram-crew-listing--get listing :waiting))
         (waiting (reverse (gethash project table))))
    (remhash project table)
    (+my/telegram-crew-listing--icon listing project)
    (dolist (then waiting)
      (funcall then chat thread))))

(defun +my/telegram-crew-listing--refuse (listing chat refused)
  "Group CHAT refused (REFUSED non-nil) LISTING's topic, or no longer."
  (let ((groups (delete chat (copy-sequence (+my/telegram-crew-listing--get listing :refused)))))
    (+my/telegram-crew-listing--set listing :refused (if refused (cons chat groups) groups))))

(defun +my/telegram-crew-listing--make (listing project chat)
  "PROJECT's LISTING topic made in group CHAT with its icon, kept (its
messages before, gone with the topic before, forgotten). Refused by
Telegram: said once in Emacs, not asked again meanwhile (see
`+my/telegram-crew-listing-topic'); no answer: asked again with the next
message."
  (let ((title (+my/telegram-crew-listing--get listing :title))
        (icon (+my/telegram-crew-listing--get listing :icon)))
    (+my/telegram-bot--enqueue
     "createForumTopic" (append (list :chat_id chat :name title) (and icon (list :icon_custom_emoji_id icon)))
     (lambda (answer)
       (let* ((thread (plist-get (plist-get answer :result) :message_thread_id))
              (ours (and thread (equal (+my/telegram-group project) chat))))
         (cond (ours
                (+my/telegram-crew-listing--refuse listing chat nil)
                (+my/telegram-group-set-listing project (+my/telegram-crew-listing--get listing :prop)
                                                (append (list :thread thread) (and icon (list :icon icon)))))
               ((or thread (null answer) (member chat (+my/telegram-crew-listing--get listing :refused))))
               (t (+my/telegram-crew-listing--refuse listing chat t)
                  (message "Telegram: no %s topic in %s's group (%s): make the bot an admin with Manage Topics"
                           title (+my/telegram-crew-name project) (or (plist-get answer :description) "refused"))))
         (+my/telegram-crew-listing--ready listing project chat (and ours thread)))))))

(defun +my/telegram-crew-listing--reopen (listing project chat thread)
  "PROJECT's closed LISTING topic THREAD in CHAT reopened; gone (deleted in
Telegram), a new one made; not reopened otherwise (no answer), used as it
is (the bot, an admin, still writes there)."
  (+my/telegram-bot--enqueue
   "reopenForumTopic" (list :chat_id chat :message_thread_id thread)
   (lambda (answer)
     (cond ((or (plist-get answer :ok) (+my/telegram-crew-listing--error answer "topic_not_modified"))
            (+my/telegram-crew-listing--keep listing project :closed nil)
            (+my/telegram-crew-listing--ready listing project chat thread))
           ((+my/telegram-bot--thread-refused-p answer)
            (+my/telegram-group-set-listing project (+my/telegram-crew-listing--get listing :prop) nil)
            (+my/telegram-crew-listing--make listing project chat))
           (t (+my/telegram-crew-listing--ready listing project chat thread))))))

(defun +my/telegram-crew-listing--icon (listing project)
  "PROJECT's LISTING topic, open, given LISTING's icon if it hasn't it
\(made before the listing had one, or had another), its messages kept:
kept once given. No answer: asked again as the topic is next used;
refused by Telegram: not until the bot starts."
  (when-let* ((icon (+my/telegram-crew-listing--get listing :icon))
              (chat (+my/telegram-group project))
              (kept (+my/telegram-crew-listing-kept listing project))
              (thread (plist-get kept :thread))
              ((not (plist-get kept :closed)))
              ((not (equal icon (plist-get kept :icon))))
              (topic (cons chat thread))
              ((not (member topic (+my/telegram-crew-listing--get listing :iconing)))))
    (+my/telegram-crew-listing--set listing :iconing (cons topic (+my/telegram-crew-listing--get listing :iconing)))
    (+my/telegram-bot--enqueue
     "editForumTopic" (list :chat_id chat :message_thread_id thread :icon_custom_emoji_id icon)
     (lambda (answer)
       (let ((given (or (plist-get answer :ok) (+my/telegram-crew-listing--error answer "topic_not_modified"))))
         (when (or given (null answer))
           (+my/telegram-crew-listing--set listing :iconing
                                           (remove topic (+my/telegram-crew-listing--get listing :iconing))))
         (when (and given (equal (+my/telegram-group project) chat)
                    (equal (plist-get (+my/telegram-crew-listing-kept listing project) :thread) thread))
           (+my/telegram-crew-listing--keep listing project :icon icon)))))))

(defun +my/telegram-crew-listing--close (listing project)
  "PROJECT's LISTING topic closed (its messages kept), if it's open: once
its messages' last edits went."
  (when-let* ((chat (+my/telegram-group project))
              (kept (+my/telegram-crew-listing-kept listing project))
              (thread (plist-get kept :thread))
              ((not (plist-get kept :closed))))
    (+my/telegram-crew-listing--keep listing project :closed t)
    ;; After its other items' last edits, queued by the same close.
    (run-at-time 0 nil (lambda ()
                         (when (and (equal (+my/telegram-group project) chat)
                                    (plist-get (+my/telegram-crew-listing-kept listing project) :closed))
                           (+my/telegram-bot--enqueue "closeForumTopic"
                                                      (list :chat_id chat :message_thread_id thread)
                                                      #'ignore))))))

(defun +my/telegram-crew-listing--topic-gone (listing project thread)
  "PROJECT's LISTING topic THREAD refused a message: deleted in Telegram,
forgotten with its messages; made again, each posted there."
  (when (equal (plist-get (+my/telegram-crew-listing-kept listing project) :thread) thread)
    (+my/telegram-group-set-listing project (+my/telegram-crew-listing--get listing :prop) nil)
    (message "Telegram: %s's %s topic is gone: made again"
             (+my/telegram-crew-name project) (+my/telegram-crew-listing--get listing :title))
    (dolist (handle (+my/telegram-crew-listing--call listing :handles project))
      (+my/telegram-crew-listing-update listing handle t))))

;; AN ITEM'S MESSAGE
(defun +my/telegram-crew-listing--run (listing handle)
  "HANDLE's message's calls in its LISTING topic."
  (let ((runs (+my/telegram-crew-listing--get listing :runs)))
    (or (gethash handle runs)
        (puthash handle (list :handle handle) runs))))

(defun +my/telegram-crew-listing--forget-run (listing handle)
  "HANDLE's message's next look in its LISTING topic cancelled, its calls
forgotten."
  (let ((runs (+my/telegram-crew-listing--get listing :runs)))
    (when-let* ((run (gethash handle runs)))
      (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
      (remhash handle runs))))

(defun +my/telegram-crew-listing-update (listing handle &optional now force)
  "HANDLE's message in its LISTING topic brought up to date soon: NOW, at
once; else once its :interval seconds have gone since its last call.
FORCE: while you're at Emacs too (renamed: its buttons name it). Its
item back after it ended, its message still there: its again."
  (when (and (+my/telegram-crew-listing-on-p listing)
             (+my/telegram-group (+my/telegram-crew-listing--call listing :project handle)))
    (+my/telegram-crew-listing--back listing handle)
    (let ((run (+my/telegram-crew-listing--run listing handle)))
      (when force (plist-put run :force t))
      (cond ((plist-get run :busy)
             (plist-put run :again (if (or now (eq (plist-get run :again) 'now)) 'now t)))
            ((and (plist-get run :timer) (not now)))
            (t (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
               (plist-put run :timer
                          (run-at-time (if now 0 (max 0 (- (+ (or (plist-get run :sent) 0)
                                                               (+my/telegram-crew-listing--call listing :interval))
                                                            (float-time))))
                                       nil #'+my/telegram-crew-listing--flush listing handle)))))))

(defun +my/telegram-crew-listing--flush (listing handle)
  "HANDLE's message in its LISTING topic, its time come: brought up to
date; the bot's queue long, a second later."
  (when-let* ((run (gethash handle (+my/telegram-crew-listing--get listing :runs))))
    (plist-put run :timer nil)
    (cond ((not (+my/telegram-crew-listing-on-p listing)))
          ((not (+my/telegram-crew-listing--call listing :member-p handle)))
          ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
           (plist-put run :timer (run-at-time 1 nil #'+my/telegram-crew-listing--flush listing handle)))
          (t (+my/telegram-crew-listing--sync listing handle run)))))

(defun +my/telegram-crew-listing--sync (listing handle run)
  "HANDLE's message in its LISTING topic as it should be now: posted if
it has none, else edited if its text changed, its buttons alone if only
they did (a message sent before they changed: this config's new ones).
You at Emacs: once, saying so, then left as it is (unless RUN's
:force)."
  (let* ((project (+my/telegram-crew-listing--call listing :project handle))
         (live (+my/telegram-crew-listing--live-p))
         (force (plist-get run :force)))
    (plist-put run :force nil)
    (when live (+my/telegram-crew-listing--ticking listing))
    (unless (and (not live) (not force)
                 (eq (plist-get (+my/telegram-crew-listing-message
                                 listing project (+my/telegram-crew-listing--call listing :key handle))
                                :footer)
                     'here))
      (+my/telegram-crew-listing--sending run)
      (+my/telegram-crew-listing-topic
       listing project
       (lambda (chat thread)
         (let* ((kept (+my/telegram-crew-listing-message
                       listing project (+my/telegram-crew-listing--call listing :key handle)))
                (footer (unless live 'here))
                (text (and thread (+my/telegram-crew-listing--call listing :member-p handle)
                           (+my/telegram-crew-listing--call listing :body handle chat)))
                (buttons (and text (+my/telegram-crew-listing--markup listing handle)))
                (changed (+my/telegram-crew-listing--changed kept text)))
           (cond ((not text) (+my/telegram-crew-listing--done listing handle run))
                 ((not (plist-get kept :id))
                  (+my/telegram-crew-listing--post listing handle run chat thread text footer buttons changed))
                 ((not (and (equal text (plist-get kept :text)) (eq footer (plist-get kept :footer))))
                  (+my/telegram-crew-listing--edit listing handle run chat (plist-get kept :id)
                                                   text footer buttons changed))
                 ((equal buttons (plist-get kept :buttons))
                  (+my/telegram-crew-listing--done listing handle run))
                 (t (+my/telegram-crew-listing--edit-buttons
                     listing handle run chat (plist-get kept :id) buttons)))))))))

(defun +my/telegram-crew-listing--sending (run)
  "RUN's call on its way."
  (plist-put run :busy t)
  (plist-put run :sent (float-time)))

(defun +my/telegram-crew-listing--done (listing handle run)
  "HANDLE's message's call answered (RUN its calls): its item changed
meanwhile, looked at again."
  (plist-put run :busy nil)
  (when-let* ((again (plist-get run :again)))
    (plist-put run :again nil)
    (when (eq run (gethash handle (+my/telegram-crew-listing--get listing :runs)))
      (+my/telegram-crew-listing-update listing handle (eq again 'now)))))

(defun +my/telegram-crew-listing--post (listing handle run chat thread text footer buttons changed)
  "HANDLE's message posted in its LISTING topic THREAD of CHAT, TEXT and
FOOTER's line with BUTTONS (a markup, nil for none), no notification;
kept, its text CHANGED then (a `float-time'). Its item gone meanwhile, or
the topic another: deleted. The topic refused (deleted in Telegram):
forgotten, made again at once."
  (+my/telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :message_thread_id thread
                 :text (concat text (+my/telegram-crew-listing--footer listing footer changed)) :parse_mode "HTML"
                 :disable_notification t :link_preview_options '(:is_disabled t))
           (+my/telegram-crew-listing--buttons buttons))
   (lambda (answer)
     (let ((project (+my/telegram-crew-listing--call listing :project handle))
           (id (plist-get (plist-get answer :result) :message_id)))
       (cond ((and id (+my/telegram-crew-listing--call listing :member-p handle)
                   (equal (+my/telegram-group project) chat)
                   (equal (plist-get (+my/telegram-crew-listing-kept listing project) :thread) thread))
              (+my/telegram-crew-listing-put listing project (+my/telegram-crew-listing--call listing :key handle)
                                             (list :id id :text text :footer footer :buttons buttons
                                                   :changed changed)))
             (id (+my/telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id) #'ignore))
             ((+my/telegram-bot--thread-refused-p answer)
              (plist-put run :again 'now)
              (+my/telegram-crew-listing--topic-gone listing project thread))))
     (+my/telegram-crew-listing--done listing handle run))))

(defun +my/telegram-crew-listing--edit (listing handle run chat id text footer buttons changed)
  "HANDLE's message ID in CHAT edited to TEXT and FOOTER's line, BUTTONS
its buttons (a markup, nil for none); kept, its text CHANGED then (a
`float-time'), unless its crew closed meanwhile (kept as closed, edited
back once it's back) or its item ended (kept as ended). Not found
\(deleted in Telegram): forgotten, posted again at once; another error:
tried again with the next change."
  (let ((closed (eq (plist-get (+my/telegram-crew-listing-message
                                listing (+my/telegram-crew-listing--call listing :project handle)
                                (+my/telegram-crew-listing--call listing :key handle))
                               :footer)
                    'closed)))
    (+my/telegram-bot--enqueue
     "editMessageText"
     (append (list :chat_id chat :message_id id
                   :text (concat text (+my/telegram-crew-listing--footer listing footer changed)) :parse_mode "HTML"
                   :link_preview_options '(:is_disabled t))
             (+my/telegram-crew-listing--buttons buttons))
     (lambda (answer)
       (let* ((project (+my/telegram-crew-listing--call listing :project handle))
              (key (+my/telegram-crew-listing--call listing :key handle))
              (kept (+my/telegram-crew-listing-message listing project key)))
         (cond ((not (equal (plist-get kept :id) id)))
               ((and (eq (plist-get kept :footer) 'closed) (not closed)))
               ((plist-get kept :ending))
               ((or (plist-get answer :ok) (+my/telegram-crew-listing--error answer "not modified"))
                (+my/telegram-crew-listing-put listing project key
                                               (list :id id :text text :footer footer :buttons buttons
                                                     :changed changed)))
               ((+my/telegram-crew-listing--error answer "not found\\|can't be edited\\|message_id_invalid")
                (+my/telegram-crew-listing-put listing project key nil)
                (plist-put run :again 'now))))
       (+my/telegram-crew-listing--done listing handle run)))))

(defun +my/telegram-crew-listing--edit-buttons (listing handle run chat id buttons)
  "HANDLE's message ID in CHAT given BUTTONS (a markup, nil for none),
its text as it is; kept (unless its item ended meanwhile: kept as
ended). Not found (deleted in Telegram): forgotten, posted again at once;
another error: tried again with the next look."
  (+my/telegram-bot--enqueue
   "editMessageReplyMarkup"
   (append (list :chat_id chat :message_id id) (+my/telegram-crew-listing--buttons buttons))
   (lambda (answer)
     (let* ((project (+my/telegram-crew-listing--call listing :project handle))
            (key (+my/telegram-crew-listing--call listing :key handle))
            (kept (+my/telegram-crew-listing-message listing project key)))
       (cond ((not (equal (plist-get kept :id) id)))
             ((plist-get kept :ending))
             ((or (plist-get answer :ok) (+my/telegram-crew-listing--error answer "not modified"))
              (+my/telegram-crew-listing-put listing project key (plist-put (copy-sequence kept) :buttons buttons)))
             ((+my/telegram-crew-listing--error answer "not found\\|can't be edited\\|message_id_invalid")
              (+my/telegram-crew-listing-put listing project key nil)
              (plist-put run :again 'now))))
     (+my/telegram-crew-listing--done listing handle run))))

(defun +my/telegram-crew-listing-set-buttons (listing handle chat id)
  "HANDLE's message ID in CHAT (its LISTING topic) given its buttons as
they are now, at once (at Emacs too), its text as it is: kept as sent,
so its next look doesn't send them again."
  (let* ((buttons (+my/telegram-crew-listing--markup listing handle))
         (project (+my/telegram-crew-listing--call listing :project handle))
         (key (+my/telegram-crew-listing--call listing :key handle))
         (kept (+my/telegram-crew-listing-message listing project key)))
    (when (equal (plist-get kept :id) id)
      (+my/telegram-crew-listing-put listing project key (plist-put (copy-sequence kept) :buttons buttons)))
    (+my/telegram-bot--enqueue
     "editMessageReplyMarkup"
     (append (list :chat_id chat :message_id id) (+my/telegram-crew-listing--buttons buttons))
     #'ignore)))

(defun +my/telegram-crew-listing--delete (listing project key)
  "The message of PROJECT's item KEY in its LISTING topic deleted,
forgotten."
  (let ((chat (+my/telegram-group project))
        (id (plist-get (+my/telegram-crew-listing-message listing project key) :id)))
    (when (and chat id)
      (+my/telegram-crew-listing-put listing project key nil)
      (+my/telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id) #'ignore))))

(defun +my/telegram-crew-listing-remove (listing handle)
  "HANDLE's item gone from its crew: its message in its LISTING topic
deleted, forgotten."
  (+my/telegram-crew-listing--forget-run listing handle)
  (+my/telegram-crew-listing--delete listing (+my/telegram-crew-listing--call listing :project handle)
                                     (+my/telegram-crew-listing--call listing :key handle)))

(defun +my/telegram-crew-listing-end (listing handle text seconds)
  "HANDLE's item ended, gone from its crew: its message in its LISTING
topic edited to TEXT (Telegram's HTML) and a line saying when it's
deleted, its buttons gone, no longer edited; kept until then, SECONDS
from now (see `+my/telegram-crew-listing--ending'). None posted:
nothing."
  (+my/telegram-crew-listing--forget-run listing handle)
  (let* ((project (+my/telegram-crew-listing--call listing :project handle))
         (key (+my/telegram-crew-listing--call listing :key handle))
         (chat (+my/telegram-group project))
         (id (plist-get (+my/telegram-crew-listing-message listing project key) :id))
         (ending (+ (float-time) seconds)))
    (when (and chat id)
      (+my/telegram-crew-listing-put listing project key
                                     (list :id id :text text :footer 'ending :buttons nil :changed (float-time)
                                           :ending ending))
      (+my/telegram-bot--enqueue "editMessageText"
                                 (list :chat_id chat :message_id id :parse_mode "HTML"
                                       :text (concat text (+my/telegram-crew-listing--footer listing 'ending ending))
                                       :link_preview_options '(:is_disabled t))
                                 #'ignore)
      (+my/telegram-crew-listing--ending listing project key))))

(defun +my/telegram-crew-listing--ending (listing project key)
  "The message of PROJECT's item KEY in its LISTING topic, its item ended,
deleted at its :ending (at once if that's gone): its timer, the one
before (if any) cancelled."
  (when-let* ((ending (plist-get (+my/telegram-crew-listing-message listing project key) :ending)))
    (let ((timers (+my/telegram-crew-listing--get listing :endings))
          (place (cons project key)))
      (when (timerp (gethash place timers))
        (cancel-timer (gethash place timers)))
      (puthash place (run-at-time (max 0 (- ending (float-time))) nil
                                  #'+my/telegram-crew-listing--ended listing project key ending)
               timers))))

(defun +my/telegram-crew-listing--ended (listing project key ending)
  "The message of PROJECT's item KEY in its LISTING topic, its time come:
deleted if it's still the one that ended to go at ENDING (its item not
back meanwhile)."
  (remhash (cons project key) (+my/telegram-crew-listing--get listing :endings))
  (when (equal (plist-get (+my/telegram-crew-listing-message listing project key) :ending) ending)
    (+my/telegram-crew-listing--delete listing project key)))

(defun +my/telegram-crew-listing--back (listing handle)
  "HANDLE's item in its crew, its message ended (its item gone before):
its again, no longer deleted, edited as the item is with its next look."
  (let* ((project (+my/telegram-crew-listing--call listing :project handle))
         (key (+my/telegram-crew-listing--call listing :key handle))
         (kept (+my/telegram-crew-listing-message listing project key)))
    (when (and (plist-get kept :ending) (+my/telegram-crew-listing--call listing :member-p handle))
      (let ((timer (gethash (cons project key) (+my/telegram-crew-listing--get listing :endings))))
        (when (timerp timer) (cancel-timer timer)))
      (remhash (cons project key) (+my/telegram-crew-listing--get listing :endings))
      (+my/telegram-crew-listing-put listing project key
                                     (list :id (plist-get kept :id) :text (plist-get kept :text) :footer nil
                                           :buttons nil :changed (plist-get kept :changed))))))

(defun +my/telegram-crew-listing-closed (listing handle)
  "HANDLE's crew closed: its message in its LISTING topic saying so (its
text as it is now, or as last sent if it's gone), its buttons gone, no
longer edited; the topic closed. Its item ended (its message going
soon): left as it is."
  (+my/telegram-crew-listing--forget-run listing handle)
  (let* ((project (+my/telegram-crew-listing--call listing :project handle))
         (key (+my/telegram-crew-listing--call listing :key handle))
         (chat (+my/telegram-group project))
         (kept (+my/telegram-crew-listing-message listing project key))
         (id (plist-get kept :id)))
    (when (and chat id (not (plist-get kept :ending)))
      (let ((text (or (+my/telegram-crew-listing--call listing :body handle chat) (plist-get kept :text))))
        (+my/telegram-crew-listing-put listing project key
                                       (list :id id :text text :footer 'closed :buttons nil
                                             :changed (+my/telegram-crew-listing--changed kept text)))
        (+my/telegram-bot--enqueue "editMessageText"
                                   (list :chat_id chat :message_id id :parse_mode "HTML"
                                         :text (concat text (+my/telegram-crew-listing--footer listing 'closed nil))
                                         :link_preview_options '(:is_disabled t))
                                   #'ignore)))
    (+my/telegram-crew-listing--close listing project)))

;; WHILE YOU'RE AWAY
(defun +my/telegram-crew-listing--ticking (listing)
  "Each message of LISTING looked at again every :tick seconds, if it has
one and isn't yet."
  (when-let* ((tick (+my/telegram-crew-listing--get listing :tick))
              ((not (+my/telegram-crew-listing--get listing :ticker))))
    (+my/telegram-crew-listing--set listing :ticker
                                    (run-at-time tick tick #'+my/telegram-crew-listing--tick listing))))

(defun +my/telegram-crew-listing--tick (listing)
  "Each message of LISTING looked at again (for how long); you back at
Emacs, or none: no longer."
  (if (and (+my/telegram-crew-listing-on-p listing) (+my/telegram-crew-listing--live-p))
      (dolist (handle (+my/telegram-crew-listing--handles listing))
        (+my/telegram-crew-listing-update listing handle))
    (when (timerp (+my/telegram-crew-listing--get listing :ticker))
      (cancel-timer (+my/telegram-crew-listing--get listing :ticker)))
    (+my/telegram-crew-listing--set listing :ticker nil)))

(defun +my/telegram-crew-listing-forget (listing)
  "Every message's calls of LISTING forgotten here, none made again."
  (let ((runs (+my/telegram-crew-listing--get listing :runs)))
    (maphash (lambda (_handle run) (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer))))
             runs)
    (clrhash runs))
  (let ((endings (+my/telegram-crew-listing--get listing :endings)))
    (maphash (lambda (_place timer) (when (timerp timer) (cancel-timer timer))) endings)
    (clrhash endings))
  (clrhash (+my/telegram-crew-listing--get listing :waiting))
  (+my/telegram-crew-listing--set listing :refused nil)
  (+my/telegram-crew-listing--set listing :iconing nil)
  (when (timerp (+my/telegram-crew-listing--get listing :ticker))
    (cancel-timer (+my/telegram-crew-listing--get listing :ticker)))
  (+my/telegram-crew-listing--set listing :ticker nil))

(defun +my/telegram-crew-listing--forget-all ()
  "Every listing's calls forgotten here (the bot forgotten)."
  (dolist (each +my/telegram-crew-listings)
    (+my/telegram-crew-listing-forget (car each))))

;; ALL AT ONCE
(defun +my/telegram-crew-listing-prune (listing project)
  "The messages in PROJECT's LISTING topic of items no longer in its crew
\(gone while Emacs wasn't running) deleted, forgotten: its crew open in
Emacs and linked. One of an item ended, its time to go not come yet:
kept till then."
  (when (and (+my/telegram-group project) (member project (agent-workspace-crews)))
    (let ((keys (mapcar (lambda (handle) (+my/telegram-crew-listing--call listing :key handle))
                        (+my/telegram-crew-listing--call listing :handles project))))
      (dolist (message (plist-get (+my/telegram-crew-listing-kept listing project) :messages))
        (unless (member (car message) keys)
          (if (> (or (plist-get (cdr message) :ending) 0) (float-time))
              (+my/telegram-crew-listing--ending listing project (car message))
            (+my/telegram-crew-listing--delete listing project (car message))))))))

(defun +my/telegram-crew-listing-catch-up (listing)
  "Each linked crew's messages in its LISTING topic brought up to date at
once, in its crew's order: posted where there's none, the same ones
edited otherwise (at Emacs too, its topic given its icon if it hasn't
it). With :prune, those of items gone deleted."
  (when (+my/telegram-crew-listing-on-p listing)
    (dolist (project (agent-workspace-crews))
      (+my/telegram-crew-listing--icon listing project)
      (when (+my/telegram-crew-listing--get listing :prune)
        (+my/telegram-crew-listing-prune listing project)))
    (dolist (handle (+my/telegram-crew-listing--handles listing))
      (+my/telegram-crew-listing-update listing handle t))))

;; WHEN IT CHANGES
(defun +my/telegram-crew-listing--presence-h (old new)
  "You back at Emacs, or away from it (`+my/presence-change-functions'):
each message brought up to date at once (back: saying you're at Emacs)."
  (when (or (eq old 'here) (eq new 'here))
    (dolist (each +my/telegram-crew-listings)
      (+my/telegram-crew-listing-catch-up (car each)))))

(defun +my/telegram-crew-listing--linked-h (project chat)
  "PROJECT's crew just linked to group CHAT: its listings' topics (asked
again if refused before), a message for each of its items."
  (dolist (each +my/telegram-crew-listings)
    (let ((listing (car each)))
      (+my/telegram-crew-listing--refuse listing chat nil)
      (when (+my/telegram-crew-listing-on-p listing)
        (dolist (handle (+my/telegram-crew-listing--call listing :handles project))
          (+my/telegram-crew-listing-update listing handle t))))))

(defun +my/telegram-crew-listing--unlinked-h (project _chat)
  "PROJECT's crew no longer linked: its messages' calls forgotten."
  (dolist (each +my/telegram-crew-listings)
    (let ((listing (car each)))
      (remhash project (+my/telegram-crew-listing--get listing :waiting))
      (dolist (handle (hash-table-keys (+my/telegram-crew-listing--get listing :runs)))
        (when (equal (+my/telegram-crew-listing--call listing :project handle) project)
          (+my/telegram-crew-listing--forget-run listing handle))))))

(defun +my/telegram-crew-listing--topic-made-h (agent chat _thread)
  "AGENT's topic made in group CHAT (`+my/telegram-crew-topic-made-
functions'): the bot may make topics there now; a listing's topic, if
refused before, asked again."
  (dolist (each +my/telegram-crew-listings)
    (let ((listing (car each)))
      (when (member chat (+my/telegram-crew-listing--get listing :refused))
        (+my/telegram-crew-listing--refuse listing chat nil)
        (when (+my/telegram-crew-listing-on-p listing)
          (dolist (handle (+my/telegram-crew-listing--call listing :handles (agent-workspace-agent-project agent)))
            (+my/telegram-crew-listing-update listing handle t)))))))

(defun +my/telegram-crew-listing--started-h ()
  "The bot started: each linked crew's messages brought up to date (Emacs
started again: the same ones; a listing's topic or its icon refused,
asked again)."
  (dolist (each +my/telegram-crew-listings)
    (+my/telegram-crew-listing--set (car each) :refused nil)
    (+my/telegram-crew-listing--set (car each) :iconing nil)
    (+my/telegram-crew-listing-catch-up (car each))))

(add-hook '+my/presence-change-functions #'+my/telegram-crew-listing--presence-h)
(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-listing--linked-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-listing--unlinked-h)
(add-hook '+my/telegram-crew-topic-made-functions #'+my/telegram-crew-listing--topic-made-h)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-listing--started-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-listing--forget-all)
