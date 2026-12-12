;;; tests/unit/test-telegram-crew-board.el -*- lexical-binding: t; -*-
;; config/telegram/crew-board.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el): a linked crew's board in its group's General,
;; posted and pinned as it's linked, edited in place as the crew changes
;; (each agent's state and time, issue, step, changed files, loop; a raised
;; hand, stuck; the ready issues), batched; Telegram's "not modified"
;; nothing; Emacs restarted, the same board; deleted, posted again; unpinned,
;; pinned again; no right to pin, said once; Emacs quitting, said; unlinked,
;; said; /status in the group and in the bot's chat; boards off, none.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-board--group (plist-get +test-telegram-group :id))

(defvar +test-crew-board--ready 'none
  "The stand-in crew's ready issues, as `agent-workspace-issues-ready' gives
them.")

(defmacro +test-crew-board (&rest body)
  "BODY on the stand-in crew, boards on, a short interval, the bot an
admin allowed to pin; the crew not linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/telegram-crew-board t)
           (+my/telegram-crew-board-interval 0.3)
           (+test-telegram-bot-member '(:status "administrator" :can_manage_topics t :can_pin_messages t))
           (+test-crew-board--ready 'none))
       (cl-letf (((symbol-function 'agent-workspace-activity) (lambda (agent) (plist-get agent :activity)))
                 ((symbol-function 'agent-workspace-activity-where) (lambda (agent) (plist-get agent :where)))
                 ((symbol-function 'agent-workspace-issues-ready) (lambda (_) +test-crew-board--ready)))
         ,@body))))

(defun +test-crew-board--posts ()
  "The boards posted in the group's General (their sendMessage's params),
oldest first."
  (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                    (string-prefix-p "<b>crew · proj</b>" (plist-get params :text))))
              (+test-telegram-bot-sent-to +test-crew-board--group)))

(defun +test-crew-board--edits ()
  "The edits of a message in the group (their params), oldest first."
  (seq-filter (lambda (params) (equal (plist-get params :chat_id) +test-crew-board--group))
              (+test-telegram-bot-calls-of "editMessageText")))

(defun +test-crew-board--last-edit ()
  "The latest edit's text in the group."
  (plist-get (car (last (+test-crew-board--edits))) :text))

(defun +test-crew-board--linked ()
  "The stand-in crew linked: its board posted and pinned; its message's id."
  (+test-telegram-crew-link)
  (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "pinChatMessage")) "the board pinned")
  (plist-get (car (+test-crew-board--posts)) :message_id))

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

;; ====== POSTED, PINNED, EDITED ======

(ert-deftest telegram-crew-board/posted-pinned-then-edited-in-place ()
  "Linked: one board in General (no notification), pinned (none either),
its id kept with the link; a change edits it, no new message."
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (should (= (length (+test-crew-board--posts)) 1))
      (let ((post (car (+test-crew-board--posts))))
        (should (eq (plist-get post :disable_notification) t))
        (should (equal (plist-get post :parse_mode) "HTML"))
        (should (string-match-p "\\`<b>crew · proj</b> · updated [0-9][0-9]:[0-9][0-9]\n\n" (plist-get post :text)))
        (should (string-search "🔵 <b>ada</b> · builder\n🪑 at the desk · " (plist-get post :text)))
        (should (string-search "🟣 <b>ken</b> · reviewer\n🪑 at the desk · " (plist-get post :text))))
      (should (equal (car (+test-telegram-bot-calls-of "pinChatMessage"))
                     (list :chat_id +test-crew-board--group :message_id id :disable_notification t)))
      (should (equal (plist-get (+my/telegram-group-board "/proj/") :message) id))
      (+test-crew-board--set "ada" :state 'working :since (- (float-time) 750)
                             :issue "proj-7" :issue-title "Fix the lexer's last token at the end of the file, and its tests"
                             :where '("src/lexer.rs" . 120) :activity '(:changed ("src/lexer.rs" "tests/lexer.rs"))
                             :loop t)
      (+test-telegram-wait #'+test-crew-board--edits "the board edited")
      (let ((edit (car (+test-crew-board--edits))))
        (should (equal (plist-get edit :message_id) id))
        (should (string-search
                 (concat "🔵 <b>ada</b> · builder\n⚙️ working · 12m\n"
                         "📋 proj-7 Fix the lexer's last token at the end of the fi…\n"
                         "📍 src/lexer.rs:120\n"
                         "📝 2 files changed · 🔁 loop on\n\n"
                         "🟣 <b>ken</b> · reviewer\n🪑 at the desk · ")
                 (plist-get edit :text)))
        (should (string-search "loop off" (plist-get edit :text))))
      (should (= (length (+test-crew-board--posts)) 1)))))

(ert-deftest telegram-crew-board/hand-stuck-ready ()
  "A raised hand: ✋, what it asks, its topic's link; stuck: ⛔ and why;
under them the ready issues for the crew's roles, not the others' nor one
given to an agent meanwhile."
  (+test-crew-board
    (+test-crew-board--linked)
    (setq +test-crew-board--ready
          (list (list :id "proj-1" :title "Lexer & <parser>" :role "builder")
                (list :id "proj-2" :title "Review the lexer" :role "reviewer")
                (list :id "proj-3" :title "Profile it" :role "profiler")
                (list :id "proj-4" :title "Given to ada" :role "builder" :given "ada")))
    (+test-crew-board--set "ken" :state 'hand :ask '(:key 1 :text "wants to run npm install"))
    (+test-crew-board--set "ada" :state 'stuck :issue "proj-7" :error "API Error: 500\nretrying")
    (+test-telegram-wait #'+test-crew-board--edits "the board edited")
    (let ((text (+test-crew-board--last-edit)))
      (should (string-search "⛔ stuck: API Error: 500 · " text))
      (should (string-search (format "✋ wants to run npm install · just now · <a href=\"https://t.me/c/1500/%s\">its topic</a>"
                                     (+test-telegram-crew-thread "ken"))
                             text))
      (should (string-suffix-p "<b>Ready</b> (2)\n• proj-1 · builder: Lexer &amp; &lt;parser&gt;\n• proj-2 · reviewer: Review the lexer"
                               text)))))

(ert-deftest telegram-crew-board/the-crew-not-open-none-ready ()
  "The crew closed: said; none ready for its roles: said."
  (+test-crew-board
    (setq +test-crew-board--ready (list (list :id "proj-3" :title "Profile it" :role "profiler")))
    (+test-crew-board--linked)
    (should (string-suffix-p "\n\nReady: nothing for the crew's roles."
                             (plist-get (car (+test-crew-board--posts)) :text)))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (string-suffix-p "\n\nThe crew isn't open in Emacs." (+my/telegram-crew-board-text "/proj/"))))))

;; ====== BATCHED ======

(ert-deftest telegram-crew-board/edits-batched-the-last-change-shown ()
  "Changes within the interval: one edit at its end, showing the last; the
same again: no edit; Telegram's \"not modified\": nothing to it."
  (+test-crew-board
    (let ((+my/telegram-crew-board-interval 0.6))
      (+test-crew-board--linked)
      (+test-crew-board--set "ada" :state 'working :since (float-time))
      (+test-telegram-wait (lambda () (= (length (+test-crew-board--edits)) 1)) "the first edit")
      (+test-crew-board--set "ada" :state 'done)
      (+test-crew-board--set "ken" :state 'nap)
      (+test-crew-board--set "ken" :state 'asleep)
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-board--edits)) 1))
      (+test-telegram-wait (lambda () (= (length (+test-crew-board--edits)) 2)) "the batch's edit" 2)
      (should (string-search "✅ done · " (+test-crew-board--last-edit)))
      (should (string-search "🌙 asleep · " (+test-crew-board--last-edit)))
      ;; Nothing it shows changed: no edit.
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'branch)
      (+test-telegram-settle 0.8)
      (should (= (length (+test-crew-board--edits)) 2))
      ;; Its panes: not even looked at.
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'panels)
      (should-not (plist-get (gethash "/proj/" +my/telegram-crew-board--boards) :timer))
      ;; Telegram's "not modified": the board kept, nothing posted.
      (push (cons "editMessageText" '(:ok nil :error_code 400 :description "Bad Request: message is not modified: specified new message content and reply markup are exactly the same"))
            +test-telegram-bot-replies)
      (+test-crew-board--set "ken" :state 'desk)
      (+test-telegram-wait (lambda () (= (length (+test-crew-board--edits)) 3)) "edited, not modified" 2)
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-board--posts)) 1))
      (should (plist-get (gethash "/proj/" +my/telegram-crew-board--boards) :message)))))

