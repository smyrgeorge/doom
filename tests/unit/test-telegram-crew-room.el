;;; tests/unit/test-telegram-crew-room.el -*- lexical-binding: t; -*-
;; config/telegram/crew-room.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its group linked: while you're away, the
;; room's news in General (its kinds; not yours, the agents' answers,
;; their hands or the room's offers), the first at once, more within the
;; window together; here, or the crew not linked: nothing. A monitor telling
;; you: there at once while you're away, told (no notification).

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-room--group (plist-get +test-telegram-group :id))

(defmacro +test-crew-room (&rest body)
  "BODY with the stand-in crew linked, you away, the window short."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil)
           (+my/telegram-crew-room-batch 0.3))
       (+test-telegram-crew-link)
       (+my/presence-set 'away)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)
         (maphash (lambda (_ timer) (cancel-timer timer)) +my/telegram-crew-room--timers)
         (clrhash +my/telegram-crew-room--timers)
         (clrhash +my/telegram-crew-room--pending)))))

(defun +test-crew-room--post (&rest entry)
  "ENTRY posted in the stand-in crew's room."
  (run-hook-with-args 'agent-workspace-room-post-functions "/proj/" (append (list :time "10:00") entry)))

(defun +test-crew-room--general ()
  "What the bot said in General (no topic), oldest first: the linking's
and the topics' first lines left out."
  (mapcar (lambda (params) (plist-get params :text))
          (seq-filter (lambda (params) (and (not (plist-get params :message_thread_id))
                                            (not (string-prefix-p "Linked to" (plist-get params :text)))))
                      (+test-telegram-bot-sent-to +test-crew-room--group))))

(ert-deftest telegram-crew-room/away-the-room-s-news-in-general ()
  "Each kind as a line; the first at once, the rest of the window together."
  (+test-crew-room
    (+test-crew-room--post :kind 'joined :agent "eve" :text "eve (tester) joined · worktrees/tester-eve ⑂ agent/eve")
    (+test-telegram-wait (lambda () (+test-crew-room--general)) "the first")
    (should (equal (+test-crew-room--general) '("eve (tester) joined · worktrees/tester-eve ⑂ agent/eve")))
    (+test-crew-room--post :kind 'stuck :agent "ken" :text "rate limited\nretry in 60 s")
    (+test-crew-room--post :kind 'event :agent "ada" :to "ken" :text "What does the lexer return?" :issue "proj-1")
    (+test-crew-room--post :kind 'home :agent "ada" :text "went home")
    (+test-telegram-settle 0.1)
    (should (= (length (+test-crew-room--general)) 1))
    (+test-telegram-wait (lambda () (= (length (+test-crew-room--general)) 2)) "the window's")
    (should (equal (cadr (+test-crew-room--general))
                   "• ⚠ ken: rate limited\n• ✉ ada → ken: What does the lexer return? · proj-1\n• ada: went home"))))

(ert-deftest telegram-crew-room/not-what-goes-elsewhere ()
  "Yours, the agents' answers, their hands, the room's offers: not there."
  (+test-crew-room
    (+test-crew-room--post :kind 'you :to "ada" :text "fix it")
    (+test-crew-room--post :kind 'reply :agent "ada" :text "Fixed.")
    (+test-crew-room--post :kind 'hand :agent "ada" :text "wants to run npm test")
    (+test-crew-room--post :kind 'offer :agent "ada" :text "proj-2 is ready")
    (+test-telegram-settle 0.1)
    (should-not (+test-crew-room--general))))

(ert-deftest telegram-crew-room/a-monitor-tells-you-in-general ()
  "A crew's monitor tells you while you're away: in General at once, told
\(non-nil: no notification); here, nil, nothing sent."
  (+test-crew-room
    (should (+my/telegram-crew-room--monitor-tell "/proj/" "Monitor unstick: linus stalled 1h, after 3 tries" nil))
    (+test-telegram-wait (lambda () (+test-crew-room--general)) "the monitor's")
    (should (equal (+test-crew-room--general) '("Monitor unstick: linus stalled 1h, after 3 tries")))
    (should (eq (car agent-workspace-monitor-tell-functions) #'+my/telegram-crew-room--monitor-tell))
    (+my/presence-set 'here)
    (should-not (+my/telegram-crew-room--monitor-tell "/proj/" "Monitor unstick: again" nil))
    (+test-telegram-settle 0.1)
    (should (= (length (+test-crew-room--general)) 1))))

(ert-deftest telegram-crew-room/here-or-not-linked-nothing ()
  (+test-crew-room
    (+my/presence-set 'here)
    (+test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
    (+my/presence-set 'away)
    (+my/telegram-groups--unlink "/proj/")
    (+test-crew-room--post :kind 'left :agent "ken" :text "left the crew")
    (+test-telegram-settle 0.1)
    (should-not (+test-crew-room--general))))
