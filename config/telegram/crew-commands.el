;;; $DOOMDIR/config/telegram/crew-commands.el -*- lexical-binding: t; -*-
;; What you do to an agent from its crew's group (config/telegram.el, A
;; CREW'S GROUP). Loaded from config/telegram.el.
;;
;; Its card's buttons (config/telegram/crew-cards.el), and the commands
;; typed in its topic (that agent: no name needed) or anywhere in the group
;; with its name (/sleep ada): /status (its card, a new message with its
;; buttons; in General without a name, the crew's board: config/telegram/
;; commands.el), /sleep, /wake (or /wakeup), /loop on, /loop off (/loop:
;; whether it's on, its button with it), /reset, /stop. In General without
;; a name: where to send it, said; in your chat with the bot, the same.
;;
;; SLEEP and RESET on an agent at rest (at the desk, done, napping, waking
;; up, stuck; Reset asleep or gone home too, as its crew's r): at once.
;; Working, waiting on its background work, or asking you: asked first
;; (Sleep / Cancel, Reset / Cancel), its turn cut only then. WAKE: its
;; role at its max, said, nothing done. STOP: while it works (its context
;; kept). LOOP: its role without labels, its project without Beads, said.
;; Each said where you asked (a question asked first: under it), and in
;; the crew's room as yours from Telegram. A button pressed in the Agents
;; topic (config/telegram/crew-agents.el): said in the press's popup, on
;; your phone, a question asked first going to the agent's topic (the
;; popup saying so; on demand, its thread closed, General): nothing posted
;; there but the agents' messages. Chat and Close chat (an agent's thread,
;; on demand: config/telegram/crew-threads.el, /chat and /close too): said
;; in the popup wherever they're pressed.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-loop "agent-workspace-core")
(declare-function agent-workspace-sleep "agent-workspace-core")
(declare-function agent-workspace-wake "agent-workspace-core")
(declare-function agent-workspace-restart "agent-workspace-core")
(declare-function agent-workspace-interrupt "agent-workspace-core")
(declare-function agent-workspace-loop-set "agent-workspace-loops")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function +my/telegram-crew-chat "crew-threads")
(declare-function +my/telegram-crew-close "crew-threads")
(defvar +my/telegram-bot--reply-chat)
(defvar +my/telegram-bot--reply-thread)

(defconst +my/telegram-crew-commands--busy
  '((working . "is working") (waiting . "is waiting on its background work") (hand . "is asking you something"))
  "The states Sleep and Reset ask first in, and how they're said.")

(defconst +my/telegram-crew-commands--regexp
  "\\`/\\(status\\|sleep\\|wake\\|wakeup\\|loop\\|reset\\|stop\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+\\(.*\\)\\)?\\'"
  "A command for an agent: its name, and what follows it (a name, on or
off).")