;; ====== KEPT ======

(ert-deftest telegram-crew-board/emacs-restarted-the-same-board ()
  "Emacs restarted (its id read from the link): the bot starting edits the
same board, still pinned: no new message, no new pin."
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (clrhash +my/telegram-crew-board--boards)
      (setq +my/telegram-groups--read nil
            +my/telegram-groups--links nil)
      (+my/telegram-bot-stop)
      (+my/telegram-bot-start)
      (+test-telegram-wait #'+test-crew-board--edits "the board edited")
      (should (equal (plist-get (car (+test-crew-board--edits)) :message_id) id))
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "getChat")) "its pin checked")
      (+test-telegram-settle 0.2)
      (should (= (length (+test-crew-board--posts)) 1))
      (should (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 1)))))

(ert-deftest telegram-crew-board/deleted-posted-again-and-pinned ()
  "Deleted in Telegram: its edit not found, posted again and pinned, the
new id kept."
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (+my/telegram-bot-call "deleteMessage" (list :chat_id +test-crew-board--group :message_id id))
      (+test-telegram-settle 0.05)
      (+test-crew-board--set "ada" :state 'working :since (float-time))
      (+test-telegram-wait (lambda () (= (length (+test-crew-board--posts)) 2)) "posted again")
      (let ((new (plist-get (cadr (+test-crew-board--posts)) :message_id)))
        (should-not (equal new id))
        (should (string-search "⚙️ working · " (plist-get (cadr (+test-crew-board--posts)) :text)))
        (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2)) "pinned")
        (should (equal (plist-get (cadr (+test-telegram-bot-calls-of "pinChatMessage")) :message_id) new))
        (should (equal (plist-get (+my/telegram-group-board "/proj/") :message) new))))))

