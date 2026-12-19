;;; $DOOMDIR/config/telegram/crew-agents.el -*- lexical-binding: t; -*-
;; The Agents topic in a crew's group (config/telegram.el, THE AGENTS
;; TOPIC). Loaded from config/telegram.el, after crew-cards.el (its text
;; and buttons) and crew-topics.el.
;;
;; In a linked group (config/telegram/groups.el), a topic named Agents:
;; made as the group is linked and as an agent joins (none yet), closed
;; when the crew closes, reopened when it's back; the same topic after
;; Emacs restarts (kept with the link). In it, a message per agent of the
;; crew, in the crew's order, never pinned, posted without a notification:
;; its colour, name and role, then its card's text (crew-cards.el: its
;; state and for how long, a raised hand's link to its topic, its issue,
;; branch, file and line, changed files, loop, events waiting), and its
;; card's buttons (Sleep or Wake, Loop on or off, Reset, Stop while it
;; works), which crew-commands.el does as on any card. An agent joining:
;; its message, at the end; renamed or a new role: edited; leaving the
;; crew: deleted.
;;
;; EDITED WHILE YOU'RE AWAY (config/presence.el: away or quiet, as an edit
;; never notifies): an agent's change (its state, issue, loop, where it
;; is...) edits its message, every `+my/telegram-crew-agents--tick'
;; seconds too (for how long). Back at Emacs: each edited once, as it is
;; then, ending with "not updated since HH:MM: you're at Emacs", and no
;; longer edited; away again, each brought up to date at once.
;;
;; BATCHED: at most one edit a message every
;; `+my/telegram-crew-agents-interval' seconds, showing the agent as it is
;; then; one on its way, the next waits for it. Nothing changed (its text
;; as last sent, kept with the link): no edit. While the bot's queue is
;; longer than `+my/telegram-crew-backlog', none goes (the next shows the
;; latest): your answers and hands first.
;;
;; LOADED INTO A RUNNING EMACS (scripts/config-reload.sh), its bot started:
;; each linked crew's messages brought up to date at once, in the crew's
;; order, as when the bot starts (the same ones, edited if changed).
;;
;; THE CREW CLOSED: each message edited to end with "not updated since
;; HH:MM: its crew is closed in Emacs", its buttons gone; the topic closed.
;; Back (Emacs started again too): the topic reopened, each message (the
;; same ones, kept by the agent's name with the link) brought up to date.
;;
;; GONE IN TELEGRAM: a message deleted there (its edit not found), posted
;; again; the topic deleted (a message to it refused), made again with its
;; messages. Telegram refusing to make it (the bot no longer an admin, the
;; group's topics off): said once in Emacs, nothing goes to General, not
;; asked again until the group is linked again, an agent's topic is made
;; there, or the bot starts.
;;
;; WRITING THERE: a reply to an agent's message goes to that agent; #name,
;; #role or #all, as in General (config/telegram/crew-talk.el).

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function +my/presence "presence")

(defconst +my/telegram-crew-agents--title "Agents" "The Agents topic's name.")

(defconst +my/telegram-crew-agents--tick 300
  "Seconds between two looks at each message while you're away, its agent
unchanged: for how long it's been in its state.")

(defvar +my/telegram-crew-agents--runs (make-hash-table :test #'eq)
  "Each agent's message's calls, by its agent: a plist, :timer its next
look's, :busy non-nil while a call of it is on its way, :again non-nil
\(now: at once) if its agent changed meanwhile, :force non-nil to edit it
while you're at Emacs too (renamed), :sent when it was last sent (a
`float-time').")

