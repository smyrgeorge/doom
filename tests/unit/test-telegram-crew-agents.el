;;; tests/unit/test-telegram-crew-agents.el -*- lexical-binding: t; -*-
;; config/telegram/crew-agents.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: an Agents topic, its icon 🤖
;; (one made before given it as it's loaded, at Emacs too; refused, asked
;; again as the bot starts), a message per agent (its heading, its card's
;; text and buttons), posted without a notification, never pinned. At Emacs:
;; saying so, not edited. Away: an agent's change edits its message, nothing
;; changed no edit, batched (at most one an interval, none while the bot's
;; queue is long). Back: each edited once, saying you're at Emacs; away
;; again, brought up to date. An agent joining: its message; leaving,
;; deleted; renamed, edited. The buttons: as a card's, said in the press's
;; popup (errors too), a question asked first in the agent's topic; /status
;; unchanged. Emacs restarted: the same messages edited. Loaded into a
;; running Emacs, its bot started: a message per agent at once, the same
;; ones if there. The crew closed: said, its buttons gone, the topic closed;
;; back, reopened. Deleted in Telegram: posted again; the topic gone, made
;; again. Written there: a reply to an agent's message, #name, to that
;; agent. Off, or a crew not linked: nothing. An agent without a thread: a
;; turn's answer on its message, in short (why it stopped under it),
;; nothing in its topic, no live message, whatever your presence; one with
;; a thread, in its topic; a turn yours from Telegram, where you wrote, its
;; message as it was; its thread made or reopened, the answer there in
;; full, its message without it.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-agents--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-agents--crew (&rest body)
  "BODY on the stand-in crew, the Agents topic on (edits a short interval
