;;; tests/unit/test-telegram-crew-talk.el -*- lexical-binding: t; -*-
;; config/telegram/crew-talk.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: a new topic's first line;
;; your text in an agent's topic to it (the room told, from Telegram; a 👀;
;; queued while it works; asleep, said), whatever your presence; in General
;; #name, #role, #all, else how; a reply to an agent's message; an agent
;; gone, the crew not open, not text, a topic no agent's: said; a command
;; no one knows: the bot's own answer. An agent asking in its session:
;; your words in its topic, or a reply to its hand, its answer, not a
;; prompt; one they can't answer, or a hand since changed: said, nothing
;; sent; a question on its canvas: a prompt still.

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
  "Your text in ada's topic: ada's prompt, submitted; the room says it's
yours from Telegram; a 👀 on it; you at Emacs, all the same."
  (+test-crew-talk
    (let (sent-told)
      (add-hook '+my/telegram-crew-sent-functions (lambda (agent text) (push (list (plist-get agent :name) text) sent-told)))
      (unwind-protect
          (+test-crew-talk--write "fix the parser test" :thread (+test-telegram-crew-thread "ada"))
        (setq +my/telegram-crew-sent-functions nil))
      (should (equal (+test-crew-talk--sent) '(("ada" "fix the parser test"))))
      (should (member '(send "ada" "fix the parser test" :submit t) +test-telegram-crew-done))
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
  "#name, #role, #all; without #, how; someone not there, said."
  (+test-crew-talk
    (+test-crew-talk--write "#ken have a look")
    (+test-crew-talk--write "#builder build it")
    (+test-crew-talk--write "#all stand up")
    (should (equal (+test-crew-talk--sent)
                   '(("ken" "have a look") ("ada" "build it") ("ada" "stand up") ("ken" "stand up"))))
    (should (member '(room :kind you :to "all" :text "stand up  (from Telegram)") +test-telegram-crew-done))
    (+test-crew-talk--write "hello?")
    (+test-crew-talk--write "#nobody hi")
    (+test-telegram-wait (lambda () (member "No agent or role nobody." (+test-crew-talk--said))) "no one said")
    (should (seq-some (lambda (text) (string-prefix-p "To reach an agent, write in its topic" text)) (+test-crew-talk--said)))
    (should (= (length (+test-crew-talk--sent)) 4))))

(ert-deftest telegram-crew-talk/a-reply-to-an-agent-s-message ()
  "A reply in General to a message about ada: to ada."
  (+test-crew-talk
    (+my/telegram-bot-send "ada says hi" :chat +test-crew-talk--group :about (list :agent (+test-telegram-crew-agent "ada")))
    (+test-telegram-wait (lambda () (member "ada says hi" (+test-crew-talk--said))) "sent")
    (let ((id (plist-get (seq-find (lambda (params) (equal (plist-get params :text) "ada says hi"))
                                   (+test-telegram-bot-sent-to +test-crew-talk--group))
                         :message_id)))
      (+test-crew-talk--write "hi ada" :reply-to id))
    (should (equal (+test-crew-talk--sent) '(("ada" "hi ada"))))))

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
            (should (equal (+test-crew-talk--sent) '(("ada" "and the docs")))))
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
    (should (equal (+test-crew-talk--sent) '(("ada" "the second"))))
    (should-not (+test-crew-talk--answered))))

;; ====== AN AGENT TO YOU ======

(defvar +test-crew-talk--subscribed nil
  "agent-shell's subscriptions made: (BUFFER EVENT HANDLER), the latest first.")

(defun +test-crew-talk--fire (buffer event &rest data)
  "agent-shell's EVENT in BUFFER, with DATA (a plist): to its subscribers."
  (let ((event-data (cl-loop for (key value) on data by #'cddr collect (cons key value))))
    (pcase-dolist (`(,b ,e ,handler) (reverse +test-crew-talk--subscribed))
      (when (and (eq b buffer) (eq e event))
        (funcall handler (list (cons :event event) (cons :data event-data)))))))

(defmacro +test-crew-talk-sessions (&rest body)
  "BODY with the stand-in crew linked, its agents' sessions `ada-session'
and `ken-session' watched (agent-shell stood in for: a prompt sent is
submitted at once), you away."
  (declare (indent 0))
  `(let ((+test-crew-talk--subscribed nil)
         (+test-telegram-crew-submitted-function
          (lambda (agent text)
            (when (plist-get agent :buffer)
              (+test-crew-talk--fire (plist-get agent :buffer) 'input-submitted :prompt text)))))
     (cl-letf (((symbol-function 'agent-shell-subscribe-to)
                (cl-function (lambda (&key shell-buffer event on-event &allow-other-keys)
                               (push (list shell-buffer event on-event) +test-crew-talk--subscribed)))))
       (+test-crew-talk
         (let ((ada-session (+test-buffer "ada · builder"))
               (ken-session (+test-buffer "ken · reviewer")))
           (plist-put (+test-telegram-crew-agent "ada") :buffer ada-session)
           (plist-put (+test-telegram-crew-agent "ken") :buffer ken-session)
           (dolist (buffer (list ada-session ken-session))
             (with-current-buffer buffer (+my/telegram-crew-talk--watch-h)))
           (+my/presence-set 'away)
           (unwind-protect (progn ,@body)
             (+my/presence-set 'here)
             (clrhash +my/telegram--hands)
             (kill-buffer ada-session)
             (kill-buffer ken-session)))))))

(defun +test-crew-talk--turn (session &rest parts)
  "A turn of SESSION's, not from Telegram: PARTS said, a tool call between
each, then its end."
  (+test-crew-talk--fire session 'input-submitted :prompt "next issue")
  (let ((first t))
    (dolist (part parts)
      (unless first (+test-crew-talk--fire session 'tool-call-update))
      (setq first nil)
      (+test-crew-talk--fire session 'agent-message-chunk :text-chunk part)))
  (+test-crew-talk--fire session 'turn-complete :stop-reason "end_turn"))

(defun +test-crew-talk--wait-said (thread text)
  "Wait until the bot said TEXT in THREAD of the crew's group."
  (+test-telegram-wait (lambda () (member text (+test-crew-talk--said thread))) text))

(ert-deftest telegram-crew-talk/away-each-turn-answers-in-its-topic ()
  "Away: a turn of ada's, whoever started it, answers in ada's topic, what
it said after its last tool call, in full; a reply to it goes to ada."
  (+test-crew-talk-sessions
    (+test-crew-talk--turn ada-session "Let me look." "Fixed the parser test:\n- the lexer\n- its tests")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Fixed the parser test:\n- the lexer\n- its tests")
    (should-not (member "Let me look." (+test-crew-talk--said)))
    (let ((answer (seq-find (lambda (params) (string-prefix-p "Fixed" (plist-get params :text)))
                            (+test-telegram-bot-sent-to +test-crew-talk--group))))
      (+test-crew-talk--write "thanks, now the docs" :reply-to (plist-get answer :message_id)
                              :thread (+test-telegram-crew-thread "ada")))
    (should (equal (+test-crew-talk--sent) '(("ada" "thanks, now the docs"))))))

(ert-deftest telegram-crew-talk/here-only-turns-you-started-from-telegram ()
  "Here: a turn not from Telegram, nothing; one you started from Telegram
answers you there, and its raised hand comes there too."
  (+test-crew-talk-sessions
    (+my/presence-set 'here)
    (+test-crew-talk--turn ada-session "Not for Telegram.")
    (+test-telegram-settle 0.1)
    (should-not (member "Not for Telegram." (+test-crew-talk--said)))
    ;; Submitted within the send, as agent-shell does.
    (+test-crew-talk--write "how far are you?" :thread (+test-telegram-crew-thread "ada"))
    (should-not (buffer-local-value '+my/telegram-crew--asked ada-session))
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm test")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "ada (builder) wants to run npm test")
    (+test-crew-talk--fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
    (+test-crew-talk--fire ada-session 'turn-complete :stop-reason "end_turn")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Halfway.")
    (+test-crew-talk--turn ada-session "Not this one either.")
    (+test-telegram-settle 0.1)
    (should-not (member "Not this one either." (+test-crew-talk--said)))))

(ert-deftest telegram-crew-talk/stopped-said ()
  (+test-crew-talk-sessions
    (+test-crew-talk--fire ada-session 'input-submitted :prompt "go")
    (+test-crew-talk--fire ada-session 'agent-message-chunk :text-chunk "Started.")
    (+test-crew-talk--fire ada-session 'turn-complete :stop-reason "cancelled")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "Started.\n\nCancelled.")
    (+test-crew-talk--fire ken-session 'input-submitted :prompt "go")
    (+test-crew-talk--fire ken-session 'error :message "rate limited\nretry later")
    (+test-crew-talk--wait-said (+test-telegram-crew-thread "ken") "Stopped on an error: rate limited")))

(ert-deftest telegram-crew-talk/away-a-raised-hand-in-its-topic ()
  "Away: ken's hand in ken's topic, its options as buttons; a press
answers it."
  (+test-crew-talk-sessions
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
  (+test-crew-talk-sessions
    (let ((+my/telegram-crew-backlog 0))
      (setq +my/telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (+test-crew-talk--turn ada-session "First.")
      (+test-crew-talk--turn ada-session "Second.")
      (+test-telegram-settle 0.2)
      (should-not (member "First." (+test-crew-talk--said)))
      (setq +my/telegram-bot--queue nil)
      (+test-crew-talk--wait-said (+test-telegram-crew-thread "ada") "First.\n\n· · ·\n\nSecond."))))

(ert-deftest telegram-crew-talk/cmd-telegram-from-an-agent-in-its-topic ()
  "cmd/telegram from ada's session: in ada's topic, a reply to it to ada;
its question there, answered by what you write in the topic."
  (+test-crew-talk-sessions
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

;; ====== /RESET, /STOP ======

(defun +test-crew-talk--press-on (regexp label)
  "Press LABEL on the last message the bot sent the group matching REGEXP."
  (let* ((params (car (last (seq-filter (lambda (params) (string-match-p regexp (plist-get params :text)))
                                        (+test-telegram-bot-sent-to +test-crew-talk--group)))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(ert-deftest telegram-crew-talk/reset-asked-first ()
  "/reset in ada's topic: asked there, Reset / Cancel; Reset: ada started
again, fresh (its turn stopped, working); Cancel: nothing. /reset NAME in
General: that agent."
  (+test-crew-talk
    (plist-put (+test-telegram-crew-agent "ada") :state 'working)
    (+test-crew-talk--write "/reset" :thread (+test-telegram-crew-thread "ada"))
    (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-prefix-p "Reset ada?" text))
                                              (+test-crew-talk--said (+test-telegram-crew-thread "ada"))))
                         "asked in ada's topic")
    (should-not (assq 'restart +test-telegram-crew-done))
    (+test-crew-talk--press-on "\\`Reset ada?" "Reset")
    (should (equal (assq 'restart +test-telegram-crew-done) '(restart "ada")))
    (should (string-search "✓ ada started again, fresh (its turn stopped)"
                           (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))
    (+test-crew-talk--write "/reset ken")
    (+test-telegram-wait (lambda () (member "Reset ken? Its conversation is lost; its worktree, branch and issue stay."
                                            (+test-crew-talk--said)))
                         "asked in General")
    (+test-crew-talk--press-on "\\`Reset ken?" "Cancel")
    (should-not (member '(restart "ken") +test-telegram-crew-done))))

(ert-deftest telegram-crew-talk/stop-its-turn ()
  "/stop in ada's topic while it works: its turn interrupted, said; not
working: said, nothing done; /stop #ken in General: ken."
  (+test-crew-talk
    (plist-put (+test-telegram-crew-agent "ada") :state 'working)
    (+test-crew-talk--write "/stop@stand_in_emacs_bot" :thread (+test-telegram-crew-thread "ada"))
    (+test-telegram-wait (lambda () (member "Stopped ada's turn: its context is kept."
                                            (+test-crew-talk--said (+test-telegram-crew-thread "ada"))))
                         "stopped")
    (should (member '(interrupt "ada") +test-telegram-crew-done))
    (+test-crew-talk--write "/stop #ken")
    (+test-telegram-wait (lambda () (member "ken isn't working: nothing to stop." (+test-crew-talk--said))) "said")
    (should-not (member '(interrupt "ken") +test-telegram-crew-done))))

(ert-deftest telegram-crew-talk/reset-said-when-it-can-t ()
  "No name in General; an agent not in the crew; one gone (its topic's);
in your chat with the bot: said, nothing reset."
  (+test-crew-talk
    (+test-crew-talk--write "/reset")
    (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-prefix-p "Say which" text)) (+test-crew-talk--said)))
                         "which said")
    (+test-crew-talk--write "/reset nobody")
    (+test-telegram-wait (lambda () (member "No agent nobody in crew · proj." (+test-crew-talk--said))) "nobody said")
    (let ((ada-thread (+test-telegram-crew-thread "ada")))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ken")))
      (+test-crew-talk--write "/stop" :thread ada-thread)
      (+test-telegram-wait (lambda () (member "ada is no longer in crew · proj." (+test-crew-talk--said ada-thread)))
                           "gone said"))
    (+test-telegram-bot-message "/reset")
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "Send /reset in an agent's topic" (plist-get params :text)))
                                              (+test-telegram-bot-sent-to 4242)))
                         "where said")
    (should-not (assq 'restart +test-telegram-crew-done))
    (should-not (assq 'interrupt +test-telegram-crew-done))))