(ert-deftest telegram-crew-board/no-right-to-pin-said-once ()
  "The bot can't pin: said once in General, the board there unpinned; not
again with the next board; allowed later, pinned, and said again if it
can't once more."
  (+test-crew-board
    (let ((+test-telegram-bot-member '(:status "administrator" :can_manage_topics t)))
      (+test-crew-board--linked)
      (let ((said (lambda () (seq-filter (lambda (params) (string-prefix-p "I can't pin the crew's board" (plist-get params :text)))
                                         (+test-telegram-bot-sent-to +test-crew-board--group)))))
        (+test-telegram-wait (lambda () (funcall said)) "said")
        (should-not (plist-get (car (funcall said)) :message_thread_id))
        (should (= (length (+test-crew-board--posts)) 1))
        (should (plist-get (+my/telegram-group-board "/proj/") :pin-said))
        ;; Deleted: posted again, its pin refused again, not said again.
        (+my/telegram-bot-call "deleteMessage" (list :chat_id +test-crew-board--group
                                                     :message_id (plist-get (car (+test-crew-board--posts)) :message_id)))
        (+test-telegram-settle 0.05)
        (+test-crew-board--set "ada" :state 'done)
        (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2)) "tried again")
        (+test-telegram-settle 0.1)
        (should (= (length (funcall said)) 1))
        ;; Allowed now: /status finds it unpinned, pins it.
        (setq +test-telegram-bot-member '(:status "administrator" :can_manage_topics t :can_pin_messages t))
        (+test-telegram-bot-message "/status" :chat +test-telegram-group)
        (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 3)) "pinned")
        (+test-telegram-settle 0.1)
        (should-not (plist-get (+my/telegram-group-board "/proj/") :pin-said))))))

