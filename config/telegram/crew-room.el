;;; $DOOMDIR/config/telegram/crew-room.el -*- lexical-binding: t; -*-
;; A crew's room in its group's General (config/telegram.el, A CREW'S
;; GROUP). Loaded from config/telegram.el.
;;
;; While you're away, what the crew's room says of it goes to its linked
;; group's General (agent-workspace's `agent-workspace-room-post-
;; functions'): agents joining, going home, started again, renamed,
;; leaving, stuck; what they did to issues; their messages to each other
;; (ada → ken) and the events given them. Not your messages, the agents'
;; answers (in full in their topics), their raised hands (there too) or the
;; room's offers. The first at once; more within `+my/telegram-crew-room-
;; batch' seconds together, a line each.
;;
;; A monitor of the crew telling you (agent-workspace's `agent-workspace-
;; monitor-tell-functions': after its last try, or its (:tell-user)) goes
;; there too while you're away, at once, instead of a notification
;; (config/notify/agent-workspace.el).

(defconst +my/telegram-crew-room-kinds
  '(joined home restarted renamed left stuck issue note event event-done)
  "The room's entries (their :kind) that go to its group's General.")

(defvar +my/telegram-crew-room--pending (make-hash-table :test #'equal)
  "Each crew's lines waiting for its window's end: PROJECT → lines, the
latest first.")

(defvar +my/telegram-crew-room--timers (make-hash-table :test #'equal)
  "Each crew's window, while one is open: PROJECT → the timer ending it.")

(defun +my/telegram-crew-room--line (entry)
  "The room's ENTRY as a line in General."
  (let* ((agent (plist-get entry :agent))
         (to (plist-get entry :to))
         (text (string-trim (or (plist-get entry :text) "")))
         (text (car (split-string text "\n" t "[ \t]+")))
         (text (if (> (length text) 300) (concat (substring text 0 299) "…") (or text "")))
         (issue (plist-get entry :issue)))
    (concat (pcase (plist-get entry :kind)
              ('stuck "⚠ ")
              ((or 'event 'event-done) "✉ ")
              ('issue "◆ ")
              (_ ""))
            (cond ((and agent to) (format "%s → %s: %s" agent to text))
                  ((and agent (not (string-prefix-p agent text))) (format "%s: %s" agent text))
                  (t text))
            (if issue (format " · %s" issue) ""))))

(defun +my/telegram-crew-room--live-p (project)
  "Non-nil if PROJECT's room goes to its group now: you away, the bot set
up, the crew linked."
  (and (fboundp '+my/presence) (eq (+my/presence) 'away)
       (+my/telegram-bot-paired-p)
       (+my/telegram-group project)))

(defun +my/telegram-crew-room--send (project text)
  "TEXT to PROJECT's group's General."
  (let ((+my/telegram-bot--reply-chat nil)
        (+my/telegram-bot--reply-thread nil))
    (+my/telegram-bot-send text :chat (+my/telegram-group project))))

(defun +my/telegram-crew-room--window (project)
  "PROJECT's window opened: what comes meanwhile waits for its end."
  (puthash project
           (run-at-time +my/telegram-crew-room-batch nil #'+my/telegram-crew-room--flush project)
           +my/telegram-crew-room--timers))

(defun +my/telegram-crew-room--post-h (project entry)
  "ENTRY just posted in PROJECT's room (`agent-workspace-room-post-
functions'): to its group's General, at once or with its window's others,
if it's one that goes (see above)."
  (when (and (memq (plist-get entry :kind) +my/telegram-crew-room-kinds)
             (+my/telegram-crew-room--live-p project))
    (let ((line (+my/telegram-crew-room--line entry)))
      (if (gethash project +my/telegram-crew-room--timers)
          (push line (gethash project +my/telegram-crew-room--pending))
        (+my/telegram-crew-room--send project line)
        (+my/telegram-crew-room--window project)))))

(add-hook 'agent-workspace-room-post-functions #'+my/telegram-crew-room--post-h)

(defun +my/telegram-crew-room--monitor-tell (project text _monitor)
  "A monitor of PROJECT's crew tells you TEXT (`agent-workspace-monitor-
tell-functions'): to its group's General while you're away, then non-nil
\(told: no notification). Not away, or not linked: nil."
  (when (+my/telegram-crew-room--live-p project)
    (+my/telegram-crew-room--send project text)
    t))

;; Before the notification's (config/notify/agent-workspace.el).
(add-hook 'agent-workspace-monitor-tell-functions #'+my/telegram-crew-room--monitor-tell -50)

(defun +my/telegram-crew-room--flush (project)
  "PROJECT's window's end: what waited goes, one message, a line each, and
a new window opens; nothing did, or you're back: it closes."
  (remhash project +my/telegram-crew-room--timers)
  (let ((pending (reverse (gethash project +my/telegram-crew-room--pending))))
    (remhash project +my/telegram-crew-room--pending)
    (when (and pending (+my/telegram-crew-room--live-p project))
      (+my/telegram-crew-room--send project (if (cdr pending)
                                                (mapconcat (lambda (line) (concat "• " line)) pending "\n")
                                              (car pending)))
      (+my/telegram-crew-room--window project))))
