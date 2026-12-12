;;; tests/unit/test-telegram-crew-cards.el -*- lexical-binding: t; -*-
;; config/telegram/crew-cards.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el): each agent's card in its topic, posted and
;; pinned as the crew's linked, edited in place as it changes (its state
;; and time, issue, branch, step, changed files, loop, events; a raised
;; hand, waiting), its buttons as its state says, batched; nothing changed,
;; no edit; Emacs restarted, the same card, pinned again; deleted, posted
;; again; Emacs quitting, said; the agent leaving, said, back the same
;; card; a new agent, its card; unlinked, said; no right to pin, said once
;; (no board to say it); cards off, none.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-cards--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-cards (&rest body)
  "BODY on the stand-in crew, cards on, a short interval, the bot an
admin allowed to pin; the crew not linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/telegram-crew-cards t)
           (+my/telegram-crew-board-interval 0.3)
           (+test-telegram-bot-member '(:status "administrator" :can_manage_topics t :can_pin_messages t)))
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         ,@body))))

(defun +test-crew-cards--posts (name)
  "The cards posted in agent NAME's topic (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (plist-get params :reply_markup))
              (+test-telegram-bot-sent-to +test-crew-cards--group (+test-telegram-crew-thread name))))

(defun +test-crew-cards--id (name)
  "The message id of agent NAME's card, as kept with the link."
  (plist-get (cdr (assoc name (+my/telegram-group-cards "/proj/"))) :message))

(defun +test-crew-cards--edits (name)
  "The edits of agent NAME's card (their params), oldest first."
  (let ((id (+test-crew-cards--id name)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-cards--group)
                                      (equal (plist-get params :message_id) id)))
                (+test-telegram-bot-calls-of "editMessageText"))))

(defun +test-crew-cards--last-edit (name)
  "The latest edit of agent NAME's card: its params."
  (car (last (+test-crew-cards--edits name))))

(defun +test-crew-cards--buttons (params)
  "The buttons PARAMS' message carries: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun +test-crew-cards--linked ()
  "The stand-in crew linked: each agent's card posted and pinned."
  (+test-telegram-crew-link)
  (+test-telegram-wait (lambda () (and (+test-crew-cards--id "ada") (+test-crew-cards--id "ken")
                                       (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2)))
                       "the cards posted and pinned"))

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

;; ====== POSTED, PINNED, EDITED ======

(ert-deftest telegram-crew-cards/posted-pinned-then-edited-in-place ()
  "Linked: each agent's card in its topic (no notification), its buttons
for it, pinned (no notification), kept with the link; a change edits it,
its buttons as its state says, the other agent's card untouched."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let* ((ada (car (+test-crew-cards--posts "ada")))
           (id (plist-get ada :message_id)))
      (should (= (length (+test-crew-cards--posts "ada")) 1))
      (should (= (length (+test-crew-cards--posts "ken")) 1))
      (should (eq (plist-get ada :disable_notification) t))
      (should (equal (plist-get ada :parse_mode) "HTML"))
      (should (string-match-p "\\`🪑 at the desk · just now\nloop off\n\n<i>updated [0-9][0-9]:[0-9][0-9]</i>\\'"
                              (plist-get ada :text)))
      (should (equal (+test-crew-cards--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                       (("↺ Reset" . "card:reset:ada")))))
      (should (member (list :chat_id +test-crew-cards--group :message_id id :disable_notification t)
                      (+test-telegram-bot-calls-of "pinChatMessage")))
      (should (equal (assoc "ada" (+my/telegram-group-cards "/proj/"))
                     (list "ada" :thread (+test-telegram-crew-thread "ada") :message id)))
      (+test-crew-cards--set "ada" :state 'working :since (- (float-time) 750)
                             :issue "proj-7" :issue-title "Fix the lexer's last token & its <tests>"
                             :branch "feat/proj-7-lexer" :where '("src/lexer.rs" . 120)
                             :activity '(:changed ("src/lexer.rs" "tests/lexer_test.rs" "README.md" "docs/a.md" "docs/b.md"))
                             :loop t :events 2)
      (+test-telegram-wait (lambda () (+test-crew-cards--edits "ada")) "ada's card edited")
      (let ((edit (car (+test-crew-cards--edits "ada"))))
        (should (string-prefix-p
                 (concat "⚙️ working · 12m\n"
                         "📋 proj-7 Fix the lexer's last token &amp; its &lt;tests&gt;\n"
                         "⑂ feat/proj-7-lexer\n"
                         "📍 src/lexer.rs:120\n"
                         "📝 lexer.rs, lexer_test.rs, README.md and 2 more\n"
                         "🔁 loop on\n"
                         "✉ 2 events waiting\n\n<i>updated ")
                 (plist-get edit :text)))
        (should (equal (+test-crew-cards--buttons edit)
                       '((("💤 Sleep" . "card:sleep:ada") ("⏸ Loop off" . "card:loop-off:ada"))
                         (("↺ Reset" . "card:reset:ada") ("⏹ Stop" . "card:stop:ada"))))))
      (+test-telegram-settle 0.4)
      (should-not (+test-crew-cards--edits "ken"))
      (should (= (length (+test-crew-cards--posts "ada")) 1)))))

