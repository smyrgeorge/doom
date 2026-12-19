;;; tests/unit/test-telegram-crew-room.el -*- lexical-binding: t; -*-
;; config/telegram/crew-room.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: the Activity topic made as
;; it's linked, with its icon; while you're away, the room's news there,
;; not in General, without a notification: a line each (the agent's colour
;; and name, what happened, the issue's id and title), not yours, the
;; agents' answers, their hands or the room's offers; the first at once,
;; more within the window together, all later while the bot's queue is
;; long. A monitor telling you: there too, told (no notification). Here, or
;; the crew not linked: nothing. No Activity topic: the feed in General.
;; The topic deleted in Telegram: made again. The crew closing: what waited
;; sent, the topic closed; back, reopened.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-room--group (plist-get +test-telegram-group :id))

(defconst +test-crew-room--issues
  '(:issues ((:id "proj-7" :title "Fix the lexer's last token") (:id "proj-8" :title "")))
  "The stand-in crew's issues as last fetched.")

(defmacro +test-crew-room (&rest body)
  "BODY with the stand-in crew linked, its Activity topic made, you away,
the window short, its issues fetched."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil)
           (+my/telegram-crew-room-batch 0.3)
           (+my/telegram-crew-activity t))
       (cl-letf (((symbol-function 'agent-workspace--issues-data)
                  (lambda (project) (and (equal project "/proj/") +test-crew-room--issues))))
         (+test-telegram-crew-link)
         (+test-telegram-wait #'+test-crew-room--thread "the Activity topic")
         (+my/presence-set 'away)
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (maphash (lambda (_ timer) (cancel-timer timer)) +my/telegram-crew-room--timers)
           (clrhash +my/telegram-crew-room--timers)
           (clrhash +my/telegram-crew-room--pending)
           (clrhash +my/telegram-crew-room--colours))))))

(defun +test-crew-room--thread ()
  "The stand-in crew's Activity topic, kept with its link."
  (plist-get (+my/telegram-crew-listing-kept 'activity "/proj/") :thread))

(defun +test-crew-room--post (&rest entry)
  "ENTRY posted in the stand-in crew's room."
  (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" (append (list :time "10:00") entry)))

(defun +test-crew-room--in-activity (&optional thread)
  "The messages the bot sent to the Activity topic (THREAD, default its
own now), oldest first."
  (when-let* ((thread (or thread (+test-crew-room--thread))))
    (+test-telegram-bot-sent-to +test-crew-room--group thread)))

(defun +test-crew-room--activity (&optional thread)
  "What the bot said in the Activity topic (THREAD, default its own now),
oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-crew-room--in-activity thread)))

(defun +test-crew-room--general ()
  "What the bot said in General (no topic), oldest first: the linking's
and the topics' first lines left out."
  (mapcar (lambda (params) (plist-get params :text))
          (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                            (not (string-prefix-p "Linked to" (plist-get params :text)))))
                      (+test-telegram-bot-sent-to +test-crew-room--group))))

