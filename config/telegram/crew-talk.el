;;; $DOOMDIR/config/telegram/crew-talk.el -*- lexical-binding: t; -*-
;; Talking to a crew in its group (config/telegram.el, A CREW'S GROUP).
;; Loaded from config/telegram.el.
;;
;; YOU TO AN AGENT: what you write in an agent's topic goes to it, the way
;; the crew's room sends yours (agent-workspace-send: its prompt, queued
;; while it works), the room saying it's from Telegram; a 👀 on your
;; message says it went, else the bot says why not (the agent asleep, gone
;; from the crew, the crew not open in Emacs). In General, the room's own
;; rules: #ada, #builder (the first free one), #all (those awake). A reply
;; to an agent's message anywhere in the group: to that agent. Heard
;; whatever your presence: linking the group was your consent. Only text:
;; anything else said so. `+my/telegram-crew-sent-functions' told of each
;; message that went.
;;
;; YOUR ANSWER: while an agent's hand is raised for a question in its
;; session (Claude Code's AskUserQuestion), what you write in its topic, or
;; a reply to its message (its hand's: that hand alone), is its answer, in
;; your own words (config/telegram/crews.el), never a prompt queued behind
;; the turn waiting on it: a 👀 on it, its hand's message settled, the rest
;; of its turn answering you there. One your words can't answer (several
;; questions, another kind of field): said, to answer it in Emacs; nothing
;; sent. #name in General keeps the room's rules: a prompt.
;;
;; AN AGENT TO YOU: while you're away, each turn of a linked crew's agent,
;; whoever started it (you, a loop, an issue handed on, another agent),
;; answers you in its topic: what it said after its last tool call, in
;; full (long ones in several messages); stopped (cancelled, an error),
;; said. A turn you started from Telegram answers you there whatever your
;; presence, its raised hands too (config/telegram/crews.el). While the
;; bot's queue is long (`+my/telegram-crew-backlog'), an agent's answers
;; wait and go together. A reply to one goes to its agent.
;;
;; /RESET, /STOP: in an agent's topic, that agent; anywhere, /reset NAME.
;; /reset starts it fresh, through its crew (agent-workspace-restart, the
;; crew app's r: its worktree, branch and issue kept, the room told), asked
;; first (its conversation lost); /stop interrupts its turn, its context
;; kept.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace--recipients "agent-workspace-room")
(declare-function agent-workspace-send "agent-workspace-session")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function agent-workspace-buffer-agent "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-shell-subscribe-to "agent-shell")