(ert-deftest telegram-crew-cards/hand-waiting-asleep ()
  "A raised hand: ✋, what it asks, Stop; waiting on its background work:
⏳ on what; asleep: Wake instead of Sleep, no Stop."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (+test-crew-cards--set "ada" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (+test-telegram-wait (lambda () (+test-crew-cards--edits "ada")) "edited")
    (let ((edit (+test-crew-cards--last-edit "ada")))
      (should (string-prefix-p "✋ wants to run npm install · just now\n" (plist-get edit :text)))
      (should (assoc "⏹ Stop" (cadr (+test-crew-cards--buttons edit)))))
    (+test-crew-cards--set "ada" :state 'waiting :ask '(:text "waiting on 2 commands"))
    (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 2)) "edited again")
    (let ((edit (+test-crew-cards--last-edit "ada")))
      (should (string-prefix-p "⏳ waiting on 2 commands · just now\n" (plist-get edit :text)))
      (should-not (assoc "⏹ Stop" (cadr (+test-crew-cards--buttons edit)))))
    (+test-crew-cards--set "ada" :state 'asleep :ask nil)
    (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 3)) "asleep")
    (let ((edit (+test-crew-cards--last-edit "ada")))
      (should (string-prefix-p "🌙 asleep · just now\n" (plist-get edit :text)))
      (should (equal (caar (+test-crew-cards--buttons edit)) '("🌅 Wake" . "card:wake:ada"))))))

;; ====== BATCHED ======

(ert-deftest telegram-crew-cards/edits-batched-nothing-changed-none ()
  "Changes within the interval: one edit at its end, the last shown; the
same again: no edit; an event queued for it: its count shown."
  (+test-crew-cards
    (let ((+my/telegram-crew-board-interval 0.6))
      (+test-crew-cards--linked)
      (+test-crew-cards--set "ada" :state 'working :since (float-time))
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 1)) "the first edit")
      (+test-crew-cards--set "ada" :state 'done)
      (+test-crew-cards--set "ada" :state 'nap :ask '(:text "napping: nothing to build"))
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-cards--edits "ada")) 1))
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 2)) "the batch's edit" 2)
      (should (string-prefix-p "💤 napping: nothing to build · " (plist-get (+test-crew-cards--last-edit "ada") :text)))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'colour)
      (+test-telegram-settle 0.8)
      (should (= (length (+test-crew-cards--edits "ada")) 2))
      ;; An event for it, posted in the room: its card says so.
      (plist-put (+test-telegram-crew-agent "ada") :events 1)
      (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" '(:kind event :agent "ci" :to "ada" :text "build failed"))
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 3)) "the event's edit" 2)
      (should (string-search "✉ 1 event waiting" (plist-get (+test-crew-cards--last-edit "ada") :text))))))

;; ====== KEPT ======

(ert-deftest telegram-crew-cards/emacs-restarted-the-same-card-pinned-again ()
  "Emacs restarted (its ids read from the link): the bot starting edits
the same cards, pinned again (Telegram can't say if they still are); no
new message."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let ((ada (+test-crew-cards--id "ada")))
      (clrhash +my/telegram-crew-cards--cards)
      (setq +my/telegram-groups--read nil
            +my/telegram-groups--links nil
            +test-telegram-bot-pinned nil)
      (+my/telegram-bot-stop)
      (+my/telegram-bot-start)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 4)) "pinned again")
      (should (equal (plist-get (car (+test-crew-cards--edits "ada")) :message_id) ada))
      (should (member ada (mapcar (lambda (params) (plist-get params :message_id))
                                  (+test-telegram-bot-calls-of "pinChatMessage"))))
      (should (= (length (+test-crew-cards--posts "ada")) 1)))))