(ert-deftest telegram-crew-room/the-activity-topic-made-as-the-group-is-linked ()
  "Linking made it, named Activity, its icon 📰, kept with the link."
  (+test-crew-room
    (let ((made (seq-find (lambda (params) (equal (plist-get params :name) "Activity"))
                          (+test-telegram-bot-calls-of "createForumTopic"))))
      (should made)
      (should (equal (plist-get made :icon_custom_emoji_id) "5434144690511290129"))
      (should (equal (plist-get (+my/telegram-crew-listing-kept 'activity "/proj/") :icon) "5434144690511290129")))
    (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Activity"))
                                   (+test-telegram-bot-calls-of "createForumTopic")))
               1))))

(ert-deftest telegram-crew-room/away-the-room-s-news-in-activity ()
  "Each kind as a line, in Activity, not General, no notification: the
first at once, the rest of the window together."
  (+test-crew-room
    (+test-crew-room--post :kind 'joined :agent "eve" :text "eve (tester) joined · worktrees/tester-eve ⑂ agent/eve")
    (+test-telegram-wait (lambda () (+test-crew-room--activity)) "the first")
    (should (equal (+test-crew-room--activity) '("⚪ <b>eve</b> (tester) joined · worktrees/tester-eve ⑂ agent/eve")))
    (let ((sent (car (+test-crew-room--in-activity))))
      (should (eq (plist-get sent :disable_notification) t))
      (should (equal (plist-get sent :parse_mode) "HTML")))
    (+test-crew-room--post :kind 'stuck :agent "ken" :text "rate limited\nretry in 60 s")
    (+test-crew-room--post :kind 'event :agent "ada" :to "ken" :text "What does the lexer return?" :issue "proj-7")
    (+test-crew-room--post :kind 'issue :agent "ada" :text "claimed proj-7")
    (+test-crew-room--post :kind 'issue :agent "ken" :text "closed proj-8.")
    (+test-crew-room--post :kind 'issue :agent "ken" :text "handed proj-9 to the testers")
    (+test-crew-room--post :kind 'home :agent "ada" :text "went home & <slept>")
    (+test-telegram-settle 0.1)
    (should (= (length (+test-crew-room--activity)) 1))
    (+test-telegram-wait (lambda () (= (length (+test-crew-room--activity)) 2)) "the window's")
    (should (equal (cadr (+test-crew-room--activity))
                   (string-join '("🟣 <b>ken</b>: ⚠ rate limited"
                                  "🔵 <b>ada</b> → <b>ken</b>: What does the lexer return? · 📋 proj-7 Fix the lexer's last token"
                                  "🔵 <b>ada</b>: claimed proj-7 · Fix the lexer's last token"
                                  "🟣 <b>ken</b>: closed proj-8."
                                  "🟣 <b>ken</b>: handed proj-9 to the testers"
                                  "🔵 <b>ada</b>: went home &amp; &lt;slept&gt;")
                                "\n")))
    (should (eq (plist-get (cadr (+test-crew-room--in-activity)) :disable_notification) t))
    (should-not (+test-crew-room--general))))

(ert-deftest telegram-crew-room/an-agent-gone-in-its-colour ()
  "An agent no longer in the crew: its line in its colour as last seen."
  (+test-crew-room
    (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ken") 'state)
    (setq +test-telegram-crew-agents (list (+test-telegram-crew-agent "ada")))
    (+test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
    (+test-telegram-wait (lambda () (+test-crew-room--activity)) "its line")
    (should (equal (+test-crew-room--activity) '("🟣 <b>ken</b>: left the crew")))))

(ert-deftest telegram-crew-room/not-what-goes-elsewhere ()
  "Yours, the agents' answers, their hands, the room's offers: not there."
  (+test-crew-room
    (+test-crew-room--post :kind 'you :to "ada" :text "fix it")
    (+test-crew-room--post :kind 'reply :agent "ada" :text "Fixed.")
    (+test-crew-room--post :kind 'hand :agent "ada" :text "wants to run npm test")
    (+test-crew-room--post :kind 'offer :agent "ada" :text "proj-2 is ready")
    (+test-telegram-settle 0.1)
    (should-not (+test-crew-room--activity))
    (should-not (+test-crew-room--general))))

(ert-deftest telegram-crew-room/a-monitor-tells-you-in-activity ()
  "A crew's monitor tells you while you're away: in Activity, told
\(non-nil: no notification); here, nil, nothing sent."
  (+test-crew-room
    (should (+my/telegram-crew-room--monitor-tell "/proj/" "Monitor unstick: linus stalled 1h, after 3 tries" nil))
    (+test-telegram-wait (lambda () (+test-crew-room--activity)) "the monitor's")
    (should (equal (+test-crew-room--activity) '("⏲ Monitor unstick: linus stalled 1h, after 3 tries")))
    (should (eq (car agent-workspace-monitor-tell-functions) #'+my/telegram-crew-room--monitor-tell))
    (+my/presence-set 'here)
    (should-not (+my/telegram-crew-room--monitor-tell "/proj/" "Monitor unstick: again" nil))
    (+test-telegram-settle 0.4)
    (should (= (length (+test-crew-room--activity)) 1))
    (should-not (+test-crew-room--general))))

(ert-deftest telegram-crew-room/here-or-not-linked-nothing ()
  (+test-crew-room
    (let ((thread (+test-crew-room--thread)))
      (+my/presence-set 'here)
      (+test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
      (+my/presence-set 'away)
      (+my/telegram-groups--unlink "/proj/")
      (+test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
      (+test-telegram-settle 0.1)
      (should-not (+test-crew-room--activity thread))
      (should-not (+test-crew-room--general)))))

(ert-deftest telegram-crew-room/no-activity-topic-the-feed-in-general ()
  "Its topic off: the feed in General, no notification."
  (+test-crew-room
    (let ((+my/telegram-crew-activity nil))
      (+test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (+test-telegram-wait (lambda () (+test-crew-room--general)) "the line")
      (should (equal (+test-crew-room--general) '("🔵 <b>ada</b>: went home")))
      (should (eq (plist-get (car (last (+test-telegram-bot-sent-to +test-crew-room--group))) :disable_notification) t))
      (should-not (+test-crew-room--activity)))))

(ert-deftest telegram-crew-room/the-topic-deleted-made-again ()
  "A line refused in the topic (deleted in Telegram): the topic made
again, the line sent there."
  (+test-crew-room
    (let ((was (+test-crew-room--thread)))
      (push (cons "sendMessage" '(:ok nil :error_code 400 :description "Bad Request: message thread not found"))
            +test-telegram-bot-replies)
      (+test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (+test-telegram-wait (lambda () (and (+test-crew-room--thread) (not (equal (+test-crew-room--thread) was))
                                           (+test-crew-room--activity)))
                           "the line in a new topic")
      (should (equal (+test-crew-room--activity) '("🔵 <b>ada</b>: went home")))
      (should (= (length (seq-filter (lambda (params) (equal (plist-get params :name) "Activity"))
                                     (+test-telegram-bot-calls-of "createForumTopic")))
                 2))
      (should-not (+test-crew-room--general)))))

(ert-deftest telegram-crew-room/the-bot-s-queue-long-the-lines-wait ()
  "While the bot's queue is long, nothing goes; then all together."
  (+test-crew-room
    (let ((+my/telegram-crew-backlog -1))
      (+test-crew-room--post :kind 'home :agent "ada" :text "went home")
      (+test-crew-room--post :kind 'home :agent "ken" :text "went home")
      (+test-telegram-settle 0.4)
      (should-not (+test-crew-room--activity))
      (setq +my/telegram-crew-backlog 3)
      (+test-telegram-wait (lambda () (+test-crew-room--activity)) "the lines")
      (should (equal (+test-crew-room--activity) '("🔵 <b>ada</b>: went home\n🟣 <b>ken</b>: went home"))))))

(ert-deftest telegram-crew-room/many-lines-several-messages ()
  "Lines too many for one message: in several, a line each, cut between
lines."
  (+test-crew-room
    (let ((+my/telegram-crew-backlog -1)
          (text (make-string 250 ?x)))
      (dotimes (_ 40)
        (+test-crew-room--post :kind 'note :agent "ada" :text text))
      (setq +my/telegram-crew-backlog 3)
      (+test-telegram-wait (lambda () (>= (length (+test-crew-room--activity)) 3)) "the lines")
      (+test-telegram-settle 0.1)
      (let ((messages (+test-crew-room--activity)))
        (should (= (length messages) 3))
        (should (seq-every-p (lambda (message) (<= (length message) 4000)) messages))
        (should (= (length (mapcan (lambda (message) (split-string message "\n")) messages)) 40))))))

(ert-deftest telegram-crew-room/the-crew-closing-closes-the-topic ()
  "The crew closing: what waited sent at once, then the topic closed; an
agent back, reopened."
  (+test-crew-room
    (+test-crew-room--post :kind 'home :agent "ada" :text "went home")
    (+test-telegram-wait (lambda () (+test-crew-room--activity)) "the first")
    (+test-crew-room--post :kind 'home :agent "ken" :text "went home")
    (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "closeForumTopic")) "the topic closed")
    (should (equal (+test-crew-room--activity) '("🔵 <b>ada</b>: went home" "🟣 <b>ken</b>: went home")))
    (should (equal (plist-get (car (+test-telegram-bot-calls-of "closeForumTopic")) :message_thread_id)
                   (+test-crew-room--thread)))
    ;; Its last line before it closed.
    (let ((calls (reverse +test-telegram-bot-calls)))
      (should (< (cl-position-if (lambda (call) (and (equal (car call) "sendMessage")
                                                     (equal (plist-get (cdr call) :text) "🟣 <b>ken</b>: went home")))
                                 calls)
                 (cl-position-if (lambda (call) (equal (car call) "closeForumTopic")) calls))))
    (should (plist-get (+my/telegram-crew-listing-kept 'activity "/proj/") :closed))
    (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "reopenForumTopic")) "the topic reopened")
    (should (equal (plist-get (car (+test-telegram-bot-calls-of "reopenForumTopic")) :message_thread_id)
                   (+test-crew-room--thread)))
    (+test-telegram-wait (lambda () (not (plist-get (+my/telegram-crew-listing-kept 'activity "/proj/") :closed)))
                         "kept open")))
