;;; $DOOMDIR/config/telegram/crew-pulse.el -*- lexical-binding: t; -*-
;; The Pulse topic in a crew's group (config/telegram.el, THE PULSE TOPIC):
;; a listing topic (crew-listing.el: made, kept, edited while you're away,
;; closed with the crew). Loaded from config/telegram.el, after
;; crew-listing.el, crew-board.el (its escaping, the agents' colours) and
;; crew-issues.el (the ids without the project's prefix).
;;
;; A linked crew (config/telegram/groups.el): a topic named Pulse, its icon
;; 📈, made as the group is linked. In it, three messages, never pinned,
;; posted without a notification, the crew's pulse as its app's pulse shows
;; it (agent-workspace-pulse.el: its bar and its pane), laid out for a
;; phone, each within Telegram's 4096 characters:
;;
;;   📈 Now
;;
;;   ✅ 12 closed today · 64 in 7 days · busiest Tue 15: 18
;;   ⏱ Claimed → closed: 25m (p90 2h 10m)
;;   📥 Filed → closed: 3h (p90 1d 2h)
;;
;;   ▶️ 4 working · 💤 2 napping · ✋ 1 with a hand raised
;;
;;   ⚠️ Bottleneck · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m
;;
;;   🚧 Stalled · 1 agent
;;   🔵 ada · raf2.13 · 22m
;;   ↳ tests/run.sh all · usually 8m
;;
;;   ✋ Waiting on you · 1 · longest 12m
;;   🟢 linus · 12m: wants to run npm install
;;
;; NOW: the issues closed today and over 7 days, the busiest day, claimed →
;; closed and filed → closed (median, p90); the agents working, napping and
;; with a hand raised; the worst bottleneck (the role whose ready issues
;; wait longest with none of its agents free) and when it clears; each agent
;; stalled (its colour and name, its issue, for how long, what it's on, how
;; long that usually takes); the hands waiting on you, the longest. FLOW BY
;; ROLE: a line per role, its agents' colours and how many are busy, its
;; issues ready, in progress and closed today, its median, its oldest
;; waiting, when its issues clear at its pace (and with one more agent).
;; COST: today's tokens and cost, by role (today, 7 days), the issues that
;; cost the most over 7 days (their titles whole, cut only where the
;; message would be too long), the cost and the issues closed a day over 14
;; days as a line of bars each, the work sent back over 7 days. An empty
;; part says so in a line. Ids as the crew's issue list shows them.
;;
;; WHERE IT COMES FROM: the pulse's own figures (`agent-workspace--pulse-
;; figures'), worked out as each message is (its app open, the pulse on:
;; else no message yet). Two the pulse has only while its pane is shown,
;; got here too: the crew's log's figures (the cost, what was sent back's
;; turns; quick, kept a minute by agent-workspace), and bd's histories of
;; the issues it reads for its pane (what was sent back, the oldest
;; waiting), read in the background, a few at a time, kept with the
;; pulse's (its pane shows them too), each read again only once it changed;
;; all in, the messages brought up to date.
;;
;; EDITED as the crew changes (its issues fetched, an agent's state, one
;; joining, leaving, renamed), as the Issues topic's are: while you're away
;; (an edit never notifies), every `+my/telegram-crew-pulse-interval'
;; seconds at most, nothing changed no edit, none while the bot's queue is
;; long; back at Emacs, each saying it's not updated since. While you're
;; away, looked at again every `+my/telegram-crew-pulse--tick' seconds (how
;; long things have waited).
;;
;; /PULSE, anywhere in the group: the pulse as it is now, new messages
;; where you wrote, the first a reply to it (at Emacs too); in your chat
;; with the bot, each linked crew's. No pulse (its app not open): why.
;;
;; THE CREW CLOSED: each message says so (crew-listing.el), the topic
;; closed; back, reopened, each brought up to date. `+my/telegram-crew-
;; pulse' nil: no Pulse topic.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
;; agent-workspace's internals, its pulse's (doom-70nx.1: a public API for
;; this code to come).
(declare-function agent-workspace--app "agent-workspace-app")
(declare-function agent-workspace--issues-data "agent-workspace-handover")
(declare-function agent-workspace--bd "agent-workspace-issues")
(declare-function agent-workspace--log-figures-of "agent-workspace-log")
(declare-function agent-workspace--pulse-figures "agent-workspace-pulse")
(declare-function agent-workspace--pulse-inputs "agent-workspace-pulse")
(declare-function agent-workspace--pulse-buffer "agent-workspace-pulse")
(declare-function agent-workspace--pulse-shown "agent-workspace-pulse")
(declare-function agent-workspace--pulse-to-read "agent-workspace-pulse")
(declare-function agent-workspace--pulse-returns "agent-workspace-pulse")
(declare-function agent-workspace--pulse-readiness "agent-workspace-pulse")
(defvar agent-workspace-pulse)
(defvar agent-workspace-stall-minutes)
(defvar agent-workspace--pulse-closed)
(defvar agent-workspace--pulse-history)
(defvar agent-workspace--pulse-reading)
(defvar agent-workspace--pulse-week)
(defvar agent-workspace--pulse-at-once)

(defconst +my/telegram-crew-pulse--tick 300
  "Seconds between two looks at the messages while you're away, nothing
changed: how long things have waited.")

(defconst +my/telegram-crew-pulse--most-sent-back 10
  "The issues sent back the Cost message lists at most (the rest counted).")

(defconst +my/telegram-crew-pulse--bars "▁▂▃▄▅▆▇█"
  "A day's bar, from none to the most of the days shown.")

(defconst +my/telegram-crew-pulse--soon 5
  "Seconds after which the messages are looked at again while the crew's
log is still read.")

(defvar +my/telegram-crew-pulse--again (make-hash-table :test #'equal)
  "Each crew's next look at its messages while its log is read: PROJECT →
its timer.")

(defvar +my/telegram-crew-pulse--reading (make-hash-table :test #'equal)
  "Each crew's bd histories being read for its Pulse topic: PROJECT →
\(:pane BUFFER :queue ((ID . UPDATED)...) :running PROCESSES :read N),
BUFFER its pulse's pane's, where they're kept, N how many came in.")

;; ITS MESSAGES
(defun +my/telegram-crew-pulse--handles (project)
  "PROJECT's messages in its Pulse topic, in order: (PROJECT . now),
\(PROJECT . flow), (PROJECT . cost); none if its crew isn't open in
Emacs, or agent-workspace has no pulse."
  (and (fboundp 'agent-workspace--pulse-figures)
       (member project (agent-workspace-crews))
       (list (cons project 'now) (cons project 'flow) (cons project 'cost))))

(defun +my/telegram-crew-pulse--member-p (handle)
  "Non-nil if HANDLE's message is still one of its crew's."
  (member handle (+my/telegram-crew-pulse--handles (car handle))))

;; ITS FIGURES
(defun +my/telegram-crew-pulse--missing (project)
  "Why PROJECT has no pulse now, in words, or nil if it has one."
  (cond ((not (fboundp 'agent-workspace--pulse-figures)) "agent-workspace has no pulse")
        ((not (member project (agent-workspace-crews))) "its crew isn't open in Emacs")
        ((not (agent-workspace--app project)) "its app isn't open in Emacs")
        ((not (bound-and-true-p agent-workspace-pulse)) "the pulse is off in Emacs (agent-workspace-pulse)")
        ((not (agent-workspace-agents project)) "its crew has no agents")))

(defun +my/telegram-crew-pulse--figures (project)
  "PROJECT's pulse's figures as its app works them out now: what its bar
and pane show (`agent-workspace--pulse-figures'), its log's figures too
while its pane isn't shown (the pulse has them only for its pane: the
cost, the hands), and :prefix, the project's issue prefix. nil without a
pulse (`+my/telegram-crew-pulse--missing')."
  (unless (+my/telegram-crew-pulse--missing project)
    (let ((inputs (agent-workspace--pulse-inputs project)))
      (unless (plist-get inputs :log)
        (setq inputs (plist-put inputs :log (agent-workspace--log-figures-of
                                             project (plist-get inputs :now)
                                             (mapcar #'agent-workspace-agent-name (plist-get inputs :agents))))))
      (append (list :prefix (plist-get (plist-get inputs :data) :prefix))
              (agent-workspace--pulse-figures project inputs)))))

;; BD'S HISTORIES
(defun +my/telegram-crew-pulse--week-start ()
  "When the pulse's week began: the start of its first day, 6 days before
today."
  (let ((now (decode-time)))
    (float-time (encode-time (list 0 0 0 (- (decoded-time-day now) (1- (or (bound-and-true-p agent-workspace--pulse-week) 7)))
                                   (decoded-time-month now) (decoded-time-year now) nil -1 nil)))))

(defun +my/telegram-crew-pulse--read (project)
  "The bd histories PROJECT's pulse lacks read for its Pulse topic, in the
background: those its pane reads while it's shown (the ready issues of a
role, those closed or changed in the last 7 days with a role's label:
`agent-workspace--pulse-to-read'), each not read since it last changed;
kept with the pulse's (gone from that list, forgotten, as it does). Once
all are in, the messages brought up to date. Nothing while its pane is
shown (it reads them itself), while a reading runs, or without its app."
  (when-let* (((fboundp 'agent-workspace--pulse-to-read))
              ((not (gethash project +my/telegram-crew-pulse--reading)))
              ((not (+my/telegram-crew-pulse--missing project)))
              ((not (agent-workspace--pulse-shown project)))
              (data (agent-workspace--issues-data project))
              ((not (plist-get data :error)))
              (pane (agent-workspace--pulse-buffer project)))
    (with-current-buffer pane
      (let ((issues (agent-workspace--pulse-to-read project agent-workspace--pulse-closed data
                                                    (+my/telegram-crew-pulse--week-start)))
            (table agent-workspace--pulse-history))
        (dolist (id (hash-table-keys table))
          (unless (assoc id issues)
            (remhash id table)))
        (when-let* ((queue (seq-remove (lambda (issue)
                                         (equal (plist-get (gethash (car issue) table) :updated) (cdr issue)))
                                       issues)))
          (puthash project (list :pane pane :queue queue :running nil :read 0) +my/telegram-crew-pulse--reading)
          (+my/telegram-crew-pulse--read-next project))))))

(defun +my/telegram-crew-pulse--read-next (project)
  "The next histories in PROJECT's queue read, as many at once as its
pulse reads (`agent-workspace--pulse-at-once'): one its pulse reads
meanwhile, or read since, skipped. None left: done, the messages brought
up to date if one was read (bd failing for all: left as they are). Its
pane gone: given up."
  (when-let* ((reading (gethash project +my/telegram-crew-pulse--reading)))
    (let ((pane (plist-get reading :pane))
          (queue (plist-get reading :queue))
          (running (seq-filter #'process-live-p (plist-get reading :running))))
      (if (not (buffer-live-p pane))
          (+my/telegram-crew-pulse--stop-reading project)
        (let ((table (buffer-local-value 'agent-workspace--pulse-history pane))
              (theirs (mapcar (lambda (process) (process-get process 'agent-workspace-pulse-issue))
                              (seq-filter #'process-live-p (buffer-local-value 'agent-workspace--pulse-reading pane)))))
          (while (and queue (< (length running) (or (bound-and-true-p agent-workspace--pulse-at-once) 3)))
            (pcase-let ((`(,id . ,updated) (pop queue)))
              (unless (or (member id theirs) (equal (plist-get (gethash id table) :updated) updated))
                (when-let* ((process
                             (ignore-errors
                               (agent-workspace--bd
                                project (list "history" id "--events" "--json")
                                (lambda (json)
                                  ;; bd failing (its database locked): read
                                  ;; again next time.
                                  (when (and (buffer-live-p pane) (not (eq json 'error)))
                                    (puthash id (list :updated updated
                                                      :returns (agent-workspace--pulse-returns project json)
                                                      :ready (agent-workspace--pulse-readiness json))
                                             (buffer-local-value 'agent-workspace--pulse-history pane))
                                    (when (eq (gethash project +my/telegram-crew-pulse--reading) reading)
                                      (plist-put reading :read (1+ (plist-get reading :read)))))
                                  (+my/telegram-crew-pulse--read-next project))))))
                  (push process running)))))
          (plist-put reading :queue queue)
          (plist-put reading :running running)
          (unless (or queue running)
            (remhash project +my/telegram-crew-pulse--reading)
            ;; None read (bd failing each time): not again until the
            ;; next change, else each update would read them again.
            (when (> (plist-get reading :read) 0)
              (+my/telegram-crew-pulse--update project))))))))

