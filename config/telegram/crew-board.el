;;; $DOOMDIR/config/telegram/crew-board.el -*- lexical-binding: t; -*-
;; A linked crew's board (config/telegram.el, THE CREW'S BOARD).
;; Loaded from config/telegram.el.
;;
;; What /status in the group's General sends, as a new message: the
;; crew's board, the crew as it is now (in an agent's topic, its card:
;; config/telegram/crew-cards.el, crew-commands.el; in your chat with the
;; bot, each linked crew's: config/telegram/commands.el). Never pinned nor
;; edited after: each /status a message of its own. Its top line: the
;; crew's name, when it was made. Then each agent: its colour, name and
;; role; its state and for how long; its issue; where it is in its turn
;; (the minimap's, a file and line: `agent-workspace-activity-where'); its
;; changed files; its loop on or off. A raised hand: ✋, what it asks, a
;; link to its topic (its request, in the Requests topic: crew-requests.el).
;; Stuck: ⛔ and why. Under them, the ready issues for the crew's roles.
;; Telegram's HTML: plain lines and emoji. Each issue with its full title;
;; too long for a message, the titles cut; too long still, each agent's
;; name and state only.
;;
;; Its lines' helpers (an agent's state and for how long, where it is,
;; HTML escaped, cut) are the card's and the live message's too
;; (crew-cards.el, crew-live.el); an agent's heading, its message's in the
;; Agents topic (crew-agents.el).

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-since "agent-workspace-core")
(declare-function agent-workspace-agent-error "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
(declare-function agent-workspace-agent-issue-title "agent-workspace-core")
(declare-function agent-workspace-agent-loop "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-activity "agent-workspace-activity")
(declare-function agent-workspace-activity-where "agent-workspace-activity")
(declare-function agent-workspace-issues-ready "agent-workspace-issues")
(declare-function agent-workspace--ordered "agent-workspace-app")

(defvar +my/telegram-crew-board--since (make-hash-table :test #'eq :weakness 'key)
  "Each agent's state and since when, as seen here: AGENT → (STATE . TIME).")

(defconst +my/telegram-crew-board--most-ready 8
  "The ready issues a board lists at most (the rest counted).")

(defconst +my/telegram-crew-board--colours
  '(("blue" . "🔵") ("cyan" . "🔷") ("magenta" . "🟣") ("green" . "🟢")
    ("yellow" . "🟡") ("red" . "🔴") ("white" . "⚪") ("black" . "⚫"))
  "An agent's colour (agent-workspace's) as an emoji, its icon.")

(defconst +my/telegram-crew-board--states
  '((waking "🌅" "waking up") (desk "🪑" "at the desk") (working "⚙️" "working")
    (hand "✋" "asks you something") (done "✅" "done") (waiting "⏳" "waiting on its background work")
    (nap "💤" "napping")
    (stuck "⛔" "stuck") (asleep "🌙" "asleep") (home "🏠" "gone home"))
  "An agent's state: its emoji, and its words when agent-workspace has
none.")

;; ITS TEXT
(defun +my/telegram-crew-board--escape (text)
  (+my/telegram-bot--escape (substring-no-properties (or text ""))))

(defun +my/telegram-crew-board--cut (text width)
  "TEXT on one line, WIDTH columns at most (…); WIDTH nil, the whole line."
  (let ((line (car (split-string (string-trim (or text "")) "\n"))))
    (if width (truncate-string-to-width line width nil nil "…") line)))

(defun +my/telegram-crew-board--cut-left (text width)
  "TEXT, WIDTH columns at most, its start cut (…): a path's end kept."
  (if (<= (string-width text) width)
      text
    (concat "…" (substring text (- (length text) (1- width))))))

(defun +my/telegram-crew-board--place (where)
  "WHERE, an agent's (FILE . LINE) (`agent-workspace-activity-where'), as
a line says it: 📍, its file and line, its path's start cut (HTML)."
  (format "📍 %s" (+my/telegram-crew-board--escape
                   (+my/telegram-crew-board--cut-left
                    (if (cdr where) (format "%s:%s" (car where) (cdr where)) (car where))
                    44))))

(defun +my/telegram-crew-board--duration (seconds)
  "SECONDS as a board says them: just now, 12m, 1h 5m, 2d 3h (not to the
second: a live message would change each time)."
  (let ((m (floor seconds 60)))
    (cond ((< m 1) "just now")
          ((< m 60) (format "%dm" m))
          ((< m (* 24 60)) (format "%dh %dm" (/ m 60) (% m 60)))
          (t (format "%dd %dh" (/ m (* 24 60)) (/ (% m (* 24 60)) 60))))))

(defun +my/telegram-crew-board--since (agent)
  "Since when AGENT is in its state: its turn's start while it works, else
when it was seen to change to it (first seen: now)."
  (let ((state (agent-workspace-agent-state agent))
        (seen (gethash agent +my/telegram-crew-board--since)))
    (or (and (eq state 'working) (agent-workspace-agent-since agent))
        (and (eq (car seen) state) (cdr seen))
        (cdr (puthash agent (cons state (float-time)) +my/telegram-crew-board--since)))))

(defun +my/telegram-crew-board--topic-link (chat thread &optional message)
  "A link to topic THREAD of group CHAT (a supergroup's id, -100...), to
its MESSAGE (an id) if given; or nil."
  (let ((id (format "%s" chat)))
    (when (and thread (string-prefix-p "-100" id))
      (format "https://t.me/c/%s/%s%s" (substring id 4) thread (if message (format "/%s" message) "")))))

(defun +my/telegram-crew-board--hand-link (agent chat)
  "Where AGENT's raised hand is in its group CHAT, a link: (WORDS . URL),
its request in the Requests topic (config/telegram/crew-requests.el),
else its topic; nil for neither."
  (if-let* ((request (+my/telegram--hand-request agent))
            (url (+my/telegram-crew-board--topic-link chat (car request) (cdr request))))
      (cons "its request" url)
    (when-let* ((url (+my/telegram-crew-board--topic-link
                      chat (plist-get (cdr (assoc (agent-workspace-agent-name agent)
                                                  (+my/telegram-group-topics (agent-workspace-agent-project agent))))
                                      :thread))))
      (cons "its topic" url))))

(defun +my/telegram-crew-board--state-line (agent chat)
  "AGENT's state, for how long, and what it asks or why it's stuck (in
CHAT, its group: a raised hand's topic, or its request, linked)."
  (let* ((state (agent-workspace-agent-state agent))
         (look (alist-get state +my/telegram-crew-board--states))
         (said (ignore-errors (agent-workspace-state-text agent)))
         (said (and (stringp said) (not (string-empty-p said)) said))
         (words (pcase state
                  ('stuck (if-let* ((error (agent-workspace-agent-error agent)))
                              (concat "stuck: " (+my/telegram-crew-board--cut error 120))
                            "stuck"))
                  ((or 'hand 'nap 'waiting) (and said (+my/telegram-crew-board--cut said 120)))
                  ;; The others in the board's words: working too, its
                  ;; issue on a line of its own (not "working on ISSUE").
                  (_ nil)))
         (time (+my/telegram-crew-board--duration (- (float-time) (+my/telegram-crew-board--since agent))))
         (link (and (eq state 'hand) (+my/telegram-crew-board--hand-link agent chat))))
    (concat (or (car look) "•") " "
            (+my/telegram-crew-board--escape (or words (cadr look) (symbol-name state)))
            " · " time
            (if link (format " · <a href=\"%s\">%s</a>" (cdr link) (car link)) ""))))

(defun +my/telegram-crew-board-heading (agent)
  "AGENT's top line on its crew's board (and its message in the Agents
topic, config/telegram/crew-agents.el): its colour, name and role (HTML)."
  (format "%s <b>%s</b> · %s"
          (or (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours)) "⚪")
          (+my/telegram-crew-board--escape (agent-workspace-agent-name agent))
          (+my/telegram-crew-board--escape (agent-workspace-agent-role agent))))

(defun +my/telegram-crew-board--agent (agent chat &optional level)
  "AGENT on its crew's board in CHAT (its group): its lines. LEVEL (the
board's, `+my/telegram-crew-board-text'): nil, its issue's full title;
`cut', its title cut; `brief', its name and state only."
  (let* ((brief (eq level 'brief))
         (issue (agent-workspace-agent-issue agent))
         (title (agent-workspace-agent-issue-title agent))
         (activity (and (fboundp 'agent-workspace-activity) (agent-workspace-activity agent)))
         (where (and (eq (agent-workspace-agent-state agent) 'working)
                     (fboundp 'agent-workspace-activity-where)
                     (agent-workspace-activity-where agent)))
         (changed (length (plist-get activity :changed))))
    (string-join
     (delq nil
           (list (+my/telegram-crew-board-heading agent)
                 (+my/telegram-crew-board--state-line agent chat)
                 (and issue (not brief)
                      (format "📋 %s%s" (+my/telegram-crew-board--escape issue)
                              (if title
                                  (concat " " (+my/telegram-crew-board--escape
                                               (+my/telegram-crew-board--cut title (and level 48))))
                                "")))
                 (and where (not brief) (+my/telegram-crew-board--place where))
                 (and (not brief)
                      (concat (if (> changed 0) (format "📝 %d file%s changed · " changed (if (= changed 1) "" "s")) "")
                              (if (agent-workspace-agent-loop agent) "🔁 loop on" "loop off")))))
     "\n")))

(defun +my/telegram-crew-board--ready (project agents &optional cut)
  "The ready issues for the roles of AGENTS (PROJECT's crew), as its room's
offers know them: their lines (CUT: their titles cut), or nil when none
were fetched."
  (let ((ready (if (fboundp 'agent-workspace-issues-ready) (agent-workspace-issues-ready project) 'none)))
    (unless (eq ready 'none)
      (let* ((roles (mapcar #'agent-workspace-agent-role agents))
             ;; One given to an agent meanwhile (until fetched again)
             ;; isn't offered any more.
             (issues (seq-filter (lambda (issue) (and (member (plist-get issue :role) roles)
                                                      (not (plist-get issue :given))))
                                 ready))
             (most +my/telegram-crew-board--most-ready))
        (if (null issues)
            "Ready: nothing for the crew's roles."
          (concat (format "<b>Ready</b> (%d)\n" (length issues))
                  (mapconcat (lambda (issue)
                               (format "• %s · %s: %s"
                                       (+my/telegram-crew-board--escape (plist-get issue :id))
                                       (+my/telegram-crew-board--escape (plist-get issue :role))
                                       (+my/telegram-crew-board--escape
                                        (+my/telegram-crew-board--cut (plist-get issue :title) (and cut 48)))))
                             (seq-take issues most) "\n")
                  (if (> (length issues) most) (format "\n… and %d more" (- (length issues) most)) "")))))))

(defun +my/telegram-crew-board--body (project &optional level)
  "PROJECT's crew as its board shows it under its top line (HTML). LEVEL
(`+my/telegram-crew-board-text'): nil, the issues' full titles; `cut',
their titles cut; `brief', each agent's name and state only."
  (if (not (and (featurep 'agent-workspace-core) (member project (agent-workspace-crews))))
      "The crew isn't open in Emacs."
    (let* ((agents (if (fboundp 'agent-workspace--ordered)
                       (agent-workspace--ordered project)
                     (agent-workspace-agents project)))
           (chat (+my/telegram-group project)))
      (string-join (delq nil (append (or (mapcar (lambda (agent) (+my/telegram-crew-board--agent agent chat level)) agents)
                                         (list "No agent in the crew."))
                                     (list (+my/telegram-crew-board--ready project agents level))))
                   "\n\n"))))

(defun +my/telegram-crew-board--text (project body)
  "PROJECT's board, BODY under its top line: the crew's name, when it's
made (now)."
  (format "<b>%s</b> · updated %s\n\n%s"
          (+my/telegram-crew-board--escape (+my/telegram-crew-name project))
          (format-time-string "%H:%M")
          body))

(defun +my/telegram-crew-board-text (project)
  "PROJECT's crew's board as it is now (Telegram's HTML), short enough for
a message (4096 characters at most): the issues' full titles; too long,
their titles cut; too long still, each agent's name and state only."
  (cl-loop for level in '(nil cut brief)
           for text = (+my/telegram-crew-board--text project (+my/telegram-crew-board--body project level))
           when (or (eq level 'brief) (< (length text) 4000))
           return text))

;; /STATUS
(defun +my/telegram-crew-board-show (project chat &optional thread)
  "PROJECT's board as it is now, a new message in CHAT (topic THREAD)."
  (+my/telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :text (+my/telegram-crew-board-text project) :parse_mode "HTML"
                 :link_preview_options '(:is_disabled t))
           (and thread (list :message_thread_id thread)))
   #'ignore))

;; SINCE WHEN
(defun +my/telegram-crew-board--state-h (agent _old new)
  "AGENT now in state NEW (`agent-workspace-state-change-functions'):
since when, kept (what its board, card and live message say)."
  (puthash agent (cons new (float-time)) +my/telegram-crew-board--since))

(add-hook 'agent-workspace-state-change-functions #'+my/telegram-crew-board--state-h)
