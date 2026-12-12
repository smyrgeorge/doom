;;; tests/unit/test-telegram-crew-commands.el -*- lexical-binding: t; -*-
;; config/telegram/crew-commands.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked, each agent's card sent by
;; /status in its topic: a card's buttons (Sleep, Wake, Loop on and off,
;; Reset, Stop), after Emacs restarted too; Sleep and Reset at once at
;; rest, asked first while it works, waits or asks; Wake at its role's
;; max, said; each said, and in the room from Telegram, the card left as
;; it was (/status again for the latest). The commands in an agent's topic
;; (/status its card, /sleep, /wake, /wakeup, /loop on|off, /loop, /reset,
;; /stop), in General with a name or without, in your chat with the bot;
;; one for an agent gone, or not in the crew.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-commands--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-commands (&rest body)
  "BODY with the stand-in crew, its group linked, each agent's card sent
by /status in its topic; you here."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil))
       (+my/presence-set 'here)
       (+test-telegram-crew-link)
       (dolist (name '("ada" "ken"))
         (+test-telegram-bot-message "/status" :chat +test-telegram-group :thread (+test-telegram-crew-thread name)))
       (+test-telegram-wait (lambda () (and (+test-crew-commands--card "ada") (+test-crew-commands--card "ken")))
                            "the cards sent")
       ,@body)))

(defun +test-crew-commands--cards (name)
  "The cards sent to agent NAME's topic (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params)
                (string-prefix-p "card:" (or (plist-get (caar (plist-get (plist-get params :reply_markup) :inline_keyboard))
                                                        :callback_data)
                                             "")))
              (+test-telegram-bot-sent-to +test-crew-commands--group (+test-telegram-crew-thread name))))

(defun +test-crew-commands--card (name)
  "Agent NAME's first card's message id."
  (plist-get (car (+test-crew-commands--cards name)) :message_id))

(defun +test-crew-commands--press (name action &optional message)
  "Press ACTION's button (card:ACTION:NAME) on agent NAME's card (or
MESSAGE, a copy of it), in its topic."
  (+test-telegram-bot-press (format "card:%s:%s" action name) (or message (+test-crew-commands--card name))
                            :chat +test-telegram-group :thread (+test-telegram-crew-thread name))
  (+test-telegram-settle 0.1))

(defun +test-crew-commands--write (text &rest args)
  "TEXT from you in the crew's group (ARGS: `+test-telegram-bot-message''s),
then a moment."
  (apply #'+test-telegram-bot-message text :chat +test-telegram-group args)
  (+test-telegram-settle 0.1))

(defun +test-crew-commands--said (&optional name)
  "What the bot said in agent NAME's topic (nil: the group's General...
and anywhere in it), oldest first."
  (mapcar (lambda (params) (plist-get params :text))
          (seq-filter (lambda (params) (or name (not (plist-get params :message_thread_id))))
                      (+test-telegram-bot-sent-to +test-crew-commands--group
                                                  (and name (+test-telegram-crew-thread name))))))

(defun +test-crew-commands--wait-said (name text)
  "Wait until the bot said TEXT (a regexp) in agent NAME's topic (nil:
General)."
  (+test-telegram-wait (lambda () (seq-some (lambda (said) (string-match-p text said)) (+test-crew-commands--said name)))
                       text))

