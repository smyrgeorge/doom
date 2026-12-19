;;; tests/unit/test-telegram-crew-talk.el -*- lexical-binding: t; -*-
;; config/telegram/crew-talk.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: a new topic's first line;
;; your text in an agent's topic to it, marked [Telegram] (the room told,
;; from Telegram, unmarked; a 👀; queued while it works; asleep, said),
;; whatever your presence; in General
;; #name, #role, #all, else how; a reply to an agent's message; an agent
;; gone, the crew not open, not text, a topic no agent's: said; a command
;; no one knows: the bot's own answer. An agent asking in its session:
;; your words in its topic, or a reply to its hand, its answer, not a
;; prompt; one they can't answer, or a hand since changed: said, nothing
;; sent; a question on its canvas: a prompt still. Your prompt, queued and
;; sent with one typed in Emacs: its turn yours from Telegram still. An
;; agent's answers: away, each turn's in its topic, yours from Telegram
;; whatever your presence; a turn not yours from Telegram in short, its
;; first paragraph and a More button sending the rest (cut at a sentence's
;; end, a code block whole); yours from Telegram, and the turns it carries
;; on with, in full; the option off, all in full; a backlog together, each
;; cut on its own.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-talk--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-talk (&rest body)
  "BODY with the stand-in crew, its group linked, you here."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil))
       (+my/presence-set 'here)
       (+test-telegram-crew-link)
       ,@body)))

