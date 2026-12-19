;;; tests/unit/test-telegram-crew-monitors.el -*- lexical-binding: t; -*-
;; config/telegram/crew-monitors.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its monitors stood in for, its group linked:
;; a Monitors topic only with monitors, its icon 👀 (one made before given it
;; as the bot starts), a message per monitor (its name and status, when, do,
;; its last firing, next), posted without a notification, its buttons with
;; it, never pinned. Its text for each status and outcome. At Emacs: saying
;; so, not edited. Away: a firing or a pause edits its message, stamped;
;; nothing changed no edit; batched. Back: each edited once, saying you're
;; at Emacs; away again, brought up to date. Its stamp: no change since
;; its text last changed (its day if not today), kept as you come and go
;; and its crew closes and is back. A monitor added: its message;
;; removed, deleted. A temporary one: ⏳, its end and its maker; ended,
;; its message says why, its buttons gone, deleted a while later (kept
;; through its crew opening and closing and Emacs restarting; made again
;; meanwhile, its again). Emacs restarted: the same messages edited, those
;; of monitors gone deleted. The crew closed (an edit on its way too): said,
;; the topic closed; back, reopened. Written there: #name to that agent.
;; Its buttons, what each did in the press's popup, nothing posted in the
;; topic: Pause and Resume (its message edited at once, at Emacs too), Run
;; now (Run or Cancel first on its message; not on, why), Firings (in its
;; message: pending and logged, the newest first, at most 10; hidden by a
;; second press, or its first update minutes later); each in the room from
;; Telegram; after Emacs restarted too; a monitor gone, its crew closed or
;; its group unlinked, said.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-monitors--group (plist-get +test-telegram-group :id))

(defvar +test-crew-monitors nil "The stand-in crew's monitors' statuses, in order.")

(defvar +test-crew-monitors-log nil
  "The stand-in crew's log's entries, the newest first.")

(defvar +test-crew-monitors-pending nil
  "The stand-in monitors' firings waiting for their outcome: (NAME
FIRING...) each.")

