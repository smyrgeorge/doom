;;; tests/unit/test-telegram-crew-pulse.el -*- lexical-binding: t; -*-
;; config/telegram/crew-pulse.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its pulse's figures stood in for (the
;; pulse's own, agent-workspace's: tests of agent-workspace-pulse.el), its
;; group linked: a Pulse topic, its icon 📈, three messages posted without
;; a notification once the crew has a pulse, Now, Flow by role and Cost.
;; Their text: the figures, the stalls, the hands, the bottleneck, a line
;; per role, the cost by role, the costliest issues, the days as bars, the
;; work sent back; each empty part said; titles cut only where too long.
;; At Emacs: saying so, not edited. Away: a change edits them, nothing
;; changed no edit; back, each edited once saying so. The crew closed:
;; said, the topic closed; back, reopened, the same messages. A message
;; deleted: posted again. /pulse in the group and in the bot's chat; no
;; pulse, why. Written there: how. Its figures: the log's worked out
;; without the pane; bd's histories read in the background, a few at once,
;; kept with the pulse's.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-pulse--group (plist-get +test-telegram-group :id))

(defvar +test-crew-pulse-figures nil
  "What the stand-in crew's pulse works out now: figures, or nil (no
pulse: its app not open).")

(defvar +test-crew-pulse-app t "Non-nil: the stand-in crew's app is open.")

(defun +test-crew-pulse--days (values)
  "VALUES as the pulse's days: ((LABEL . VALUE)...), labelled D1, D2..."
  (let ((n 0))
    (mapcar (lambda (value) (cons (format "D%d" (cl-incf n)) value)) values)))

(defun +test-crew-pulse--sent-back-time ()
  "When the stand-in's issue was sent back: yesterday, 14:20."
  (let ((now (decode-time)))
    (float-time (encode-time (list 0 20 14 (1- (decoded-time-day now)) (decoded-time-month now)
                                   (decoded-time-year now) nil -1 nil)))))

