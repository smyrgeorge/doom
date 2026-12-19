;;; tests/unit/test-telegram-crew-threads.el -*- lexical-binding: t; -*-
;; config/telegram/crew-threads.el and crew-topics.el's modes, on the
;; stand-in Telegram and crew (tests/helper-telegram.el), its crew.json's
;; setting stood in for (agent-workspace-crew-setting), ken its lead. Per
;; agent (no setting): a topic each, no Chat on a card, /chat and /close
;; saying it has its own. On demand: linked, a topic for its lead alone, the
;; others' cards with 💬 Chat; pressed, its thread made (named and coloured,
;; what it's for with Close chat, marked), its card linking it, what you
;; write there to it, asked again the same; Close chat on its card or in
;; it, or /close there: deleted, forgotten, its card's Chat back, a hand
;; waiting there asked again in Requests, cmd/telegram's question in
;; General, labelled. Meanwhile a turn you start in General answers there,
;; its live message too, no topic made. The mode switched (crew.json, gR):
;; on demand, the topics not a lead's deleted but where something waits
;; (then threads), said; per agent again, made, the marks gone. On demand,
;; its crew closed and back: a thread reopened, a topic of before deleted.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-threads--group (plist-get +test-telegram-group :id))

(defvar +test-threads--mode nil
  "The stand-in crew.json's \"telegram\": {\"threads\": ...} (a string), or
nil: it doesn't say.")

(defvar +test-threads--leads '("ken") "The stand-in crew's leads, by name.")

(defmacro +test-threads--stubs (&rest body)
  "BODY with the crew's setting read from `+test-threads--mode' and its
leads `+test-threads--leads' (agent-workspace stood in for)."
  (declare (indent 0))
  `(let ((+test-threads--mode nil))
     (cl-letf (((symbol-function 'agent-workspace-crew-setting)
                (lambda (project package key &optional default)
                  (if (and (equal project "/proj/") (eq package 'telegram) (eq key 'threads) +test-threads--mode)
                      +test-threads--mode
                    default)))
               ((symbol-function 'agent-workspace-role)
                (lambda (agent) (and (member (plist-get agent :name) +test-threads--leads) (list :leads t)))))
       ,@body)))

(defmacro +test-threads--crew (&rest body)
  "BODY on the stand-in crew (`+test-threads--stubs'), the Agents and
Requests topics on, you away, the bot's rate no limit; its group not
linked yet (`+test-threads--link')."
  (declare (indent 0))
  `(+test-threads--stubs
     (+test-telegram-crew
       (let ((+my/presence-change-functions nil)
             (+my/telegram-crew-agents t)
             (+my/telegram-crew-requests t)
             (+my/telegram-crew-agents-interval 0.1)
             (+my/telegram-bot-rate 1000))
         (+my/presence-set 'away)
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (clrhash +my/telegram--hands))))))

(defun +test-threads--switch (mode)
  "The crew's setting now MODE (a string, or nil), told as gR tells it."
  (setq +test-threads--mode mode)
  (run-hook-with-args 'agent-workspace-crew-setting-functions "/proj/" 'telegram 'threads))

(defun +test-threads--card (name)
  "Agent NAME's message in the Agents topic, as kept: (:id :text :buttons)."
  (+my/telegram-crew-listing-message 'agents "/proj/" name))

(defun +test-threads--rows (markup)
  "MARKUP's buttons: rows of (LABEL . DATA)."
  (mapcar (lambda (row) (mapcar (lambda (b) (cons (plist-get b :text) (plist-get b :callback_data))) row))
          (plist-get markup :inline_keyboard)))

(defun +test-threads--card-rows (name)
  "Agent NAME's card's buttons in the Agents topic, as kept."
  (+test-threads--rows (plist-get (+test-threads--card name) :buttons)))

(defun +test-threads--card-shows (name row)
  "Wait until agent NAME's card's first row of buttons is ROW."
  (+test-telegram-wait (lambda () (equal (car (+test-threads--card-rows name)) row))
                       (format "%s's card's %S" name row)))

(defun +test-threads--link ()
  "The stand-in crew linked: each agent's message in the Agents topic."
  (+my/telegram-groups--link "/proj/" +test-telegram-group nil)
  (dolist (agent +test-telegram-crew-agents)
    (+test-telegram-wait (lambda () (plist-get (+test-threads--card (plist-get agent :name)) :id))
                         (format "%s's card" (plist-get agent :name)))))

(defun +test-threads--made ()
  "The agents' topics made (createForumTopic): (NAME ICON-COLOR) each."
  (mapcar (lambda (params) (list (plist-get params :name) (plist-get params :icon_color)))
          (seq-filter (lambda (params) (string-search " · " (plist-get params :name)))
                      (+test-telegram-bot-calls-of "createForumTopic"))))

(defun +test-threads--calls (method thread)
  "The calls of METHOD (closeForumTopic...) on topic THREAD: how many."
  (seq-count (lambda (params) (equal (plist-get params :message_thread_id) thread))
             (+test-telegram-bot-calls-of method)))

(defun +test-threads--deleted ()
  "The topics deleted (deleteForumTopic): their threads."
  (mapcar (lambda (params) (plist-get params :message_thread_id)) (+test-telegram-bot-calls-of "deleteForumTopic")))

(defun +test-threads--said (regexp &optional thread)
  "Wait until the bot says something matching REGEXP in the crew's group
\(in topic THREAD; nil: anywhere): its params."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-match-p regexp (or (plist-get params :text) "")))
                                            (+test-telegram-bot-sent-to +test-threads--group thread)))
                       regexp))

(defun +test-threads--press (data message-id)
  "Press DATA on the bot's message MESSAGE-ID in the crew's group: the
popup the press was answered with (nil: none)."
  (+test-telegram-bot-press data message-id :chat +test-telegram-group)
  (let* ((id (format "cb%d" +test-telegram-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (+test-telegram-bot-calls-of "answerCallbackQuery")))))
    (+test-telegram-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun +test-threads--write (text &optional thread)
  "TEXT from you in the crew's group (topic THREAD), handled."
  (+test-telegram-bot-message text :chat +test-telegram-group :thread thread)
  (+test-telegram-bot-handled))

;; ====== PER AGENT ======

(ert-deftest telegram-crew-threads/per-agent-as-today ()
  "No setting: per agent, a topic each as it's linked, its thread always
open; no Chat on a card; Chat pressed or /close: it has a topic of its
own, nothing deleted."
  (+test-threads--crew
    (+test-threads--link)
    (+test-telegram-wait (lambda () (and (+test-telegram-crew-thread "ada") (+test-telegram-crew-thread "ken")))
                         "both topics")
    (should (eq (+my/telegram-crew-threads-of "/proj/") 'per-agent))
    (should (equal (+test-threads--made) '(("ada · builder" 7322096) ("ken · reviewer" 13338331))))
    (should (+my/telegram-crew-thread-open-p (+test-telegram-crew-agent "ada")))
    (should-not (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
    (should (equal (car (+test-threads--card-rows "ada")) '(("💤 Sleep" . "card:sleep:ada") ("🔁 Loop on" . "card:loop-on:ada"))))
    (should (string-match-p "\\`ada has a topic of its own: ada · builder"
                            (+test-threads--press "card:chat:ada" (plist-get (+test-threads--card "ada") :id))))
    (+test-threads--write "/close" (+test-telegram-crew-thread "ada"))
    (+test-threads--said "ada has a topic of its own: it stays\\." (+test-telegram-crew-thread "ada"))
    (should-not (+test-threads--deleted))))

;; ====== ON DEMAND ======

(ert-deftest telegram-crew-threads/on-demand-a-thread-opened-with-chat ()
  "On demand: linked, a topic for its lead alone, the others' cards with
💬 Chat. Pressed: its thread made, its name and colour, what it's for
with Close chat, marked; its card links it, Close chat its button; what
you write there goes to it; /chat again, the same one. Close chat on its
card: deleted, forgotten, said in the popup, Chat back."
  (+test-threads--crew
    (setq +test-threads--mode "on-demand")
    (+test-threads--link)
    (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ken")) "ken's topic")
    (+test-telegram-settle 0.1)
    (should (equal (+test-threads--made) '(("ken · reviewer" 13338331))))
    (let ((ada (+test-telegram-crew-agent "ada")))
      (should-not (+my/telegram-crew-thread-open-p ada))
      (should (+my/telegram-crew-thread-open-p (+test-telegram-crew-agent "ken")))
      (+test-threads--card-shows "ada" '(("💬 Chat" . "card:chat:ada")))
      (should-not (assoc "💬 Chat" (car (+test-threads--card-rows "ken"))))
      (should (equal (+test-threads--press "card:chat:ada" (plist-get (+test-threads--card "ada") :id))
                     "Opening ada's chat: its topic, ada · builder."))
      (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ada")) "ada's thread")
      (let* ((thread (+test-telegram-crew-thread "ada"))
             (intro (+test-threads--said "\\`Write here to talk to ada (builder)\\. Close the chat" thread)))
        (should (equal (car (last (+test-threads--made))) '("ada · builder" 7322096)))
        (should (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
        (should (equal (+test-threads--rows (plist-get intro :reply_markup)) '((("✕ Close chat" . "card:close:ada")))))
        (should (= (length (+test-telegram-bot-sent-to +test-threads--group thread)) 1))
        (should (+my/telegram-crew-thread-open-p ada))
        (+test-threads--card-shows "ada" '(("✕ Close chat" . "card:close:ada")))
        (should (string-search (format "💬 <a href=\"https://t.me/c/1500/%d\">its chat</a> is open" thread)
                               (plist-get (+test-threads--card "ada") :text)))
        ;; Written there: to ada.
        (+test-threads--write "how far?" thread)
        (should (seq-find (lambda (done) (equal (seq-take done 3) '(send "ada" "[Telegram] how far?")))
                          +test-telegram-crew-done))
        ;; /chat again: the same one.
        (+test-threads--write "/chat ada")
        (+test-threads--said "\\`ada's chat is open: its topic, ada · builder\\.")
        (should (= (length (+test-threads--made)) 2))
        ;; Close chat on its card.
        (should (equal (+test-threads--press "card:close:ada" (plist-get (+test-threads--card "ada") :id))
                       "Closed ada's chat: it's back on its card in Agents."))
        (+test-telegram-wait (lambda () (member thread (+test-threads--deleted))) "its topic deleted")
        (should-not (assoc "ada" (+my/telegram-group-topics "/proj/")))
        (should-not (+my/telegram-crew-thread-open-p ada))
        (+test-threads--card-shows "ada" '(("💬 Chat" . "card:chat:ada")))
        (should-not (string-search "its chat" (plist-get (+test-threads--card "ada") :text)))
        ;; Its lead's: its own.
        (+test-threads--write "/chat ken")
        (+test-threads--said "\\`ken has a topic of its own: ken · reviewer\\.")
        (+test-threads--write "/chat")
        (+test-threads--said "\\`Say which: .* (/chat ada)\\.")))))

(ert-deftest telegram-crew-threads/closed-what-waits-asked-again ()
  "On demand, ada's thread open: its hand comes there. /close there: its
topic deleted, nothing said in it; its hand asked again in Requests (a
press there answers it), cmd/telegram's question waiting there again in
General, labelled (its buttons still answering it)."
  (+test-threads--crew
    (setq +test-threads--mode "on-demand")
    (+test-threads--link)
    (+test-threads--write "/chat ada")
    (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ada")) "ada's thread")
    (let ((thread (+test-telegram-crew-thread "ada"))
          pressed)
      (+test-threads--said "\\`Write here" thread)
      (+test-telegram-crew-raise "ada" "k1" "wants to run npm install")
      (+test-threads--said "wants to run npm install" thread)
      (+my/telegram-bot-send "Which branch?" :chat +test-threads--group :thread thread
                             :buttons '((("main" . main))) :callback (lambda (value _about) (setq pressed value)))
      (+test-threads--said "\\`Which branch\\?" thread)
      (+test-threads--write "/close" thread)
      (+test-telegram-wait (lambda () (member thread (+test-threads--deleted))) "its topic deleted")
      (let* ((requests (plist-get (+my/telegram-crew-listing-kept 'requests "/proj/") :thread))
             (request (+test-threads--said "✋ wants to run npm install" requests))
             (general (+test-telegram-wait
                       (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                                  (string-search "Which branch?" (plist-get params :text))))
                                            (+test-telegram-bot-sent-to +test-threads--group)))
                       "the question in General")))
        (should (string-search "ada (builder)" (plist-get general :text)))
        (should-not (seq-find (lambda (params) (string-search "Closed" (plist-get params :text)))
                              (+test-telegram-bot-sent-to +test-threads--group)))
        (+test-telegram-bot-press (cdar (car (+test-threads--rows (plist-get request :reply_markup))))
                                  (plist-get request :message_id) :chat +test-telegram-group)
        (+test-telegram-wait (lambda () (member '(answer "ada" "Allow") +test-telegram-crew-done)) "its hand answered")
        (+test-telegram-bot-press (cdar (car (+test-threads--rows (plist-get general :reply_markup))))
                                  (plist-get general :message_id) :chat +test-telegram-group)
        (+test-telegram-wait (lambda () (eq pressed 'main)) "its question answered")))))

(ert-deftest telegram-crew-threads/without-its-thread-where-you-wrote ()
  "On demand, ada without a thread: a turn you start in General (#ada)
answers there, labelled, its live message there too; no topic made. Its
Sleep asked first from its card: in General, the popup saying so."
  (+test-threads--stubs
    (+test-telegram-crew-sessions
     (let ((+my/telegram-crew-live t)
           (+my/telegram-bot-rate 1000))
      (+test-threads--switch "on-demand")
      (+test-telegram-wait (lambda () (not (+test-telegram-crew-thread "ada"))) "ada's topic deleted")
      (let ((made (length (+test-threads--made))))
        (+test-threads--write "#ada how far?")
        (+test-telegram-wait
         (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id)) (plist-get params :disable_notification)
                                                    (string-search "<b>ada (builder)</b>" (plist-get params :text))))
                              (+test-telegram-bot-sent-to +test-threads--group)))
         "its live message in General")
        (+test-telegram-session-fire ada-session 'agent-message-chunk :text-chunk "Halfway.")
        (+test-telegram-session-fire ada-session 'turn-complete :stop-reason "end_turn")
        (+test-telegram-wait
         (lambda () (seq-find (lambda (params) (and (not (plist-get params :message_thread_id))
                                                    (string-search "ada (builder)" (plist-get params :text))
                                                    (string-search "Halfway." (plist-get params :text))))
                              (+test-telegram-bot-sent-to +test-threads--group)))
         "its answer in General")
        (plist-put (+test-telegram-crew-agent "ada") :state 'working)
        (let ((+my/telegram-crew-agents t))
          (+my/telegram-crew-listing-catch-up 'agents)
          (+test-telegram-wait (lambda () (plist-get (+test-threads--card "ada") :id)) "ada's card")
          (should (equal (+test-threads--press "card:sleep:ada" (plist-get (+test-threads--card "ada") :id))
                         "Asked in General."))
          (+test-threads--said "\\`ada is working: put it to sleep anyway\\?"))
        (should (= (length (+test-threads--made)) made))
        (should-not (+test-telegram-crew-thread "ada")))))))

(ert-deftest telegram-crew-threads/a-lead-no-longer ()
  "On demand, its lead no longer one: its topic stays, its thread now
\(marked, Close chat on its card); a lead now: its own topic made."
  (+test-threads--crew
    (let ((+test-threads--leads '("ken")))
      (setq +test-threads--mode "on-demand")
      (+test-threads--link)
      (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ken")) "ken's topic")
      (let ((ken (+test-telegram-crew-agent "ken"))
            (ada (+test-telegram-crew-agent "ada"))
            (thread (+test-telegram-crew-thread "ken")))
        (setq +test-threads--leads '("ada"))
        (plist-put ken :role "tester")
        (run-hook-with-args 'agent-workspace-change-functions ken 'role)
        (should (equal (+test-telegram-crew-thread "ken") thread))
        (should (plist-get (cdr (assoc "ken" (+my/telegram-group-topics "/proj/"))) :chat))
        (should (+my/telegram-crew-thread-open-p ken))
        (plist-put ada :role "lead")
        (run-hook-with-args 'agent-workspace-change-functions ada 'role)
        (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ada")) "ada's own topic")
        (should-not (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
        (+test-threads--said "\\`Write here to talk to ada (lead)\\.\\'" (+test-telegram-crew-thread "ada"))
        (+test-threads--card-shows "ken" '(("✕ Close chat" . "card:close:ken")))))))

;; ====== THE MODE CHANGING ======

(ert-deftest telegram-crew-threads/switching-modes ()
  "Per agent, then on demand (crew.json changed): each topic not a lead's
deleted, but one where something waits for you, then its thread (marked),
and an agent's gone from the crew (closed); said in General, the cards'
Chat with it. Per agent again: each made, the marks gone, said. Its crew
closing then opening (its settings read before its agents): no agent's
topic taken for one gone."
  (+test-threads--crew
    (setq +test-telegram-crew-agents
          (append +test-telegram-crew-agents
                  (list (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'desk))))
    (+test-threads--link)
    (+test-telegram-wait (lambda () (= (length (+my/telegram-group-topics "/proj/")) 3)) "the three topics")
    (let ((eve (+test-telegram-crew-thread "eve")))
      ;; bob, gone from the crew before: its topic closed as it left.
      (+my/telegram-crew-topics--put "/proj/" "bob" (list :thread 9999 :closed t))
      (+test-telegram-crew-raise "ada" "k1" "wants to run npm install")
      (+test-threads--said "wants to run npm install" (+test-telegram-crew-thread "ada"))
      (+test-threads--switch "on-demand")
      (+test-telegram-wait (lambda () (member eve (+test-threads--deleted))) "eve's topic deleted")
      (+test-threads--said "\\`Your agents' chats are on demand now")
      (should (equal (sort (+test-threads--deleted) #'<) (sort (list eve 9999) #'<)))
      (should-not (assoc "bob" (+my/telegram-group-topics "/proj/")))
      (should-not (+test-telegram-crew-thread "eve"))
      (should (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
      (should (+test-telegram-crew-thread "ken"))
      (should-not (plist-get (cdr (assoc "ken" (+my/telegram-group-topics "/proj/"))) :chat))
      (+test-threads--card-shows "eve" '(("💬 Chat" . "card:chat:eve")))
      (+test-threads--card-shows "ada" '(("✕ Close chat" . "card:close:ada")))
      ;; Per agent again.
      (+test-threads--switch "per-agent")
      (+test-telegram-wait (lambda () (+test-telegram-crew-thread "eve")) "eve's topic made again")
      (+test-threads--said "\\`Every agent has its own topic again\\.")
      ;; Said again, the same mode: nothing said.
      (+test-threads--switch "per-agent")
      (+test-telegram-settle 0.1)
      (should (= (seq-count (lambda (params) (string-search "own topic again" (plist-get params :text)))
                            (+test-telegram-bot-sent-to +test-threads--group))
                 1))
      (should-not (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
      (+test-threads--card-shows "eve" '(("💤 Sleep" . "card:sleep:eve") ("🔁 Loop on" . "card:loop-on:eve")))
      (should (= (length (+test-threads--made)) 4))
      ;; Closing, then opening: ada first, the others still to come.
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (let ((deleted (length (+test-threads--deleted)))
            (+test-telegram-crew-agents (list (+test-telegram-crew-agent "ada"))))
        (+test-threads--switch "on-demand")
        (+test-telegram-settle 0.2)
        (should (= (length (+test-threads--deleted)) deleted))
        (should (+test-telegram-crew-thread "ken"))
        (should (+test-telegram-crew-thread "eve"))))))

(ert-deftest telegram-crew-threads/its-crew-closed-and-back ()
  "On demand, its crew closed: its threads closed; back, a thread reopened
\(still one), a topic of before (made per agent) deleted, its lead's
reopened."
  (+test-threads--crew
    (+test-threads--link)
    (+test-telegram-wait (lambda () (= (length (+my/telegram-group-topics "/proj/")) 2)) "both topics")
    (let ((ada (+test-telegram-crew-agent "ada"))
          (ken (+test-telegram-crew-agent "ken"))
          (before (+test-telegram-crew-thread "ada"))
          (lead (+test-telegram-crew-thread "ken")))
      ;; crew.json changed while it was closed: told as it opens, not here.
      (setq +test-threads--mode "on-demand")
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (+test-telegram-wait (lambda () (and (= (+test-threads--calls "closeForumTopic" before) 1)
                                           (= (+test-threads--calls "closeForumTopic" lead) 1)))
                           "both closed")
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'created))
      (+test-telegram-wait (lambda () (member before (+test-threads--deleted))) "ada's topic of before deleted")
      (+test-telegram-wait (lambda () (= (+test-threads--calls "reopenForumTopic" lead) 1)) "ken's reopened")
      (should (= (+test-threads--calls "reopenForumTopic" before) 0))
      (should-not (+test-telegram-crew-thread "ada"))
      ;; Its thread opened, closed with its crew, back.
      (+test-threads--write "/chat ada")
      (+test-telegram-wait (lambda () (+test-telegram-crew-thread "ada")) "ada's thread")
      (let ((thread (+test-telegram-crew-thread "ada")))
        (run-hook-with-args 'agent-workspace-change-functions ada 'closed)
        (+test-telegram-wait (lambda () (= (+test-threads--calls "closeForumTopic" thread) 1)) "closed")
        (run-hook-with-args 'agent-workspace-change-functions ada 'created)
        (+test-telegram-wait (lambda () (= (+test-threads--calls "reopenForumTopic" thread) 1)) "reopened")
        (+test-telegram-wait (lambda () (not (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :closed)))
                             "open")
        (should (equal (+test-telegram-crew-thread "ada") thread))
        (should (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :chat))
        ;; Gone from the crew: deleted.
        (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
        (+test-telegram-wait (lambda () (member thread (+test-threads--deleted))) "deleted")
        (should-not (+test-telegram-crew-thread "ada"))))))
