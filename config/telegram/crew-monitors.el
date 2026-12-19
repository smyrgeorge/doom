;;; $DOOMDIR/config/telegram/crew-monitors.el -*- lexical-binding: t; -*-
;; The Monitors topic in a crew's group (config/telegram.el, THE MONITORS
;; TOPIC): a listing topic (crew-listing.el: made, kept, edited while
;; you're away, closed with the crew). Loaded from config/telegram.el,
;; after crew-listing.el and crew-board.el (its escaping).
;;
;; A crew's monitors are agent-workspace's (agent-workspace-monitors.el:
;; files in .agent-workspace/monitors/, `agent-workspace-monitors' their
;; statuses, `agent-workspace-monitor-functions' each change). In a linked
;; group (config/telegram/groups.el), a topic named Monitors, made with
;; the first monitor's message: none while the crew has no monitor. In it,
;; a message per monitor, in the crew's order, no buttons (pausing stays
;; in the app):
;;
;;   ⏲ unstick · on
;;   When: an agent stalled 20m · Do: message it (3 tries)
;;   Last: 08:52 → linus, try 1 of 3: linus moved ✓
;;   Next: 09:10
;;
;;   updated 08:53
;;
;; Its name and status (on, paused, not trusted or refused, and why), when
;; it fires and what it does, its last firing with its outcome (once
;; known: an agent moved or not within its cooldown), when it fires next.
;; Each change of a monitor (fired, its outcome known, paused, resumed,
;; its file changed) edits its message while you're away; a monitor added
;; gets one, at the end, at Emacs too; one removed has its message
;; deleted. Messages of monitors removed while Emacs wasn't running:
;; deleted as their crew opens (or the bot starts).
;;
;; THE CREW CLOSED (`agent-workspace-closing-functions'): each message says
;; so, the topic closed; back, its monitors read again bring theirs up to
;; date, the topic reopened.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-monitors "agent-workspace-monitors")

(defconst +my/telegram-crew-monitors--looks
  '((on "⏲" "on") (paused "⏸" "paused") (untrusted "🔒" "not trusted") (refused "⛔" "refused"))
  "Each status of a monitor: its icon and its word.")

;; ITS MONITORS
(defun +my/telegram-crew-monitors--statuses (project)
  "PROJECT's monitors' statuses (`agent-workspace-monitors'), its crew open
in Emacs; else nil."
  (and (fboundp 'agent-workspace-monitors) (member project (agent-workspace-crews))
       (agent-workspace-monitors project)))

(defun +my/telegram-crew-monitors--handles (project)
  "PROJECT's monitors as the Monitors topic knows them: (PROJECT . NAME)
each, in order."
  (mapcar (lambda (status) (cons project (plist-get status :name)))
          (+my/telegram-crew-monitors--statuses project)))

(defun +my/telegram-crew-monitors--status (handle)
  "The status of HANDLE's monitor, (PROJECT . NAME), or nil if it's gone
\(or its crew closed)."
  (seq-find (lambda (status) (equal (plist-get status :name) (cdr handle)))
            (+my/telegram-crew-monitors--statuses (car handle))))

;; ITS TEXT
(defun +my/telegram-crew-monitors--time (time)
  "TIME (a `float-time') as a monitor's message says it: 08:52 today, else
18 Dec 08:52."
  (format-time-string (if (equal (format-time-string "%F" time) (format-time-string "%F"))
                          "%H:%M"
                        "%-d %b %H:%M")
                      time))

(defun +my/telegram-crew-monitors--cut (text)
  "TEXT's first line, cut to 120 characters."
  (truncate-string-to-width (car (split-string (string-trim text) "\n")) 120 nil nil "…"))

(defun +my/telegram-crew-monitors--when (status)
  "When STATUS's monitor fires, in words: \"an agent stalled 20m\"."
  (let ((text (or (plist-get status :when-text) "")))
    (pcase (car-safe (plist-get status :when))
      ((or :stalled :stuck) (concat "an agent " text))
      (_ text))))

(defun +my/telegram-crew-monitors--do (status)
  "What STATUS's monitor does, in words: \"message it\"."
  (pcase (plist-get status :do)
    (`(:send ,_ . ,keys) (if-let* ((to (plist-get keys :to))) (format "message %s" to) "message it"))
    (`(:workflow . ,_) (concat "run " (plist-get status :do-text)))
    (`(:tell-user . ,_) "tell you")
    ('function "run its function")
    (_ (or (plist-get status :do-text) ""))))

(defun +my/telegram-crew-monitors--last (last tries)
  "LAST, a monitor's last firing (its status's :last), in a line (HTML):
when, its agent, its try of TRIES, its outcome."
  (let ((escape #'+my/telegram-crew-board--escape)
        (agent (plist-get last :agent))
        (try (plist-get last :try))
        (time (plist-get last :time)))
    (concat "Last: " (if time (+my/telegram-crew-monitors--time time) "?")
            (if agent (concat " → " (funcall escape agent)) "")
            (if (and (numberp try) (numberp tries) (> tries 1)) (format ", try %d of %d" try tries) "")
            ": "
            (pcase (plist-get last :outcome)
              ('moved (format "%s moved ✓" (funcall escape (or agent "it"))))
              ('still (format "%s didn't move ✗" (funcall escape (or agent "it"))))
              ('gone (format "%s left the crew" (funcall escape (or agent "it"))))
              ('failed (format "failed%s ✗" (if-let* ((why (plist-get last :error)))
                                                 (concat ": " (funcall escape (+my/telegram-crew-monitors--cut why)))
                                               "")))
              ('told "told you")
              ('unknown "not known, its crew closed first")
              (_ (concat (funcall escape (+my/telegram-crew-monitors--cut (or (plist-get last :did) "done"))) " ✓"))))))

(defun +my/telegram-crew-monitors-text (status)
  "A monitor's message (Telegram's HTML), from its STATUS (as
`agent-workspace-monitors' gives it): its name and status, and why; when
and what it does; its last firing; when it fires next."
  (let* ((escape #'+my/telegram-crew-board--escape)
         (look (alist-get (plist-get status :status) +my/telegram-crew-monitors--looks))
         (tries (plist-get status :tries))
         (when (+my/telegram-crew-monitors--when status))
         (do (+my/telegram-crew-monitors--do status))
         (why (plist-get status :why))
         (last (plist-get status :last))
         (next (plist-get status :next)))
    (string-join
     (delq nil
           (list (format "%s <b>%s</b> · %s" (or (car look) "⏲") (funcall escape (plist-get status :name))
                         (or (cadr look) (format "%s" (plist-get status :status))))
                 (and why (format "<i>%s</i>" (funcall escape (+my/telegram-crew-monitors--cut why))))
                 (and (not (and (string-empty-p when) (string-empty-p do)))
                      (format "When: %s · Do: %s%s" (funcall escape when) (funcall escape do)
                              (if (and (numberp tries) (> tries 1)) (format " (%d tries)" tries) "")))
                 (and last (+my/telegram-crew-monitors--last last tries))
                 (and next (format "Next: %s" (+my/telegram-crew-monitors--time next)))))
     "\n")))

(defun +my/telegram-crew-monitors--body (handle _chat)
  "HANDLE's monitor's message, or nil if it's gone."
  (when-let* ((status (+my/telegram-crew-monitors--status handle)))
    (+my/telegram-crew-monitors-text status)))

(+my/telegram-crew-listing-define
 'monitors
 :title "Monitors"
 :prop :monitors
 :on (lambda () (and +my/telegram-crew-monitors (fboundp 'agent-workspace-monitors)))
 :interval (lambda () +my/telegram-crew-monitors-interval)
 :test #'equal
 :handles #'+my/telegram-crew-monitors--handles
 :key #'cdr
 :project #'car
 :member-p #'+my/telegram-crew-monitors--status
 :body #'+my/telegram-crew-monitors--body
 :stamp t
 :prune t)

;; WHEN IT CHANGES
(defun +my/telegram-crew-monitors--changed-h (project status)
  "PROJECT's monitor changed, STATUS its status now
\(`agent-workspace-monitor-functions'): removed, its message deleted;
else brought up to date (posted, if it has none)."
  (when (+my/telegram-crew-listing-on-p 'monitors)
    (let ((handle (cons project (plist-get status :name))))
      (if (eq (plist-get status :status) 'removed)
          (+my/telegram-crew-listing-remove 'monitors handle)
        (+my/telegram-crew-listing-update 'monitors handle)))))

(defun +my/telegram-crew-monitors--crew-h (agent what)
  "AGENT made, or its crew back (WHAT `created',
`agent-workspace-change-functions'): the messages of its crew's monitors
removed meanwhile (Emacs not running) deleted."
  (when (and (eq what 'created) (+my/telegram-crew-listing-on-p 'monitors))
    (+my/telegram-crew-listing-prune 'monitors (agent-workspace-agent-project agent))))

(defun +my/telegram-crew-monitors--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'): each
monitor's message saying so, the topic closed. An error only said: the
crew closes all the same."
  (with-demoted-errors "Telegram's Monitors topic: %S"
    (when (+my/telegram-crew-listing-on-p 'monitors)
      (dolist (message (plist-get (+my/telegram-crew-listing-kept 'monitors project) :messages))
        (+my/telegram-crew-listing-closed 'monitors (cons project (car message)))))))

(add-hook 'agent-workspace-monitor-functions #'+my/telegram-crew-monitors--changed-h)
(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-monitors--crew-h)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-monitors--closing-h)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew's messages brought up to date now.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-listing-catch-up 'monitors))
