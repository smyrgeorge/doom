;;; $DOOMDIR/config/telegram/crew-room.el -*- lexical-binding: t; -*-
;; A crew's room in its group's Activity topic (config/telegram.el, THE
;; ACTIVITY TOPIC). Loaded from config/telegram.el, after crew-listing.el
;; (the topic's) and crew-board.el (the agents' colours, its escaping).
;;
;; In a linked group (config/telegram/groups.el), a topic named Activity,
;; its icon 📰: a listing topic without items (crew-listing.el: kept with
;; the link, given its icon, closed with the crew, reopened when it's back,
;; made again when deleted in Telegram), made as the group is linked, as an
;; agent joins (the crew back: reopened) and as the bot starts.
;;
;; While you're away, what the crew's room says of it goes there
;; (agent-workspace's `agent-workspace-room-post-functions'): agents
;; joining, going home, started again, renamed, leaving, stuck; what they
;; did to issues; their messages to each other (ada → ken) and the events
;; given them. A line each: the agent's colour and name, what happened, the
;; issue's id and title when there is one (its :issue, else one of the
;; crew's issues its text names; the title as the crew last fetched it).
;; Not your messages, the agents' answers (in full in their topics), their
;; raised hands (there too) or the room's offers: nothing there asks you
;; anything. A monitor of the crew telling you (agent-workspace's
;; `agent-workspace-monitor-tell-functions': after its last try, or its
;; (:tell-user)) goes there too, instead of a notification
;; (config/notify/agent-workspace.el).
;;
;; A FEED: sent without a notification. The first line at once; more
;; within `+my/telegram-crew-room-batch' seconds together, one message; while
;; the bot's queue is longer than `+my/telegram-crew-backlog', they wait,
;; then go together (your answers and hands first). The crew closing: what
;; waited goes before the topic closes.
;;
;; No Activity topic (`+my/telegram-crew-activity' nil), or Telegram
;; refusing to make it: the lines go to General instead. The topic deleted
;; in Telegram (a line there refused): made again, the line sent there.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
;; The crew's issues as last fetched: agent-workspace's own, used when
;; it's there.
(declare-function agent-workspace--issues-data "agent-workspace-handover")

(defconst +my/telegram-crew-room-kinds
  '(joined home restarted renamed left stuck issue note event event-done)
  "The room's entries (their :kind) that go to its group's Activity topic.")

(defconst +my/telegram-crew-room--max 4000
  "Characters of a message of lines going together, at most (Telegram
takes 4096): more go in another.")

(defvar +my/telegram-crew-room--pending (make-hash-table :test #'equal)
  "Each crew's lines waiting to go: PROJECT → lines, the latest first.")

(defvar +my/telegram-crew-room--timers (make-hash-table :test #'equal)
  "Each crew's window, while one is open: PROJECT → the timer ending it.")

(defvar +my/telegram-crew-room--colours (make-hash-table :test #'equal)
  "Each crew agent's colour as last seen, an emoji: (PROJECT . NAME) →
it, for the lines of an agent no longer in the crew.")

(+my/telegram-crew-listing-define
 'activity
 :title "Activity"
 :icon "5434144690511290129"            ; 📰
 :prop :activity
 :on (lambda () +my/telegram-crew-activity)
 :handles #'ignore)

;; A LINE
(defun +my/telegram-crew-room--note-colour (agent)
  "AGENT's colour, an emoji, noted (its lines once it's gone say it) and
given; nil if it has none of the board's."
  (when-let* ((emoji (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours))))
    (puthash (cons (agent-workspace-agent-project agent) (agent-workspace-agent-name agent)) emoji
             +my/telegram-crew-room--colours)))

(defun +my/telegram-crew-room--colour (project name)
  "The colour of PROJECT's agent NAME, an emoji: its own; one no longer in
the crew, as last seen; never seen, ⚪."
  (or (when-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-agent name project))))
        (+my/telegram-crew-room--note-colour agent))
      (gethash (cons project name) +my/telegram-crew-room--colours "⚪")))

(defun +my/telegram-crew-room--words (text)
  "TEXT's words, a sentence's punctuation off."
  (mapcar (lambda (word) (string-trim-right word "[.]+"))
          (split-string text "[][ \t\n,;:()\"'!?]+" t)))

(defun +my/telegram-crew-room--issue (project entry words)
  "The issue the room's ENTRY (PROJECT's) is about: (ID . TITLE), TITLE
nil when the crew hasn't fetched it; its :issue, else the first of the
crew's issues its WORDS name; nil if none."
  (let* ((issues (and (fboundp 'agent-workspace--issues-data)
                      (plist-get (ignore-errors (agent-workspace--issues-data project)) :issues)))
         (find (lambda (id) (seq-find (lambda (issue) (equal (plist-get issue :id) id)) issues)))
         (id (or (plist-get entry :issue) (seq-find find words))))
    (when (and (stringp id) (not (string-empty-p id)))
      (let ((title (plist-get (funcall find id) :title)))
        (cons id (and title (not (string-empty-p title)) title))))))

(defun +my/telegram-crew-room--line (project entry)
  "The room's ENTRY (PROJECT's) as a line in the Activity topic
\(Telegram's HTML): the agent's colour and name (and who it went to),
what happened, the issue's id and title when there is one."
  (let* ((agent (plist-get entry :agent))
         (to (plist-get entry :to))
         (text (string-trim (or (plist-get entry :text) "")))
         (text (or (car (split-string text "\n" t "[ \t]+")) ""))
         (text (if (> (length text) 300) (concat (substring text 0 299) "…") text))
         (words (+my/telegram-crew-room--words text))
         (issue (+my/telegram-crew-room--issue project entry words))
         (mark (if (eq (plist-get entry :kind) 'stuck) "⚠ " ""))
         (name (lambda (name) (format "<b>%s</b>" (+my/telegram-crew-board--escape name))))
         (who (and agent (concat (+my/telegram-crew-room--colour project agent) " " (funcall name agent)))))
    (concat
     (cond ((and agent to) (format "%s → %s: %s%s" who (funcall name to) mark (+my/telegram-crew-board--escape text)))
           ;; "eve (tester) joined": its name where it is.
           ((and agent (string-match-p (concat "\\`" (regexp-quote agent) "\\([^[:alnum:]_-]\\|\\'\\)") text))
            (concat who (+my/telegram-crew-board--escape (substring text (length agent)))))
           (agent (format "%s: %s%s" who mark (+my/telegram-crew-board--escape text)))
           (t (concat "• " (+my/telegram-crew-board--escape text))))
     (pcase issue
       ('nil "")
       ;; "claimed proj-7": its title after it.
       ((guard (member (car issue) words))
        (if (cdr issue) (concat " · " (+my/telegram-crew-board--escape (+my/telegram-crew-board--cut (cdr issue) 60))) ""))
       (_ (format " · 📋 %s%s" (+my/telegram-crew-board--escape (car issue))
                  (if (cdr issue)
                      (concat " " (+my/telegram-crew-board--escape (+my/telegram-crew-board--cut (cdr issue) 60)))
                    "")))))))

