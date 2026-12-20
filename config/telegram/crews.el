;;; $DOOMDIR/config/telegram/crews.el -*- lexical-binding: t; -*-
;; A crew's agents' raised hands, answered from its group (config/
;; telegram.el, A CREW'S GROUP). Loaded from config/telegram.el.
;;
;; An agent of a crew linked to a group (config/telegram/groups.el) raising
;; its hand (`agent-workspace-state-change-functions': hand), while you're
;; away or in a turn you started from Telegram (linking the group was the
;; consent): "ada (builder) wants to run npm install" in its topic (else
;; the Requests topic: NO THREAD OPEN below), its options as buttons
;; (`agent-workspace-hand-options'), as many a row as a phone shows uncut,
;; one too long for a button cut there, whole in the message above them
;; (config/telegram/bot.el's rule); a press answers it as its app would
;; (`agent-workspace-hand-answer', with the hand's key: changed meanwhile,
;; nothing answered). One whose only option is "Go to it": in Emacs.
;; Answered in Emacs first: said there. A crew not linked: nothing reaches
;; Telegram.
;;
;; A QUESTION IN ITS SESSION (agent-shell's form: Claude Code's
;; AskUserQuestion's): its options as buttons, the same way; one taking
;; your own words (its "Other", or a text field) says so: what you write in
;; its topic, or a reply to it, is its answer (config/telegram/crew-talk.el,
;; `agent-workspace-hand-answer-text'), its message settled "answered".
;;
;; SEVERAL QUESTIONS (two or more at once, or one picking several
;; options): each its own message under its hand's, its options as buttons,
;; your picks kept until you Submit them all (config/telegram/
;; crew-questions.el).
;;
;; NO THREAD OPEN (`+my/telegram-crew-thread-open-p'), or Telegram refused
;; it a topic: its hand is a request in its crew's Requests topic (config/
;; telegram/crew-requests.el), headed by the agent and its issue, a reply
;; to it answering it in your words; answered, it says what was chosen and
;; by whom (you from Telegram, in Emacs, or the agent gone on without it).
;; That topic off or refused too: its group's General, labelled. Its thread
;; closed while its hand waits there (config/telegram/crew-threads.el):
;; asked again there (`+my/telegram--hand-move').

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

(defvar +my/telegram--hands (make-hash-table :test #'eq)
  "Each raised hand sent: AGENT → (:handle :key).")

(defun +my/telegram--agent-name (agent)
  (format "%s (%s)" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)))

;; WHERE AN AGENT'S MESSAGES GO
(defun +my/telegram--crew-linked-p (agent)
  "Non-nil if AGENT's crew is linked to a group (config/telegram/groups.el)."
  (+my/telegram-group (agent-workspace-agent-project agent)))

(defun +my/telegram--crew-where (agent then)
  "Where AGENT's messages go, its crew linked, to THEN as
`+my/telegram-bot-send' arguments: its topic in its crew's group, its
thread open (`+my/telegram-crew-thread-open-p'); else, or when Telegram
refused it a topic, its group's General, labelled."
  (let ((general (lambda (chat)
                   (funcall then (list :chat chat :thread nil :label (+my/telegram--agent-name agent))))))
    (cond ((not (+my/telegram--crew-linked-p agent)))
          ((+my/telegram-crew-thread-open-p agent)
           (+my/telegram-crew-topic agent (lambda (chat thread)
                                            (if thread
                                                (funcall then (list :chat chat :thread thread))
                                              (funcall general chat)))))
          (t (funcall general (+my/telegram-group (agent-workspace-agent-project agent)))))))

(defun +my/telegram--crew-asks-where (agent then)
  "Where AGENT's raised hand goes, its crew linked, to THEN as
`+my/telegram-bot-send' arguments: its topic, its thread open
\(`+my/telegram-crew-thread-open-p'); else, or Telegram refused it a
topic, its crew's Requests topic (:request t among them,
`+my/telegram-crew-requests-where'), or that refused too, its group's
General, labelled."
  (if (+my/telegram-crew-thread-open-p agent)
      (+my/telegram-crew-topic agent (lambda (chat thread)
                                       (if thread
                                           (funcall then (list :chat chat :thread thread))
                                         (+my/telegram-crew-requests-where agent then))))
    (+my/telegram-crew-requests-where agent then)))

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

(defun +my/telegram--hand-buttons (labels)
  "A raised hand's buttons, its options LABELS: as many a row as a phone
shows uncut (`+my/telegram-bot-per-row'), each as its button shows it
\(`+my/telegram-bot-short-labels'), its value its whole label; nil for
none."
  (when labels
    (let ((shorts (+my/telegram-bot-short-labels labels)))
      (seq-split (cl-mapcar #'cons shorts labels) (+my/telegram-bot-per-row shorts)))))

(defun +my/telegram--hand-options-text (labels)
  "A raised hand's options LABELS too long for a button, whole, as its
message lists them above its buttons: \"• **BUTTON**: OPTION\" each, a
paragraph; \"\" for none."
  (let ((cut (seq-remove (lambda (option) (equal (car option) (cdr option)))
                         (cl-mapcar #'cons (+my/telegram-bot-short-labels labels) labels))))
    (if cut
        (concat "\n\n" (mapconcat (lambda (option) (format "• **%s**: %s" (car option) (cdr option))) cut "\n"))
      "")))

(defun +my/telegram--hand-hint (labels words topic)
  "How to answer a raised hand, under it: LABELS its options' (buttons),
WORDS non-nil if your own words answer it, TOPIC non-nil in its agent's
topic (what you write there answers it; elsewhere, a reply to it)."
  (cond ((not words) (if labels "" "\n\nAnswer it in Emacs."))
        (topic (if labels "\n\nOr write your own answer here." "\n\nWrite your answer here."))
        (labels "\n\nOr reply to this with your own answer.")
        (t "\n\nReply to this with your answer.")))

(defun +my/telegram--crew-state-h (agent old new)
  "AGENT's state changed (`agent-workspace-state-change-functions'): its hand
raised, to Telegram with its options (its topic, else the Requests
topic); lowered (answered in Emacs, or the agent gone on), said."
  (cond
   ((and (eq new 'hand) (not (eq old 'hand)) (+my/telegram--crew-answering-p agent))
    (let* ((questions (+my/telegram--hand-questions agent))
           (labels (unless questions
                     (seq-remove (lambda (label) (equal label "Go to it"))
                                 (mapcar #'car (agent-workspace-hand-options agent)))))
           (key (agent-workspace--ask-key (agent-workspace-agent-ask agent)))
           (words (and (not questions) (+my/telegram--hand-takes-text-p agent)))
           (asked (agent-workspace-state-text agent))
           ;; As many a row as a phone shows uncut; those cut whole above.
           (buttons (+my/telegram--hand-buttons labels))
           (listed (+my/telegram--hand-options-text labels))
           ;; Its key: a reply to it answers this hand alone.
           (about (list :agent agent :hand key))
           (still (lambda () (and (eq (agent-workspace-agent-state agent) 'hand)
                                  (equal (agent-workspace--ask-key (agent-workspace-agent-ask agent)) key))))
           (callback (lambda (label _about) (+my/telegram--hand-press agent label))))
      ;; Kept at once (its handle once sent): lowered meanwhile, not sent.
      (puthash agent (list :key key) +my/telegram--hands)
      (+my/telegram--crew-asks-where
       agent
       (lambda (where)
         (when-let* ((entry (gethash agent +my/telegram--hands))
                     ((equal (plist-get entry :key) key)))
           (let ((request (plist-get where :request))
                 (hint (lambda (topic) (if questions
                                           (+my/telegram--questions-hint questions)
                                         (concat listed (+my/telegram--hand-hint labels words topic))))))
             (plist-put entry :request request)
             (plist-put entry :handle
                        (if request
                            (+my/telegram-crew-request-send
                             'hand agent asked where :hint (funcall hint nil)
                             :buttons buttons :about about :still still :callback callback)
                          (apply #'+my/telegram-bot-send
                                 (concat (format "%s %s" (+my/telegram--agent-name agent) asked)
                                         (funcall hint (plist-get where :thread)))
                                 :buttons buttons :about about :still still :callback callback
                                 where)))
             ;; Under it, each question its own message (crew-questions.el).
             (when questions
               (+my/telegram--questions-send agent entry questions where still))))))))
   ((and (eq old 'hand) (not (eq new 'hand)))
    (when-let* ((entry (gethash agent +my/telegram--hands)))
      (remhash agent +my/telegram--hands)
      (if (eq new 'working)
          (+my/telegram--hand-settle entry 'emacs)
        (+my/telegram--hand-settle
         entry 'on (format "%s is %s now" (agent-workspace-agent-name agent)
                           (or (nth 2 (assq new +my/telegram-crew-board--states)) new))))))))

(defun +my/telegram--hand-settle (entry how &optional what)
  "ENTRY's hand (`+my/telegram--hands''s) no longer waits: its message (once
sent) says so, its buttons gone, and each of its questions' (crew-
questions.el). HOW: `you', you chose WHAT from Telegram; `declined', you
declined its questions there; `emacs', answered in Emacs; `on', its
agent went on without it (WHAT: where it is now); `not', not answered
\(WHAT: why). In its agent's topic, as it always did (\"answered in
Emacs\" for `on' too); in the Requests topic, by whom too."
  (dolist (question (plist-get entry :questions))
    (+my/telegram--question-settle question how what))
  (when-let* ((handle (plist-get entry :handle)))
    (if (plist-get entry :request)
        (+my/telegram-crew-request-settle handle
                                          (pcase how
                                            ('you (format "✓ %s · you, from Telegram" what))
                                            ('declined "✓ declined · you, from Telegram")
                                            ('emacs "✓ answered in Emacs")
                                            ('on (format "— no longer asked: %s" what))
                                            (_ (format "— not answered: %s" what)))
                                          (and (memq how '(you declined)) 'telegram))
      (pcase how
        ('you (+my/telegram-bot-settled handle what))
        ('declined (+my/telegram-bot-settled handle "declined"))
        ('not (+my/telegram-bot-answered handle (format "not answered: %s" what)))
        (_ (+my/telegram-bot-answered handle "answered in Emacs"))))))

(defun +my/telegram--hand-request (agent)
  "AGENT's raised hand, if it's a request in its crew's Requests topic
there now: (THREAD . MESSAGE), the topic's and its message's ids; else
nil."
  (when-let* ((entry (gethash agent +my/telegram--hands))
              ((plist-get entry :request))
              (handle (plist-get entry :handle))
              (message (+my/telegram-bot-message-id handle))
              (thread (+my/telegram-bot-handle-thread handle)))
    (cons thread message)))

(defun +my/telegram--hand-move (agent)
  "AGENT's raised hand, sent to its thread now closed (config/telegram/
crew-threads.el: its topic deleted, its messages with it): asked again
where it goes now, its crew's Requests topic; its first messages no
longer waiting. Non-nil if it was there."
  (when-let* ((entry (gethash agent +my/telegram--hands))
              ((plist-get entry :handle))
              ((not (plist-get entry :request))))
    (remhash agent +my/telegram--hands)
    (dolist (handle (cons (plist-get entry :handle)
                          (mapcar (lambda (question) (plist-get question :handle)) (plist-get entry :questions))))
      (when handle
        (+my/telegram-bot-mark-answered handle 'emacs)))
    (+my/telegram--crew-state-h agent nil 'hand)
    t))

(defun +my/telegram--hand-press (agent label)
  "LABEL pressed for AGENT's hand: answered, if it's still that hand."
  (when-let* ((entry (gethash agent +my/telegram--hands))
              ((plist-get entry :handle)))
    (remhash agent +my/telegram--hands)
    (condition-case err
        (progn (agent-workspace-hand-answer agent label (plist-get entry :key))
               (+my/telegram--hand-settle entry 'you label))
      (user-error
       (+my/telegram--hand-settle entry 'not (error-message-string err))))))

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
    (when entry
      (+my/telegram--hand-settle
       entry 'you (format "answered: %s%s" (truncate-string-to-width (car lines) 60 nil nil "…")
                          (if (cdr lines) " …" ""))))))

(add-hook 'agent-workspace-state-change-functions #'+my/telegram--crew-state-h)