(defvar +test-crew-monitors-refuse nil
  "Non-nil: firing a monitor that's on refused with this, as when no agent
is in its event.")

(defun +test-crew-monitors--status (name &rest props)
  "A monitor NAME's status, as `agent-workspace-monitors' gives it: on,
stalled 20m, sending, 3 tries; PROPS over it."
  (let ((status (list :name name :file (format "/proj/.agent-workspace/monitors/%s.el" name) :project "/proj/"
                      :status 'on :why nil :trusted t :paused nil
                      :when '(:stalled 20) :do '(:send "You've shown no progress: say why.")
                      :tries 3 :cooldown 15 :then '(:tell-user)
                      :when-text "stalled 20m" :do-text "send: You've shown no progress: say why."
                      :last nil :next nil :warnings nil)))
    (while props
      (setq status (plist-put status (pop props) (pop props))))
    status))

(defmacro +test-crew-monitors--crew (&rest body)
  "BODY on the stand-in crew with two monitors, unstick (stalled 20m) and
standup (daily at 09:00), the Monitors topic on (edits a short interval
apart), you here (the listings' presence hook alone); its group not
linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions (list #'+my/telegram-crew-listing--presence-h))
           (+my/telegram-crew-monitors t)
           (+my/telegram-crew-monitors-interval 0.3)
           (+test-crew-monitors
            (list (+test-crew-monitors--status "unstick")
                  (+test-crew-monitors--status "standup" :when '(:daily "09:00") :when-text "daily at 09:00"
                                               :do '(:send "Say what you did." :to "#all") :tries 1
                                               :do-text "send to #all: Say what you did."))))
       (+my/presence-set 'here)
       (cl-letf (((symbol-function 'agent-workspace-monitors)
                  (lambda (&optional project)
                    (and (equal project "/proj/") (mapcar #'copy-sequence +test-crew-monitors))))
                 ((symbol-function 'agent-workspace-monitor-pause)
                  (lambda (project name) (+test-crew-monitors--pause project name t)))
                 ((symbol-function 'agent-workspace-monitor-resume)
                  (lambda (project name) (+test-crew-monitors--pause project name nil)))
                 ((symbol-function 'agent-workspace-monitor-fire) #'+test-crew-monitors--fire)
                 ((symbol-function 'agent-workspace-log-entries)
                  (lambda (project) (and (equal project "/proj/") +test-crew-monitors-log)))
                 ((symbol-function 'agent-workspace--monitor-get)
                  (lambda (project name)
                    (and (equal project "/proj/")
                         (seq-find (lambda (status) (equal (plist-get status :name) name)) +test-crew-monitors)
                         name)))
                 ((symbol-function 'agent-workspace--monitors-pending)
                  (lambda (name) (cdr (assoc name +test-crew-monitors-pending)))))
         (setq +test-crew-monitors-log nil
               +test-crew-monitors-pending nil
               +test-crew-monitors-refuse nil
               +my/telegram-crew-monitors--asking nil
               +my/telegram-crew-monitors--showing nil)
         (unwind-protect (progn ,@body)
           (let ((+my/presence-change-functions nil))
             (+my/presence-set 'here)))))))

(defmacro +test-crew-monitors (&rest body)
  "BODY as `+test-crew-monitors--crew', its group linked: each monitor's
message posted."
  (declare (indent 0))
  `(+test-crew-monitors--crew
     (+test-telegram-crew-link)
     (+test-crew-monitors--posted "unstick" "standup")
     ,@body))

(defun +test-crew-monitors--thread ()
  "The Monitors topic's thread, as kept."
  (plist-get (+my/telegram-group-monitors "/proj/") :thread))

(defun +test-crew-monitors--kept (name)
  "Monitor NAME's message, as kept: (:id :text :footer)."
  (cdr (assoc name (plist-get (+my/telegram-group-monitors "/proj/") :messages))))

(defun +test-crew-monitors--id (name)
  (plist-get (+test-crew-monitors--kept name) :id))

(defun +test-crew-monitors--posted (&rest names)
  "Wait until each monitor of NAMES has its message."
  (dolist (name names)
    (+test-telegram-wait (lambda () (+test-crew-monitors--id name)) (format "%s's message" name))))

(defun +test-crew-monitors--posts ()
  "The messages posted in the Monitors topic: their params, oldest first."
  (+test-telegram-bot-sent-to +test-crew-monitors--group (+test-crew-monitors--thread)))

(defun +test-crew-monitors--edits (name &optional id)
  "The edits of monitor NAME's message (ID, else its kept one's): their
params, oldest first."
  (let ((id (or id (+test-crew-monitors--id name))))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-monitors--group)
                                      (equal (plist-get params :message_id) id)))
                (+test-telegram-bot-calls-of "editMessageText"))))

(defun +test-crew-monitors--edited (name count)
  "Wait until monitor NAME's message has COUNT edits: the last one's params."
  (+test-telegram-wait (lambda () (>= (length (+test-crew-monitors--edits name)) count))
                       (format "%s's message edited %d times" name count))
  (car (last (+test-crew-monitors--edits name))))

(defun +test-crew-monitors--set (name &rest props)
  "Monitor NAME's PROPS set, as agent-workspace does: its change told."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) +test-crew-monitors)))
    (while props
      (plist-put status (pop props) (pop props)))
    (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status))))

(defun +test-crew-monitors--pause (project name pause)
  "Monitor NAME of PROJECT paused (PAUSE) or resumed, as agent-workspace
does: kept, its change told. Its file gone: refused."
  (unless (seq-find (lambda (status) (equal (plist-get status :name) name)) +test-crew-monitors)
    (user-error "No monitor %s in .agent-workspace/monitors/" name))
  (push (list (if pause 'pause 'resume) project name) +test-telegram-crew-done)
  (+test-crew-monitors--set name :paused (and pause t) :status (if pause 'paused 'on)))

(defun +test-crew-monitors--fire (project name)
  "Monitor NAME of PROJECT fired now, as agent-workspace does: not on, or
`+test-crew-monitors-refuse', refused; else ada sent a message, its
outcome waiting, its next try in 15m, its change told. How many times."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) +test-crew-monitors)))
    (unless (eq (plist-get status :status) 'on)
      (user-error "Monitor %s doesn't run" name))
    (when +test-crew-monitors-refuse
      (user-error "%s" +test-crew-monitors-refuse))
    (push (list 'fire project name) +test-telegram-crew-done)
    (push (list :time (float-time) :agent "ada" :try 1 :did "sent ada: Say why." :outcome nil :by-you t)
          (alist-get name +test-crew-monitors-pending nil nil #'equal))
    (+test-crew-monitors--set name :next (+ (float-time) 900))
    1))

(defun +test-crew-monitors--done (what)
  "What the stand-in crew was asked of its monitors, WHAT (pause, resume,
fire): (PROJECT NAME) each, oldest first."
  (reverse (mapcar #'cdr (seq-filter (lambda (done) (eq (car done) what)) +test-telegram-crew-done))))

(defun +test-crew-monitors--room ()
  "The entries posted in the stand-in crew's room, oldest first."
  (reverse (mapcar #'cdr (seq-filter (lambda (done) (eq (car done) 'room)) +test-telegram-crew-done))))

(defun +test-crew-monitors--answer ()
  "Wait until the last button pressed is answered: its popup's text (nil:
none)."
  (let* ((id (format "cb%d" +test-telegram-bot--update-id))
         (answer (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                      (+test-telegram-bot-calls-of "answerCallbackQuery")))))
    (+test-telegram-wait answer "the press answered")
    (plist-get (funcall answer) :text)))

(defun +test-crew-monitors--press (name action &optional data)
  "Press ACTION's button (mon:ACTION:NAME, or DATA) on monitor NAME's
message, in the Monitors topic: the popup the press was answered with
\(nil: none)."
  (+test-telegram-bot-press (or data (format "mon:%s:%s" action name)) (+test-crew-monitors--id name)
                            :chat +test-telegram-group :thread (+test-crew-monitors--thread))
  (+test-crew-monitors--answer))

(defun +test-crew-monitors--said ()
  "What the bot said in the Monitors topic besides the monitors' messages:
their texts, oldest first."
  (let ((ids (mapcar (lambda (message) (plist-get (cdr message) :id))
                     (plist-get (+my/telegram-group-monitors "/proj/") :messages))))
    (mapcar (lambda (params) (plist-get params :text))
            (seq-remove (lambda (params) (member (plist-get params :message_id) ids))
                        (+test-crew-monitors--posts)))))

(defun +test-crew-monitors--wait-said (regexp)
  "Wait until the bot said what REGEXP matches in the Monitors topic: its
text."
  (+test-telegram-wait (lambda () (seq-find (lambda (said) (string-match-p regexp said)) (+test-crew-monitors--said)))
                       regexp))

(defun +test-crew-monitors--labels (markup)
  "MARKUP's buttons, row after row: a list of (LABEL . DATA) each."
  (mapcar (lambda (row)
            (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data))) row))
          (plist-get markup :inline_keyboard)))

(defun +test-crew-monitors--buttons (name &optional paused shown)
  "Monitor NAME's message's buttons, as `+test-crew-monitors--labels' says
them: PAUSED, Resume; else Pause; and Run now, in a row, then SHOWN (its
firings), Hide firings; else Firings (two in a row at most: their labels
shown in full on a phone)."
  (list (list (if paused
                  (cons "▶️ Resume" (format "mon:resume:%s" name))
                (cons "⏸ Pause" (format "mon:pause:%s" name)))
              (cons "⚡ Run now" (format "mon:fire:%s" name)))
        (list (if shown
                  (cons "🕘 Hide firings" (format "mon:hide:%s" name))
                (cons "🕘 Firings" (format "mon:firings:%s" name))))))

(defun +test-crew-monitors--asking (name)
  "Monitor NAME's message's buttons while Run now asks, as `+test-crew-
monitors--labels' says them: Run and Cancel, in one row."
  (list (list (cons "⚡ Run" (format "mon:run:%s" name))
              (cons "Cancel" (format "mon:cancel:%s" name)))))

(defun +test-crew-monitors--markups (name count)
  "Wait until monitor NAME's message's buttons were set COUNT times alone
\(editMessageReplyMarkup): the last one's, as `+test-crew-monitors--
labels' says them."
  (let ((id (+test-crew-monitors--id name)))
    (+test-telegram-wait (lambda () (>= (length (+test-crew-monitors--markup-calls id)) count))
                         (format "%s's buttons set %d times" name count))
    (+test-crew-monitors--labels (plist-get (car (last (+test-crew-monitors--markup-calls id))) :reply_markup))))

(defun +test-crew-monitors--markup-calls (id)
  "The editMessageReplyMarkup calls on message ID: their params, oldest
first."
  (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-monitors--group)
                                    (equal (plist-get params :message_id) id)))
              (+test-telegram-bot-calls-of "editMessageReplyMarkup")))

(defun +test-crew-monitors--topic-made ()
  "How many times the Monitors topic was asked for."
  (seq-count (lambda (params) (equal (plist-get params :name) "Monitors"))
             (+test-telegram-bot-calls-of "createForumTopic")))

(defun +test-crew-monitors--at (hours minutes)
  "Today at HOURS:MINUTES, a `float-time'."
  (let ((now (decode-time)))
    (float-time (encode-time (list 0 minutes hours (decoded-time-day now) (decoded-time-month now)
                                   (decoded-time-year now))))))

(defconst +test-crew-monitors--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

(defconst +test-crew-monitors--stamp
  "\n\n<i>no change since [0-9][0-9]:[0-9][0-9]</i>\\'"
  "How a message ends while you're away (a regexp).")

(defun +test-crew-monitors--since (time &optional format)
  "How a message ends while you're away, its text last changed at TIME (a
`float-time'), said as FORMAT (`format-time-string''s, %H:%M): a regexp."
  (concat "\n\n<i>no change since " (regexp-quote (format-time-string (or format "%H:%M") time)) "</i>\\'"))

(defun +test-crew-monitors--changed (name &optional time)
  "When monitor NAME's message's text last changed, as kept. TIME: now
that, as if its text was last sent then."
  (when time
    (+my/telegram-crew-listing-put 'monitors "/proj/" name
                                   (plist-put (copy-sequence (+test-crew-monitors--kept name)) :changed time)))
  (plist-get (+test-crew-monitors--kept name) :changed))

;; ====== ITS TEXT ======

(ert-deftest telegram-crew-monitors/text ()
  "A monitor's message: its name and status, why it isn't on, when and
what it does (its tries), its last firing with its outcome, next."
  (let ((today (+test-crew-monitors--at 8 52))
        (system-time-locale "C"))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--status
                     "unstick" :last (list :time today :agent "linus" :event 'stalled :try 1 :did "sent linus: ..."
                                           :outcome 'moved)
                     :next (+test-crew-monitors--at 9 10)))
                   (concat "⏲ <b>unstick</b> · on\n"
                           "When: an agent stalled 20m · Do: message it (3 tries)\n"
                           "Last: 08:52 → linus, try 1 of 3: linus moved ✓\n"
                           "Next: 09:10")))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--status
                     "nudge" :status 'paused :paused t :when '(:hand 30) :when-text "a hand raised 30m"
                     :do '(:send "Still there?" :to "#lead") :tries 1
                     :last (list :time today :agent "ada" :try 1 :outcome 'still)))
                   (concat "⏸ <b>nudge</b> · paused\n"
                           "When: a hand raised 30m · Do: message #lead\n"
                           "Last: 08:52 → ada: ada didn't move ✗")))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--status
                     "review" :status 'untrusted
                     :why "not trusted yet: M-x agent-workspace-trust-monitor lets it run"
                     :when '(:every 60) :when-text "every 1h"
                     :do '(:workflow "review" :issue it) :do-text "workflow review on its issue" :tries 1
                     :last (list :time (float-time (encode-time (list 0 5 14 2 1 2026))) :did "started review-12"
                                 :outcome 'done)))
                   (concat "🔒 <b>review</b> · not trusted\n"
                           "<i>not trusted yet: M-x agent-workspace-trust-monitor lets it run</i>\n"
                           "When: every 1h · Do: run workflow review on its issue\n"
                           "Last: 2 Jan 14:05: started review-12 ✓")))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--status
                     "<odd>" :when '(:stuck) :when-text "stuck" :do 'function :do-text "its function"
                     :last (list :time today :agent "ken" :try 3 :outcome 'failed :error "no <such> thing")))
                   (concat "⏲ <b>&lt;odd&gt;</b> · on\n"
                           "When: an agent stuck · Do: run its function (3 tries)\n"
                           "Last: 08:52 → ken, try 3 of 3: failed: no &lt;such&gt; thing ✗")))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--status "broken" :status 'refused :why "it calls what waits: sleep-for"
                                                 :when nil :when-text "" :do nil :do-text ""))
                   (concat "⛔ <b>broken</b> · refused\n"
                           "<i>it calls what waits: sleep-for</i>")))))

(defun +test-crew-monitors--temporary (name &rest props)
  "A temporary monitor NAME's status, as `agent-workspace-monitors' gives
it: on, barbara at rest, messaging ada, once, made by ada; PROPS over it."
  (apply #'+test-crew-monitors--status name
         :file (format "/proj/.agent-shell/agent-workspace/monitors/%s.el" name)
         :when '(:agent-rest "barbara") :when-text "barbara at rest"
         :do '(:send "barbara is at rest." :to "ada") :do-text "send to ada: barbara is at rest."
         :tries 1 :then nil
         :temporary t :once t :until nil :made-by "ada" :ends-text "once"
         props))

(ert-deftest telegram-crew-monitors/temporary-text ()
  "A temporary monitor's message: ⏳ and how it ends on its head line (once,
until a time, its day if not today; what agent-workspace says if
neither), who made it (the shell, no agent). Ended: ⌛ and why, its last
firing, no why nor next."
  (let ((system-time-locale "C")
        (last (list :time (+test-crew-monitors--at 18 2) :agent "ada" :try 1
                    :did "sent ada: barbara is at rest." :outcome 'done)))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--temporary "wait-barbara" :until (+test-crew-monitors--at 18 30)
                                                    :ends-text "once, until 18:30"))
                   (concat "⏲ <b>wait-barbara</b> · on · ⏳ once, until 18:30 · made by ada\n"
                           "When: barbara at rest · Do: message ada")))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--temporary "ci" :status 'paused :paused t :once nil
                                                    :until (float-time (encode-time (list 0 5 14 2 1 2026)))
                                                    :made-by nil :when '(:check "make test" :every 5)
                                                    :when-text "check every 5m: make test"
                                                    :do '(:tell-user "CI done.") :do-text "tell you"))
                   (concat "⏸ <b>ci</b> · paused · ⏳ until 2 Jan 14:05 · made by the shell\n"
                           "When: check every 5m: make test · Do: tell you")))
    (should (string-prefix-p "⏲ <b>odd</b> · on · ⏳ once · made by ada\n"
                             (+my/telegram-crew-monitors-text
                              (+test-crew-monitors--temporary "odd" :once nil :ends-text "once"))))
    (should (equal (+my/telegram-crew-monitors-text
                    (+test-crew-monitors--temporary "wait-barbara" :status 'removed :ended "ended: it fired once"
                                                    :why "a reason" :last last :next (+test-crew-monitors--at 18 40)))
                   (concat "⌛ <b>wait-barbara</b> · ended: it fired once · made by ada\n"
                           "When: barbara at rest · Do: message ada\n"
                           "Last: 18:02 → ada: sent ada: barbara is at rest. ✓")))
    (should (string-prefix-p "⌛ <b>wait-barbara</b> · removed by the shell · made by ada\n"
                             (+my/telegram-crew-monitors-text
                              (+test-crew-monitors--temporary "wait-barbara" :status 'removed
                                                              :ended "removed by the shell"))))
    (should-not (string-match-p "⏳\\|made by" (+my/telegram-crew-monitors-text (+test-crew-monitors--status "unstick"))))))

;; ====== LINKED ======

(ert-deftest telegram-crew-monitors/linked-a-topic-a-message-per-monitor ()
  "Linked, you at Emacs: a Monitors topic, kept with the link; in it a
message per monitor, in the crew's order, saying you're at Emacs; its
buttons (Pause, Run now, Firings), no notification, nothing pinned. A
monitor changing meanwhile: no edit."
  (+test-crew-monitors
    (should (= (+test-crew-monitors--topic-made) 1))
    (should (integerp (+test-crew-monitors--thread)))
    (let ((posts (+test-crew-monitors--posts)))
      (should (= (length posts) 2))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup"))))
      (let ((unstick (car posts)))
        (should (string-match-p (concat "\\`⏲ <b>unstick</b> · on\n"
                                        "When: an agent stalled 20m · Do: message it (3 tries)"
                                        +test-crew-monitors--here)
                                (plist-get unstick :text)))
        (should (equal (plist-get unstick :parse_mode) "HTML"))
        (should (plist-get unstick :disable_notification))
        (should (equal (+test-crew-monitors--labels (plist-get unstick :reply_markup))
                       (+test-crew-monitors--buttons "unstick"))))
      (should (string-prefix-p "⏲ <b>standup</b> · on\nWhen: daily at 09:00 · Do: message #all\n"
                               (plist-get (cadr posts) :text))))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (+test-crew-monitors--set "unstick" :status 'paused :paused t)
    (+test-telegram-settle 0.5)
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (should (= (length (+test-crew-monitors--posts)) 2))))

(ert-deftest telegram-crew-monitors/no-monitors-no-topic ()
  "A crew without monitors: no Monitors topic. Off: none either, monitors
or not."
  (+test-crew-monitors--crew
    (setq +test-crew-monitors nil)
    (+test-telegram-crew-link)
    (+test-telegram-settle 0.3)
    (should (= (+test-crew-monitors--topic-made) 0))
    (should-not (+my/telegram-group-monitors "/proj/")))
  (+test-crew-monitors--crew
    (let ((+my/telegram-crew-monitors nil))
      (+test-telegram-crew-link)
      (+test-crew-monitors--set "unstick" :next (float-time))
      (+test-telegram-settle 0.3)
      (should (= (+test-crew-monitors--topic-made) 0))
      (should-not (+my/telegram-group-monitors "/proj/")))))

(ert-deftest telegram-crew-monitors/its-icon ()
  "The Monitors topic made with its icon, 👀, kept with the link. One made
before it had an icon: given 👀 alone as the bot starts (you at Emacs),
the same topic and messages, none edited, kept; not given it again."
  (+test-crew-monitors
    (let ((icon "5357121491508928442")
          (thread (+test-crew-monitors--thread))
          (ids (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")))
          (icons (lambda () (seq-filter (lambda (params) (equal (plist-get params :message_thread_id)
                                                                (+test-crew-monitors--thread)))
                                        (+test-telegram-bot-calls-of "editForumTopic")))))
      (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id))
                             (seq-filter (lambda (params) (equal (plist-get params :name) "Monitors"))
                                         (+test-telegram-bot-calls-of "createForumTopic")))
                     (list icon)))
      (should (equal (plist-get (+my/telegram-group-monitors "/proj/") :icon) icon))
      (should-not (funcall icons))
      (let ((kept (+my/telegram-group-monitors "/proj/")))
        (+my/telegram-group-set-listing "/proj/" :monitors
                                        (list :thread thread :messages (plist-get kept :messages))))
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (+test-telegram-wait (lambda () (plist-get (+my/telegram-group-monitors "/proj/") :icon)) "its icon kept")
      (should (equal (funcall icons)
                     (list (list :chat_id +test-crew-monitors--group :message_thread_id thread
                                 :icon_custom_emoji_id icon))))
      (should (equal (plist-get (+my/telegram-group-monitors "/proj/") :icon) icon))
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (+test-telegram-settle 0.4)
      (should (= (length (funcall icons)) 1))
      (should-not (+test-telegram-bot-calls-of "editMessageText"))
      (should (equal (+test-crew-monitors--thread) thread))
      (should (equal (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")) ids))
      (should (= (+test-crew-monitors--topic-made) 1))
      (should (= (length (+test-crew-monitors--posts)) 2)))))

;; ====== WHILE YOU'RE AWAY ======

(ert-deftest telegram-crew-monitors/away-a-firing-or-a-pause-edits-its-message ()
  "Away: each message brought up to date at once, stamped. A firing (its
outcome known, its next try) edits its monitor's message alone; a pause
too; told again unchanged, no edit."
  (+test-crew-monitors
    (+my/presence-set 'away)
    (should (string-match-p (concat "\\`⏲ <b>unstick</b> · on\nWhen: [^\n]+" +test-crew-monitors--stamp)
                            (plist-get (+test-crew-monitors--edited "unstick" 1) :text)))
    (+test-crew-monitors--edited "standup" 1)
    (+test-crew-monitors--set "unstick"
                              :last (list :time (+test-crew-monitors--at 8 52) :agent "linus" :try 1 :outcome 'moved)
                              :next (+test-crew-monitors--at 9 10))
    (let ((unstick (+test-crew-monitors--edited "unstick" 2)))
      (should (string-match-p (concat "\nLast: 08:52 → linus, try 1 of 3: linus moved ✓\nNext: 09:10"
                                      +test-crew-monitors--stamp)
                              (plist-get unstick :text)))
      (should (equal (+test-crew-monitors--labels (plist-get unstick :reply_markup))
                     (+test-crew-monitors--buttons "unstick")))
      (should-not (plist-get unstick :disable_notification)))
    (+test-crew-monitors--set "unstick")
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-monitors--edits "unstick")) 2))
    (+test-crew-monitors--set "unstick" :status 'paused :paused t :next nil)
    (let ((paused (+test-crew-monitors--edited "unstick" 3)))
      (should (string-prefix-p "⏸ <b>unstick</b> · paused\n" (plist-get paused :text)))
      (should (equal (+test-crew-monitors--labels (plist-get paused :reply_markup))
                     (+test-crew-monitors--buttons "unstick" t))))
    (should (= (length (+test-crew-monitors--edits "standup")) 1))
    (should (= (length (+test-crew-monitors--posts)) 2))))

(ert-deftest telegram-crew-monitors/no-change-since-its-text-last-changed ()
  "Away: a message ends with when its text last changed. Unchanged, that
time kept as you're back at Emacs and away again (those edits for its
footer alone); a firing, the time of that change."
  (+test-crew-monitors
    ;; Earlier today, at any hour: 00:05 is still to come till then.
    (let ((posted (+test-crew-monitors--at 0 0)))
      (+test-crew-monitors--changed "unstick" posted)
      (+my/presence-set 'away)
      (should (string-match-p (+test-crew-monitors--since posted)
                              (plist-get (+test-crew-monitors--edited "unstick" 1) :text)))
      (+my/presence-set 'here)
      (should (string-match-p +test-crew-monitors--here (plist-get (+test-crew-monitors--edited "unstick" 2) :text)))
      (+my/presence-set 'away)
      (should (string-match-p (+test-crew-monitors--since posted)
                              (plist-get (+test-crew-monitors--edited "unstick" 3) :text)))
      (+test-telegram-wait (lambda () (eq (plist-get (+test-crew-monitors--kept "unstick") :footer) nil))
                           "unstick's edit kept")
      (should (= (+test-crew-monitors--changed "unstick") posted))
      (let ((fired (float-time)))
        (+test-crew-monitors--set "unstick" :last (list :time (+test-crew-monitors--at 8 52) :agent "linus" :try 1
                                                        :outcome 'moved))
        (let ((edit (+test-crew-monitors--edited "unstick" 4)))
          (+test-telegram-wait (lambda () (> (+test-crew-monitors--changed "unstick") posted)) "unstick's change kept")
          (should (<= fired (+test-crew-monitors--changed "unstick") (float-time)))
          (should (string-match-p (concat "\nLast: 08:52 → linus[^\n]+"
                                          (+test-crew-monitors--since (+test-crew-monitors--changed "unstick")))
                                  (plist-get edit :text))))))))

(ert-deftest telegram-crew-monitors/no-change-since-another-day-its-crew-closed-and-back ()
  "Away: its text last changed another day, its day said too. Its crew
closed and back: that time kept."
  (+test-crew-monitors
    (let ((before (- (float-time) (* 2 24 60 60)))
          (system-time-locale "C"))
      (+test-crew-monitors--changed "unstick" before)
      (+my/presence-set 'away)
      (should (string-match-p (+test-crew-monitors--since before "%-d %b %H:%M")
                              (plist-get (+test-crew-monitors--edited "unstick" 1) :text)))
      (+test-telegram-wait (lambda () (eq (plist-get (+test-crew-monitors--kept "unstick") :footer) nil))
                           "unstick's edit kept")
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (should (string-match-p "its crew is closed in Emacs</i>\\'"
                              (plist-get (+test-crew-monitors--edited "unstick" 2) :text)))
      (should (= (+test-crew-monitors--changed "unstick") before))
      (dolist (status +test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (should (string-match-p (+test-crew-monitors--since before "%-d %b %H:%M")
                              (plist-get (+test-crew-monitors--edited "unstick" 3) :text)))
      (+test-telegram-wait (lambda () (eq (plist-get (+test-crew-monitors--kept "unstick") :footer) nil))
                           "unstick's edit kept")
      (should (= (+test-crew-monitors--changed "unstick") before)))))

(ert-deftest telegram-crew-monitors/batched ()
  "Away: several changes within an interval, one edit showing the latest."
  (+test-crew-monitors
    (+my/presence-set 'away)
    (+test-crew-monitors--edited "unstick" 1)
    (+test-crew-monitors--set "unstick" :next (+test-crew-monitors--at 9 10))
    (+test-crew-monitors--set "unstick" :next (+test-crew-monitors--at 9 20))
    (+test-crew-monitors--set "unstick" :next (+test-crew-monitors--at 9 30))
    (+test-crew-monitors--edited "unstick" 2)
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-monitors--edits "unstick")) 2))
    (should (string-match-p "\nNext: 09:30\n" (plist-get (car (last (+test-crew-monitors--edits "unstick"))) :text)))))

(ert-deftest telegram-crew-monitors/back-at-emacs-then-away-again ()
  "Back at Emacs: each message edited once, as it is then, ending with
\"not updated since HH:MM: you're at Emacs\"; changes after, no edit.
Away again: each brought up to date at once."
  (+test-crew-monitors
    (+my/presence-set 'away)
    (+test-crew-monitors--edited "unstick" 1)
    (+test-crew-monitors--edited "standup" 1)
    (+my/presence-set 'here)
    (should (string-match-p (concat "\\`⏲ <b>unstick</b> · on\nWhen: [^\n]+" +test-crew-monitors--here)
                            (plist-get (+test-crew-monitors--edited "unstick" 2) :text)))
    (+test-crew-monitors--edited "standup" 2)
    (+test-crew-monitors--set "unstick" :status 'paused :paused t)
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-monitors--edits "unstick")) 2))
    (+my/presence-set 'away)
    (should (string-match-p (concat "\\`⏸ <b>unstick</b> · paused\n[^\n]+" +test-crew-monitors--stamp)
                            (plist-get (+test-crew-monitors--edited "unstick" 3) :text)))
    (+test-crew-monitors--edited "standup" 3)
    (should (= (length (+test-crew-monitors--posts)) 2))))

;; ====== THE MONITORS CHANGING ======

(ert-deftest telegram-crew-monitors/a-monitor-added-and-removed ()
  "A monitor added (at Emacs too): its message, at the end. One removed:
its message deleted, forgotten."
  (+test-crew-monitors
    (setq +test-crew-monitors (append +test-crew-monitors
                                      (list (+test-crew-monitors--status "hands" :when '(:hand 30)
                                                                         :when-text "a hand raised 30m"))))
    (+test-crew-monitors--set "hands")
    (+test-crew-monitors--posted "hands")
    (let ((post (car (last (+test-crew-monitors--posts)))))
      (should (string-match-p (concat "\\`⏲ <b>hands</b> · on\nWhen: a hand raised 30m · Do: message it (3 tries)"
                                      +test-crew-monitors--here)
                              (plist-get post :text)))
      (should (plist-get post :disable_notification)))
    (let ((id (+test-crew-monitors--id "unstick"))
          (status (car +test-crew-monitors)))
      (setq +test-crew-monitors (cdr +test-crew-monitors))
      (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (plist-put (copy-sequence status) :status 'removed))
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) id))
                                                (+test-telegram-bot-calls-of "deleteMessage")))
                           "unstick's message deleted")
      (should-not (+test-crew-monitors--kept "unstick"))
      (should (= (length (+test-crew-monitors--posts)) 3)))))

(defun +test-crew-monitors--end (name ended)
  "Temporary monitor NAME ended, ENDED why (\"ended: it fired once\"), as
agent-workspace does: out of the crew, its change told as removed, with
:ended."
  (let ((status (seq-find (lambda (status) (equal (plist-get status :name) name)) +test-crew-monitors)))
    (setq +test-crew-monitors (remq status +test-crew-monitors))
    (run-hook-with-args 'agent-workspace-monitor-functions "/proj/"
                        (plist-put (plist-put (copy-sequence status) :status 'removed) :ended ended))))

(defun +test-crew-monitors--deleted-p (id)
  "Non-nil if message ID was deleted."
  (seq-some (lambda (params) (equal (plist-get params :message_id) id)) (+test-telegram-bot-calls-of "deleteMessage")))

(defun +test-crew-monitors--add-temporary (name)
  "Temporary monitor NAME added to the stand-in crew: its message posted."
  (setq +test-crew-monitors (append +test-crew-monitors (list (+test-crew-monitors--temporary name))))
  (+test-crew-monitors--set name)
  (+test-crew-monitors--posted name))

(ert-deftest telegram-crew-monitors/a-temporary-monitor-ended ()
  "A temporary monitor added: its message marked ⏳, its end and its maker.
Ended (at Emacs too): edited at once to say why and when it's deleted,
its buttons gone; kept meanwhile, through its crew opening (no prune)
and closing (left as it is); deleted then."
  (+test-crew-monitors
    (let ((+my/telegram-crew-monitors-ended-shown 1.5))
      (+test-crew-monitors--add-temporary "wait")
      (should (string-match-p (concat "\\`⏲ <b>wait</b> · on · ⏳ once · made by ada\n"
                                      "When: barbara at rest · Do: message ada" +test-crew-monitors--here)
                              (plist-get (car (last (+test-crew-monitors--posts))) :text)))
      (let ((id (+test-crew-monitors--id "wait")))
        (+test-crew-monitors--end "wait" "ended: it fired once")
        (let ((edit (+test-crew-monitors--edited "wait" 1)))
          (should (string-match-p (concat "\\`⌛ <b>wait</b> · ended: it fired once · made by ada\n"
                                          "When: barbara at rest · Do: message ada\n\n"
                                          "<i>this message is deleted at [0-9][0-9]:[0-9][0-9]</i>\\'")
                                  (plist-get edit :text)))
          (should-not (plist-member edit :reply_markup)))
        (should (> (plist-get (+test-crew-monitors--kept "wait") :ending) (float-time)))
        (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
        (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "closeForumTopic")) "the Monitors topic closed")
        (+test-crew-monitors--edited "unstick" 1)
        (+test-telegram-settle 0.3)
        (should-not (+test-crew-monitors--deleted-p id))
        (should (= (length (+test-crew-monitors--edits "wait")) 1))
        (+test-telegram-wait (lambda () (+test-crew-monitors--deleted-p id)) "wait's message deleted" 3)
        (should-not (+test-crew-monitors--kept "wait"))
        (should (= (length (+test-telegram-bot-calls-of "deleteMessage")) 1))))))

(ert-deftest telegram-crew-monitors/a-temporary-monitor-ended-emacs-restarted ()
  "Emacs started again while an ended monitor's message shows (nothing in
memory): kept until its time, deleted then; one whose time came
meanwhile, deleted at once."
  (+test-crew-monitors
    (let ((+my/telegram-crew-monitors-ended-shown 1.5))
      (+test-crew-monitors--add-temporary "wait")
      (+test-crew-monitors--add-temporary "soon")
      (let ((wait (+test-crew-monitors--id "wait"))
            (soon (+test-crew-monitors--id "soon")))
        (+test-crew-monitors--end "wait" "ended: it fired once")
        (+test-crew-monitors--end "soon" "removed by ada")
        (+test-crew-monitors--edited "wait" 1)
        (+test-crew-monitors--edited "soon" 1)
        (+my/telegram-crew-listing-forget 'monitors)
        (+my/telegram-crew-listing-put 'monitors "/proj/" "soon"
                                       (plist-put (copy-sequence (+test-crew-monitors--kept "soon"))
                                                  :ending (- (float-time) 1)))
        (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
        (should (plist-get (+test-crew-monitors--kept "wait") :ending))
        (run-hook-with-args '+my/telegram-bot-started-functions)
        (+test-telegram-wait (lambda () (+test-crew-monitors--deleted-p soon)) "soon's message deleted")
        (+test-telegram-settle 0.3)
        (should-not (+test-crew-monitors--deleted-p wait))
        (+test-telegram-wait (lambda () (+test-crew-monitors--deleted-p wait)) "wait's message deleted" 3)
        (should-not (+test-crew-monitors--kept "wait"))
        (should (= (length (+test-telegram-bot-calls-of "deleteMessage")) 2))))))

(ert-deftest telegram-crew-monitors/a-temporary-monitor-made-again-before-its-message-goes ()
  "A temporary monitor made again (its name) while its ended message
shows: that message its again, edited back with its buttons, not
deleted."
  (+test-crew-monitors
    (let ((+my/telegram-crew-monitors-ended-shown 1))
      (+test-crew-monitors--add-temporary "wait")
      (let ((id (+test-crew-monitors--id "wait")))
        (+test-crew-monitors--end "wait" "ended: it fired once")
        (+test-crew-monitors--edited "wait" 1)
        (+test-crew-monitors--add-temporary "wait")
        (let ((back (+test-crew-monitors--edited "wait" 2)))
          (should (string-match-p "\\`⏲ <b>wait</b> · on · ⏳ once · made by ada\n" (plist-get back :text)))
          (should (equal (+test-crew-monitors--labels (plist-get back :reply_markup))
                         (+test-crew-monitors--buttons "wait"))))
        (+test-telegram-settle 1.5)
        (should-not (+test-crew-monitors--deleted-p id))
        (should (equal (+test-crew-monitors--id "wait") id))
        (should-not (plist-get (+test-crew-monitors--kept "wait") :ending))
        (should (= (length (+test-crew-monitors--posts)) 3))))))

(ert-deftest telegram-crew-monitors/emacs-restarted-the-same-messages ()
  "Emacs started again (the links read from their file, nothing in
memory): the same messages, a changed one edited, an unchanged one not,
none posted; one whose monitor was removed meanwhile, deleted."
  (+test-crew-monitors
    (setq +test-crew-monitors (append +test-crew-monitors (list (+test-crew-monitors--status "hands"))))
    (+test-crew-monitors--set "hands")
    (+test-crew-monitors--posted "hands")
    (+my/presence-set 'away)
    (dolist (name '("unstick" "standup" "hands"))
      (+test-crew-monitors--edited name 1))
    (let ((ids (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")))
          (hands (+test-crew-monitors--id "hands")))
      (+my/telegram-crew-listing-forget 'monitors)
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (setq +test-crew-monitors (butlast +test-crew-monitors))
      (plist-put (car +test-crew-monitors) :next (+test-crew-monitors--at 9 10))
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (+test-crew-monitors--edited "unstick" 2)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) hands))
                                                (+test-telegram-bot-calls-of "deleteMessage")))
                           "hands' message deleted")
      (+test-telegram-settle 0.5)
      (should (equal (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")) ids))
      (should (= (length (+test-crew-monitors--edits "standup")) 1))
      (should (= (length (+test-crew-monitors--edits "unstick")) 2))
      (should-not (+test-crew-monitors--kept "hands"))
      (should (= (length (+test-crew-monitors--posts)) 3)))))

(ert-deftest telegram-crew-monitors/a-message-with-old-buttons-gets-the-new-ones ()
  "A message kept with other buttons than its monitor's now (sent by an
earlier config: Pause, Run now and Firings in one row), or kept before
its buttons were: as the bot starts (or this file is loaded again), its
buttons alone set, in two rows, its text not edited; kept so, after a
restart too: the next look sends nothing."
  (+test-crew-monitors
    (+my/presence-set 'away)
    (+test-crew-monitors--edited "unstick" 1)
    (+test-crew-monitors--edited "standup" 1)
    (+test-telegram-settle 0.4)
    (let ((unstick (+test-crew-monitors--kept "unstick"))
          (standup (+test-crew-monitors--kept "standup")))
      (+my/telegram-crew-listing-put
       'monitors "/proj/" "unstick"
       (plist-put (copy-sequence unstick) :buttons
                  (list :inline_keyboard
                        (list (mapcar (lambda (button) (list :text (car button) :callback_data (cdr button)))
                                      (list '("⏸ Pause" . "mon:pause:unstick") '("⚡ Run now" . "mon:fire:unstick")
                                            '("🕘 Firings" . "mon:firings:unstick")))))))
      (+my/telegram-crew-listing-put 'monitors "/proj/" "standup"
                                     (list :id (plist-get standup :id) :text (plist-get standup :text)
                                           :footer (plist-get standup :footer))))
    (dotimes (_ 2)
      (+my/telegram-crew-listing-forget 'monitors)
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (run-hook-with-args '+my/telegram-bot-started-functions)
      (should (equal (+test-crew-monitors--markups "unstick" 1) (+test-crew-monitors--buttons "unstick")))
      (should (equal (+test-crew-monitors--markups "standup" 1) (+test-crew-monitors--buttons "standup")))
      (+test-telegram-settle 0.5))
    (dolist (name '("unstick" "standup"))
      (should (= (length (+test-crew-monitors--markup-calls (+test-crew-monitors--id name))) 1))
      (should (= (length (+test-crew-monitors--edits name)) 1)))
    (should (= (length (+test-crew-monitors--posts)) 2))))

(ert-deftest telegram-crew-monitors/removed-while-emacs-wasn-t-running ()
  "A monitor removed while Emacs wasn't running (nothing in memory, the
bot started before its crew opened): its message deleted as its crew
opens; the others kept."
  (+test-crew-monitors
    (setq +test-crew-monitors (append +test-crew-monitors (list (+test-crew-monitors--status "hands"))))
    (+test-crew-monitors--set "hands")
    (+test-crew-monitors--posted "hands")
    (let ((hands (+test-crew-monitors--id "hands"))
          (ids (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup"))))
      (+my/telegram-crew-listing-forget 'monitors)
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (setq +test-crew-monitors (butlast +test-crew-monitors))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_id) hands))
                                                (+test-telegram-bot-calls-of "deleteMessage")))
                           "hands' message deleted")
      (should-not (+test-crew-monitors--kept "hands"))
      (should (equal (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")) ids))
      (should (= (length (+test-telegram-bot-calls-of "deleteMessage")) 1)))))

(ert-deftest telegram-crew-monitors/crew-closed-then-back ()
  "The crew closing: each message says so, its buttons gone (Run or Cancel
asked too); the topic closed after them. Back (its monitors read again):
the topic reopened, the same messages brought up to date, their buttons
as before."
  (+test-crew-monitors
    (let ((thread (+test-crew-monitors--thread))
          (ids (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup"))))
      (+test-crew-monitors--press "unstick" "fire")
      (+test-crew-monitors--markups "unstick" 1)
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "closeForumTopic")))
                           "the Monitors topic closed")
      (should (string-match-p "\\`⏲ <b>unstick</b>[^\0]+\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'"
                              (plist-get (+test-crew-monitors--edited "unstick" 1) :text)))
      (+test-crew-monitors--edited "standup" 1)
      (should (plist-get (+my/telegram-group-monitors "/proj/") :closed))
      (dolist (status +test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (let ((back (+test-crew-monitors--edited "unstick" 2)))
        (should (string-match-p +test-crew-monitors--here (plist-get back :text)))
        (should (equal (+test-crew-monitors--labels (plist-get back :reply_markup))
                       (+test-crew-monitors--buttons "unstick"))))
      (should-not (plist-member (car (+test-crew-monitors--edits "unstick")) :reply_markup))
      (+test-crew-monitors--edited "standup" 2)
      (should-not (plist-get (+my/telegram-group-monitors "/proj/") :closed))
      (should (equal (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")) ids))
      (should (= (length (+test-crew-monitors--posts)) 2)))))

(ert-deftest telegram-crew-monitors/crew-closed-as-an-edit-is-on-its-way ()
  "Away, the crew closing as an edit of a message is on its way: its
answer doesn't undo the message kept as closed; back, edited back."
  (+test-crew-monitors
    (let* ((closing t)
           (+test-telegram-bot-replies
            (list (cons "editMessageText"
                        (lambda (params)
                          (when (and closing (equal (plist-get params :message_id) (+test-crew-monitors--id "unstick")))
                            (setq closing nil)
                            (run-hook-with-args 'agent-workspace-closing-functions "/proj/"))
                          (+test-telegram-bot--answer "editMessageText" params))))))
      (+my/presence-set 'away)
      (should (string-match-p "its crew is closed in Emacs</i>\\'"
                              (plist-get (+test-crew-monitors--edited "unstick" 2) :text)))
      (+test-telegram-settle 0.2)
      (should (eq (plist-get (+test-crew-monitors--kept "unstick") :footer) 'closed))
      (dolist (status +test-crew-monitors)
        (run-hook-with-args 'agent-workspace-monitor-functions "/proj/" (copy-sequence status)))
      (should (string-match-p +test-crew-monitors--stamp (plist-get (+test-crew-monitors--edited "unstick" 3) :text))))))

;; ====== LOADED INTO A RUNNING EMACS ======

(ert-deftest telegram-crew-monitors/loaded-the-bot-started-a-message-per-monitor ()
  "Loaded into an Emacs whose bot runs, its crew linked before: the
Monitors topic made, a message per monitor at once, though none changed."
  (+test-crew-monitors--crew
    (let ((+my/telegram-crew-monitors nil))
      (+test-telegram-crew-link)
      (+test-telegram-settle 0.2))
    (should (= (+test-crew-monitors--topic-made) 0))
    (+test-load "config/telegram/crew-monitors")
    (+test-crew-monitors--posted "unstick" "standup")
    (should (= (+test-crew-monitors--topic-made) 1))
    (should (= (length (+test-crew-monitors--posts)) 2))))

;; ====== WRITING THERE ======

(ert-deftest telegram-crew-monitors/written-there-to-an-agent ()
  "In the Monitors topic: #name to that agent; anything else, how."
  (+test-crew-monitors
    (+test-telegram-bot-message "#ada build it" :chat +test-telegram-group :thread (+test-crew-monitors--thread))
    (+test-telegram-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done))
                   '(("ada" "[Telegram] build it"))))
    (+test-telegram-bot-message "hello?" :chat +test-telegram-group :thread (+test-crew-monitors--thread))
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "To reach an agent" (plist-get params :text)))
                                              (+test-crew-monitors--posts)))
                         "how, said")))

;; ====== ITS BUTTONS ======

(ert-deftest telegram-crew-monitors/firings-text ()
  "A firing in Firings: when, to whom, its try, by you, what it did and its
outcome; waiting for it, so; failed, done or told, its outcome alone.
None: so. A firing's line as a popup says it: plain text. A monitor's
name too long for a button's data: no buttons."
  (let ((at (+test-crew-monitors--at 8 52)))
    (should (equal (+my/telegram-crew-monitors--firing
                    (list :time at :agent "linus" :try 1 :did "sent linus: You've shown no progress" :outcome 'moved)
                    3)
                   "08:52 → linus, try 1 of 3: sent linus: You've shown no progress · linus moved ✓"))
    (should (equal (+my/telegram-crew-monitors--firing
                    (list :time at :agent "ada" :try 1 :did "sent ada: <why>" :by-you t) 1)
                   "08:52 → ada (by you): sent ada: &lt;why&gt; · ⏳ waiting for ada to move"))
    (should (equal (+my/telegram-crew-monitors--firing
                    (list :time at :agent "ken" :try 2 :did "sent ken: hm" :outcome 'still) 3)
                   "08:52 → ken, try 2 of 3: sent ken: hm · ken didn't move ✗"))
    (should (equal (+my/telegram-crew-monitors--firing
                    (list :time at :did "not started: refused" :outcome 'failed :error "not started: refused") 1)
                   "08:52: failed: not started: refused ✗"))
    (should (equal (+my/telegram-crew-monitors--firing (list :time at :did "started review-12" :outcome 'done) 1)
                   "08:52: started review-12 ✓"))
    (should (equal (+my/telegram-crew-monitors--firing (list :time at :agent "ada" :did "told you" :outcome 'told) 3)
                   "08:52 → ada: told you"))
    (should (string-match-p "\\`08:52: sent #all: [^\n]\\{60,80\\}… · ⏳ waiting\\'"
                            (+my/telegram-crew-monitors--firing
                             (list :time at :did (concat "sent #all: " (make-string 100 ?x))) 1))))
  (should (equal (+my/telegram-crew-monitors-firings-text nil 3) "🕘 It hasn't fired yet."))
  (should (equal (+my/telegram-crew-monitors-firings-text
                  (list (list :time (+test-crew-monitors--at 8 52) :did "told you" :outcome 'told)) 3)
                 "🕘 Its last firing:\n08:52: told you"))
  (should (equal (+my/telegram-crew-monitors--plain "08:52 → ada: sent ada: &lt;why&gt; &amp;amp; so")
                 "08:52 → ada: sent ada: <why> &amp; so"))
  (let ((+my/telegram-crew-monitors--asking nil))
    (should (+my/telegram-crew-monitors--keyboard (cons "/proj/" (make-string 49 ?a))))
    (should-not (+my/telegram-crew-monitors--keyboard (cons "/proj/" (make-string 60 ?a))))))

(ert-deftest telegram-crew-monitors/pause-and-resume ()
  "At Emacs: Pause pauses it as p does, said in the press's popup and in
the room from Telegram; its message edited at once, at Emacs too: paused,
its button Resume. Again on it: said, not paused twice. Resume the same
way. Nothing posted in the topic but the messages."
  (+test-crew-monitors
    (should (equal (+test-crew-monitors--press "unstick" "pause") "Monitor unstick paused."))
    (should (equal (+test-crew-monitors--done 'pause) '(("/proj/" "unstick"))))
    (should (equal (+test-crew-monitors--room)
                   '((:kind you :to "monitor unstick" :text "paused  (from Telegram)"))))
    (let ((edit (+test-crew-monitors--edited "unstick" 1)))
      (should (string-match-p (concat "\\`⏸ <b>unstick</b> · paused\nWhen: [^\n]+" +test-crew-monitors--here)
                              (plist-get edit :text)))
      (should (equal (+test-crew-monitors--labels (plist-get edit :reply_markup))
                     (+test-crew-monitors--buttons "unstick" t))))
    (should (equal (+test-crew-monitors--markups "unstick" 1) (+test-crew-monitors--buttons "unstick" t)))
    (should (equal (+test-crew-monitors--press "unstick" "pause") "Monitor unstick is paused already."))
    (should (= (length (+test-crew-monitors--done 'pause)) 1))
    (should (equal (+test-crew-monitors--press "unstick" "resume") "Monitor unstick resumed."))
    (should (equal (+test-crew-monitors--done 'resume) '(("/proj/" "unstick"))))
    (should (equal (car (last (+test-crew-monitors--room)))
                   '(:kind you :to "monitor unstick" :text "resumed  (from Telegram)")))
    (let ((edit (+test-crew-monitors--edited "unstick" 2)))
      (should (string-prefix-p "⏲ <b>unstick</b> · on\n" (plist-get edit :text)))
      (should (equal (+test-crew-monitors--labels (plist-get edit :reply_markup))
                     (+test-crew-monitors--buttons "unstick"))))
    (should (equal (+test-crew-monitors--press "unstick" "resume") "Monitor unstick isn't paused."))
    (should (= (length (+test-crew-monitors--done 'resume)) 1))
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-monitors--said))
    (should-not (+test-crew-monitors--edits "standup"))))

(ert-deftest telegram-crew-monitors/a-refused-monitor-paused-its-button-follows ()
  "A refused monitor paused: its text unchanged (refused all the same),
its button Resume all the same."
  (+test-crew-monitors
    (+test-crew-monitors--set "unstick" :status 'refused :why "it calls what waits: sleep-for")
    (should (equal (+test-crew-monitors--press "unstick" "pause") "Monitor unstick paused."))
    (should (equal (+test-crew-monitors--done 'pause) '(("/proj/" "unstick"))))
    (should (equal (+test-crew-monitors--markups "unstick" 1) (+test-crew-monitors--buttons "unstick" t)))))

(ert-deftest telegram-crew-monitors/run-now-asks-first ()
  "Run now: its message's buttons Run and Cancel, nothing fired nor said.
Cancel: its buttons back, nothing fired, its popup saying so. Run: fired
once, as x does, said in the room from Telegram, what it did in its
popup; its buttons back, its message edited at once, at Emacs too.
Nothing posted in the topic but the messages."
  (+test-crew-monitors
    (should-not (+test-crew-monitors--press "unstick" "fire"))
    (should (equal (+test-crew-monitors--markups "unstick" 1) (+test-crew-monitors--asking "unstick")))
    (should-not (+test-crew-monitors--done 'fire))
    (should (equal (+test-crew-monitors--press "unstick" "cancel") "Monitor unstick not run."))
    (should (equal (+test-crew-monitors--markups "unstick" 2) (+test-crew-monitors--buttons "unstick")))
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-monitors--done 'fire))
    (should-not (+test-crew-monitors--room))
    (should-not (+test-crew-monitors--edits "unstick"))
    (+test-crew-monitors--press "unstick" "fire")
    (+test-crew-monitors--markups "unstick" 3)
    (should (string-match-p (concat "\\`⚡ Ran unstick now: [0-9:]+ → ada, try 1 of 3: sent ada: Say why\\. "
                                    "· ⏳ waiting for ada to move\\'")
                            (+test-crew-monitors--press "unstick" "run")))
    (should (equal (+test-crew-monitors--done 'fire) '(("/proj/" "unstick"))))
    (should (equal (+test-crew-monitors--room)
                   '((:kind you :to "monitor unstick" :text "fired now  (from Telegram)"))))
    (should (equal (+test-crew-monitors--markups "unstick" 4) (+test-crew-monitors--buttons "unstick")))
    ;; Its next try 15m on: a time, its date first after midnight.
    (let ((next (plist-get (seq-find (lambda (status) (equal (plist-get status :name) "unstick")) +test-crew-monitors)
                           :next)))
      (should (string-match-p (concat "\nNext: " (regexp-quote (+my/telegram-crew-monitors--time next))
                                      +test-crew-monitors--here)
                              (plist-get (+test-crew-monitors--edited "unstick" 1) :text))))
    (should-not (+test-crew-monitors--said))))

(ert-deftest telegram-crew-monitors/run-now-not-on-or-refused ()
  "Run now on a monitor paused, or not trusted: why said in the popup,
nothing asked nor fired. Run refused (no agent in its event): said there,
not in the room. Nothing posted in the topic but the messages."
  (+test-crew-monitors
    (+test-crew-monitors--set "unstick" :status 'paused :paused t)
    (should (equal (+test-crew-monitors--press "unstick" "fire") "Monitor unstick is paused: resume it first."))
    (+test-crew-monitors--set "standup" :status 'untrusted
                              :why "not trusted yet: M-x agent-workspace-trust-monitor lets it run")
    (should (equal (+test-crew-monitors--press "standup" "fire")
                   "Monitor standup doesn't run: not trusted yet: M-x agent-workspace-trust-monitor lets it run."))
    (+test-telegram-settle 0.2)
    (should-not (+test-telegram-bot-calls-of "editMessageReplyMarkup"))
    (should-not (+test-crew-monitors--done 'fire))
    (+test-crew-monitors--set "unstick" :status 'on :paused nil)
    (setq +test-crew-monitors-refuse "Monitor unstick: no agent has stalled for 20m, nothing to run it on")
    (+test-crew-monitors--press "unstick" "fire")
    (+test-crew-monitors--markups "unstick" 1)
    (should (equal (+test-crew-monitors--press "unstick" "run")
                   "Not run: Monitor unstick: no agent has stalled for 20m, nothing to run it on."))
    (should (equal (+test-crew-monitors--markups "unstick" 2) (+test-crew-monitors--buttons "unstick")))
    (should-not (+test-crew-monitors--done 'fire))
    (should-not (+test-crew-monitors--room))
    (should-not (+test-crew-monitors--said))))

(ert-deftest telegram-crew-monitors/firings-in-its-message ()
  "Firings: the monitor's recent firings under its status in its own
message, edited at once (at Emacs too), its button Hide firings, nothing
posted nor said: those waiting for their outcome and its crew's log's
\(read back: its outcome a string), the newest first, 10 at most, no
other monitor's. Hide firings: its message as before. None: so. Shown
minutes ago: its next update hides them."
  (+test-crew-monitors
    (setq +test-crew-monitors-log
          (append (list (list :time 1 :kind 'monitor :monitor "unstick" :fired (round (+test-crew-monitors--at 8 52))
                              :agent "ken" :try 2 :did "sent ken: Say why." :outcome "still")
                        (list :time 1 :kind 'state :agent "ken" :state 'working)
                        (list :time 1 :kind 'monitor :monitor "standup" :fired (round (+test-crew-monitors--at 8 51))
                              :agent "ada" :did "sent ada, ken: Say what you did." :outcome 'moved)
                        (list :time 1 :kind 'monitor :monitor "unstick" :fired (round (+test-crew-monitors--at 8 30))
                              :agent "ada" :try 1 :did "sent ada: Say why." :outcome 'moved :by-you t))
                  (cl-loop for minute from 20 downto 10
                           collect (list :time 1 :kind 'monitor :monitor "unstick"
                                         :fired (round (+test-crew-monitors--at 7 minute))
                                         :agent "ken" :try 1 :did "sent ken: Say why." :outcome 'moved))))
    (setq +test-crew-monitors-pending
          (list (list "unstick" (list :time (+test-crew-monitors--at 9 0) :agent "ada" :try 1
                                      :did "sent ada: Say why." :outcome nil))))
    (let ((unstick (concat "\\`" (regexp-quote (+my/telegram-crew-monitors-text (car +test-crew-monitors))))))
      (should-not (+test-crew-monitors--press "unstick" "firings"))
      (let ((edit (+test-crew-monitors--edited "unstick" 1)))
        (should (string-match-p
                 (concat unstick
                         (regexp-quote
                          (concat "\n\n🕘 Its last 10 firings, the newest first:\n"
                                  "09:00 → ada, try 1 of 3: sent ada: Say why. · ⏳ waiting for ada to move\n"
                                  "08:52 → ken, try 2 of 3: sent ken: Say why. · ken didn't move ✗\n"
                                  "08:30 → ada, try 1 of 3 (by you): sent ada: Say why. · ada moved ✓\n"
                                  (mapconcat (lambda (minute)
                                               (format "07:%d → ken, try 1 of 3: sent ken: Say why. · ken moved ✓"
                                                       minute))
                                             (number-sequence 20 14 -1) "\n")))
                         +test-crew-monitors--here)
                 (plist-get edit :text)))
        (should (equal (+test-crew-monitors--labels (plist-get edit :reply_markup))
                       (+test-crew-monitors--buttons "unstick" nil t))))
      (should-not (+test-crew-monitors--press "standup" "firings"))
      (should (string-match-p (concat (regexp-quote (concat "\n\n🕘 Its last firing:\n"
                                                            "08:51 → ada: sent ada, ken: Say what you did. · ada moved ✓"))
                                      +test-crew-monitors--here)
                              (plist-get (+test-crew-monitors--edited "standup" 1) :text)))
      (should (= (length (+test-crew-monitors--edits "unstick")) 1))
      (should-not (+test-crew-monitors--press "unstick" "hide"))
      (let ((edit (+test-crew-monitors--edited "unstick" 2)))
        (should (string-match-p (concat unstick +test-crew-monitors--here) (plist-get edit :text)))
        (should (equal (+test-crew-monitors--labels (plist-get edit :reply_markup))
                       (+test-crew-monitors--buttons "unstick"))))
      (setq +test-crew-monitors-log nil +test-crew-monitors-pending nil)
      (+test-crew-monitors--press "unstick" "firings")
      (should (string-match-p (concat unstick "\n\n🕘 It hasn't fired yet\\." +test-crew-monitors--here)
                              (plist-get (+test-crew-monitors--edited "unstick" 3) :text)))
      (setf (alist-get (cons "/proj/" "unstick") +my/telegram-crew-monitors--showing nil nil #'equal)
            (- (float-time) (* 11 60)))
      (+my/presence-set 'away)
      (let ((edit (+test-crew-monitors--edited "unstick" 4)))
        (should (string-match-p (concat unstick +test-crew-monitors--stamp) (plist-get edit :text)))
        (should (equal (+test-crew-monitors--labels (plist-get edit :reply_markup))
                       (+test-crew-monitors--buttons "unstick")))))
    (should-not (+test-crew-monitors--said))
    (should-not (+test-crew-monitors--room))))

(ert-deftest telegram-crew-monitors/buttons-after-a-restart-a-monitor-gone-its-crew-closed ()
  "The buttons need nothing kept in Emacs: after a restart (the bot's
messages forgotten, nothing asked), Pause pauses, Run (left on its
message) fires. A monitor gone, its crew closed, or its group no longer
linked: said in the popup, nothing done nor posted."
  (+test-crew-monitors
    (clrhash +my/telegram-bot--handles)
    (clrhash +my/telegram-bot--by-message)
    (should (equal (+test-crew-monitors--press "standup" "pause") "Monitor standup paused."))
    (should (equal (+test-crew-monitors--done 'pause) '(("/proj/" "standup"))))
    (should (string-prefix-p "⚡ Ran unstick now: " (+test-crew-monitors--press "unstick" "run")))
    (should (equal (+test-crew-monitors--done 'fire) '(("/proj/" "unstick"))))
    (should (equal (+test-crew-monitors--markups "unstick" 1) (+test-crew-monitors--buttons "unstick")))
    (setq +test-crew-monitors (list (car +test-crew-monitors)))
    (should (equal (+test-crew-monitors--press "standup" "resume") "Monitor standup is no longer in crew · proj."))
    (should-not (+test-crew-monitors--done 'resume))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (should (equal (+test-crew-monitors--press "unstick" "pause")
                     "crew · proj isn't open in Emacs: open it (SPC o w in its project) first.")))
    (should (= (length (+test-crew-monitors--done 'pause)) 1))
    (+test-crew-monitors--press "unstick" "pause" "mon:pause")
    (should (= (length (+test-crew-monitors--done 'pause)) 1))
    (should-not (+test-crew-monitors--said))
    (let ((unstick (+test-crew-monitors--id "unstick"))
          (thread (+test-crew-monitors--thread))
          (sent (length (+test-telegram-bot-sent-to +test-crew-monitors--group))))
      (+my/telegram-groups--unlink "/proj/")
      (+test-telegram-bot-press "mon:pause:unstick" unstick :chat +test-telegram-group :thread thread)
      (should (equal (+test-crew-monitors--answer) "This group isn't linked to a crew any more."))
      (+test-telegram-settle 0.2)
      (should (= (length (+test-telegram-bot-sent-to +test-crew-monitors--group)) sent)))
    (should (= (length (+test-crew-monitors--done 'pause)) 1))))
