;;; tests/unit/test-telegram-crew-talk.el -*- lexical-binding: t; -*-
;; config/telegram/crew-talk.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: a new topic's first line;
;; your text in an agent's topic to it (the room told, from Telegram; a 👀;
;; queued while it works; asleep, said), whatever your presence; in General
;; #name, #role, #all, else how; a reply to an agent's message; an agent
;; gone, the crew not open, not text, a topic no agent's: said; a command
;; no one knows: the bot's own answer.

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
