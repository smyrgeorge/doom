;;; $DOOMDIR/config/telegram/crew-agents.el -*- lexical-binding: t; -*-
;; The Agents topic in a crew's group (config/telegram.el, THE AGENTS
;; TOPIC): a listing topic (crew-listing.el: made, kept, edited while
;; you're away, closed with the crew). Loaded from config/telegram.el,
;; after crew-listing.el, crew-cards.el (its text and buttons) and
;; crew-topics.el.
;;
;; In a linked group (config/telegram/groups.el), a topic named Agents, its
;; icon 🤖: made as the group is linked and as an agent joins (none yet). In
;; it, a message per agent of the crew, in the crew's order: its colour,
;; name and role, then its card's text (crew-cards.el: its state and for how
;; long, a raised hand's link to its topic, its issue, branch, file and
;; line, changed files, loop, events waiting; on demand, its thread open,
;; linked: config/telegram/crew-threads.el), and its card's buttons (on
;; demand, Chat or Close chat; Sleep or Wake, Loop on or off, Reset, Stop
;; while it works), which
;; crew-commands.el does as on any card, saying what it did in the press's
;; popup (a question asked first: in the agent's own topic), never in a
;; message here. An agent joining: its message, at the end; renamed or a
;; new role: edited, at Emacs too; leaving the crew:
;; deleted. While you're away, every `+my/telegram-crew-agents--tick'
;; seconds too (for how long).
;;
;; WRITING THERE: a reply to an agent's message goes to that agent; #name,
;; #role or #all, as in General (config/telegram/crew-talk.el).
;;
;; AN AGENT WITHOUT A THREAD (`+my/telegram-crew-thread-open-p'): its turns not
;; yours from Telegram have nowhere to answer you, so its message ends with
;; its last answer (crew-talk.el), in short as an answer in short is
;; (`+my/telegram-crew-talk--brief'): its first paragraph, cut at a
;; sentence's end, why it stopped under it. Its message edited at once
;; (while you're away: an edit never notifies). A turn yours from Telegram
;; answers you where you wrote: not here. Its thread opened (made or
;; reopened), that answer posted there in full, so nothing is lost, and no
;; longer on its message. Kept in Emacs alone: gone when it restarts.

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")

(defconst +my/telegram-crew-agents--tick 300
  "Seconds between two looks at each message while you're away, its agent
unchanged: for how long it's been in its state.")

(defun +my/telegram-crew-agents-about (chat id)
  "What message ID in linked group CHAT is about, if it's an agent's in
its Agents topic: (:agent AGENT), (:gone NAME) for one no longer in the
crew; else nil."
  (when-let* ((id)
              (project (+my/telegram-group-crew chat))
              (name (+my/telegram-crew-listing-key-of 'agents project id)))
    (if-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))))
        (list :agent agent)
      (list :gone name))))

(defvar +my/telegram-crew-agents--answers (make-hash-table :test #'eq)
  "The last answer of each agent without a thread, on its message: AGENT →
\(SAID . NOTE), what it said and why it stopped (each nil if none).")

(defun +my/telegram-crew-agents--answer-text (agent)
  "AGENT's last answer on its message, if it has one (Telegram's HTML):
in short, why it stopped under it; else nil."
  (when-let* ((answer (gethash agent +my/telegram-crew-agents--answers)))
    (concat "💬 " (+my/telegram-bot-html
                  (string-join (delq nil (list (and (car answer) (car (+my/telegram-crew-talk--brief (car answer))))
                                               (cdr answer)))
                               "\n\n")))))

(defun +my/telegram-crew-agents--text (agent chat)
  "AGENT's message (Telegram's HTML): its colour, name and role, its
card's text (in group CHAT: a raised hand links its topic), its thread
opened on demand, linked; its last answer if it has no thread."
  (concat (+my/telegram-crew-board-heading agent) "\n"
          (+my/telegram-crew-cards--body agent chat)
          (if-let* ((line (and (fboundp '+my/telegram-crew-threads-card-line)
                               (+my/telegram-crew-threads-card-line agent chat))))
              (concat "\n" line)
            "")
          (if-let* ((answer (+my/telegram-crew-agents--answer-text agent))) (concat "\n\n" answer) "")))

(defun +my/telegram-crew-agents--member-p (agent)
  "Non-nil if AGENT is still in its crew (not gone, its crew open)."
  (memq agent (agent-workspace-agents (agent-workspace-agent-project agent))))

(+my/telegram-crew-listing-define
 'agents
 :title "Agents"
 :icon "5309832892262654231"            ; 🤖
 :prop :agents
 :on (lambda () +my/telegram-crew-agents)
 :interval (lambda () +my/telegram-crew-agents-interval)
 :tick +my/telegram-crew-agents--tick
 :handles #'agent-workspace-agents
 :key #'agent-workspace-agent-name
 :project #'agent-workspace-agent-project
 :member-p #'+my/telegram-crew-agents--member-p
 :body #'+my/telegram-crew-agents--text
 :keyboard #'+my/telegram-crew-cards--keyboard)

;; WHEN IT CHANGES
(defun +my/telegram-crew-agents--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): joined (or
its crew back), the topic made or reopened, its message posted or brought
up to date; a new role or colour, edited; gone, deleted; its crew closed,
said; anything else, its message looked at again."
  (when (+my/telegram-crew-listing-on-p 'agents)
    (pcase what
      ('created (+my/telegram-crew-listing-topic 'agents (agent-workspace-agent-project agent) #'ignore)
                (+my/telegram-crew-listing-update 'agents agent t))
      ((or 'role 'colour) (+my/telegram-crew-listing-update 'agents agent t t))
      ('forgotten (remhash agent +my/telegram-crew-agents--answers)
                  (+my/telegram-crew-listing-remove 'agents agent))
      ('closed (+my/telegram-crew-listing-closed 'agents agent))
      ((or 'panels 'canvas 'settings 'favourite 'usage))
      (_ (+my/telegram-crew-listing-update 'agents agent)))))

(defun +my/telegram-crew-agents--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'): its
message follows it, edited (its buttons name it)."
  (let ((project (agent-workspace-agent-project agent)))
    (when-let* ((message (+my/telegram-crew-listing-message 'agents project was)))
      (+my/telegram-crew-listing-put 'agents project was nil)
      (+my/telegram-crew-listing-put 'agents project (agent-workspace-agent-name agent) message))
    (+my/telegram-crew-listing-update 'agents agent t t)))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-agents--change-h)
(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-agents--renamed-h)

;; AN AGENT WITHOUT A THREAD
(defun +my/telegram-crew-agents-answer (agent said note)
  "AGENT, without a thread, ended a turn not yours from Telegram: SAID
what it said, NOTE why it stopped (each nil if none), kept as its last
answer; its message brought up to date at once."
  (puthash agent (cons said note) +my/telegram-crew-agents--answers)
  (+my/telegram-crew-listing-update 'agents agent t))

(defun +my/telegram-crew-agents--opened-h (agent chat thread)
  "AGENT's topic THREAD in group CHAT open
\(`+my/telegram-crew-topic-opened-functions'): its last answer, if its
message has one, posted there in full, and no longer on its message."
  (when-let* ((answer (gethash agent +my/telegram-crew-agents--answers)))
    (remhash agent +my/telegram-crew-agents--answers)
    (+my/telegram-bot-send (string-join (delq nil (list (car answer) (cdr answer))) "\n\n")
                           :chat chat :thread thread :about (list :agent agent))
    (+my/telegram-crew-listing-update 'agents agent t)))

(add-hook '+my/telegram-crew-topic-opened-functions #'+my/telegram-crew-agents--opened-h)

;; Loaded into an Emacs that ran this file before crew-listing.el took its
;; calls over (scripts/config-reload.sh, which takes its hooks off): its
;; timers stopped.
(dolist (timer (append timer-list timer-idle-list))
  (when (memq (timer--function timer) '(+my/telegram-crew-agents--tick +my/telegram-crew-agents--flush))
    (cancel-timer timer)))

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; its start gone by, each linked crew's messages brought up to date now,
;; not as each agent next changes.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-listing-catch-up 'agents))
