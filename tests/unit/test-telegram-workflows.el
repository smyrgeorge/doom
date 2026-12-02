;;; tests/unit/test-telegram-workflows.el -*- lexical-binding: t; -*-
;; config/telegram/workflows.el, on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired, you away: a run waiting for you reaches
;; Telegram with its choices, and what you press answers it as its pane
;; would, by telegram: an approval (Approve; Reject… then your reply as its
;; note), an ask: step (one, or several then Done), a broken step's Go on /
;; Skip / Stop; its budget: in Emacs; a failure told; answered in Emacs
;; first: said. A run's agent's session titled by its run and job. The
;; agent-workflow package's functions stood in for: a run is a plist here.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +test-telegram-workflows--asking nil "What the run asks: (JOB . ASK).")
(defvar +test-telegram-workflows--step nil "The ask: step's spec.")
(defvar +test-telegram-workflows--done nil "What the run was told, the latest first.")
(defvar agent-workflow--agent)

(defmacro +test-telegram-workflows (&rest body)
  "BODY on the stand-in Telegram, the bot paired, you away, a run `run'
\(doom-a1b · feature) whose answers are recorded."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+test-telegram-workflows--done nil)
           (+test-telegram-workflows--asking nil)
           (+my/telegram-control 'answer)
           (+my/presence-change-functions nil)
           (run (list :name "doom-a1b · feature")))
       (+my/presence-set 'away)
       (cl-letf (((symbol-function 'agent-workflow-asking) (lambda (_run) +test-telegram-workflows--asking))
                 ((symbol-function 'agent-workflow-run-name) (lambda (run) (plist-get run :name)))
                 ((symbol-function 'agent-workflow--ask-asked)
                  (lambda (_run job) (list job +test-telegram-workflows--step 1)))
                 ((symbol-function 'agent-workflow-pane) #'ignore)
                 ((symbol-function 'agent-workflow--approve)
                  (lambda (_run &rest args) (push (cons 'approve args) +test-telegram-workflows--done)))
                 ((symbol-function 'agent-workflow--reject)
                  (lambda (_run note &rest args) (push (cons 'reject (cons note args)) +test-telegram-workflows--done)))
                 ((symbol-function 'agent-workflow--answer)
                  (lambda (_run job picks &rest args) (push (append (list 'answer job picks) args) +test-telegram-workflows--done)))
                 ((symbol-function 'agent-workflow--confirm)
                  (lambda (_run choice &rest args) (push (append (list 'confirm choice) args) +test-telegram-workflows--done))))
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (clrhash +my/telegram--runs))))))

(defun +test-telegram-workflows--buttons ()
  (mapcar (lambda (row) (mapcar (lambda (b) (plist-get b :text)) row))
          (plist-get (plist-get (+test-telegram-bot-last-sent) :reply_markup) :inline_keyboard)))

(defun +test-telegram-workflows--press (label)
  (let* ((params (+test-telegram-bot-last-sent))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id))
    (+test-telegram-settle 0.1)))

(defun +test-telegram-workflows--wait-sent (n)
  (+test-telegram-wait (lambda () (>= (length +test-telegram-bot-sent) n)) (format "%d sent" n)))

;; ====== AN APPROVAL ======

(ert-deftest telegram-workflows/approved ()
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("build" :kind approve :step 2))
    (+my/telegram--run-needs-you-h run "build: approve its result")
    (+test-telegram-workflows--wait-sent 1)
    (should (equal (plist-get (+test-telegram-bot-last-sent) :text) "doom-a1b · feature: build: approve its result"))
    (should (equal (+test-telegram-workflows--buttons) '(("Approve" "Reject…"))))
    (+test-telegram-workflows--press "Approve")
    (should (equal (car +test-telegram-workflows--done) '(approve :by "telegram")))))

(ert-deftest telegram-workflows/rejected-with-a-note ()
  "Reject…: asked why; your reply, the rejection's note (its agent told)."
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("build" :kind approve :step 2))
    (+my/telegram--run-needs-you-h run "build: approve its result")
    (+test-telegram-workflows--wait-sent 1)
    (+test-telegram-workflows--press "Reject…")
    (+test-telegram-workflows--wait-sent 2)
    (should (string-prefix-p "Why?" (plist-get (+test-telegram-bot-last-sent) :text)))
    (+test-telegram-bot-message "the tests don't cover the edge case"
                                :reply-to (plist-get (+test-telegram-bot-last-sent) :message_id))
    (+test-telegram-wait (lambda () +test-telegram-workflows--done) "rejected")
    (should (equal (car +test-telegram-workflows--done)
                   '(reject "the tests don't cover the edge case" :by "telegram")))))

;; ====== AN ASK: STEP ======

(ert-deftest telegram-workflows/an-ask-step ()
  "Its options; several: picks, then Done."
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("plan" :kind ask :step 1)
          +test-telegram-workflows--step '(:ask "Which approach?" :options ((:label "Small fix") (:label "Rewrite"))))
    (+my/telegram--run-needs-you-h run "plan asks you: Which approach?")
    (+test-telegram-workflows--wait-sent 1)
    (should (equal (+test-telegram-workflows--buttons) '(("Small fix") ("Rewrite"))))
    (+test-telegram-workflows--press "Rewrite")
    (should (equal (car +test-telegram-workflows--done) '(answer "plan" ("Rewrite") :by "telegram")))
    (setq +test-telegram-workflows--step '(:ask "Which checks?" :multiple t :options ((:label "lint") (:label "tests") (:label "e2e"))))
    (+my/telegram--run-needs-you-h run "plan asks you: Which checks?")
    (+test-telegram-workflows--wait-sent 2)
    (+test-telegram-workflows--press "lint")
    (+test-telegram-workflows--press "e2e")
    (+test-telegram-workflows--press "Done")
    (should (equal (car +test-telegram-workflows--done) '(answer "plan" ("lint" "e2e") :by "telegram")))))

;; ====== THE OTHER WAITS ======

(ert-deftest telegram-workflows/a-broken-step ()
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("build" :kind broke :step 0 :what "exit 2"))
    (+my/telegram--run-needs-you-h run "build: its step broke")
    (+test-telegram-workflows--wait-sent 1)
    (should (equal (+test-telegram-workflows--buttons) '(("Go on" "Skip its step" "Stop"))))
    (+test-telegram-workflows--press "Skip its step")
    (should (equal (car +test-telegram-workflows--done) '(confirm "skip" :by "telegram")))))

(ert-deftest telegram-workflows/its-budget-in-emacs-a-failure-told ()
  "Its budget (a form): in Emacs, no buttons. Failed: told. Its agent
asking in its session (nothing asked of the run): not here."
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("build" :kind budget :step 0))
    (+my/telegram--run-needs-you-h run "its budget is used up")
    (+test-telegram-workflows--wait-sent 1)
    (should (string-suffix-p "Answer it in Emacs." (plist-get (+test-telegram-bot-last-sent) :text)))
    (should-not (plist-get (+test-telegram-bot-last-sent) :reply_markup))
    (setq +test-telegram-workflows--asking nil)
    (+my/telegram--run-needs-you-h run "failed: the build step exited 2")
    (+test-telegram-workflows--wait-sent 2)
    (should (equal (plist-get (+test-telegram-bot-last-sent) :text) "doom-a1b · feature failed: the build step exited 2"))
    (+my/telegram--run-needs-you-h run "build's agent asks your permission")
    (+test-telegram-settle 0.1)
    (should (= (length +test-telegram-bot-sent) 2))))

(ert-deftest telegram-workflows/answered-in-emacs-first ()
  "Its journal's answer, by you: the message says so; a press then: nothing."
  (+test-telegram-workflows
    (setq +test-telegram-workflows--asking '("build" :kind approve :step 2))
    (+my/telegram--run-needs-you-h run "build: approve its result")
    (+test-telegram-workflows--wait-sent 1)
    (+my/telegram--run-journal-h run "answered" '(:job "build" :choice "approve" :by "you"))
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
    (should (string-suffix-p "— answered in Emacs" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))
    (+test-telegram-workflows--press "Approve")
    (should-not +test-telegram-workflows--done)))

(ert-deftest telegram-workflows/not-while-here ()
  (+test-telegram-workflows
    (+my/presence-set 'here)
    (setq +test-telegram-workflows--asking '("build" :kind approve :step 2))
    (+my/telegram--run-needs-you-h run "build: approve its result")
    (+test-telegram-settle 0.1)
    (should-not +test-telegram-bot-sent)))

;; ====== ITS AGENT'S SESSION ======

(ert-deftest telegram-workflows/a-run-s-agent-titled-by-its-run ()
  (let ((buffer (+test-buffer "Claude Agent @ doom-a1b")))
    (unwind-protect
        (progn
          (should-not (+my/telegram--run-session-title buffer))
          (with-current-buffer buffer (setq-local agent-workflow--agent 'the-agent))
          (cl-letf (((symbol-function 'agent-workflow--agent-run)
                     (lambda (agent) (and (eq agent 'the-agent) (cons '(:name "doom-a1b · feature") "build"))))
                    ((symbol-function 'agent-workflow-run-name) (lambda (run) (plist-get run :name))))
            (should (equal (+my/telegram-session-title buffer) "doom-a1b · feature, build"))))
      (kill-buffer buffer))))