(ert-deftest telegram-crew-board/unpinned-pinned-again-on-status ()
  "/status in General: the board there as a new message; the board
unpinned meanwhile, pinned again. (In an agent's topic, its card:
config/telegram/crew-commands.el.)"
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (setq +test-telegram-bot-pinned nil)
      (+test-telegram-bot-message "/status" :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2)) "pinned again")
      (should (equal (plist-get (cadr (+test-telegram-bot-calls-of "pinChatMessage")) :message_id) id))
      (let ((shown (car (last (+test-crew-board--posts)))))
        (should-not (equal (plist-get shown :message_id) id))
        (should (string-prefix-p "<b>crew · proj</b> · updated " (plist-get shown :text)))
        (should (string-search "🔵 <b>ada</b> · builder" (plist-get shown :text))))
      ;; Pinned: /status pins nothing.
      (+test-telegram-bot-message "/status" :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (>= (length (+test-telegram-bot-calls-of "getChat")) 2)) "checked")
      (+test-telegram-settle 0.1)
      (should (= (length (+test-telegram-bot-calls-of "pinChatMessage")) 2))
      (should (= (length (+test-crew-board--posts)) 3)))))

(ert-deftest telegram-crew-board/emacs-quitting-says-so ()
  "Emacs quitting: the board says it closed, before Emacs goes on."
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (+my/telegram-crew-board--quit-h)
      (let ((edit (car (last (+test-crew-board--edits)))))
        (should (equal (plist-get edit :message_id) id))
        (should (string-match-p "\\`<b>crew · proj</b> · ⏹ Emacs closed at [0-9][0-9]:[0-9][0-9]\n\n🔵 <b>ada</b>"
                                (plist-get edit :text))))
      ;; The bot not running: nothing tried.
      (+my/telegram-bot-stop)
      (let ((before (length (+test-crew-board--edits))))
        (+my/telegram-crew-board--quit-h)
        (should (= (length (+test-crew-board--edits)) before))))))

(ert-deftest telegram-crew-board/unlinked-no-longer-updated ()
  "Unlinked: its last version says it's no longer updated; the crew's
changes then edit nothing."
  (+test-crew-board
    (let ((id (+test-crew-board--linked)))
      (+test-telegram-bot-message "/unlink" :chat +test-telegram-group)
      (+test-telegram-wait #'+test-crew-board--edits "marked")
      (should (equal (plist-get (car (+test-crew-board--edits)) :message_id) id))
      (should (string-match-p "\\`<b>crew · proj</b> · unlinked at [0-9][0-9]:[0-9][0-9]: no longer updated\n\n🔵"
                              (+test-crew-board--last-edit)))
      (+test-crew-board--set "ada" :state 'working :since (float-time))
      (+test-telegram-settle 0.5)
      (should (= (length (+test-crew-board--edits)) 1)))))

;; ====== /STATUS IN THE BOT'S CHAT, BOARDS OFF ======

(ert-deftest telegram-crew-board/status-in-the-bot-s-chat ()
  "/status in your chat with the bot: the status, then each linked crew's
board, a message of its own."
  (+test-crew-board
    (+test-crew-board--linked)
    (let ((you (plist-get +test-telegram-you :id)))
      (+test-telegram-bot-message "/status")
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-sent-to you)) 2)) "the status and the board")
      (pcase-let ((`(,status ,board) (+test-telegram-bot-sent-to you)))
        (should (string-search "crew · proj (Crew proj): its board below." (plist-get status :text)))
        (should (string-prefix-p "<b>crew · proj</b> · updated " (plist-get board :text)))
        (should (equal (plist-get board :parse_mode) "HTML"))))))

(ert-deftest telegram-crew-board/boards-off-none ()
  "`+my/telegram-crew-board' nil: linking posts no board, changes edit
nothing; /status in the group still shows it."
  (+test-crew-board
    (let ((+my/telegram-crew-board nil))
      (+test-telegram-crew-link)
      (+test-crew-board--set "ada" :state 'working :since (float-time))
      (+test-telegram-settle 0.4)
      (should-not (+test-crew-board--posts))
      (should-not (+test-crew-board--edits))
      (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
      (+test-telegram-bot-message "/status" :chat +test-telegram-group)
      (+test-telegram-wait (lambda () (+test-crew-board--posts)) "shown"))))