(defun +my/telegram-crew-pulse--reading-p (project)
  "Non-nil while bd's histories are read for PROJECT's Pulse topic."
  (and (gethash project +my/telegram-crew-pulse--reading) t))

(defun +my/telegram-crew-pulse--stop-reading (&optional project)
  "The histories read for PROJECT's Pulse topic (default: every crew's)
no longer read, their bd stopped."
  (dolist (each (if project (list project) (hash-table-keys +my/telegram-crew-pulse--reading)))
    (when-let* ((reading (gethash each +my/telegram-crew-pulse--reading)))
      (remhash each +my/telegram-crew-pulse--reading)
      (dolist (process (plist-get reading :running))
        (when (process-live-p process) (delete-process process))))))

;; ITS WORDS
(defun +my/telegram-crew-pulse--duration (seconds &optional coarse)
  "SECONDS as the pulse says a time: <1m, 15m, 1h 4m, 9h, 2d 3h. COARSE:
its first unit alone, 1h, 2d."
  (let ((m (round seconds 60)))
    (cond ((< m 1) "&lt;1m")
          ((< m 60) (format "%dm" m))
          ((< m 1440) (if (or coarse (zerop (% m 60)))
                          (format "%dh" (/ m 60))
                        (format "%dh %dm" (/ m 60) (% m 60))))
          (t (let ((h (/ m 60)))
               (if (or coarse (zerop (% h 24)))
                   (format "%dd" (/ h 24))
                 (format "%dd %dh" (/ h 24) (% h 24))))))))