;; WHAT'S SAID
(defun +my/telegram-crew-commands--say (format-string &rest args)
  "FORMAT-STRING with ARGS said where you asked, a sentence."
  (+my/telegram-bot-say (concat (apply #'format format-string args) ".")))

(defun +my/telegram-crew-commands--did (agent what)
  "WHAT done to AGENT from Telegram: in its crew's room, as yours."
  (agent-workspace-room-post (agent-workspace-agent-project agent)
                             :kind 'you :to (agent-workspace-agent-name agent)
                             :text (format "%s  (from Telegram)" what)))

(defun +my/telegram-crew-commands--ask (agent question yes no then)
  "QUESTION about AGENT asked where you asked, YES and Cancel its buttons:
YES pressed, THEN called (no argument), what it returns said under it;
Cancel, NO. A press answered with a popup (in the Agents topic): asked in
AGENT's topic instead (on demand, its thread closed: its group's
General), the popup saying so."
  (if (+my/telegram-bot-popup-p)
      (let ((open (+my/telegram-crew-thread-open-p agent)))
        (+my/telegram--crew-where
         agent (lambda (where)
                 (+my/telegram-crew-commands--question (plist-get where :chat) (plist-get where :thread)
                                                       question yes no then)))
        (if open
            (+my/telegram-crew-commands--say "Asked in %s's topic" (agent-workspace-agent-name agent))
          (+my/telegram-crew-commands--say "Asked in General")))
    (+my/telegram-crew-commands--question +my/telegram-bot--reply-chat +my/telegram-bot--reply-thread
                                          question yes no then)))

(defun +my/telegram-crew-commands--question (chat thread question yes no then)
  "QUESTION sent to CHAT (a group's id; nil: your chat with the bot),
topic THREAD, as `+my/telegram-crew-commands--ask' says."
  (let (handle)
    (setq handle
          (+my/telegram-bot-send question
                                 :chat chat :thread thread
                                 :buttons `(((,yes . yes) ("Cancel" . cancel)))
                                 :callback (lambda (value _about)
                                             (+my/telegram-bot-settled handle (if (eq value 'yes) (funcall then) no)))))))

;; WHAT YOU DO
(defun +my/telegram-crew-commands--sleep-now (agent)
  "AGENT put to sleep (its turn cut, if it works): what's said."
  (let ((name (agent-workspace-agent-name agent))
        (cut (assq (agent-workspace-agent-state agent) +my/telegram-crew-commands--busy)))
    (if (memq (agent-workspace-agent-state agent) '(asleep home))
        (format "%s isn't awake: nothing to put to sleep" name)
      (condition-case err
          (progn (agent-workspace-sleep agent)
                 (+my/telegram-crew-commands--did agent "put to sleep")
                 (format "%s is asleep now%s" name (if cut " (its turn cut)" "")))
        (user-error (format "Not put to sleep: %s" (error-message-string err)))))))

(defun +my/telegram-crew-sleep (agent)
  "Put AGENT to sleep: at once at rest; asked first while it works, waits
or asks you."
  (let ((name (agent-workspace-agent-name agent))
        (busy (cdr (assq (agent-workspace-agent-state agent) +my/telegram-crew-commands--busy))))
    (if busy
        (+my/telegram-crew-commands--ask
         agent (format "%s %s: put it to sleep anyway? Its turn is cut; its worktree, branch and issue stay." name busy)
         "Sleep" "Not put to sleep" (lambda () (+my/telegram-crew-commands--sleep-now agent)))
      (+my/telegram-crew-commands--say "%s" (+my/telegram-crew-commands--sleep-now agent)))))

(defun +my/telegram-crew-wake (agent)
  "Wake AGENT (asleep or gone home): a fresh session. Its role at its
max: said, nothing done."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (memq (agent-workspace-agent-state agent) '(asleep home)))
        (+my/telegram-crew-commands--say "%s is awake already" name)
      (condition-case err
          (progn (agent-workspace-wake agent)
                 (+my/telegram-crew-commands--did agent "woken")
                 (+my/telegram-crew-commands--say "%s is waking up" name))
        (user-error (+my/telegram-crew-commands--say "Not woken: %s" (error-message-string err)))))))

(defun +my/telegram-crew-commands--loop-now (agent on)
  "AGENT's loop turned ON or off: what's said."
  (let ((name (agent-workspace-agent-name agent)))
    (cond ((and on (agent-workspace-agent-loop agent)) (format "%s loops already" name))
          ((not (or on (agent-workspace-agent-loop agent))) (format "%s doesn't loop" name))
          (t (condition-case err
                 (progn (agent-workspace-loop-set agent on)
                        (+my/telegram-crew-commands--did agent (if on "loop on" "loop off"))
                        (if on
                            (format "%s loops now: once free, it takes the next ready issue of its role" name)
                          (format "%s no longer loops" name)))
               (user-error (format "Not %s: %s" (if on "looping" "changed") (error-message-string err))))))))

(defun +my/telegram-crew-loop (agent on)
  "Turn AGENT's loop ON (non-nil) or off."
  (+my/telegram-crew-commands--say "%s" (+my/telegram-crew-commands--loop-now agent on)))

(defun +my/telegram-crew-loop-ask (agent)
  "Whether AGENT's loop is on, said with its button: Loop off, or Loop on."
  (let* ((name (agent-workspace-agent-name agent))
         (on (agent-workspace-agent-loop agent))
         handle)
    (setq handle
          (+my/telegram-bot-send (format "%s's loop is %s." name (if on "on" "off"))
                                 :chat +my/telegram-bot--reply-chat
                                 :buttons (list (list (if on '("⏸ Loop off" . off) '("🔁 Loop on" . on))))
                                 :callback (lambda (value _about)
                                             (+my/telegram-bot-settled
                                              handle (+my/telegram-crew-commands--loop-now agent (eq value 'on))))))))

(defun +my/telegram-crew-commands--reset-now (agent)
  "AGENT started again, fresh (its turn cut, if it works): what's said."
  (let ((name (agent-workspace-agent-name agent))
        (cut (assq (agent-workspace-agent-state agent) +my/telegram-crew-commands--busy)))
    (condition-case err
        (progn (agent-workspace-restart agent)
               (+my/telegram-crew-commands--did agent "reset: started again, fresh")
               (format "%s started again, fresh%s" name (if cut " (its turn cut)" "")))
      (user-error (format "Not reset: %s" (error-message-string err))))))

(defun +my/telegram-crew-reset (agent)
  "Start AGENT fresh (its worktree, branch and issue kept): at once at
rest; asked first while it works, waits or asks you."
  (let ((name (agent-workspace-agent-name agent))
        (busy (cdr (assq (agent-workspace-agent-state agent) +my/telegram-crew-commands--busy))))
    (if busy
        (+my/telegram-crew-commands--ask
         agent (format "%s %s: reset it anyway? Its turn is cut, its conversation lost; its worktree, branch and issue stay."
                       name busy)
         "Reset" "Not reset" (lambda () (+my/telegram-crew-commands--reset-now agent)))
      (+my/telegram-crew-commands--say "%s" (+my/telegram-crew-commands--reset-now agent)))))

(defun +my/telegram-crew-stop (agent)
  "Stop AGENT's turn, its context kept; not working: said."
  (let ((name (agent-workspace-agent-name agent)))
    (if (not (memq (agent-workspace-agent-state agent) '(working hand)))
        (+my/telegram-crew-commands--say "%s isn't working: nothing to stop" name)
      (condition-case err
          (progn (agent-workspace-interrupt agent)
                 (+my/telegram-crew-commands--did agent "turn stopped")
                 (+my/telegram-crew-commands--say "Stopped %s's turn: its context is kept" name))
        (user-error (+my/telegram-crew-commands--say "Not stopped: %s" (error-message-string err)))))))

(defun +my/telegram-crew-act (agent action)
  "ACTION (a card's button's: sleep, wake, loop-on, loop-off, reset,
stop; chat, close: its thread, config/telegram/crew-threads.el) done to
AGENT."
  (pcase action
    ("chat" (+my/telegram-crew-chat agent))
    ("close" (+my/telegram-crew-close agent))
    ("sleep" (+my/telegram-crew-sleep agent))
    ("wake" (+my/telegram-crew-wake agent))
    ("loop-on" (+my/telegram-crew-loop agent t))
    ("loop-off" (+my/telegram-crew-loop agent nil))
    ("reset" (+my/telegram-crew-reset agent))
    ("stop" (+my/telegram-crew-stop agent))))

;; WHICH AGENT
(defun +my/telegram-crew-commands--open-p (project)
  "Non-nil if PROJECT's crew is open in Emacs."
  (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))

(defun +my/telegram-crew-commands--agent (command chat thread name)
  "The agent COMMAND in group CHAT (topic THREAD) is for: NAME's, else
its topic's. The agent, or why not (a string)."
  (let* ((project (+my/telegram-group-crew chat))
         (crew (+my/telegram-crew-name project))
         (agent (cond ((not (string-empty-p name))
                       (and (featurep 'agent-workspace-core) (agent-workspace-agent name project)))
                      (thread (+my/telegram-crew-topic-agent chat thread)))))
    (cond ((not (+my/telegram-crew-commands--open-p project))
           (format "%s isn't open in Emacs: open it (SPC o w in its project) first." crew))
          ((stringp agent) (format "%s is no longer in %s." agent crew))
          (agent)
          ((not (string-empty-p name)) (format "No agent %s in %s." name crew))
          (t (format "Say which: send it in the agent's topic, or add its name (/%s %s)."
                     command (or (car (mapcar #'agent-workspace-agent-name (agent-workspace-agents project)))
                                 "NAME"))))))

;; THE COMMANDS
(defun +my/telegram-crew-commands--command-h (message &optional _about)
  "Your MESSAGE, a command for an agent (/sleep...: see above): done in a
linked group, else where to send it said. /status not in an agent's topic
nor with a name: left to the board's (config/telegram/commands.el).
Non-nil if it took it (`+my/telegram-bot-message-functions', before the
others)."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match +my/telegram-crew-commands--regexp text)
      (let* ((command (match-string 1 text))
             (words (split-string (or (match-string 2 text) "")))
             (switch (car (member (car (last words)) '("on" "off"))))
             (switch (or switch (car (member (car words) '("on" "off")))))
             (name (string-remove-prefix "#" (or (car (remove switch words)) "")))
             (chat (plist-get (plist-get message :chat) :id))
             (thread (plist-get message :message_thread_id))
             (linked (+my/telegram-group-crew chat)))
        (cond
         ((equal command "status")
          ;; In an agent's topic (one in the crew), or with a name: its
          ;; card; else the board.
          (when-let* ((linked)
                      ((+my/telegram-crew-commands--open-p linked))
                      (agent (if (string-empty-p name)
                                 (and thread (+my/telegram-crew-topic-agent chat thread))
                               (+my/telegram-crew-commands--agent command chat thread name))))
            (if (stringp agent)
                (if (string-empty-p name) nil (progn (+my/telegram-bot-say agent) t))
              (+my/telegram-crew-card-show agent chat thread)
              t)))
         ((not linked)
          (+my/telegram-bot-say (format "Send /%s in an agent's topic, in its crew's group." command))
          t)
         (t
          (let ((agent (+my/telegram-crew-commands--agent command chat thread name)))
            (cond ((stringp agent) (+my/telegram-bot-say agent))
                  ((equal command "sleep") (+my/telegram-crew-sleep agent))
                  ((member command '("wake" "wakeup")) (+my/telegram-crew-wake agent))
                  ((and (equal command "loop") switch) (+my/telegram-crew-loop agent (equal switch "on")))
                  ((equal command "loop") (+my/telegram-crew-loop-ask agent))
                  ((equal command "reset") (+my/telegram-crew-reset agent))
                  (t (+my/telegram-crew-stop agent))))
          t))))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-commands--command-h -55)

;; THE CARDS' BUTTONS
(defun +my/telegram-crew-commands--press (action name project)
  "ACTION (a card's button's) done to PROJECT's agent NAME; its crew not
open, or it gone: said."
  (if (not (+my/telegram-crew-commands--open-p project))
      (+my/telegram-crew-commands--say "%s isn't open in Emacs: open it (SPC o w in its project) first"
                                       (+my/telegram-crew-name project))
    (if-let* ((agent (agent-workspace-agent name project)))
        (+my/telegram-crew-act agent action)
      (+my/telegram-crew-commands--say "%s is no longer in %s" name (+my/telegram-crew-name project)))))

(defun +my/telegram-crew-commands--button-h (data chat _message)
  "A card's button pressed (DATA card:ACTION:NAME, in group CHAT;
`+my/telegram-bot-button-functions'): ACTION done to agent NAME, said
where the card is. In the Agents topic (config/telegram/crew-agents.el),
said in the press's popup instead, a question asked first going to the
agent's topic: the topic holds the agents' messages alone. The group no
longer linked: said in the popup (which topic the press was in isn't
known any more). Non-nil if it was a card's (the popup's text, if any)."
  (when (string-match "\\`card:\\([a-z-]+\\):\\(.+\\)\\'" data)
    (let ((action (match-string 1 data))
          (name (match-string 2 data))
          (project (+my/telegram-group-crew chat)))
      (cond ((not project)
             (+my/telegram-bot-popup
              (lambda () (+my/telegram-crew-commands--say "This group isn't linked to a crew any more"))))
            ;; Chat and Close chat: said in the popup too (the thread
            ;; going, or the topic to go to).
            ((or (member action '("chat" "close"))
                 (+my/telegram-crew-listing-topic-p chat +my/telegram-bot--reply-thread 'agents))
             (+my/telegram-bot-popup (lambda () (+my/telegram-crew-commands--press action name project))))
            (t (+my/telegram-crew-commands--press action name project) t)))))

(add-hook '+my/telegram-bot-button-functions #'+my/telegram-crew-commands--button-h)
