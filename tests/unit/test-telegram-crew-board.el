;;; tests/unit/test-telegram-crew-board.el -*- lexical-binding: t; -*-
;; config/telegram/crew-board.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el): a linked crew's board, sent by /status in
;; its group's General as a new message (each agent's state and time,
;; issue, step, changed files, loop; a raised hand, stuck; the ready
;; issues), never posted by itself, pinned or edited; the issues' full
;; titles, cut past a message's limit, past it still each agent brief; the
;; crew not open, none ready; /status in the bot's chat.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-board--group (plist-get +test-telegram-group :id))

(defvar +test-crew-board--ready 'none
  "The stand-in crew's ready issues, as `agent-workspace-issues-ready' gives
them.")

(defmacro +test-crew-board (&rest body)
  "BODY on the stand-in crew, its group linked; a working agent's state
said as agent-workspace says it (\"working on proj-7\")."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+test-crew-board--ready 'none)
           (stand-in-said (symbol-function 'agent-workspace-state-text)))
       (cl-letf (((symbol-function 'agent-workspace-state-text)
                  (lambda (agent)
                    (if (eq (plist-get agent :state) 'working)
                        (if-let* ((issue (plist-get agent :issue))) (format "working on %s" issue) "working")
                      (funcall stand-in-said agent))))
                 ((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where)))
                 ((symbol-function 'agent-workspace-issues-ready) (lambda (_) +test-crew-board--ready)))
         (+test-telegram-crew-link)
         ,@body))))

(defun +test-crew-board--posts ()
  "The boards sent to the group's General (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                    (string-prefix-p "<b>crew · proj</b>" (plist-get params :text))))
              (+test-telegram-bot-sent-to +test-crew-board--group)))

(defun +test-crew-board--status ()
  "/status in the group's General: the board it sent, its params."
  (let ((before (length (+test-crew-board--posts))))
    (+test-telegram-bot-message "/status" :chat +test-telegram-group)
    (+test-telegram-wait (lambda () (> (length (+test-crew-board--posts)) before)) "the board sent")
    (car (last (+test-crew-board--posts)))))

(defun +test-crew-board--set (name &rest props)
  "Agent NAME's PROPS set, as agent-workspace does: its state changed
told, then the change."
  (let* ((agent (+test-telegram-crew-agent name))
         (old (plist-get agent :state)))
    (while props
      (plist-put agent (pop props) (pop props)))
    (unless (eq old (plist-get agent :state))
      (run-hook-with-args 'agent-workspace-state-change-functions agent old (plist-get agent :state)))
    (run-hook-with-args 'agent-workspace-change-functions agent 'state)))

;; ====== /STATUS ======

(ert-deftest telegram-crew-board/status-a-new-message-never-pinned-nor-edited ()
  "Linked: no board posted, nothing pinned; the crew changing edits
nothing. /status in General: the board as it is now, a new message there,
each /status another."
  (+test-crew-board
    (+test-crew-board--set "ada" :state 'working :since (float-time))
    (+test-telegram-settle 0.3)
    (should-not (+test-crew-board--posts))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (let ((post (+test-crew-board--status)))
      (should (equal (plist-get post :parse_mode) "HTML"))
      (should-not (plist-get post :message_thread_id))
      (should (string-match-p "\\`<b>crew · proj</b> · updated [0-9][0-9]:[0-9][0-9]\n\n" (plist-get post :text)))
      (should (string-search "🔵 <b>ada</b> · builder\n⚙️ working · just now" (plist-get post :text)))
      (should (string-search "🟣 <b>ken</b> · reviewer\n🪑 at the desk · " (plist-get post :text))))
    (+test-crew-board--set "ada" :state 'working :since (- (float-time) 750)
                           :issue "proj-7" :issue-title "Fix the lexer's last token at the end of the file, and its tests"
                           :where '("src/lexer.rs" . 120) :activity '(:changed ("src/lexer.rs" "tests/lexer.rs"))
                           :loop t)
    (+test-telegram-settle 0.2)
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (let ((post (+test-crew-board--status)))
      (should (= (length (+test-crew-board--posts)) 2))
      (should (string-search
               (concat "🔵 <b>ada</b> · builder\n⚙️ working · 12m\n"
                       "📋 proj-7 Fix the lexer's last token at the end of the file, and its tests\n"
                       "📍 src/lexer.rs:120\n"
                       "📝 2 files changed · 🔁 loop on\n\n"
                       "🟣 <b>ken</b> · reviewer\n🪑 at the desk · ")
               (plist-get post :text)))
      (should (string-search "loop off" (plist-get post :text))))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))))

(ert-deftest telegram-crew-board/hand-stuck-ready ()
  "A raised hand: ✋, what it asks, its topic's link; stuck: ⛔ and why;
under them the ready issues for the crew's roles, not the others' nor one
given to an agent meanwhile."
  (+test-crew-board
    (setq +test-crew-board--ready
          (list (list :id "proj-1" :title "Lexer & <parser>" :role "builder")
                (list :id "proj-2" :title "Review the lexer's last token at the end of the file, and its tests"
                      :role "reviewer")
                (list :id "proj-3" :title "Profile it" :role "profiler")
                (list :id "proj-4" :title "Given to ada" :role "builder" :given "ada")))
    (+test-crew-board--set "ken" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (+test-crew-board--set "ada" :state 'stuck :issue "proj-7" :error "API Error: 500\nretrying")
    (let ((text (plist-get (+test-crew-board--status) :text)))
      (should (string-search "⛔ stuck: API Error: 500 · " text))
      (should (string-search (format "✋ wants to run npm install · just now · <a href=\"https://t.me/c/1500/%s\">its topic</a>"
                                     (+test-telegram-crew-thread "ken"))
                             text))
      (should (string-suffix-p "<b>Ready</b> (2)\n• proj-1 · builder: Lexer &amp; &lt;parser&gt;\n• proj-2 · reviewer: Review the lexer's last token at the end of the file, and its tests"
                               text)))))

(ert-deftest telegram-crew-board/the-crew-not-open-none-ready ()
  "The crew closed: said; none ready for its roles: said."
  (+test-crew-board
    (setq +test-crew-board--ready (list (list :id "proj-3" :title "Profile it" :role "profiler")))
    (should (string-suffix-p "\n\nReady: nothing for the crew's roles."
                             (plist-get (+test-crew-board--status) :text)))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (string-suffix-p "\n\nThe crew isn't open in Emacs." (+my/telegram-crew-board-text "/proj/"))))))

(ert-deftest telegram-crew-board/too-long-the-titles-cut ()
  "A board too long for a message with the issues' full titles: their
titles cut, an agent's and a ready one's."
  (+test-crew-board
    (let ((title (concat "Fix the lexer's last token at the end of the file" (make-string 400 ?x))))
      (setq +test-crew-board--ready (list (list :id "proj-1" :title title :role "builder")))
      (dotimes (i 10)
        (setq +test-telegram-crew-agents
              (append +test-telegram-crew-agents
                      (list (list :name (format "a%d" i) :role "builder" :colour "green" :project "/proj/"
                                  :state 'desk :issue (format "proj-%d" i) :issue-title title)))))
      (should (>= (length (+my/telegram-crew-board--text "/proj/" (+my/telegram-crew-board--body "/proj/"))) 4000))
      (let ((text (+my/telegram-crew-board-text "/proj/")))
        (should (< (length text) 4000))
        (should-not (string-search title text))
        (should (string-search "🟢 <b>a9</b> · builder\n🪑 at the desk · just now\n📋 proj-9 Fix the lexer's last token at the end of the fi…\n"
                               text))
        (should (string-suffix-p "• proj-1 · builder: Fix the lexer's last token at the end of the fi…" text))))))

(ert-deftest telegram-crew-board/too-long-still-each-agent-brief ()
  "A board too long for a message with the titles cut too: each agent's
name and state only."
  (+test-crew-board
    (let ((title (make-string 40 ?x)))
      (dotimes (i 60)
        (setq +test-telegram-crew-agents
              (append +test-telegram-crew-agents
                      (list (list :name (format "a%d" i) :role "builder" :colour "green" :project "/proj/"
                                  :state 'desk :issue (format "proj-%d" i) :issue-title title))))))
    (let ((text (+my/telegram-crew-board-text "/proj/")))
      (should (< (length text) 4000))
      (should (string-search "🟢 <b>a59</b> · builder\n🪑 at the desk · " text))
      (should-not (string-search "📋 proj-" text)))))

(ert-deftest telegram-crew-board/status-in-the-bot-s-chat ()
  "/status in your chat with the bot: the status, then each linked crew's
board, a message of its own."
  (+test-crew-board
    (let ((you (plist-get +test-telegram-you :id)))
      (+test-telegram-bot-message "/status")
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-sent-to you)) 2)) "the status and the board")
      (pcase-let ((`(,status ,board) (+test-telegram-bot-sent-to you)))
        (should (string-search "crew · proj (Crew proj): its board below." (plist-get status :text)))
        (should (string-prefix-p "<b>crew · proj</b> · updated " (plist-get board :text)))
        (should (equal (plist-get board :parse_mode) "HTML"))))))