(defvar +my/telegram-crew-sent-functions nil
  "Functions called with (AGENT TEXT) for each message of yours from
Telegram that went to AGENT (sent, or queued while it works).")

;; A NEW TOPIC
(defun +my/telegram-crew-talk--intro-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT: what it's for, its first line."
  (+my/telegram-bot-send (format "Write here to talk to %s (%s)." (agent-workspace-agent-name agent)
                                 (agent-workspace-agent-role agent))
                         :chat chat :thread thread))

(add-hook '+my/telegram-crew-topic-made-functions #'+my/telegram-crew-talk--intro-h)

;; YOU TO AN AGENT
(defun +my/telegram-crew-talk--about (chat thread)
  "What your message in topic THREAD of linked group CHAT is about
\(`+my/telegram-bot-group-thread-about-function'): a message there waiting
for a text, what it's about; else its agent, (:agent AGENT), or
\(:gone NAME) for one no longer in the crew; nil for a topic that's no
agent's."
  (if-let* ((waiting (+my/telegram-bot-waiting-text thread chat)))
      (plist-get (gethash waiting +my/telegram-bot--handles) :about)
    (let ((agent (+my/telegram-crew-topic-agent chat thread)))
      (cond ((stringp agent) (list :gone agent))
            (agent (list :agent agent))))))

(setq +my/telegram-bot-group-thread-about-function #'+my/telegram-crew-talk--about)

(defun +my/telegram-crew-talk--send (project agents text)
  "TEXT from you to AGENTS of PROJECT's crew, as the room sends yours; the
room told, from Telegram. ((AGENT . HOW)...): HOW `sent', `queued', or
why not (a string)."
  (let ((how (mapcar (lambda (agent)
                       ;; Expected before it's sent: agent-shell submits it
                       ;; within the call, its turn starting there.
                       (+my/telegram-crew-talk--expect agent text)
                       (cons agent (condition-case err
                                       (agent-workspace-send agent text :submit t)
                                     (user-error
                                      (+my/telegram-crew-talk--expect agent text 'forget)
                                      (error-message-string err)))))
                     agents)))
    (let ((queued (seq-filter (lambda (entry) (eq (cdr entry) 'queued)) how))
          (failed (seq-filter (lambda (entry) (stringp (cdr entry))) how)))
      (agent-workspace-room-post
       project :kind 'you
       :to (if (cdr agents) "all" (agent-workspace-agent-name (car agents)))
       :text (concat text "  (from Telegram"
                     (if queued (format "; queued for %s: busy"
                                        (mapconcat (lambda (entry) (agent-workspace-agent-name (car entry))) queued ", "))
                       "")
                     (if failed (format "; not sent: %s" (mapconcat #'cdr failed "; ")) "")
                     ")")))
    (dolist (entry how)
      (unless (stringp (cdr entry))
        (run-hook-with-args '+my/telegram-crew-sent-functions (car entry) text)))
    how))

(defun +my/telegram-crew-talk--to (message project agents text)
  "Your MESSAGE's TEXT to AGENTS of PROJECT's crew: a 👀 on it once one got
it; those it didn't reach, said."
  (let* ((how (+my/telegram-crew-talk--send project agents text))
         (failed (seq-filter (lambda (entry) (stringp (cdr entry))) how)))
    (when (seq-some (lambda (entry) (not (stringp (cdr entry)))) how)
      (+my/telegram-bot-react message "👀"))
    (when failed
      (+my/telegram-bot-say (format "Not sent: %s." (mapconcat #'cdr failed "; "))))))

(defun +my/telegram-crew-talk--answer (message agent text &optional key)
  "Your MESSAGE's TEXT to AGENT, its hand raised for a question in its
session: its answer, never a prompt (`+my/telegram--hand-answer-text',
only its hand KEY's if given); a 👀 on it, the rest of its turn answering
you in its topic. Nil if answered, else why not: nothing sent."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (+my/telegram--hand-takes-text-p agent))
        (format "Not sent: %s asks something your words can't answer from here. Answer it %s."
                name (if (+my/telegram--hand-buttons-p agent) "with its buttons, or in Emacs" "in Emacs"))
      (condition-case err
          (progn
            (+my/telegram--hand-answer-text agent text key)
            (+my/telegram-bot-react message "👀")
            (+my/telegram-crew-talk--yours agent)
            nil)
        (user-error (format "Not sent: %s." (error-message-string err)))))))

(defun +my/telegram-crew-talk--message-h (message about)
  "Your MESSAGE in a linked group, ABOUT what (an agent, from its topic or
the message it replies to): to that agent; in General, the room's rules
\(#name, #role, #all). Non-nil if taken (`+my/telegram-bot-message-
functions'); a reply to cmd/telegram's question or the like left to
theirs."
  (when-let* ((chat (plist-get (plist-get message :chat) :id))
              (project (+my/telegram-group-crew chat)))
    (let* ((thread (plist-get message :message_thread_id))
           (about (or about (and thread (+my/telegram-crew-talk--about chat thread))))
           (text (string-trim (or (plist-get message :text) "")))
           (crew (+my/telegram-crew-name project)))
      (unless (or (plist-member about :agent-ask) (plist-member about :question)
                  ;; A command no one took: the bot says it doesn't know it.
                  (string-prefix-p "/" text))
        (cond
         ((not (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))
          (+my/telegram-bot-say (format "%s isn't open in Emacs: open it (SPC o w in its project), then write again." crew)))
         ((string-empty-p text)
          (+my/telegram-bot-say "Only text reaches your agents here."))
         ((plist-member about :gone)
          (+my/telegram-bot-say (format "%s is no longer in %s." (plist-get about :gone) crew)))
         ((and (plist-get about :agent) (+my/telegram--hand-question-p (plist-get about :agent)))
          (when-let* ((why (+my/telegram-crew-talk--answer message (plist-get about :agent) text (plist-get about :hand))))
            (+my/telegram-bot-say why)))
         ((plist-get about :agent)
          (+my/telegram-crew-talk--to message project (list (plist-get about :agent)) text))
         ((and (not thread) (string-prefix-p "#" text))
          (pcase-let ((`(,agents . ,rest) (agent-workspace--recipients project text)))
            (cond ((not agents) (+my/telegram-bot-say (format "%s." rest)))
                  ((string-empty-p (string-trim rest)) (+my/telegram-bot-say "Say what, after the name."))
                  (t (+my/telegram-crew-talk--to message project agents rest)))))
         (t (+my/telegram-bot-say "To reach an agent, write in its topic, or here start with #name, #role or #all.")))
        t))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-talk--message-h -10)

;; AN AGENT TO YOU
(defvar-local +my/telegram-crew--asked nil
  "Your Telegram messages to this crew agent's session not submitted yet,
oldest first.")
(defvar-local +my/telegram-crew--from-telegram nil
  "Non-nil while this session's turn is one you started from Telegram.")
(defvar-local +my/telegram-crew--turn nil
  "While this session's turn runs: what it said, a part per tool call, the
latest first.")

(defvar +my/telegram-crew-talk--outbox nil
  "Answers waiting to go: ((AGENT . TEXTS)...), the oldest first.")
(defvar +my/telegram-crew-talk--outbox-timer nil "The outbox's next look.")

(defun +my/telegram-crew--agent-of (buffer)
  "The crew agent whose session BUFFER is, its crew linked; else nil."
  (when-let* (((featurep 'agent-workspace-core))
              ((buffer-live-p buffer))
              (agent (agent-workspace-buffer-agent buffer))
              ((eq (agent-workspace-agent-buffer agent) buffer))
              ((+my/telegram-group (agent-workspace-agent-project agent))))
    agent))

(defun +my/telegram-crew-from-telegram-p (agent)
  "Non-nil if AGENT's turn now is one you started from Telegram."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (and (buffer-live-p buffer) (buffer-local-value '+my/telegram-crew--from-telegram buffer))))

(defun +my/telegram-crew-talk--yours (agent)
  "AGENT's turn now yours from Telegram (its question answered there): it
answers you there."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer (setq +my/telegram-crew--from-telegram t)))))

(defun +my/telegram-crew-talk--expect (agent text &optional forget)
  "TEXT about to go to AGENT from Telegram: the turn it starts answers you
there (kept before it's sent: agent-shell submits it, and the turn starts,
within the send). FORGET: it didn't go, no longer expected."
  (let ((buffer (agent-workspace-agent-buffer agent))
        (text (string-trim text)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq +my/telegram-crew--asked
              (if forget
                  (remove text +my/telegram-crew--asked)
                (append +my/telegram-crew--asked (list text))))))))

(defun +my/telegram-crew-talk--submitted (buffer event)
  "BUFFER's session got a prompt (EVENT): a new turn, yours from Telegram
if it's one of those asked."
  (with-current-buffer buffer
    (let* ((prompt (string-trim (or (map-nested-elt event '(:data :prompt)) "")))
           (asked (seq-find (lambda (text) (string-search text prompt)) +my/telegram-crew--asked)))
      (setq +my/telegram-crew--asked (remove asked +my/telegram-crew--asked)
            +my/telegram-crew--from-telegram (and asked t)
            +my/telegram-crew--turn (list "")))))

(defun +my/telegram-crew-talk--chunk (buffer event)
  "A piece of BUFFER's session's answer (EVENT): kept."
  (with-current-buffer buffer
    (let ((text (map-nested-elt event '(:data :text-chunk))))
      (when (stringp text)
        (unless +my/telegram-crew--turn (setq +my/telegram-crew--turn (list "")))
        (setcar +my/telegram-crew--turn (concat (car +my/telegram-crew--turn) text))))))

(defun +my/telegram-crew-talk--tool (buffer _event)
  "BUFFER's session runs a tool: what it says next is a new part."
  (with-current-buffer buffer
    (when (and +my/telegram-crew--turn (not (string-empty-p (string-trim (car +my/telegram-crew--turn)))))
      (push "" +my/telegram-crew--turn))))

(defun +my/telegram-crew-talk--stopped (reason)
  "What a turn's stop REASON (agent-shell's) says, or nil: it ended well."
  (pcase reason
    ((or 'nil "end_turn") nil)
    ("cancelled" "Cancelled.")
    ("max_tokens" "Stopped: the answer was too long.")
    ("max_turn_requests" "Stopped: too many steps.")
    ("refusal" "Stopped: it refused.")
    (_ (format "Stopped (%s)." reason))))

(defun +my/telegram-crew-talk--ended (buffer text)
  "BUFFER's turn ended, TEXT what it says: to you in its agent's topic, if
you're away or it was yours from Telegram; the turn forgotten."
  (with-current-buffer buffer
    (let ((from-telegram +my/telegram-crew--from-telegram))
      (setq +my/telegram-crew--turn nil
            +my/telegram-crew--from-telegram nil)
      (when-let* ((agent (+my/telegram-crew--agent-of buffer))
                  ((+my/telegram-bot-paired-p))
                  ((or from-telegram (and (fboundp '+my/presence) (eq (+my/presence) 'away)))))
        (+my/telegram-crew-talk--post agent text)))))

(defun +my/telegram-crew-talk--done (buffer event)
  "BUFFER's session's turn ended (EVENT): its last part, or why it stopped."
  (with-current-buffer buffer
    (let ((said (seq-find (lambda (part) (not (string-empty-p part)))
                          (mapcar #'string-trim +my/telegram-crew--turn)))
          (stopped (+my/telegram-crew-talk--stopped (map-nested-elt event '(:data :stop-reason)))))
      (+my/telegram-crew-talk--ended
       buffer (cond ((and said stopped) (format "%s\n\n%s" said stopped))
                    (said)
                    (stopped)
                    (t "Done (it said nothing)."))))))

(defun +my/telegram-crew-talk--failed (buffer event)
  "BUFFER's session stopped on an error (EVENT), in a turn: said."
  (when (buffer-local-value '+my/telegram-crew--turn buffer)
    (let ((message (map-nested-elt event '(:data :message))))
      (+my/telegram-crew-talk--ended
       buffer (if (and (stringp message) (not (string-empty-p (string-trim message))))
                  (format "Stopped on an error: %s" (car (split-string (string-trim message) "\n")))
                "Stopped on an error.")))))

(defun +my/telegram-crew-talk--watch-h ()
  "A new session: its turns watched, for a crew agent's answers."
  (let ((buffer (current-buffer)))
    (condition-case err
        (dolist (watch `((input-submitted . +my/telegram-crew-talk--submitted)
                         (agent-message-chunk . +my/telegram-crew-talk--chunk)
                         (tool-call-update . +my/telegram-crew-talk--tool)
                         (turn-complete . +my/telegram-crew-talk--done)
                         (error . +my/telegram-crew-talk--failed)))
          (let ((handler (cdr watch)))
            (agent-shell-subscribe-to :shell-buffer buffer :event (car watch)
                                      :on-event (lambda (event)
                                                  (when (+my/telegram-crew--agent-of buffer)
                                                    (funcall handler buffer event))))))
      (error (message "Telegram: %s's answers won't reach its crew's group (%s)"
                      (buffer-name buffer) (error-message-string err))))))

(add-hook 'agent-shell-mode-hook #'+my/telegram-crew-talk--watch-h)

;; THE OUTBOX
(defun +my/telegram-crew-talk--post (agent text)
  "AGENT's answer TEXT to go to its topic: at once, or with its others
while the bot's queue is long."
  (if-let* ((entry (assq agent +my/telegram-crew-talk--outbox)))
      (setcdr entry (append (cdr entry) (list text)))
    (setq +my/telegram-crew-talk--outbox (append +my/telegram-crew-talk--outbox (list (list agent text)))))
  (unless +my/telegram-crew-talk--outbox-timer
    (setq +my/telegram-crew-talk--outbox-timer (run-at-time 0 nil #'+my/telegram-crew-talk--flush))))

(defun +my/telegram-crew-talk--flush ()
  "The outbox sent, each agent's answers together; while the bot's queue
is longer than `+my/telegram-crew-backlog', a second later."
  (setq +my/telegram-crew-talk--outbox-timer nil)
  (cond
   ((null +my/telegram-crew-talk--outbox))
   ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
    (setq +my/telegram-crew-talk--outbox-timer (run-at-time 1 nil #'+my/telegram-crew-talk--flush)))
   (t
    (let ((outbox +my/telegram-crew-talk--outbox))
      (setq +my/telegram-crew-talk--outbox nil)
      (pcase-dolist (`(,agent . ,texts) outbox)
        (let ((text (string-join texts "\n\n· · ·\n\n")))
          (+my/telegram--crew-where
           agent (lambda (where)
                   (apply #'+my/telegram-bot-send text
                          :about (list :agent agent)
                          :open (+my/telegram--agent-open agent)
                          where)))))))))

;; /RESET, /STOP
(declare-function agent-workspace-restart "agent-workspace-core")
(declare-function agent-workspace-interrupt "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")

(defun +my/telegram-crew-talk--command-agent (message name)
  "The agent a /reset or /stop in MESSAGE is for: NAME's, else its topic's.
The agent, or why not (a string)."
  (let* ((chat (plist-get (plist-get message :chat) :id))
         (thread (plist-get message :message_thread_id))
         (project (+my/telegram-group-crew chat))
         (crew (+my/telegram-crew-name project))
         (agent (cond ((not (string-empty-p name))
                       (and (featurep 'agent-workspace-core) (agent-workspace-agent name project)))
                      (thread (+my/telegram-crew-topic-agent chat thread)))))
    (cond ((not (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))
           (format "%s isn't open in Emacs: open it (SPC o w in its project) first." crew))
          ((stringp agent) (format "%s is no longer in %s." agent crew))
          (agent)
          ((not (string-empty-p name)) (format "No agent %s in %s." name crew))
          (t "Say which: send it in the agent's topic, or add its name (/reset ada)."))))

(defun +my/telegram-crew-talk--reset (agent)
  "Ask whether to start AGENT fresh; Reset: started again (its turn
stopped if it was working), said."
  (let ((name (agent-workspace-agent-name agent))
        handle)
    (setq handle
          (+my/telegram-bot-send
           (format "Reset %s? Its conversation is lost; its worktree, branch and issue stay." name)
           ;; Where you wrote: its topic, or General.
           :chat +my/telegram-bot--reply-chat
           :buttons '((("Reset" . reset) ("Cancel" . cancel)))
           :callback
           (lambda (value _about)
             (if (eq value 'cancel)
                 (+my/telegram-bot-settled handle "Not reset")
               (let ((working (memq (agent-workspace-agent-state agent) '(working hand))))
                 (condition-case err
                     (progn (agent-workspace-restart agent)
                            (+my/telegram-bot-settled
                             handle (format "%s started again, fresh%s" name
                                            (if working " (its turn stopped)" ""))))
                   (user-error (+my/telegram-bot-settled
                                handle (format "Not reset: %s" (error-message-string err))))))))))))

(defun +my/telegram-crew-talk--stop (agent)
  "Stop AGENT's turn, its context kept; not working: said."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (memq (agent-workspace-agent-state agent) '(working hand)))
        (+my/telegram-bot-say (format "%s isn't working: nothing to stop." name))
      (condition-case err
          (progn (agent-workspace-interrupt agent)
                 (+my/telegram-bot-say (format "Stopped %s's turn: its context is kept." name)))
        (user-error (+my/telegram-bot-say (format "Not stopped: %s" (error-message-string err))))))))

(defun +my/telegram-crew-talk--command-h (message &optional _about)
  "Your MESSAGE, /reset or /stop (an agent's name after it, or none in its
topic): done in a linked group, else where to send it said. Non-nil if it
was one (`+my/telegram-bot-message-functions', before the others)."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match "\\`/\\(reset\\|stop\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+#?\\([^[:space:]]+\\)\\)?\\s-*\\'" text)
      (let ((command (match-string 1 text))
            (name (or (match-string 2 text) "")))
        (if (not (+my/telegram-group-crew (plist-get (plist-get message :chat) :id)))
            (+my/telegram-bot-say (format "Send /%s in an agent's topic, in its crew's group." command))
          (let ((agent (+my/telegram-crew-talk--command-agent message name)))
            (cond ((stringp agent) (+my/telegram-bot-say agent))
                  ((equal command "reset") (+my/telegram-crew-talk--reset agent))
                  (t (+my/telegram-crew-talk--stop agent))))))
      t)))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-talk--command-h -55)
