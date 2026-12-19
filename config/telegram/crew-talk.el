;;; $DOOMDIR/config/telegram/crew-talk.el -*- lexical-binding: t; -*-
;; Talking to a crew in its group (config/telegram.el, A CREW'S GROUP).
;; Loaded from config/telegram.el.
;;
;; YOU TO AN AGENT: what you write in an agent's topic goes to it, the way
;; the crew's room sends yours (agent-workspace-send: its prompt, queued
;; while it works), starting with [Telegram] (its answer read on a phone:
;; written short, config/telegram/agent.el; a command for it, /compact, as
;; it is), the room saying it's from Telegram, unmarked; a 👀 on your
;; message says it went, else the bot says why not (the agent asleep, gone
;; from the crew, the crew not open in Emacs). In General (and the Agents
;; and Monitors topics, config/telegram/crew-listing.el), the room's own
;; rules: #ada, #builder (the first free one), #all (those awake). A reply
;; to an agent's message anywhere in the group (its message in the Agents
;; topic too): to that agent. In the Requests topic (crew-requests.el), a
;; reply to a request answers it; anything else there says so; in the
;; Issues topic (crew-issues.el), how to see an issue; in the Pulse topic
;; (crew-pulse.el), how to see the pulse. Heard whatever your presence: linking the
;; group was your consent. Only text: anything else said so. `+my/telegram-crew-sent-functions' told of each
;; message that went.
;;
;; YOUR ANSWER: while an agent's hand is raised for a question in its
;; session (Claude Code's AskUserQuestion), what you write in its topic, or
;; a reply to its message (its hand's: that hand alone), is its answer, in
;; your own words (config/telegram/crews.el), never a prompt queued behind
;; the turn waiting on it: a 👀 on it, its hand's message settled, the rest
;; of its turn answering you there. Several questions (config/telegram/
;; crew-questions.el): a reply to one of them is your words for it, kept
;; until you Submit them all, a ✍ on it; written in its topic without
;; replying, said how. One your words can't answer (a select with no free
;; answer, another kind of field): said, to answer it with its buttons or
;; in Emacs; nothing sent. #name in General keeps the room's rules: a
;; prompt.
;;
;; AN AGENT TO YOU: while you're away, each turn of a linked crew's agent,
;; whoever started it (you, a loop, an issue handed on, another agent),
;; answers you in its topic: what it said after its last tool call, in
;; short (`+my/telegram-crew-forward-brief'): its first paragraph, cut at
;; a sentence's end if long, a More button under it sending the rest as a
;; reply to it (in several messages if long), then gone; stopped
;; (cancelled, an error), said under it. A turn you started from Telegram
;; answers you there whatever your presence, in full, its raised hands too
;; (config/telegram/crews.el), its answer a reply to your message (when
;; you wrote in its topic), so your phone notifies. One that ends with its
;; agent waiting on its background work (agent-workspace's waiting: "I'll
;; pick it up when it finishes"): the turn it starts by itself when that
;; work ends is yours from Telegram too, its answer a reply to the same
;; message, and so on, until a turn ends at rest or a prompt not from
;; Telegram (yours from Emacs) starts one. While the turn runs, a live
;; message there says what it's doing, deleted as its answer comes
;; (config/telegram/crew-live.el). An agent without a thread of its own
;; (`+my/telegram-crew-thread-open-p'): a turn not yours from Telegram has no
;; live message, its answer kept on its message in the Agents topic
;; instead, whatever your presence (config/telegram/crew-agents.el).
;; While the bot's queue is long (`+my/telegram-crew-backlog'), an agent's
;; answers wait and go together (those to one message of yours), each in
;; short on its own, their rests behind one More. A reply to one goes to
;; its agent.
;;
;; Commands for an agent (/sleep, /reset...): config/telegram/
;; crew-commands.el.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace--recipients "agent-workspace-room")
(declare-function agent-workspace-send "agent-workspace-session")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function agent-workspace-buffer-agent "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function +my/telegram-crew-listing-topic-p "crew-listing")
(declare-function +my/telegram-crew-agents-about "crew-agents")
(declare-function +my/telegram-crew-agents-answer "crew-agents")
(declare-function agent-shell-subscribe-to "agent-shell")

(defvar +my/telegram-crew-sent-functions nil
  "Functions called with (AGENT TEXT) for each message of yours from
Telegram that went to AGENT (sent, or queued while it works).")

;; A NEW TOPIC
(defun +my/telegram-crew-talk--intro-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT: what it's for, its first line.
A thread opened on demand: its own (config/telegram/crew-threads.el)."
  (when (+my/telegram-crew-own-topic-p agent)
    (+my/telegram-bot-send (format "Write here to talk to %s (%s)." (agent-workspace-agent-name agent)
                                   (agent-workspace-agent-role agent))
                           :chat chat :thread thread)))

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

(defconst +my/telegram-crew-talk-mark "[Telegram] "
  "What starts your text from Telegram as an agent gets it: the agent knows
you read its answer on a phone (`+my/telegram-agent-context'). A command
for the agent (#ada /compact in General) goes as it is.")

(defun +my/telegram-crew-talk--send (project agents text &optional message)
  "TEXT from you to AGENTS of PROJECT's crew, as the room sends yours,
marked (`+my/telegram-crew-talk-mark'); the room told, from Telegram,
unmarked. MESSAGE: yours it's in (Telegram's), its turn's live message
and answer replies to it. ((AGENT . HOW)...): HOW `sent', `queued', or
why not (a string)."
  (let* ((marked (if (string-prefix-p "/" text) text (concat +my/telegram-crew-talk-mark text)))
         (how (mapcar (lambda (agent)
                        ;; Expected before it's sent: agent-shell submits it
                        ;; within the call, its turn starting there.
                        (let ((asked (+my/telegram-crew-talk--expect agent marked message)))
                          (cons agent (condition-case err
                                          (agent-workspace-send agent marked :submit t)
                                        (user-error
                                         (+my/telegram-crew-talk--forget agent asked)
                                         (error-message-string err))))))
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
  (let* ((how (+my/telegram-crew-talk--send project agents text message))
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
    (cond
     ((+my/telegram--questions-not-sent agent))
     ((not (+my/telegram--hand-takes-text-p agent))
      (format "Not sent: %s asks something your words can't answer from here. Answer it %s."
              name (if (+my/telegram--hand-buttons-p agent) "with its buttons, or in Emacs" "in Emacs")))
     (t
      (condition-case err
          (progn
            (+my/telegram--hand-answer-text agent text key)
            (+my/telegram-bot-react message "👀")
            (+my/telegram-crew-talk--yours agent message)
            nil)
        (user-error (format "Not sent: %s." (error-message-string err))))))))

(defun +my/telegram-crew-talk--message-h (message about)
  "Your MESSAGE in a linked group, ABOUT what (an agent, from its topic or
the message it replies to): to that agent; in General, the room's rules
\(#name, #role, #all). Non-nil if taken (`+my/telegram-bot-message-
functions'); a reply to cmd/telegram's question or the like left to
theirs."
  (when-let* ((chat (plist-get (plist-get message :chat) :id))
              (project (+my/telegram-group-crew chat)))
    (let* ((thread (plist-get message :message_thread_id))
           (about (or about
                      (and thread (+my/telegram-crew-talk--about chat thread))
                      ;; A reply to an agent's message in the Agents topic.
                      (+my/telegram-crew-agents-about chat (+my/telegram-bot--replied message))))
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
         ;; A reply to one of a hand's several questions: your words for it.
         ((and (plist-get about :agent) (plist-get about :hand-question))
          (if-let* ((why (+my/telegram--question-words (plist-get about :agent) about text)))
              (+my/telegram-bot-say why)
            (+my/telegram-bot-react message "✍")))
         ((and (plist-get about :agent) (or (+my/telegram--hand-question-p (plist-get about :agent))
                                            (+my/telegram--hand-questions-sent (plist-get about :agent))))
          (when-let* ((why (+my/telegram-crew-talk--answer message (plist-get about :agent) text (plist-get about :hand))))
            (+my/telegram-bot-say why)))
         ((plist-get about :agent)
          (+my/telegram-crew-talk--to message project (list (plist-get about :agent)) text))
         ((and (or (not thread) (+my/telegram-crew-listing-topic-p chat thread)) (string-prefix-p "#" text))
          (pcase-let ((`(,agents . ,rest) (agent-workspace--recipients project text)))
            (cond ((not agents) (+my/telegram-bot-say (format "%s." rest)))
                  ((string-empty-p (string-trim rest)) (+my/telegram-bot-say "Say what, after the name."))
                  (t (+my/telegram-crew-talk--to message project agents rest)))))
         ((+my/telegram-crew-listing-topic-p chat thread 'requests)
          (+my/telegram-bot-say "To answer a request, reply to it. To reach an agent, start with #name, #role or #all."))
         ((+my/telegram-crew-listing-topic-p chat thread 'issues)
          (+my/telegram-bot-say "To see an issue in full, press its button, or send /show ID. To reach an agent, start with #name, #role or #all."))
         ((+my/telegram-crew-listing-topic-p chat thread 'pulse)
          (+my/telegram-bot-say "This topic is the crew's pulse: /pulse sends it now, as new messages. To reach an agent, start with #name, #role or #all."))
         (t (+my/telegram-bot-say "To reach an agent, write in its topic, or here start with #name, #role or #all.")))
        t))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-talk--message-h -10)

;; AN AGENT TO YOU
(defvar-local +my/telegram-crew--asked nil
  "Your Telegram messages to this crew agent's session not submitted yet,
oldest first: (:text TEXT :chat ID :thread ID :message ID), the last
three your message's (nil: none, a voice note's text...).")
(defvar-local +my/telegram-crew--from-telegram nil
  "Non-nil while this session's turn is one you started from Telegram.")
(defvar-local +my/telegram-crew--prompt nil
  "While this session's turn is one you started from Telegram: the
message of yours that started it, as `+my/telegram-crew--asked' keeps it.")
(defvar-local +my/telegram-crew--carried nil
  "After a turn you started from Telegram, until the next one starts:
\(:prompt PROMPT :waiting WAITING), PROMPT its `+my/telegram-crew--prompt',
WAITING non-nil once its agent waits on its background work: the turn it
starts by itself then is yours from Telegram too.")
(defvar-local +my/telegram-crew--turn nil
  "While this session's turn runs: what it said, a part per tool call, the
latest first.")

(defvar +my/telegram-crew-talk--outbox nil
  "Answers waiting to go: ((AGENT PROMPT . TEXTS)...), the oldest first,
PROMPT your message they reply to (`+my/telegram-crew--asked''s), or
nil.")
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

(defun +my/telegram-crew-talk--yours (agent message)
  "AGENT's turn now yours from Telegram (its question answered there, in
your MESSAGE): it answers you there, a reply to MESSAGE; its live message
now, if it had none."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq +my/telegram-crew--from-telegram t
              +my/telegram-crew--prompt (list :chat (plist-get (plist-get message :chat) :id)
                                              :thread (plist-get message :message_thread_id)
                                              :message (plist-get message :message_id))))
      (+my/telegram-crew-live-start buffer))))

(defun +my/telegram-crew-talk--expect (agent text &optional message)
  "TEXT about to go to AGENT from Telegram, in your MESSAGE (Telegram's, if
any): the turn it starts answers you there (kept before it's sent:
agent-shell submits it, and the turn starts, within the send). What's
kept, for `+my/telegram-crew-talk--forget'."
  (let ((buffer (agent-workspace-agent-buffer agent))
        (asked (list :text (string-trim text)
                     :chat (plist-get (plist-get message :chat) :id)
                     :thread (plist-get message :message_thread_id)
                     :message (plist-get message :message_id))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq +my/telegram-crew--asked (append +my/telegram-crew--asked (list asked)))))
    asked))

(defun +my/telegram-crew-talk--forget (agent asked)
  "ASKED (`+my/telegram-crew-talk--expect''s) didn't go to AGENT: no
longer expected."
  (let ((buffer (agent-workspace-agent-buffer agent)))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (setq +my/telegram-crew--asked (delq asked +my/telegram-crew--asked))))))

(defun +my/telegram-crew-talk-answers-p (buffer)
  "Non-nil if BUFFER's turn answers you in Telegram: a crew agent's, its
crew linked, the bot paired; yours from Telegram, or you away and its
agent with a thread of its own (`+my/telegram-crew-thread-open-p')."
  (when-let* ((agent (+my/telegram-crew--agent-of buffer)))
    (and (+my/telegram-bot-paired-p)
         (or (buffer-local-value '+my/telegram-crew--from-telegram buffer)
             (and (fboundp '+my/presence) (eq (+my/presence) 'away)
                  (+my/telegram-crew-thread-open-p agent))))))

(defun +my/telegram-crew-talk--reply-to (prompt chat thread)
  "The id of your message PROMPT (`+my/telegram-crew--asked''s) if it's in
topic THREAD of CHAT, where a reply goes; else nil (a reply is right
under it, in its topic)."
  (and prompt (equal (plist-get prompt :chat) chat) (eql (plist-get prompt :thread) thread)
       (plist-get prompt :message)))

(defun +my/telegram-crew-talk-reply-to (buffer chat thread)
  "The id of your message that started BUFFER's turn, if it's in topic
THREAD of CHAT; else nil."
  (+my/telegram-crew-talk--reply-to (buffer-local-value '+my/telegram-crew--prompt buffer) chat thread))

(defun +my/telegram-crew-talk--submitted (buffer event)
  "BUFFER's session got a prompt (EVENT): a new turn, yours from Telegram
if it's one of those asked; its live message, if it answers you there."
  (with-current-buffer buffer
    (let* ((prompt (string-trim (or (map-nested-elt event '(:data :prompt)) "")))
           (asked (seq-find (lambda (entry) (string-search (plist-get entry :text) prompt)) +my/telegram-crew--asked)))
      (setq +my/telegram-crew--asked (delq asked +my/telegram-crew--asked)
            +my/telegram-crew--from-telegram (and asked t)
            +my/telegram-crew--prompt asked
            +my/telegram-crew--carried nil
            +my/telegram-crew--turn (list ""))))
  (+my/telegram-crew-live-start buffer))

(defun +my/telegram-crew-talk--carry (buffer)
  "An update of BUFFER's session, its agent working: if no prompt started
its turn since the last one's end, it started it by itself. After a turn
of yours from Telegram that left it waiting on its background work, yours
from Telegram too, a reply to the same message of yours, its live message
posted; after any other, nothing carried. Late updates of a turn come at
rest: nothing."
  (when-let* ((carried (buffer-local-value '+my/telegram-crew--carried buffer))
              (agent (+my/telegram-crew--agent-of buffer))
              ((eq (agent-workspace-agent-state agent) 'working)))
    (with-current-buffer buffer
      (setq +my/telegram-crew--carried nil)
      (when (plist-get carried :waiting)
        (setq +my/telegram-crew--from-telegram t
              +my/telegram-crew--prompt (plist-get carried :prompt))))
    (when (plist-get carried :waiting)
      (+my/telegram-crew-live-start buffer))))

(defun +my/telegram-crew-talk--state-h (agent _old new)
  "AGENT now in NEW (`agent-workspace-state-change-functions'): waiting on
its background work after a turn of yours from Telegram, the turn it
starts by itself when that work ends carries it on."
  (when-let* (((eq new 'waiting))
              (buffer (agent-workspace-agent-buffer agent))
              ((buffer-live-p buffer))
              (carried (buffer-local-value '+my/telegram-crew--carried buffer)))
    (plist-put carried :waiting t)))

(add-hook 'agent-workspace-state-change-functions #'+my/telegram-crew-talk--state-h)

(defun +my/telegram-crew-talk--chunk (buffer event)
  "A piece of BUFFER's session's answer (EVENT): kept."
  (+my/telegram-crew-talk--carry buffer)
  (with-current-buffer buffer
    (let ((text (map-nested-elt event '(:data :text-chunk))))
      (when (stringp text)
        (unless +my/telegram-crew--turn (setq +my/telegram-crew--turn (list "")))
        (setcar +my/telegram-crew--turn (concat (car +my/telegram-crew--turn) text))))))

(defun +my/telegram-crew-talk--tool (buffer event)
  "BUFFER's session runs a tool (EVENT): what it says next is a new part;
its live message says the tool."
  (+my/telegram-crew-talk--carry buffer)
  (with-current-buffer buffer
    (when (and +my/telegram-crew--turn (not (string-empty-p (string-trim (car +my/telegram-crew--turn)))))
      (push "" +my/telegram-crew--turn)))
  (+my/telegram-crew-live-tool buffer (map-nested-elt event '(:data :tool-call))))

(defun +my/telegram-crew-talk--stopped (reason)
  "What a turn's stop REASON (agent-shell's) says, or nil: it ended well."
  (pcase reason
    ((or 'nil "end_turn") nil)
    ("cancelled" "Cancelled.")
    ("max_tokens" "Stopped: the answer was too long.")
    ("max_turn_requests" "Stopped: too many steps.")
    ("refusal" "Stopped: it refused.")
    (_ (format "Stopped (%s)." reason))))

(defun +my/telegram-crew-talk--ended (buffer said &optional note)
  "BUFFER's turn ended, SAID what it says (nil: nothing), NOTE why it
stopped (nil: it ended well): to you in its agent's topic, if you're away
or it was yours from Telegram (a reply to your message). Not yours from
Telegram: SAID in short, a More button for the rest
\(`+my/telegram-crew-forward-brief'), NOTE under it all the same; its
agent without a thread of its own, on its message in the Agents topic
instead, whatever your presence. Its live message deleted; the turn
forgotten, but whether it was yours from Telegram
\(`+my/telegram-crew--carried')."
  (let* ((agent (+my/telegram-crew--agent-of buffer))
         (card (and agent (not (buffer-local-value '+my/telegram-crew--from-telegram buffer))
                    (not (+my/telegram-crew-thread-open-p agent))))
         (answers (+my/telegram-crew-talk-answers-p buffer))
         (prompt (buffer-local-value '+my/telegram-crew--prompt buffer))
         (cut (cond ((not answers) nil)
                    ((and said +my/telegram-crew-forward-brief
                          (not (buffer-local-value '+my/telegram-crew--from-telegram buffer)))
                     (+my/telegram-crew-talk--brief said))
                    (t (list said)))))
    (with-current-buffer buffer
      (setq +my/telegram-crew--carried (and +my/telegram-crew--from-telegram (list :prompt prompt :waiting nil))
            +my/telegram-crew--turn nil
            +my/telegram-crew--from-telegram nil
            +my/telegram-crew--prompt nil))
    ;; Deleted before its answer is sent: both queued, in that order.
    (+my/telegram-crew-live-end buffer)
    (when card
      (+my/telegram-crew-agents-answer agent said note))
    (when answers
      (+my/telegram-crew-talk--post agent (cons (string-join (delq nil (list (car cut) note)) "\n\n") (cdr cut))
                                    prompt))))

(defun +my/telegram-crew-talk--done (buffer event)
  "BUFFER's session's turn ended (EVENT): its last part, and why it
stopped."
  (with-current-buffer buffer
    (let ((said (seq-find (lambda (part) (not (string-empty-p part)))
                          (mapcar #'string-trim +my/telegram-crew--turn)))
          (stopped (+my/telegram-crew-talk--stopped (map-nested-elt event '(:data :stop-reason)))))
      (+my/telegram-crew-talk--ended buffer (or said (unless stopped "Done (it said nothing).")) stopped))))

(defun +my/telegram-crew-talk--failed (buffer event)
  "BUFFER's session stopped on an error (EVENT), in a turn: said."
  (when (buffer-local-value '+my/telegram-crew--turn buffer)
    (let ((message (map-nested-elt event '(:data :message))))
      (+my/telegram-crew-talk--ended
       buffer nil (if (and (stringp message) (not (string-empty-p (string-trim message))))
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
                         (error . +my/telegram-crew-talk--failed)
                         (clean-up . +my/telegram-crew-talk--gone)))
          (let ((handler (cdr watch)))
            (agent-shell-subscribe-to :shell-buffer buffer :event (car watch)
                                      :on-event (lambda (event)
                                                  (when (+my/telegram-crew--agent-of buffer)
                                                    (funcall handler buffer event))))))
      (error (message "Telegram: %s's answers won't reach its crew's group (%s)"
                      (buffer-name buffer) (error-message-string err))))))

(defun +my/telegram-crew-talk--gone (buffer _event)
  "BUFFER's session ending (its buffer killed: asleep, reset): its turn's
live message says so."
  (+my/telegram-crew-live-end buffer (format "⏹ Its session ended at %s." (format-time-string "%H:%M"))))

(add-hook 'agent-shell-mode-hook #'+my/telegram-crew-talk--watch-h)

;; AN ANSWER IN SHORT
(defun +my/telegram-crew-talk--fence-p (line)
  "Non-nil if LINE opens or closes a Markdown code block (```)."
  (string-match-p "\\` \\{0,3\\}```" line))

(defun +my/telegram-crew-talk--paragraph-end (text)
  "Where TEXT's first paragraph ends: its first blank line outside a code
block, after a line that isn't a heading (a heading alone goes with the
paragraph under it); nil if there's none."
  (let ((pos 0) fenced body end)
    (while (and (not end) (< pos (length text)))
      (let* ((eol (or (string-search "\n" text pos) (length text)))
             (line (substring text pos eol)))
        (cond ((+my/telegram-crew-talk--fence-p line) (setq fenced (not fenced) body t))
              (fenced)
              ((string-match-p "\\`[ \t]*\\'" line) (when body (setq end pos)))
              ((not (+my/telegram-bot--heading line)) (setq body t)))
        (setq pos (1+ eol))))
    end))

(defun +my/telegram-crew-talk--sentence-cut (text max)
  "Where to cut TEXT (a paragraph longer than MAX characters): after its
last sentence's end within MAX (a numbered item's 1. isn't one), else
its last line's end, else its last space, else at MAX: (POS . MID), MID
non-nil if POS is mid-sentence. In a code block: before it, else after
it (a block isn't cut)."
  (let ((start 0) cut)
    (while (and (string-match "[.!?…][]\"')’”*_]*\\([ \t\n]\\|\\'\\)" text start)
                (<= (match-beginning 1) max))
      (let ((bol (1+ (or (cl-position ?\n text :end (match-beginning 0) :from-end t) -1))))
        (unless (string-match-p "\\`[ \t]*[0-9]+\\'" (substring text bol (match-beginning 0)))
          (setq cut (match-beginning 1))))
      (setq start (match-end 0)))
    (let* ((mid (not cut))
           (cut (or cut
                    (let ((eol (cl-position ?\n text :end (1+ max) :from-end t)))
                      (and eol (> eol 0) eol))
                    (let ((space (cl-position ?\s text :end (1+ max) :from-end t)))
                      (and space (> space 0) space))
                    max))
           (pos 0) open)
      ;; The code block CUT is in, if any: OPEN its first line's start.
      (while (< pos cut)
        (let ((eol (or (string-search "\n" text pos) (length text))))
          (when (+my/telegram-crew-talk--fence-p (substring text pos eol))
            (setq open (if open nil pos)))
          (setq pos (1+ eol))))
      (cond ((not open) (cons cut (and mid (not (eql (aref text cut) ?\n)))))
            ((string-match-p "[^ \t\n]" (substring text 0 open)) (cons open nil))
            (t (let ((close (and (string-match "\n \\{0,3\\}```[^\n]*" text (1+ open)) (match-end 0))))
                 (cons (or close (length text)) nil)))))))

(defun +my/telegram-crew-talk--brief (text)
  "TEXT (an agent's answer) in short: (BRIEF . REST). BRIEF its first
paragraph (`+my/telegram-crew-talk--paragraph-end'), cut at a sentence's
end if longer than `+my/telegram-crew-forward-brief-max' characters (…
if mid-sentence); REST what follows, nil if nothing does: BRIEF TEXT."
  (let* ((text (string-trim text))
         (end (or (+my/telegram-crew-talk--paragraph-end text) (length text)))
         (cut (if (> end +my/telegram-crew-forward-brief-max)
                  (+my/telegram-crew-talk--sentence-cut (substring text 0 end) +my/telegram-crew-forward-brief-max)
                (list end)))
         (rest (string-trim (substring text (car cut)))))
    (if (string-empty-p rest)
        (list text)
      (cons (concat (string-trim-right (substring text 0 (car cut))) (and (cdr cut) " …")) rest))))

;; THE OUTBOX
(defun +my/telegram-crew-talk--post (agent answer &optional prompt)
  "AGENT's ANSWER to go to its topic, (TEXT . REST), REST nil or what a
More button under TEXT sends; a reply to your message PROMPT
\(`+my/telegram-crew--asked''s) if any: at once, or with its others to
the same while the bot's queue is long."
  (if-let* ((entry (seq-find (lambda (entry) (and (eq (car entry) agent) (eq (cadr entry) prompt)))
                             +my/telegram-crew-talk--outbox)))
      (setcdr (cdr entry) (append (cddr entry) (list answer)))
    (setq +my/telegram-crew-talk--outbox (append +my/telegram-crew-talk--outbox (list (list agent prompt answer)))))
  (unless +my/telegram-crew-talk--outbox-timer
    (setq +my/telegram-crew-talk--outbox-timer (run-at-time 0 nil #'+my/telegram-crew-talk--flush))))

(defconst +my/telegram-crew-talk--between "\n\n· · ·\n\n"
  "Between an agent's answers going together.")

(defun +my/telegram-crew-talk--flush ()
  "The outbox sent, each agent's answers together (their rests together,
behind one More button); while the bot's queue is longer than
`+my/telegram-crew-backlog', a second later."
  (setq +my/telegram-crew-talk--outbox-timer nil)
  (cond
   ((null +my/telegram-crew-talk--outbox))
   ((> (length +my/telegram-bot--queue) +my/telegram-crew-backlog)
    (setq +my/telegram-crew-talk--outbox-timer (run-at-time 1 nil #'+my/telegram-crew-talk--flush)))
   (t
    (let ((outbox +my/telegram-crew-talk--outbox))
      (setq +my/telegram-crew-talk--outbox nil)
      (pcase-dolist (`(,agent ,prompt . ,answers) outbox)
        (let ((text (mapconcat #'car answers +my/telegram-crew-talk--between))
              (rest (delq nil (mapcar #'cdr answers))))
          (+my/telegram--crew-where
           agent (lambda (where)
                   (+my/telegram-crew-talk--send-answer
                    agent text (and rest (string-join rest +my/telegram-crew-talk--between))
                    (+my/telegram-crew-talk--reply-to prompt (plist-get where :chat) (plist-get where :thread))
                    where)))))))))

(defun +my/telegram-crew-talk--send-answer (agent text rest reply-to where)
  "AGENT's answer TEXT sent WHERE (`+my/telegram--crew-where''s), a reply
to REPLY-TO (a message's id) if any. REST: a More button under it, which
sends REST as a reply to it, then goes. Never waiting on you (/status)."
  (let ((about (list :agent agent)))
    (if (not rest)
        (apply #'+my/telegram-bot-send text :about about :reply-to reply-to where)
      (let (handle)
        (setq handle
              (apply #'+my/telegram-bot-send text :about about :reply-to reply-to
                     :buttons '(("More")) :still #'ignore
                     :callback (lambda (_value _about)
                                 (let ((id (+my/telegram-bot-message-id handle)))
                                   (+my/telegram-bot-drop-buttons handle)
                                   (apply #'+my/telegram-bot-send rest :about about :reply-to id where)))
                     where))))))
