;;; tests/unit/test-telegram-crew-live.el -*- lexical-binding: t; -*-
;; config/telegram/crew-live.el, on the stand-in Telegram, crew and agent
;; sessions (tests/helper-telegram.el), its group linked: a turn answering
;; you in Telegram has a live message in its agent's topic, posted as it
;; starts (no notification; a reply to your message when you started it
;; there), edited in place as it goes (its state and time, the tool it
;; runs, its file and line; a raised hand), batched (nothing changed, no
;; edit; at most one an interval; none while the bot's queue is long),
;; then deleted as its answer comes, a new message replying to yours. Its
;; Stop button, on the post and each edit, none on its last edit: pressed,
;; the turn stopped; the turn over, nothing stopped, said. A turn not
;; answering you: none. Stopped: the same, said. Deleted in
;; Telegram: no longer edited, never posted again. A prompt queued: its
;; live message when its turn starts. A turn it starts by itself, or you
;; going away mid-turn: one then. At Emacs, a turn it starts by itself
;; after one of yours from Telegram that left it waiting on its background
;; work: yours too, it and its answer replies to your message; not after a
;; turn ending at rest, nor once a prompt from Emacs came. Emacs quitting,
;; the crew closing, its session ended: it says so.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-live--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-live (&rest body)
  "BODY with the stand-in crew's sessions (`+test-telegram-crew-sessions':
`ada-session', `ken-session', you away), live messages on, a short
interval, an agent's file and line its :where; a prompt sent to an agent
makes it work, then its session gets it (as agent-workspace does)."
  (declare (indent 0))
  `(+test-telegram-crew-sessions
     (let ((+my/telegram-crew-live t)
           (+my/telegram-crew-live-interval 0.3)
           (+test-telegram-crew-submitted-function
            (lambda (agent text)
              (+test-crew-live--set (plist-get agent :name) :state 'working)
              (+test-telegram-session-fire (plist-get agent :buffer) 'input-submitted :prompt text))))
       (cl-letf (((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         ,@body))))

(defun +test-crew-live--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (+test-telegram-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

(defun +test-crew-live--write (name text)
  "TEXT from you in agent NAME's topic: your message's id."
  (let ((update (+test-telegram-bot-message text :chat +test-telegram-group :thread (+test-telegram-crew-thread name))))
    (+test-telegram-bot-handled)
    (plist-get (plist-get update :message) :message_id)))

(defun +test-crew-live--posts (name)
  "The live messages posted in agent NAME's topic (sent without a
notification): their params, oldest first."
  (seq-filter (lambda (params) (plist-get params :disable_notification))
              (+test-telegram-bot-sent-to +test-crew-live--group (+test-telegram-crew-thread name))))

(defun +test-crew-live--posted (session)
  "Wait until SESSION's live message has its id from Telegram."
  (+test-telegram-wait (lambda () (plist-get (gethash session +my/telegram-crew-live--lives) :message))
                       "the live message's id"))

(defun +test-crew-live--post (name)
  "Agent NAME's live message, waited for: its params."
  (+test-telegram-wait (lambda () (car (last (+test-crew-live--posts name)))) (format "%s's live message" name)))

(defun +test-crew-live--answers (name)
  "What agent NAME's topic got besides its first line and its live
messages: params, oldest first."
  (seq-remove (lambda (params) (or (plist-get params :disable_notification)
                                   (string-prefix-p "Write here to talk to" (plist-get params :text))))
              (+test-telegram-bot-sent-to +test-crew-live--group (+test-telegram-crew-thread name))))

(defun +test-crew-live--edits (post)
  "The edits of live message POST (its params): theirs, oldest first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-live--group)
                                    (equal (plist-get params :message_id) (plist-get post :message_id))))
              (+test-telegram-bot-calls-of "editMessageText")))

(defun +test-crew-live--buttons (params)
  "The buttons a call of the live message's (its PARAMS) has: (LABEL .
DATA), its rows one after the other."
  (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data)))
          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun +test-crew-live--deleted-p (post)
  "Non-nil if live message POST was deleted."
  (seq-some (lambda (params) (equal (plist-get params :message_id) (plist-get post :message_id)))
            (+test-telegram-bot-calls-of "deleteMessage")))

(defun +test-crew-live--end (session &rest parts)
  "SESSION's turn says PARTS (a tool call between each), then ends."
  (let ((first t))
    (dolist (part parts)
      (unless first (+test-telegram-session-fire session 'tool-call-update))
      (setq first nil)
      (+test-telegram-session-fire session 'agent-message-chunk :text-chunk part)))
  (+test-telegram-session-fire session 'turn-complete :stop-reason "end_turn"))

;; ====== ITS TEXT ======

(ert-deftest telegram-crew-live/a-tool-s-words ()
  "A tool call: its kind's emoji, its description, else its title; paths
by their file names, backticks gone, on one line, cut."
  (should (equal (+my/telegram-crew-live--words '((:kind . "execute") (:title . "`tests/run.sh unit x`")
                                                  (:description . "Run the unit tests")))
                 "▶️ Run the unit tests"))
  (should (equal (+my/telegram-crew-live--words '((:kind . "read") (:title . "Read /Users/me/proj/src/lexer.rs")))
                 "📖 Read lexer.rs"))
  (should (equal (+my/telegram-crew-live--words '((:kind . "edit") (:title . "Edit `~/proj/src/a b.rs`")))
                 "✏️ Edit a b.rs"))
  (should (equal (+my/telegram-crew-live--words '((:kind . "execute") (:title . "cd /tmp/x && tests/run.sh all")))
                 "▶️ cd x && tests/run.sh all"))
  (should (equal (+my/telegram-crew-live--words '((:title . "Skill: agent-ui\nmore"))) "🔧 Skill: agent-ui"))
  (should (= (string-width (+my/telegram-crew-live--words (list (cons :title (make-string 100 ?x))))) 63))
  (should-not (+my/telegram-crew-live--words '((:kind . "read") (:title . "  ")))))

;; ====== A TURN OF YOURS FROM TELEGRAM ======

(ert-deftest telegram-crew-live/your-prompt-gets-a-live-reply-then-the-answer ()
  "You at Emacs, your prompt in ada's topic: a live message right under it
\(a reply, no notification), edited as ada works (its state, the tool it
runs, its file and line), never a new message; the turn ends: deleted,
then the answer, a reply to your prompt that notifies."
  (+test-crew-live
    (+my/presence-set 'here)
    (let* ((yours (+test-crew-live--write "ada" "fix the parser"))
           (post (+test-crew-live--post "ada")))
      (should (equal (plist-get (plist-get post :reply_parameters) :message_id) yours))
      (should (string-prefix-p "⚙️ " (plist-get post :text)))
      (+test-crew-live--set "ada" :state 'working :where '("src/lexer.rs" . 120))
      (+test-telegram-session-fire ada-session 'tool-call-update
                                   :tool-call '((:kind . "read") (:title . "Read /proj/src/lexer.rs")))
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-search "📍 src/lexer.rs:120" (plist-get params :text)))
                                                (+test-crew-live--edits post)))
                           "the live message edited")
      (let ((text (plist-get (car (last (+test-crew-live--edits post))) :text)))
        (should (string-match-p "\\`⚙️ working · just now\n📖 Read lexer.rs\n📍 src/lexer.rs:120\\'" text)))
      (should (= (length (+test-crew-live--posts "ada")) 1))
      (should-not (+test-crew-live--answers "ada"))
      (+test-crew-live--end ada-session "Let me look." "Fixed the parser.")
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the answer")
      (should (+test-crew-live--deleted-p post))
      (let ((answer (car (+test-crew-live--answers "ada"))))
        (should (equal (plist-get answer :text) "Fixed the parser."))
        (should (equal (plist-get (plist-get answer :reply_parameters) :message_id) yours))
        (should-not (plist-get answer :disable_notification)))
      ;; Deleted first, then the answer: in that order.
      (let ((calls (reverse (mapcar #'car +test-telegram-bot-calls))))
        (should (< (seq-position calls "deleteMessage")
                   (cl-position "sendMessage" calls :from-end t :test #'equal)))))))

(ert-deftest telegram-crew-live/away-a-turn-not-yours-in-its-topic ()
  "Away: a turn of ada's not from Telegram has its live message in its
topic, no reply; replaced by its answer, no reply either."
  (+test-crew-live
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "next issue")
    (let ((post (+test-crew-live--post "ada")))
      (should-not (plist-get post :reply_parameters))
      (+test-crew-live--end ada-session "Done with it.")
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the answer")
      (should (+test-crew-live--deleted-p post))
      (should-not (plist-get (car (+test-crew-live--answers "ada")) :reply_parameters)))))

(ert-deftest telegram-crew-live/here-a-turn-not-yours-none ()
  "At Emacs: a turn not from Telegram has no live message, nor answer."
  (+test-crew-live
    (+my/presence-set 'here)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "next issue")
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-settle 0.4)
    (+test-crew-live--end ada-session "Not for Telegram.")
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-live--posts "ada"))
    (should-not (+test-crew-live--answers "ada"))))

;; ====== BATCHED ======

(ert-deftest telegram-crew-live/nothing-changed-no-edit-the-latest-shown ()
  "Changes with nothing new: no edit. Several within an interval: one
edit, showing the latest."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (+test-crew-live--posted ada-session)
      (dotimes (_ 3) (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'activity))
      (+test-telegram-settle 0.5)
      (should-not (+test-crew-live--edits post))
      (+test-crew-live--set "ada" :where '("a.el" . 1))
      (+test-crew-live--set "ada" :where '("b.el" . 2))
      (+test-crew-live--set "ada" :where '("c.el" . 3))
      (+test-telegram-wait (lambda () (+test-crew-live--edits post)) "an edit")
      (+test-telegram-settle 0.5)
      (should (= (length (+test-crew-live--edits post)) 1))
      (should (string-suffix-p "📍 c.el:3" (plist-get (car (+test-crew-live--edits post)) :text))))))

(ert-deftest telegram-crew-live/the-bot-s-queue-long-none-goes ()
  "The bot's queue longer than its backlog: no live message goes; short
again, it does, showing the turn as it is then."
  (+test-crew-live
    (let ((+my/telegram-crew-backlog 0))
      (setq +my/telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (+test-crew-live--set "ada" :state 'working)
      (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
      (+test-crew-live--set "ada" :where '("late.el" . 9))
      (+test-telegram-settle 0.5)
      (should-not (+test-crew-live--posts "ada"))
      (setq +my/telegram-bot--queue nil)
      (should (string-suffix-p "📍 late.el:9" (plist-get (+test-crew-live--post "ada") :text))))))

;; ====== WHAT IT SAYS ======

(ert-deftest telegram-crew-live/a-raised-hand ()
  "ada's hand raised: its live message says what it asks; the hand's own
message, with its buttons, comes as before."
  (+test-crew-live
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (+test-telegram-crew-raise "ada" "req-1" "wants to run npm test")
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'state)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "✋ wants to run npm test" (plist-get params :text)))
                                                (+test-crew-live--edits post)))
                           "the hand in the live message")
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :text) "ada (builder) wants to run npm test"))
                                                (+test-crew-live--answers "ada")))
                           "the hand's own message"))))

(ert-deftest telegram-crew-live/stopped-the-live-message-gone ()
  "Cancelled, or an error: said as before, the live message deleted."
  (+test-crew-live
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Started.")
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (+test-telegram-wait (lambda () (member "Started.\n\nCancelled." (mapcar (lambda (p) (plist-get p :text)) (+test-crew-live--answers "ada"))))
                           "cancelled said")
      (should (+test-crew-live--deleted-p post)))
    (+test-telegram-session-fire ken-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ken")))
      (+test-telegram-session-fire ken-session 'error :message "rate limited")
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ken")) "the error said")
      (should (equal (plist-get (car (+test-crew-live--answers "ken")) :text) "Stopped on an error: rate limited"))
      (should (+test-crew-live--deleted-p post)))))

;; ====== ITS STOP BUTTON ======

(ert-deftest telegram-crew-live/its-stop-button-while-the-turn-runs ()
  "The live message has a Stop button (its agent's card's: card:stop:NAME)
as it's posted, and after each edit; its last edit, saying why the turn
ended, has none."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (should (equal (+test-crew-live--buttons post) '(("⏹ Stop" . "card:stop:ada"))))
      (+test-crew-live--posted ada-session)
      (+test-crew-live--set "ada" :where '("a.el" . 1))
      (let ((edit (+test-telegram-wait (lambda () (car (+test-crew-live--edits post))) "an edit")))
        (should (string-suffix-p "📍 a.el:1" (plist-get edit :text)))
        (should (equal (+test-crew-live--buttons edit) '(("⏹ Stop" . "card:stop:ada")))))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'closed)
      (let ((last (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-prefix-p "⏹ Its crew closed" (plist-get params :text)))
                                                            (+test-crew-live--edits post)))
                                       "its last edit")))
        (should-not (plist-get last :reply_markup))))))