(defun +my/telegram-crew-pulse--estimate (seconds)
  "SECONDS as the pulse forecasts a time, to the nearest 5 minutes: ~1h
10m."
  (concat "~" (+my/telegram-crew-pulse--duration (* 300 (max 1 (round seconds 300))))))

(defun +my/telegram-crew-pulse--money (cost currency)
  "COST in CURRENCY as the pulse says it: $12.40, 3.10 EUR."
  (if (member currency '(nil "USD"))
      (format "$%.2f" cost)
    (format "%.2f %s" cost currency)))

(defun +my/telegram-crew-pulse--tokens (n)
  "N tokens, short: 950, 12k, 1.2M, 3.4B."
  (cond ((< n 1000) (format "%d" n))
        ((< n 999500) (format "%dk" (round n 1000)))
        ((< n 999500000) (format "%.1fM" (/ n 1e6)))
        (t (format "%.1fB" (/ n 1e9)))))

(defun +my/telegram-crew-pulse--plural (role)
  "ROLE's agents, said of them all: reviewers; security as it is."
  (if (string-match-p "[sy]\\'" role) role (concat role "s")))

(defun +my/telegram-crew-pulse--colour (agent)
  "AGENT's colour as an emoji."
  (or (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours)) "⚪"))

(defun +my/telegram-crew-pulse--agent (agent)
  "AGENT as the topic names it (HTML): its colour, its name in bold."
  (format "%s <b>%s</b>" (+my/telegram-crew-pulse--colour agent)
          (+my/telegram-crew-board--escape (agent-workspace-agent-name agent))))

