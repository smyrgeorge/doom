;;; $DOOMDIR/config/telegram/crews.el -*- lexical-binding: t; -*-
;; From Telegram: agent crews (config/agent-workspace.el) answered while
;; you're away (config/telegram.el, ANSWERING FROM TELEGRAM). Loaded from
;; config/telegram.el.
;;
;; An agent of a crew raising its hand (`agent-workspace-state-change-
;; functions': hand): "ada (builder) wants to run npm install", its options
;; as buttons (`agent-workspace-hand-options'); a press answers it as its app
;; would (`agent-workspace-hand-answer', with the hand's key: changed
;; meanwhile, nothing answered). One whose only option is "Go to it": in
;; Emacs. Answered in Emacs first: said. Its session isn't answered as a
;; plain session's (config/telegram/answers.el leaves it here). Its crew
;; linked to a group (config/telegram/groups.el): in the agent's topic
;; there, while you're away or the turn is one you started from Telegram
;; (linking it was the consent); else in your chat with the bot, while
;; you're away and `+my/telegram-control' lets Telegram answer.
;; Your message to an agent or a role (`+my/telegram-crew-send': a reply to
;; one of its hands, /to): as yours, the way the room sends one (its prompt,
;; queued while it works; the room says it's from Telegram), with
;; `+my/telegram-control' prompt.

(declare-function agent-workspace-buffer-agent "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-ask "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-hand-options "agent-workspace-hands")
(declare-function agent-workspace-hand-answer "agent-workspace-hands")
(declare-function agent-workspace--ask-key "agent-workspace-hands")
(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace--recipients "agent-workspace-room")
(declare-function agent-workspace-send "agent-workspace-session")
(declare-function agent-workspace-room-post "agent-workspace-room")
(declare-function agent-workspace-open "agent-workspace")
(declare-function agent-workspace-select "agent-workspace-app")

(add-to-list '+my/telegram-answered-kinds 'agent-workspace-hand)

(defvar +my/telegram--hands (make-hash-table :test #'eq)
  "Each raised hand sent: AGENT → (:handle :key).")

;; A CREW'S SESSION IS ITS AGENT'S
(defun +my/telegram--crew-session-p (buffer)
  "Non-nil if BUFFER is a crew's agent's session. In
`+my/telegram-session-own-functions'."
  (when-let* (((featurep 'agent-workspace-core))
              (agent (agent-workspace-buffer-agent buffer)))
    (eq (agent-workspace-agent-buffer agent) buffer)))

(add-hook '+my/telegram-session-own-functions #'+my/telegram--crew-session-p)

(defun +my/telegram--agent-name (agent)
  (format "%s (%s)" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)))

(defun +my/telegram--agent-open (agent)
  (lambda ()
    (let ((default-directory (agent-workspace-agent-project agent)))
      (agent-workspace-open))
    (agent-workspace-select agent t)))

;; A RAISED HAND
(defun +my/telegram--crew-linked-p (agent)
  "Non-nil if AGENT's crew is linked to a group (config/telegram/groups.el)."
  (and (fboundp '+my/telegram-group) (+my/telegram-group (agent-workspace-agent-project agent))))

(defun +my/telegram--crew-answering-p (agent)
  "Non-nil if AGENT's raised hands go to Telegram now (see above)."
  (and (+my/telegram-bot-paired-p)
       (if (+my/telegram--crew-linked-p agent)
           (or (and (fboundp '+my/presence) (eq (+my/presence) 'away))
               (+my/telegram-crew-from-telegram-p agent))
         (and (fboundp '+my/presence) (eq (+my/presence) 'away)
              (memq +my/telegram-control '(answer prompt))))))

(defun +my/telegram--crew-where (agent then)
  "Where AGENT's messages go, to THEN as `+my/telegram-bot-send' arguments:
its topic in its crew's group (its General, labelled, when Telegram
refused it a topic); its crew not linked, your chat with the bot (none)."
  (if (+my/telegram--crew-linked-p agent)
      (+my/telegram-crew-topic agent (lambda (chat thread)
                                       (funcall then (append (list :chat chat :thread thread)
                                                             (unless thread (list :label (+my/telegram--agent-name agent)))))))
    (funcall then nil)))

(defun +my/telegram--crew-state-h (agent old new)
  "AGENT's state changed (`agent-workspace-state-change-functions'): its hand
raised, to Telegram with its options; lowered (answered in Emacs), said."
  (cond
   ((and (eq new 'hand) (not (eq old 'hand)) (+my/telegram--crew-answering-p agent))
    (let* ((labels (seq-remove (lambda (label) (equal label "Go to it"))
                               (mapcar #'car (agent-workspace-hand-options agent))))
           (key (agent-workspace--ask-key (agent-workspace-agent-ask agent)))
           (text (format "%s %s" (+my/telegram--agent-name agent) (agent-workspace-state-text agent))))
      ;; Kept at once (its handle once sent): lowered meanwhile, not sent.
      (puthash agent (list :key key) +my/telegram--hands)
      (+my/telegram--crew-where
       agent
       (lambda (where)
         (when-let* ((entry (gethash agent +my/telegram--hands))
                     ((equal (plist-get entry :key) key)))
           (plist-put entry :handle
                      (apply #'+my/telegram-bot-send
                             (if labels text (concat text "\n\nAnswer it in Emacs."))
                             :buttons (and labels (list (mapcar (lambda (label) (cons label label)) labels)))
                             :about (list :agent agent)
                             :open (+my/telegram--agent-open agent)
                             :still (lambda () (and (eq (agent-workspace-agent-state agent) 'hand)
                                                    (equal (agent-workspace--ask-key (agent-workspace-agent-ask agent))
                                                           key)))
                             :callback (lambda (label _about) (+my/telegram--hand-press agent label))
                             where)))))))
   ((and (eq old 'hand) (not (eq new 'hand)))
    (when-let* ((entry (gethash agent +my/telegram--hands)))
      (remhash agent +my/telegram--hands)
      (when (plist-get entry :handle)
        (+my/telegram-bot-answered (plist-get entry :handle) "answered in Emacs"))))))

(defun +my/telegram--hand-press (agent label)
  "LABEL pressed for AGENT's hand: answered, if it's still that hand."
  (when-let* ((entry (gethash agent +my/telegram--hands))
              ((plist-get entry :handle)))
    (remhash agent +my/telegram--hands)
    (condition-case err
        (progn (agent-workspace-hand-answer agent label (plist-get entry :key))
               (+my/telegram--settled (plist-get entry :handle) label))
      (user-error
       (+my/telegram-bot-answered (plist-get entry :handle)
                                  (format "not answered: %s" (error-message-string err)))))))

;; YOUR MESSAGE TO AN AGENT OR A ROLE
(defun +my/telegram-crew-send (to text)
  "TEXT from you to TO in a crew (an agent's name, or a ROLE), the way the
room sends yours: each agent's prompt, queued while it works; the room says
so, from Telegram. The agents it went to, named; a user error if no crew
has TO."
  (let ((found (and (featurep 'agent-workspace-core)
                    (seq-some (lambda (project)
                                (pcase-let ((`(,agents . ,message)
                                             (agent-workspace--recipients project (format "#%s %s" to text))))
                                  (and agents (list project agents message))))
                              (agent-workspace-crews)))))
    (pcase-let ((`(,project ,agents ,message) found))
      (unless agents
        (user-error "No crew has an agent or role %s" to))
      (dolist (agent agents)
        (agent-workspace-send agent message :submit t))
      (agent-workspace-room-post project :kind 'you
                                 :to (if (cdr agents) "all" (agent-workspace-agent-name (car agents)))
                                 :text (concat message "  (from Telegram)"))
      (mapconcat #'+my/telegram--agent-name agents ", "))))

(defun +my/telegram--crew-message-h (message about)
  "Your reply to an agent's hand (ABOUT :agent): sent to it, with
`+my/telegram-control' prompt. Non-nil if taken."
  (when-let* ((agent (plist-get about :agent)))
    (let ((text (string-trim (or (plist-get message :text) ""))))
      (cond ((string-empty-p text) nil)
            ((not (eq +my/telegram-control 'prompt))
             (+my/telegram-bot-say "Telegram may answer your agents here, not prompt them: (setq +my/telegram-control 'prompt) in config.el.")
             t)
            (t (+my/telegram-bot-say
                (format "→ %s" (condition-case err
                                   (+my/telegram-crew-send (agent-workspace-agent-name agent) text)
                                 (user-error (error-message-string err)))))
               t)))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram--crew-message-h)
(add-hook 'agent-workspace-state-change-functions #'+my/telegram--crew-state-h)
