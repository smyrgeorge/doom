;;; $DOOMDIR/config/telegram/crews.el -*- lexical-binding: t; -*-
;; A crew's agents' raised hands, answered from its group (config/
;; telegram.el, A CREW'S GROUP). Loaded from config/telegram.el.
;;
;; An agent of a crew linked to a group (config/telegram/groups.el) raising
;; its hand (`agent-workspace-state-change-functions': hand), while you're
;; away or in a turn you started from Telegram (linking the group was the
;; consent): "ada (builder) wants to run npm install" in its topic (its
;; group's General, labelled, when Telegram refused it a topic), its
;; options as buttons (`agent-workspace-hand-options'); a press answers it
;; as its app would (`agent-workspace-hand-answer', with the hand's key:
;; changed meanwhile, nothing answered). One whose only option is "Go to
;; it": in Emacs. Answered in Emacs first: said there. A crew not linked:
;; nothing reaches Telegram.

(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-ask "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-hand-options "agent-workspace-hands")
(declare-function agent-workspace-hand-answer "agent-workspace-hands")
(declare-function agent-workspace--ask-key "agent-workspace-hands")
(declare-function agent-workspace-open "agent-workspace")
(declare-function agent-workspace-select "agent-workspace-app")

(defvar +my/telegram--hands (make-hash-table :test #'eq)
  "Each raised hand sent: AGENT → (:handle :key).")

(defun +my/telegram--agent-name (agent)
  (format "%s (%s)" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)))

(defun +my/telegram--agent-open (agent)
  (lambda ()
    (let ((default-directory (agent-workspace-agent-project agent)))
      (agent-workspace-open))
    (agent-workspace-select agent t)))

;; WHERE AN AGENT'S MESSAGES GO
(defun +my/telegram--crew-linked-p (agent)
  "Non-nil if AGENT's crew is linked to a group (config/telegram/groups.el)."
  (+my/telegram-group (agent-workspace-agent-project agent)))

(defun +my/telegram--crew-where (agent then)
  "Where AGENT's messages go, its crew linked, to THEN as
`+my/telegram-bot-send' arguments: its topic in its crew's group (its
General, labelled, when Telegram refused it a topic)."
  (+my/telegram-crew-topic agent (lambda (chat thread)
                                   (funcall then (append (list :chat chat :thread thread)
                                                         (unless thread (list :label (+my/telegram--agent-name agent))))))))

;; A RAISED HAND
(defun +my/telegram--crew-answering-p (agent)
  "Non-nil if AGENT's raised hands go to Telegram now (see above)."
  (and (+my/telegram-bot-paired-p)
       (+my/telegram--crew-linked-p agent)
       (or (and (fboundp '+my/presence) (eq (+my/presence) 'away))
           (+my/telegram-crew-from-telegram-p agent))))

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
               (+my/telegram-bot-settled (plist-get entry :handle) label))
      (user-error
       (+my/telegram-bot-answered (plist-get entry :handle)
                                  (format "not answered: %s" (error-message-string err)))))))

(add-hook 'agent-workspace-state-change-functions #'+my/telegram--crew-state-h)
