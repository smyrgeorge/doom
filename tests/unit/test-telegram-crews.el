;;; tests/unit/test-telegram-crews.el -*- lexical-binding: t; -*-
;; config/telegram/crews.el, on the stand-in Telegram and crew (tests/
;; helper-telegram.el), its group linked, you away: a crew's agent raising
;; its hand reaches its topic with its options, a press answering it (with
;; its key: changed meanwhile, said); a question in its session: its
;; options too, your own words asked for if it takes them; "Go to it"
;; alone: in Emacs; lowered in Emacs first: said; here (a turn not from
;; Telegram), or the crew not linked: nothing. Several questions: each its
;; own message, its options as buttons, picks kept (✓), your words a reply
;; to one, all sent with Submit (one left: said, nothing sent), or none with
;; Decline; answered in Emacs first: each says so.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-telegram-crews--group (plist-get +test-telegram-group :id))

(defmacro +test-telegram-crews (&rest body)
  "BODY with the stand-in crew linked, you away."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil))
       (+test-telegram-crew-link)
       (+my/presence-set 'away)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)
         (clrhash +my/telegram--hands)))))

(defun +test-telegram-crews--hand (name)
  "The hand sent to agent NAME's topic: its params, waited for."
  (let ((hand (lambda ()
                (seq-find (lambda (params) (string-match-p " \\(wants\\|asks:\\) " (plist-get params :text)))
                          (+test-telegram-bot-sent-to +test-telegram-crews--group (+test-telegram-crew-thread name))))))
    (+test-telegram-wait hand "the hand")))