(defun +my/telegram-crew-pulse--colours (names agents)
  "NAMES' colours, of AGENTS (the crew), side by side (HTML); one gone
from the crew, its name."
  (mapconcat (lambda (name)
               (if-let* ((agent (seq-find (lambda (agent) (equal (agent-workspace-agent-name agent) name)) agents)))
                   (+my/telegram-crew-pulse--colour agent)
                 (format " %s " (+my/telegram-crew-board--escape name))))
             names ""))

(defun +my/telegram-crew-pulse--id (id figures)
  "ID as the crew's issue list shows it, without FIGURES' :prefix (HTML)."
  (+my/telegram-crew-board--escape (+my/telegram-crew-issues--short id (plist-get figures :prefix))))

(defun +my/telegram-crew-pulse--title (title cut)
  "TITLE (HTML), CUT to that many columns if non-nil."
  (+my/telegram-crew-board--escape (+my/telegram-crew-board--cut title cut)))

(defun +my/telegram-crew-pulse--spread (pair known)
  "PAIR, (MEDIAN . P90) in seconds, in words: 25m (p90 2h 10m); none, –
once KNOWN (the closed issues fetched), … before."
  (if pair
      (format "%s (p90 %s)" (+my/telegram-crew-pulse--duration (car pair)) (+my/telegram-crew-pulse--duration (cdr pair)))
    (if known "–" "…")))

(defun +my/telegram-crew-pulse--clears (row)
  "When ROW's (a role's of the flow) issues clear, in words, or nil: ~1h
10m; with one more agent too, ~1h 10m, ~35m with 2; none of its agents
running, ~1h 10m with 1."
  (when-let* ((parts (delq nil (list (when-let* ((seconds (plist-get row :clears)))
                                       (+my/telegram-crew-pulse--estimate seconds))
                                     (when-let* ((more (plist-get row :clears-with)))
                                       (format "%s with %d" (+my/telegram-crew-pulse--estimate (cdr more)) (car more)))))))
    (string-join parts ", ")))