(defun +test-crew-pulse--figures (&rest props)
  "The stand-in crew's pulse's figures, PROPS over them: 12 closed today,
64 in 7 days; ada (builder) stalled on raf2.13, ken (reviewer) with his
hand raised; the reviewers the bottleneck; the cost by role, two issues
costing the most, the days, one issue sent back."
  (let* ((ada (+test-telegram-crew-agent "ada"))
         (ken (+test-telegram-crew-agent "ken"))
         (reviewer (list :role "reviewer" :members (list ken) :agents 1 :busy 1 :ready 5 :working 1 :done 2
                         :median 1080.0 :oldest 7300.0 :clears 4200.0 :clears-with (cons 2 2100.0) :waiting t))
         (figures
          (list :prefix "doom-" :today 12 :week 64 :busiest (cons "D12" 18)
                :claimed (cons 1500.0 7800.0) :filed (cons 10800.0 93600.0)
                :days (+test-crew-pulse--days '(0 1 2 3 4 5 6 7 8 9 10 11 18 12)) :known t
                :working 1 :nap 0 :hand 1
                :roles (list (list :role "builder" :members (list ada) :agents 1 :busy 0 :ready 0 :working 1 :done 10
                                   :median 1500.0)
                             reviewer)
                :bottleneck reviewer
                :stalls (list (list :agent ada :issue "doom-raf2.13" :on "tests/run.sh all" :seconds 1320.0
                                    :usual 480.0 :command t))
                :agents (list ada ken)
                :raised (list (cons ken 720.0))
                :you (list :hands 1 :longest 720.0)
                :returns (list (list (+test-crew-pulse--sent-back-time) "doom-raf2.9" "Telegram: a <crew>"
                                     "reviewer" "builder"))
                :log (list :usage (list :today (cons 3200000 12.4)
                                        :roles (list (list "builder" 2100000 8.1 11000000 40.2 '("ada"))
                                                     (list "reviewer" 1100000 4.3 4000000 19.8 '("ken")))
                                        :currency "USD"))
                :spent (list 3200000 12.4 "USD")
                :cost-days (+test-crew-pulse--days '(0 0 0 0 0 0 0 0 0 0 0 10 20 40))
                :costs (list (list "doom-raf2.13" "Telegram crew: a Pulse topic" 1200000 5.2 '("ada" "ken"))
                             (list nil nil 300000 1.1 '("ada"))))))
    (while props
      (setq figures (plist-put figures (pop props) (pop props))))
    figures))

(defmacro +test-crew-pulse--crew (&rest body)
  "BODY on the stand-in crew, the Pulse topic on (edits a short interval
apart), its pulse stood in for (`+test-crew-pulse-figures', its app open),
ken's hand asking to run npm install, you here (the listings' presence
hook alone); its group not linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions (list #'+my/telegram-crew-listing--presence-h))
           (+my/telegram-crew-pulse t)
           (+my/telegram-crew-pulse-interval 0.3)
           (+test-crew-pulse-app t)
           (+test-crew-pulse-figures nil))
       (plist-put (+test-telegram-crew-agent "ken") :ask '(:text "wants to run npm install"))
       (setq +test-crew-pulse-figures (+test-crew-pulse--figures))
       (+my/presence-set 'here)
       (dlet ((agent-workspace-pulse t))
         (cl-letf (((symbol-function 'agent-workspace--pulse-figures) #'ignore)
                   ((symbol-function 'agent-workspace--app) (lambda (project) (and (equal project "/proj/") +test-crew-pulse-app)))
                   ((symbol-function '+my/telegram-crew-pulse--figures)
                    (lambda (project) (and (equal project "/proj/") +test-crew-pulse-app +test-crew-pulse-figures))))
           (unwind-protect (progn ,@body)
             (let ((+my/presence-change-functions nil))
               (+my/presence-set 'here))))))))

(defmacro +test-crew-pulse (&rest body)
  "BODY as `+test-crew-pulse--crew', its group linked: the three messages
posted."
  (declare (indent 0))
  `(+test-crew-pulse--crew
     (+test-telegram-crew-link)
     (+test-crew-pulse--posted "now" "flow" "cost")
     ,@body))

(defun +test-crew-pulse--thread ()
  "The Pulse topic's thread, as kept."
  (plist-get (+my/telegram-group-listing "/proj/" :pulse) :thread))

(defun +test-crew-pulse--id (key)
  "Message KEY's (now, flow, cost) id, as kept."
  (plist-get (cdr (assoc key (plist-get (+my/telegram-group-listing "/proj/" :pulse) :messages))) :id))

(defun +test-crew-pulse--posted (&rest keys)
  "Wait until each message of KEYS is posted."
  (dolist (key keys)
    (+test-telegram-wait (lambda () (+test-crew-pulse--id key)) (format "the %s message" key))))

(defun +test-crew-pulse--posts ()
  "The messages posted in the Pulse topic: their params, oldest first."
  (+test-telegram-bot-sent-to +test-crew-pulse--group (+test-crew-pulse--thread)))

(defun +test-crew-pulse--edits (key)
  "The edits of message KEY: their params, oldest first."
  (let ((id (+test-crew-pulse--id key)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-pulse--group)
                                      (equal (plist-get params :message_id) id)))
                (+test-telegram-bot-calls-of "editMessageText"))))

(defun +test-crew-pulse--edited (key count)
  "Wait until message KEY has COUNT edits: the last one's params."
  (+test-telegram-wait (lambda () (>= (length (+test-crew-pulse--edits key)) count))
                       (format "the %s message edited %d times" key count))
  (car (last (+test-crew-pulse--edits key))))

(defun +test-crew-pulse--topic-made ()
  "The Pulse topic asked for: their params."
  (seq-filter (lambda (params) (equal (plist-get params :name) "Pulse"))
              (+test-telegram-bot-calls-of "createForumTopic")))

(defconst +test-crew-pulse--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

(defun +test-crew-pulse--wait-said (regexp &optional chat thread)
  "Wait until the bot said what REGEXP matches in CHAT (the group by
default; topic THREAD if given): its params."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-match-p regexp (or (plist-get params :text) "")))
                                            (+test-telegram-bot-sent-to (or chat +test-crew-pulse--group) thread)))
                       regexp))

;; ====== ITS TEXT ======

(ert-deftest telegram-crew-pulse/now-text ()
  "Now: closed today and over 7 days, the busiest day, claimed → closed and
filed → closed; the agents working, napping and with a hand raised; the
bottleneck and when it clears; each stall (its agent's colour and name, its
issue without the prefix, for how long, what it's on, how long that
usually takes); the hands waiting on you."
  (+test-telegram-crew
    (plist-put (+test-telegram-crew-agent "ken") :ask '(:text "wants to run <npm> install"))
    (should (equal (+my/telegram-crew-pulse-text 'now (+test-crew-pulse--figures))
                   (concat "📈 <b>Now</b>\n\n"
                           "✅ <b>12</b> closed today · 64 in 7 days · busiest D12: 18\n"
                           "⏱ Claimed → closed: 25m (p90 2h 10m)\n"
                           "📥 Filed → closed: 3h (p90 1d 2h)\n\n"
                           "▶️ 1 working · 💤 0 napping · ✋ 1 with a hand raised\n\n"
                           "⚠️ <b>Bottleneck</b> · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m, ~35m with 2\n\n"
                           "🚧 <b>Stalled</b> · 1 agent\n"
                           "🔵 <b>ada</b> · raf2.13 · 22m\n"
                           "↳ tests/run.sh all · usually 8m\n\n"
                           "✋ <b>Waiting on you</b> · 1 · longest 12m\n"
                           "🟣 <b>ken</b> · 12m: wants to run &lt;npm&gt; install")))))

(ert-deftest telegram-crew-pulse/now-text-empty-parts ()
  "Now with nothing to say: each part says so; its closed issues not
fetched yet, … for what they tell."
  (+test-telegram-crew
    (dlet ((agent-workspace-stall-minutes 20))
      (should (equal (+my/telegram-crew-pulse-text
                      'now (+test-crew-pulse--figures :known nil :today 1 :busiest nil :claimed nil :filed nil
                                                      :working 0 :hand 0 :bottleneck nil :stalls nil :raised nil
                                                      :you '(:hands 0 :longest nil)))
                     (concat "📈 <b>Now</b>\n\n"
                             "✅ <b>1</b> closed today · … in 7 days\n"
                             "⏱ Claimed → closed: …\n"
                             "📥 Filed → closed: …\n\n"
                             "▶️ 0 working · 💤 0 napping · ✋ 0 with a hand raised\n\n"
                             "No bottleneck: no role's ready issues wait with all its agents busy.\n\n"
                             "🚧 No stalls: no agent's work has stalled (20 minutes without progress).\n\n"
                             "✋ Nothing waits on you."))))
    (should (string-match-p "\n⏱ Claimed → closed: –\n"
                            (+my/telegram-crew-pulse-text 'now (+test-crew-pulse--figures :claimed nil))))))

(ert-deftest telegram-crew-pulse/flow-text ()
  "Flow by role: a line per role, in order: its name (⚠️ the
bottleneck's), its agents' colours and how many are busy, its issues
ready, in progress and done today, its median, its oldest waiting, when
it clears; those it has. None: said."
  (+test-telegram-crew
    (let ((figures (+test-crew-pulse--figures)))
      (setq figures (plist-put figures :roles (append (plist-get figures :roles)
                                                      (list (list :role "documenter" :members nil :agents 0 :busy 0
                                                                  :ready 2 :working 0 :done 0
                                                                  :clears-with (cons 1 1800.0))))))
      (should (equal (+my/telegram-crew-pulse-text 'flow figures)
                     (concat "🔀 <b>Flow by role</b> · 3 roles\n\n"
                             "<b>builder</b> · 🔵 0/1 busy · 0 ready · 1 working · 10 done today · median 25m\n\n"
                             "<b>reviewer</b> ⚠️ · 🟣 1/1 busy · 5 ready · 1 working · 2 done today · median 18m"
                             " · oldest waiting 2h 2m · clears in ~1h 10m, ~35m with 2\n\n"
                             "<b>documenter</b> · no agents · 2 ready · 0 working · 0 done today · clears in ~30m with 1"))))
    (should (equal (+my/telegram-crew-pulse-text 'flow (+test-crew-pulse--figures :roles nil :bottleneck nil))
                   "🔀 <b>Flow by role</b> · 0 roles\n\nNo role has agents or issues."))))

(ert-deftest telegram-crew-pulse/cost-text ()
  "Cost: today's cost and tokens; by role today and over 7 days (its
agents' colours), all of them; the costliest issues over 7 days, their
titles whole; the cost and the issues closed a day as bars; the work sent
back. Nothing logged, nothing sent back: said; histories still read (for
the topic, or by the pulse itself): so said."
  (+test-telegram-crew
    (let ((figures (+test-crew-pulse--figures)))
      (should (equal (+my/telegram-crew-pulse-text 'cost figures)
                     (concat "💰 <b>Cost</b>\n\n"
                             "Today: <b>$12.40</b> · 3.2M tokens\n\n"
                             "<b>By role</b> · today · 7 days\n"
                             "<b>builder</b> 🔵: $8.10 (2.1M) · $40.20 (11.0M)\n"
                             "<b>reviewer</b> 🟣: $4.30 (1.1M) · $19.80 (4.0M)\n"
                             "all: $12.40 (3.2M) · $60.00 (15.0M)\n\n"
                             "<b>Costliest issues</b> · 7 days\n"
                             "1. <b>raf2.13</b> · $5.20 · 1.2M · 🔵🟣 Telegram crew: a Pulse topic\n"
                             "2. no issue · $1.10 · 300k · 🔵\n\n"
                             "<b>14 days</b> · D1 → D14\n"
                             "💵 ▁▁▁▁▁▁▁▁▁▁▁▄▅█ $70.00\n"
                             "✅ ▁▂▃▃▃▄▄▄▅▅▅▆█▆ 96 closed\n\n"
                             "<b>Sent back</b> · 7 days · 1\n"
                             "• " (format-time-string "%a %H:%M" (+test-crew-pulse--sent-back-time))
                             " · <b>raf2.9</b> reviewer → builder: Telegram: a &lt;crew&gt;")))
      (should (string-match-p
               "\n\nNo turns logged in the last 7 days\\.\n\n<b>14 days</b>[^\0]+\n\n<b>Sent back</b> · 7 days · 0\nNothing sent back in the last 7 days\\.\\'"
               (+my/telegram-crew-pulse-text
                'cost (+test-crew-pulse--figures :log '(:usage (:roles nil :currency "USD")) :costs nil :returns nil))))
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n•"
                              (+my/telegram-crew-pulse-text 'cost figures t)))
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n…\\'"
                              (+my/telegram-crew-pulse-text 'cost (+test-crew-pulse--figures :returns nil) t)))
      ;; The pulse's own reading them (its pane shown): the same.
      (should (string-match-p "\n\n<b>Sent back</b> · 7 days · reading bd's history…\n…\\'"
                              (+my/telegram-crew-pulse-text 'cost (+test-crew-pulse--figures :returns nil
                                                                                             :reading '(3 . 10))))))))

(ert-deftest telegram-crew-pulse/long-titles-cut-only-when-too-long ()
  "The costliest issues' and the work sent back's titles whole; the
message too long for Telegram, cut, within its 4096 characters."
  (+test-telegram-crew
    (let* ((long (string-join (make-list 30 "a long title") " "))
           (returns (cl-loop for n from 1 to 30
                             collect (list (+test-crew-pulse--sent-back-time) (format "doom-r%d" n) long "reviewer" "builder")))
           (costs (cl-loop for n from 1 to 10 collect (list (format "doom-c%d" n) long 1000 1.0 '("ada"))))
           (whole (+my/telegram-crew-pulse-text 'cost (+test-crew-pulse--figures :costs (seq-take costs 2))))
           (cut (+my/telegram-crew-pulse-text 'cost (+test-crew-pulse--figures :costs costs :returns returns))))
      (should (string-search long whole))
      (should-not (string-search long cut))
      (should (string-match-p "🔵 a long title a long title [a-z ]+…\n2\\. " cut))
      (should (< (length cut) 4096))
      (should (string-search "\n… and 20 more" cut)))))

(ert-deftest telegram-crew-pulse/words ()
  "Times as the pulse says them; a day's bar from none (▁) to the most
\(█); a message too long, its last lines left out."
  (should (equal (mapcar #'+my/telegram-crew-pulse--duration '(20 900 3840 32400 183600))
                 '("&lt;1m" "15m" "1h 4m" "9h" "2d 3h")))
  (should (equal (+my/telegram-crew-pulse--estimate 4320) "~1h 10m"))
  (should (equal (+my/telegram-crew-pulse--bars '(0 1 7 14)) "▁▂▅█"))
  (should (equal (+my/telegram-crew-pulse--bars '(0 0 0)) "▁▁▁"))
  (let ((fit (+my/telegram-crew-pulse--fit (mapconcat (lambda (n) (format "line %d of a long message" n))
                                                     (number-sequence 1 400) "\n"))))
    (should (< (length fit) 3800))
    (should (string-match-p "\nline [0-9]+ of a long message\n…\\'" fit))))

;; ====== THE TOPIC ======

(ert-deftest telegram-crew-pulse/linked-a-topic-three-messages ()
  "Linked: a Pulse topic, its icon 📈, kept with the link; Now, Flow by
role and Cost in that order, no notification, never pinned, saying you're
at Emacs; at Emacs, a change edits none."
  (+test-crew-pulse--crew
    (+test-telegram-crew-link)
    (+test-crew-pulse--posted "now" "flow" "cost")
    (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (+test-crew-pulse--topic-made))
                   '("5350305691942788490")))
    (let ((posts (+test-crew-pulse--posts)))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (mapcar #'+test-crew-pulse--id '("now" "flow" "cost"))))
      (should (string-match-p (concat "\\`📈 <b>Now</b>\n\n✅ <b>12</b> closed today[^\0]+ install" +test-crew-pulse--here)
                              (plist-get (nth 0 posts) :text)))
      (should (string-match-p (concat "\\`🔀 <b>Flow by role</b> · 2 roles\n[^\0]+" +test-crew-pulse--here)
                              (plist-get (nth 1 posts) :text)))
      (should (string-match-p (concat "\\`💰 <b>Cost</b>\n[^\0]+" +test-crew-pulse--here)
                              (plist-get (nth 2 posts) :text)))
      (dolist (params posts)
        (should (plist-get params :disable_notification))
        (should (equal (plist-get params :parse_mode) "HTML"))
        (should-not (plist-get params :reply_markup))))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (should (= (length (+test-crew-pulse--topic-made)) 1))
    (setq +test-crew-pulse-figures (+test-crew-pulse--figures :today 13))
    (run-hook-with-args 'agent-workspace-issues-fetched-functions "/proj/" '(:doing nil))
    (+test-telegram-settle 0.5)
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (should (= (length (+test-crew-pulse--posts)) 3))))

(ert-deftest telegram-crew-pulse/no-pulse-yet-topic-alone ()
  "Linked while the crew has no pulse (its app not open): the topic made,
nothing in it; the pulse there, with the next change: posted."
  (+test-crew-pulse--crew
    (setq +test-crew-pulse-app nil)
    (+test-telegram-crew-link)
    (+test-telegram-wait (lambda () (+test-crew-pulse--thread)) "the Pulse topic")
    (+test-telegram-settle 0.3)
    (should-not (+test-crew-pulse--posts))
    (setq +test-crew-pulse-app t)
    (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
    (+test-crew-pulse--posted "now" "flow" "cost")
    (should (= (length (+test-crew-pulse--topic-made)) 1))))

(ert-deftest telegram-crew-pulse/off-no-topic ()
  "`+my/telegram-crew-pulse' nil: no Pulse topic, nothing posted."
  (+test-crew-pulse--crew
    (let ((+my/telegram-crew-pulse nil))
      (+test-telegram-crew-link)
      (run-hook-with-args 'agent-workspace-issues-fetched-functions "/proj/" '(:doing nil))
      (+test-telegram-settle 0.3)
      (should-not (+test-crew-pulse--topic-made))
      (should-not (+test-crew-pulse--thread)))))

(ert-deftest telegram-crew-pulse/away-follows-the-crew ()
  "Away: each brought up to date at once; an agent's state changing
\(ken's hand answered) edits the messages it changes; the same again, no
edit. Back at Emacs: each edited once, saying so; a change after, no
edit."
  (+test-crew-pulse
    (+my/presence-set 'away)
    (should-not (string-match-p +test-crew-pulse--here (plist-get (+test-crew-pulse--edited "now" 1) :text)))
    (+test-crew-pulse--edited "flow" 1)
    (+test-crew-pulse--edited "cost" 1)
    (let ((ken (+test-telegram-crew-agent "ken")))
      (setq +test-crew-pulse-figures (+test-crew-pulse--figures :hand 0 :raised nil :you '(:hands 0 :longest nil)))
      (plist-put ken :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'hand 'working)
      (should (string-match-p "✋ 0 with a hand raised[^\0]+\n\n✋ Nothing waits on you\\.\\'"
                              (plist-get (+test-crew-pulse--edited "now" 2) :text)))
      (+test-telegram-settle 0.6)
      ;; Flow and Cost didn't change: not edited.
      (should (= (length (+test-crew-pulse--edits "flow")) 1))
      (should (= (length (+test-crew-pulse--edits "cost")) 1))
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'working 'working)
      (+test-telegram-settle 0.6)
      (should (= (length (+test-crew-pulse--edits "now")) 2))
      (+my/presence-set 'here)
      (should (string-match-p +test-crew-pulse--here (plist-get (+test-crew-pulse--edited "now" 3) :text)))
      (should (string-match-p +test-crew-pulse--here (plist-get (+test-crew-pulse--edited "flow" 2) :text)))
      (should (string-match-p +test-crew-pulse--here (plist-get (+test-crew-pulse--edited "cost" 2) :text)))
      (setq +test-crew-pulse-figures (+test-crew-pulse--figures :today 20))
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'working 'desk)
      (+test-telegram-settle 0.6)
      (should (= (length (+test-crew-pulse--edits "now")) 3))
      ;; Away again: brought up to date at once.
      (+my/presence-set 'away)
      (should (string-match-p "\\`📈 <b>Now</b>\n\n✅ <b>20</b> closed today"
                              (plist-get (+test-crew-pulse--edited "now" 4) :text)))
      (should (= (length (+test-crew-pulse--posts)) 3)))))

(ert-deftest telegram-crew-pulse/crew-closed-then-back ()
  "The crew closing: each message says so, the topic closed after them.
Back: reopened, the same messages brought up to date."
  (+test-crew-pulse
    (let ((thread (+test-crew-pulse--thread))
          (ids (mapcar #'+test-crew-pulse--id '("now" "flow" "cost"))))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "closeForumTopic")))
                           "the Pulse topic closed")
      (dolist (key '("now" "flow" "cost"))
        (should (string-match-p "\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'"
                                (plist-get (+test-crew-pulse--edited key 1) :text))))
      (should (plist-get (+my/telegram-group-listing "/proj/" :pulse) :closed))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (dolist (key '("now" "flow" "cost"))
        (should (string-match-p +test-crew-pulse--here (plist-get (+test-crew-pulse--edited key 2) :text))))
      (should-not (plist-get (+my/telegram-group-listing "/proj/" :pulse) :closed))
      (should (equal (mapcar #'+test-crew-pulse--id '("now" "flow" "cost")) ids))
      (should (= (length (+test-crew-pulse--posts)) 3)))))

(ert-deftest telegram-crew-pulse/a-message-deleted-posted-again ()
  "A message deleted in Telegram (its edit not found): posted again, kept."
  (+test-crew-pulse
    (let ((id (+test-crew-pulse--id "cost")))
      (push (cons +test-crew-pulse--group id) +test-telegram-bot-deleted)
      (+my/presence-set 'away)
      (+test-telegram-wait (lambda () (= (length (+test-crew-pulse--posts)) 4)) "posted again")
      (should-not (equal (+test-crew-pulse--id "cost") id))
      (should (string-prefix-p "💰 <b>Cost</b>" (plist-get (car (last (+test-crew-pulse--posts))) :text))))))

(ert-deftest telegram-crew-pulse/bot-started-a-group-linked-before ()
  "The bot started (Emacs started again), its crew linked before the topic
was on: the topic made, the three messages posted."
  (+test-crew-pulse--crew
    (let ((+my/telegram-crew-pulse nil))
      (+test-telegram-crew-link)
      (+test-telegram-settle 0.2))
    (should-not (+test-crew-pulse--topic-made))
    (run-hooks '+my/telegram-bot-started-functions)
    (+test-crew-pulse--posted "now" "flow" "cost")
    (should (= (length (+test-crew-pulse--topic-made)) 1))
    (should (= (length (+test-crew-pulse--posts)) 3))))

;; ====== /PULSE ======

(ert-deftest telegram-crew-pulse/pulse-command-in-the-group ()
  "/pulse anywhere in the group, at Emacs too: the pulse now, new messages
where it was sent, the first a reply to it, headed by the crew's name; no
pulse, why."
  (+test-crew-pulse
    (let* ((asked (+test-telegram-bot-message "/pulse" :chat +test-telegram-group))
           (first (+test-crew-pulse--wait-said "\\`<b>crew · proj</b> · pulse at [0-9:]+\n\n📈 <b>Now</b>\n")))
      (should-not (plist-get first :message_thread_id))
      (should (equal (plist-get (plist-get first :reply_parameters) :message_id)
                     (plist-get (plist-get asked :message) :message_id)))
      (should-not (string-match-p "not updated since" (plist-get first :text)))
      (should-not (plist-get (+test-crew-pulse--wait-said "\\`🔀 <b>Flow by role</b>") :reply_parameters))
      (should-not (plist-get (+test-crew-pulse--wait-said "\\`💰 <b>Cost</b>") :reply_parameters)))
    (+test-telegram-bot-message "/pulse@stand_in_emacs_bot" :chat +test-telegram-group
                                :thread (+test-telegram-crew-thread "ada"))
    (+test-crew-pulse--wait-said "\\`💰 <b>Cost</b>" +test-crew-pulse--group (+test-telegram-crew-thread "ada"))
    (setq +test-crew-pulse-app nil)
    (+test-telegram-bot-message "/pulse" :chat +test-telegram-group)
    (+test-crew-pulse--wait-said "\\`No pulse for crew · proj: its app isn't open in Emacs\\.\\'")
    ;; The topic's own messages: none more.
    (should (= (length (+test-crew-pulse--posts)) 3))))

(ert-deftest telegram-crew-pulse/pulse-command-in-the-bots-chat ()
  "/pulse in your chat with the bot: each linked crew's pulse there; none
linked, said."
  (+test-crew-pulse--crew
    (+test-telegram-bot-message "/pulse")
    (+test-telegram-wait (lambda () (string-prefix-p "No crew of yours is linked to a group"
                                                     (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                         "none linked, said")
    (+test-telegram-crew-link)
    (let ((asked (+test-telegram-bot-message "/pulse")))
      (let ((first (+test-crew-pulse--wait-said "\\`<b>crew · proj</b> · pulse at" (+my/telegram-bot-chat))))
        (should (equal (plist-get (plist-get first :reply_parameters) :message_id)
                       (plist-get (plist-get asked :message) :message_id))))
      (+test-crew-pulse--wait-said "\\`🔀 <b>Flow by role</b>" (+my/telegram-bot-chat))
      (+test-crew-pulse--wait-said "\\`💰 <b>Cost</b>" (+my/telegram-bot-chat)))))

(ert-deftest telegram-crew-pulse/written-there ()
  "In the Pulse topic: #name to that agent; anything else, how to see the
pulse."
  (+test-crew-pulse
    (+test-telegram-bot-message "#ada build it" :chat +test-telegram-group :thread (+test-crew-pulse--thread))
    (+test-telegram-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done))
                   '(("ada" "[Telegram] build it"))))
    (+test-telegram-bot-message "how are we doing?" :chat +test-telegram-group :thread (+test-crew-pulse--thread))
    (+test-crew-pulse--wait-said "\\`This topic is the crew's pulse: /pulse sends it now"
                                 +test-crew-pulse--group (+test-crew-pulse--thread))))

;; ====== ITS FIGURES ======

(ert-deftest telegram-crew-pulse/figures-the-log-without-the-pane ()
  "The pulse's own figures, worked out now; its pane not shown (no log's
figures in them), the crew's log's worked out for the topic; shown, the
pulse's kept. The project's prefix with them. No pulse: nil, and why."
  (+test-telegram-crew
    (let* ((shown nil)
           (asked nil)
           (app t)
           (log '(:usage (:today (5 . 1.0)))))
      (dlet ((agent-workspace-pulse t))
        (cl-letf (((symbol-function 'agent-workspace--app) (lambda (_project) app))
                  ((symbol-function 'agent-workspace--pulse-inputs)
                   (lambda (project)
                     (list :project project :now 1000.0 :agents +test-telegram-crew-agents
                           :data '(:prefix "doom-") :log (and shown '(:usage pane)))))
                  ((symbol-function 'agent-workspace--log-figures-of)
                   (lambda (project now crew) (push (list project now crew) asked) log))
                  ((symbol-function 'agent-workspace--pulse-figures)
                   (lambda (project inputs) (list :of project :log (plist-get inputs :log)))))
          (should (equal (+my/telegram-crew-pulse--figures "/proj/") (list :prefix "doom-" :of "/proj/" :log log)))
          (should (equal asked '(("/proj/" 1000.0 ("ada" "ken")))))
          (setq shown t)
          (should (equal (plist-get (+my/telegram-crew-pulse--figures "/proj/") :log) '(:usage pane)))
          (should (= (length asked) 1))
          (setq app nil)
          (should-not (+my/telegram-crew-pulse--figures "/proj/"))
          (should (equal (+my/telegram-crew-pulse--missing "/proj/") "its app isn't open in Emacs"))
          (should (equal (+my/telegram-crew-pulse--missing "/other/") "its crew isn't open in Emacs")))))))

(defvar +test-crew-pulse-bd nil "bd's runs for the histories: (ID . CALLBACK), the latest first.")

(ert-deftest telegram-crew-pulse/histories-read-in-the-background ()
  "bd's histories the pulse reads for its pane, read for the topic while
its pane isn't: those not read since they last changed, 3 at once, kept
with the pulse's (one no longer to read forgotten); all in, the messages
brought up to date, unless none came in (bd failing). Its pane shown, or
one reading already: none. The crew closing: stopped."
  (+test-telegram-crew
    (let ((pane (generate-new-buffer " *pulse*"))
          (+test-crew-pulse-bd nil)
          (shown nil)
          (updated nil))
      (unwind-protect
          (dlet ((agent-workspace-pulse t)
                 (agent-workspace--pulse-at-once 3)
                 (agent-workspace--pulse-week 7))
            (with-current-buffer pane
              (setq-local agent-workspace--pulse-closed '((:id "doom-c1")))
              (setq-local agent-workspace--pulse-reading nil)
              (setq-local agent-workspace--pulse-history (make-hash-table :test #'equal))
              (puthash "doom-r1" '(:updated "t1") agent-workspace--pulse-history)
              (puthash "doom-gone" '(:updated "t0") agent-workspace--pulse-history))
            (cl-letf (((symbol-function 'agent-workspace--pulse-figures) #'ignore)
                      ((symbol-function 'agent-workspace--app) (lambda (_project) t))
                      ((symbol-function 'agent-workspace--pulse-shown) (lambda (_project) shown))
                      ((symbol-function 'agent-workspace--issues-data) (lambda (_project) '(:ready nil)))
                      ((symbol-function 'agent-workspace--pulse-buffer) (lambda (_project) pane))
                      ((symbol-function 'agent-workspace--pulse-to-read)
                       (lambda (_project closed _data since)
                         (should (equal closed '((:id "doom-c1"))))
                         (should (< (- (float-time) since) (* 8 86400)))
                         '(("doom-r1" . "t1") ("doom-r2" . "t2") ("doom-c1" . "t3") ("doom-c2" . "t4") ("doom-o1" . "t5"))))
                      ((symbol-function 'agent-workspace--bd)
                       (lambda (_dir args callback)
                         (let ((process (start-process "test-pulse-bd" nil "sleep" "30")))
                           (push (list (nth 1 args) callback process) +test-crew-pulse-bd)
                           process)))
                      ((symbol-function 'agent-workspace--pulse-returns) (lambda (_project json) (list :returns json)))
                      ((symbol-function 'agent-workspace--pulse-readiness) (lambda (json) (list :ready json)))
                      ((symbol-function '+my/telegram-crew-pulse--update) (lambda (project &rest _) (push project updated))))
              (setq shown t)
              (+my/telegram-crew-pulse--read "/proj/")
              (should-not +test-crew-pulse-bd)
              (setq shown nil)
              (+my/telegram-crew-pulse--read "/proj/")
              ;; r1 read already: the others, 3 at once.
              (should (equal (mapcar #'car (reverse +test-crew-pulse-bd)) '("doom-r2" "doom-c1" "doom-c2")))
              (should (+my/telegram-crew-pulse--reading-p "/proj/"))
              (should-not (gethash "doom-gone" (buffer-local-value 'agent-workspace--pulse-history pane)))
              ;; Asked again meanwhile: none more.
              (+my/telegram-crew-pulse--read "/proj/")
              (should (= (length +test-crew-pulse-bd) 3))
              ;; Each answered as bd's process ends; c1's failing.
              (dolist (run (reverse +test-crew-pulse-bd))
                (delete-process (nth 2 run))
                (funcall (nth 1 run) (if (equal (car run) "doom-c1") 'error (list (car run)))))
              (should (equal (car (car +test-crew-pulse-bd)) "doom-o1"))
              (should-not updated)
              (delete-process (nth 2 (car +test-crew-pulse-bd)))
              (funcall (nth 1 (car +test-crew-pulse-bd)) (list "doom-o1"))
              (should (equal updated '("/proj/")))
              (should-not (+my/telegram-crew-pulse--reading-p "/proj/"))
              (let ((table (buffer-local-value 'agent-workspace--pulse-history pane)))
                (should (equal (gethash "doom-r2" table) '(:updated "t2" :returns (:returns ("doom-r2"))
                                                                    :ready (:ready ("doom-r2")))))
                (should (equal (plist-get (gethash "doom-o1" table) :updated) "t5"))
                (should (equal (gethash "doom-r1" table) '(:updated "t1")))
                ;; bd failing: not kept, read again next time.
                (should-not (gethash "doom-c1" table)))
              ;; Read again: bd failing again, the messages left as they
              ;; are (else each update would read it again).
              (+my/telegram-crew-pulse--read "/proj/")
              (should (equal (car (car +test-crew-pulse-bd)) "doom-c1"))
              (should (= (length +test-crew-pulse-bd) 5))
              (delete-process (nth 2 (car +test-crew-pulse-bd)))
              (funcall (nth 1 (car +test-crew-pulse-bd)) 'error)
              (should-not (+my/telegram-crew-pulse--reading-p "/proj/"))
              (should (equal updated '("/proj/")))
              ;; The crew closing: its reading stopped, its bd too.
              (+my/telegram-crew-pulse--read "/proj/")
              (let ((process (nth 2 (car +test-crew-pulse-bd))))
                (should (process-live-p process))
                (+my/telegram-crew-pulse--closing-h "/proj/")
                (should-not (+my/telegram-crew-pulse--reading-p "/proj/"))
                (should-not (process-live-p process)))))
        (+my/telegram-crew-pulse--stop-reading)
        (dolist (run +test-crew-pulse-bd)
          (when (process-live-p (nth 2 run)) (delete-process (nth 2 run))))
        (kill-buffer pane))
      (should-not (+my/telegram-crew-pulse--reading-p "/proj/")))))