(defun +test-crew-commands--answer (name regexp label)
  "Press LABEL on the last message in agent NAME's topic (nil: General)
matching REGEXP."
  (let* ((params (car (last (seq-filter (lambda (params) (string-match-p regexp (plist-get params :text)))
                                        (+test-telegram-bot-sent-to +test-crew-commands--group
                                                                    (and name (+test-telegram-crew-thread name)))))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(defun +test-crew-commands--settled (text)
  "Non-nil if a message was edited to end with ✓ TEXT."
  (seq-some (lambda (params) (string-suffix-p (concat "✓ " text) (plist-get params :text)))
            (+test-telegram-bot-calls-of "editMessageText")))

(defun +test-crew-commands--done (what name)
  "Non-nil if the crew was asked WHAT (sleep, wake, restart...) for NAME."
  (seq-some (lambda (done) (and (eq (car done) what) (equal (cadr done) name))) +test-telegram-crew-done))

(defun +test-crew-commands--room (name)
  "What the room was told was done to NAME from Telegram, oldest first."
  (mapcar (lambda (done) (plist-get (cdr done) :text))
          (reverse (seq-filter (lambda (done) (and (eq (car done) 'room) (eq (plist-get (cdr done) :kind) 'you)
                                                   (equal (plist-get (cdr done) :to) name)))
                               +test-telegram-crew-done))))

(defun +test-crew-commands--card-edits (name)
  "The edits of agent NAME's first card (their params)."
  (let ((id (+test-crew-commands--card name)))
    (seq-filter (lambda (params) (equal (plist-get params :message_id) id))
                (+test-telegram-bot-calls-of "editMessageText"))))

;; ====== THE BUTTONS ======

(ert-deftest telegram-crew-commands/sleep-at-rest-at-once-then-wake ()
  "Sleep on ada at the desk: asleep at once, said in its topic, the room
told from Telegram, its card left as it was; Wake: woken, said."
  (+test-crew-commands
    (+test-crew-commands--press "ada" "sleep")
    (+test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
    (should (+test-crew-commands--done 'sleep "ada"))
    (should (equal (+test-crew-commands--room "ada") '("put to sleep  (from Telegram)")))
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-commands--card-edits "ada"))
    (+test-crew-commands--press "ada" "wake")
    (+test-crew-commands--wait-said "ada" "\\`ada is waking up\\.\\'")
    (should (+test-crew-commands--done 'wake "ada"))
    (should (member "woken  (from Telegram)" (+test-crew-commands--room "ada")))
    ;; Awake: said, nothing done.
    (+test-crew-commands--press "ada" "wake")
    (+test-crew-commands--wait-said "ada" "\\`ada is awake already\\.\\'")
    (should (= (seq-count (lambda (done) (eq (car done) 'wake)) +test-telegram-crew-done) 1))))

(ert-deftest telegram-crew-commands/sleep-while-working-asked-first ()
  "Sleep on ada working, waiting or asking: asked first in its topic,
nothing done; Cancel: not; Sleep: asleep, its turn cut, said under it."
  (+test-crew-commands
    (plist-put (+test-telegram-crew-agent "ada") :state 'working)
    (+test-crew-commands--press "ada" "sleep")
    (+test-crew-commands--wait-said "ada" "\\`ada is working: put it to sleep anyway\\? Its turn is cut")
    (should-not (+test-crew-commands--done 'sleep "ada"))
    (+test-crew-commands--answer "ada" "\\`ada is working: put it to sleep" "Cancel")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "Not put to sleep")) "cancelled")
    (should-not (+test-crew-commands--done 'sleep "ada"))
    (plist-put (+test-telegram-crew-agent "ada") :state 'waiting)
    (+test-crew-commands--press "ada" "sleep")
    (+test-crew-commands--wait-said "ada" "\\`ada is waiting on its background work: put it to sleep anyway\\?")
    (+test-crew-commands--answer "ada" "\\`ada is waiting on its background work" "Sleep")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "ada is asleep now (its turn cut)")) "slept")
    (should (+test-crew-commands--done 'sleep "ada"))
    (plist-put (+test-telegram-crew-agent "ken") :state 'hand)
    (+test-crew-commands--press "ken" "sleep")
    (+test-crew-commands--wait-said "ken" "\\`ken is asking you something: put it to sleep anyway\\?")))

(ert-deftest telegram-crew-commands/wake-at-its-role-s-max-said ()
  "Wake with ada's role at its max: said why, nothing done."
  (+test-crew-commands
    (plist-put (+test-telegram-crew-agent "ada") :state 'asleep)
    (setq +test-telegram-crew-full '("builder"))
    (+test-crew-commands--press "ada" "wake")
    (+test-crew-commands--wait-said "ada" "\\`Not woken: 1 builder runs already, as many as the role allows\\.\\'")
    (should-not (+test-crew-commands--done 'wake "ada"))
    (should-not (+test-crew-commands--room "ada"))))

(ert-deftest telegram-crew-commands/loop-on-off ()
  "Loop on: it loops, said, the room told; Loop off: no longer; a role
without labels: said, nothing changed."
  (+test-crew-commands
    (+test-crew-commands--press "ada" "loop-on")
    (+test-crew-commands--wait-said "ada" "\\`ada loops now: once free, it takes the next ready issue of its role\\.\\'")
    (should (plist-get (+test-telegram-crew-agent "ada") :loop))
    (should (equal (+test-crew-commands--room "ada") '("loop on  (from Telegram)")))
    (+test-crew-commands--press "ada" "loop-off")
    (+test-crew-commands--wait-said "ada" "\\`ada no longer loops\\.\\'")
    (should-not (plist-get (+test-telegram-crew-agent "ada") :loop))
    (plist-put (+test-telegram-crew-agent "ken") :no-labels t)
    (+test-crew-commands--press "ken" "loop-on")
    (+test-crew-commands--wait-said "ken" "\\`Not looping: ken.s role, reviewer, has no labels")
    (should-not (plist-get (+test-telegram-crew-agent "ken") :loop))))

(ert-deftest telegram-crew-commands/reset-at-rest-at-once-working-asked ()
  "Reset on ada at the desk: started again at once, said; working: asked
first, Reset: started again, its turn cut; Cancel: nothing."
  (+test-crew-commands
    (+test-crew-commands--press "ada" "reset")
    (+test-crew-commands--wait-said "ada" "\\`ada started again, fresh\\.\\'")
    (should (+test-crew-commands--done 'restart "ada"))
    (should (equal (+test-crew-commands--room "ada") '("reset: started again, fresh  (from Telegram)")))
    (setq +test-telegram-crew-done nil)
    (plist-put (+test-telegram-crew-agent "ken") :state 'working)
    (+test-crew-commands--press "ken" "reset")
    (+test-crew-commands--wait-said "ken" "\\`ken is working: reset it anyway\\? Its turn is cut, its conversation lost")
    (should-not (+test-crew-commands--done 'restart "ken"))
    (+test-crew-commands--answer "ken" "\\`ken is working: reset" "Cancel")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "Not reset")) "cancelled")
    (should-not (+test-crew-commands--done 'restart "ken"))
    (+test-crew-commands--press "ken" "reset")
    (+test-crew-commands--answer "ken" "\\`ken is working: reset" "Reset")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "ken started again, fresh (its turn cut)")) "reset")
    (should (+test-crew-commands--done 'restart "ken"))))

(ert-deftest telegram-crew-commands/stop-while-it-works ()
  "Stop on ada working: its turn interrupted, said, the room told; not
working: said, nothing done."
  (+test-crew-commands
    (plist-put (+test-telegram-crew-agent "ada") :state 'working)
    (+test-crew-commands--press "ada" "stop")
    (+test-crew-commands--wait-said "ada" "\\`Stopped ada's turn: its context is kept\\.\\'")
    (should (+test-crew-commands--done 'interrupt "ada"))
    (should (equal (+test-crew-commands--room "ada") '("turn stopped  (from Telegram)")))
    (+test-crew-commands--press "ken" "stop")
    (+test-crew-commands--wait-said "ken" "\\`ken isn't working: nothing to stop\\.\\'")
    (should-not (+test-crew-commands--done 'interrupt "ken"))))

(ert-deftest telegram-crew-commands/buttons-work-after-emacs-restarted ()
  "A card's buttons need nothing kept in Emacs: after a restart (the
bot's messages forgotten), Sleep still puts its agent to sleep. One for
an agent gone, or its crew closed: said."
  (+test-crew-commands
    (clrhash +my/telegram-bot--handles)
    (clrhash +my/telegram-bot--by-message)
    (+test-crew-commands--press "ada" "sleep")
    (+test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
    (should (+test-crew-commands--done 'sleep "ada"))
    (should (member (car (last (+test-telegram-bot-calls-of "answerCallbackQuery")))
                    (list (list :callback_query_id (format "cb%d" +test-telegram-bot--update-id)))))
    (let ((ken-thread (+test-telegram-crew-thread "ken"))
          (ken-card (+test-crew-commands--card "ken")))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ada")))
      (+test-telegram-bot-press "card:reset:ken" ken-card :chat +test-telegram-group :thread ken-thread)
      (+test-telegram-wait (lambda () (member "ken is no longer in crew · proj."
                                              (mapcar (lambda (p) (plist-get p :text))
                                                      (+test-telegram-bot-sent-to +test-crew-commands--group ken-thread))))
                           "gone said"))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (+test-crew-commands--press "ada" "wake")
      (+test-crew-commands--wait-said "ada" "\\`crew · proj isn't open in Emacs"))))

;; ====== THE COMMANDS ======

(ert-deftest telegram-crew-commands/in-its-topic-no-name-needed ()
  "In ada's topic: /sleep, /wake, /wakeup, /loop on, /loop off, /reset,
/stop act on ada, as its buttons do."
  (+test-crew-commands
    (let ((thread (+test-telegram-crew-thread "ada")))
      (+test-crew-commands--write "/sleep@stand_in_emacs_bot" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'")
      (+test-crew-commands--write "/wakeup" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`ada is waking up\\.\\'")
      (plist-put (+test-telegram-crew-agent "ada") :state 'desk)
      (+test-crew-commands--write "/loop on" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`ada loops now")
      (+test-crew-commands--write "/loop off" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`ada no longer loops\\.\\'")
      (+test-crew-commands--write "/reset" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`ada started again, fresh\\.\\'")
      (plist-put (+test-telegram-crew-agent "ada") :state 'working)
      (+test-crew-commands--write "/stop" :thread thread)
      (+test-crew-commands--wait-said "ada" "\\`Stopped ada's turn")
      (plist-put (+test-telegram-crew-agent "ada") :state 'asleep)
      (+test-crew-commands--write "/wake" :thread thread)
      (+test-telegram-wait (lambda () (= (seq-count (lambda (done) (eq (car done) 'wake)) +test-telegram-crew-done) 2))
                           "woken again")
      (dolist (what '(sleep restart interrupt))
        (should (+test-crew-commands--done what "ada")))
      (should-not (seq-some (lambda (done) (equal (cadr done) "ken")) +test-telegram-crew-done)))))

(ert-deftest telegram-crew-commands/loop-alone-says-with-its-button ()
  "/loop alone in ada's topic: whether it's on, with the button turning it
the other way; pressed, turned, said under it."
  (+test-crew-commands
    (+test-crew-commands--write "/loop" :thread (+test-telegram-crew-thread "ada"))
    (+test-crew-commands--wait-said "ada" "\\`ada's loop is off\\.\\'")
    (+test-crew-commands--answer "ada" "\\`ada's loop is off" "🔁 Loop on")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "ada loops now: once free, it takes the next ready issue of its role"))
                         "turned on")
    (should (plist-get (+test-telegram-crew-agent "ada") :loop))
    (+test-crew-commands--write "/loop" :thread (+test-telegram-crew-thread "ada"))
    (+test-crew-commands--wait-said "ada" "\\`ada's loop is on\\.\\'")
    (+test-crew-commands--answer "ada" "\\`ada's loop is on" "⏸ Loop off")
    (+test-telegram-wait (lambda () (+test-crew-commands--settled "ada no longer loops")) "turned off")))

(ert-deftest telegram-crew-commands/status-in-its-topic-its-card ()
  "/status in ada's topic: its card as it is now, a new message there,
its buttons with it (they work); nothing pinned. In General, the board."
  (+test-crew-commands
    (let ((thread (+test-telegram-crew-thread "ada")))
      (plist-put (+test-telegram-crew-agent "ada") :issue "proj-7")
      (+test-crew-commands--write "/status" :thread thread)
      (+test-telegram-wait (lambda () (= (length (+test-crew-commands--cards "ada")) 2)) "a new card")
      (let ((copy (cadr (+test-crew-commands--cards "ada"))))
        (should-not (equal (plist-get copy :message_id) (+test-crew-commands--card "ada")))
        (should (string-match-p "\\`🪑 at the desk · just now\n📋 proj-7\n" (plist-get copy :text)))
        (should (equal (plist-get (caar (plist-get (plist-get copy :reply_markup) :inline_keyboard)) :callback_data)
                       "card:sleep:ada"))
        (+test-crew-commands--press "ada" "sleep" (plist-get copy :message_id))
        (+test-crew-commands--wait-said "ada" "\\`ada is asleep now\\.\\'"))
      (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
      (+test-crew-commands--write "/status")
      (+test-crew-commands--wait-said nil "\\`<b>crew · proj</b> · updated "))))

(ert-deftest telegram-crew-commands/in-general-with-a-name-or-said-where ()
  "In General: /sleep ken acts on ken; /reset #ada on ada; without a name,
said where; an agent not in the crew, said; /status ken, its card."
  (+test-crew-commands
    (+test-crew-commands--write "/sleep ken")
    (+test-crew-commands--wait-said nil "\\`ken is asleep now\\.\\'")
    (should (+test-crew-commands--done 'sleep "ken"))
    (+test-crew-commands--write "/reset #ada")
    (+test-crew-commands--wait-said nil "\\`ada started again, fresh\\.\\'")
    (+test-crew-commands--write "/loop ada on")
    (+test-crew-commands--wait-said nil "\\`ada loops now")
    (+test-crew-commands--write "/sleep")
    (+test-crew-commands--wait-said nil "\\`Say which: send it in the agent's topic, or add its name (/sleep ada)\\.\\'")
    (+test-crew-commands--write "/stop nobody")
    (+test-crew-commands--wait-said nil "\\`No agent nobody in crew · proj\\.\\'")
    (+test-crew-commands--write "/status ken")
    (+test-crew-commands--wait-said nil "\\`🌙 asleep · ")))

(ert-deftest telegram-crew-commands/gone-not-linked-private ()
  "In a gone agent's topic: said; in your chat with the bot: where to send
it; nothing done."
  (+test-crew-commands
    (let ((ada-thread (+test-telegram-crew-thread "ada")))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ken")))
      (+test-crew-commands--write "/stop" :thread ada-thread)
      (+test-telegram-wait (lambda () (member "ada is no longer in crew · proj."
                                              (mapcar (lambda (p) (plist-get p :text))
                                                      (+test-telegram-bot-sent-to +test-crew-commands--group ada-thread))))
                           "gone said"))
    (+test-telegram-bot-message "/sleep")
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal "Send /sleep in an agent's topic, in its crew's group."
                                                                      (plist-get params :text)))
                                              (+test-telegram-bot-sent-to 4242)))
                         "where said")
    (should-not (seq-some (lambda (done) (memq (car done) '(sleep restart interrupt wake loop))) +test-telegram-crew-done))))
