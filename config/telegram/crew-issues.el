;;; $DOOMDIR/config/telegram/crew-issues.el -*- lexical-binding: t; -*-
;; The Issues topic in a crew's group (config/telegram.el, THE ISSUES
;; TOPIC): a listing topic (crew-listing.el: made, kept, edited while
;; you're away, closed with the crew). Loaded from config/telegram.el,
;; after crew-listing.el and crew-board.el (its escaping, the agents'
;; colours, how long).
;;
;; A crew whose project tracks its issues with Beads (its .beads), linked
;; to a group (config/telegram/groups.el): a topic named Issues, its icon
;; 📝, made as the group is linked. In it, two messages, never pinned,
;; posted without a notification:
;;
;;   🛠 In progress · 2
;;
;;   • raf2.9.5 Telegram crew: an Issues topic
;;   🔵 linus · 25m
;;   • pbk.240 Agent workspace: its pulse
;;   🟣 ken · 1h 5m
;;   [raf2.9.5] [pbk.240]
;;
;;   ⏭ Next up · 14
;;
;;   1. raf2.9.6 · builder: Telegram crew: on demand
;;   2. pbk.241 · reviewer: Review the pulse
;;   … and 4 more
;;
;;   ✅ 5 closed today · ⛔ 3 blocked
;;   [raf2.9.6] [pbk.241]
;;   ...
;;
;; IN PROGRESS: each issue in progress, its id (without the project's
;; prefix, as the app's issue list shows it) and title, the agent holding
;; it (its assignee, else the agent on it: its colour and name; one not in
;; the crew, its name) and for how long (bd's started_at, asked of bd once
;; for each issue as it's first seen in progress). NEXT UP: the ready
;; issues (bd ready, epics aside) in the order the roles' loops take them,
;; the highest priority first, each with the role its labels go to; the
;; first `+my/telegram-crew-issues--most', how many more said. One given
;; to an agent meanwhile isn't next any more. Then a line: how many were
;; closed today, how many are blocked.
;;
;; WHERE IT COMES FROM: the issues as the crew's app fetches them
;; (agent-workspace-issues.el: as it opens, after an agent's bd command,
;; at the end of each turn, as .beads changes), each fetch told
;; (`agent-workspace-issues-fetched-functions'): the messages brought up to
;; date as each crew's listing is, while you're away (an edit never
;; notifies), every `+my/telegram-crew-issues-interval' seconds at most,
;; nothing changed no edit, none while the bot's queue is long; back at
;; Emacs, each saying it's not updated since. An agent renamed, or of
;; another colour, its line follows. While you're away, looked at again
;; every `+my/telegram-crew-issues--tick' seconds (for how long).
;;
;; SHOW: each issue a message lists has a button, its id as the message
;; shows it, as many in a row as a phone shows uncut (three of up to 7
;; columns, two of 14, else one); pressed, the issue in full (bd show:
;; its title, type, priority, status, who has it, its labels, its epic,
;; its description, design, acceptance criteria and notes) a reply to
;; that message. /show ID, anywhere in the group, the same, a reply to
;; it (its id as shown: bd finds the rest). After Emacs restarts too, and
;; with the crew closed: the button names the issue, bd runs in the
;; group's project. No such issue, or bd failing: said there.
;;
;; THE CREW CLOSED: each message says so (crew-listing.el), the topic
;; closed; back, reopened, each brought up to date. A project without
;; .beads: no Issues topic.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
;; The issues as the app last fetched them: agent-workspace's own, used
;; when there (this file loaded after a fetch: config-reload.sh).
(declare-function agent-workspace--issues-data "agent-workspace-handover")

(defconst +my/telegram-crew-issues--most 10
  "The ready issues Next up lists at most (the rest counted).")

(defconst +my/telegram-crew-issues--tick 300
  "Seconds between two looks at the messages while you're away, nothing
fetched: for how long each issue's been in progress.")

(defconst +my/telegram-crew-issues--bd-timeout 30
  "Seconds bd may take to answer (a lock, a prompt): longer, stopped.")

(defvar +my/telegram-crew-issues--data (make-hash-table :test #'equal)
  "Each crew's issues as last fetched (agent-workspace's: :doing :ready
:blocked :done :prefix...): PROJECT → them. A fetch that failed: kept as
it was.")

(defvar +my/telegram-crew-issues--started (make-hash-table :test #'equal)
  "When each crew's issues in progress started, as bd says: PROJECT →
\((ID . TIME)...), TIME a `float-time', or `unknown' (bd didn't say).")

(defvar +my/telegram-crew-issues--asking nil
  "The crews whose issues in progress bd is asked when they started, its
answer to come: their projects.")

;; ITS ISSUES
(defun +my/telegram-crew-issues--beads-p (project)
  "Non-nil if PROJECT tracks its issues with Beads."
  (file-directory-p (expand-file-name ".beads" project)))

(defun +my/telegram-crew-issues--handles (project)
  "PROJECT's messages in its Issues topic, in order: (PROJECT . doing),
\(PROJECT . next); none if its crew isn't open in Emacs, or it has no
Beads."
  (and (member project (agent-workspace-crews))
       (+my/telegram-crew-issues--beads-p project)
       (list (cons project 'doing) (cons project 'next))))

(defun +my/telegram-crew-issues--member-p (handle)
  "Non-nil if HANDLE's message is still one of its crew's."
  (member handle (+my/telegram-crew-issues--handles (car handle))))

(defun +my/telegram-crew-issues--of (project)
  "PROJECT's issues as last fetched, or nil if none were."
  (or (gethash project +my/telegram-crew-issues--data)
      (when-let* (((fboundp 'agent-workspace--issues-data))
                  (data (agent-workspace--issues-data project))
                  ((not (plist-get data :error))))
        data)))

(defun +my/telegram-crew-issues--ready (data)
  "DATA's ready issues next up, in order: none given to an agent
meanwhile."
  (seq-remove (lambda (issue) (plist-get issue :given)) (plist-get data :ready)))

(defun +my/telegram-crew-issues--listed (handle data)
  "The issues HANDLE's message lists, from DATA, in order."
  (pcase (cdr handle)
    ('doing (plist-get data :doing))
    ('next (seq-take (+my/telegram-crew-issues--ready data) +my/telegram-crew-issues--most))))

;; RUNNING BD
(defun +my/telegram-crew-issues--bd (project args callback)
  "bd run with ARGS in PROJECT, in the background: CALLBACK with its JSON
\(a list of alists), or the symbol `error' (bd failing, not there, or no
answer in `+my/telegram-crew-issues--bd-timeout' seconds): later, never
within this call."
  (let* ((output (generate-new-buffer " *telegram bd*"))
         (default-directory (file-name-as-directory project))
         (process
          (condition-case nil
              (make-process
               :name "telegram-bd" :buffer output :command (cons "bd" args)
               :connection-type 'pipe :noquery t
               :stderr (get-buffer-create " *telegram bd errors*")
               :sentinel (lambda (process _event)
                           (unless (process-live-p process)
                             (when (timerp (process-get process 'timer)) (cancel-timer (process-get process 'timer)))
                             (let ((text (with-current-buffer output (buffer-string))))
                               (kill-buffer output)
                               (funcall callback
                                        (or (and (eq (process-status process) 'exit)
                                                 (eql (process-exit-status process) 0)
                                                 (ignore-errors
                                                   (json-parse-string text :object-type 'alist :array-type 'list
                                                                      :null-object nil :false-object nil)))
                                            'error))))))
            ;; No bd, or the project gone.
            (error (kill-buffer output)
                   (run-at-time 0 nil callback 'error)
                   nil))))
    (when process
      (process-put process 'timer (run-at-time +my/telegram-crew-issues--bd-timeout nil #'delete-process process)))
    process))

;; FOR HOW LONG
(defun +my/telegram-crew-issues--time (text)
  "TEXT, a time as bd writes it (ISO 8601), as a `float-time'; nil if it
isn't one."
  (and (stringp text) (ignore-errors (float-time (date-to-time text)))))

(defun +my/telegram-crew-issues--since (project id)
  "When PROJECT's issue ID started, as bd said: a `float-time', `unknown',
or nil if bd wasn't asked yet."
  (alist-get id (gethash project +my/telegram-crew-issues--started) nil nil #'equal))

(defun +my/telegram-crew-issues--ask-started (project data)
  "bd asked when PROJECT's issues in progress started, if one of DATA's
isn't known (and it isn't asked already): then its In progress message
brought up to date. Those no longer in progress forgotten. bd failing:
those it was asked for `unknown' (not asked again)."
  (let* ((doing (mapcar (lambda (issue) (plist-get issue :id)) (plist-get data :doing)))
         (known (seq-filter (lambda (entry) (member (car entry) doing))
                            (gethash project +my/telegram-crew-issues--started))))
    (puthash project known +my/telegram-crew-issues--started)
    (when (and (seq-some (lambda (id) (not (assoc id known))) doing)
               (not (member project +my/telegram-crew-issues--asking)))
      (push project +my/telegram-crew-issues--asking)
      (+my/telegram-crew-issues--bd
       project '("list" "--status" "in_progress" "--json" "--limit" "0")
       (lambda (json)
         (setq +my/telegram-crew-issues--asking (delete project +my/telegram-crew-issues--asking))
         (let ((started (gethash project +my/telegram-crew-issues--started)))
           (dolist (id doing)
             (unless (assoc id started)
               (let ((issue (and (listp json)
                                 (seq-find (lambda (alist) (equal (alist-get 'id alist) id)) json))))
                 (push (cons id (or (+my/telegram-crew-issues--time (alist-get 'started_at issue)) 'unknown))
                       started))))
           (puthash project started +my/telegram-crew-issues--started))
         (+my/telegram-crew-listing-update 'issues (cons project 'doing)))))))

;; ITS TEXT
(defun +my/telegram-crew-issues--short (id prefix)
  "ID as the topic shows it: without PREFIX, the project's issue prefix
\(raf2.9.5 for doom-raf2.9.5, PREFIX doom-)."
  (if (and (stringp prefix) (not (string-empty-p prefix))
           (string-prefix-p prefix id) (> (length id) (length prefix)))
      (substring id (length prefix))
    id))

(defun +my/telegram-crew-issues--title (issue cut)
  "ISSUE's title (HTML), CUT to that many columns if non-nil."
  (+my/telegram-crew-board--escape (+my/telegram-crew-board--cut (plist-get issue :title) cut)))

(defun +my/telegram-crew-issues--holder (project issue)
  "Who holds PROJECT's ISSUE, in words (HTML): the agent of its crew it's
assigned to, else the one on it, its colour and name; else its assignee;
else nobody."
  (let* ((assignee (plist-get issue :assignee))
         (agent (or (and assignee (agent-workspace-agent assignee project))
                    (seq-find (lambda (agent) (equal (agent-workspace-agent-issue agent) (plist-get issue :id)))
                              (agent-workspace-agents project)))))
    (cond (agent (format "%s %s"
                         (or (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours)) "⚪")
                         (+my/telegram-crew-board--escape (agent-workspace-agent-name agent))))
          (assignee (format "👤 %s" (+my/telegram-crew-board--escape assignee)))
          (t "nobody"))))

(defun +my/telegram-crew-issues--doing-text (project data cut)
  "PROJECT's In progress message from DATA (Telegram's HTML), its titles
CUT to that many columns (nil: whole)."
  (let ((doing (plist-get data :doing))
        (prefix (plist-get data :prefix)))
    (concat (format "🛠 <b>In progress</b> · %d\n\n" (length doing))
            (if (not doing)
                "Nothing in progress."
              (mapconcat (lambda (issue)
                           (let ((since (+my/telegram-crew-issues--since project (plist-get issue :id))))
                             (format "• <b>%s</b> %s\n%s%s"
                                     (+my/telegram-crew-board--escape
                                      (+my/telegram-crew-issues--short (plist-get issue :id) prefix))
                                     (+my/telegram-crew-issues--title issue cut)
                                     (+my/telegram-crew-issues--holder project issue)
                                     (if (numberp since)
                                         (concat " · " (+my/telegram-crew-board--duration (- (float-time) since)))
                                       ""))))
                         doing "\n")))))

(defun +my/telegram-crew-issues--next-text (data cut)
  "The Next up message from DATA (Telegram's HTML), its titles CUT to that
many columns (nil: whole): the ready issues, in order, then how many were
closed today and how many are blocked."
  (let* ((ready (+my/telegram-crew-issues--ready data))
         (shown (seq-take ready +my/telegram-crew-issues--most))
         (prefix (plist-get data :prefix))
         (index 0))
    (concat (format "⏭ <b>Next up</b> · %d\n\n" (length ready))
            (if (not ready)
                "Nothing ready."
              (concat (mapconcat (lambda (issue)
                                   (format "%d. <b>%s</b> · %s: %s"
                                           (cl-incf index)
                                           (+my/telegram-crew-board--escape
                                            (+my/telegram-crew-issues--short (plist-get issue :id) prefix))
                                           (+my/telegram-crew-board--escape (or (plist-get issue :role) "no role"))
                                           (+my/telegram-crew-issues--title issue cut)))
                                 shown "\n")
                      (if (> (length ready) (length shown))
                          (format "\n… and %d more" (- (length ready) (length shown)))
                        "")))
            (format "\n\n✅ %d closed today · ⛔ %d blocked"
                    (length (plist-get data :done)) (length (plist-get data :blocked))))))

(defun +my/telegram-crew-issues--body (handle _chat)
  "HANDLE's message (Telegram's HTML), or nil while its crew's issues
aren't fetched yet: its titles whole, cut where too long for a message.
An issue in progress not known since when: bd asked."
  (when-let* ((project (car handle))
              (data (+my/telegram-crew-issues--of project)))
    (when (and (eq (cdr handle) 'doing) (+my/telegram-crew-issues--member-p handle))
      (+my/telegram-crew-issues--ask-started project data))
    (cl-loop for cut in '(nil 72 36)
             for text = (if (eq (cdr handle) 'doing)
                            (+my/telegram-crew-issues--doing-text project data cut)
                          (+my/telegram-crew-issues--next-text data cut))
             when (or (eql cut 36) (< (length text) 3800))
             return text)))

;; ITS BUTTONS
(defconst +my/telegram-crew-issues--row-widths '((3 . 7) (2 . 14))
  "How many Show buttons go in a row, by their widest label (columns):
\((COUNT . WIDEST)...), the first that takes it; wider, one a row. What
a phone shows uncut: a third of its width cut \"📄 raf2.9.2\".")

(defun +my/telegram-crew-issues--per-row (labels)
  "How many of the buttons of LABELS go in a row: as many as a phone
shows uncut (`+my/telegram-crew-issues--row-widths')."
  (let ((widest (apply #'max 0 (mapcar #'string-width labels))))
    (or (car (seq-find (lambda (entry) (<= widest (cdr entry))) +my/telegram-crew-issues--row-widths))
        1)))

(defun +my/telegram-crew-issues--keyboard (handle)
  "HANDLE's message's buttons: Show for each issue it lists, its id as
the message shows it, as many in a row as a phone shows uncut, each
one's data iss:show:ID (an id too long for Telegram's 64 bytes: none);
nil for none."
  (when-let* ((data (+my/telegram-crew-issues--of (car handle)))
              (buttons (seq-keep (lambda (issue)
                                   (let ((callback (format "iss:show:%s" (plist-get issue :id))))
                                     (and (<= (string-bytes callback) 64)
                                          (list :text (+my/telegram-crew-issues--short
                                                       (plist-get issue :id) (plist-get data :prefix))
                                                :callback_data callback))))
                                 (+my/telegram-crew-issues--listed handle data))))
    (list :inline_keyboard
          (seq-split buttons (+my/telegram-crew-issues--per-row
                              (mapcar (lambda (button) (plist-get button :text)) buttons))))))

(+my/telegram-crew-listing-define
 'issues
 :title "Issues"
 :icon "5373251851074415873"            ; 📝
 :prop :issues
 :on (lambda () +my/telegram-crew-issues)
 :interval (lambda () +my/telegram-crew-issues-interval)
 :tick +my/telegram-crew-issues--tick
 :test #'equal
 :handles #'+my/telegram-crew-issues--handles
 :key (lambda (handle) (symbol-name (cdr handle)))
 :project #'car
 :member-p #'+my/telegram-crew-issues--member-p
 :body #'+my/telegram-crew-issues--body
 :keyboard #'+my/telegram-crew-issues--keyboard)

;; SHOW
(defun +my/telegram-crew-issues--field (issue key)
  "ISSUE's (bd's alist) KEY, a string not blank, or nil."
  (let ((value (alist-get key issue)))
    (and (stringp value) (not (string-blank-p value)) (string-trim value))))

(defun +my/telegram-crew-issues-text (issue)
  "ISSUE (bd show's, an alist) in full, as Show sends it (Markdown, as
`+my/telegram-bot-send' takes it): its id and title; its type, priority,
status and assignee; its labels; its epic; its description, design,
acceptance criteria, notes, and why it was closed."
  (let* ((parent (alist-get 'parent issue))
         (epic (and parent (seq-find (lambda (dep) (equal (alist-get 'id dep) parent))
                                     (alist-get 'dependencies issue))))
         (status (alist-get 'status issue))
         (priority (alist-get 'priority issue))
         (labels (alist-get 'labels issue))
         (about (delq nil (list (+my/telegram-crew-issues--field issue 'issue_type)
                                (and (numberp priority) (format "P%d" priority))
                                (and (stringp status) (string-replace "_" " " status))
                                (+my/telegram-crew-issues--field issue 'assignee)))))
    (string-join
     (delq nil
           (list (format "**%s** %s" (alist-get 'id issue) (or (alist-get 'title issue) ""))
                 (and about (string-join about " · "))
                 (and labels (concat "Labels: " (string-join labels ", ")))
                 (and parent (format "Part of %s%s" parent
                                     (if-let* ((title (alist-get 'title epic))) (concat ": " title) "")))
                 (and (+my/telegram-crew-issues--field issue 'description)
                      (concat "\n" (+my/telegram-crew-issues--field issue 'description)))
                 (and (+my/telegram-crew-issues--field issue 'design)
                      (concat "\n**Design**\n" (+my/telegram-crew-issues--field issue 'design)))
                 (and (+my/telegram-crew-issues--field issue 'acceptance_criteria)
                      (concat "\n**Acceptance criteria**\n" (+my/telegram-crew-issues--field issue 'acceptance_criteria)))
                 (and (+my/telegram-crew-issues--field issue 'notes)
                      (concat "\n**Notes**\n" (+my/telegram-crew-issues--field issue 'notes)))
                 (and (+my/telegram-crew-issues--field issue 'close_reason)
                      (concat "\n**Closed**\n" (+my/telegram-crew-issues--field issue 'close_reason)))))
     "\n")))

(defun +my/telegram-crew-issues-show (project id chat thread reply-to)
  "PROJECT's issue ID in full (bd show), sent to group CHAT's topic
THREAD (nil: General), a reply to message REPLY-TO there. No such issue,
or bd failing: said there."
  (+my/telegram-crew-issues--bd
   project (list "show" id "--json")
   (lambda (json)
     (let ((issue (and (consp json) (car json))))
       (when (+my/telegram-bot-paired-p)
         (+my/telegram-bot-send (if (consp issue)
                                    (+my/telegram-crew-issues-text issue)
                                  (format "No issue %s in %s (or bd failed: bd show %s, in the project, says why)."
                                          id (+my/telegram-crew-name project) id))
                                :chat chat :thread thread :reply-to reply-to))))))

(defun +my/telegram-crew-issues--button-h (data chat message)
  "Show pressed (DATA iss:show:ID, on MESSAGE in group CHAT;
`+my/telegram-bot-button-functions'): the issue in full, a reply to
MESSAGE. The group no longer linked: said in the press's popup. Non-nil
if it was a Show (the popup's text, if any)."
  (when (string-match "\\`iss:show:\\(.+\\)\\'" data)
    (let ((id (match-string 1 data))
          (project (+my/telegram-group-crew chat)))
      (if (not project)
          (+my/telegram-bot-popup (lambda () (+my/telegram-bot-say "This group isn't linked to a crew any more.")))
        (+my/telegram-crew-issues-show project id chat +my/telegram-bot--reply-thread message)
        t))))

(add-hook '+my/telegram-bot-button-functions #'+my/telegram-crew-issues--button-h)

(defconst +my/telegram-crew-issues--show-regexp
  "\\`/show\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+\\(.*\\)\\)?\\'"
  "/show and the id after it.")

(defun +my/telegram-crew-issues--command-h (message &optional _about)
  "Your MESSAGE, /show ID: in a linked group, that issue in full, a reply
to it; else where to send it said. Non-nil if it was one
\(`+my/telegram-bot-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match +my/telegram-crew-issues--show-regexp text)
      (let* ((id (string-trim (or (match-string 1 text) "")))
             (chat (plist-get (plist-get message :chat) :id))
             (project (+my/telegram-group-crew chat)))
        (cond ((not project)
               (+my/telegram-bot-say "Send /show ID in a crew's group: its Issues topic shows the ids."))
              ((or (string-empty-p id) (string-match-p "\\s-" id))
               (+my/telegram-bot-say "Say which: /show ID, an id as the Issues topic shows it."))
              ((not (+my/telegram-crew-issues--beads-p project))
               (+my/telegram-bot-say (format "%s doesn't track its issues with Beads." (+my/telegram-crew-name project))))
              (t (+my/telegram-crew-issues-show project id chat (plist-get message :message_thread_id)
                                                (plist-get message :message_id))))
        t))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-issues--command-h -55)

;; WHEN IT CHANGES
(defun +my/telegram-crew-issues--update (project &optional now)
  "PROJECT's messages in its Issues topic brought up to date soon (NOW: at
once)."
  (dolist (handle (+my/telegram-crew-issues--handles project))
    (+my/telegram-crew-listing-update 'issues handle now)))

(defun +my/telegram-crew-issues--fetched-h (project data)
  "PROJECT's issues just fetched, DATA (`agent-workspace-issues-fetched-
functions'): kept (unless bd failed), its messages brought up to date."
  (unless (plist-get data :error)
    (puthash project data +my/telegram-crew-issues--data)
    (when (+my/telegram-crew-listing-on-p 'issues)
      (+my/telegram-crew-issues--update project))))

(defun +my/telegram-crew-issues--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its crew back
\(or it joined), the topic reopened, its messages brought up to date at
once; another colour, or gone, its line in In progress follows."
  (when (+my/telegram-crew-listing-on-p 'issues)
    (let ((project (agent-workspace-agent-project agent)))
      (pcase what
        ('created (+my/telegram-crew-issues--update project t))
        ((or 'colour 'forgotten)
         (when (+my/telegram-crew-issues--member-p (cons project 'doing))
           (+my/telegram-crew-listing-update 'issues (cons project 'doing))))))))

(defun +my/telegram-crew-issues--renamed-h (agent _was)
  "AGENT renamed (`agent-workspace-renamed-functions'): its line in In
progress follows."
  (let ((handle (cons (agent-workspace-agent-project agent) 'doing)))
    (when (and (+my/telegram-crew-listing-on-p 'issues) (+my/telegram-crew-issues--member-p handle))
      (+my/telegram-crew-listing-update 'issues handle))))

(defun +my/telegram-crew-issues--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'): each of
its messages saying so, its buttons gone, the topic closed. An error only
said: the crew closes all the same."
  (with-demoted-errors "Telegram's Issues topic: %S"
    (when (+my/telegram-crew-listing-on-p 'issues)
      (dolist (message (plist-get (+my/telegram-crew-listing-kept 'issues project) :messages))
        (+my/telegram-crew-listing-closed 'issues (cons project (intern (car message))))))))

(add-hook 'agent-workspace-issues-fetched-functions #'+my/telegram-crew-issues--fetched-h)
(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-issues--change-h)
(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-issues--renamed-h)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-issues--closing-h)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew's messages brought up to date now (its issues as its
;; app last fetched them).
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-listing-catch-up 'issues))