(defun +test-telegram-crews--buttons (params)
  (mapcar (lambda (b) (plist-get b :text)) (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun +test-telegram-crews--press (params label)
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(defun +test-telegram-crews--edited ()
  "The text of the last edit the bot made."
  (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text))

(ert-deftest telegram-crews/a-hand-answered-from-telegram ()
  "In its topic, its options (not Go to it) as buttons; a press answers it,
with its key; the message settled."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (+test-telegram-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) wants to run npm install"))
      (should (equal (mapcar (lambda (b) (plist-get b :text))
                             (car (plist-get (plist-get hand :reply_markup) :inline_keyboard)))
                     '("Allow" "Reject")))
      (+test-telegram-crews--press hand "Allow"))
    (should (member '(answer "ada" "Allow") +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "✓ Allow" (or (+test-telegram-crews--edited) ""))) "settled")))

(defconst +test-telegram-crews--permission
  '("Yes (y)" "No (C-c C-c)" "Yes, and don't ask again for git log commands (!)")
  "Claude Code's permission options, as agent-shell's buttons say them.")

(ert-deftest telegram-crews/a-hand-s-long-options-fit-a-phone ()
  "Claude Code's permission options: as many a row as a phone shows uncut,
here one a row; the one too long for a row of its own cut there, whole in
the message above them. A press on it answers it with its whole label."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "req-1" "wants to run git log" :options +test-telegram-crews--permission)
    (let ((hand (+test-telegram-crews--hand "ada")))
      (should (equal (+test-telegram-fits-a-phone (plist-get hand :reply_markup))
                     '(("Yes (y)") ("No (C-c C-c)") ("Yes, and don't ask again for…"))))
      (should (equal (plist-get hand :text)
                     (+my/telegram-bot-html
                      (concat "ada (builder) wants to run git log\n\n"
                              "• **Yes, and don't ask again for…**: Yes, and don't ask again for git log commands (!)"))))
      (+test-telegram-crews--press hand "Yes, and don't ask again for…"))
    (should (member '(answer "ada" "Yes, and don't ask again for git log commands (!)") +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "✓ Yes, and don't ask again for git log commands (!)"
                                                   (or (+test-telegram-crews--edited) "")))
                         "settled")))

(ert-deftest telegram-crews/a-hand-that-changed-meanwhile ()
  "Its ask changed before the press: nothing answered, said."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (+test-telegram-crews--hand "ada")))
      (plist-put (plist-get (+test-telegram-crew-agent "ada") :ask) :key "req-2")
      (+test-telegram-crews--press hand "Allow"))
    (should-not (assq 'answer +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "not answered: ada no longer asks that" (or (+test-telegram-crews--edited) "")))
                         "said")))

(ert-deftest telegram-crews/a-question-s-options-as-buttons ()
  "A question in its session (Claude Code's AskUserQuestion): its options
as buttons in its topic, your own words asked for; a press answers it."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((hand (+test-telegram-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) asks: Restore or rebuild?\n\nOr write your own answer here."))
      (should (equal (+test-telegram-crews--buttons hand) '("Restore" "Rebuild")))
      (+test-telegram-crews--press hand "Rebuild"))
    (should (member '(answer "ada" "Rebuild") +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "✓ Rebuild" (or (+test-telegram-crews--edited) ""))) "settled")))

(ert-deftest telegram-crews/a-question-in-words-or-in-emacs ()
  "A text field alone: write your answer; several questions (Go to it
alone, no words): in Emacs; a question with no free answer: its buttons
alone."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "q-1" "asks: Which branch?" :kind 'question :options '("Go to it") :takes-text t)
    (let ((hand (+test-telegram-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) asks: Which branch?\n\nWrite your answer here."))
      (should-not (plist-get hand :reply_markup)))
    (+test-telegram-crew-raise "ken" "q-2" "asks: Two things" :kind 'question :options '("Go to it"))
    (should (equal (plist-get (+test-telegram-crews--hand "ken") :text) "ken (reviewer) asks: Two things\n\nAnswer it in Emacs."))
    (clrhash +my/telegram--hands)
    (plist-put (+test-telegram-crew-agent "ken") :state 'working)
    (+test-telegram-crew-raise "ken" "q-3" "asks: Yes or no?" :kind 'question :options '("Yes" "No"))
    (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "ken (reviewer) asks: Yes or no?"))
                                              (+test-telegram-bot-sent-to +test-telegram-crews--group (+test-telegram-crew-thread "ken"))))
                         "its buttons alone")))

(ert-deftest telegram-crews/a-question-asked-as-a-permission-in-words ()
  "A question the agent workspace says takes your words, its form without
a free answer (Qwen Code's, asked as a permission): write your answer.
An agent workspace without `agent-workspace-hand-takes-text-p': its
form's alone."
  (+test-telegram-crews
    (cl-letf (((symbol-function 'agent-workspace--session-text-values) #'ignore))
      (+test-telegram-crew-raise "ada" "q-1" "asks: Which branch?" :kind 'question :options '("Go to it") :takes-text t)
      (should (equal (plist-get (+test-telegram-crews--hand "ada") :text)
                     "ada (builder) asks: Which branch?\n\nWrite your answer here.")))
    (cl-letf (((symbol-function 'agent-workspace-hand-takes-text-p) nil))
      (+test-telegram-crew-raise "ken" "q-2" "asks: Which file?" :kind 'question :options '("Go to it") :takes-text t)
      (should (equal (plist-get (+test-telegram-crews--hand "ken") :text)
                     "ken (reviewer) asks: Which file?\n\nWrite your answer here.")))))

(ert-deftest telegram-crews/lowered-in-emacs-first ()
  (+test-telegram-crews
    (+test-telegram-crew-raise "ken" "req-1" "wants to run rm -rf build")
    (+test-telegram-crews--hand "ken")
    (let ((ken (+test-telegram-crew-agent "ken")))
      (plist-put ken :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'hand 'working))
    (+test-telegram-wait (lambda () (string-search "answered in Emacs" (or (+test-telegram-crews--edited) ""))) "said")))

(ert-deftest telegram-crews/only-go-to-it-in-emacs ()
  "A hand whose only option is Go to it: said, to answer in Emacs."
  (+test-telegram-crews
    (cl-letf (((symbol-function 'agent-workspace-hand-options) (lambda (_) (list (cons "Go to it" #'ignore)))))
      (+test-telegram-crew-raise "ada" "req-1" "wants an answer")
      (let ((hand (+test-telegram-crews--hand "ada")))
        (should (equal (plist-get hand :text) "ada (builder) wants an answer\n\nAnswer it in Emacs."))
        (should-not (plist-get hand :reply_markup))))))

(ert-deftest telegram-crews/here-or-not-linked-nothing ()
  "Here (a turn not from Telegram): nothing; away, the crew not linked:
nothing."
  (+test-telegram-crews
    (+my/presence-set 'here)
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+my/presence-set 'away)
    (+my/telegram-groups--unlink "/proj/")
    (+test-telegram-crew-raise "ken" "req-2" "wants to run npm test")
    (+test-telegram-settle 0.1)
    (should-not (seq-some (lambda (params) (string-search " wants " (plist-get params :text))) +test-telegram-bot-sent))))

(ert-deftest telegram-crews/your-presence-as-its-function-says ()
  "Your presence read through `+my/telegram-presence-function' (this
config's: config/presence.el): none (bot.el's default), not known, nothing
goes, though config/presence.el says away; another, its word taken."
  (+test-telegram-crews
    (should (eq +my/telegram-presence-function #'+my/presence-info))
    (let ((+my/telegram-presence-function nil))
      (should-not (+my/telegram-presence))
      (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
      (+test-telegram-settle 0.1)
      (should-not (seq-some (lambda (params) (string-search " wants " (plist-get params :text))) +test-telegram-bot-sent)))
    (+my/presence-set 'here)
    (let ((+my/telegram-presence-function (lambda () (list :state 'away))))
      (should (eq (+my/telegram-presence) 'away))
      (+test-telegram-crew-raise "ken" "req-2" "wants to run npm test")
      (should (equal (plist-get (+test-telegram-crews--hand "ken") :text) "ken (reviewer) wants to run npm test")))))

;; SEVERAL QUESTIONS (config/telegram/crew-questions.el)
(defconst +test-telegram-crews--questions
  (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
              :options (list (list :label "Restore" :value "Restore" :description "From the backup")
                             (list :label "Rebuild (Recommended)" :value "Rebuild (Recommended)"
                                   :description "From scratch" :recommended t))
              :multiple nil :free t)
        (list :key "question_1" :title "Branches" :question "Which branches?" :type 'multi-select
              :options (list (list :label "main" :value "main") (list :label "next" :value "next"))
              :multiple t :free nil))
  "Two questions, as `agent-workspace-hand-questions' gives them: one
taking your words, its second option recommended; one picking several.")

(defun +test-telegram-crews--raise-questions (name key)
  "Agent NAME asks the two questions (its ask KEY) in its session."
  (+test-telegram-crew-raise name key "asks: Two things" :kind 'question :options '("Go to it")
                             :questions +test-telegram-crews--questions))

(defun +test-telegram-crews--questions (name)
  "The messages of agent NAME's questions in its topic: their params,
waited for."
  (+test-telegram-wait
   (lambda ()
     (let ((sent (seq-filter (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                             (+test-telegram-bot-sent-to +test-telegram-crews--group (+test-telegram-crew-thread name)))))
       (and (= (length sent) 2) sent)))
   "its questions"))

(defun +test-telegram-crews--edit (params)
  "The last edit of the message PARAMS sent: its params, or nil."
  (car (last (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
                         (+test-telegram-bot-calls-of "editMessageText")))))

(defun +test-telegram-crews--said (text)
  "Wait for the bot to say TEXT in the group."
  (+test-telegram-wait (lambda () (member text (mapcar (lambda (params) (plist-get params :text))
                                                       (+test-telegram-bot-sent-to +test-telegram-crews--group))))
                       text))

(ert-deftest telegram-crews/several-questions-answered-from-telegram ()
  "Two questions: under the hand's message, each its own, its options as
buttons (the recommended ⭐), Submit and Decline under the last. Picks
kept, not sent, ✓ on them; Submit with one unanswered: said, nothing
sent. A reply to a question: your words for it. Submit: both sent at
once, with the hand's key, each message saying its answer, the hand's
what was sent, not \"answered in Emacs\"."
  (+test-telegram-crews
    (+test-telegram-crews--raise-questions "ada" "q-1")
    (let* ((hand (+test-telegram-crews--hand "ada"))
           (questions (+test-telegram-crews--questions "ada"))
           (first (car questions))
           (second (cadr questions)))
      (should (equal (plist-get hand :text)
                     (concat "ada (builder) asks: Two things\n\n2 questions below: pick an answer under each"
                             " (or reply to one with your own words), then Submit.")))
      (should-not (plist-get hand :reply_markup))
      (should (string-prefix-p (+my/telegram-bot-html "❓ **1/2 · Next**\nRestore or rebuild?") (plist-get first :text)))
      (should (string-search "From scratch" (plist-get first :text)))
      (should (string-search "Pick one, or reply to this with your own answer." (plist-get first :text)))
      (should (equal (+test-telegram-crews--buttons first) '("Restore" "⭐ Rebuild")))
      (should (string-search "Pick one or more." (plist-get second :text)))
      (should (equal (+test-telegram-crews--buttons second) '("main" "next" "Submit" "Decline")))
      ;; A pick kept, not sent; Submit with the second unanswered: said.
      (+test-telegram-crews--press first "⭐ Rebuild")
      (+test-telegram-wait (lambda () (equal (+test-telegram-crews--buttons (+test-telegram-crews--edit first))
                                             '("Restore" "✓ ⭐ Rebuild")))
                           "its pick shown")
      (+test-telegram-crews--press second "Submit")
      (+test-telegram-crews--said "Not sent yet: \"Branches\" has no answer. Pick one, then Submit.")
      (should-not (assq 'answer-questions +test-telegram-crew-done))
      ;; Several picked, one unpicked again.
      (+test-telegram-crews--press second "main")
      (+test-telegram-crews--press second "next")
      (+test-telegram-crews--press second "main")
      (+test-telegram-crews--press second "main")
      (+test-telegram-wait (lambda () (equal (+test-telegram-crews--buttons (+test-telegram-crews--edit second))
                                             '("✓ main" "✓ next" "Submit" "Decline")))
                           "its picks shown")
      ;; Your words for the first: its pick replaced.
      (+test-telegram-bot-message "Rebase it first" :chat +test-telegram-group :thread (+test-telegram-crew-thread "ada")
                                  :reply-to (plist-get first :message_id))
      (+test-telegram-wait (lambda () (equal (+test-telegram-crews--buttons (+test-telegram-crews--edit first))
                                             '("Restore" "⭐ Rebuild")))
                           "its pick replaced")
      (should (string-search "Rebase it first" (plist-get (+test-telegram-crews--edit first) :text)))
      (should (member "✍" (mapcar (lambda (params) (plist-get (car (plist-get params :reaction)) :emoji))
                                  (+test-telegram-bot-calls-of "setMessageReaction"))))
      (should-not (assq 'answer-text +test-telegram-crew-done))
      (+test-telegram-crews--press second "Submit")
      (should (member '(answer-questions "ada" (("question_0" . "Rebase it first") ("question_1" "next" "main")))
                      +test-telegram-crew-done))
      (+test-telegram-wait (lambda () (string-search "✓ Next: Rebase it first; Branches: next, main"
                                                     (or (plist-get (+test-telegram-crews--edit hand) :text) "")))
                           "the hand settled")
      (let ((first (+test-telegram-crews--edit first))
            (second (+test-telegram-crews--edit second)))
        (should (string-suffix-p "\n\n✓ Rebase it first" (plist-get first :text)))
        (should (string-suffix-p "\n\n✓ next, main" (plist-get second :text)))
        (should-not (plist-get first :reply_markup))
        (should-not (plist-get second :reply_markup)))
      (should-not (seq-some (lambda (edit) (string-search "answered in Emacs" (plist-get edit :text)))
                            (+test-telegram-bot-calls-of "editMessageText")))
      (should-not (+my/telegram-bot-waiting)))))

(ert-deftest telegram-crews/several-questions-in-words-without-a-reply ()
  "Written in the agent's topic, not a reply to a question: said how,
nothing sent. A reply to a question taking no words: said, not kept."
  (+test-telegram-crews
    (+test-telegram-crews--raise-questions "ada" "q-1")
    (let ((second (cadr (+test-telegram-crews--questions "ada")))
          (thread (+test-telegram-crew-thread "ada")))
      (+test-telegram-bot-message "rebuild it" :chat +test-telegram-group :thread thread)
      (+test-telegram-crews--said (concat "Not sent: ada asks 2 questions here: pick an answer under each"
                                          " (or reply to one with your own words), then Submit."))
      (+test-telegram-bot-message "all of them" :chat +test-telegram-group :thread thread
                                  :reply-to (plist-get second :message_id))
      (+test-telegram-crews--said "Not kept: \"Branches\" takes one of its options: pick it.")
      (should-not (seq-some (lambda (done) (memq (car done) '(send answer-text answer-questions)))
                            +test-telegram-crew-done)))))

(ert-deftest telegram-crews/several-questions-declined ()
  "Decline: none answered, with the hand's key; each message says so, the
hand's too."
  (+test-telegram-crews
    (+test-telegram-crews--raise-questions "ada" "q-1")
    (let* ((hand (+test-telegram-crews--hand "ada"))
           (questions (+test-telegram-crews--questions "ada")))
      (+test-telegram-crews--press (cadr questions) "Decline")
      (should (member '(decline-questions "ada") +test-telegram-crew-done))
      (+test-telegram-wait (lambda () (string-suffix-p "✓ declined" (or (plist-get (+test-telegram-crews--edit hand) :text) "")))
                           "the hand settled")
      (dolist (question questions)
        (+test-telegram-wait (lambda () (string-suffix-p "\n\n— declined" (or (plist-get (+test-telegram-crews--edit question) :text) "")))
                             "declined")))))

(ert-deftest telegram-crews/several-questions-answered-in-emacs-or-changed ()
  "Answered in Emacs first: each question's message says so, its buttons
gone, a press then answering nothing. Its hand changed before Submit:
nothing sent, each says why."
  (+test-telegram-crews
    (+test-telegram-crews--raise-questions "ada" "q-1")
    (let ((questions (+test-telegram-crews--questions "ada"))
          (ada (+test-telegram-crew-agent "ada")))
      (plist-put ada :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ada 'hand 'working)
      (dolist (question questions)
        (let ((edit (+test-telegram-wait (lambda () (+test-telegram-crews--edit question)) "its message edited")))
          (should (string-suffix-p "\n\n— answered in Emacs" (plist-get edit :text)))
          (should-not (plist-get edit :reply_markup))))
      (+test-telegram-crews--press (car questions) "Restore")
      (+test-telegram-crews--press (cadr questions) "Submit")
      (should-not (assq 'answer-questions +test-telegram-crew-done)))
    (+test-telegram-crews--raise-questions "ken" "q-2")
    (let ((questions (+test-telegram-crews--questions "ken")))
      (+test-telegram-crews--press (car questions) "Restore")
      (+test-telegram-crews--press (cadr questions) "main")
      (plist-put (plist-get (+test-telegram-crew-agent "ken") :ask) :key "q-3")
      (+test-telegram-crews--press (cadr questions) "Submit")
      (should-not (assq 'answer-questions +test-telegram-crew-done))
      (dolist (question questions)
        (+test-telegram-wait (lambda () (string-suffix-p "\n\n— not answered: ken no longer asks that: nothing answered"
                                                         (or (plist-get (+test-telegram-crews--edit question) :text) "")))
                             "said why")))))