(defun +my/telegram-crew-pulse--bars (values)
  "VALUES (numbers) as a line of bars, one each: none ▁, the most █."
  (let ((most (apply #'max 0 values)))
    (mapconcat (lambda (value)
                 (string (aref +my/telegram-crew-pulse--bars
                               (if (or (<= value 0) (<= most 0))
                                   0
                                 (1+ (round (* 6 (/ (float value) most))))))))
               values "")))

;; NOW
(defun +my/telegram-crew-pulse--bottleneck (figures)
  "FIGURES' worst bottleneck, a line (HTML); none, said."
  (if-let* ((row (plist-get figures :bottleneck)))
      (let ((clears (+my/telegram-crew-pulse--clears row)))
        (format "⚠️ <b>Bottleneck</b> · %s: %d waiting, oldest %s%s"
                (+my/telegram-crew-board--escape (+my/telegram-crew-pulse--plural (plist-get row :role)))
                (plist-get row :ready)
                (+my/telegram-crew-pulse--duration (or (plist-get row :oldest) 0) t)
                (if clears (concat ", clears in " clears) "")))
    "No bottleneck: no role's ready issues wait with all its agents busy."))

(defun +my/telegram-crew-pulse--stalls (figures)
  "FIGURES' agents stalled, the longest first, their lines (HTML): its
colour and name, its issue, for how long; what it's on, how long that
usually takes. None, said."
  (let ((stalls (plist-get figures :stalls)))
    (if (not stalls)
        (let ((minutes (bound-and-true-p agent-workspace-stall-minutes)))
          (if (and (numberp minutes) (= minutes 0))
              "🚧 Stalls aren't told: agent-workspace-stall-minutes is 0."
            (format "🚧 No stalls: no agent's work has stalled%s."
                    (if (numberp minutes) (format " (%d minutes without progress)" minutes) ""))))
      (concat (format "🚧 <b>Stalled</b> · %d %s\n" (length stalls) (if (= (length stalls) 1) "agent" "agents"))
              (mapconcat (lambda (stall)
                           (let ((on (+my/telegram-crew-board--cut (plist-get stall :on) 120))
                                 (usual (plist-get stall :usual)))
                             (concat (format "%s · %s · %s"
                                             (+my/telegram-crew-pulse--agent (plist-get stall :agent))
                                             (+my/telegram-crew-pulse--id (plist-get stall :issue) figures)
                                             (+my/telegram-crew-pulse--duration (plist-get stall :seconds)))
                                     (if (or (not (string-empty-p on)) usual)
                                         (format "\n↳ %s%s" (+my/telegram-crew-board--escape on)
                                                 (if usual
                                                     (format "%susually %s" (if (string-empty-p on) "" " · ")
                                                             (+my/telegram-crew-pulse--duration usual))
                                                   ""))
                                       ""))))
                         stalls "\n")))))

(defun +my/telegram-crew-pulse--hands (figures)
  "FIGURES' hands waiting on you, the longest first, their lines (HTML):
how many, the longest; each its agent's colour and name, how long, what
it asks. None, said."
  (let ((raised (plist-get figures :raised))
        (longest (plist-get (plist-get figures :you) :longest)))
    (if (not raised)
        "✋ Nothing waits on you."
      (concat (format "✋ <b>Waiting on you</b> · %d%s\n" (length raised)
                      (if longest (concat " · longest " (+my/telegram-crew-pulse--duration longest)) ""))
              (mapconcat (pcase-lambda (`(,agent . ,seconds))
                           (let ((asks (+my/telegram-crew-board--cut (ignore-errors (agent-workspace-state-text agent)) 120)))
                             (format "%s · %s%s" (+my/telegram-crew-pulse--agent agent)
                                     (+my/telegram-crew-pulse--duration seconds)
                                     (if (string-empty-p asks) "" (concat ": " (+my/telegram-crew-board--escape asks))))))
                         raised "\n")))))

(defun +my/telegram-crew-pulse--now-text (figures)
  "The Now message from FIGURES (Telegram's HTML)."
  (let ((known (plist-get figures :known))
        (busiest (plist-get figures :busiest)))
    (string-join
     (list "📈 <b>Now</b>"
           (concat (format "✅ <b>%d</b> closed today · %s in 7 days%s"
                           (plist-get figures :today) (if known (plist-get figures :week) "…")
                           (if busiest (format " · busiest %s: %d" (car busiest) (cdr busiest)) ""))
                   "\n⏱ Claimed → closed: " (+my/telegram-crew-pulse--spread (plist-get figures :claimed) known)
                   "\n📥 Filed → closed: " (+my/telegram-crew-pulse--spread (plist-get figures :filed) known))
           (format "▶️ %d working · 💤 %d napping · ✋ %d with a hand raised"
                   (plist-get figures :working) (plist-get figures :nap) (plist-get figures :hand))
           (+my/telegram-crew-pulse--bottleneck figures)
           (+my/telegram-crew-pulse--stalls figures)
           (+my/telegram-crew-pulse--hands figures))
     "\n\n")))

;; FLOW BY ROLE
(defun +my/telegram-crew-pulse--role (row figures)
  "ROW, a role's of FIGURES' flow, its line (HTML): its name (⚠️ the
bottleneck's), its agents' colours and how many are busy of all, its
issues ready, in progress and closed today, its median, its oldest
waiting, when its issues clear; those it has."
  (let ((members (plist-get row :members)))
    (string-join
     (delq nil
           (list (concat "<b>" (+my/telegram-crew-board--escape (plist-get row :role)) "</b>"
                         (if (eq row (plist-get figures :bottleneck)) " ⚠️" ""))
                 (if members
                     (format "%s %d/%d busy"
                             (mapconcat #'+my/telegram-crew-pulse--colour members "")
                             (plist-get row :busy) (plist-get row :agents))
                   "no agents")
                 (format "%d ready" (plist-get row :ready))
                 (format "%d working" (plist-get row :working))
                 (format "%d done today" (plist-get row :done))
                 (and (plist-get row :median)
                      (concat "median " (+my/telegram-crew-pulse--duration (plist-get row :median))))
                 (and (plist-get row :oldest)
                      (concat "oldest waiting " (+my/telegram-crew-pulse--duration (plist-get row :oldest))))
                 (and (+my/telegram-crew-pulse--clears row)
                      (concat "clears in " (+my/telegram-crew-pulse--clears row)))))
     " · ")))

(defun +my/telegram-crew-pulse--flow-text (figures)
  "The Flow by role message from FIGURES (Telegram's HTML): a line per
role, in its roles' order."
  (let ((rows (plist-get figures :roles)))
    (concat (format "🔀 <b>Flow by role</b> · %d %s\n\n" (length rows) (if (= (length rows) 1) "role" "roles"))
            (if rows
                (mapconcat (lambda (row) (+my/telegram-crew-pulse--role row figures)) rows "\n\n")
              "No role has agents or issues."))))

;; COST
(defun +my/telegram-crew-pulse--by-role (figures money)
  "FIGURES' tokens and cost by role, today and over 7 days, then all of
them: its lines (HTML), MONEY saying a cost. None logged, said."
  (let* ((usage (plist-get (plist-get figures :log) :usage))
         (roles (plist-get usage :roles))
         (agents (plist-get figures :agents))
         (line (lambda (name tokens-today cost-today tokens cost)
                 (format "%s: %s (%s) · %s (%s)" name (funcall money cost-today)
                         (+my/telegram-crew-pulse--tokens tokens-today)
                         (funcall money cost) (+my/telegram-crew-pulse--tokens tokens)))))
    (if (not roles)
        "No turns logged in the last 7 days."
      (concat "<b>By role</b> · today · 7 days\n"
              (mapconcat (pcase-lambda (`(,role ,tokens-today ,cost-today ,tokens ,cost ,names))
                           (funcall line (concat "<b>" (+my/telegram-crew-board--escape (or role "no role")) "</b> "
                                                 (+my/telegram-crew-pulse--colours names agents))
                                    tokens-today cost-today tokens cost))
                         roles "\n")
              "\n"
              (funcall line "all"
                       (apply #'+ (mapcar (lambda (row) (nth 1 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 2 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 3 row)) roles))
                       (apply #'+ (mapcar (lambda (row) (nth 4 row)) roles)))))))

(defun +my/telegram-crew-pulse--costliest (figures money cut)
  "FIGURES' issues that cost the most over 7 days, their lines (HTML):
its id, its cost and tokens, its agents' colours, its title (CUT to that
many columns if non-nil). MONEY says a cost. None, nil."
  (when-let* ((costs (plist-get figures :costs)))
    (let ((index 0))
      (concat "<b>Costliest issues</b> · 7 days\n"
              (mapconcat (pcase-lambda (`(,id ,title ,tokens ,cost ,names))
                           (let ((who (+my/telegram-crew-pulse--colours names (plist-get figures :agents)))
                                 (title (and id title (not (string-empty-p title))
                                             (+my/telegram-crew-pulse--title title cut))))
                             (format "%d. %s"
                                     (cl-incf index)
                                     (string-join
                                      (delq nil (list (if id (concat "<b>" (+my/telegram-crew-pulse--id id figures) "</b>")
                                                        "no issue")
                                                      (funcall money cost) (+my/telegram-crew-pulse--tokens tokens)
                                                      (and (not (string-empty-p (concat who title)))
                                                           (string-join (delq nil (list (and (not (string-empty-p who)) who)
                                                                                        title))
                                                                        " "))))
                                      " · "))))
                         costs "\n")))))

(defun +my/telegram-crew-pulse--days (figures money)
  "FIGURES' cost and issues closed a day over its days, as a line of bars
each (HTML), the days they span on top. MONEY says a cost."
  (let ((days (plist-get figures :days))
        (costs (plist-get figures :cost-days)))
    (when days
      (concat (format "<b>%d days</b> · %s → %s\n" (length days)
                      (+my/telegram-crew-board--escape (car (car days)))
                      (+my/telegram-crew-board--escape (car (car (last days)))))
              (if (plist-get figures :log)
                  (format "💵 %s %s\n" (+my/telegram-crew-pulse--bars (mapcar #'cdr costs))
                          (funcall money (apply #'+ (mapcar #'cdr costs))))
                "💵 …\n")
              (if (plist-get figures :known)
                  (format "✅ %s %d closed" (+my/telegram-crew-pulse--bars (mapcar #'cdr days))
                          (apply #'+ (mapcar #'cdr days)))
                "✅ …")))))

(defun +my/telegram-crew-pulse--sent-back (figures cut reading)
  "FIGURES' work sent back over 7 days, the newest first, its lines
\(HTML): when, the issue, from which role to which, its title (CUT to
that many columns if non-nil); the first `+my/telegram-crew-pulse--most-
sent-back', how many more said. READING: bd's histories still being read
\(so said, and … if none yet). None, said."
  (let* ((returns (plist-get figures :returns))
         (shown (seq-take returns +my/telegram-crew-pulse--most-sent-back)))
    (concat (format "<b>Sent back</b> · 7 days%s" (if reading " · reading bd's history…" (format " · %d" (length returns))))
            "\n"
            (cond (returns
                   (concat (mapconcat (pcase-lambda (`(,time ,id ,title ,from ,to))
                                        (format "• %s · <b>%s</b> %s → %s%s"
                                                (format-time-string "%a %H:%M" time)
                                                (+my/telegram-crew-pulse--id id figures)
                                                (+my/telegram-crew-board--escape from)
                                                (+my/telegram-crew-board--escape to)
                                                (if (and title (not (string-empty-p title)))
                                                    (concat ": " (+my/telegram-crew-pulse--title title cut))
                                                  "")))
                                      shown "\n")
                           (if (> (length returns) (length shown))
                               (format "\n… and %d more" (- (length returns) (length shown)))
                             "")))
                  ((or reading (not (plist-get figures :known))) "…")
                  (t "Nothing sent back in the last 7 days.")))))

(defun +my/telegram-crew-pulse--cost-text (figures cut reading)
  "The Cost message from FIGURES (Telegram's HTML), its titles CUT to that
many columns (nil: whole). READING: bd's histories still being read for
the topic (the pulse's own reading them, FIGURES' :reading, too)."
  (let* ((reading (or reading (plist-get figures :reading)))
         (usage (plist-get (plist-get figures :log) :usage))
         (spent (plist-get figures :spent))
         (currency (or (plist-get usage :currency) (nth 2 spent)))
         (money (lambda (cost) (+my/telegram-crew-pulse--money cost currency))))
    (string-join
     (delq nil
           (list (concat "💰 <b>Cost</b>" (if (plist-get figures :log-reading) " · reading the log…" ""))
                 (format "Today: <b>%s</b> · %s tokens" (funcall money (or (nth 1 spent) 0))
                         (+my/telegram-crew-pulse--tokens (or (nth 0 spent) 0)))
                 (+my/telegram-crew-pulse--by-role figures money)
                 (+my/telegram-crew-pulse--costliest figures money cut)
                 (+my/telegram-crew-pulse--days figures money)
                 (+my/telegram-crew-pulse--sent-back figures cut reading)))
     "\n\n")))

(defun +my/telegram-crew-pulse--fit (text)
  "TEXT (Telegram's HTML, each line whole), its last lines left out where
it's too long for a message, … said instead."
  (if (< (length text) 3800)
      text
    (concat (substring text 0 (or (cl-position ?\n text :end 3780 :from-end t)
                                  ;; No line's end: cut anywhere.
                                  3780))
            "\n…")))

(defun +my/telegram-crew-pulse-text (part figures &optional reading)
  "FIGURES' PART (now, flow, cost) as its message says it (Telegram's
HTML), within a message's length: the titles whole, cut where too long;
too long still, its last lines left out. READING: bd's histories still
being read for it."
  (+my/telegram-crew-pulse--fit
   (pcase part
     ('now (+my/telegram-crew-pulse--now-text figures))
     ('flow (+my/telegram-crew-pulse--flow-text figures))
     (_ (cl-loop for cut in '(nil 72 36)
                 for text = (+my/telegram-crew-pulse--cost-text figures cut reading)
                 when (or (eql cut 36) (< (length text) 3800))
                 return text)))))

(defun +my/telegram-crew-pulse--body (handle _chat)
  "HANDLE's message (Telegram's HTML), or nil while its crew has no pulse
\(its app not open). bd's histories it lacks read meanwhile; its log
still being read, looked at again."
  (when-let* ((project (car handle))
              (figures (+my/telegram-crew-pulse--figures project)))
    (+my/telegram-crew-pulse--read project)
    (when (plist-get figures :log-reading)
      (+my/telegram-crew-pulse--again project))
    (+my/telegram-crew-pulse-text (cdr handle) figures (+my/telegram-crew-pulse--reading-p project))))

(defun +my/telegram-crew-pulse--again (project)
  "PROJECT's messages looked at again in `+my/telegram-crew-pulse--soon'
seconds (its log read by then), once however often asked meanwhile."
  (unless (timerp (gethash project +my/telegram-crew-pulse--again))
    (puthash project (run-at-time +my/telegram-crew-pulse--soon nil
                                  (lambda ()
                                    (remhash project +my/telegram-crew-pulse--again)
                                    (+my/telegram-crew-pulse--update project)))
             +my/telegram-crew-pulse--again)))

(+my/telegram-crew-listing-define
 'pulse
 :title "Pulse"
 :icon "5350305691942788490"            ; 📈
 :prop :pulse
 :on (lambda () +my/telegram-crew-pulse)
 :interval (lambda () +my/telegram-crew-pulse-interval)
 :tick +my/telegram-crew-pulse--tick
 :test #'equal
 :handles #'+my/telegram-crew-pulse--handles
 :key (lambda (handle) (symbol-name (cdr handle)))
 :project #'car
 :member-p #'+my/telegram-crew-pulse--member-p
 :body #'+my/telegram-crew-pulse--body)

;; /PULSE
(defun +my/telegram-crew-pulse-texts (project)
  "PROJECT's pulse as /pulse sends it now: its messages' texts (Telegram's
HTML), the first headed by its crew's name and the time; nil without a
pulse. bd's histories it lacks read meanwhile."
  (when-let* ((figures (+my/telegram-crew-pulse--figures project)))
    (+my/telegram-crew-pulse--read project)
    (let ((reading (+my/telegram-crew-pulse--reading-p project)))
      (cons (concat (format "<b>%s</b> · pulse at %s\n\n"
                            (+my/telegram-crew-board--escape (+my/telegram-crew-name project))
                            (format-time-string "%H:%M"))
                    (+my/telegram-crew-pulse-text 'now figures reading))
            (mapcar (lambda (part) (+my/telegram-crew-pulse-text part figures reading)) '(flow cost))))))

(defun +my/telegram-crew-pulse-send (project chat &optional thread reply-to)
  "PROJECT's pulse as it is now, new messages in CHAT (its topic THREAD),
the first a reply to message REPLY-TO there; without one, why, said
there."
  (let ((texts (+my/telegram-crew-pulse-texts project))
        (reply (and reply-to (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t)))))
    (dolist (text (or texts (list (format "No pulse for %s: %s."
                                          (+my/telegram-crew-board--escape (+my/telegram-crew-name project))
                                          (+my/telegram-crew-pulse--missing project)))))
      (+my/telegram-bot--enqueue
       "sendMessage"
       (append (list :chat_id chat :text text :parse_mode "HTML" :link_preview_options '(:is_disabled t))
               (and thread (list :message_thread_id thread))
               reply)
       #'ignore)
      (setq reply nil))))

(defconst +my/telegram-crew-pulse--regexp
  "\\`/pulse\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-.*\\)?\\'"
  "/pulse.")

(defun +my/telegram-crew-pulse--command-h (message &optional _about)
  "Your MESSAGE, /pulse: in a linked group, its crew's pulse, new messages
where you wrote, the first a reply to it; in your chat with the bot, each
linked crew's. Non-nil if it was one (`+my/telegram-bot-message-
functions')."
  (when (string-match-p +my/telegram-crew-pulse--regexp (string-trim (or (plist-get message :text) "")))
    (let* ((chat (plist-get (plist-get message :chat) :id))
           (project (+my/telegram-group-crew chat))
           (id (plist-get message :message_id)))
      (cond (project (+my/telegram-crew-pulse-send project chat (plist-get message :message_thread_id) id))
            ((not (+my/telegram-groups--read))
             (+my/telegram-bot-say "No crew of yours is linked to a group: /pulse shows a linked crew's pulse."))
            (t (dolist (link (+my/telegram-groups--read))
                 (+my/telegram-crew-pulse-send (car link) (+my/telegram-bot-chat) nil id)))))
    t))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-pulse--command-h -55)

;; WHEN IT CHANGES
(defun +my/telegram-crew-pulse--update (project &optional now)
  "PROJECT's messages in its Pulse topic brought up to date soon (NOW: at
once)."
  (when (+my/telegram-crew-listing-on-p 'pulse)
    (dolist (handle (+my/telegram-crew-pulse--handles project))
      (+my/telegram-crew-listing-update 'pulse handle now))))

(defun +my/telegram-crew-pulse--fetched-h (project data)
  "PROJECT's issues just fetched, DATA (`agent-workspace-issues-fetched-
functions'): its messages brought up to date (unless bd failed)."
  (unless (plist-get data :error)
    (+my/telegram-crew-pulse--update project)))

(defun +my/telegram-crew-pulse--state-h (agent _old _new)
  "AGENT's state changed (`agent-workspace-state-change-functions'): its
crew's messages brought up to date."
  (+my/telegram-crew-pulse--update (agent-workspace-agent-project agent)))

(defun +my/telegram-crew-pulse--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its crew back
\(or it joined), the topic reopened, its messages brought up to date at
once; else soon."
  (+my/telegram-crew-pulse--update (agent-workspace-agent-project agent) (eq what 'created)))

(defun +my/telegram-crew-pulse--renamed-h (agent _was)
  "AGENT renamed (`agent-workspace-renamed-functions'): its crew's messages
brought up to date."
  (+my/telegram-crew-pulse--update (agent-workspace-agent-project agent)))

(defun +my/telegram-crew-pulse--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'): its
histories no longer read; each of its messages saying so, the topic
closed. An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Pulse topic: %S"
    (unwind-protect
        (when (+my/telegram-crew-listing-on-p 'pulse)
          (dolist (message (plist-get (+my/telegram-crew-listing-kept 'pulse project) :messages))
            (+my/telegram-crew-listing-closed 'pulse (cons project (intern (car message))))))
      ;; After them: working their text out may have started a reading.
      (+my/telegram-crew-pulse--stop-reading project)
      (when (timerp (gethash project +my/telegram-crew-pulse--again))
        (cancel-timer (gethash project +my/telegram-crew-pulse--again)))
      (remhash project +my/telegram-crew-pulse--again))))

(defun +my/telegram-crew-pulse--forgotten-h ()
  "The bot forgotten: no history read for it any more, no look to come."
  (+my/telegram-crew-pulse--stop-reading)
  (maphash (lambda (_project timer) (when (timerp timer) (cancel-timer timer))) +my/telegram-crew-pulse--again)
  (clrhash +my/telegram-crew-pulse--again))

(add-hook 'agent-workspace-issues-fetched-functions #'+my/telegram-crew-pulse--fetched-h)
(add-hook 'agent-workspace-state-change-functions #'+my/telegram-crew-pulse--state-h)
(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-pulse--change-h)
(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-pulse--renamed-h)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-pulse--closing-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-pulse--forgotten-h)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew's messages brought up to date now.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-listing-catch-up 'pulse))
