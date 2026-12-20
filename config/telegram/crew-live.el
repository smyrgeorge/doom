;;; $DOOMDIR/config/telegram/crew-live.el -*- lexical-binding: t; -*-
;; An agent's live message while it works (config/telegram.el, AN AGENT AT
;; WORK). Loaded from config/telegram.el, after crew-talk.el (its turns)
;; and crew-board.el (its text's helpers).
;;
;; A turn that answers you in Telegram (config/telegram/crew-talk.el, AN
;; AGENT TO YOU: one you started from Telegram, any while you're away; one
;; it started by itself, woken by its background work, too) gets one
;; message in its agent's topic as it starts, without a notification: a
;; reply to your message when you started it there, right under it; else
;; in the topic. You going away mid-turn: one then. Edited in place as the
;; turn goes, never a new message for a change: its state and for how long
;; (working, asking you: what; waiting on its background work), the tool it
;; runs now (its description or title, an emoji for its kind), where it is
;; (its file and line: `agent-workspace-activity-where'). Its raised hand's
;; own message, with its buttons, still comes as it does
;; (config/telegram/crews.el), and notifies.
;;
;; STOP: its one button while the turn runs, sent again with each edit
;; (Telegram's `editMessageText' drops a keyboard it isn't given). Its data
;; its agent's card's Stop (card:stop:NAME, config/telegram/crew-cards.el):
;; pressed, the turn stopped as /stop does, its context kept, said in its
;; topic; the agent no longer working, nothing stopped, said
;; (crew-commands.el). Its last edit (a status) has none.
;;
;; The turn ends: deleted, its answer sent as a new message (crew-talk.el),
;; a reply to yours when you started it, so your phone notifies (Telegram
;; never does for an edit). Stopped (cancelled, an error): said as before,
;; the live message gone too. A prompt queued while the agent works: its
;; live message when its own turn starts.
;;
;; BATCHED: at most one edit a message every
;; `+my/telegram-crew-live-interval' seconds, showing the turn as it is
;; then (its time, every half minute); one on its way, the next waits for
;; it. Nothing changed: no edit; Telegram's "not modified": nothing to it.
;; While the bot's queue is longer than `+my/telegram-crew-backlog', none
;; goes (the next shows the latest): your answers and hands first.
;;
;; Deleted in Telegram (its edit not found): no longer edited for that
;; turn, never posted again. Emacs quitting (`kill-emacs-hook', before the
;; crews close): it says Emacs closed (calls of their own, not queued,
;; Emacs waiting `+my/telegram-crew-live--quit-wait' seconds at most). The
;; crew closing, the agent leaving it, its session ended (asleep, reset):
;; it says so, no longer edited. Unlinked, or the bot forgotten: deleted,
;; forgotten.

(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-activity-where "agent-workspace-activity")

(defvar +my/telegram-crew-live--lives (make-hash-table :test #'eq)
  "Each turn's live message, by its session's buffer: a plist, :buffer,
:agent and :project its agent's, :chat its group's id and :thread its
topic (once posted), :message its message's id, :tool what the tool it
runs is (its words), :body what it shows (as last sent), :sent when it was
last sent (a `float-time'), :timer its next edit's, :busy non-nil while a
call of it is on its way, :again non-nil if the turn changed meanwhile,
:gone non-nil once deleted in Telegram (its edit not found), :ended
non-nil once its turn is over (forgotten here), :status what it says then
\(nil: deleted).")

(defvar +my/telegram-crew-live--ticker nil
  "While a live message is: every half minute, each updated (its time).")

(defconst +my/telegram-crew-live--tick 30
  "Seconds between two looks at each live message, its turn unchanged.")

(defconst +my/telegram-crew-live--quit-wait 2
  "Seconds Emacs quitting waits at most for its live messages to say so.")

(defvar +my/telegram-crew-live--quitting nil
  "Non-nil once Emacs quits: no live message posted or edited after (the
crews closed), each saying Emacs closed.")

(defconst +my/telegram-crew-live--kinds
  '(("read" . "📖") ("search" . "🔎") ("fetch" . "🌐") ("think" . "💭")
    ("edit" . "✏️") ("delete" . "✏️") ("move" . "✏️") ("execute" . "▶️"))
  "A tool call's kind (ACP's) as its emoji; another's 🔧.")

;; ITS TEXT
(defun +my/telegram-crew-live--words (tool-call)
  "What TOOL-CALL (agent-shell's, an alist) is, for a line: its emoji, then
its description (a command's), else its title, paths by their file names,
on one line, cut."
  (let* ((said (or (map-elt tool-call :description) (map-elt tool-call :title)))
         (said (and (stringp said)
                    ;; A path from / ~/ ./ or ../: its file's name.
                    (replace-regexp-in-string
                     "\\(^\\|[ \t\"'=(]\\)\\(?:~\\|\\.\\.?\\)?/\\(?:[^ \t\n'\"/]*/\\)*\\([^ \t\n'\"/]+\\)" "\\1\\2"
                     (string-replace "`" "" said)))))
    (when (and said (not (string-blank-p said)))
      (concat (or (cdr (assoc (map-elt tool-call :kind) +my/telegram-crew-live--kinds)) "🔧")
              " " (+my/telegram-crew-board--cut said 60)))))

(defun +my/telegram-crew-live--body (live agent)
  "LIVE's message as AGENT's turn is now (Telegram's HTML): its state and
for how long, the tool it runs while it works, where it is."
  (let ((state (agent-workspace-agent-state agent))
        (tool (plist-get live :tool))
        (where (and (fboundp 'agent-workspace-activity-where) (agent-workspace-activity-where agent))))
    (string-join
     (delq nil
           (list
            ;; Its group nil: a raised hand's topic not linked (it's here).
            (+my/telegram-crew-board--state-line agent nil)
            (and tool (eq state 'working) (+my/telegram-crew-board--escape tool))
            (and where (memq state '(working hand)) (+my/telegram-crew-board--place where))))
     "\n")))

(defun +my/telegram-crew-live--text (live body &optional status)
  "LIVE's message showing BODY: STATUS on top of it (Emacs closed...);
in its group's General (no topic), its agent named on top."
  (let ((text (if status (format "%s\n\n%s" status body) body)))
    (if (plist-get live :thread)
        text
      (format "<b>%s</b>\n%s" (+my/telegram-crew-board--escape (+my/telegram--agent-name (plist-get live :agent)))
              text))))

(defun +my/telegram-crew-live--keyboard (live)
  "LIVE's button while its turn runs: Stop, its agent's card's."
  (+my/telegram-crew-cards--keyboard (plist-get live :agent) '((("⏹ Stop" . "stop")))))

;; ITS MESSAGE
(defun +my/telegram-crew-live--on ()
  "Non-nil if turns get live messages: on, the bot paired, Emacs not
quitting."
  (and +my/telegram-crew-live (+my/telegram-bot-paired-p) (not +my/telegram-crew-live--quitting)))

(defun +my/telegram-crew-live--error (answer regexp)
  "Non-nil if ANSWER (Telegram's) is an error whose description matches
REGEXP."
  (and answer (not (plist-get answer :ok))
       (string-match-p regexp (downcase (or (plist-get answer :description) "")))))

(defun +my/telegram-crew-live--current-p (live)
  "Non-nil if LIVE is still its turn's (not over meanwhile)."
  (eq live (gethash (plist-get live :buffer) +my/telegram-crew-live--lives)))

(defun +my/telegram-crew-live--of (agent)
  "AGENT's live message, if its turn has one."
  (seq-find (lambda (live) (eq (plist-get live :agent) agent))
            (hash-table-values +my/telegram-crew-live--lives)))

(defun +my/telegram-crew-live-start (buffer)
  "BUFFER's turn, if it answers you in Telegram (crew-talk.el), given its
live message, unless it has one (or had: deleted in Telegram): posted
soon, once its prompt is known (your message, it replies to)."
  (when-let* (((+my/telegram-crew-live--on))
              ((not (gethash buffer +my/telegram-crew-live--lives)))
              (agent (+my/telegram-crew--agent-of buffer))
              ((+my/telegram-crew-talk-answers-p buffer)))
    (let ((live (list :buffer buffer :agent agent :project (agent-workspace-agent-project agent))))
      (puthash buffer live +my/telegram-crew-live--lives)
      (unless +my/telegram-crew-live--ticker
        (setq +my/telegram-crew-live--ticker
              (run-at-time +my/telegram-crew-live--tick +my/telegram-crew-live--tick #'+my/telegram-crew-live--tick)))
      (+my/telegram-crew-live--update live))))

(defun +my/telegram-crew-live-tool (buffer tool-call)
  "BUFFER's turn runs TOOL-CALL (agent-shell's): its live message says it."
  (when-let* ((live (gethash buffer +my/telegram-crew-live--lives))
              (words (+my/telegram-crew-live--words tool-call))
              ((not (equal words (plist-get live :tool)))))
    (plist-put live :tool words)
    (+my/telegram-crew-live--update live)))

(defun +my/telegram-crew-live--tick ()
  "Each live message updated: its time goes on, its session may be gone."
  (dolist (live (hash-table-values +my/telegram-crew-live--lives))
    (+my/telegram-crew-live--update live)))

(defun +my/telegram-crew-live--update (live)
  "LIVE posted or edited soon: at once, or once
`+my/telegram-crew-live-interval' seconds have gone since the last."
  (when (and (+my/telegram-crew-live--current-p live) (not (plist-get live :gone)))
    (cond ((plist-get live :timer))
          ((plist-get live :busy) (plist-put live :again t))
          (t (plist-put live :timer
                        (run-at-time (max 0 (- (+ (or (plist-get live :sent) 0) +my/telegram-crew-live-interval)
                                               (float-time)))
                                     nil #'+my/telegram-crew-live--flush live))))))

(defun +my/telegram-crew-live--flush (live)
  "LIVE, its time come: posted if it has no message, else edited if what it
shows changed; the bot's queue long, a second later. Its session gone: it
says so."
  (plist-put live :timer nil)
  (when (+my/telegram-crew-live--current-p live)
    (cond
     ((not (+my/telegram-crew-live--on)) (+my/telegram-crew-live--end live))
     ((not (eq (+my/telegram-crew--agent-of (plist-get live :buffer)) (plist-get live :agent)))
      (+my/telegram-crew-live--end live (format "⏹ Its session ended at %s." (format-time-string "%H:%M"))))
     ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
      (plist-put live :timer (run-at-time 1 nil #'+my/telegram-crew-live--flush live)))
     ((not (plist-get live :message)) (+my/telegram-crew-live--post live))
     (t (let ((body (+my/telegram-crew-live--body live (plist-get live :agent))))
          (unless (equal body (plist-get live :body))
            (+my/telegram-crew-live--edit live body)))))))

(defun +my/telegram-crew-live--done (live)
  "LIVE's call answered: its turn changed meanwhile, updated again."
  (plist-put live :busy nil)
  (when (plist-get live :again)
    (plist-put live :again nil)
    (+my/telegram-crew-live--update live)))

(defun +my/telegram-crew-live--sending (live body)
  "LIVE's call on its way, showing BODY."
  (plist-put live :busy t)
  (plist-put live :sent (float-time))
  (plist-put live :body body))

(defun +my/telegram-crew-live--post (live)
  "LIVE posted in its agent's topic (made or reopened first; its General
when refused, or on demand while its thread is closed:
`+my/telegram--crew-where'), no notification: a reply to your message
when its turn is yours from there. Its id come after its turn ended:
deleted, or it says why. Not posted: again with the next change (its
topic refused, told: a new one then)."
  (let ((agent (plist-get live :agent)))
    (plist-put live :busy t)
    (+my/telegram--crew-where
     agent
     (lambda (where)
       (if (not (+my/telegram-crew-live--current-p live))
           (plist-put live :busy nil)
         (plist-put live :chat (plist-get where :chat))
         (plist-put live :thread (plist-get where :thread))
         (let* ((chat (plist-get where :chat))
                (thread (plist-get where :thread))
                (body (+my/telegram-crew-live--body live agent))
                (reply-to (+my/telegram-crew-talk-reply-to (plist-get live :buffer) chat thread)))
           (+my/telegram-crew-live--sending live body)
           (+my/telegram-bot--enqueue
            "sendMessage"
            (append (list :chat_id chat :text (+my/telegram-crew-live--text live body) :parse_mode "HTML"
                          :disable_notification t :link_preview_options '(:is_disabled t)
                          :reply_markup (+my/telegram-crew-live--keyboard live))
                    (and thread (list :message_thread_id thread))
                    (and reply-to (list :reply_parameters (list :message_id reply-to :allow_sending_without_reply t))))
            (lambda (answer)
              (if-let* ((id (plist-get (plist-get answer :result) :message_id)))
                  (progn (plist-put live :message id)
                         (when (plist-get live :ended)
                           (+my/telegram-crew-live--last live)))
                (plist-put live :body nil)
                (when (and thread (+my/telegram-bot--thread-refused-p answer))
                  (run-hook-with-args '+my/telegram-bot-group-thread-failed-functions
                                      chat thread (plist-get answer :description))))
              (+my/telegram-crew-live--done live)))))))))

(defun +my/telegram-crew-live--edit (live body)
  "LIVE edited to show BODY, its Stop button sent again (an edit without
it drops it). Not found (deleted in Telegram): no longer edited, not
posted again; \"not modified\": nothing to it; another error: tried again
with the next change."
  (+my/telegram-crew-live--sending live body)
  (+my/telegram-bot--enqueue
   "editMessageText"
   (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
         :text (+my/telegram-crew-live--text live body) :parse_mode "HTML"
         :link_preview_options '(:is_disabled t) :reply_markup (+my/telegram-crew-live--keyboard live))
   (lambda (answer)
     (cond ((or (plist-get answer :ok) (+my/telegram-crew-live--error answer "not modified")))
           ((+my/telegram-crew-live--error answer "not found\\|can't be edited\\|message_id_invalid")
            (plist-put live :gone t))
           (t (plist-put live :body nil)))
     (+my/telegram-crew-live--done live))))

;; ITS END
(defun +my/telegram-crew-live--last (live)
  "LIVE's last call, its turn over: deleted, or edited to say why it
stopped (its :status), its Stop button gone (not sent), no longer
updated."
  (if-let* ((status (plist-get live :status)))
      (+my/telegram-bot--enqueue
       "editMessageText"
       (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
             :text (+my/telegram-crew-live--text live (or (plist-get live :body) "") status)
             :parse_mode "HTML" :link_preview_options '(:is_disabled t))
       #'ignore)
    (+my/telegram-bot--enqueue "deleteMessage"
                               (list :chat_id (plist-get live :chat) :message_id (plist-get live :message))
                               #'ignore)))

(defun +my/telegram-crew-live--end (live &optional status)
  "LIVE's turn over: forgotten here, its edits cancelled; deleted (its
answer comes after it: crew-talk.el), or, with STATUS, saying it on top
of what it showed. Not posted yet: once it is. Deleted in Telegram:
nothing."
  (when (+my/telegram-crew-live--current-p live)
    (remhash (plist-get live :buffer) +my/telegram-crew-live--lives)
    (when (timerp (plist-get live :timer))
      (cancel-timer (plist-get live :timer))
      (plist-put live :timer nil))
    (plist-put live :ended t)
    (plist-put live :status status)
    (when (and (plist-get live :message) (not (plist-get live :gone)))
      (+my/telegram-crew-live--last live))
    (when (and (hash-table-empty-p +my/telegram-crew-live--lives) (timerp +my/telegram-crew-live--ticker))
      (cancel-timer +my/telegram-crew-live--ticker)
      (setq +my/telegram-crew-live--ticker nil))))

(defun +my/telegram-crew-live-end (buffer &optional status)
  "BUFFER's turn over: its live message deleted, or saying STATUS (see
`+my/telegram-crew-live--end')."
  (when-let* ((live (gethash buffer +my/telegram-crew-live--lives)))
    (+my/telegram-crew-live--end live status)))

(defun +my/telegram-crew-live--forget ()
  "Every live message forgotten here, none edited again."
  (dolist (live (hash-table-values +my/telegram-crew-live--lives))
    (when (timerp (plist-get live :timer)) (cancel-timer (plist-get live :timer))))
  (clrhash +my/telegram-crew-live--lives)
  (when (timerp +my/telegram-crew-live--ticker) (cancel-timer +my/telegram-crew-live--ticker))
  (setq +my/telegram-crew-live--ticker nil))

;; WHEN IT CHANGES
(defun +my/telegram-crew-live--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its live
message updated; its crew closed, or it left the crew, it says so."
  (when-let* ((live (+my/telegram-crew-live--of agent)))
    (let ((time (format-time-string "%H:%M")))
      (pcase what
        ((or 'panels 'canvas 'settings))
        ('closed (+my/telegram-crew-live--end live (format "⏹ Its crew closed in Emacs at %s." time)))
        ('forgotten (+my/telegram-crew-live--end live (format "👋 It left the crew at %s." time)))
        (_ (+my/telegram-crew-live--update live))))))

(defun +my/telegram-crew-live--state-h (agent old new)
  "AGENT now working, from OLD at rest (`agent-workspace-state-change-
functions'): a turn it started by itself (no prompt) gets its live
message too."
  (when (and (eq new 'working) (not (memq old '(working hand))))
    (when-let* ((buffer (agent-workspace-agent-buffer agent))
                ((buffer-live-p buffer)))
      (+my/telegram-crew-live-start buffer))))

(defun +my/telegram-crew-live--presence-h (_old new)
  "You away now (`+my/telegram-presence-change-functions'): each linked
crew's agent at work gets its turn's live message."
  (when (and (eq new 'away) (featurep 'agent-workspace-core))
    (dolist (link (+my/telegram-groups--read))
      (dolist (agent (agent-workspace-agents (car link)))
        (when-let* (((memq (agent-workspace-agent-state agent) '(working hand)))
                    (buffer (agent-workspace-agent-buffer agent))
                    ((buffer-live-p buffer)))
          (+my/telegram-crew-live-start buffer))))))

(defun +my/telegram-crew-live--unlinked-h (project _chat)
  "PROJECT's crew no longer linked: its live messages deleted."
  (dolist (live (hash-table-values +my/telegram-crew-live--lives))
    (when (equal (plist-get live :project) project)
      (+my/telegram-crew-live--end live))))

(defun +my/telegram-crew-live--quit-h ()
  "Emacs quitting: each live message says so, at once (not queued), Emacs
waiting `+my/telegram-crew-live--quit-wait' seconds at most for Telegram;
then forgotten."
  (setq +my/telegram-crew-live--quitting t)
  (condition-case nil
      (when (and (+my/telegram-bot-polling-p) (+my/telegram-bot-paired-p))
        (let ((end (+ (float-time) +my/telegram-crew-live--quit-wait))
              (status (format "⏹ Emacs closed at %s" (format-time-string "%H:%M")))
              (left 0))
          (dolist (live (hash-table-values +my/telegram-crew-live--lives))
            (when (and (plist-get live :message) (not (plist-get live :gone)))
              (cl-incf left)
              (+my/telegram-bot-call
               "editMessageText"
               (list :chat_id (plist-get live :chat) :message_id (plist-get live :message)
                     :text (+my/telegram-crew-live--text live (or (plist-get live :body) "") status)
                     :parse_mode "HTML" :link_preview_options '(:is_disabled t))
               (lambda (_answer) (cl-decf left)))))
          (while (and (> left 0) (< (float-time) end))
            (accept-process-output nil 0.05))))
    ;; Quitting goes on whatever happens.
    ((error quit) nil))
  (+my/telegram-crew-live--forget))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-live--change-h)
(add-hook 'agent-workspace-state-change-functions #'+my/telegram-crew-live--state-h)
(add-hook '+my/telegram-presence-change-functions #'+my/telegram-crew-live--presence-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-live--unlinked-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-live--forget)
;; Before the crews close (agent-workspace's own, as Emacs quits): their
;; agents' live messages say Emacs closed, not their crew.
(add-hook 'kill-emacs-hook #'+my/telegram-crew-live--quit-h -90)