apart), you here (its presence hook alone); its group not linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions (list #'+my/telegram-crew-listing--presence-h))
           (+my/telegram-crew-agents t)
           (+my/telegram-crew-agents-interval 0.3))
       (+my/presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where))))
         (unwind-protect (progn ,@body)
           (let ((+my/presence-change-functions nil))
             (+my/presence-set 'here)))))))

(defmacro +test-crew-agents (&rest body)
  "BODY as `+test-crew-agents--crew', its group linked: each agent's
message posted."
  (declare (indent 0))
  `(+test-crew-agents--crew
     (+test-telegram-crew-link)
     (+test-crew-agents--posted "ada" "ken")
     ,@body))

(defun +test-crew-agents--thread ()
  "The Agents topic's thread, as kept."
  (plist-get (+my/telegram-group-agents "/proj/") :thread))

(defun +test-crew-agents--kept (name)
  "Agent NAME's message, as kept: (:id :text :footer)."
  (cdr (assoc name (plist-get (+my/telegram-group-agents "/proj/") :messages))))

(defun +test-crew-agents--id (name)
  (plist-get (+test-crew-agents--kept name) :id))

(defun +test-crew-agents--posted (&rest names)
  "Wait until each agent of NAMES has its message."
  (dolist (name names)
    (+test-telegram-wait (lambda () (+test-crew-agents--id name)) (format "%s's message" name))))

(defun +test-crew-agents--posts ()
  "The messages posted in the Agents topic: their params, oldest first."
  (+test-telegram-bot-sent-to +test-crew-agents--group (+test-crew-agents--thread)))

(defun +test-crew-agents--edits (name)
  "The edits of agent NAME's message: their params, oldest first."
  (let ((id (+test-crew-agents--id name)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-agents--group)
                                      (equal (plist-get params :message_id) id)))
                (+test-telegram-bot-calls-of "editMessageText"))))

(defun +test-crew-agents--edited (name count)
  "Wait until agent NAME's message has COUNT edits: the last one's params."
  (+test-telegram-wait (lambda () (>= (length (+test-crew-agents--edits name)) count))
                       (format "%s's message edited %d times" name count))
  (car (last (+test-crew-agents--edits name))))

(defun +test-crew-agents--buttons (params)
  "The buttons PARAMS' message carries: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun +test-crew-agents--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change (WHAT: state)."
  (let* ((agent (+test-telegram-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

(defconst +test-crew-agents--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

;; ====== LINKED ======

(ert-deftest telegram-crew-agents/linked-a-topic-a-message-per-agent ()
  "Linked, you at Emacs: an Agents topic, kept with the link; in it a
message per agent, in the crew's order: its heading, its card's text,
saying you're at Emacs; its card's buttons; no notification, nothing
pinned. An agent changing meanwhile: no edit."
  (+test-crew-agents
    (should (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                                     (+test-telegram-bot-calls-of "createForumTopic"))))
    (should (integerp (+test-crew-agents--thread)))
    (let ((posts (+test-crew-agents--posts)))
      (should (= (length posts) 2))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
      (let ((ada (car posts)))
        (should (string-match-p (concat "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\nloop off"
                                        +test-crew-agents--here)
                                (plist-get ada :text)))
        (should (equal (plist-get ada :parse_mode) "HTML"))
        (should (plist-get ada :disable_notification))
        (should (equal (+test-crew-agents--buttons ada)
                       '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                         (("↺ Reset" . "card:reset:ada")))))
        (should (string-prefix-p (concat (plist-get (+test-crew-agents--kept "ada") :text) "\n\n<i>not updated since")
                                 (plist-get ada :text))))
      (should (string-prefix-p "🟣 <b>ken</b> · reviewer\n" (plist-get (cadr posts) :text))))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (+test-crew-agents--set "ada" :state 'working :since (float-time) :issue "proj-7")
    (+test-telegram-settle 0.5)
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (should (= (length (+test-crew-agents--posts)) 2))))

(ert-deftest telegram-crew-agents/off-or-not-linked-nothing ()
  "Off: no Agents topic. A crew not linked: nothing either."
  (+test-telegram-crew
    (let ((+my/telegram-crew-agents nil))
      (+test-telegram-crew-link)
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'state)
      (+test-telegram-settle 0.2)
      (should-not (+my/telegram-group-agents "/proj/"))
      (should-not (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                                           (+test-telegram-bot-calls-of "createForumTopic"))))))
  (+test-telegram-crew
    (let ((+my/telegram-crew-agents t))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-settle 0.2)
      (should-not (+test-telegram-bot-calls-of "createForumTopic"))
      (should-not (+test-telegram-bot-calls-of "sendMessage")))))

;; ====== ITS ICON ======

(defconst +test-crew-agents--icon "5309832892262654231"
  "The Agents topic's icon, 🤖: its custom emoji's id.")

(defun +test-crew-agents--made ()
  "The Agents topics made (createForumTopic): their params, oldest first."
  (seq-filter (lambda (params) (equal (plist-get params :name) "Agents"))
              (+test-telegram-bot-calls-of "createForumTopic")))

(defun +test-crew-agents--icons ()
  "The icons the Agents topic was given (editForumTopic on its thread):
their params, oldest first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-agents--group)
                                    (equal (plist-get params :message_thread_id) (+test-crew-agents--thread))))
              (+test-telegram-bot-calls-of "editForumTopic")))

(defun +test-crew-agents--made-before ()
  "The Agents topic kept as one made before it had an icon: its thread and
messages alone."
  (let ((kept (+my/telegram-group-agents "/proj/")))
    (+my/telegram-group-set-listing "/proj/" :agents
                                    (list :thread (plist-get kept :thread) :messages (plist-get kept :messages))))
  (should-not (plist-get (+my/telegram-group-agents "/proj/") :icon)))

(ert-deftest telegram-crew-agents/its-topic-made-with-its-icon ()
  "The Agents topic made with its icon, 🤖, kept with the link; not given
it again, away nor as the bot starts. The agents' own topics made with
their colours, no icon."
  (+test-crew-agents
    (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (+test-crew-agents--made))
                   (list +test-crew-agents--icon)))
    (should (equal (plist-get (+my/telegram-group-agents "/proj/") :icon) +test-crew-agents--icon))
    (let ((own (seq-remove (lambda (params) (member (plist-get params :name) '("Agents" "Monitors")))
                           (+test-telegram-bot-calls-of "createForumTopic"))))
      (should (equal (mapcar (lambda (params) (plist-get params :name)) own) '("ada · builder" "ken · reviewer")))
      (should (seq-every-p (lambda (params) (and (plist-get params :icon_color)
                                                 (not (plist-member params :icon_custom_emoji_id))))
                           own)))
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (run-hook-with-args '+my/telegram-bot-started-functions)
    (+test-telegram-settle 0.4)
    (should-not (+test-telegram-bot-calls-of "editForumTopic"))))

(ert-deftest telegram-crew-agents/a-topic-made-before-given-its-icon ()
  "An Agents topic made before it had an icon, loaded into a running Emacs
\(you at Emacs): given 🤖 alone (its name as it is), the same topic and
messages, none edited, kept. Loaded again, the bot started, away: not
given it again."
  (+test-crew-agents
    (let ((thread (+test-crew-agents--thread))
          (ids (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
      (+test-crew-agents--made-before)
      (+test-crew-agents--load)
      (+test-telegram-wait (lambda () (plist-get (+my/telegram-group-agents "/proj/") :icon)) "its icon kept")
      (should (equal (+test-crew-agents--icons)
                     (list (list :chat_id +test-crew-agents--group :message_thread_id thread
                                 :icon_custom_emoji_id +test-crew-agents--icon))))
      (should (equal (plist-get (+my/telegram-group-agents "/proj/") :icon) +test-crew-agents--icon))
      (+test-telegram-settle 0.4)
      (should-not (+test-telegram-bot-calls-of "editMessageText"))
      (+test-crew-agents--load)
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (+my/presence-set 'away)
      (+test-crew-agents--edited "ada" 1)
      (+test-crew-agents--edited "ken" 1)
      (should (= (length (+test-crew-agents--icons)) 1))
      (should (equal (+test-crew-agents--thread) thread))
      (should (equal (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken")) ids))
      (should (= (length (+test-crew-agents--made)) 1))
      (should (= (length (+test-crew-agents--posts)) 2)))))

(ert-deftest telegram-crew-agents/its-icon-refused-asked-again-as-the-bot-starts ()
  "A topic made before it had an icon, Telegram refusing it: asked once,
not with each message; unanswered (the network down), asked again with
the next one. The bot started: asked again, given, kept."
  (+test-crew-agents
    (+test-crew-agents--made-before)
    (push (cons "editForumTopic" '(:ok nil :error_code 400 :description "Bad Request: not enough rights to manage topics"))
          +test-telegram-bot-replies)
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (+test-crew-agents--set "ada" :state 'working)
    (+test-crew-agents--edited "ada" 2)
    (should (= (length (+test-crew-agents--icons)) 1))
    (should-not (plist-get (+my/telegram-group-agents "/proj/") :icon))
    (push '("editForumTopic" . network-error) +test-telegram-bot-replies)
    (run-hook-with-args '+my/telegram-bot-started-functions)
    (+test-telegram-wait (lambda () (>= (length (+test-crew-agents--icons)) 2)) "asked again as the bot starts")
    (+test-telegram-settle 0.2)
    (+test-crew-agents--set "ada" :state 'desk)
    (+test-telegram-wait (lambda () (plist-get (+my/telegram-group-agents "/proj/") :icon)) "given once answered")
    (+test-telegram-settle 0.2)
    (should (= (length (+test-crew-agents--icons)) 3))
    (should (equal (plist-get (+my/telegram-group-agents "/proj/") :icon) +test-crew-agents--icon))))

;; ====== WHILE YOU'RE AWAY ======

(ert-deftest telegram-crew-agents/away-a-change-edits-its-message ()
  "Away: each message brought up to date at once (no longer saying you're
at Emacs), its buttons with it. An agent's change (state, issue, loop)
edits its own message alone; a change showing nothing new, no edit."
  (+test-crew-agents
    (+my/presence-set 'away)
    (let ((ada (+test-crew-agents--edited "ada" 1)))
      (should (string-match-p "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\nloop off\\'" (plist-get ada :text)))
      (should (equal (+test-crew-agents--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                       (("↺ Reset" . "card:reset:ada"))))))
    (+test-crew-agents--edited "ken" 1)
    (+test-crew-agents--set "ada" :state 'working :since (- (float-time) 300)
                            :issue "proj-7" :issue-title "Fix the lexer" :where '("src/lexer.rs" . 120))
    (let ((ada (+test-crew-agents--edited "ada" 2)))
      (should (string-match-p "\\`🔵 <b>ada</b> · builder\n⚙️ working · 5m\n📋 proj-7 Fix the lexer\n📍 src/lexer.rs:120\nloop off\\'"
                              (plist-get ada :text)))
      (should (equal (+test-crew-agents--buttons ada)
                     '((("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))
                       (("↺ Reset" . "card:reset:ada") ("⏹ Stop" . "card:stop:ada"))))))
    (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'activity)
    (+test-telegram-settle 0.5)
    (should (= (length (+test-crew-agents--edits "ada")) 2))
    (+test-crew-agents--set "ada" :loop t)
    (let ((ada (+test-crew-agents--edited "ada" 3)))
      (should (string-suffix-p "\n🔁 loop on" (plist-get ada :text)))
      (should (equal (cadr (car (+test-crew-agents--buttons ada))) '("⏸ Loop off" . "card:loop-off:ada"))))
    (should (= (length (+test-crew-agents--edits "ken")) 1))
    (should (= (length (+test-crew-agents--posts)) 2))))

(ert-deftest telegram-crew-agents/batched ()
  "Away: several changes within an interval, one edit showing the latest.
The bot's queue longer than its backlog: no edit; short again, one, the
latest."
  (+test-crew-agents
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (+test-crew-agents--set "ada" :state 'working :where '("a.el" . 1))
    (+test-crew-agents--set "ada" :where '("b.el" . 2))
    (+test-crew-agents--set "ada" :where '("c.el" . 3))
    (+test-crew-agents--edited "ada" 2)
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-agents--edits "ada")) 2))
    (should (string-match-p "📍 c\\.el:3" (plist-get (car (last (+test-crew-agents--edits "ada"))) :text)))
    (let ((+my/telegram-crew-backlog 0))
      (setq +my/telegram-bot--queue (list (list "getMe" nil #'ignore)))
      (+test-crew-agents--set "ada" :where '("late.el" . 9))
      (+test-telegram-settle 0.8)
      (should (= (length (+test-crew-agents--edits "ada")) 2))
      (setq +my/telegram-bot--queue nil)
      (should (string-match-p "📍 late\\.el:9" (plist-get (+test-crew-agents--edited "ada" 3) :text))))))

(ert-deftest telegram-crew-agents/back-at-emacs-then-away-again ()
  "Back at Emacs: each message edited once, as it is then, ending with
\"not updated since HH:MM: you're at Emacs\"; changes after, no edit.
Away again: each brought up to date at once."
  (+test-crew-agents
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (+test-crew-agents--edited "ken" 1)
    (+test-crew-agents--set "ada" :state 'working)
    (+test-crew-agents--edited "ada" 2)
    (+my/presence-set 'here)
    (let ((ada (+test-crew-agents--edited "ada" 3))
          (ken (+test-crew-agents--edited "ken" 2)))
      (should (string-match-p (concat "\\`🔵 <b>ada</b> · builder\n⚙️ working · just now\nloop off" +test-crew-agents--here)
                              (plist-get ada :text)))
      (should (string-match-p +test-crew-agents--here (plist-get ken :text)))
      (should (+test-crew-agents--buttons ada)))
    (+test-crew-agents--set "ada" :state 'desk :issue "proj-9")
    (+test-crew-agents--set "ken" :loop t)
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-agents--edits "ada")) 3))
    (should (= (length (+test-crew-agents--edits "ken")) 2))
    (+my/presence-set 'away)
    (should (string-match-p "\\`🔵 <b>ada</b> · builder\n🪑 at the desk · just now\n📋 proj-9\nloop off\\'"
                            (plist-get (+test-crew-agents--edited "ada" 4) :text)))
    (should (string-suffix-p "\n🔁 loop on" (plist-get (+test-crew-agents--edited "ken" 3) :text)))
    (should (= (length (+test-crew-agents--posts)) 2))))

(ert-deftest telegram-crew-agents/quiet-kept-up-to-date ()
  "Quiet: kept up to date as while away (an edit never notifies); from
away to quiet, nothing to edit."
  (+test-crew-agents
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (+my/presence-set 'quiet :until (time-add nil 3600))
    (+test-telegram-settle 0.5)
    (should (= (length (+test-crew-agents--edits "ada")) 1))
    (+test-crew-agents--set "ada" :state 'working)
    (should (string-match-p "⚙️ working" (plist-get (+test-crew-agents--edited "ada" 2) :text)))))

;; ====== THE CREW CHANGING ======

(ert-deftest telegram-crew-agents/an-agent-joining-and-leaving ()
  "An agent joining: its message, at the end (at Emacs: saying so). One
leaving the crew: its message deleted, forgotten."
  (+test-crew-agents
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
      (setq +test-telegram-crew-agents (append +test-telegram-crew-agents (list eve)))
      (run-hook-with-args 'agent-workspace-change-functions eve 'created)
      (+test-crew-agents--posted "eve")
      (let ((post (car (last (+test-crew-agents--posts)))))
        (should (string-match-p (concat "\\`🟢 <b>eve</b> · tester\n🌅 waking up · just now\nloop off"
                                        +test-crew-agents--here)
                                (plist-get post :text)))
        (should (plist-get post :disable_notification))))
    (let ((ken (+test-telegram-crew-agent "ken"))
          (id (+test-crew-agents--id "ken")))
      (setq +test-telegram-crew-agents (remq ken +test-telegram-crew-agents))
      (run-hook-with-args 'agent-workspace-change-functions ken 'forgotten)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) id))
                                                (+test-telegram-bot-calls-of "deleteMessage")))
                           "ken's message deleted")
      (should-not (+test-crew-agents--kept "ken"))
      (should (= (length (+test-crew-agents--posts)) 3)))))

