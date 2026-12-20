;;; tests/unit/test-telegram-crew-requests.el -*- lexical-binding: t; -*-
;; config/telegram/crew-requests.el (and crews.el's hands), on the stand-in
;; Telegram and crew (tests/helper-telegram.el), its group linked, you
;; away: a Requests topic, its icon ❓, made as the group is linked, closed
;; with the crew (what still waits saying so), reopened when it's back, made
;; again when deleted in Telegram. An agent without a thread open asks
;; there: its colour, name, role and issue, what it asks, its options as
;; buttons; a press answers it, a reply in your words too (anything else
;; written there, said how); answered from Telegram, in Emacs, or the agent
;; gone on: its message says what and by whom, its buttons and its hint
;; gone. Its topic refused by Telegram: there too. With its thread open, in
;; its topic, as before; the topic off: in General, labelled. Several
;; questions: each its own message under its request, there too.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-requests--group (plist-get +test-telegram-group :id))

(defvar +test-crew-requests-threads nil
  "The agents with a thread open (`+my/telegram-crew-thread-open-p'), by
name: the others ask in the Requests topic.")

(defmacro +test-crew-requests (&rest body)
  "BODY with the stand-in crew linked, its Requests topic on, ada's issue
proj-7, you away; no agent with its thread open, unless
`+test-crew-requests-threads' says."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil)
           (+my/telegram-crew-requests t)
           (+test-crew-requests-threads nil))
       (cl-letf (((symbol-function '+my/telegram-crew-thread-open-p)
                  (lambda (agent) (member (plist-get agent :name) +test-crew-requests-threads))))
         (plist-put (+test-telegram-crew-agent "ada") :issue "proj-7")
         (plist-put (+test-telegram-crew-agent "ada") :issue-title "Fix the parser's last token")
         (+test-telegram-crew-link)
         (+test-crew-requests--thread)
         (+my/presence-set 'away)
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (clrhash +my/telegram--hands))))))

(defun +test-crew-requests--thread ()
  "The crew's Requests topic, waited for."
  (+test-telegram-wait (lambda () (plist-get (+my/telegram-group-listing "/proj/" :requests) :thread))
                       "the Requests topic"))

(defun +test-crew-requests--request (name)
  "The request agent NAME made in the Requests topic: its params, waited
for."
  (+test-telegram-wait (lambda ()
                         (seq-find (lambda (params) (string-search (format "<b>%s</b>" name) (plist-get params :text)))
                                   (+test-telegram-bot-sent-to +test-crew-requests--group (+test-crew-requests--thread))))
                       (format "%s's request" name)))

(defun +test-crew-requests--buttons (params)
  (mapcar (lambda (b) (plist-get b :text)) (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun +test-crew-requests--press (params label)
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(defun +test-crew-requests--edit (params)
  "The last edit of the message PARAMS sent, waited for: its params."
  (+test-telegram-wait (lambda ()
                         (car (last (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get params :message_id)))
                                                (+test-telegram-bot-calls-of "editMessageText")))))
                       "its message edited"))

(defun +test-crew-requests--lower (name new)
  "Agent NAME's hand lowered, its state NEW, the hooks told."
  (let ((agent (+test-telegram-crew-agent name)))
    (plist-put agent :state new)
    (run-hook-with-args 'agent-workspace-state-change-functions agent 'hand new)))

(ert-deftest telegram-crew-requests/its-topic ()
  "Linked: a topic named Requests, its icon ❓, kept with the link. The
crew closing: closed; back (an agent created): reopened, the same one."
  (+test-crew-requests
    (let ((made (seq-find (lambda (params) (equal (plist-get params :name) "Requests"))
                          (+test-telegram-bot-calls-of "createForumTopic")))
          (thread (+test-crew-requests--thread)))
      (should (equal (plist-get made :icon_custom_emoji_id) "5377316857231450742"))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "closeForumTopic")))
                           "closed")
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Requests"))
                                     (+test-telegram-bot-calls-of "createForumTopic")))
                 1)))))

(ert-deftest telegram-crew-requests/a-question-without-a-thread ()
  "ada, no thread open, asks a question: in the Requests topic, its colour,
name, role and issue, then what it asks, its options as buttons, how to
answer in your words; nothing in its own topic. A press answers it: its
message says what you chose, from Telegram, its buttons and its hint
gone; no longer waiting."
  (+test-crew-requests
    (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((request (+test-crew-requests--request "ada")))
      (should (equal (plist-get request :text)
                     (+my/telegram-bot-html
                      "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?\n\nOr reply to this with your own answer.")))
      (should (equal (+test-crew-requests--buttons request) '("Restore" "Rebuild")))
      (should-not (seq-some (lambda (params) (string-search "Restore or rebuild" (plist-get params :text)))
                            (+test-telegram-bot-sent-to +test-crew-requests--group (+test-telegram-crew-thread "ada"))))
      (should (equal (+my/telegram-crew-requests-waiting "/proj/") (+my/telegram-bot-waiting)))
      (+test-crew-requests--press request "Rebuild")
      (should (member '(answer "ada" "Rebuild") +test-telegram-crew-done))
      (let ((edit (+test-crew-requests--edit request)))
        (should (equal (plist-get edit :text)
                       (+my/telegram-bot-html
                        "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Restore or rebuild?\n\n✓ Rebuild · you, from Telegram")))
        (should-not (plist-get edit :reply_markup)))
      (should-not (+my/telegram-crew-requests-waiting "/proj/"))
      (should-not (+my/telegram-bot-waiting)))))

(ert-deftest telegram-crew-requests/several-questions-without-a-thread ()
  "ada, no thread open, asks two questions: its request, then each question
its own message there, its options as buttons, Submit under the last;
nothing in its own topic. Picked and submitted: both sent, its request
saying what, from Telegram; no longer waiting."
  (+test-crew-requests
    (+test-telegram-crew-raise
     "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it")
     :questions (list (list :key "question_0" :title "Next" :question "Restore or rebuild?" :type 'single-select
                            :options (list (list :label "Restore" :value "Restore") (list :label "Rebuild" :value "Rebuild"))
                            :free t)
                      (list :key "question_1" :title "Branches" :question "Which branches?" :type 'multi-select
                            :options (list (list :label "main" :value "main") (list :label "next" :value "next"))
                            :multiple t)))
    (let* ((request (+test-crew-requests--request "ada"))
           (thread (+test-crew-requests--thread))
           (questions (+test-telegram-wait
                       (lambda ()
                         (let ((sent (seq-filter (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                                                 (+test-telegram-bot-sent-to +test-crew-requests--group thread))))
                           (and (= (length sent) 2) sent)))
                       "its questions")))
      (should (equal (plist-get request :text)
                     (+my/telegram-bot-html
                      (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ asks: Two things"
                              "\n\n2 questions below: pick an answer under each (or reply to one with your own words),"
                              " then Submit."))))
      (should-not (plist-get request :reply_markup))
      (should (equal (+test-crew-requests--buttons (car questions)) '("Restore" "Rebuild")))
      (should (equal (+test-crew-requests--buttons (cadr questions)) '("main" "next" "Submit" "Decline")))
      (should-not (seq-some (lambda (params) (string-prefix-p "❓" (plist-get params :text)))
                            (+test-telegram-bot-sent-to +test-crew-requests--group (+test-telegram-crew-thread "ada"))))
      (+test-crew-requests--press (car questions) "Restore")
      (+test-crew-requests--press (cadr questions) "main")
      (+test-crew-requests--press (cadr questions) "Submit")
      (should (member '(answer-questions "ada" (("question_0" . "Restore") ("question_1" "main")))
                      +test-telegram-crew-done))
      (+test-telegram-wait (lambda () (string-suffix-p (+my/telegram-bot-html "\n\n✓ Next: Restore; Branches: main · you, from Telegram")
                                                       (or (plist-get (+test-crew-requests--edit request) :text) "")))
                           "its request settled")
      (should-not (+my/telegram-crew-requests-waiting "/proj/"))
      (should-not (+my/telegram-bot-waiting)))))

(ert-deftest telegram-crew-requests/answered-in-your-words-as-a-reply ()
  "A reply to ada's request answers it in your words, that hand alone: its
message says so, from Telegram. Written there, not a reply: said how,
nothing answered; #name still reaches that agent."
  (+test-crew-requests
    (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (let ((request (+test-crew-requests--request "ada"))
          (thread (+test-crew-requests--thread)))
      (+test-telegram-bot-message "neither" :chat +test-telegram-group :thread thread)
      (+test-telegram-wait (lambda () (member "To answer a request, reply to it. To reach an agent, start with #name, #role or #all."
                                              (mapcar (lambda (params) (plist-get params :text))
                                                      (+test-telegram-bot-sent-to +test-crew-requests--group thread))))
                           "said how")
      (should-not (assq 'answer-text +test-telegram-crew-done))
      (+test-telegram-bot-message "#ken look at it" :chat +test-telegram-group :thread thread)
      (+test-telegram-wait (lambda () (assq 'send +test-telegram-crew-done)) "sent to ken")
      (should (equal (cdr (assq 'send +test-telegram-crew-done)) '("ken" "[Telegram] look at it" :submit t)))
      (+test-telegram-bot-message "Rebase it first" :chat +test-telegram-group :thread thread
                                  :reply-to (plist-get request :message_id))
      (+test-telegram-wait (lambda () (member '(answer-text "ada" "Rebase it first") +test-telegram-crew-done)) "answered")
      (should (string-suffix-p (+my/telegram-bot-html "\n\n✓ answered: Rebase it first · you, from Telegram")
                               (plist-get (+test-crew-requests--edit request) :text))))))

(ert-deftest telegram-crew-requests/answered-in-emacs-or-gone-on ()
  "A request answered in Emacs (its agent working again): its message says
so. Its agent gone on without it (at the desk, its turn over): said, by
whom. Either: its buttons gone, no longer waiting."
  (+test-crew-requests
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+test-telegram-crew-raise "ken" "req-2" "wants to run rm -rf build")
    (let ((ada (+test-crew-requests--request "ada"))
          (ken (+test-crew-requests--request "ken")))
      (should (equal (plist-get ken :text) (+my/telegram-bot-html "🟣 **ken** · reviewer\n\n✋ wants to run rm -rf build")))
      (should (equal (+test-crew-requests--buttons ken) '("Allow" "Reject")))
      (+test-crew-requests--lower "ada" 'working)
      (+test-crew-requests--lower "ken" 'desk)
      (let ((edit (+test-crew-requests--edit ada)))
        (should (string-suffix-p "\n\n✓ answered in Emacs" (plist-get edit :text)))
        (should-not (plist-get edit :reply_markup)))
      (should (equal (plist-get (+test-crew-requests--edit ken) :text)
                     (+my/telegram-bot-html
                      "🟣 **ken** · reviewer\n\n✋ wants to run rm -rf build\n\n— no longer asked: ken is at the desk now")))
      (should-not (+my/telegram-crew-requests-waiting "/proj/")))))

(ert-deftest telegram-crew-requests/its-card-links-its-request ()
  "ada's hand a request: its card (the board's, the Agents topic's) links
its request's message, not its topic; ken's, in its topic, its topic."
  (+test-crew-requests
    (setq +test-crew-requests-threads '("ken"))
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+test-telegram-crew-raise "ken" "req-2" "wants to run npm test")
    (let ((request (+test-crew-requests--request "ada"))
          (chat +test-crew-requests--group))
      (+test-telegram-wait (lambda () (+my/telegram--hand-request (+test-telegram-crew-agent "ada"))) "its id")
      (should (string-search (format "<a href=\"https://t.me/c/1500/%s/%s\">its request</a>"
                                     (+test-crew-requests--thread) (plist-get request :message_id))
                             (+my/telegram-crew-cards--body (+test-telegram-crew-agent "ada") chat)))
      (should (string-search (format "<a href=\"https://t.me/c/1500/%s\">its topic</a>" (+test-telegram-crew-thread "ken"))
                             (+my/telegram-crew-cards--body (+test-telegram-crew-agent "ken") chat))))))

(ert-deftest telegram-crew-requests/a-press-on-a-hand-since-changed ()
  "Pressed after its agent's hand changed: nothing answered, its message
says so."
  (+test-crew-requests
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((request (+test-crew-requests--request "ada")))
      (plist-put (plist-get (+test-telegram-crew-agent "ada") :ask) :key "req-2")
      (+test-crew-requests--press request "Allow")
      (should-not (assq 'answer +test-telegram-crew-done))
      (should (string-suffix-p (+my/telegram-bot-html "\n\n— not answered: ada no longer asks that: nothing answered")
                               (plist-get (+test-crew-requests--edit request) :text))))))

(ert-deftest telegram-crew-requests/the-crew-closing ()
  "The crew closing, a request still waiting: its message says so, its
buttons gone; then the topic closes."
  (+test-crew-requests
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((request (+test-crew-requests--request "ada")))
      (+test-telegram-wait (lambda () (+my/telegram-bot-message-id (car (+my/telegram-crew-requests-waiting "/proj/"))))
                           "sent")
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (let ((edit (+test-crew-requests--edit request)))
        (should (string-suffix-p "\n\n— no longer asked: its crew closed in Emacs" (plist-get edit :text)))
        (should-not (plist-get edit :reply_markup)))
      (should-not (+my/telegram-crew-requests-waiting "/proj/"))
      ;; Its hand lowered as the crew closes: not said again.
      (+test-crew-requests--lower "ada" 'home)
      (+test-telegram-settle 0.1)
      (should (= (length (seq-filter (lambda (edit) (equal (plist-get edit :message_id) (plist-get request :message_id)))
                                     (+test-telegram-bot-calls-of "editMessageText")))
                 1)))))

(ert-deftest telegram-crew-requests/long-options-fit-a-phone ()
  "ada asks a permission with Claude Code's options, one too long for a
row of its own: its buttons as many a row as a phone shows uncut, that
one cut, whole in its request above them; answered, its request says
what was chosen, whole, its list gone. In General (the topic off): the
same."
  (+test-crew-requests
    (let ((options '("Yes (y)" "No (C-c C-c)" "Yes, and always allow access to tests/ from this project (!)"))
          (listed "\n\n• **Yes, and always allow access…**: Yes, and always allow access to tests/ from this project (!)"))
      (+test-telegram-crew-raise "ada" "req-1" "wants to run ls tests" :options options)
      (let ((request (+test-crew-requests--request "ada")))
        (should (equal (+test-telegram-fits-a-phone (plist-get request :reply_markup))
                       '(("Yes (y)") ("No (C-c C-c)") ("Yes, and always allow access…"))))
        (should (equal (plist-get request :text)
                       (+my/telegram-bot-html
                        (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run ls tests"
                                listed))))
        (+test-crew-requests--press request "Yes, and always allow access…")
        (should (member (list 'answer "ada" (nth 2 options)) +test-telegram-crew-done))
        (should (equal (plist-get (+test-crew-requests--edit request) :text)
                       (+my/telegram-bot-html
                        (concat "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run ls tests"
                                "\n\n✓ " (nth 2 options) " · you, from Telegram")))))
      (+test-crew-requests--lower "ada" 'working)
      (setq +my/telegram-crew-requests nil)
      (+test-telegram-crew-raise "ada" "req-2" "wants to run ls docs" :options options)
      (let ((general (+test-telegram-wait
                      (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                 (string-search "ls docs" (plist-get params :text))))
                                           (+test-telegram-bot-sent-to +test-crew-requests--group)))
                      "in General")))
        (should (equal (plist-get general :text)
                       (+my/telegram-bot-html (concat "ada (builder) wants to run ls docs" listed) "ada (builder)")))
        (should (equal (+test-telegram-fits-a-phone (plist-get general :reply_markup))
                       '(("Yes (y)") ("No (C-c C-c)") ("Yes, and always allow access…"))))))))

(ert-deftest telegram-crew-requests/its-thread-open-in-its-topic ()
  "ada's thread open: its hand in its own topic, as before; nothing in the
Requests topic."
  (+test-crew-requests
    (setq +test-crew-requests-threads '("ada"))
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "ada (builder) wants to run npm install"))
                                              (+test-telegram-bot-sent-to +test-crew-requests--group (+test-telegram-crew-thread "ada"))))
                         "in its topic")
    (should-not (+test-telegram-bot-sent-to +test-crew-requests--group (+test-crew-requests--thread)))))

(ert-deftest telegram-crew-requests/its-topic-refused-a-request-still ()
  "ada's thread open, but Telegram refused it a topic: its hand in the
Requests topic, not in General."
  (+test-crew-requests
    (setq +test-crew-requests-threads '("ada"))
    (+my/telegram-crew-topics--put "/proj/" "ada" nil)
    (push (cons "createForumTopic"
                (lambda (params) (if (equal (plist-get params :name) "Requests")
                                     (+test-telegram-bot--answer "createForumTopic" params)
                                   '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic"))))
          +test-telegram-bot-replies)
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (should (equal (plist-get (+test-crew-requests--request "ada") :text)
                   (+my/telegram-bot-html
                    "🔵 **ada** · builder\n📋 proj-7 Fix the parser's last token\n\n✋ wants to run npm install")))
    (should-not (seq-some (lambda (params) (string-search "npm install" (plist-get params :text)))
                          (seq-remove (lambda (params) (plist-get params :message_thread_id))
                                      (+test-telegram-bot-sent-to +test-crew-requests--group))))))

(ert-deftest telegram-crew-requests/deleted-in-telegram-made-again ()
  "The Requests topic deleted in Telegram: the request refused there goes
to General; the topic made again, the next request there."
  (+test-crew-requests
    (let ((thread (+test-crew-requests--thread)))
      (push (cons "sendMessage"
                  (lambda (params) (if (equal (plist-get params :message_thread_id) thread)
                                       '(:ok nil :error_code 400 :description "Bad Request: message thread not found")
                                     (+test-telegram-bot--answer "sendMessage" params))))
            +test-telegram-bot-replies)
      (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                      (string-search "npm install" (plist-get params :text))))
                                                (+test-telegram-bot-sent-to +test-crew-requests--group)))
                           "in General")
      (+test-telegram-wait (lambda () (let ((new (plist-get (+my/telegram-group-listing "/proj/" :requests) :thread)))
                                        (and new (not (equal new thread)))))
                           "made again")
      (+test-telegram-crew-raise "ken" "req-2" "wants to run npm test")
      (should (+test-crew-requests--request "ken")))))

(ert-deftest telegram-crew-requests/off-in-general ()
  "No Requests topic: an agent without a thread asks in General, labelled."
  (+test-crew-requests
    (setq +my/telegram-crew-requests nil)
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+test-telegram-wait (lambda () (seq-find (lambda (params) (and (null (plist-get params :message_thread_id))
                                                                    (equal (plist-get params :text)
                                                                           (+my/telegram-bot-html "ada (builder) wants to run npm install"
                                                                                                  "ada (builder)"))))
                                              (+test-telegram-bot-sent-to +test-crew-requests--group)))
                         "in General, labelled")))
