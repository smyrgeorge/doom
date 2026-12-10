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

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace--recipients "agent-workspace-room")
(declare-function agent-workspace-send "agent-workspace-session")
(declare-function agent-workspace-room-post "agent-workspace-room")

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
                       (cons agent (condition-case err
                                       (agent-workspace-send agent text :submit t)
                                     (user-error (error-message-string err)))))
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
