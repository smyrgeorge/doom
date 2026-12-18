;;; tests/unit/test-telegram-crew-cards.el -*- lexical-binding: t; -*-
;; config/telegram/crew-cards.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el): an agent's card, sent by /status in its
;; topic as a new message (its state and time, issue and its full title,
;; branch, step, changed files, loop, events; a raised hand, waiting), its
;; buttons as its state says; never posted by itself, pinned or edited.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-cards--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-cards (&rest body)
  "BODY on the stand-in crew, its group linked; you here."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil))
       (+my/presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         (+test-telegram-crew-link)
         ,@body))))

(defun +test-crew-cards--posts (name)
  "The cards sent to agent NAME's topic (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (plist-get params :reply_markup))
              (+test-telegram-bot-sent-to +test-crew-cards--group (+test-telegram-crew-thread name))))

(defun +test-crew-cards--status (name)
  "/status in agent NAME's topic: the card it sent, its params."
  (let ((before (length (+test-crew-cards--posts name))))
    (+test-telegram-bot-message "/status" :chat +test-telegram-group :thread (+test-telegram-crew-thread name))
    (+test-telegram-wait (lambda () (> (length (+test-crew-cards--posts name)) before)) (format "%s's card sent" name))
    (car (last (+test-crew-cards--posts name)))))

(defun +test-crew-cards--buttons (params)
  "The buttons PARAMS' message carries: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun +test-crew-cards--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (+test-telegram-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

;; ====== /STATUS IN ITS TOPIC ======

(ert-deftest telegram-crew-cards/status-a-new-message-never-pinned-nor-edited ()
  "Linked: no card posted, nothing pinned; the agent changing edits
nothing. /status in its topic: its card as it is now, a new message
there with its buttons for it, each /status another."
  (+test-crew-cards
    (+test-crew-cards--set "ada" :state 'working :since (float-time))
    (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" '(:kind event :agent "ci" :to "ada" :text "build failed"))
    (+test-telegram-settle 0.3)
    (should-not (+test-crew-cards--posts "ada"))
    (should-not (+test-crew-cards--posts "ken"))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (let ((ken (+test-crew-cards--status "ken")))
      (should (equal (plist-get ken :parse_mode) "HTML"))
      (should (string-match-p "\\`🪑 at the desk · just now\nloop off\n\n<i>updated [0-9][0-9]:[0-9][0-9]</i>\\'"
                              (plist-get ken :text)))
      (should (equal (+test-crew-cards--buttons ken)
                     '((("💤 Sleep" . "card:sleep:ken") ("🔁 Loop on" . "card:loop-on:ken"))
                       (("↺ Reset" . "card:reset:ken"))))))
    (+test-crew-cards--set "ada" :state 'working :since (- (float-time) 750)
                           :issue "proj-7" :issue-title "Fix the lexer's last token & its <tests> at the end of the file, in every mode"
                           :branch "feat/proj-7-lexer" :where '("src/lexer.rs" . 120)
                           :activity '(:changed ("src/lexer.rs" "tests/lexer_test.rs" "README.md" "docs/a.md" "docs/b.md"))
                           :loop t :events 2)
    (let ((ada (+test-crew-cards--status "ada")))
      (should (string-prefix-p
               (concat "⚙️ working · 12m\n"
                       "📋 proj-7 Fix the lexer's last token &amp; its &lt;tests&gt; at the end of the file, in every mode\n"
                       "⑂ feat/proj-7-lexer\n"
                       "📍 src/lexer.rs:120\n"
                       "📝 lexer.rs, lexer_test.rs, README.md and 2 more\n"
                       "🔁 loop on\n"
                       "✉ 2 events waiting\n\n<i>updated ")
               (plist-get ada :text)))
      (should (equal (+test-crew-cards--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("⏸ Loop off" . "card:loop-off:ada"))
                       (("↺ Reset" . "card:reset:ada") ("⏹ Stop" . "card:stop:ada"))))))
    (+test-crew-cards--set "ada" :state 'done)
    (+test-telegram-settle 0.2)
    (should (string-prefix-p "✅ done · " (plist-get (+test-crew-cards--status "ada") :text)))
    (should (= (length (+test-crew-cards--posts "ada")) 2))
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))))

(ert-deftest telegram-crew-cards/hand-waiting-asleep ()
  "A raised hand: ✋, what it asks, Stop; waiting on its background work:
⏳ on what; asleep: Wake instead of Sleep, no Stop."
  (+test-crew-cards
    (+test-crew-cards--set "ada" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (let ((card (+test-crew-cards--status "ada")))
      (should (string-prefix-p "✋ wants to run npm install · just now\n" (plist-get card :text)))
      (should (assoc "⏹ Stop" (cadr (+test-crew-cards--buttons card)))))
    (+test-crew-cards--set "ada" :state 'waiting :ask '(:text "waiting on 2 commands"))
    (let ((card (+test-crew-cards--status "ada")))
      (should (string-prefix-p "⏳ waiting on 2 commands · just now\n" (plist-get card :text)))
      (should-not (assoc "⏹ Stop" (cadr (+test-crew-cards--buttons card)))))
    (+test-crew-cards--set "ada" :state 'asleep :ask nil)
    (let ((card (+test-crew-cards--status "ada")))
      (should (string-prefix-p "🌙 asleep · just now\n" (plist-get card :text)))
      (should (equal (caar (+test-crew-cards--buttons card)) '("🌅 Wake" . "card:wake:ada"))))))