(defun +test-crew-talk--write (text &rest args)
  "TEXT from you in the crew's group (ARGS: `+test-telegram-bot-message''s),
then a moment."
  (apply #'+test-telegram-bot-message text :chat +test-telegram-group args)
  (+test-telegram-settle 0.1))

(defun +test-crew-talk--said (&optional thread)
  "What the bot said in the group (in THREAD if given), oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to +test-crew-talk--group thread)))

(defun +test-crew-talk--sent ()
  "What went to the crew's agents: (NAME TEXT), oldest first."
  (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
          (reverse (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done))))

(ert-deftest telegram-crew-talk/a-new-topic-says-what-it-s-for ()
  (+test-crew-talk
    (+test-telegram-wait (lambda () (member "Write here to talk to ada (builder)."
                                            (+test-crew-talk--said (+test-telegram-crew-thread "ada"))))
                         "ada's first line")
    (should (member "Write here to talk to ken (reviewer)." (+test-crew-talk--said (+test-telegram-crew-thread "ken"))))))

(ert-deftest telegram-crew-talk/in-its-topic-to-the-agent ()
  "Your text in ada's topic: ada's prompt, submitted, starting with
[Telegram]; the room says it's yours from Telegram, unmarked, and so are
those told it went; a 👀 on it; you at Emacs, all the same."
  (+test-crew-talk
    (let (sent-told)
      (add-hook '+my/telegram-crew-sent-functions (lambda (agent text) (push (list (plist-get agent :name) text) sent-told)))
      (unwind-protect
          (+test-crew-talk--write "fix the parser test" :thread (+test-telegram-crew-thread "ada"))
        (setq +my/telegram-crew-sent-functions nil))
      (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] fix the parser test"))))
      (should (member '(send "ada" "[Telegram] fix the parser test" :submit t) +test-telegram-crew-done))
      (should (member '(room :kind you :to "ada" :text "fix the parser test  (from Telegram)") +test-telegram-crew-done))
      (should (equal sent-told '(("ada" "fix the parser test")))))
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "setMessageReaction")) "a reaction")
    (let ((reaction (car (+test-telegram-bot-calls-of "setMessageReaction"))))
      (should (equal (plist-get reaction :chat_id) +test-crew-talk--group))
      (should (equal (plist-get (car (plist-get reaction :reaction)) :emoji) "👀")))))

(ert-deftest telegram-crew-talk/queued-or-asleep ()
  "Working: queued, the room says so; asleep: not sent, said in its topic."
  (+test-crew-talk
    (plist-put (+test-telegram-crew-agent "ada") :state 'working)
    (+test-crew-talk--write "and the docs" :thread (+test-telegram-crew-thread "ada"))
    (should (member '(room :kind you :to "ada" :text "and the docs  (from Telegram; queued for ada: busy)")
                    +test-telegram-crew-done))
    (plist-put (+test-telegram-crew-agent "ken") :state 'asleep)
    (+test-crew-talk--write "review it" :thread (+test-telegram-crew-thread "ken"))
    (+test-telegram-wait (lambda () (member "Not sent: ken is asleep." (+test-crew-talk--said (+test-telegram-crew-thread "ken"))))
                         "said in ken's topic")
    (should (= (length (+test-telegram-bot-calls-of "setMessageReaction")) 1))))

(ert-deftest telegram-crew-talk/in-general-the-room-s-rules ()
  "#name, #role, #all, marked [Telegram], a command for the agent as it
is; without #, how; someone not there, said."
  (+test-crew-talk
    (+test-crew-talk--write "#ken have a look")
    (+test-crew-talk--write "#builder build it")
    (+test-crew-talk--write "#all stand up")
    (should (equal (+test-crew-talk--sent)
                   '(("ken" "[Telegram] have a look") ("ada" "[Telegram] build it")
                     ("ada" "[Telegram] stand up") ("ken" "[Telegram] stand up"))))
    (should (member '(room :kind you :to "all" :text "stand up  (from Telegram)") +test-telegram-crew-done))
    (+test-crew-talk--write "#ken /compact")
    (should (equal (car (last (+test-crew-talk--sent))) '("ken" "/compact")))
    (+test-crew-talk--write "hello?")
    (+test-crew-talk--write "#nobody hi")
    (+test-telegram-wait (lambda () (member "No agent or role nobody." (+test-crew-talk--said))) "no one said")
    (should (seq-some (lambda (text) (string-prefix-p "To reach an agent, write in its topic" text)) (+test-crew-talk--said)))
    (should (= (length (+test-crew-talk--sent)) 5))))

(ert-deftest telegram-crew-talk/a-reply-to-an-agent-s-message ()
  "A reply in General to a message about ada: to ada."
  (+test-crew-talk
    (+my/telegram-bot-send "ada says hi" :chat +test-crew-talk--group :about (list :agent (+test-telegram-crew-agent "ada")))
    (+test-telegram-wait (lambda () (member "ada says hi" (+test-crew-talk--said))) "sent")
    (let ((id (plist-get (seq-find (lambda (params) (equal (plist-get params :text) "ada says hi"))
                                   (+test-telegram-bot-sent-to +test-crew-talk--group))
                         :message_id)))
      (+test-crew-talk--write "hi ada" :reply-to id))
    (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] hi ada"))))))

(ert-deftest telegram-crew-talk/said-when-it-can-t-go ()
  "An agent gone from the crew; not text; a topic that's no agent's; the
crew not open in Emacs: said there, nothing sent. A command no one knows:
the bot's own answer."
  (+test-crew-talk
    (let ((ada-thread (+test-telegram-crew-thread "ada")))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ken")))
      (+test-crew-talk--write "still there?" :thread ada-thread)
      (+test-telegram-wait (lambda () (member "ada is no longer in crew · proj." (+test-crew-talk--said ada-thread)))
                           "gone said"))
    (+test-crew-talk--write nil :thread (+test-telegram-crew-thread "ken") :extra '(:sticker (:file_id "s")))
    (+test-telegram-wait (lambda () (member "Only text reaches your agents here." (+test-crew-talk--said))) "not text said")
    (+test-crew-talk--write "where am I" :thread 4)
    (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-prefix-p "To reach an agent" text)) (+test-crew-talk--said 4)))
                         "how said")
    (+test-crew-talk--write "/frobnicate")
    (+test-telegram-wait (lambda () (member "Emacs doesn't know that command." (+test-crew-talk--said))) "unknown command")
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (+test-crew-talk--write "anyone?" :thread (+test-telegram-crew-thread "ken"))
      (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-prefix-p "crew · proj isn't open in Emacs" text))
                                                (+test-crew-talk--said)))
                           "not open said"))
    (should-not (+test-crew-talk--sent))))

;; ====== YOUR ANSWER ======

(defun +test-crew-talk--answered ()
  "The questions answered with your words: (NAME TEXT), oldest first."
  (mapcar #'cdr (reverse (seq-filter (lambda (done) (eq (car done) 'answer-text)) +test-telegram-crew-done))))

(defun +test-crew-talk--yours-in-room ()
  "What the room was told you sent."
  (seq-filter (lambda (done) (and (eq (car done) 'room) (eq (plist-get (cdr done) :kind) 'you))) +test-telegram-crew-done))

(defun +test-crew-talk--hand-message (chat thread)
  "The bot's message of a raised question in CHAT (THREAD): its params,
waited for."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-search " asks: " (plist-get params :text)))
                                            (+test-telegram-bot-sent-to chat thread)))
                       "the question sent"))

(defun +test-crew-talk--edited (regexp)
  "Wait until the bot edited a message to say something matching REGEXP."
  (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (+test-telegram-bot-calls-of "editMessageText")))
                       regexp))

(ert-deftest telegram-crew-talk/while-it-asks-your-words-answer-it ()
  "ada asking in its session (you away: its question in its topic): what
you write there is its answer, not a prompt (nothing sent or queued, the
room not told it's a prompt); a 👀; its question's message settled, not
\"answered in Emacs\" (its hand lowered within the answer); the rest of
its turn yours from Telegram."
  (+test-crew-talk
    (let ((session (+test-buffer "ada · builder"))
          (thread (+test-telegram-crew-thread "ada")))
      (plist-put (+test-telegram-crew-agent "ada") :buffer session)
      (unwind-protect
          (progn
            (+my/presence-set 'away)
            (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                                       :kind 'question :options '("Restore" "Rebuild") :takes-text t)
            (+test-crew-talk--hand-message +test-crew-talk--group thread)
            (+test-crew-talk--write "Neither: rebase it first\nthen ask again" :thread thread)
            (should (equal (+test-crew-talk--answered) '(("ada" "Neither: rebase it first\nthen ask again"))))
            (should-not (+test-crew-talk--sent))
            (should-not (+test-crew-talk--yours-in-room))
            (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "setMessageReaction")) "a 👀")
            (+test-crew-talk--edited "✓ answered: Neither: rebase it first …\\'")
            (should-not (seq-some (lambda (params) (string-search "answered in Emacs" (plist-get params :text)))
                                  (+test-telegram-bot-calls-of "editMessageText")))
            (should (+my/telegram-crew-from-telegram-p (+test-telegram-crew-agent "ada")))
            ;; Answered: what you write next is a prompt again.
            (+test-crew-talk--write "and the docs" :thread thread)
            (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] and the docs")))))
        (+my/presence-set 'here)
        (kill-buffer session)))))

(ert-deftest telegram-crew-talk/a-question-your-words-can-t-answer ()
  "Several questions, or one with no free answer: said, to answer it in
Emacs (or with its buttons); nothing sent, nothing answered, no 👀. You at
Emacs: all the same, its question never sent to Telegram."
  (+test-crew-talk
    (+test-telegram-crew-raise "ada" "q-1" "asks: Two things" :kind 'question :options '("Go to it"))
    (+test-crew-talk--write "the first" :thread (+test-telegram-crew-thread "ada"))
    (+test-telegram-wait (lambda () (member "Not sent: ada asks something your words can't answer from here. Answer it in Emacs."
                                            (+test-crew-talk--said (+test-telegram-crew-thread "ada"))))
                         "said in ada's topic")
    (+test-telegram-crew-raise "ken" "q-2" "asks: Yes or no?" :kind 'question :options '("Yes" "No"))
    (+test-crew-talk--write "maybe" :thread (+test-telegram-crew-thread "ken"))
    (+test-telegram-wait (lambda () (member "Not sent: ken asks something your words can't answer from here. Answer it with its buttons, or in Emacs."
                                            (+test-crew-talk--said (+test-telegram-crew-thread "ken"))))
                         "said in ken's topic")
    (should-not (+test-crew-talk--sent))
    (should-not (+test-crew-talk--answered))
    (should-not (+test-crew-talk--yours-in-room))
    (should-not (+test-telegram-bot-calls-of "setMessageReaction"))))

(ert-deftest telegram-crew-talk/a-reply-to-its-hand-in-general ()
  "Its topic refused, ada's question in General, labelled: a reply to it
answers it, that hand alone: its hand since changed, said, nothing sent;
answered once it's that hand again."
  (+test-crew-talk
    (push (cons "createForumTopic" (lambda (_) '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")))
          +test-telegram-bot-replies)
    (+my/telegram-groups--unlink "/proj/")
    (+my/telegram-groups--link "/proj/" +test-telegram-group nil)
    (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "createForumTopic")) 4)) "topics refused")
    (+my/presence-set 'away)
    (unwind-protect
        (let ((ada (+test-telegram-crew-agent "ada")))
          (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                                     :kind 'question :options '("Restore" "Rebuild") :takes-text t)
          (let ((hand (+test-crew-talk--hand-message +test-crew-talk--group nil)))
            (should (string-suffix-p "Or reply to this with your own answer." (plist-get hand :text)))
            (plist-put (plist-get ada :ask) :key "q-2")
            (+test-crew-talk--write "rebuild it" :reply-to (plist-get hand :message_id))
            (+test-telegram-wait (lambda () (member "Not sent: ada no longer asks that: nothing answered." (+test-crew-talk--said)))
                                 "a changed hand said")
            (should-not (+test-crew-talk--answered))
            (plist-put (plist-get ada :ask) :key "q-1")
            (+test-crew-talk--write "rebuild it" :reply-to (plist-get hand :message_id)))
          (should (equal (+test-crew-talk--answered) '(("ada" "rebuild it"))))
          (+test-crew-talk--edited "✓ answered: rebuild it\\'")
          (should-not (+test-crew-talk--sent)))
      (+my/presence-set 'here))))

(ert-deftest telegram-crew-talk/a-question-on-its-canvas-a-prompt-still ()
  "ada's question on its Agent UI canvas: its answer is a prompt, so what
you write goes as one."
  (+test-crew-talk
    (+test-telegram-crew-raise "ada" "q-1" "asks: Which one?" :kind 'question :canvas 'ask :takes-text t)
    (+test-crew-talk--write "the second" :thread (+test-telegram-crew-thread "ada"))
    (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] the second"))))
    (should-not (+test-crew-talk--answered))))

;; ====== AN AGENT TO YOU ======

(defun +test-crew-talk--turn (session &rest parts)
  "A turn of SESSION's, not from Telegram: PARTS said, a tool call between
each, then its end."
  (+test-telegram-session-fire session 'input-submitted :prompt "next issue")
  (let ((first t))
    (dolist (part parts)
      (unless first (+test-telegram-session-fire session 'tool-call-update))
      (setq first nil)
      (+test-telegram-session-fire session 'agent-message-chunk :text-chunk part)))
  (+test-telegram-session-fire session 'turn-complete :stop-reason "end_turn"))

(defun +test-crew-talk--wait-said (thread text)
  "Wait until the bot said TEXT in THREAD of the crew's group."
  (+test-telegram-wait (lambda () (member text (+test-crew-talk--said thread))) text))

(ert-deftest telegram-crew-talk/away-each-turn-answers-in-its-topic ()
  "Away: a turn of ada's, whoever started it, answers in ada's topic, what
it said after its last tool call, in full; a reply to it goes to ada."
  (+test-telegram-crew-sessions
    (+test-crew-talk--turn ada-session "Let me look." "Fixed the parser test:\n- the lexer\n- its tests")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Fixed the parser test:\n- the lexer\n- its tests")
    (should-not (member "Let me look." (+test-crew-talk--said)))
    (let ((answer (seq-find (lambda (params) (string-prefix-p "Fixed" (plist-get params :text)))
                            (+test-telegram-bot-sent-to +test-crew-talk--group))))
      (+test-crew-talk--write "thanks, now the docs" :reply-to (plist-get answer :message_id)
                              :thread (+test-telegram-crew-thread "ada")))
    (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] thanks, now the docs"))))))

(ert-deftest telegram-crew-talk/here-only-turns-you-started-from-telegram ()
  "Here: a turn not from Telegram, nothing; one you started from Telegram
answers you there, and its raised hand comes there too."
  (+test-telegram-crew-sessions
    (+my/presence-set 'here)
    (+test-crew-talk--turn ada-session "Not for Telegram.")
    (+test-telegram-settle 0.1)
    (should-not (member "Not for Telegram." (+test-crew-talk--said)))
    ;; Submitted within the send, as agent-shell does.
    (+test-crew-talk--write "how far are you?" :thread (+test-telegram-crew-thread "ada"))
    (should-not (buffer-local-value '+my/telegram-crew--asked ada-session))
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm test")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "ada (builder) wants to run npm test")
    (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
    (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Halfway.")
    (+test-crew-talk--turn ada-session "Not this one either.")
    (+test-telegram-settle 0.1)
    (should-not (member "Not this one either." (+test-crew-talk--said)))))

(ert-deftest telegram-crew-talk/queued-then-sent-with-one-typed-in-emacs ()
  "Here, ada working: your text from Telegram queued, marked; agent-shell
sends it with a prompt typed in Emacs meanwhile, joined by a blank line:
the turn is yours from Telegram, its answer a reply to your message. The
same text typed in Emacs, unmarked: not yours from Telegram."
  (+test-telegram-crew-sessions
    (+my/presence-set 'here)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (thread (+test-telegram-crew-thread "ada")))
      (plist-put ada :state 'working)
      (let ((yours (plist-get (plist-get (+test-telegram-bot-message "and the docs" :chat +test-telegram-group :thread thread)
                                         :message)
                              :message_id)))
        (+test-telegram-settle 0.1)
        (should (equal (+test-crew-talk--sent) '(("ada" "[Telegram] and the docs"))))
        (+test-telegram-session-fire ada-session 'input-submitted :prompt "and the docs")
        (should-not (+my/telegram-crew-from-telegram-p ada))
        (should (buffer-local-value '+my/telegram-crew--asked ada-session))
        (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (+test-telegram-session-fire ada-session 'input-submitted
                                     :prompt "and the tests\n\n[Telegram] and the docs")
        (should (+my/telegram-crew-from-telegram-p ada))
        (should-not (buffer-local-value '+my/telegram-crew--asked ada-session))
        (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Both done.")
        (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (+test-crew-talk--wait-said thread "Both done.")
        (let ((answer (seq-find (lambda (params) (equal (plist-get params :text) "Both done."))
                                (+test-telegram-bot-sent-to +test-crew-talk--group thread))))
          (should (equal (plist-get (plist-get answer :reply_parameters) :message_id) yours)))))))

(ert-deftest telegram-crew-talk/stopped-said ()
  (+test-telegram-crew-sessions
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Started.")
    (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "cancelled")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Started.\n\nCancelled.")
    (+test-telegram-session-fire ken-session 'input-submitted :prompt "go")
    (+test-telegram-session-fire ken-session 'error :message "rate limited\nretry later")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ken") "Stopped on an error: rate limited")))

(ert-deftest telegram-crew-talk/away-a-raised-hand-in-its-topic ()
  "Away: ken's hand in ken's topic, its options as buttons; a press
answers it."
  (+test-telegram-crew-sessions
    (+test-telegram-crew-raise "ken" "req-7" "wants to run rm -rf build")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ken") "ken (reviewer) wants to run rm -rf build")
    (let* ((params (seq-find (lambda (params) (plist-get params :reply_markup))
                             (+test-telegram-bot-sent-to +test-crew-talk--group (+test-telegram-crew-thread "ken"))))
           (buttons (car (plist-get (plist-get params :reply_markup) :inline_keyboard))))
      (should (equal (mapcar (lambda (b) (plist-get b :text)) buttons) '("Allow" "Reject")))
      (+test-telegram-bot-press (plist-get (cadr buttons) :callback_data) (plist-get params :message_id)
                                :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (member '(answer "ken" "Reject") +test-telegram-crew-done)) "answered"))))

(ert-deftest telegram-crew-talk/a-backlog-goes-together ()
  "The bot's queue long: an agent's answers wait, then go as one message."
  (+test-telegram-crew-sessions
    (let ((+my/telegram-crew-backlog 0))
      (setq +my/telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (+test-crew-talk--turn ada-session "First.")
      (+test-crew-talk--turn ada-session "Second.")
      (+test-telegram-settle 0.2)
      (should-not (member "First." (+test-crew-talk--said)))
      (setq +my/telegram-bot--queue nil)
      (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "First.\n\n· · ·\n\nSecond."))))

;; ====== AN ANSWER IN SHORT ======

(defun +test-crew-talk--message (thread text)
  "The params of the bot's message TEXT in THREAD of the crew's group,
waited for."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) text))
                                            (+test-telegram-bot-sent-to +test-crew-talk--group thread)))
                       text))

(defun +test-crew-talk--buttons (params)
  "The buttons on the bot's message PARAMS: Telegram's, a row after the
other."
  (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun +test-crew-talk--more (params)
  "Press the More button on the bot's message PARAMS."
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) "More")) (+test-crew-talk--buttons params))))
    (should button)
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)))

(defun +test-crew-talk--state (name state)
  "Agent NAME in STATE, as agent-workspace has it: the change told."
  (let* ((agent (+test-telegram-crew-agent name))
         (old (plist-get agent :state)))
    (plist-put agent :state state)
    (run-hook-with-args 'agent-workspace-state-change-functions agent old state)))

(ert-deftest telegram-crew-talk/away-a-turn-not-yours-in-short ()
  "Away, a turn not started from Telegram: its first paragraph, a More
button under it (not waiting on you, for /status). More: the rest, a
reply to it in its topic, the button gone; pressed again, nothing more."
  (+test-telegram-crew-sessions
    (let ((thread (+test-telegram-crew-thread "ada")))
      (+test-crew-talk--turn ada-session "Let me look."
                             "Fixed the parser test: the lexer dropped its last token.\n\nWhat changed:\n- lexer.rs\n- its tests\n\nAll 412 tests pass.")
      (let* ((brief (+test-crew-talk--message thread "Fixed the parser test: the lexer dropped its last token."))
             (id (plist-get brief :message_id)))
        (should (equal (mapcar (lambda (button) (plist-get button :text)) (+test-crew-talk--buttons brief)) '("More")))
        (should-not (+my/telegram-bot-waiting))
        (+test-crew-talk--more brief)
        (let ((rest (+test-crew-talk--message thread "What changed:\n- lexer.rs\n- its tests\n\nAll 412 tests pass.")))
          (should (equal (plist-get (plist-get rest :reply_parameters) :message_id) id))
          (should-not (plist-get rest :reply_markup)))
        (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_id) id))
                                                  (+test-telegram-bot-calls-of "editMessageReplyMarkup")))
                             "its button gone")
        (should-not (plist-get (car (last (+test-telegram-bot-calls-of "editMessageReplyMarkup"))) :reply_markup))
        (+test-crew-talk--more brief)
        (+test-telegram-bot-handled)
        (+test-telegram-settle 0.1)
        (should (= (length (+test-crew-talk--said thread)) 3))))))

(ert-deftest telegram-crew-talk/a-short-answer-as-it-is ()
  "Away: an answer of one paragraph goes as it is, no button."
  (+test-telegram-crew-sessions
    (+test-crew-talk--turn ada-session "All done: the parser test passes.\n\n")
    (let ((sent (+test-crew-talk--message (+test-telegram-crew-thread "ada") "All done: the parser test passes.")))
      (should-not (plist-get sent :reply_markup)))))

(ert-deftest telegram-crew-talk/a-long-first-paragraph-cut-at-a-sentence-end ()
  "Away: a first paragraph over 600 characters, cut after its last
sentence within them; More: the rest of it, then what follows."
  (+test-telegram-crew-sessions
    (let* ((sentences (mapcar (lambda (i) (format "Step %02d of the fix went well." i)) (number-sequence 1 30)))
           (thread (+test-telegram-crew-thread "ada")))
      (should (= +my/telegram-crew-forward-brief-max 600))
      (+test-crew-talk--turn ada-session (concat (string-join sentences " ") "\n\nThe end."))
      (let ((brief (+test-crew-talk--message thread (string-join (seq-take sentences 20) " "))))
        (should (<= (length (plist-get brief :text)) 600))
        (+test-crew-talk--more brief)
        (+test-crew-talk--message thread (concat (string-join (nthcdr 20 sentences) " ") "\n\nThe end."))))))

(ert-deftest telegram-crew-talk/stopped-said-under-the-short-answer ()
  "Away, a turn cancelled: its first paragraph, then that it was
cancelled; More: the rest."
  (+test-telegram-crew-sessions
    (let ((thread (+test-telegram-crew-thread "ada")))
      (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
      (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Half the suite ran.\n\n200 passed so far.")
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (+test-crew-talk--more (+test-crew-talk--message thread "Half the suite ran.\n\nCancelled."))
      (+test-crew-talk--message thread "200 passed so far."))))

(ert-deftest telegram-crew-talk/yours-from-telegram-in-full ()
  "Away: a turn you started from Telegram answers in full, no button; so
does the turn it carries on with, after its background work."
  (+test-telegram-crew-sessions
    (let ((thread (+test-telegram-crew-thread "ada")))
      (+test-crew-talk--write "run the whole suite" :thread thread)
      (+test-crew-talk--state "ada" 'working)
      (+test-telegram-session-fire ada-session 'agent-message-chunk
                                   :text-chunk "It runs in the background.\n\nI'll pick it up when it finishes.")
      (+test-crew-talk--state "ada" 'done)
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (+test-crew-talk--state "ada" 'waiting)
      (should-not (plist-get (+test-crew-talk--message thread "It runs in the background.\n\nI'll pick it up when it finishes.")
                             :reply_markup))
      (+test-crew-talk--state "ada" 'working)
      (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "The suite passed.\n\nAll 412 tests.")
      (should (+my/telegram-crew-from-telegram-p (+test-telegram-crew-agent "ada")))
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (should-not (plist-get (+test-crew-talk--message thread "The suite passed.\n\nAll 412 tests.") :reply_markup)))))

(ert-deftest telegram-crew-talk/in-short-turned-off ()
  "`+my/telegram-crew-forward-brief' nil: away, every answer in full."
  (+test-telegram-crew-sessions
    (let ((+my/telegram-crew-forward-brief nil))
      (+test-crew-talk--turn ada-session "Fixed it.\n\nThe lexer, and its tests.")
      (should-not (plist-get (+test-crew-talk--message (+test-telegram-crew-thread "ada") "Fixed it.\n\nThe lexer, and its tests.")
                             :reply_markup)))))

(ert-deftest telegram-crew-talk/a-backlog-in-short ()
  "The bot's queue long: each answer cut on its own, together in one
message; More: their rests together."
  (+test-telegram-crew-sessions
    (let ((+my/telegram-crew-backlog 0)
          (thread (+test-telegram-crew-thread "ada")))
      (setq +my/telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (+test-crew-talk--turn ada-session "First.\n\nIts details.")
      (+test-crew-talk--turn ada-session "Short.")
      (+test-crew-talk--turn ada-session "Third.\n\nAnd its.")
      (+test-telegram-settle 0.2)
      (setq +my/telegram-bot--queue nil)
      (+test-crew-talk--more (+test-crew-talk--message thread "First.\n\n· · ·\n\nShort.\n\n· · ·\n\nThird."))
      (+test-crew-talk--message thread "Its details.\n\n· · ·\n\nAnd its."))))

(ert-deftest telegram-crew-talk/where-an-answer-is-cut ()
  "Its first paragraph: up to a blank line outside a code block, a heading
alone with the paragraph under it. A long one: after a sentence's end, not
a numbered item's; else a line's end, else a space (…); not in a code
block: before it, else after it."
  (should (equal (+my/telegram-crew-talk--brief "Done.") '("Done.")))
  (should (equal (+my/telegram-crew-talk--brief "  Done.\n\n  \n") '("Done.")))
  (should (equal (+my/telegram-crew-talk--brief "## Report\n\nAll passed.\n\nDetails.")
                 '("## Report\n\nAll passed." . "Details.")))
  (should (equal (+my/telegram-crew-talk--brief "Run:\n```sh\na\n\nb\n```\n\nThen more.")
                 '("Run:\n```sh\na\n\nb\n```" . "Then more.")))
  (let ((+my/telegram-crew-forward-brief-max 20))
    (should (equal (+my/telegram-crew-talk--brief "One. Two three four five six.")
                   '("One." . "Two three four five six.")))
    (should (equal (+my/telegram-crew-talk--brief "aaaa bbbb cccc dddd eeee ffff")
                   '("aaaa bbbb cccc dddd …" . "eeee ffff")))
    (should (equal (+my/telegram-crew-talk--brief "Run this now:\n```\nmake all\nmake test\n```\n\nRest.")
                   '("Run this now:" . "```\nmake all\nmake test\n```\n\nRest.")))
    (should (equal (+my/telegram-crew-talk--brief "```\nline one\nline two\n```\nafter it all\n\nRest.")
                   '("```\nline one\nline two\n```" . "after it all\n\nRest.")))
    (should (equal (+my/telegram-crew-talk--brief "Done it all\n1. lexer\n2. tests\n\nMore.")
                   '("Done it all\n1. lexer" . "2. tests\n\nMore.")))))

(ert-deftest telegram-crew-talk/cmd-telegram-from-an-agent-in-its-topic ()
  "cmd/telegram from ada's session: in ada's topic, a reply to it to ada;
its question there, answered by what you write in the topic."
  (+test-telegram-crew-sessions
    (let (where)
      (+my/telegram--agent-where (+test-telegram-crew-agent "ada") (lambda (from about) (setq where (list from about))))
      (+test-telegram-wait (lambda () where) "where")
      (should (equal (car where) (list :chat +test-crew-talk--group :thread (+test-telegram-crew-thread "ada"))))
      (should (equal (cadr where) (list :agent (+test-telegram-crew-agent "ada"))))
      (let ((dir (make-temp-file (+test-tmp-file "telegram/ask-") t)))
        (+my/telegram--agent-ask dir "Which branch?" nil nil 60 (car where))
        (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Which branch?\n\nReply to this message with your answer.")
        (+test-crew-talk--write "main" :thread (+test-telegram-crew-thread "ada"))
        (+test-telegram-wait (lambda () (file-exists-p (expand-file-name "status" dir))) "answered")
        (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "out" dir)) (buffer-string)) "main\n"))
        (should-not (+test-crew-talk--sent))))))