(defvar +my/telegram-crew-agents--waiting (make-hash-table :test #'equal)
  "Crews whose Agents topic is being made or reopened: PROJECT → the
functions waiting for it.")

(defvar +my/telegram-crew-agents--refused nil
  "The groups where Telegram refused to make the Agents topic, said once
each.")

(defvar +my/telegram-crew-agents--ticker nil
  "While you're away: every `+my/telegram-crew-agents--tick' seconds, each
message looked at again.")

;; KEPT WITH THE LINK
(defun +my/telegram-crew-agents--kept (project)
  "PROJECT's Agents topic as kept (`+my/telegram-group-agents')."
  (+my/telegram-group-agents project))

(defun +my/telegram-crew-agents--keep (project prop value)
  "PROP of PROJECT's Agents topic now VALUE, kept."
  (+my/telegram-group-set-agents project (plist-put (copy-sequence (+my/telegram-crew-agents--kept project)) prop value)))

(defun +my/telegram-crew-agents--message (project name)
  "The message of PROJECT's agent NAME there: (:id ID :text TEXT :footer
KIND), or nil."
  (cdr (assoc name (plist-get (+my/telegram-crew-agents--kept project) :messages))))

(defun +my/telegram-crew-agents--put (project name message)
  "The message of PROJECT's agent NAME now MESSAGE (nil: none), kept."
  (let ((messages (assoc-delete-all name (copy-sequence (plist-get (+my/telegram-crew-agents--kept project) :messages)))))
    (+my/telegram-crew-agents--keep project :messages
                                    (if message (append messages (list (cons name message))) messages))))

(defun +my/telegram-crew-agents-topic-p (chat thread)
  "Non-nil if THREAD is the Agents topic of linked group CHAT."
  (when-let* ((thread)
              (project (+my/telegram-group-crew chat)))
    (equal (plist-get (+my/telegram-crew-agents--kept project) :thread) thread)))

(defun +my/telegram-crew-agents-about (chat id)
  "What message ID in linked group CHAT is about, if it's an agent's in
its Agents topic: (:agent AGENT), (:gone NAME) for one no longer in the
crew; else nil."
  (when-let* ((id)
              (project (+my/telegram-group-crew chat))
              (name (car (seq-find (lambda (message) (equal (plist-get (cdr message) :id) id))
                                   (plist-get (+my/telegram-crew-agents--kept project) :messages)))))
    (if-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))))
        (list :agent agent)
      (list :gone name))))

;; ITS TEXT
(defun +my/telegram-crew-agents--text (agent chat footer)
  "AGENT's message (Telegram's HTML): its colour, name and role, its
card's text (in group CHAT: a raised hand links its topic); FOOTER (here,
closed) why it's no longer updated, under it."
  (concat (+my/telegram-crew-board-heading agent) "\n"
          (+my/telegram-crew-cards--body agent chat)
          (pcase footer
            ('here (format "\n\n<i>not updated since %s: you're at Emacs</i>" (format-time-string "%H:%M")))
            ('closed (format "\n\n<i>not updated since %s: its crew is closed in Emacs</i>"
                             (format-time-string "%H:%M")))
            (_ ""))))