;; WHEN AND WHERE
(defun +my/telegram-crew-room--live-p (project)
  "Non-nil if PROJECT's room goes to its group now: you away, the bot set
up, the crew open in Emacs and linked."
  (and (fboundp '+my/presence) (eq (+my/presence) 'away)
       (+my/telegram-bot-paired-p)
       (+my/telegram-group project)
       (featurep 'agent-workspace-core) (member project (agent-workspace-crews))))

(defun +my/telegram-crew-room--send (project text &optional again)
  "TEXT (Telegram's HTML) to PROJECT's group's Activity topic, without a
notification; General if it has none (off, or Telegram refused it). The
topic deleted in Telegram: made again, TEXT sent there; AGAIN (it was):
to General."
  (let ((send
         (lambda (chat thread)
           (when chat
             (+my/telegram-bot--enqueue
              "sendMessage"
              (append (list :chat_id chat :text text :parse_mode "HTML" :disable_notification t
                            :link_preview_options '(:is_disabled t))
                      (and thread (list :message_thread_id thread)))
              (lambda (answer)
                (when (and thread (+my/telegram-bot--thread-refused-p answer))
                  (if again
                      (+my/telegram-crew-room--send-general project text)
                    (+my/telegram-crew-listing--topic-gone 'activity project thread)
                    (+my/telegram-crew-room--send project text t)))))))))
    (if (+my/telegram-crew-listing-on-p 'activity)
        (+my/telegram-crew-listing-topic 'activity project send)
      (funcall send (+my/telegram-group project) nil))))

(defun +my/telegram-crew-room--send-general (project text)
  "TEXT (Telegram's HTML) to PROJECT's group's General, without a
notification."
  (when-let* ((chat (+my/telegram-group project)))
    (+my/telegram-bot--enqueue "sendMessage"
                               (list :chat_id chat :text text :parse_mode "HTML" :disable_notification t
                                     :link_preview_options '(:is_disabled t))
                               #'ignore)))

(defun +my/telegram-crew-room--messages (lines)
  "LINES going together as messages: a line each, as many as a message
holds."
  (let (messages)
    (dolist (line lines)
      (if (and messages (<= (+ (length (car messages)) 1 (length line)) +my/telegram-crew-room--max))
          (setcar messages (concat (car messages) "\n" line))
        (push line messages)))
    (nreverse messages)))

(defun +my/telegram-crew-room--add (project line)
  "LINE to PROJECT's Activity topic: at once if no window is open (one
opens), else with its window's others."
  (push line (gethash project +my/telegram-crew-room--pending))
  (unless (gethash project +my/telegram-crew-room--timers)
    (+my/telegram-crew-room--flush project)))

(defun +my/telegram-crew-room--send-pending (project)
  "What waits for PROJECT's Activity topic sent now, together, forgotten."
  (let ((pending (reverse (gethash project +my/telegram-crew-room--pending))))
    (remhash project +my/telegram-crew-room--pending)
    (dolist (text (+my/telegram-crew-room--messages pending))
      (+my/telegram-crew-room--send project text))))

(defun +my/telegram-crew-room--flush (project)
  "What waits for PROJECT's Activity topic sent, together, a new window
opening; the bot's queue long, a second later. Nothing waited: the window
closes. You back, or the crew no longer linked: what waited dropped."
  (remhash project +my/telegram-crew-room--timers)
  (cond ((null (gethash project +my/telegram-crew-room--pending)))
        ((not (+my/telegram-crew-room--live-p project))
         (remhash project +my/telegram-crew-room--pending))
        ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
         (puthash project (run-at-time 1 nil #'+my/telegram-crew-room--flush project)
                  +my/telegram-crew-room--timers))
        (t (+my/telegram-crew-room--send-pending project)
           (puthash project
                    (run-at-time +my/telegram-crew-room-batch nil #'+my/telegram-crew-room--flush project)
                    +my/telegram-crew-room--timers))))

;; WHAT GOES THERE
(defun +my/telegram-crew-room--post-h (project entry)
  "ENTRY just posted in PROJECT's room (`agent-workspace-room-post-
functions'): to its group's Activity topic, at once or with its window's
others, if it's one that goes (see above)."
  (when (and (memq (plist-get entry :kind) +my/telegram-crew-room-kinds)
             (+my/telegram-crew-room--live-p project))
    (+my/telegram-crew-room--add project (+my/telegram-crew-room--line project entry))))

(add-hook 'agent-workspace-room-post-functions #'+my/telegram-crew-room--post-h)

(defun +my/telegram-crew-room--monitor-tell (project text _monitor)
  "A monitor of PROJECT's crew tells you TEXT (`agent-workspace-monitor-
tell-functions'): to its group's Activity topic while you're away, then
non-nil \(told: no notification). Not away, or not linked: nil."
  (when (+my/telegram-crew-room--live-p project)
    (+my/telegram-crew-room--add project (concat "⏲ " (+my/telegram-crew-board--escape (string-trim text))))
    t))

;; Before the notification's (config/notify/agent-workspace.el).
(add-hook 'agent-workspace-monitor-tell-functions #'+my/telegram-crew-room--monitor-tell -50)

;; THE TOPIC
(defun +my/telegram-crew-room--topic (project)
  "PROJECT's Activity topic made, or reopened, if it has one (on, the bot
set up, the crew linked)."
  (when (+my/telegram-crew-listing-on-p 'activity)
    (+my/telegram-crew-listing-topic 'activity project #'ignore)))

(defun +my/telegram-crew-room--linked-h (project _chat)
  "PROJECT's crew just linked to a group: its Activity topic made."
  (+my/telegram-crew-room--topic project))

(defun +my/telegram-crew-room--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its colour
noted, for its lines once it's gone; joined (or its crew back), its
crew's Activity topic made or reopened."
  (+my/telegram-crew-room--note-colour agent)
  (when (eq what 'created)
    (+my/telegram-crew-room--topic (agent-workspace-agent-project agent))))

(defun +my/telegram-crew-room--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'): what
waited for its Activity topic sent (you still away), then the topic
closed. An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Activity topic: %S"
    (when-let* ((timer (gethash project +my/telegram-crew-room--timers)))
      (cancel-timer timer)
      (remhash project +my/telegram-crew-room--timers))
    (if (+my/telegram-crew-room--live-p project)
        (+my/telegram-crew-room--send-pending project)
      (remhash project +my/telegram-crew-room--pending))
    (when (+my/telegram-crew-listing-on-p 'activity)
      (+my/telegram-crew-listing--close 'activity project))))

(defun +my/telegram-crew-room--started-h ()
  "The bot started: each linked crew's Activity topic made, or reopened."
  (when (+my/telegram-crew-listing-on-p 'activity)
    (mapc #'+my/telegram-crew-room--topic (agent-workspace-crews))))

(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-room--linked-h)
(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-room--change-h)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-room--closing-h)
;; After crew-listing.el's: a topic refused before asked again.
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-room--started-h 90)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew's Activity topic made now, not as an agent next joins.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-room--started-h))