(ert-deftest telegram-crew-cards/deleted-posted-again-and-pinned ()
  "Deleted in Telegram: its edit not found, posted again in its topic and
pinned, the new id kept."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let ((id (+test-crew-cards--id "ada")))
      (+my/telegram-bot-call "deleteMessage" (list :chat_id +test-crew-cards--group :message_id id))
      (+test-telegram-settle 0.05)
      (+test-crew-cards--set "ada" :state 'working :since (float-time))
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--posts "ada")) 2)) "posted again")
      (let ((new (plist-get (cadr (+test-crew-cards--posts "ada")) :message_id)))
        (should-not (equal new id))
        (should (string-prefix-p "⚙️ working · " (plist-get (cadr (+test-crew-cards--posts "ada")) :text)))
        (+test-telegram-wait (lambda () (equal (+test-crew-cards--id "ada") new)) "kept")
        (+test-telegram-wait (lambda () (equal (plist-get (car (last (+test-telegram-bot-calls-of "pinChatMessage"))) :message_id) new))
                             "pinned")))))

(ert-deftest telegram-crew-cards/emacs-quitting-says-so-buttons-gone ()
  "Emacs quitting: each card says Emacs closed, its buttons gone; the
crews closing then (agent-workspace's own quitting, after it) say
nothing more. A crew closed while Emacs runs: said."
  (+test-crew-cards
    (+test-crew-cards--linked)
    ;; Before a hook of the default depth (agent-workspace's, closing
    ;; the crews), added after it or not.
    (let ((probe (lambda () nil)))
      (add-hook 'kill-emacs-hook probe)
      (unwind-protect
          (should (< (seq-position kill-emacs-hook #'+my/telegram-crew-board--quit-h)
                     (seq-position kill-emacs-hook probe)))
        (remove-hook 'kill-emacs-hook probe)))
    (let ((ada (+test-telegram-crew-agent "ada")))
      (run-hook-with-args 'agent-workspace-change-functions ada 'closed)
      (+test-telegram-wait (lambda () (+test-crew-cards--edits "ada")) "closed said")
      (should (string-match-p "\\`⏹ Its crew closed in Emacs at [0-9][0-9]:[0-9][0-9]\\.\n\n🪑 at the desk"
                              (plist-get (+test-crew-cards--last-edit "ada") :text)))
      (should-not (plist-member (+test-crew-cards--last-edit "ada") :reply_markup))
      ;; Opened again: the same card, its buttons back.
      (run-hook-with-args 'agent-workspace-change-functions ada 'created)
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 2)) "back")
      (should (plist-member (+test-crew-cards--last-edit "ada") :reply_markup))
      (+my/telegram-crew-board--quit-h)
      (dolist (name '("ada" "ken"))
        (let ((edit (+test-crew-cards--last-edit name)))
          (should (string-match-p "\\`⏹ Emacs closed at [0-9][0-9]:[0-9][0-9]\n\n🪑 at the desk" (plist-get edit :text)))
          (should-not (plist-member edit :reply_markup))))
      (let ((edits (length (+test-telegram-bot-calls-of "editMessageText"))))
        (dolist (agent +test-telegram-crew-agents)
          (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
        (+test-telegram-settle 0.4)
        (should (= (length (+test-telegram-bot-calls-of "editMessageText")) edits))))))

(ert-deftest telegram-crew-cards/left-said-back-the-same-card-a-new-one-its-own ()
  "An agent leaving the crew: its card says so, no buttons, no edit after;
back, the same card, its buttons again. A new agent: its card, in its new
topic."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (id (+test-crew-cards--id "ada")))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ken")))
      (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
      (+test-telegram-wait (lambda () (+test-crew-cards--edits "ada")) "said")
      (let ((edit (+test-crew-cards--last-edit "ada")))
        (should (string-match-p "\\`👋 ada left the crew at [0-9][0-9]:[0-9][0-9]\\.\\'" (plist-get edit :text)))
        (should-not (plist-member edit :reply_markup)))
      (+test-telegram-settle 0.4)
      (should (= (length (+test-crew-cards--edits "ada")) 1))
      ;; Back: its topic reopened, the same card.
      (setq +test-telegram-crew-agents (append +test-telegram-crew-agents (list ada)))
      (run-hook-with-args 'agent-workspace-change-functions ada 'created)
      (+test-telegram-wait (lambda () (= (length (+test-crew-cards--edits "ada")) 2)) "back")
      (should (equal (plist-get (+test-crew-cards--last-edit "ada") :message_id) id))
      (should (+test-crew-cards--buttons (+test-crew-cards--last-edit "ada")))
      (should (= (length (+test-crew-cards--posts "ada")) 1)))
    (let ((zoe (list :name "zoe" :role "tester" :colour "green" :project "/proj/" :state 'desk)))
      (setq +test-telegram-crew-agents (append +test-telegram-crew-agents (list zoe)))
      (run-hook-with-args 'agent-workspace-change-functions zoe 'created)
      (+test-telegram-wait (lambda () (and (+test-telegram-crew-thread "zoe") (+test-crew-cards--posts "zoe"))) "its card")
      (should (equal (caar (+test-crew-cards--buttons (car (+test-crew-cards--posts "zoe"))))
                     '("💤 Sleep" . "card:sleep:zoe"))))))

(ert-deftest telegram-crew-cards/renamed-its-card-follows ()
  "An agent renamed: the same card, kept under its new name, its buttons
naming it."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (id (+test-crew-cards--id "ada")))
      (plist-put ada :name "eve")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (+test-telegram-wait (lambda () (+test-crew-cards--edits "eve")) "edited")
      (should (equal (+test-crew-cards--id "eve") id))
      (should-not (assoc "ada" (+my/telegram-group-cards "/proj/")))
      (should (equal (caar (+test-crew-cards--buttons (+test-crew-cards--last-edit "eve")))
                     '("💤 Sleep" . "card:sleep:eve"))))))

(ert-deftest telegram-crew-cards/unlinked-no-longer-updated ()
  "Unlinked: each card says it's no longer updated, its buttons gone; the
agents' changes then edit nothing."
  (+test-crew-cards
    (+test-crew-cards--linked)
    (let ((ada (+test-crew-cards--id "ada")))
      (+test-telegram-bot-message "/unlink" :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :message_id) ada))
                                                (+test-telegram-bot-calls-of "editMessageText")))
                           "said")
      (let ((edit (seq-find (lambda (params) (equal (plist-get params :message_id) ada))
                            (+test-telegram-bot-calls-of "editMessageText"))))
        (should (string-match-p "\\`Unlinked at [0-9][0-9]:[0-9][0-9]: no longer updated\\.\n\n🪑 at the desk"
                                (plist-get edit :text)))
        (should-not (plist-member edit :reply_markup)))
      (let ((before (length (+test-telegram-bot-calls-of "editMessageText"))))
        (+test-crew-cards--set "ada" :state 'working :since (float-time))
        (+test-telegram-settle 0.5)
        (should (= (length (+test-telegram-bot-calls-of "editMessageText")) before))))))

(ert-deftest telegram-crew-cards/no-right-to-pin-said-once ()
  "The bot can't pin, the board off: said once in General, the cards
there unpinned; with the board on, the board says it."
  (+test-crew-cards
    (let ((+test-telegram-bot-member '(:status "administrator" :can_manage_topics t)))
      (+test-telegram-crew-link)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2)) "tried")
      (+test-telegram-settle 0.1)
      (let ((said (seq-filter (lambda (params) (string-prefix-p "I can't pin the agents' cards" (plist-get params :text)))
                              (+test-telegram-bot-sent-to +test-crew-cards--group))))
        (should (= (length said) 1))
        (should-not (plist-get (car said) :message_thread_id))))))

(ert-deftest telegram-crew-cards/off-none ()
  "`+my/telegram-crew-cards' nil: linking posts no card, changes edit
nothing."
  (+test-crew-cards
    (let ((+my/telegram-crew-cards nil))
      (+test-telegram-crew-link)
      (+test-crew-cards--set "ada" :state 'working :since (float-time))
      (+test-telegram-settle 0.4)
      (should-not (+test-crew-cards--posts "ada"))
      (should-not (+my/telegram-group-cards "/proj/"))
      (should-not (+test-telegram-bot-calls-of "pinChatMessage")))))
