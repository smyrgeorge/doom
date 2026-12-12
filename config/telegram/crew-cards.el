;;; $DOOMDIR/config/telegram/crew-cards.el -*- lexical-binding: t; -*-
;; Each agent's card in its topic (config/telegram.el, THE CREW'S BOARD).
;; Loaded from config/telegram.el, after crew-board.el (its text's
;; helpers).
;;
;; One message in each agent's topic of a linked crew's group, pinned
;; there (no notification), edited in place as the agent changes (as the
;; board: `agent-workspace-change-functions', its activity among them; its
;; events, from its room): its state and for how long (a raised hand: what
;; it asks; waiting: on what); its issue, id and title; its branch; where
;; it is in its turn (its file and line); its changed files, a few by
;; name; its loop on or off; its events waiting. Under it, when it was
;; updated. Its buttons, for it alone (config/telegram/crew-commands.el
;; does what they say): Sleep or Wake, Loop on or Loop off, Reset, and
;; Stop while it works. Their data name the agent (card:ACTION:NAME), not
;; a message's handle: they work after Emacs restarts too, and on a card
;; sent again (/status in its topic).
;;
;; BATCHED as the board: at most one edit a card every
;; `+my/telegram-crew-board-interval' seconds, showing the agent as it is
;; then; one on its way, the next waits for it. Nothing changed (its text,
;; its buttons): no edit; Telegram's "not modified": nothing to it.
;;
;; KEPT: its topic and message's id with the group's link, by the agent's
;; name, so after Emacs restarts the same card is edited (and pinned
;; again: Telegram tells no topic's pinned message, so unpinned meanwhile
;; it's pinned again then, and on /status in its topic). Emacs quitting:
;; it says Emacs closed, its buttons gone (the crew closing, the same).
;; Deleted in Telegram (its edit not found), or its topic made again:
;; posted again, and pinned. The bot not allowed to pin: said once in
;; General (by the board, when it's on). The agent leaving the crew: its
;; card says so, no buttons; back, the same card. A new agent: its card,
;; in its new topic. Unlinked: each says it's no longer updated.

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
(declare-function agent-workspace-agent-issue-title "agent-workspace-core")
(declare-function agent-workspace-agent-branch "agent-workspace-core")
(declare-function agent-workspace-agent-loop "agent-workspace-core")
(declare-function agent-workspace-activity "agent-workspace-activity")
(declare-function agent-workspace-activity-where "agent-workspace-activity")
(declare-function agent-workspace-inbox-count "agent-workspace-inbox")
(defvar +my/telegram-bot--reply-chat)
(defvar +my/telegram-bot--reply-thread)

(defvar +my/telegram-crew-cards--cards (make-hash-table :test #'equal)
  "Each agent's card: (PROJECT . NAME) → a plist, :chat its group's id,
:thread its topic, :message its message's id (once posted), :check-pin
non-nil until pinned again after Emacs restarted, :body and :keyboard
what it shows (as last sent), :sent when it was last sent (a
`float-time'), :timer its next edit's, :busy non-nil while a call of it is
on its way, :again non-nil if the agent changed meanwhile.")

(defvar +my/telegram-crew-cards--pin-said nil
  "The groups where the bot said it can't pin the cards: once each.")

(defconst +my/telegram-crew-cards--most-files 3
  "The changed files a card names at most (the rest counted).")

;; ITS TEXT
(defun +my/telegram-crew-cards--files (files)
  "FILES (paths) by their names, a few, the rest counted."
  (let ((names (mapcar #'file-name-nondirectory files))
        (most +my/telegram-crew-cards--most-files))
    (concat (string-join (seq-take names most) ", ")
            (if (> (length names) most) (format " and %d more" (- (length names) most)) ""))))

(defun +my/telegram-crew-cards--body (agent)
  "AGENT's card above its last line (Telegram's HTML)."
  (let* ((escape #'+my/telegram-crew-board--escape)
         (state (agent-workspace-agent-state agent))
         (issue (agent-workspace-agent-issue agent))
         (title (agent-workspace-agent-issue-title agent))
         (branch (ignore-errors (agent-workspace-agent-branch agent)))
         (activity (and (fboundp 'agent-workspace-activity) (agent-workspace-activity agent)))
         (where (and (eq state 'working) (fboundp 'agent-workspace-activity-where)
                     (agent-workspace-activity-where agent)))
         (changed (plist-get activity :changed))
         (events (or (and (fboundp 'agent-workspace-inbox-count) (ignore-errors (agent-workspace-inbox-count agent)))
                     0)))
    (string-join
     (delq nil
           (list
            ;; Its group nil: a raised hand's topic not linked (it's here).
            (+my/telegram-crew-board--state-line agent nil)
            (and issue (format "📋 %s%s" (funcall escape issue)
                               (if title (concat " " (funcall escape (+my/telegram-crew-board--cut title 60))) "")))
            (and branch (format "⑂ %s" (funcall escape branch)))
            (and where (format "📍 %s" (funcall escape
                                               (+my/telegram-crew-board--cut-left
                                                (if (cdr where) (format "%s:%s" (car where) (cdr where)) (car where))
                                                44))))
            (and changed (format "📝 %s" (funcall escape (+my/telegram-crew-cards--files changed))))
            (if (agent-workspace-agent-loop agent) "🔁 loop on" "loop off")
            (and (> events 0) (format "✉ %d event%s waiting" events (if (= events 1) "" "s")))))
     "\n")))

(defun +my/telegram-crew-cards--text (body &optional status)
  "A card showing BODY: STATUS on top of it (Emacs closed...), else when
it's updated, under it. No BODY: STATUS alone."
  (cond ((null body) status)
        (status (format "%s\n\n%s" status body))
        (t (format "%s\n\n<i>updated %s</i>" body (format-time-string "%H:%M")))))

(defun +my/telegram-crew-cards--buttons (agent)
  "AGENT's card's buttons: rows of (LABEL . ACTION)."
  (let ((state (agent-workspace-agent-state agent)))
    (list (list (if (memq state '(asleep home)) '("🌅 Wake" . "wake") '("💤 Sleep" . "sleep"))
                (if (agent-workspace-agent-loop agent) '("⏸ Loop off" . "loop-off") '("🔁 Loop on" . "loop-on")))
          (cons '("↺ Reset" . "reset")
                (and (memq state '(working hand)) (list '("⏹ Stop" . "stop")))))))

(defun +my/telegram-crew-cards--keyboard (agent)
  "AGENT's card's buttons as an inline keyboard: each one's data
card:ACTION:NAME (config/telegram/crew-commands.el)."
  (let ((name (agent-workspace-agent-name agent)))
    (list :inline_keyboard
          (mapcar (lambda (row)
                    (mapcar (lambda (button)
                              (list :text (car button) :callback_data (format "card:%s:%s" (cdr button) name)))
                            row))
                  (+my/telegram-crew-cards--buttons agent)))))

(defun +my/telegram-crew-card-text (agent)
  "AGENT's card as it is now (Telegram's HTML)."
  (+my/telegram-crew-cards--text (+my/telegram-crew-cards--body agent)))

;; ITS MESSAGE
(defun +my/telegram-crew-cards--on (project)
  "Non-nil if PROJECT's crew's agents have cards: cards on, the bot
paired, the crew linked."
  (and +my/telegram-crew-cards (+my/telegram-bot-paired-p) (+my/telegram-group project)))

(defun +my/telegram-crew-cards--cancel (card)
  "CARD's next edit cancelled, if one waits."
  (when (timerp (plist-get card :timer))
    (cancel-timer (plist-get card :timer))))

(defun +my/telegram-crew-cards--get (project name)
  "Agent NAME's card in PROJECT's group (see
`+my/telegram-crew-cards--cards'), its topic and message from its link
when new; nil if the crew isn't linked."
  (when-let* ((chat (+my/telegram-group project)))
    (let* ((key (cons project name))
           (card (gethash key +my/telegram-crew-cards--cards)))
      (unless (and card (equal (plist-get card :chat) chat))
        (when card (+my/telegram-crew-cards--cancel card))
        (let ((kept (cdr (assoc name (+my/telegram-group-cards project)))))
          (setq card (list :chat chat :thread (plist-get kept :thread) :message (plist-get kept :message)
                           ;; Unpinned while Emacs was away, maybe.
                           :check-pin (and (plist-get kept :message) t))))
        (puthash key card +my/telegram-crew-cards--cards))
      card)))

(defun +my/telegram-crew-cards--current-p (project name card)
  "Non-nil if CARD is still PROJECT's agent NAME's (not unlinked, moved or
ended meanwhile)."
  (and (eq card (gethash (cons project name) +my/telegram-crew-cards--cards))
       (equal (plist-get card :chat) (+my/telegram-group project))))

(defun +my/telegram-crew-cards--keep (project name card)
  "CARD's topic and message kept with PROJECT's link, as agent NAME's, in
its place."
  (let* ((cards (+my/telegram-group-cards project))
         (entry (list name :thread (plist-get card :thread) :message (plist-get card :message))))
    (+my/telegram-group-set-cards project (if (assoc name cards)
                                              (mapcar (lambda (kept) (if (equal (car kept) name) entry kept)) cards)
                                            (append cards (list entry))))))

(defun +my/telegram-crew-cards-messages (project)
  "The messages of PROJECT's crew's cards, as kept: their ids."
  (delq nil (mapcar (lambda (kept) (plist-get (cdr kept) :message)) (+my/telegram-group-cards project))))

(defun +my/telegram-crew-cards--update (project name)
  "PROJECT's agent NAME's card edited soon (posted, if it has none): at
once, or once `+my/telegram-crew-board-interval' seconds have gone since
the last."
  (when-let* (((+my/telegram-crew-cards--on project))
              (card (+my/telegram-crew-cards--get project name)))
    (cond ((plist-get card :timer))
          ((plist-get card :busy) (plist-put card :again t))
          (t (plist-put card :timer
                        (run-at-time (max 0 (- (+ (or (plist-get card :sent) 0) +my/telegram-crew-board-interval)
                                               (float-time)))
                                     nil #'+my/telegram-crew-cards--flush project name))))))

(defun +my/telegram-crew-card-update (agent)
  "AGENT's card edited soon (see `+my/telegram-crew-cards--update')."
  (+my/telegram-crew-cards--update (agent-workspace-agent-project agent) (agent-workspace-agent-name agent)))

(defun +my/telegram-crew-cards--agent (project name)
  "PROJECT's crew's agent NAME, if its crew is open and it's in it."
  (and (featurep 'agent-workspace-core) (agent-workspace-agent name project)))

(defun +my/telegram-crew-cards--flush (project name)
  "PROJECT's agent NAME's card, its time come: in its topic (made or
reopened first), posted if it has no message there, else edited if what
it shows changed."
  (when-let* ((card (gethash (cons project name) +my/telegram-crew-cards--cards)))
    (plist-put card :timer nil)
    (when-let* (((+my/telegram-crew-cards--on project))
                ((+my/telegram-crew-cards--current-p project name card))
                (agent (+my/telegram-crew-cards--agent project name)))
      (plist-put card :busy t)
      (+my/telegram-crew-topic
       agent
       (lambda (chat thread)
         (if (not (and thread (equal chat (plist-get card :chat))
                       (+my/telegram-crew-cards--current-p project name card)
                       (eq agent (+my/telegram-crew-cards--agent project name))))
             ;; No topic (Telegram refused it), or gone meanwhile.
             (+my/telegram-crew-cards--done project name card)
           (unless (equal thread (plist-get card :thread))
             ;; Its topic another (made again): a new card there.
             (plist-put card :thread thread)
             (plist-put card :message nil))
           (let ((body (+my/telegram-crew-cards--body agent))
                 (keyboard (+my/telegram-crew-cards--keyboard agent)))
             (cond ((not (plist-get card :message)) (+my/telegram-crew-cards--post project name card body keyboard))
                   ((and (equal body (plist-get card :body)) (equal keyboard (plist-get card :keyboard)))
                    (+my/telegram-crew-cards--done project name card))
                   (t (+my/telegram-crew-cards--edit project name card body keyboard))))))))))

(defun +my/telegram-crew-cards--done (project name card)
  "CARD's call answered: the agent changed meanwhile, its card updated
again."
  (plist-put card :busy nil)
  (when (and (plist-get card :again) (+my/telegram-crew-cards--current-p project name card))
    (plist-put card :again nil)
    (+my/telegram-crew-cards--update project name)))

(defun +my/telegram-crew-cards--sending (card body keyboard)
  "CARD's call on its way, showing BODY and KEYBOARD."
  (plist-put card :busy t)
  (plist-put card :sent (float-time))
  (plist-put card :body body)
  (plist-put card :keyboard keyboard))

(defun +my/telegram-crew-cards--edit (project name card body keyboard)
  "PROJECT's agent NAME's CARD edited to show BODY and KEYBOARD. Not found
\(deleted in Telegram): posted again; \"not modified\": nothing to it;
another error: tried again with the next change. The first after Emacs
restarted: pinned again."
  (+my/telegram-crew-cards--sending card body keyboard)
  (+my/telegram-bot--enqueue
   "editMessageText"
   (list :chat_id (plist-get card :chat) :message_id (plist-get card :message)
         :text (+my/telegram-crew-cards--text body) :parse_mode "HTML"
         :link_preview_options '(:is_disabled t) :reply_markup keyboard)
   (lambda (answer)
     (when (+my/telegram-crew-cards--current-p project name card)
       (cond ((or (plist-get answer :ok) (+my/telegram-crew-board--error answer "not modified"))
              (when (plist-get card :check-pin)
                (plist-put card :check-pin nil)
                (+my/telegram-crew-cards--pin card)))
             ((+my/telegram-crew-board--error answer "not found\\|can't be edited\\|message_id_invalid")
              (plist-put card :message nil)
              (plist-put card :again t))
             (t (plist-put card :body nil))))
     (+my/telegram-crew-cards--done project name card))))

(defun +my/telegram-crew-cards--post (project name card body keyboard)
  "PROJECT's agent NAME's CARD posted in its topic, showing BODY and
KEYBOARD, then pinned; its message kept. Its topic refused (deleted in
Telegram): told, a new one made with its next change."
  (+my/telegram-crew-cards--sending card body keyboard)
  (+my/telegram-bot--enqueue
   "sendMessage"
   (list :chat_id (plist-get card :chat) :message_thread_id (plist-get card :thread)
         :text (+my/telegram-crew-cards--text body) :parse_mode "HTML" :disable_notification t
         :link_preview_options '(:is_disabled t) :reply_markup keyboard)
   (lambda (answer)
     (when (+my/telegram-crew-cards--current-p project name card)
       (if-let* ((id (plist-get (plist-get answer :result) :message_id)))
           (progn (plist-put card :message id)
                  (plist-put card :check-pin nil)
                  (+my/telegram-crew-cards--keep project name card)
                  (+my/telegram-crew-cards--pin card))
         (plist-put card :body nil)
         (when (+my/telegram-bot--thread-refused-p answer)
           (run-hook-with-args '+my/telegram-bot-group-thread-failed-functions
                               (plist-get card :chat) (plist-get card :thread) (plist-get answer :description)))))
     (+my/telegram-crew-cards--done project name card))))

(defun +my/telegram-crew-cards--pin (card)
  "CARD pinned in its topic, no notification. Not allowed (no Pin
Messages right), and no board to say so: said once in General."
  (let ((chat (plist-get card :chat)))
    (+my/telegram-bot--enqueue
     "pinChatMessage"
     (list :chat_id chat :message_id (plist-get card :message) :disable_notification t)
     (lambda (answer)
       (cond ((plist-get answer :ok)
              (setq +my/telegram-crew-cards--pin-said (delete chat +my/telegram-crew-cards--pin-said)))
             ((and (+my/telegram-crew-board--error answer "right\\|admin")
                   ;; The board says it (it can't be pinned either).
                   (not +my/telegram-crew-board)
                   (not (member chat +my/telegram-crew-cards--pin-said)))
              (push chat +my/telegram-crew-cards--pin-said)
              (let ((+my/telegram-bot--reply-chat nil)
                    (+my/telegram-bot--reply-thread nil))
                (+my/telegram-bot-send
                 "I can't pin the agents' cards in their topics: make me an admin with Pin Messages (the group's settings: Administrators)."
                 :chat chat))))))))

(defun +my/telegram-crew-cards--end (project name status &optional alone)
  "PROJECT's agent NAME's card ended: STATUS on top of what it showed (on
its own, ALONE), its buttons gone; forgotten here (kept with the link: the
same card if it's back)."
  (when-let* (((+my/telegram-crew-cards--on project))
              (card (gethash (cons project name) +my/telegram-crew-cards--cards)))
    (+my/telegram-crew-cards--cancel card)
    (remhash (cons project name) +my/telegram-crew-cards--cards)
    (when (and (plist-get card :message) (equal (plist-get card :chat) (+my/telegram-group project)))
      (+my/telegram-bot--enqueue
       "editMessageText"
       (list :chat_id (plist-get card :chat) :message_id (plist-get card :message)
             :text (+my/telegram-crew-cards--text (unless alone (plist-get card :body)) status)
             :parse_mode "HTML" :link_preview_options '(:is_disabled t))
       #'ignore))))

;; /STATUS IN ITS TOPIC
(defun +my/telegram-crew-card-show (agent chat &optional thread)
  "AGENT's card as it is now, a new message in CHAT (topic THREAD) with
its buttons; its own pinned again."
  (let ((project (agent-workspace-agent-project agent)))
    (+my/telegram-bot--enqueue
     "sendMessage"
     (append (list :chat_id chat :text (+my/telegram-crew-card-text agent) :parse_mode "HTML"
                   :link_preview_options '(:is_disabled t) :reply_markup (+my/telegram-crew-cards--keyboard agent))
             (and thread (list :message_thread_id thread)))
     #'ignore)
    (when-let* (((+my/telegram-crew-cards--on project))
                (card (+my/telegram-crew-cards--get project (agent-workspace-agent-name agent)))
                ((plist-get card :message)))
      (+my/telegram-crew-cards--pin card))))

;; WHEN IT CHANGES
(defun +my/telegram-crew-cards--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): its card
updated; out of the crew, or its crew closed, it says so."
  (let ((project (agent-workspace-agent-project agent))
        (name (agent-workspace-agent-name agent))
        (time (format-time-string "%H:%M")))
    (pcase what
      ((or 'panels 'canvas 'settings))
      ('forgotten (+my/telegram-crew-cards--end project name (format "👋 %s left the crew at %s."
                                                                    (+my/telegram-crew-board--escape name) time)
                                                t))
      ('closed (+my/telegram-crew-cards--end project name (format "⏹ Its crew closed in Emacs at %s." time)))
      (_ (+my/telegram-crew-card-update agent)))))

(defun +my/telegram-crew-cards--renamed-h (agent was)
  "AGENT renamed, WAS its name (`agent-workspace-renamed-functions'): its
card follows it (its buttons name it)."
  (let* ((project (agent-workspace-agent-project agent))
         (name (agent-workspace-agent-name agent))
         (card (gethash (cons project was) +my/telegram-crew-cards--cards))
         (kept (assoc was (+my/telegram-group-cards project))))
    (when card
      (remhash (cons project was) +my/telegram-crew-cards--cards)
      (puthash (cons project name) card +my/telegram-crew-cards--cards)
      ;; Its timer's for its old name.
      (when (plist-get card :timer)
        (+my/telegram-crew-cards--cancel card)
        (plist-put card :timer nil)))
    (when kept
      (+my/telegram-group-set-cards project (mapcar (lambda (entry) (if (eq entry kept) (cons name (cdr kept)) entry))
                                                    (+my/telegram-group-cards project))))
    (+my/telegram-crew-card-update agent)))

(defun +my/telegram-crew-cards--room-h (project entry)
  "ENTRY posted in PROJECT's room (`agent-workspace-room-post-functions'):
an event queued or done, its crew's cards updated (their events
waiting)."
  (when (and (memq (plist-get entry :kind) '(event event-done)) (featurep 'agent-workspace-core))
    (dolist (agent (agent-workspace-agents project))
      (+my/telegram-crew-card-update agent))))

(defun +my/telegram-crew-cards--all (project)
  "Each agent of PROJECT's crew (open in Emacs), its card updated."
  (when (featurep 'agent-workspace-core)
    (dolist (agent (agent-workspace-agents project))
      (+my/telegram-crew-card-update agent))))

(defun +my/telegram-crew-cards--linked-h (project _chat)
  "PROJECT's crew linked to a group: each agent's card posted there."
  (+my/telegram-crew-cards--forget project)
  (+my/telegram-crew-cards--all project))

(defun +my/telegram-crew-cards--started-h ()
  "The bot started: each linked crew's agents' cards updated (the same
messages as before Emacs restarted, pinned again; posted again if
they're gone)."
  (dolist (link (+my/telegram-groups--read))
    (+my/telegram-crew-cards--all (car link))))

(defun +my/telegram-crew-cards--forget (project)
  "PROJECT's cards forgotten here, their edits cancelled."
  (maphash (lambda (key card)
             (when (equal (car key) project)
               (+my/telegram-crew-cards--cancel card)
               (remhash key +my/telegram-crew-cards--cards)))
           +my/telegram-crew-cards--cards))

(defun +my/telegram-crew-cards--unlinked-h (project chat)
  "PROJECT's crew no longer linked to group CHAT: each card says it's no
longer updated, its buttons gone."
  (let ((status (format "Unlinked at %s: no longer updated." (format-time-string "%H:%M"))))
    (maphash (lambda (key card)
               (when (and (equal (car key) project) (plist-get card :message) (equal (plist-get card :chat) chat)
                          (+my/telegram-bot-paired-p))
                 (+my/telegram-bot--enqueue
                  "editMessageText"
                  (list :chat_id chat :message_id (plist-get card :message)
                        :text (+my/telegram-crew-cards--text (plist-get card :body) status)
                        :parse_mode "HTML" :link_preview_options '(:is_disabled t))
                  #'ignore)))
             +my/telegram-crew-cards--cards)
    (+my/telegram-crew-cards--forget project)))

(defun +my/telegram-crew-cards--forget-h ()
  "The bot forgotten: no card kept."
  (maphash (lambda (_ card) (+my/telegram-crew-cards--cancel card)) +my/telegram-crew-cards--cards)
  (clrhash +my/telegram-crew-cards--cards)
  (setq +my/telegram-crew-cards--pin-said nil))

(defun +my/telegram-crew-cards--quit-h (status)
  "Emacs quitting (`+my/telegram-crew-board-quit-functions'): each card
says so (STATUS), its buttons gone."
  (when +my/telegram-crew-cards
    (maphash (lambda (key card)
               (+my/telegram-crew-cards--cancel card)
               (when (and (plist-get card :message) (+my/telegram-crew-cards--current-p (car key) (cdr key) card))
                 (+my/telegram-crew-board-quit-call
                  "editMessageText"
                  (list :chat_id (plist-get card :chat) :message_id (plist-get card :message)
                        :text (+my/telegram-crew-cards--text
                               (or (plist-get card :body)
                                   (when-let* ((agent (+my/telegram-crew-cards--agent (car key) (cdr key))))
                                     (+my/telegram-crew-cards--body agent)))
                               status)
                        :parse_mode "HTML" :link_preview_options '(:is_disabled t)))))
             +my/telegram-crew-cards--cards)))

(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-cards--change-h)
(add-hook 'agent-workspace-renamed-functions #'+my/telegram-crew-cards--renamed-h)
(add-hook 'agent-workspace-room-post-functions #'+my/telegram-crew-cards--room-h)
(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-cards--linked-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-crew-cards--unlinked-h)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-cards--started-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-cards--forget-h)
(add-hook '+my/telegram-crew-board-quit-functions #'+my/telegram-crew-cards--quit-h)
