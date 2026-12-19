;;; $DOOMDIR/config/telegram/crew-topics.el -*- lexical-binding: t; -*-
;; A topic per crew agent in its crew's group (config/telegram.el, A CREW'S
;; GROUP). Loaded from config/telegram.el.
;;
;; In a linked group (config/telegram/groups.el), each agent of the crew a
;; topic of its own, named by its name and role ("ada · builder"), its icon
;; the nearest of Telegram's six colours to the agent's: made when the
;; group is linked (each agent there) and when an agent joins; renamed with
;; it (a new name, a new role); closed when it leaves the crew or the crew
;; closes, reopened when it's back (a crew started again from its
;; crew.json: its agents by their names). Kept with the link, by the
;; agent's name: the same topic the next time Emacs starts. A topic deleted
;; in Telegram (a message there refused: sent to General instead): made
;; again with the next one. Telegram refusing to make one (the bot no
;; longer an admin, the group's topics off): said once, there and in Emacs.
;;
;; ON DEMAND (`+my/telegram-crew-threads-of': its crew.json's setting, else
;; `+my/telegram-crew-threads'): a topic of its own only for a lead
;; (agent-workspace's role that leads), as above. Any other agent's is its
;; thread, made when you open it (config/telegram/crew-threads.el: Chat on
;; its card), kept marked :chat, closed and reopened with its crew, deleted
;; when you close it or it leaves the crew. Laid out again
;; (`+my/telegram-crew-topics-lay-out') as an agent joins (its crew back)
;; and as its crew's mode changes (crew-threads.el): on demand, a topic not
;; marked (made per agent) deleted, but one where something waits for you
;; (a raised hand, a question, a turn of yours from Telegram), marked, its
;; thread until you close it; per agent, each one's made or reopened, the
;; marks gone.
;;
;; `+my/telegram-crew-topic' gives an agent's (made or reopened first);
;; `+my/telegram-crew-topic-agent' the agent a topic is;
;; `+my/telegram-crew-thread-open-p' whether an agent has its thread open
;; (else what it asks goes to the Requests topic: crew-requests.el; its
;; answers, on its message in the Agents topic: crew-agents.el).

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-role "agent-workspace-core")
(declare-function agent-workspace-crew-setting "agent-workspace-saved")

(defconst +my/telegram-crew-topics--colors
  '(("blue" . 7322096) ("cyan" . 7322096) ("magenta" . 13338331) ("black" . 13338331)
    ("green" . 9367192) ("yellow" . 16766590) ("white" . 16749490) ("red" . 16478047))
  "An agent's colour (agent-workspace's) to the nearest of the six a topic's
icon may have.")

(defvar +my/telegram-crew-topics--waiting (make-hash-table :test #'equal)
  "Agents whose topic is being made or reopened: (PROJECT . NAME) → the
functions waiting for it.")

(defvar +my/telegram-crew-topics--refused nil
  "The groups where Telegram refused to make a topic, said once each.")

(defvar +my/telegram-crew-topic-made-functions nil
  "Functions called with (AGENT CHAT THREAD) once AGENT's topic THREAD is
made in group CHAT.")

(defvar +my/telegram-crew-topic-opened-functions nil
  "Functions called with (AGENT CHAT THREAD) once AGENT's topic THREAD in
group CHAT is open to talk in: made (after
`+my/telegram-crew-topic-made-functions'), or reopened.")

(defun +my/telegram-crew-topics--title (agent)
  "AGENT's topic's name: its name and role."
  (format "%s · %s" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)))

(defun +my/telegram-crew-topics--get (project name)
  "The topic of PROJECT's agent NAME: (:thread ID :closed BOOL), or nil."
  (cdr (assoc name (+my/telegram-group-topics project))))

(defun +my/telegram-crew-topics--put (project name topic)
  "The topic of PROJECT's agent NAME now TOPIC (nil: none), kept."
  (let ((topics (assoc-delete-all name (copy-sequence (+my/telegram-group-topics project)))))
    (+my/telegram-group-set-topics project (if topic (cons (cons name topic) topics) topics))))

(defun +my/telegram-crew-topics--set (project name &rest props)
  "The topic of PROJECT's agent NAME, if it has one, with PROPS (:closed
t...), the rest as it was: kept."
  (when-let* ((topic (copy-sequence (+my/telegram-crew-topics--get project name))))
    (cl-loop for (prop value) on props by #'cddr
             do (setq topic (plist-put topic prop value)))
    (+my/telegram-crew-topics--put project name topic)))

;; AN AGENT'S TOPIC
(defun +my/telegram-crew-topic (agent then)
  "AGENT's topic in its crew's group, to THEN as (CHAT THREAD): its own,
made first if it has none, reopened if closed; THREAD nil when Telegram
refused (its group's General then). Its crew not linked: nothing."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (key (cons project name))
         (chat (+my/telegram-group project))
         (topic (and chat (+my/telegram-crew-topics--get project name))))
    (cond ((not chat))
          ((and topic (not (plist-get topic :closed)))
           (funcall then chat (plist-get topic :thread)))
          ((gethash key +my/telegram-crew-topics--waiting)
           (push then (gethash key +my/telegram-crew-topics--waiting)))
          (t (puthash key (list then) +my/telegram-crew-topics--waiting)
             (if topic
                 (+my/telegram-crew-topics--reopen agent chat (plist-get topic :thread))
               (+my/telegram-crew-topics--make agent chat))))))

(defun +my/telegram-crew-topics--ready (agent chat thread)
  "AGENT's topic THREAD in CHAT ready (nil: refused): open as AGENT's (not
refused, its group not linked again meanwhile),
`+my/telegram-crew-topic-opened-functions' first (what they send before
what was waiting; one failing, said, the rest go on); then those waiting
told."
  (let* ((project (agent-workspace-agent-project agent))
         (key (cons project (agent-workspace-agent-name agent)))
         (waiting (reverse (gethash key +my/telegram-crew-topics--waiting)))
         (topic (+my/telegram-crew-topics--get project (agent-workspace-agent-name agent))))
    (remhash key +my/telegram-crew-topics--waiting)
    (when (and thread (equal (+my/telegram-group project) chat)
               (eql (plist-get topic :thread) thread) (not (plist-get topic :closed)))
      (with-demoted-errors "Telegram: an agent's topic opened: %S"
        (run-hook-with-args '+my/telegram-crew-topic-opened-functions agent chat thread)))
    (dolist (then waiting)
      (funcall then chat thread))))

(defun +my/telegram-crew-topics--make (agent chat)
  "AGENT's topic made in group CHAT, kept; refused, said once."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent))
        (color (alist-get (agent-workspace-agent-colour agent) +my/telegram-crew-topics--colors nil nil #'equal)))
    (+my/telegram-bot--enqueue
     "createForumTopic"
     (append (list :chat_id chat :name (+my/telegram-crew-topics--title agent))
             (and color (list :icon_color color)))
     (lambda (answer)
       (let ((thread (plist-get (plist-get answer :result) :message_thread_id)))
         (cond ((and thread (equal (+my/telegram-group project) chat))
                (setq +my/telegram-crew-topics--refused (delete chat +my/telegram-crew-topics--refused))
                ;; Not its own: its thread, opened on demand.
                (+my/telegram-crew-topics--put project name (append (list :thread thread)
                                                                    (unless (+my/telegram-crew-own-topic-p agent)
                                                                      (list :chat t))))
                (run-hook-with-args '+my/telegram-crew-topic-made-functions agent chat thread))
               (thread)
               (t (+my/telegram-crew-topics--refuse agent chat (or (plist-get answer :description) "no answer"))))
         (+my/telegram-crew-topics--ready agent chat thread))))))

(defun +my/telegram-crew-topics--refuse (agent chat why)
  "Telegram refused to make AGENT's topic in CHAT (WHY): said once there,
in its General, and in Emacs."
  (unless (member chat +my/telegram-crew-topics--refused)
    (push chat +my/telegram-crew-topics--refused)
    (message "Telegram: no topic for %s in its crew's group (%s)" (agent-workspace-agent-name agent) why)
    (+my/telegram-bot-send (format "I can't make a topic for %s here (%s): make me an admin with Manage Topics, its topics on. Until then, its messages come here."
                                   (agent-workspace-agent-name agent) why)
                           :chat chat)))

(defun +my/telegram-crew-topics--reopen (agent chat thread)
  "AGENT's closed topic THREAD in CHAT reopened; gone (deleted in
Telegram), a new one made."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent)))
    (+my/telegram-bot--enqueue
     "reopenForumTopic" (list :chat_id chat :message_thread_id thread)
     (lambda (answer)
       (if (or (plist-get answer :ok)
               (string-match-p "TOPIC_NOT_MODIFIED" (or (plist-get answer :description) "")))
           (progn (+my/telegram-crew-topics--set project name :closed nil)
                  (+my/telegram-crew-topics--ready agent chat thread))
         (+my/telegram-crew-topics--put project name nil)
         (+my/telegram-crew-topics--make agent chat))))))

(defun +my/telegram-crew-topics--close (project name)
  "The topic of PROJECT's agent NAME closed (its messages kept), if it's
open."
  (when-let* ((chat (+my/telegram-group project))
              (topic (+my/telegram-crew-topics--get project name))
              ((not (plist-get topic :closed))))
    (+my/telegram-crew-topics--set project name :closed t)
    (+my/telegram-bot--enqueue "closeForumTopic"
                               (list :chat_id chat :message_thread_id (plist-get topic :thread))
                               #'ignore)))

(defun +my/telegram-crew-topics--rename (agent)
  "AGENT's topic renamed after its name and role, if it has one."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((chat (+my/telegram-group project))
                (topic (+my/telegram-crew-topics--get project (agent-workspace-agent-name agent))))
      (+my/telegram-bot--enqueue "editForumTopic"
                                 (list :chat_id chat :message_thread_id (plist-get topic :thread)
                                       :name (+my/telegram-crew-topics--title agent))
                                 #'ignore))))

(defun +my/telegram-crew-topics--delete (project name)
  "The topic of PROJECT's agent NAME deleted in its group (its messages
with it), forgotten, if it has one."
  (when-let* ((chat (+my/telegram-group project))
              (topic (+my/telegram-crew-topics--get project name)))
    (+my/telegram-crew-topics--put project name nil)
    (+my/telegram-bot--enqueue "deleteForumTopic"
                               (list :chat_id chat :message_thread_id (plist-get topic :thread))
                               #'ignore)))

;; PER AGENT OR ON DEMAND
(defun +my/telegram-crew-threads-of (project)
  "How PROJECT's crew's agents get a topic in its group: `per-agent' or
`on-demand', as its crew.json says (\"settings\": {\"telegram\":
{\"threads\": ...}}), else `+my/telegram-crew-threads'."
  (let* ((said (and project (fboundp 'agent-workspace-crew-setting)
                    (ignore-errors (agent-workspace-crew-setting project 'telegram 'threads))))
         (mode (if (stringp said) (intern said) said)))
    (cond ((memq mode '(per-agent on-demand)) mode)
          ((eq +my/telegram-crew-threads 'on-demand) 'on-demand)
          (t 'per-agent))))

(defun +my/telegram-crew-lead-p (agent)
  "Non-nil if AGENT's role leads its crew (agent-workspace's roles: leads)."
  (and (fboundp 'agent-workspace-role)
       (plist-get (ignore-errors (agent-workspace-role agent)) :leads)
       t))

(defun +my/telegram-crew-own-topic-p (agent)
  "Non-nil if AGENT has a topic of its own, always: its crew's agents
each one (per agent), or it's a lead."
  (or (eq (+my/telegram-crew-threads-of (agent-workspace-agent-project agent)) 'per-agent)
      (+my/telegram-crew-lead-p agent)))

(defun +my/telegram-crew-topics--waiting-p (agent)
  "Non-nil if something in AGENT's topic waits for you: a message with
buttons not pressed or a text not given (a raised hand, a question), or
its turn now yours from Telegram."
  (when-let* ((project (agent-workspace-agent-project agent))
              (chat (+my/telegram-group project))
              (topic (+my/telegram-crew-topics--get project (agent-workspace-agent-name agent))))
    (or (+my/telegram-bot-topic-waiting chat (plist-get topic :thread))
        (and (fboundp '+my/telegram-crew-from-telegram-p) (+my/telegram-crew-from-telegram-p agent)))))

(defun +my/telegram-crew-topics-lay-out (agent)
  "AGENT's topic as its crew's mode says (see ON DEMAND above), its crew
linked: its own made or reopened, a thread's mark gone; on demand, a
topic not its thread deleted, unless something there waits for you
\(then its thread, marked)."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (topic (+my/telegram-crew-topics--get project name)))
    (cond ((not (+my/telegram-group project)))
          ((+my/telegram-crew-own-topic-p agent)
           (when (plist-get topic :chat)
             (+my/telegram-crew-topics--set project name :chat nil))
           (+my/telegram-crew-topic agent #'ignore))
          ((not topic))
          ((plist-get topic :chat) (+my/telegram-crew-topic agent #'ignore))
          ((+my/telegram-crew-topics--waiting-p agent)
           (+my/telegram-crew-topics--set project name :chat t)
           (+my/telegram-crew-topic agent #'ignore))
          (t (+my/telegram-crew-topics--delete project name)))))

(defun +my/telegram-crew-thread-open-p (agent)
  "Non-nil if AGENT has a thread open in its crew's group: what it asks
you goes there, else to the crew's Requests topic (config/telegram/crew-
requests.el); its answers go there, else on its message in the Agents
topic (config/telegram/crew-agents.el). A topic of its own
\(`+my/telegram-crew-own-topic-p'), made or reopened as it's needed
\(`+my/telegram-crew-topic'); on demand, the one you opened (closed with
its crew too), until you close it (config/telegram/crew-threads.el)."
  (or (+my/telegram-crew-own-topic-p agent)
      (and (+my/telegram-crew-topics--get (agent-workspace-agent-project agent) (agent-workspace-agent-name agent))
           t)))

(defun +my/telegram-crew-topic-agent (chat thread)
  "The agent whose topic THREAD is in group CHAT: its crew's agent, or its
name (a string) when it's no longer in the crew (or its crew isn't open);
nil if THREAD is no agent's."
  (when-let* ((project (+my/telegram-group-crew chat))
              (name (car (seq-find (lambda (topic) (equal (plist-get (cdr topic) :thread) thread))
                                   (+my/telegram-group-topics project)))))
    (or (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))
        name)))

;; THE CREW CHANGING
(defun +my/telegram-crew-topics--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): joined (its
crew back too), its topic laid out (`+my/telegram-crew-topics-lay-out':
made or reopened; on demand, only a lead's, or its thread); a new role,
renamed (made, a lead's now; on demand, a lead's no longer, its thread
until you close it); its crew closed, closed; gone, closed (on demand,
its thread deleted)."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent)))
    (pcase what
      ('created (+my/telegram-crew-topics-lay-out agent))
      ('role (cond ((not (+my/telegram-crew-topics--get project name))
                    (when (+my/telegram-crew-own-topic-p agent)
                      (+my/telegram-crew-topic agent #'ignore)))
                   (t (+my/telegram-crew-topics--rename agent)
                      ;; A lead no longer, on demand: its topic its thread.
                      (unless (+my/telegram-crew-own-topic-p agent)
                        (+my/telegram-crew-topics--set project name :chat t)))))
      ('forgotten (if (+my/telegram-crew-own-topic-p agent)
                      (+my/telegram-crew-topics--close project name)
                    (+my/telegram-crew-topics--delete project name)))
      ('closed (+my/telegram-crew-topics--close project name)))))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-topics--change-h)

(defun +my/telegram-crew-topics--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'): its
topic follows it, renamed."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((topic (+my/telegram-crew-topics--get project was)))
      (+my/telegram-crew-topics--put project was nil)
      (+my/telegram-crew-topics--put project (agent-workspace-agent-name agent) topic)
      (+my/telegram-crew-topics--rename agent))))

(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-topics--renamed-h)

(defun +my/telegram-crew-topics--linked-h (project _chat)
  "PROJECT's crew just linked to a group: a topic for each of its agents
\(on demand, each lead)."
  (dolist (agent (and (featurep 'agent-workspace-core) (agent-workspace-agents project)))
    (+my/telegram-crew-topics-lay-out agent)))

(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-topics--linked-h)

(defun +my/telegram-crew-topics--failed-h (chat thread why)
  "Telegram refused a message to topic THREAD of group CHAT (WHY;
`+my/telegram-bot-group-thread-failed-functions'): an agent's topic
deleted there, forgotten, a new one made with its next message."
  (when-let* ((project (+my/telegram-group-crew chat))
              (name (car (seq-find (lambda (topic) (equal (plist-get (cdr topic) :thread) thread))
                                   (+my/telegram-group-topics project)))))
    (+my/telegram-crew-topics--put project name nil)
    (message "Telegram: %s's topic is gone (%s): a new one with its next message" name why)))

(add-hook '+my/telegram-bot-group-thread-failed-functions #'+my/telegram-crew-topics--failed-h)
