;;; $DOOMDIR/config/telegram/crew-threads.el -*- lexical-binding: t; -*-
;; An agent's thread, on demand (config/telegram.el, AN AGENT'S THREAD).
;; Loaded from config/telegram.el, after crew-topics.el (the topics),
;; crew-cards.el and crew-agents.el (its card), crew-commands.el (its
;; buttons' presses).
;;
;; A crew on demand (`+my/telegram-crew-threads-of'): an agent not a lead
;; has no topic until you open its thread, with 💬 Chat on its card (its
;; message in the Agents topic, or /status's), or /chat NAME anywhere in
;; the group. Its topic made (crew-topics.el: named and coloured as an
;; agent's topic is; one closed with its crew, reopened), its first message
;; what it's for, with a Close chat button; its card then links it, its
;; Chat button now Close chat. From then on what you write there goes to
;; the agent, and its answers, its questions and its live message come
;; there (`+my/telegram-crew-thread-open-p'), its last answer on its card
;; posted there in full first (crew-agents.el).
;;
;; CLOSED: Close chat (in the thread, or on its card), or /close in it
;; (/close NAME elsewhere): its topic deleted, its messages with it (a
;; topic closed stays in Telegram's list), forgotten; the agent back to its
;; card (its answers) and the Requests topic (its questions). Something
;; waiting for you there: a raised hand asked again in Requests
;; (crews.el), anything else (cmd/telegram's question) in General,
;; labelled. Its history stays in Emacs, in its session. Said in the
;; press's popup, or where you wrote /close (in the thread itself, the
;; topic going says it).
;;
;; A lead, or a crew per agent: a topic of its own, always; no Chat nor
;; Close chat on its card, /chat says where it is, /close that it stays.
;;
;; THE MODE CHANGING: a crew's setting in its crew.json changed (by hand
;; then gR, or `agent-workspace-crew-setting-set':
;; agent-workspace-crew-setting-functions), each of its agents' topics laid
;; out again (`+my/telegram-crew-topics-lay-out'), its card's buttons with
;; it, said in General when its mode is another; on demand, the topics of
;; agents gone from the crew deleted too (closed as they left, per agent),
;; once the crew is open and was laid out (as it opens, its settings come
;; before its agents). As the bot starts (and this file is loaded into a
;; running Emacs), each linked crew's laid out: `+my/telegram-crew-threads'
;; changed meanwhile.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(defvar +my/telegram-bot--reply-chat)
(defvar +my/telegram-bot--reply-thread)

(defvar +my/telegram-crew-threads--laid-out (make-hash-table :test #'equal)
  "Each linked crew's mode its topics were last laid out in: PROJECT →
`per-agent' or `on-demand'.")

(defconst +my/telegram-crew-threads--regexp
  "\\`/\\(chat\\|close\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+#?\\([^ \t\n]+\\)\\)?\\s-*\\'"
  "/chat or /close, and the agent's name after it, if given.")

;; ITS THREAD
(defun +my/telegram-crew-chat-p (agent)
  "Non-nil if AGENT's thread opens on demand: its crew linked and on
demand, it not a lead."
  (and (+my/telegram-group (agent-workspace-agent-project agent))
       (not (+my/telegram-crew-own-topic-p agent))))

(defun +my/telegram-crew-thread (agent)
  "AGENT's thread, opened on demand, if it's open: (:thread ID...)."
  (and (+my/telegram-crew-chat-p agent)
       (+my/telegram-crew-topics--get (agent-workspace-agent-project agent) (agent-workspace-agent-name agent))))

(defun +my/telegram-crew-threads-card-line (agent chat)
  "What AGENT's card in group CHAT's Agents topic says of its thread
\(Telegram's HTML): open, linked; else nil."
  (when-let* ((topic (+my/telegram-crew-thread agent))
              (url (+my/telegram-crew-board--topic-link chat (plist-get topic :thread))))
    (format "💬 <a href=\"%s\">its chat</a> is open" url)))

(defun +my/telegram-crew-threads-buttons (agent)
  "AGENT's card's row for its thread, on demand: Close chat while it's
open, else Chat; nil if it has a topic of its own."
  (when (+my/telegram-crew-chat-p agent)
    (list (if (+my/telegram-crew-thread agent) '("✕ Close chat" . "close") '("💬 Chat" . "chat")))))

(defun +my/telegram-crew-threads--card (agent)
  "AGENT's message in the Agents topic brought up to date at once (its
thread opened or closed: its line and buttons)."
  (when (fboundp '+my/telegram-crew-listing-update)
    (+my/telegram-crew-listing-update 'agents agent t t)))

(defun +my/telegram-crew-threads--say (format-string &rest args)
  "FORMAT-STRING with ARGS said where you asked, a sentence."
  (+my/telegram-bot-say (concat (apply #'format format-string args) ".")))

;; OPENED
(defun +my/telegram-crew-chat (agent)
  "Open AGENT's thread (see above): made, or reopened; said where you
asked."
  (let ((name (agent-workspace-agent-name agent))
        (title (+my/telegram-crew-topics--title agent)))
    (cond ((not (+my/telegram-group (agent-workspace-agent-project agent)))
           (+my/telegram-crew-threads--say "%s's crew isn't linked to a group" name))
          ((not (+my/telegram-crew-chat-p agent))
           (+my/telegram-crew-threads--say "%s has a topic of its own: %s" name title))
          ((+my/telegram-crew-thread agent)
           (+my/telegram-crew-topic agent #'ignore)
           (+my/telegram-crew-threads--say "%s's chat is open: its topic, %s" name title))
          (t
           (+my/telegram-crew-topic agent (lambda (_chat thread)
                                            (when thread
                                              (+my/telegram-crew-threads--card agent))))
           (+my/telegram-crew-threads--say "Opening %s's chat: its topic, %s" name title)))))

(defun +my/telegram-crew-threads--made-h (agent chat thread)
  "AGENT's topic THREAD just made in CHAT
\(`+my/telegram-crew-topic-made-functions'): its thread, opened on
demand: what it's for, with its Close chat button."
  (unless (+my/telegram-crew-own-topic-p agent)
    (let ((name (agent-workspace-agent-name agent)))
      (+my/telegram-bot--enqueue
       "sendMessage"
       (list :chat_id chat :message_thread_id thread
             :text (format "Write here to talk to %s (%s). Close the chat when you're done: this topic goes, %s back to its card in Agents."
                           name (agent-workspace-agent-role agent) name)
             :reply_markup (+my/telegram-crew-cards--keyboard agent '((("✕ Close chat" . "close")))))
       #'ignore))))

(add-hook '+my/telegram-crew-topic-made-functions #'+my/telegram-crew-threads--made-h)

;; CLOSED
(defun +my/telegram-crew-close (agent)
  "Close AGENT's thread (see above): its topic deleted, what waits for you
there asked again elsewhere; said where you asked, unless in the thread."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (chat (+my/telegram-group project))
         (topic (+my/telegram-crew-thread agent))
         (thread (plist-get topic :thread)))
    (cond ((not chat)
           (+my/telegram-crew-threads--say "%s's crew isn't linked to a group" name))
          ((not (+my/telegram-crew-chat-p agent))
           (+my/telegram-crew-threads--say "%s has a topic of its own: it stays" name))
          ((not topic)
           (+my/telegram-crew-threads--say "%s has no chat open" name))
          (t
           (let ((waiting (+my/telegram-bot-topic-waiting chat thread))
                 (here (and (not (+my/telegram-bot-popup-p))
                            (equal +my/telegram-bot--reply-chat chat)
                            (eql +my/telegram-bot--reply-thread thread))))
             (+my/telegram-crew-topics--delete project name)
             ;; Its hand to Requests; the rest to General, labelled.
             (+my/telegram--hand-move agent)
             (dolist (handle waiting)
               (unless (plist-get (gethash handle +my/telegram-bot--handles) :answered)
                 (+my/telegram-bot-move handle nil (+my/telegram--agent-name agent))))
             (+my/telegram-crew-threads--card agent)
             (unless here
               (+my/telegram-crew-threads--say "Closed %s's chat: it's back on its card in Agents" name)))))))

;; /CHAT AND /CLOSE
(defun +my/telegram-crew-threads--command-h (message &optional _about)
  "Your MESSAGE, /chat or /close (see above): done in a linked group, the
agent its name's, else its topic's; elsewhere, where to send it said.
Non-nil if it took it (`+my/telegram-bot-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match +my/telegram-crew-threads--regexp text)
      (let* ((command (match-string 1 text))
             (name (or (match-string 2 text) ""))
             (chat (plist-get (plist-get message :chat) :id))
             (thread (plist-get message :message_thread_id))
             (agent (and (+my/telegram-group-crew chat)
                         (+my/telegram-crew-commands--agent command chat thread name))))
        (cond ((not (+my/telegram-group-crew chat))
               (+my/telegram-bot-say (format "Send /%s in its crew's group: /%s NAME, or in the agent's chat." command command)))
              ((stringp agent) (+my/telegram-bot-say agent))
              ((equal command "chat") (+my/telegram-crew-chat agent))
              (t (+my/telegram-crew-close agent)))
        t))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-threads--command-h -55)

;; THE MODE CHANGING
(defun +my/telegram-crew-threads--lay-out (project &optional sweep)
  "PROJECT's crew's agents' topics laid out as its mode says, their cards'
buttons with them (it linked, open in Emacs, its agents there). SWEEP,
on demand: the topics of agents no longer in the crew deleted too, but
threads (a topic made per agent, closed as it left). The mode it was
laid out in before, or nil (none yet)."
  (when-let* (((and (+my/telegram-group project) (featurep 'agent-workspace-core)
                    (fboundp 'agent-workspace-agents)))
              (agents (agent-workspace-agents project)))
    (dolist (agent agents)
      (+my/telegram-crew-topics-lay-out agent))
    (when (and sweep (eq (+my/telegram-crew-threads-of project) 'on-demand))
      (dolist (topic (+my/telegram-group-topics project))
        (unless (or (plist-get (cdr topic) :chat)
                    (seq-find (lambda (agent) (equal (agent-workspace-agent-name agent) (car topic))) agents))
          (+my/telegram-crew-topics--delete project (car topic)))))
    (mapc #'+my/telegram-crew-threads--card agents)
    (prog1 (gethash project +my/telegram-crew-threads--laid-out)
      (puthash project (+my/telegram-crew-threads-of project) +my/telegram-crew-threads--laid-out))))

(defun +my/telegram-crew-threads--setting-h (project package key)
  "PROJECT's crew's setting KEY of PACKAGE changed
\(`agent-workspace-crew-setting-functions'): Telegram's threads, its
agents' topics laid out again, said in its group's General if its mode
is another now."
  (when-let* (((and (eq package 'telegram) (eq key 'threads)))
              (project (seq-find (lambda (crew) (equal (file-name-as-directory (expand-file-name crew))
                                                       (file-name-as-directory (expand-file-name project))))
                                 (mapcar #'car (+my/telegram-groups--read))))
              (chat (+my/telegram-group project)))
    ;; Its agents gone swept only in a crew laid out already: as a crew
    ;; opens, its settings come before its agents.
    (let ((was (+my/telegram-crew-threads--lay-out
                project (gethash project +my/telegram-crew-threads--laid-out)))
          (mode (+my/telegram-crew-threads-of project)))
      (when (and (+my/telegram-bot-paired-p) (not (eq was mode)))
        (+my/telegram-bot-send
         (if (eq mode 'on-demand)
             "Your agents' chats are on demand now: press 💬 Chat on an agent's message in Agents (or send /chat NAME) to open its thread. Leads keep their own topics."
           "Every agent has its own topic again.")
         :chat chat)))))

(add-hook 'agent-workspace-crew-setting-functions #'+my/telegram-crew-threads--setting-h)

(defun +my/telegram-crew-threads--linked-h (project _chat)
  "PROJECT's crew just linked (`+my/telegram-group-linked-functions'): its
topics laid out in its mode (crew-topics.el), kept."
  (puthash project (+my/telegram-crew-threads-of project) +my/telegram-crew-threads--laid-out))

(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-threads--linked-h)

(defun +my/telegram-crew-threads--forget (project &rest _)
  "PROJECT's crew no longer linked (`+my/telegram-group-unlinked-functions'),
or closing (`agent-workspace-closing-functions'): how it was laid out
forgotten."
  (remhash project +my/telegram-crew-threads--laid-out))

(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-threads--forget)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-threads--forget)

(defun +my/telegram-crew-threads--started-h ()
  "The bot started: each linked crew open in Emacs laid out (its mode
changed meanwhile: the default's)."
  (dolist (project (and (featurep 'agent-workspace-core) (fboundp 'agent-workspace-crews) (agent-workspace-crews)))
    (+my/telegram-crew-threads--lay-out project)))

(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-threads--started-h 90)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew laid out now.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-threads--started-h))