(ert-deftest telegram-crew-agents/renamed-edited-even-at-emacs ()
  "Renamed (at Emacs too): its message follows it, edited, its heading
and buttons its new name's; a new role: edited."
  (+test-crew-agents
    (let ((ada (+test-telegram-crew-agent "ada"))
          (id (+test-crew-agents--id "ada")))
      (plist-put ada :name "ava")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (should (equal (+test-crew-agents--id "ava") id))
      (should-not (+test-crew-agents--kept "ada"))
      (let ((edit (+test-crew-agents--edited "ava" 1)))
        (should (string-prefix-p "🔵 <b>ava</b> · builder\n" (plist-get edit :text)))
        (should (equal (caar (+test-crew-agents--buttons edit)) '("💤 Sleep" . "card:sleep:ava"))))
      (plist-put ada :role "lead")
      (run-hook-with-args 'agent-workspace-change-functions ada 'role)
      (should (string-prefix-p "🔵 <b>ava</b> · lead\n" (plist-get (+test-crew-agents--edited "ava" 2) :text))))))

(ert-deftest telegram-crew-agents/crew-closed-then-back ()
  "The crew closed: each message says so, its buttons gone; the topic
closed after them. Back: the topic reopened, the same messages brought up
to date, their buttons back."
  (+test-crew-agents
    (let ((agents +test-telegram-crew-agents)
          (thread (+test-crew-agents--thread)))
      (setq +test-telegram-crew-agents nil)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "closeForumTopic")))
                           "the Agents topic closed")
      (let ((ada (+test-crew-agents--edited "ada" 1)))
        (should (string-match-p "\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'" (plist-get ada :text)))
        (should-not (plist-get ada :reply_markup)))
      (+test-crew-agents--edited "ken" 1)
      ;; The topic closed after the messages' last edits.
      (let ((calls (reverse +test-telegram-bot-calls)))
        (should (< (cl-position "editMessageText" calls :from-end t :key #'car :test #'equal)
                   (seq-position calls (cons "closeForumTopic" (list :chat_id +test-crew-agents--group
                                                                     :message_thread_id thread))))))
      (should (plist-get (+my/telegram-group-agents "/proj/") :closed))
      (setq +test-telegram-crew-agents agents)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (let ((reopened (lambda () (seq-filter (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                             (+test-telegram-bot-calls-of "reopenForumTopic")))))
        (+test-telegram-wait reopened "reopened")
        (let ((ada (+test-crew-agents--edited "ada" 2)))
          (should (string-match-p +test-crew-agents--here (plist-get ada :text)))
          (should (+test-crew-agents--buttons ada)))
        (+test-crew-agents--edited "ken" 2)
        (should (= (length (+test-crew-agents--posts)) 2))
        (should-not (plist-get (+my/telegram-group-agents "/proj/") :closed))
        (should (= (length (funcall reopened)) 1))))))

(ert-deftest telegram-crew-agents/emacs-restarted-the-same-messages ()
  "Emacs started again (the links read from their file, nothing in
memory), the crew back: the same messages, edited, none posted; one
unchanged, not edited."
  (+test-crew-agents
    (+my/presence-set 'away)
    (+test-crew-agents--edited "ada" 1)
    (+test-crew-agents--edited "ken" 1)
    (let ((ids (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
      (+my/telegram-crew-listing-forget 'agents)
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (+test-crew-agents--set "ada" :state 'working)
      (+test-crew-agents--edited "ada" 2)
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (+test-telegram-settle 0.6)
      (should (equal (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken")) ids))
      (should (= (length (+test-crew-agents--edits "ken")) 1))
      (should (= (length (+test-crew-agents--edits "ada")) 2))
      (should (= (length (+test-crew-agents--posts)) 2)))))

;; ====== LOADED INTO A RUNNING EMACS ======

(defun +test-crew-agents--load ()
  "config/telegram/crew-agents.el loaded again, as scripts/config-reload.sh
does."
  (+test-load "config/telegram/crew-agents"))

(defun +test-crew-agents--topic-made-p ()
  "Non-nil once the Agents topic was asked for."
  (member "Agents" (mapcar (lambda (params) (plist-get params :name))
                           (+test-telegram-bot-calls-of "createForumTopic"))))

(defun +test-crew-agents--link-before ()
  "The stand-in crew linked before the Agents topic was there (its file not
loaded yet, as the topic off does): no topic, no message."
  (let ((+my/telegram-crew-agents nil))
    (+test-telegram-crew-link)
    (+test-telegram-settle 0.2))
  (should-not (+test-crew-agents--topic-made-p)))

(ert-deftest telegram-crew-agents/loaded-the-bot-started-a-message-per-agent ()
  "Loaded into an Emacs whose bot runs, its crew linked before: the Agents
topic made, a message per agent at once, in the crew's order, though no
agent changed."
  (+test-crew-agents--crew
    (+test-crew-agents--link-before)
    (+test-crew-agents--load)
    (+test-crew-agents--posted "ada" "ken")
    (should (+test-crew-agents--topic-made-p))
    (should (equal (mapcar (lambda (params) (plist-get params :message_id)) (+test-crew-agents--posts))
                   (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
    (should (string-match-p +test-crew-agents--here (plist-get (car (+test-crew-agents--posts)) :text)))))

(ert-deftest telegram-crew-agents/loaded-again-the-same-messages ()
  "Loaded again into an Emacs whose bot runs, its messages there: none
posted again; unchanged, not edited; changed (you away meanwhile, its
hook not run), the same ones edited."
  (+test-crew-agents
    (let ((ids (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
      (+test-crew-agents--load)
      (+test-telegram-settle 0.5)
      (should-not (+test-telegram-bot-calls-of "editMessageText"))
      (should (= (length (+test-crew-agents--posts)) 2))
      (let ((+my/presence-change-functions nil))
        (+my/presence-set 'away))
      (+test-crew-agents--load)
      (should-not (string-match-p +test-crew-agents--here (plist-get (+test-crew-agents--edited "ada" 1) :text)))
      (+test-crew-agents--edited "ken" 1)
      (+test-telegram-settle 0.5)
      (should (= (length (+test-crew-agents--edits "ada")) 1))
      (should (= (length (+test-crew-agents--edits "ken")) 1))
      (should (equal (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken")) ids))
      (should (= (length (+test-crew-agents--posts)) 2)))))

(ert-deftest telegram-crew-agents/loaded-the-bot-stopped-nothing-until-it-starts ()
  "Loaded while the bot doesn't run: no topic, no message; once it starts,
a message per agent."
  (+test-crew-agents--crew
    (+test-crew-agents--link-before)
    (+my/telegram-bot-stop)
    (+test-crew-agents--load)
    (+test-telegram-settle 0.3)
    (should-not (+test-crew-agents--topic-made-p))
    (+my/telegram-bot-start)
    (+test-crew-agents--posted "ada" "ken")
    (should (= (length (+test-crew-agents--posts)) 2))))

;; ====== GONE IN TELEGRAM ======

(ert-deftest telegram-crew-agents/a-message-deleted-in-telegram-posted-again ()
  "A message deleted in Telegram (its edit not found): posted again, kept."
  (+test-crew-agents
    (let ((id (+test-crew-agents--id "ada")))
      (push (cons +test-crew-agents--group id) +test-telegram-bot-deleted)
      (+my/presence-set 'away)
      (+test-telegram-wait (lambda () (= (length (+test-crew-agents--posts)) 3)) "posted again")
      (should-not (equal (+test-crew-agents--id "ada") id))
      (should (string-prefix-p "🔵 <b>ada</b> · builder\n🪑" (plist-get (car (last (+test-crew-agents--posts))) :text))))))

(ert-deftest telegram-crew-agents/the-topic-deleted-made-again ()
  "The Agents topic deleted in Telegram (a message to it refused): made
again with its icon, each agent's message posted there."
  (+test-crew-agents
    (let ((thread (+test-crew-agents--thread)))
      ;; Its messages gone with it, a message to it refused.
      (push (cons "sendMessage"
                  (lambda (params)
                    (if (equal (plist-get params :message_thread_id) thread)
                        (list :ok nil :error_code 400 :description "Bad Request: message thread not found")
                      (+test-telegram-bot--answer "sendMessage" params))))
            +test-telegram-bot-replies)
      (dolist (name '("ada" "ken"))
        (push (cons +test-crew-agents--group (+test-crew-agents--id name)) +test-telegram-bot-deleted))
      (+my/presence-set 'away)
      (+test-telegram-wait (lambda () (and (not (equal (+test-crew-agents--thread) thread))
                                           (+test-crew-agents--id "ada") (+test-crew-agents--id "ken")))
                           "a new topic, its messages")
      (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (+test-crew-agents--made))
                     (list +test-crew-agents--icon +test-crew-agents--icon)))
      (should (equal (plist-get (+my/telegram-group-agents "/proj/") :icon) +test-crew-agents--icon))
      (should (= (length (+test-crew-agents--posts)) 2)))))

(ert-deftest telegram-crew-agents/refused-said-once-not-asked-again ()
  "Telegram refusing to make the Agents topic: said once in Emacs, nothing
in General, not asked again with each change. An agent's topic made there
\(the bot may now): asked again, made, each agent's message posted."
  (+test-telegram-crew
    (let ((+my/presence-change-functions nil)
          (+my/telegram-crew-agents t)
          (+my/telegram-crew-agents-interval 0.1)
          (said nil)
          (agents-made (lambda () (seq-count (lambda (params) (equal (plist-get params :name) "Agents"))
                                             (+test-telegram-bot-calls-of "createForumTopic")))))
      (+my/presence-set 'away)
      (push (cons "createForumTopic"
                  (lambda (params)
                    (if (equal (plist-get params :name) "Agents")
                        (list :ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")
                      (+test-telegram-bot--answer "createForumTopic" params))))
            +test-telegram-bot-replies)
      (cl-letf (((symbol-function 'message) (lambda (format-string &rest args)
                                              (push (apply #'format format-string args) said))))
        (unwind-protect
            (progn
              (+test-telegram-crew-link)
              (+test-telegram-wait (lambda () (= (funcall agents-made) 1)) "asked once")
              (+test-telegram-settle 0.3)
              (+test-crew-agents--set "ada" :state 'working)
              (+test-telegram-settle 0.3)
              (+test-crew-agents--set "ada" :state 'desk)
              (+test-telegram-settle 0.3)
              (should (= (funcall agents-made) 1))
              (should (= (seq-count (lambda (text) (string-prefix-p "Telegram: no Agents topic" text)) said) 1))
              (should-not (+my/telegram-group-agents "/proj/"))
              (should (seq-every-p (lambda (params) (string-prefix-p "Linked to" (plist-get params :text)))
                                   (seq-remove (lambda (params) (plist-get params :message_thread_id))
                                               (+test-telegram-bot-sent-to +test-crew-agents--group))))
              (setq +test-telegram-bot-replies nil)
              (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
                (setq +test-telegram-crew-agents (append +test-telegram-crew-agents (list eve)))
                (run-hook-with-args 'agent-workspace-change-functions eve 'created))
              (+test-crew-agents--posted "ada" "ken" "eve")
              (should (= (funcall agents-made) 2))
              (should (= (length (+test-crew-agents--posts)) 3)))
          (+my/presence-set 'here))))))

(ert-deftest telegram-crew-agents/reopened-without-an-answer-the-same-topic ()
  "The crew back, its Agents topic's reopening unanswered (the network
down): the same topic and messages, none made again."
  (+test-crew-agents
    (let ((agents +test-telegram-crew-agents)
          (thread (+test-crew-agents--thread))
          (ids (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken"))))
      (setq +test-telegram-crew-agents nil)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (+test-crew-agents--edited "ken" 1)
      (setq +test-telegram-crew-agents agents)
      (push '("reopenForumTopic" . network-error) +test-telegram-bot-replies)
      (dolist (agent agents)
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (+test-crew-agents--edited "ada" 2)
      (+test-crew-agents--edited "ken" 2)
      (should (equal (+test-crew-agents--thread) thread))
      (should (equal (list (+test-crew-agents--id "ada") (+test-crew-agents--id "ken")) ids))
      (should (= (seq-count (lambda (params) (equal (plist-get params :name) "Agents"))
                            (+test-telegram-bot-calls-of "createForumTopic"))
                 1))
      (should (= (length (+test-crew-agents--posts)) 2)))))

;; ====== ITS BUTTONS, AND WRITING THERE ======

(defun +test-crew-agents--press (name action)
  "Press ACTION's button on agent NAME's message in the Agents topic: the
popup the press was answered with (nil: none)."
  (+test-telegram-bot-press (format "card:%s:%s" action name) (+test-crew-agents--id name) :chat +test-telegram-group)
  (let* ((id (format "cb%d" +test-telegram-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (+test-telegram-bot-calls-of "answerCallbackQuery")))))
    (+test-telegram-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun +test-crew-agents--in-topic (name)
  "The messages sent to agent NAME's topic: their params, oldest first."
  (+test-telegram-bot-sent-to +test-crew-agents--group (+test-telegram-crew-thread name)))

(defun +test-crew-agents--asked (name regexp)
  "Wait until a message matching REGEXP is sent to agent NAME's topic: its
params, and its buttons' row as (LABEL . DATA)."
  (let ((find (lambda () (seq-find (lambda (params) (string-match-p regexp (plist-get params :text)))
                                   (+test-crew-agents--in-topic name)))))
    (+test-telegram-wait find (format "asked in %s's topic" name))
    (let ((params (funcall find)))
      (list params (car (+test-crew-agents--buttons params))))))

(ert-deftest telegram-crew-agents/its-buttons-as-a-card-s-in-a-popup ()
  "A button on an agent's message does what a card's does, the room told;
what it did shows in the press's popup, nothing posted in the Agents
topic nor the agent's. /status in its topic: its card, as before."
  (+test-crew-agents
    (let ((ada (length (+test-crew-agents--in-topic "ada")))
          (ken (length (+test-crew-agents--in-topic "ken"))))
      (should (equal (+test-crew-agents--press "ken" "sleep") "ken is asleep now."))
      (should (member '(sleep "ken") +test-telegram-crew-done))
      (should (member '(room :kind you :to "ken" :text "put to sleep  (from Telegram)") +test-telegram-crew-done))
      (should (equal (+test-crew-agents--press "ken" "wake") "ken is waking up."))
      (should (equal (+test-crew-agents--press "ada" "loop-on")
                     "ada loops now: once free, it takes the next ready issue of its role."))
      (should (equal (+test-crew-agents--press "ada" "stop") "ada isn't working: nothing to stop."))
      (+test-crew-agents--set "ada" :state 'working)
      (should (equal (+test-crew-agents--press "ada" "stop") "Stopped ada's turn: its context is kept."))
      (should (member '(interrupt "ada") +test-telegram-crew-done))
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-agents--posts)) 2))
      (should (= (length (+test-crew-agents--in-topic "ada")) ada))
      (should (= (length (+test-crew-agents--in-topic "ken")) ken)))
    (+test-telegram-bot-message "/status" :chat +test-telegram-group :thread (+test-telegram-crew-thread "ada"))
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-match-p "\n\n<i>updated [0-9:]+</i>\\'" (plist-get params :text)))
                                              (+test-crew-agents--in-topic "ada")))
                         "ada's card in its topic")))

(ert-deftest telegram-crew-agents/its-question-asked-in-the-agent-s-topic ()
  "Reset on ada working, Sleep on ken asking you: asked first in the
agent's own topic with its buttons, the popup saying so, nothing done
yet nor posted in the Agents topic; Reset there: started again, said
under it; Cancel: nothing."
  (+test-crew-agents
    (+test-crew-agents--set "ada" :state 'working)
    (should (equal (+test-crew-agents--press "ada" "reset") "Asked in ada's topic."))
    (should-not (member '(restart "ada") +test-telegram-crew-done))
    (pcase-let ((`(,question ,buttons) (+test-crew-agents--asked "ada" "\\`ada is working: reset it anyway\\? ")))
      (should (equal (mapcar #'car buttons) '("Reset" "Cancel")))
      (+test-telegram-bot-press (cdar buttons) (plist-get question :message_id) :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (member '(restart "ada") +test-telegram-crew-done)) "reset")
      (+test-telegram-wait (lambda () (seq-some (lambda (params)
                                                  (and (equal (plist-get params :message_id) (plist-get question :message_id))
                                                       (string-suffix-p "✓ ada started again, fresh (its turn cut)"
                                                                        (plist-get params :text))))
                                                (+test-telegram-bot-calls-of "editMessageText")))
                           "said under it"))
    (+test-crew-agents--set "ken" :state 'hand)
    (should (equal (+test-crew-agents--press "ken" "sleep") "Asked in ken's topic."))
    (pcase-let ((`(,question ,buttons) (+test-crew-agents--asked "ken" "\\`ken is asking you something: put it to sleep anyway\\? ")))
      (should (equal (mapcar #'car buttons) '("Sleep" "Cancel")))
      (+test-telegram-bot-press (cdadr buttons) (plist-get question :message_id) :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (seq-some (lambda (params)
                                                  (and (equal (plist-get params :message_id) (plist-get question :message_id))
                                                       (string-suffix-p "✓ Not put to sleep" (plist-get params :text))))
                                                (+test-telegram-bot-calls-of "editMessageText")))
                           "cancelled"))
    (should-not (member '(sleep "ken") +test-telegram-crew-done))
    (should (= (length (+test-crew-agents--posts)) 2))))

(ert-deftest telegram-crew-agents/its-buttons-errors-in-a-popup ()
  "A button on an agent's message for an agent gone, its crew closed, or in
a group no longer linked: said in the popup, nothing done nor posted."
  (+test-crew-agents
    (let ((ken (+test-crew-agents--id "ken"))
          (sent (length (+test-telegram-bot-sent-to +test-crew-agents--group))))
      (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ada")))
      (should (equal (+test-crew-agents--press "ken" "reset") "ken is no longer in crew · proj."))
      (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
        (should (equal (+test-crew-agents--press "ada" "wake")
                       "crew · proj isn't open in Emacs: open it (SPC o w in its project) first.")))
      (let ((thread (+test-crew-agents--thread)))
        (+my/telegram-groups--unlink "/proj/")
        (+test-telegram-bot-press "card:sleep:ken" ken :chat +test-telegram-group :thread thread))
      (+test-telegram-wait (lambda () (member "This group isn't linked to a crew any more."
                                              (mapcar (lambda (params) (plist-get params :text))
                                                      (+test-telegram-bot-calls-of "answerCallbackQuery"))))
                           "the unlinked group's popup")
      (+test-telegram-settle 0.2)
      (should (= (length (+test-telegram-bot-sent-to +test-crew-agents--group)) sent)))
    (should-not (seq-some (lambda (done) (memq (car done) '(sleep wake restart))) +test-telegram-crew-done))))

(ert-deftest telegram-crew-agents/written-there-to-an-agent ()
  "In the Agents topic: a reply to an agent's message, to that agent; #name
to that agent; anything else, how."
  (+test-crew-agents
    (+test-telegram-bot-message "fix the lexer" :chat +test-telegram-group :thread (+test-crew-agents--thread)
                                :reply-to (+test-crew-agents--id "ken"))
    (+test-telegram-bot-handled)
    (+test-telegram-bot-message "#ada build it" :chat +test-telegram-group :thread (+test-crew-agents--thread))
    (+test-telegram-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (reverse (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done)))
                   '(("ken" "[Telegram] fix the lexer") ("ada" "[Telegram] build it"))))
    (+test-telegram-bot-message "hello?" :chat +test-telegram-group :thread (+test-crew-agents--thread))
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "To reach an agent" (plist-get params :text)))
                                              (+test-crew-agents--posts)))
                         "how, said")
    (should (= (seq-count (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done) 2))))

;; ====== AN AGENT WITHOUT A THREAD ======

(defmacro +test-crew-agents--threadless (names &rest body)
  "BODY with the stand-in crew's sessions (`+test-telegram-crew-sessions':
`ada-session', `ken-session', you away), the Agents topic on, each
agent's message posted there; the agents of NAMES without a thread of
their own."
  (declare (indent 1))
  `(+test-telegram-crew-sessions
     (cl-letf (((symbol-function '+my/telegram-crew-thread-open-p)
                (lambda (agent) (not (member (plist-get agent :name) ,names)))))
       (let ((+my/telegram-crew-agents t))
         (+my/telegram-crew-listing-catch-up 'agents)
         (+test-crew-agents--posted "ada" "ken")
         ,@body))))

(defun +test-crew-agents--turn (session text &optional stop)
  "A turn of SESSION's, not from Telegram: TEXT said, then its end (STOP
its stop reason, default end_turn)."
  (+test-telegram-session-fire session 'input-submitted :prompt "next issue")
  (+test-telegram-session-fire session 'agent-message-chunk :text-chunk text)
  (+test-telegram-session-fire session 'turn-complete :stop-reason (or stop "end_turn")))

(defun +test-crew-agents--said (thread)
  "What the bot said in THREAD of the crew's group, oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to +test-crew-agents--group thread)))

(defun +test-crew-agents--shows (name regexp)
  "Wait until agent NAME's message was last edited to match REGEXP."
  (+test-telegram-wait (lambda () (when-let* ((last (car (last (+test-crew-agents--edits name)))))
                                    (string-match-p regexp (plist-get last :text))))
                       (format "%s's message showing %s" name regexp)))

(ert-deftest telegram-crew-agents/without-a-thread-its-answer-on-its-message ()
  "Away, ada without a thread: a turn's answer on its message, in short,
at its end, at once; nothing in its topic (no live message, no answer).
ken, with one: in its topic, its message without an answer. Cancelled:
said under it. Its thread made (💬 Chat): the answer there in full,
after its first line; its message without it."
  (+test-crew-agents--threadless '("ada")
    (let* ((ada (+test-telegram-crew-agent "ada"))
           (thread (+test-telegram-crew-thread "ada"))
           (before (+test-crew-agents--said thread)))
      (+test-crew-agents--turn ada-session "Fixed the parser test: the lexer dropped its last token.\n\nWhat changed:\n- lexer.rs")
      (+test-crew-agents--shows "ada" "\nloop off\n\n💬 Fixed the parser test: the lexer dropped its last token\\.\\'")
      (+test-crew-agents--turn ken-session "Reviewed it.")
      (+test-telegram-wait (lambda () (member "Reviewed it." (+test-crew-agents--said (+test-telegram-crew-thread "ken"))))
                           "ken's answer in its topic")
      (+test-telegram-settle 0.2)
      (should (equal (+test-crew-agents--said thread) before))
      (should-not (seq-some (lambda (params) (string-search "💬" (plist-get params :text))) (+test-crew-agents--edits "ken")))
      (+test-crew-agents--turn ada-session "Half the suite ran.\n\n200 passed so far." "cancelled")
      (+test-crew-agents--shows "ada" "\n\n💬 Half the suite ran\\.\n\nCancelled\\.\\'")
      (should (equal (+test-crew-agents--said thread) before))
      ;; 💬 Chat: its thread made.
      (+my/telegram-crew-topics--put "/proj/" "ada" nil)
      (+my/telegram-crew-topic ada #'ignore)
      (+test-telegram-wait (lambda () (let ((new (+test-telegram-crew-thread "ada")))
                                        (and new (member "Half the suite ran.\n\n200 passed so far.\n\nCancelled."
                                                         (+test-crew-agents--said new)))))
                           "the answer in full in its new thread")
      (should (equal (+test-crew-agents--said (+test-telegram-crew-thread "ada"))
                     '("Write here to talk to ada (builder)." "Half the suite ran.\n\n200 passed so far.\n\nCancelled.")))
      (+test-crew-agents--shows "ada" "\nloop off\\'"))))

(ert-deftest telegram-crew-agents/without-a-thread-whatever-your-presence ()
  "ada without a thread, you at Emacs: a turn's answer kept, its message
not edited; away, it shows. A turn you started from Telegram: answers
where you wrote, its message as it was. Its thread reopened: the answer
kept posted there in full, once."
  (+test-crew-agents--threadless '("ada")
    (let ((ada (+test-telegram-crew-agent "ada"))
          (thread (+test-telegram-crew-thread "ada")))
      (+my/presence-set 'here)
      (+my/telegram-crew-listing-catch-up 'agents)
      (+test-crew-agents--shows "ada" "\nloop off\n\n<i>not updated since [0-9:]+: you're at Emacs</i>\\'")
      (let ((edits (length (+test-crew-agents--edits "ada"))))
        (+test-crew-agents--turn ada-session "Merged it.\n\nThe suite passed.")
        (+test-telegram-settle 0.2)
        (should (= (length (+test-crew-agents--edits "ada")) edits)))
      (+my/presence-set 'away)
      (+my/telegram-crew-listing-catch-up 'agents)
      (+test-crew-agents--shows "ada" "\n\n💬 Merged it\\.\\'")
      ;; Yours from Telegram: where you wrote (General, labelled: its
      ;; thread isn't open).
      (+test-telegram-bot-message "#ada how far?" :chat +test-telegram-group)
      (+test-telegram-bot-handled)
      (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
      (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                                     (string-search "ada (builder)" (plist-get params :text))
                                                                     (string-search "Halfway." (plist-get params :text))))
                                                (+test-telegram-bot-sent-to +test-crew-agents--group)))
                           "its answer in General")
      (should-not (member "Halfway." (+test-crew-agents--said thread)))
      (+test-telegram-settle 0.2)
      (should (string-suffix-p "\n\n💬 Merged it." (plist-get (car (last (+test-crew-agents--edits "ada"))) :text)))
      ;; 💬 Chat: its thread reopened.
      (+my/telegram-crew-topics--close "/proj/" "ada")
      (+my/telegram-crew-topic ada #'ignore)
      (+test-telegram-wait (lambda () (member "Merged it.\n\nThe suite passed." (+test-crew-agents--said thread)))
                           "the answer in full in its thread")
      (+test-crew-agents--shows "ada" "\nloop off\\'")
      (+my/telegram-crew-topic ada #'ignore)
      (+my/telegram-crew-topics--close "/proj/" "ada")
      (+my/telegram-crew-topic ada #'ignore)
      (+test-telegram-settle 0.2)
      (should (= (seq-count (lambda (text) (equal text "Merged it.\n\nThe suite passed.")) (+test-crew-agents--said thread))
                 1)))))
