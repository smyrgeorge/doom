;;; tests/unit/test-telegram-crew-monitors.el -*- lexical-binding: t; -*-
;; config/telegram/crew-monitors.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its monitors stood in for, its group linked:
;; a Monitors topic only with monitors, a message per monitor (its name and
;; status, when, do, its last firing, next), posted without a notification,
;; no buttons, never pinned. Its text for each status and outcome. At
;; Emacs: saying so, not edited. Away: a firing or a pause edits its
;; message, stamped; nothing changed no edit; batched. Back: each edited
;; once, saying you're at Emacs; away again, brought up to date. A monitor
;; added: its message; removed, deleted. Emacs restarted: the same
;; messages edited, those of monitors gone deleted. The crew closed: said,
;; the topic closed; back, reopened. Written there: #name to that agent.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-monitors--group (plist-get +test-telegram-group :id))

(defvar +test-crew-monitors nil "The stand-in crew's monitors' statuses, in order.")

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
                    (and (equal project "/proj/") (mapcar #'copy-sequence +test-crew-monitors)))))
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
  "\n\n<i>updated [0-9][0-9]:[0-9][0-9]</i>\\'"
  "How a message ends while you're away (a regexp).")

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

;; ====== LINKED ======

(ert-deftest telegram-crew-monitors/linked-a-topic-a-message-per-monitor ()
  "Linked, you at Emacs: a Monitors topic, kept with the link; in it a
message per monitor, in the crew's order, saying you're at Emacs; no
buttons, no notification, nothing pinned. A monitor changing meanwhile:
no edit."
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
        (should-not (plist-member unstick :reply_markup)))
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
      (should-not (plist-member unstick :reply_markup))
      (should-not (plist-get unstick :disable_notification)))
    (+test-crew-monitors--set "unstick")
    (+test-telegram-settle 0.6)
    (should (= (length (+test-crew-monitors--edits "unstick")) 2))
    (+test-crew-monitors--set "unstick" :status 'paused :paused t :next nil)
    (should (string-prefix-p "⏸ <b>unstick</b> · paused\n" (plist-get (+test-crew-monitors--edited "unstick" 3) :text)))
    (should (= (length (+test-crew-monitors--edits "standup")) 1))
    (should (= (length (+test-crew-monitors--posts)) 2))))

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
  "The crew closing: each message says so; the topic closed after them.
Back (its monitors read again): the topic reopened, the same messages
brought up to date."
  (+test-crew-monitors
    (let ((thread (+test-crew-monitors--thread))
          (ids (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup"))))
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
      (should (string-match-p +test-crew-monitors--here (plist-get (+test-crew-monitors--edited "unstick" 2) :text)))
      (+test-crew-monitors--edited "standup" 2)
      (should-not (plist-get (+my/telegram-group-monitors "/proj/") :closed))
      (should (equal (list (+test-crew-monitors--id "unstick") (+test-crew-monitors--id "standup")) ids))
      (should (= (length (+test-crew-monitors--posts)) 2)))))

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
