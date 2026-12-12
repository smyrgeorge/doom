;;; $DOOMDIR/config/telegram/crew-board.el -*- lexical-binding: t; -*-
;; A linked crew's board in its group's General (config/telegram.el, A
;; CREW'S GROUP). Loaded from config/telegram.el.
;;
;; One message in General, pinned (no notification), edited in place as
;; the crew changes (agent-workspace's `agent-workspace-change-functions',
;; its agents' activity among them, and its issues fetched): never a new
;; message for a change. Its top line: the crew's name, when it was last
;; updated. Then each agent: its colour, name and role; its state and for
;; how long; its issue; where it is in its turn (the minimap's, a file and
;; line: `agent-workspace-activity-where'); its changed files; its loop on
;; or off. A raised hand: ✋, what it asks, a link to its topic. Stuck: ⛔
;; and why. Under them, the ready issues for the crew's roles. Telegram's
;; HTML: plain lines and emoji. Whatever your presence.
;;
;; BATCHED: at most one edit every `+my/telegram-crew-board-interval'
;; seconds, showing the crew as it is then (the last change always shown);
;; one still on its way, the next waits for it. Nothing changed: no edit;
;; Telegram's "message is not modified": nothing to it.
;;
;; KEPT: its message's id with the group's link (config/telegram/groups.el),
;; so after Emacs restarts the bot edits the same board. Emacs quitting
;; (`kill-emacs-hook', before the crews close): it says "Emacs closed at
;; HH:MM", the agents' cards too (config/telegram/crew-cards.el: calls of
;; their own, Emacs waiting `+my/telegram-crew-board--quit-wait' seconds at
;; most).
;; Deleted in Telegram (its edit not found): posted again, and pinned.
;; Unpinned: pinned again when the bot finds it isn't (as it starts, and on
;; /status). The bot not allowed to pin (no Pin Messages right): said once
;; in General, the board there unpinned. Unlinked: it says it's no longer
;; updated.
;;
;; /status in the group's General: the board as it is now, a new message
;; there (in an agent's topic, its card: config/telegram/crew-commands.el).
;; In your chat with the bot, /status shows each linked crew's
;; (config/telegram/commands.el).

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
(defvar +my/telegram-bot--reply-chat)
(defvar +my/telegram-bot--reply-thread)

(defvar +my/telegram-crew-board--boards (make-hash-table :test #'equal)
  "Each linked crew's board: PROJECT → a plist, :chat its group's id,
:message its message's id (once posted), :pin-said non-nil once the bot
said it can't pin it, :body what it shows under its top line (as last
sent), :sent when it was last sent (a `float-time'), :timer its next
edit's, :busy non-nil while a call of it is on its way, :again non-nil if
the crew changed meanwhile.")

(defvar +my/telegram-crew-board--since (make-hash-table :test #'eq :weakness 'key)
  "Each agent's state and since when, as seen here: AGENT → (STATE . TIME).")

(defconst +my/telegram-crew-board--quit-wait 2
  "Seconds Emacs quitting waits at most for its boards to say so.")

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
  "TEXT on one line, WIDTH columns at most (…)."
  (truncate-string-to-width (car (split-string (string-trim (or text "")) "\n")) width nil nil "…"))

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
second: the board would change each time)."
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

(defun +my/telegram-crew-board--topic-link (chat thread)
  "A link to topic THREAD of group CHAT (a supergroup's id, -100...), or
nil."
  (let ((id (format "%s" chat)))
    (when (and thread (string-prefix-p "-100" id))
      (format "https://t.me/c/%s/%s" (substring id 4) thread))))

(defun +my/telegram-crew-board--state-line (agent chat)
  "AGENT's state, for how long, and what it asks or why it's stuck (in
CHAT, its group: a raised hand's topic linked)."
  (let* ((state (agent-workspace-agent-state agent))
         (look (alist-get state +my/telegram-crew-board--states))
         (said (ignore-errors (agent-workspace-state-text agent)))
         (said (and (stringp said) (not (string-empty-p said)) said))
         (issue (agent-workspace-agent-issue agent))
         (words (pcase state
                  ;; Its role's verb ("building"): its issue's on a line
                  ;; of its own.
                  ('working (or (and said issue (string-remove-suffix (concat " " issue) said)) said))
                  ('stuck (if-let* ((error (agent-workspace-agent-error agent)))
                              (concat "stuck: " (+my/telegram-crew-board--cut error 120))
                            "stuck"))
                  ((or 'hand 'nap 'waiting) (and said (+my/telegram-crew-board--cut said 120)))
                  (_ nil)))
         (time (+my/telegram-crew-board--duration (- (float-time) (+my/telegram-crew-board--since agent))))
         (link (and (eq state 'hand)
                    (+my/telegram-crew-board--topic-link
                     chat (plist-get (cdr (assoc (agent-workspace-agent-name agent)
                                                 (+my/telegram-group-topics (agent-workspace-agent-project agent))))
                                     :thread)))))
    (concat (or (car look) "•") " "
            (+my/telegram-crew-board--escape (or words (cadr look) (symbol-name state)))
            " · " time
            (if link (format " · <a href=\"%s\">its topic</a>" link) ""))))

(defun +my/telegram-crew-board--agent (agent chat &optional brief)
  "AGENT on its crew's board in CHAT (its group): its lines. BRIEF: its
name and state only."
  (let* ((issue (agent-workspace-agent-issue agent))
         (title (agent-workspace-agent-issue-title agent))
         (activity (and (fboundp 'agent-workspace-activity) (agent-workspace-activity agent)))
         (where (and (eq (agent-workspace-agent-state agent) 'working)
                     (fboundp 'agent-workspace-activity-where)
                     (agent-workspace-activity-where agent)))
         (changed (length (plist-get activity :changed))))
    (string-join
     (delq nil
           (list (format "%s <b>%s</b> · %s"
                         (or (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours)) "⚪")
                         (+my/telegram-crew-board--escape (agent-workspace-agent-name agent))
                         (+my/telegram-crew-board--escape (agent-workspace-agent-role agent)))
                 (+my/telegram-crew-board--state-line agent chat)
                 (and issue (not brief)
                      (format "📋 %s%s" (+my/telegram-crew-board--escape issue)
                              (if title (concat " " (+my/telegram-crew-board--escape (+my/telegram-crew-board--cut title 48))) "")))
                 (and where (not brief) (+my/telegram-crew-board--place where))
                 (and (not brief)
                      (concat (if (> changed 0) (format "📝 %d file%s changed · " changed (if (= changed 1) "" "s")) "")
                              (if (agent-workspace-agent-loop agent) "🔁 loop on" "loop off")))))
     "\n")))

(defun +my/telegram-crew-board--ready (project agents)
  "The ready issues for the roles of AGENTS (PROJECT's crew), as its room's
offers know them: their lines, or nil when none were fetched."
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
                                        (+my/telegram-crew-board--cut (plist-get issue :title) 48))))
                             (seq-take issues most) "\n")
                  (if (> (length issues) most) (format "\n… and %d more" (- (length issues) most)) "")))))))

(defun +my/telegram-crew-board--body (project &optional brief)
  "PROJECT's crew as its board shows it under its top line (HTML). BRIEF:
each agent's name and state only."
  (if (not (and (featurep 'agent-workspace-core) (member project (agent-workspace-crews))))
      "The crew isn't open in Emacs."
    (let* ((agents (if (fboundp 'agent-workspace--ordered)
                       (agent-workspace--ordered project)
                     (agent-workspace-agents project)))
           (chat (+my/telegram-group project)))
      (string-join (delq nil (append (or (mapcar (lambda (agent) (+my/telegram-crew-board--agent agent chat brief)) agents)
                                         (list "No agent in the crew."))
                                     (list (+my/telegram-crew-board--ready project agents))))
                   "\n\n"))))

(defun +my/telegram-crew-board--text (project body &optional status)
  "PROJECT's board, BODY under its top line: the crew's name, then STATUS
\(default: when it's updated, now)."
  (format "<b>%s</b> · %s\n\n%s"
          (+my/telegram-crew-board--escape (+my/telegram-crew-name project))
          (or status (format "updated %s" (format-time-string "%H:%M")))
          body))

(defun +my/telegram-crew-board-text (project)
  "PROJECT's crew's board as it is now (Telegram's HTML): short enough for
a message (each agent's name and state only, when the whole isn't)."
  (let ((text (+my/telegram-crew-board--text project (+my/telegram-crew-board--body project))))
    (if (< (length text) 4000)
        text
      (+my/telegram-crew-board--text project (+my/telegram-crew-board--body project t)))))

(defun +my/telegram-crew-board--now (project)
  "PROJECT's board's body now: brief when the whole is too long."
  (let ((body (+my/telegram-crew-board--body project)))
    (if (< (length (+my/telegram-crew-board--text project body)) 4000)
        body
      (+my/telegram-crew-board--body project t))))

;; ITS MESSAGE
(defun +my/telegram-crew-board--get (project)
  "PROJECT's board (see `+my/telegram-crew-board--boards'), its message's
id from its link when new; nil if the crew isn't linked."
  (when-let* ((chat (+my/telegram-group project)))
    (let ((board (gethash project +my/telegram-crew-board--boards)))
      (unless (and board (equal (plist-get board :chat) chat))
        (when (timerp (plist-get board :timer)) (cancel-timer (plist-get board :timer)))
        (let ((kept (+my/telegram-group-board project)))
          (setq board (list :chat chat :message (plist-get kept :message) :pin-said (plist-get kept :pin-said))))
        (puthash project board +my/telegram-crew-board--boards))
      board)))

(defun +my/telegram-crew-board--current-p (project board)
  "Non-nil if BOARD is still PROJECT's (not unlinked or moved meanwhile)."
  (and (eq board (gethash project +my/telegram-crew-board--boards))
       (equal (plist-get board :chat) (+my/telegram-group project))))

(defun +my/telegram-crew-board--keep (project board)
  "BOARD's message and what was said of it, kept with PROJECT's link."
  (+my/telegram-group-set-board project (and (plist-get board :message)
                                             (list :message (plist-get board :message)
                                                   :pin-said (plist-get board :pin-said)))))

(defun +my/telegram-crew-board--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches
REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

(defun +my/telegram-crew-board--on (project)
  "Non-nil if PROJECT's crew has a board: boards on, the bot paired, the
crew linked."
  (and +my/telegram-crew-board (+my/telegram-bot-paired-p) (+my/telegram-group project)))

(defun +my/telegram-crew-board-update (project)
  "PROJECT's board edited soon (posted, if it has none): at once, or once
`+my/telegram-crew-board-interval' seconds have gone since the last."
  (when-let* (((+my/telegram-crew-board--on project))
              (board (+my/telegram-crew-board--get project)))
    (cond ((plist-get board :timer))
          ((plist-get board :busy) (plist-put board :again t))
          (t (plist-put board :timer
                        (run-at-time (max 0 (- (+ (or (plist-get board :sent) 0) +my/telegram-crew-board-interval)
                                               (float-time)))
                                     nil #'+my/telegram-crew-board--flush project))))))

(defun +my/telegram-crew-board--flush (project)
  "PROJECT's board, its time come: posted if it has no message, else
edited if what it shows changed."
  (when-let* ((board (gethash project +my/telegram-crew-board--boards)))
    (plist-put board :timer nil)
    (when (and (+my/telegram-crew-board--on project) (+my/telegram-crew-board--current-p project board))
      (let ((body (+my/telegram-crew-board--now project)))
        (cond ((not (plist-get board :message)) (+my/telegram-crew-board--post project board body))
              ((equal body (plist-get board :body)))
              (t (+my/telegram-crew-board--edit project board body)))))))

(defun +my/telegram-crew-board--done (project board)
  "BOARD's call answered: another change meanwhile, PROJECT's board
updated again."
  (plist-put board :busy nil)
  (when (and (plist-get board :again) (+my/telegram-crew-board--current-p project board))
    (plist-put board :again nil)
    (+my/telegram-crew-board-update project)))

(defun +my/telegram-crew-board--sending (board body)
  "BOARD's call on its way, showing BODY."
  (plist-put board :busy t)
  (plist-put board :sent (float-time))
  (plist-put board :body body))

(defun +my/telegram-crew-board--edit (project board body)
  "PROJECT's BOARD edited to show BODY. Not found (deleted in Telegram):
posted again; Telegram's \"not modified\": nothing to it; another error:
tried again with the next change."
  (+my/telegram-crew-board--sending board body)
  (+my/telegram-bot--enqueue
   "editMessageText"
   (list :chat_id (plist-get board :chat) :message_id (plist-get board :message)
         :text (+my/telegram-crew-board--text project body) :parse_mode "HTML"
         :link_preview_options '(:is_disabled t))
   (lambda (answer)
     (when (+my/telegram-crew-board--current-p project board)
       (cond ((plist-get answer :ok))
             ((+my/telegram-crew-board--error answer "not modified"))
             ((+my/telegram-crew-board--error answer "not found\\|can't be edited\\|message_id_invalid")
              (plist-put board :message nil)
              (plist-put board :again t))
             (t (plist-put board :body nil))))
     (+my/telegram-crew-board--done project board))))

(defun +my/telegram-crew-board--post (project board body)
  "PROJECT's BOARD posted in its group's General, showing BODY, then
pinned; its message's id kept."
  (+my/telegram-crew-board--sending board body)
  (+my/telegram-bot--enqueue
   "sendMessage"
   (list :chat_id (plist-get board :chat) :text (+my/telegram-crew-board--text project body) :parse_mode "HTML"
         :disable_notification t :link_preview_options '(:is_disabled t))
   (lambda (answer)
     (when (+my/telegram-crew-board--current-p project board)
       (if-let* ((id (plist-get (plist-get answer :result) :message_id)))
           (progn (plist-put board :message id)
                  (+my/telegram-crew-board--keep project board)
                  (+my/telegram-crew-board--pin project board))
         ;; Not posted: again with the next change.
         (plist-put board :body nil)))
     (+my/telegram-crew-board--done project board))))

(defun +my/telegram-crew-board--pin (project board)
  "PROJECT's BOARD pinned in its group, no notification. Not allowed (no
Pin Messages right): said once in General."
  (+my/telegram-bot--enqueue
   "pinChatMessage"
   (list :chat_id (plist-get board :chat) :message_id (plist-get board :message) :disable_notification t)
   (lambda (answer)
     (when (+my/telegram-crew-board--current-p project board)
       (cond ((plist-get answer :ok)
              (when (plist-get board :pin-said)
                (plist-put board :pin-said nil)
                (+my/telegram-crew-board--keep project board)))
             ((and (+my/telegram-crew-board--error answer "right\\|admin")
                   (not (plist-get board :pin-said)))
              (plist-put board :pin-said t)
              (+my/telegram-crew-board--keep project board)
              (let ((+my/telegram-bot--reply-chat nil)
                    (+my/telegram-bot--reply-thread nil))
                (+my/telegram-bot-send
                 "I can't pin the crew's board (it's here, unpinned): make me an admin with Pin Messages (the group's settings: Administrators)."
                 :chat (plist-get board :chat)))))))))

(defun +my/telegram-crew-board--check-pin (project)
  "PROJECT's board pinned again if it isn't (the group's latest pinned
message another, or none)."
  (when-let* (((+my/telegram-crew-board--on project))
              (board (+my/telegram-crew-board--get project))
              (id (plist-get board :message)))
    (+my/telegram-bot-call
     "getChat" (list :chat_id (plist-get board :chat))
     (lambda (answer)
       (when (and (plist-get answer :ok)
                  (+my/telegram-crew-board--current-p project board)
                  (equal id (plist-get board :message))
                  (let ((pinned (plist-get (plist-get (plist-get answer :result) :pinned_message) :message_id)))
                    (not (or (equal id pinned)
                             ;; An agent's card, pinned in its topic later:
                             ;; the board can't be told pinned or not.
                             (and pinned (fboundp '+my/telegram-crew-cards-messages)
                                  (member pinned (+my/telegram-crew-cards-messages project)))))))
         (+my/telegram-crew-board--pin project board))))))

;; /STATUS
(defun +my/telegram-crew-board-show (project chat &optional thread)
  "PROJECT's board as it is now, a new message in CHAT (topic THREAD);
its own pinned again if it isn't."
  (+my/telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :text (+my/telegram-crew-board-text project) :parse_mode "HTML"
                 :link_preview_options '(:is_disabled t))
           (and thread (list :message_thread_id thread)))
   #'ignore)
  (+my/telegram-crew-board--check-pin project))

;; WHEN IT CHANGES
(defun +my/telegram-crew-board--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its crew's
board updated, unless it's only its panes or settings."
  (unless (memq what '(panels canvas settings))
    (+my/telegram-crew-board-update (agent-workspace-agent-project agent))))

(defun +my/telegram-crew-board--state-h (agent _old new)
  "AGENT now in state NEW (`agent-workspace-state-change-functions'):
since when, kept (its board updated by the change that follows)."
  (puthash agent (cons new (float-time)) +my/telegram-crew-board--since))

(defun +my/telegram-crew-board--issues-h (project _data)
  "PROJECT's issues fetched (`agent-workspace-issues-fetched-functions'):
its board updated (its ready ones)."
  (+my/telegram-crew-board-update project))

(defun +my/telegram-crew-board--linked-h (project _chat)
  "PROJECT's crew linked to a group: its board posted there."
  (remhash project +my/telegram-crew-board--boards)
  (+my/telegram-crew-board-update project))

(defun +my/telegram-crew-board--started-h ()
  "The bot started: each linked crew's board updated (the same message as
before Emacs restarted: posted again if it's gone), pinned again if it
isn't."
  (dolist (link (+my/telegram-groups--read))
    (+my/telegram-crew-board-update (car link))
    (+my/telegram-crew-board--check-pin (car link))))

(defun +my/telegram-crew-board--unlinked-h (project chat)
  "PROJECT's crew no longer linked to group CHAT: its board says it's no
longer updated."
  (when-let* ((board (gethash project +my/telegram-crew-board--boards)))
    (remhash project +my/telegram-crew-board--boards)
    (when (timerp (plist-get board :timer)) (cancel-timer (plist-get board :timer)))
    (when (and (plist-get board :message) (equal (plist-get board :chat) chat) (+my/telegram-bot-paired-p))
      (+my/telegram-bot--enqueue
       "editMessageText"
       (list :chat_id chat :message_id (plist-get board :message)
             :text (+my/telegram-crew-board--text
                    project (or (plist-get board :body) (+my/telegram-crew-board--now project))
                    (format "unlinked at %s: no longer updated" (format-time-string "%H:%M")))
             :parse_mode "HTML" :link_preview_options '(:is_disabled t))
       #'ignore))))

(defun +my/telegram-crew-board--forget-h ()
  "The bot forgotten: no board kept."
  (maphash (lambda (_ board) (when (timerp (plist-get board :timer)) (cancel-timer (plist-get board :timer))))
           +my/telegram-crew-board--boards)
  (clrhash +my/telegram-crew-board--boards))

(defvar +my/telegram-crew-board-quit-functions nil
  "Functions called with STATUS (\"⏹ Emacs closed at HH:MM\") as Emacs
quits, the bot running: each makes its last calls with
`+my/telegram-crew-board-quit-call' (the agents' cards:
config/telegram/crew-cards.el), waited for with the boards'.")

(defvar +my/telegram-crew-board--quit-left 0
  "Emacs quitting: its last calls still on their way.")

(defvar +my/telegram-crew-board--quitting nil
  "Non-nil once Emacs quits: what changes after (the crews closed) said
nowhere, the boards and cards saying Emacs closed.")

(defun +my/telegram-crew-board-quit-call (method params)
  "METHOD with PARAMS, as Emacs quits: at once (not queued), waited for."
  (cl-incf +my/telegram-crew-board--quit-left)
  (+my/telegram-bot-call method params (lambda (_answer) (cl-decf +my/telegram-crew-board--quit-left))))

(defun +my/telegram-crew-board--quit-h ()
  "Emacs quitting: each board says so, the agents' cards too
\(`+my/telegram-crew-board-quit-functions'), Emacs waiting
`+my/telegram-crew-board--quit-wait' seconds at most for Telegram."
  (setq +my/telegram-crew-board--quitting t)
  (condition-case nil
      (when (and (+my/telegram-bot-polling-p) (+my/telegram-bot-paired-p))
        (let ((end (+ (float-time) +my/telegram-crew-board--quit-wait))
              (status (format "⏹ Emacs closed at %s" (format-time-string "%H:%M"))))
          (setq +my/telegram-crew-board--quit-left 0)
          (when +my/telegram-crew-board
            (maphash (lambda (project board)
                       (when (timerp (plist-get board :timer)) (cancel-timer (plist-get board :timer)))
                       (when (and (plist-get board :message) (+my/telegram-crew-board--current-p project board))
                         (+my/telegram-crew-board-quit-call
                          "editMessageText"
                          (list :chat_id (plist-get board :chat) :message_id (plist-get board :message)
                                :text (+my/telegram-crew-board--text
                                       project (or (plist-get board :body) (+my/telegram-crew-board--now project)) status)
                                :parse_mode "HTML" :link_preview_options '(:is_disabled t)))))
                     +my/telegram-crew-board--boards))
          (run-hook-with-args '+my/telegram-crew-board-quit-functions status)
          (while (and (> +my/telegram-crew-board--quit-left 0) (< (float-time) end))
            (accept-process-output nil 0.05))))
    ;; Quitting goes on whatever happens.
    ((error quit) nil)))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-board--change-h)
(add-hook 'agent-workspace-state-change-functions #'+my/telegram-crew-board--state-h)
(add-hook 'agent-workspace-issues-fetched-functions #'+my/telegram-crew-board--issues-h)
(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-board--linked-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-board--unlinked-h)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-board--started-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-board--forget-h)
;; Before the crews close (agent-workspace's own, as Emacs quits): their
;; agents' cards say Emacs closed, not their crew.
(add-hook 'kill-emacs-hook #'+my/telegram-crew-board--quit-h -90)