(ert-deftest telegram-crew-live/its-stop-button-pressed ()
  "Stop pressed on ada's live message while it works: its turn stopped,
its context kept, said in its topic and in the room, nothing asked
first. Pressed again once the turn is over: nothing stopped, said."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let* ((post (+test-crew-live--post "ada"))
           (press (lambda ()
                    (+test-telegram-bot-press (cdar (+test-crew-live--buttons post)) (plist-get post :message_id)
                                              :chat +test-telegram-group :thread (+test-telegram-crew-thread "ada"))))
           (said (lambda (text)
                   (+test-telegram-wait (lambda () (member text (mapcar (lambda (params) (plist-get params :text))
                                                                        (+test-crew-live--answers "ada"))))
                                        text))))
      (+test-crew-live--posted ada-session)
      (funcall press)
      (funcall said "Stopped ada's turn: its context is kept.")
      (should (equal (seq-filter (lambda (done) (eq (car done) 'interrupt)) +test-telegram-crew-done)
                     '((interrupt "ada"))))
      (should (member '(room :kind you :to "ada" :text "turn stopped  (from Telegram)") +test-telegram-crew-done))
      ;; Its turn ends, cancelled: deleted, said as before.
      (+test-crew-live--set "ada" :state 'done)
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "cancelled")
      (+test-telegram-wait (lambda () (+test-crew-live--deleted-p post)) "the live message deleted")
      ;; Pressed again (a copy of it, the button still shown): said.
      (funcall press)
      (funcall said "ada isn't working: nothing to stop.")
      (should (= (seq-count (lambda (done) (eq (car done) 'interrupt)) +test-telegram-crew-done) 1)))))

;; ====== DELETED, QUEUED, BY ITSELF ======

(ert-deftest telegram-crew-live/deleted-in-telegram-left-alone ()
  "You delete it: its next edit not found, it's no longer edited, never
posted again, not deleted at the end; the answer comes."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (push (cons +test-crew-live--group (plist-get post :message_id)) +test-telegram-bot-deleted)
      (+test-crew-live--set "ada" :where '("a.el" . 1))
      (+test-telegram-wait (lambda () (+test-crew-live--edits post)) "its edit tried")
      (+test-crew-live--set "ada" :where '("b.el" . 2))
      (+test-telegram-settle 0.6)
      (should (= (length (+test-crew-live--edits post)) 1))
      (should (= (length (+test-crew-live--posts "ada")) 1))
      (+test-crew-live--end ada-session "Done.")
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the answer")
      (should-not (+test-crew-live--deleted-p post)))))

(ert-deftest telegram-crew-live/a-queued-prompt-its-own-when-its-turn-starts ()
  "At Emacs, ada at work on a turn not yours: your prompt queued (a 👀), no
live message; its turn starts: its live message, a reply to it."
  (+test-crew-live
    (+my/presence-set 'here)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "next issue")
    (+test-crew-live--set "ada" :state 'working)
    (let ((yours (+test-crew-live--write "ada" "and the docs")))
      (should (member '(room :kind you :to "ada" :text "and the docs  (from Telegram; queued for ada: busy)")
                      +test-telegram-crew-done))
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "setMessageReaction")) "a 👀")
      (+test-telegram-settle 0.4)
      (should-not (+test-crew-live--posts "ada"))
      (+test-crew-live--end ada-session "Not for Telegram.")
      (+test-telegram-session-fire ada-session 'input-submitted :prompt "[Telegram] and the docs")
      (should (equal (plist-get (plist-get (+test-crew-live--post "ada") :reply_parameters) :message_id) yours)))))

(ert-deftest telegram-crew-live/a-turn-it-starts-by-itself ()
  "Away: ada woken by its background work (no prompt, working): its live
message, deleted as its answer comes."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'waiting)
    (+test-telegram-settle 0.1)
    (should-not (+test-crew-live--posts "ada"))
    (+test-crew-live--set "ada" :state 'working)
    (let ((post (+test-crew-live--post "ada")))
      (+test-crew-live--end ada-session "The suite passed.")
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the answer")
      (should (+test-crew-live--deleted-p post)))))

(defun +test-crew-live--rest (name session text &optional waits)
  "Agent NAME's turn in SESSION says TEXT and ends, as agent-workspace has
it: done, then (WAITS) waiting on its background work, found after."
  (+test-telegram-session-fire session 'agent-message-chunk :text-chunk text)
  (+test-crew-live--set name :state 'done)
  (+test-telegram-session-fire session 'turn-complete :stop-reason "end_turn")
  (when waits
    (+test-crew-live--set name :state 'waiting)))

(defun +test-crew-live--by-itself (name session)
  "Agent NAME woken by its background work (no prompt): working, a tool
call, then a moment (its live message's)."
  (+test-crew-live--set name :state 'working)
  (+test-telegram-session-fire session 'tool-call-update
                               :tool-call '((:kind . "execute") (:description . "Read the suite's log")))
  (+test-telegram-settle 0.4))

(ert-deftest telegram-crew-live/your-turn-carried-on-by-its-background-work ()
  "At Emacs, your prompt in ada's topic, its turn ending with ada waiting
on its background work: the turn ada starts by itself when that work
ends is yours from Telegram too (its hands there), its live message and
its answer replies to your message. Again while it waits again; a turn
ending at rest ends it."
  (+test-crew-live
    (+my/presence-set 'here)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (yours (+test-crew-live--write "ada" "run the whole suite")))
      (+test-crew-live--post "ada")
      (+test-crew-live--rest "ada" ada-session "It runs in the background: I'll pick it up when it finishes." t)
      (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the first answer")
      (should-not (+my/telegram-crew-from-telegram-p ada))
      (+test-crew-live--set "ada" :state 'working)
      (+test-telegram-session-fire ada-session 'tool-call-update
                                   :tool-call '((:kind . "execute") (:description . "Read the suite's log")))
      (should (+my/telegram-crew-from-telegram-p ada))
      (let ((post (+test-telegram-wait (lambda () (cadr (+test-crew-live--posts "ada"))) "its live message")))
        (should (equal (plist-get (plist-get post :reply_parameters) :message_id) yours))
        (+test-crew-live--rest "ada" ada-session "3 failed: rerunning them in the background." t)
        (+test-telegram-wait (lambda () (cadr (+test-crew-live--answers "ada"))) "the second answer")
        (should (+test-crew-live--deleted-p post)))
      (+test-crew-live--by-itself "ada" ada-session)
      (should (= (length (+test-crew-live--posts "ada")) 3))
      (+test-crew-live--rest "ada" ada-session "The suite passed.")
      (+test-telegram-wait (lambda () (nth 2 (+test-crew-live--answers "ada"))) "the third answer")
      (let ((answers (+test-crew-live--answers "ada")))
        (should (equal (mapcar (lambda (params) (plist-get params :text)) answers)
                       '("It runs in the background: I'll pick it up when it finishes."
                         "3 failed: rerunning them in the background." "The suite passed.")))
        (should (seq-every-p (lambda (params) (equal (plist-get (plist-get params :reply_parameters) :message_id) yours))
                             answers)))
      ;; Ended at rest: the turn it starts by itself next isn't yours.
      (+test-crew-live--by-itself "ada" ada-session)
      (should-not (+my/telegram-crew-from-telegram-p ada))
      (+test-crew-live--rest "ada" ada-session "Not for Telegram.")
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-live--answers "ada")) 3))
      (should (= (length (+test-crew-live--posts "ada")) 3)))))

(ert-deftest telegram-crew-live/your-prompt-from-emacs-ends-it ()
  "At Emacs, your prompt from Telegram leaving ada waiting on its
background work, then a prompt from Emacs: the turn ada starts by itself
after isn't yours from Telegram."
  (+test-crew-live
    (+my/presence-set 'here)
    (+test-crew-live--write "ada" "run the whole suite")
    (+test-crew-live--post "ada")
    (+test-crew-live--rest "ada" ada-session "I'll pick it up when it finishes." t)
    (+test-telegram-wait (lambda () (+test-crew-live--answers "ada")) "the answer")
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "meanwhile, the docs")
    (+test-crew-live--rest "ada" ada-session "Docs done; the suite still runs." t)
    (+test-crew-live--by-itself "ada" ada-session)
    (should-not (+my/telegram-crew-from-telegram-p (+test-telegram-crew-agent "ada")))
    (+test-crew-live--rest "ada" ada-session "The suite passed.")
    (+test-telegram-settle 0.2)
    (should (= (length (+test-crew-live--answers "ada")) 1))
    (should (= (length (+test-crew-live--posts "ada")) 1))))

(ert-deftest telegram-crew-live/you-away-mid-turn ()
  "At Emacs, ada at work: none; you away: its live message then."
  (+test-crew-live
    (+my/presence-set 'here)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "next issue")
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-live--posts "ada"))
    (let ((+my/presence-change-functions (list #'+my/telegram-crew-live--presence-h)))
      (+my/presence-set 'away))
    (+test-crew-live--post "ada")
    (should-not (+test-crew-live--posts "ken"))))

;; ====== ITS END ======

(ert-deftest telegram-crew-live/its-crew-closed-its-session-ended ()
  "The crew closing mid-turn: it says so, no longer edited; a session
ended (its buffer killed): the same."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-crew-live--set "ken" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (+test-telegram-session-fire ken-session 'input-submitted :prompt "go")
    (let ((ada (+test-crew-live--post "ada"))
          (ken (+test-crew-live--post "ken")))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'closed)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "⏹ Its crew closed in Emacs at " (plist-get params :text)))
                                                (+test-crew-live--edits ada)))
                           "ada's said")
      (+test-telegram-session-fire ken-session 'clean-up)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "⏹ Its session ended at " (plist-get params :text)))
                                                (+test-crew-live--edits ken)))
                           "ken's said")
      (+test-crew-live--set "ada" :where '("a.el" . 1))
      (+test-telegram-settle 0.5)
      (should (= (length (+test-crew-live--edits ada)) 1))
      (should-not (+test-crew-live--deleted-p ada)))))

(ert-deftest telegram-crew-live/emacs-quitting ()
  "Emacs quitting mid-turn: its live message says Emacs closed, before
the crews close; not edited after."
  (+test-crew-live
    (+test-crew-live--set "ada" :state 'working)
    (+test-telegram-session-fire ada-session 'input-submitted :prompt "go")
    (let ((post (+test-crew-live--post "ada")))
      (+test-crew-live--posted ada-session)
      (+my/telegram-crew-live--quit-h)
      (let ((edit (car (last (+test-crew-live--edits post)))))
        (should (string-match-p "\\`⏹ Emacs closed at [0-9:]+\n\n⚙️ working" (plist-get edit :text)))
        ;; Its Stop button gone: nothing to stop once Emacs closed.
        (should-not (plist-get edit :reply_markup)))
      ;; Forgotten: the crews closing then (agent-workspace's own
      ;; quitting, after it) edit nothing.
      (let ((edits (length (+test-crew-live--edits post))))
        (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'closed)
        (+test-telegram-settle 0.3)
        (should (= (length (+test-crew-live--edits post)) edits))))
    ;; Before a hook of the default depth (agent-workspace's, closing the
    ;; crews), added after it or not.
    (let ((probe (lambda () nil)))
      (add-hook 'kill-emacs-hook probe)
      (unwind-protect
          (should (< (seq-position kill-emacs-hook #'+my/telegram-crew-live--quit-h)
                     (seq-position kill-emacs-hook probe)))
        (remove-hook 'kill-emacs-hook probe)))))
