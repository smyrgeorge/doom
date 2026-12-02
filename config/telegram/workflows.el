;;; $DOOMDIR/config/telegram/workflows.el -*- lexical-binding: t; -*-
;; From Telegram: agent workflows' runs answered while you're away
;; (config/telegram.el, ANSWERING FROM TELEGRAM). Loaded from
;; config/telegram.el.
;;
;; A run waiting for you (`agent-workflow-needs-you-functions'), with what it
;; asks (`agent-workflow-asking'): its approval ([Approve] [Reject…], a
;; rejection's note your reply to Telegram's question), an ask: step (its
;; options; several: Done), a step broken, its retries used up, a merge or a
;; branch waiting, its issue closed (the pane's own choices: Go on, Skip its
;; step, Stop...). Each answered as the run's pane would, by "telegram" (its
;; journal says who). Its budget used up (a form): "in Emacs". A run failed:
;; told. Its agent asking in its session (a permission, a question):
;; config/telegram/answers.el's, titled by its run and job. Answered in Emacs
;; first (its journal's "answered", by you): the message says so.

(defvar agent-workflow--agent)
(declare-function agent-workflow-asking "agent-workflow-back")
(declare-function agent-workflow-run-name "agent-workflow-runs")
(declare-function agent-workflow--agent-run "agent-workflow-runs")
(declare-function agent-workflow--ask-asked "agent-workflow-answers")
(declare-function agent-workflow-pane "agent-workflow-pane")
(declare-function agent-workflow--approve "agent-workflow-answers")
(declare-function agent-workflow--reject "agent-workflow-answers")
(declare-function agent-workflow--answer "agent-workflow-answers")
(declare-function agent-workflow--confirm "agent-workflow-back")

(add-to-list '+my/telegram-answered-kinds 'agent-workflow-needs-you)

(defvar +my/telegram--runs (make-hash-table :test #'eq)
  "Each run waiting, sent: RUN → (:handle :job :kind :picked).")

(defconst +my/telegram-workflow-choices
  '((retries ("Go on" . "go") ("Skip its step" . "skip") ("Stop" . "stop"))
    (broke ("Go on" . "go") ("Skip its step" . "skip") ("Stop" . "stop"))
    (interrupted ("Go on" . "go") ("Skip its step" . "skip") ("Stop" . "stop"))
    (merge ("Go on" . "go") ("Stop" . "stop"))
    (moved ("Go on" . "go") ("Stop" . "stop"))
    (protected ("Go on" . "go") ("Stop" . "stop"))
    (closed ("Go on (its issue in progress again)" . "go") ("Cancel the run" . "cancel")))
  "A run's waits answered with `agent-workflow--confirm', and their choices
\(the pane's): (KIND (LABEL . CHOICE)...).")

;; A RUN'S AGENT'S SESSION, TITLED BY ITS RUN
(defun +my/telegram--run-session-title (buffer)
  "BUFFER's title if it's a run's agent's session: its run and job."
  (when-let* ((agent (and (local-variable-p 'agent-workflow--agent buffer)
                          (buffer-local-value 'agent-workflow--agent buffer)))
              (found (agent-workflow--agent-run agent)))
    (format "%s, %s" (agent-workflow-run-name (car found)) (cdr found))))

(add-hook '+my/telegram-session-title-functions #'+my/telegram--run-session-title)

;; A RUN WAITING FOR YOU
(defun +my/telegram--run-answering-p ()
  (and (fboundp '+my/presence) (eq (+my/presence) 'away)
       (+my/telegram-bot-paired-p)
       (memq +my/telegram-control '(answer prompt))))

(defun +my/telegram--run-needs-you-h (run why)
  "RUN waits for you on WHY (`agent-workflow-needs-you-functions'): what it
asks to Telegram, with its choices, if you're away."
  (when (+my/telegram--run-answering-p)
    (pcase-let* ((`(,job . ,ask) (agent-workflow-asking run))
                 (kind (plist-get ask :kind))
                 (name (agent-workflow-run-name run))
                 (open (lambda () (agent-workflow-pane run 'select))))
      (cond
       ((null ask)
        ;; Failed: told. Its agent asking in its session: answers.el's.
        (when (string-prefix-p "failed" (or why ""))
          (+my/telegram-bot-send (format "%s %s" name why) :open open :about (list :run run))))
       ((eq kind 'approve)
        (+my/telegram--run-send run job kind (format "%s: %s" name why)
                                '((("Approve" . approve) ("Reject…" . reject)))))
       ((eq kind 'ask)
        (pcase-let* ((`(,_ ,step ,_) (agent-workflow--ask-asked run job))
                     (labels (mapcar (lambda (option) (plist-get option :label)) (plist-get step :options))))
          (+my/telegram--run-send run job kind
                                  (format "%s: %s%s" name why (if (plist-get step :multiple) "\n\nPick, then Done." ""))
                                  (append (mapcar (lambda (label) (list (cons label (list :pick label)))) labels)
                                          (and (plist-get step :multiple) (list (list (cons "Done" '(:done)))))))))
       ((assq kind +my/telegram-workflow-choices)
        (+my/telegram--run-send run job kind (format "%s: %s" name why)
                                (list (mapcar (lambda (choice) (cons (car choice) (list :confirm (cdr choice))))
                                              (alist-get kind +my/telegram-workflow-choices)))))
       (t
        (+my/telegram-bot-send (format "%s: %s\n\nAnswer it in Emacs." name why)
                               :open open :about (list :run run)))))))

(defun +my/telegram--run-send (run job kind text buttons)
  "Send TEXT with BUTTONS for RUN's JOB waiting (KIND); its message kept."
  (puthash run
           (list :job job :kind kind :picked nil
                 :handle (+my/telegram-bot-send
                          text :buttons buttons
                          :about (list :run run :job job :kind kind)
                          :open (lambda () (agent-workflow-pane run 'select))
                          :still (lambda () (+my/telegram--run-still-asks-p run (list :job job :kind kind)))
                          :callback (lambda (value _about) (+my/telegram--run-press run value))))
           +my/telegram--runs))

(defun +my/telegram--run-still-asks-p (run entry)
  "Non-nil if RUN still waits on what ENTRY was sent for."
  (pcase-let ((`(,job . ,ask) (agent-workflow-asking run)))
    (and ask (equal job (plist-get entry :job)) (eq (plist-get ask :kind) (plist-get entry :kind)))))

(defun +my/telegram--run-settle (run text)
  "RUN's message settled from Telegram with TEXT."
  (when-let* ((entry (gethash run +my/telegram--runs)))
    (remhash run +my/telegram--runs)
    (+my/telegram--settled (plist-get entry :handle) text)))

(defun +my/telegram--run-press (run value)
  "VALUE pressed on RUN's message: answered as its pane would, by telegram."
  (let ((entry (gethash run +my/telegram--runs)))
    (cond
     ((not (and entry (+my/telegram--run-still-asks-p run entry)))
      (when entry (+my/telegram-bot-answered (plist-get entry :handle) "answered already, in Emacs"))
      (remhash run +my/telegram--runs))
     ((eq value 'approve)
      (agent-workflow--approve run :by "telegram")
      (+my/telegram--run-settle run "Approved"))
     ((eq value 'reject)
      (+my/telegram-bot-send "Why? Reply to this message: its agent is told it."
                             :about (list :run run :job (plist-get entry :job) :reject t)))
     ((eq (car-safe value) :pick)
      (let ((step (nth 1 (agent-workflow--ask-asked run (plist-get entry :job)))))
        (if (plist-get step :multiple)
            (let ((picked (plist-get entry :picked)))
              (plist-put entry :picked (if (member (cadr value) picked) (delete (cadr value) picked)
                                         (append picked (list (cadr value))))))
          (agent-workflow--answer run (plist-get entry :job) (list (cadr value)) :by "telegram")
          (+my/telegram--run-settle run (cadr value)))))
     ((eq (car-safe value) :done)
      (let ((picked (plist-get entry :picked)))
        (if (not picked)
            (+my/telegram-bot-say "Pick one first.")
          (agent-workflow--answer run (plist-get entry :job) picked :by "telegram")
          (+my/telegram--run-settle run (string-join picked ", ")))))
     ((eq (car-safe value) :confirm)
      (agent-workflow--confirm run (cadr value) :by "telegram")
      (+my/telegram--run-settle run (car (rassoc (cadr value) (alist-get (plist-get entry :kind) +my/telegram-workflow-choices))))))))

(defun +my/telegram--run-message-h (message about)
  "Your reply to a rejection's question (ABOUT :reject): the run's result
rejected with it. Non-nil if taken (`+my/telegram-bot-message-functions')."
  (when (plist-get about :reject)
    (let* ((run (plist-get about :run))
           (entry (gethash run +my/telegram--runs))
           (note (string-trim (or (plist-get message :text) ""))))
      (cond ((string-empty-p note) (+my/telegram-bot-say "A note, please: its agent is told it."))
            ((not (and entry (+my/telegram--run-still-asks-p run entry)))
             (+my/telegram-bot-say "That was answered already."))
            (t (agent-workflow--reject run note :by "telegram")
               (+my/telegram--run-settle run (format "Rejected: %s" note))))
      t)))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram--run-message-h)

(defun +my/telegram--run-journal-h (run event data)
  "RUN's journal got EVENT (DATA): answered in Emacs (not by telegram), its
message says so (`agent-workflow-journal-functions')."
  (when (and (equal event "answered")
             (not (equal (plist-get data :by) "telegram")))
    (when-let* ((entry (gethash run +my/telegram--runs)))
      (remhash run +my/telegram--runs)
      (+my/telegram-bot-answered (plist-get entry :handle) "answered in Emacs"))))

(add-hook 'agent-workflow-needs-you-functions #'+my/telegram--run-needs-you-h)
(add-hook 'agent-workflow-journal-functions #'+my/telegram--run-journal-h)