;; WHEN
(defun +my/telegram-crew-agents--on-p ()
  "Non-nil if linked crews have their Agents topic: on, the bot paired."
  (and +my/telegram-crew-agents (featurep 'agent-workspace-core) (+my/telegram-bot-paired-p)))

(defun +my/telegram-crew-agents--live-p ()
  "Non-nil if the messages are kept up to date: you're away (or quiet)."
  (not (and (fboundp '+my/presence) (eq (+my/presence) 'here))))

(defun +my/telegram-crew-agents--member-p (agent)
  "Non-nil if AGENT is still in its crew (not gone, its crew open)."
  (memq agent (agent-workspace-agents (agent-workspace-agent-project agent))))

(defun +my/telegram-crew-agents--agents ()
  "The agents of the crews open in Emacs and linked to a group."
  (and (featurep 'agent-workspace-core)
       (mapcan (lambda (project) (and (+my/telegram-group project) (copy-sequence (agent-workspace-agents project))))
               (agent-workspace-crews))))

(defun +my/telegram-crew-agents--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches
REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

;; THE TOPIC
(defun +my/telegram-crew-agents--topic (project then)
  "PROJECT's Agents topic, to THEN as (CHAT THREAD): made first if it has
none, reopened if closed. THREAD nil: Telegram refused (once refused,
not asked again until the group is linked again, an agent's topic is
made there or the bot starts), or the crew isn't linked."
  (let* ((chat (+my/telegram-group project))
         (kept (and chat (+my/telegram-crew-agents--kept project)))
         (thread (plist-get kept :thread)))
    (cond ((not chat) (funcall then nil nil))
          ((and thread (not (plist-get kept :closed))) (funcall then chat thread))
          ((and (not thread) (member chat +my/telegram-crew-agents--refused)) (funcall then chat nil))
          ((gethash project +my/telegram-crew-agents--waiting)
           (push then (gethash project +my/telegram-crew-agents--waiting)))
          (t (puthash project (list then) +my/telegram-crew-agents--waiting)
             (if thread
                 (+my/telegram-crew-agents--reopen project chat thread)
               (+my/telegram-crew-agents--make project chat))))))

(defun +my/telegram-crew-agents--ready (project chat thread)
  "PROJECT's Agents topic THREAD in CHAT ready (nil: refused): those
waiting told."
  (let ((waiting (reverse (gethash project +my/telegram-crew-agents--waiting))))
    (remhash project +my/telegram-crew-agents--waiting)
    (dolist (then waiting)
      (funcall then chat thread))))

(defun +my/telegram-crew-agents--make (project chat)
  "PROJECT's Agents topic made in group CHAT, kept (its messages before,
gone with the topic before, forgotten). Refused by Telegram: said once in
Emacs, not asked again meanwhile (see `+my/telegram-crew-agents--topic');
no answer: asked again with the next message."
  (+my/telegram-bot--enqueue
   "createForumTopic" (list :chat_id chat :name +my/telegram-crew-agents--title)
   (lambda (answer)
     (let* ((thread (plist-get (plist-get answer :result) :message_thread_id))
            (ours (and thread (equal (+my/telegram-group project) chat))))
       (cond (ours
              (setq +my/telegram-crew-agents--refused (delete chat +my/telegram-crew-agents--refused))
              (+my/telegram-group-set-agents project (list :thread thread)))
             ((or thread (null answer) (member chat +my/telegram-crew-agents--refused)))
             (t (push chat +my/telegram-crew-agents--refused)
                (message "Telegram: no Agents topic in %s's group (%s): make the bot an admin with Manage Topics"
                         (+my/telegram-crew-name project) (or (plist-get answer :description) "refused"))))
       (+my/telegram-crew-agents--ready project chat (and ours thread))))))

(defun +my/telegram-crew-agents--reopen (project chat thread)
  "PROJECT's closed Agents topic THREAD in CHAT reopened; gone (deleted in
Telegram), a new one made; not reopened otherwise (no answer), used as it
is (the bot, an admin, still writes there)."
  (+my/telegram-bot--enqueue
   "reopenForumTopic" (list :chat_id chat :message_thread_id thread)
   (lambda (answer)
     (cond ((or (plist-get answer :ok) (+my/telegram-crew-agents--error answer "topic_not_modified"))
            (+my/telegram-crew-agents--keep project :closed nil)
            (+my/telegram-crew-agents--ready project chat thread))
           ((+my/telegram-bot--thread-refused-p answer)
            (+my/telegram-group-set-agents project nil)
            (+my/telegram-crew-agents--make project chat))
           (t (+my/telegram-crew-agents--ready project chat thread))))))

(defun +my/telegram-crew-agents--close (project)
  "PROJECT's Agents topic closed (its messages kept), if it's open: once
its messages' last edits went."
  (when-let* ((chat (+my/telegram-group project))
              (kept (+my/telegram-crew-agents--kept project))
              (thread (plist-get kept :thread))
              ((not (plist-get kept :closed))))
    (+my/telegram-crew-agents--keep project :closed t)
    ;; After its other agents' last edits, queued by the same close.
    (run-at-time 0 nil (lambda ()
                         (when (and (equal (+my/telegram-group project) chat)
                                    (plist-get (+my/telegram-crew-agents--kept project) :closed))
                           (+my/telegram-bot--enqueue "closeForumTopic"
                                                      (list :chat_id chat :message_thread_id thread)
                                                      #'ignore))))))

(defun +my/telegram-crew-agents--topic-gone (project thread)
  "PROJECT's Agents topic THREAD refused a message: deleted in Telegram,
forgotten with its messages; made again, each posted there."
  (when (equal (plist-get (+my/telegram-crew-agents--kept project) :thread) thread)
    (+my/telegram-group-set-agents project nil)
    (message "Telegram: %s's Agents topic is gone: made again" (+my/telegram-crew-name project))
    (dolist (agent (agent-workspace-agents project))
      (+my/telegram-crew-agents--update agent t))))

;; AN AGENT'S MESSAGE
(defun +my/telegram-crew-agents--run (agent)
  "AGENT's message's calls (`+my/telegram-crew-agents--runs')."
  (or (gethash agent +my/telegram-crew-agents--runs)
      (puthash agent (list :agent agent) +my/telegram-crew-agents--runs)))

(defun +my/telegram-crew-agents--forget-run (agent)
  "AGENT's message's next look cancelled, its calls forgotten."
  (when-let* ((run (gethash agent +my/telegram-crew-agents--runs)))
    (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
    (remhash agent +my/telegram-crew-agents--runs)))

(defun +my/telegram-crew-agents--update (agent &optional now force)
  "AGENT's message brought up to date soon: NOW, at once; else once
`+my/telegram-crew-agents-interval' seconds have gone since its last
call. FORCE: while you're at Emacs too (renamed: its buttons name it)."
  (when (and (+my/telegram-crew-agents--on-p) (+my/telegram-group (agent-workspace-agent-project agent)))
    (let ((run (+my/telegram-crew-agents--run agent)))
      (when force (plist-put run :force t))
      (cond ((plist-get run :busy)
             (plist-put run :again (if (or now (eq (plist-get run :again) 'now)) 'now t)))
            ((and (plist-get run :timer) (not now)))
            (t (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer)))
               (plist-put run :timer
                          (run-at-time (if now 0 (max 0 (- (+ (or (plist-get run :sent) 0)
                                                               +my/telegram-crew-agents-interval)
                                                            (float-time))))
                                       nil #'+my/telegram-crew-agents--flush agent)))))))

(defun +my/telegram-crew-agents--flush (agent)
  "AGENT's message, its time come: brought up to date; the bot's queue
long, a second later."
  (when-let* ((run (gethash agent +my/telegram-crew-agents--runs)))
    (plist-put run :timer nil)
    (cond ((not (+my/telegram-crew-agents--on-p)))
          ((not (+my/telegram-crew-agents--member-p agent)))
          ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
           (plist-put run :timer (run-at-time 1 nil #'+my/telegram-crew-agents--flush agent)))
          (t (+my/telegram-crew-agents--sync agent run)))))

(defun +my/telegram-crew-agents--sync (agent run)
  "AGENT's message as it should be now: posted if it has none, else edited
if its text changed. You at Emacs: once, saying so, then left as it is
\(unless RUN's :force)."
  (let* ((project (agent-workspace-agent-project agent))
         (live (+my/telegram-crew-agents--live-p))
         (force (plist-get run :force)))
    (plist-put run :force nil)
    (when live (+my/telegram-crew-agents--ticking))
    (unless (and (not live) (not force)
                 (eq (plist-get (+my/telegram-crew-agents--message project (agent-workspace-agent-name agent)) :footer)
                     'here))
      (+my/telegram-crew-agents--sending run)
      (+my/telegram-crew-agents--topic
       project
       (lambda (chat thread)
         (let* ((kept (+my/telegram-crew-agents--message project (agent-workspace-agent-name agent)))
                (footer (unless live 'here))
                (text (and thread (+my/telegram-crew-agents--text agent chat footer))))
           (cond ((not (and thread (+my/telegram-crew-agents--member-p agent)))
                  (+my/telegram-crew-agents--done agent run))
                 ((not (plist-get kept :id)) (+my/telegram-crew-agents--post agent run chat thread text footer))
                 ((equal text (plist-get kept :text)) (+my/telegram-crew-agents--done agent run))
                 (t (+my/telegram-crew-agents--edit agent run chat (plist-get kept :id) text footer)))))))))

(defun +my/telegram-crew-agents--sending (run)
  "RUN's call on its way."
  (plist-put run :busy t)
  (plist-put run :sent (float-time)))

(defun +my/telegram-crew-agents--done (agent run)
  "AGENT's message's call answered (RUN its calls): its agent changed
meanwhile, looked at again."
  (plist-put run :busy nil)
  (when-let* ((again (plist-get run :again)))
    (plist-put run :again nil)
    (when (eq run (gethash agent +my/telegram-crew-agents--runs))
      (+my/telegram-crew-agents--update agent (eq again 'now)))))

(defun +my/telegram-crew-agents--post (agent run chat thread text footer)
  "AGENT's message posted in topic THREAD of CHAT, TEXT with its buttons,
no notification; kept. Its agent gone meanwhile, or the topic another:
deleted. The topic refused (deleted in Telegram): forgotten, made again
at once."
  (+my/telegram-bot--enqueue
   "sendMessage"
   (list :chat_id chat :message_thread_id thread :text text :parse_mode "HTML"
         :disable_notification t :link_preview_options '(:is_disabled t)
         :reply_markup (+my/telegram-crew-cards--keyboard agent))
   (lambda (answer)
     (let ((project (agent-workspace-agent-project agent))
           (id (plist-get (plist-get answer :result) :message_id)))
       (cond ((and id (+my/telegram-crew-agents--member-p agent) (equal (+my/telegram-group project) chat)
                   (equal (plist-get (+my/telegram-crew-agents--kept project) :thread) thread))
              (+my/telegram-crew-agents--put project (agent-workspace-agent-name agent)
                                             (list :id id :text text :footer footer)))
             (id (+my/telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id) #'ignore))
             ((+my/telegram-bot--thread-refused-p answer)
              (plist-put run :again 'now)
              (+my/telegram-crew-agents--topic-gone project thread))))
     (+my/telegram-crew-agents--done agent run))))

(defun +my/telegram-crew-agents--edit (agent run chat id text footer)
  "AGENT's message ID in CHAT edited to TEXT, its buttons as they are now;
kept. Not found (deleted in Telegram): forgotten, posted again at once;
another error: tried again with the next change."
  (+my/telegram-bot--enqueue
   "editMessageText"
   (list :chat_id chat :message_id id :text text :parse_mode "HTML"
         :link_preview_options '(:is_disabled t)
         :reply_markup (+my/telegram-crew-cards--keyboard agent))
   (lambda (answer)
     (let ((project (agent-workspace-agent-project agent))
           (name (agent-workspace-agent-name agent)))
       (cond ((not (equal (plist-get (+my/telegram-crew-agents--message project name) :id) id)))
             ((or (plist-get answer :ok) (+my/telegram-crew-agents--error answer "not modified"))
              (+my/telegram-crew-agents--put project name (list :id id :text text :footer footer)))
             ((+my/telegram-crew-agents--error answer "not found\\|can't be edited\\|message_id_invalid")
              (+my/telegram-crew-agents--put project name nil)
              (plist-put run :again 'now))))
     (+my/telegram-crew-agents--done agent run))))

(defun +my/telegram-crew-agents--remove (agent)
  "AGENT gone from its crew: its message deleted, forgotten."
  (+my/telegram-crew-agents--forget-run agent)
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (chat (+my/telegram-group project))
         (id (plist-get (+my/telegram-crew-agents--message project name) :id)))
    (when (and chat id)
      (+my/telegram-crew-agents--put project name nil)
      (+my/telegram-bot--enqueue "deleteMessage" (list :chat_id chat :message_id id) #'ignore))))

(defun +my/telegram-crew-agents--closed (agent)
  "AGENT's crew closed: its message saying so, its buttons gone, no longer
edited; the topic closed."
  (+my/telegram-crew-agents--forget-run agent)
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (chat (+my/telegram-group project))
         (id (plist-get (+my/telegram-crew-agents--message project name) :id)))
    (when (and chat id)
      (let ((text (+my/telegram-crew-agents--text agent chat 'closed)))
        (+my/telegram-crew-agents--put project name (list :id id :text text :footer 'closed))
        (+my/telegram-bot--enqueue "editMessageText"
                                   (list :chat_id chat :message_id id :text text :parse_mode "HTML"
                                         :link_preview_options '(:is_disabled t))
                                   #'ignore)))
    (+my/telegram-crew-agents--close project)))

;; WHILE YOU'RE AWAY
(defun +my/telegram-crew-agents--ticking ()
  "Each message looked at again every `+my/telegram-crew-agents--tick'
seconds, if it isn't yet."
  (unless +my/telegram-crew-agents--ticker
    (setq +my/telegram-crew-agents--ticker
          (run-at-time +my/telegram-crew-agents--tick +my/telegram-crew-agents--tick
                       #'+my/telegram-crew-agents--tick))))

(defun +my/telegram-crew-agents--tick ()
  "Each message looked at again (for how long its agent's been in its
state); you back at Emacs, or none: no longer."
  (if (and (+my/telegram-crew-agents--on-p) (+my/telegram-crew-agents--live-p))
      (mapc #'+my/telegram-crew-agents--update (+my/telegram-crew-agents--agents))
    (when (timerp +my/telegram-crew-agents--ticker) (cancel-timer +my/telegram-crew-agents--ticker))
    (setq +my/telegram-crew-agents--ticker nil)))

(defun +my/telegram-crew-agents--forget ()
  "Every message's calls forgotten here, none made again."
  (maphash (lambda (_agent run) (when (timerp (plist-get run :timer)) (cancel-timer (plist-get run :timer))))
           +my/telegram-crew-agents--runs)
  (clrhash +my/telegram-crew-agents--runs)
  (clrhash +my/telegram-crew-agents--waiting)
  (setq +my/telegram-crew-agents--refused nil)
  (when (timerp +my/telegram-crew-agents--ticker) (cancel-timer +my/telegram-crew-agents--ticker))
  (setq +my/telegram-crew-agents--ticker nil))

;; ALL AT ONCE
(defun +my/telegram-crew-agents--catch-up ()
  "Each linked crew's messages brought up to date at once, in its crew's
order: posted where there's none, the same ones edited otherwise."
  (when (+my/telegram-crew-agents--on-p)
    (dolist (agent (+my/telegram-crew-agents--agents))
      (+my/telegram-crew-agents--update agent t))))

;; WHEN IT CHANGES
(defun +my/telegram-crew-agents--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): joined (or
its crew back), the topic made or reopened, its message posted or brought
up to date; a new role or colour, edited; gone, deleted; its crew closed,
said; anything else, its message looked at again."
  (when (+my/telegram-crew-agents--on-p)
    (pcase what
      ('created (+my/telegram-crew-agents--topic (agent-workspace-agent-project agent) #'ignore)
                (+my/telegram-crew-agents--update agent t))
      ((or 'role 'colour) (+my/telegram-crew-agents--update agent t t))
      ('forgotten (+my/telegram-crew-agents--remove agent))
      ('closed (+my/telegram-crew-agents--closed agent))
      ((or 'panels 'canvas 'settings 'favourite 'usage))
      (_ (+my/telegram-crew-agents--update agent)))))

(defun +my/telegram-crew-agents--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'): its
message follows it, edited (its buttons name it)."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((message (+my/telegram-crew-agents--message project was)))
      (+my/telegram-crew-agents--put project was nil)
      (+my/telegram-crew-agents--put project (agent-workspace-agent-name agent) message))
    (+my/telegram-crew-agents--update agent t t)))

(defun +my/telegram-crew-agents--presence-h (old new)
  "You back at Emacs, or away from it (`+my/presence-change-functions'):
each message brought up to date at once (back: saying you're at Emacs)."
  (when (or (eq old 'here) (eq new 'here))
    (+my/telegram-crew-agents--catch-up)))

(defun +my/telegram-crew-agents--linked-h (project chat)
  "PROJECT's crew just linked to group CHAT: its Agents topic (asked
again if refused before), a message for each of its agents."
  (setq +my/telegram-crew-agents--refused (delete chat +my/telegram-crew-agents--refused))
  (when (+my/telegram-crew-agents--on-p)
    (dolist (agent (agent-workspace-agents project))
      (+my/telegram-crew-agents--update agent t))))

(defun +my/telegram-crew-agents--unlinked-h (project _chat)
  "PROJECT's crew no longer linked: its messages' calls forgotten."
  (remhash project +my/telegram-crew-agents--waiting)
  (dolist (agent (hash-table-keys +my/telegram-crew-agents--runs))
    (when (equal (agent-workspace-agent-project agent) project)
      (+my/telegram-crew-agents--forget-run agent))))

(defun +my/telegram-crew-agents--topic-made-h (agent chat _thread)
  "AGENT's topic made in group CHAT (`+my/telegram-crew-topic-made-
functions'): the bot may make topics there now; its Agents topic, if
refused before, asked again."
  (when (member chat +my/telegram-crew-agents--refused)
    (setq +my/telegram-crew-agents--refused (delete chat +my/telegram-crew-agents--refused))
    (when (+my/telegram-crew-agents--on-p)
      (dolist (each (agent-workspace-agents (agent-workspace-agent-project agent)))
        (+my/telegram-crew-agents--update each t)))))

(defun +my/telegram-crew-agents--started-h ()
  "The bot started: each linked crew's messages brought up to date (Emacs
started again: the same ones; an Agents topic refused, asked again)."
  (setq +my/telegram-crew-agents--refused nil)
  (+my/telegram-crew-agents--catch-up))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-agents--change-h)
(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-agents--renamed-h)
(add-hook '+my/presence-change-functions #'+my/telegram-crew-agents--presence-h)
(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-agents--linked-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-agents--unlinked-h)
(add-hook '+my/telegram-crew-topic-made-functions #'+my/telegram-crew-agents--topic-made-h)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-agents--started-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-agents--forget)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; its start gone by, each linked crew's messages brought up to date now,
;; not as each agent next changes.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-agents--catch-up))
