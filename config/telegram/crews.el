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
;;
;; A QUESTION IN ITS SESSION (agent-shell's form: Claude Code's
;; AskUserQuestion's): its options as buttons, the same way; one taking
;; your own words (its "Other", or a text field) says so: what you write in
;; its topic, or a reply to it, is its answer (config/telegram/crew-talk.el,
;; `agent-workspace-hand-answer-text'), its message settled "answered".

(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-ask "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-hand-options "agent-workspace-hands")
(declare-function agent-workspace-hand-answer "agent-workspace-hands")
(declare-function agent-workspace-hand-answer-text "agent-workspace-hands")
(declare-function agent-workspace-hand-takes-text-p "agent-workspace-hands")
(declare-function agent-workspace--session-text-values "agent-workspace-hands")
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
(defun +my/telegram--hand-question-p (agent)
  "Non-nil if AGENT's hand is raised for a question in its session
\(agent-shell's form: Claude Code's AskUserQuestion's), not one on its
canvas (whose answer is a prompt): your words go to it as its answer."
  (and (eq (agent-workspace-agent-state agent) 'hand)
       (let ((ask (agent-workspace-agent-ask agent)))
         (and (eq (plist-get ask :kind) 'question) (not (plist-member ask :canvas))))))

(defun +my/telegram--hand-takes-text-p (agent)
  "Non-nil if AGENT's question in its session takes your own words: one
question with a free answer (its \"Other\"), a text field alone, or one
question asked as a permission (Qwen Code's). An agent workspace before
`agent-workspace-hand-takes-text-p': its form's alone."
  (and (+my/telegram--hand-question-p agent)
       (cond ((fboundp 'agent-workspace-hand-takes-text-p)
              (agent-workspace-hand-takes-text-p agent))
             ((fboundp 'agent-workspace--session-text-values)
              (agent-workspace--session-text-values agent "")))
       t))

(defun +my/telegram--hand-buttons-p (agent)
  "Non-nil if AGENT's raised hand has options to press, not just \"Go to it\"."
  (seq-some (lambda (option) (not (equal (car option) "Go to it")))
            (agent-workspace-hand-options agent)))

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
           (words (+my/telegram--hand-takes-text-p agent))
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
                             (concat text
                                     (cond ((not words) (if labels "" "\n\nAnswer it in Emacs."))
                                           ;; In its topic, what you write there;
                                           ;; in General, a reply to it.
                                           ((plist-get where :thread)
                                            (if labels "\n\nOr write your own answer here." "\n\nWrite your answer here."))
                                           (labels "\n\nOr reply to this with your own answer.")
                                           (t "\n\nReply to this with your answer.")))
                             :buttons (and labels (list (mapcar (lambda (label) (cons label label)) labels)))
                             ;; Its key: a reply to it answers this hand alone.
                             :about (list :agent agent :hand key)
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

(defun +my/telegram--hand-answer-text (agent text &optional key)
  "Answer AGENT's question in its session with TEXT, your own words
\(`agent-workspace-hand-answer-text'), only while it's its hand KEY's if
given: its message here settled, \"answered\". Else a user error, nothing
answered, its message as it was."
  (let ((entry (gethash agent +my/telegram--hands))
        (lines (split-string (string-trim text) "\n")))
    ;; Forgotten first: its hand lowered within the answer isn't "answered
    ;; in Emacs". Kept again if it wasn't answered.
    (remhash agent +my/telegram--hands)
    (condition-case err
        (agent-workspace-hand-answer-text agent text key)
      (user-error
       (when entry (puthash agent entry +my/telegram--hands))
       (signal (car err) (cdr err))))
    (when-let* ((handle (plist-get entry :handle)))
      (+my/telegram-bot-settled
       handle (format "answered: %s%s" (truncate-string-to-width (car lines) 60 nil nil "…")
                      (if (cdr lines) " …" ""))))))

(add-hook 'agent-workspace-state-change-functions #'+my/telegram--crew-state-h)
