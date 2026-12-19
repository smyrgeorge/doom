;;; $DOOMDIR/config/telegram/crew-cards.el -*- lexical-binding: t; -*-
;; An agent's card (config/telegram.el, THE CREW'S BOARD). Loaded from
;; config/telegram.el, after crew-board.el (its text's helpers).
;;
;; What /status in an agent's topic (or /status NAME in the group)
;; sends, as a new message there: its card, the agent as it is now
;; (config/telegram/crew-commands.el). Never pinned nor edited after: each
;; /status a message of its own. Its state and for how long (a raised
;; hand: what it asks; waiting: on what); its issue, id and full title; its
;; branch; where it is in its turn (its file and line); its changed files,
;; a few by name; its loop on or off; its events waiting. Under it, when
;; it was made. Its buttons, for it alone (crew-commands.el does what they
;; say): Sleep or Wake, Loop on or Loop off, Reset, and Stop while it
;; works; its crew on demand, above them, 💬 Chat (its thread closed) or
;; Close chat (open: config/telegram/crew-threads.el). Their data name the
;; agent (card:ACTION:NAME), not a message's handle: they work on any card
;; sent, after Emacs restarts too.

(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
(declare-function agent-workspace-agent-issue-title "agent-workspace-core")
(declare-function agent-workspace-agent-branch "agent-workspace-core")
(declare-function agent-workspace-agent-loop "agent-workspace-core")
(declare-function agent-workspace-activity "agent-workspace-activity")
(declare-function agent-workspace-activity-where "agent-workspace-activity")
(declare-function agent-workspace-inbox-count "agent-workspace-inbox")

(defconst +my/telegram-crew-cards--most-files 3
  "The changed files a card names at most (the rest counted).")

;; ITS TEXT
(defun +my/telegram-crew-cards--files (files)
  "FILES (paths) by their names, a few, the rest counted."
  (let ((names (mapcar #'file-name-nondirectory files))
        (most +my/telegram-crew-cards--most-files))
    (concat (string-join (seq-take names most) ", ")
            (if (> (length names) most) (format " and %d more" (- (length names) most)) ""))))

(defun +my/telegram-crew-cards--body (agent &optional chat)
  "AGENT's card above its last line (Telegram's HTML). CHAT, its group:
a raised hand links its topic (its message in the Agents topic,
config/telegram/crew-agents.el); nil, not (a card is in its topic)."
  (let* ((escape #'+my/telegram-crew-board--escape)
         (state (agent-workspace-agent-state agent))
         (issue (agent-workspace-agent-issue agent))
         (title (agent-workspace-agent-issue-title agent))
         (branch (ignore-errors (agent-workspace-agent-branch agent)))
         (activity (and (fboundp 'agent-workspace-activity) (agent-workspace-activity agent)))
         (where (and (eq state 'working) (fboundp 'agent-workspace-activity-where)
                     (agent-workspace-activity-where agent)))
         (changed (plist-get activity :changed))
         (events (or (and (fboundp 'agent-workspace-inbox-count) (ignore-errors (agent-workspace-inbox-count agent)))
                     0)))
    (string-join
     (delq nil
           (list
            (+my/telegram-crew-board--state-line agent chat)
            (and issue (format "📋 %s%s" (funcall escape issue)
                               (if title (concat " " (funcall escape (+my/telegram-crew-board--cut title nil))) "")))
            (and branch (format "⑂ %s" (funcall escape branch)))
            (and where (+my/telegram-crew-board--place where))
            (and changed (format "📝 %s" (funcall escape (+my/telegram-crew-cards--files changed))))
            (if (agent-workspace-agent-loop agent) "🔁 loop on" "loop off")
            (and (> events 0) (format "✉ %d event%s waiting" events (if (= events 1) "" "s")))))
     "\n")))

(defun +my/telegram-crew-cards--buttons (agent)
  "AGENT's card's buttons: rows of (LABEL . ACTION); on demand, its
thread's first (config/telegram/crew-threads.el)."
  (let ((state (agent-workspace-agent-state agent))
        (thread (and (fboundp '+my/telegram-crew-threads-buttons) (+my/telegram-crew-threads-buttons agent))))
    (append (and thread (list thread))
            (list (list (if (memq state '(asleep home)) '("🌅 Wake" . "wake") '("💤 Sleep" . "sleep"))
                        (if (agent-workspace-agent-loop agent) '("⏸ Loop off" . "loop-off") '("🔁 Loop on" . "loop-on")))
                  (cons '("↺ Reset" . "reset")
                        (and (memq state '(working hand)) (list '("⏹ Stop" . "stop"))))))))

(defun +my/telegram-crew-cards--keyboard (agent &optional rows)
  "AGENT's card's buttons (or ROWS of (LABEL . ACTION): its live
message's, config/telegram/crew-live.el) as an inline keyboard: each
one's data card:ACTION:NAME (config/telegram/crew-commands.el)."
  (let ((name (agent-workspace-agent-name agent)))
    (list :inline_keyboard
          (mapcar (lambda (row)
                    (mapcar (lambda (button)
                              (list :text (car button) :callback_data (format "card:%s:%s" (cdr button) name)))
                            row))
                  (or rows (+my/telegram-crew-cards--buttons agent))))))

(defun +my/telegram-crew-card-text (agent)
  "AGENT's card as it is now (Telegram's HTML): when it's made (now),
under it."
  (format "%s\n\n<i>updated %s</i>" (+my/telegram-crew-cards--body agent) (format-time-string "%H:%M")))

;; /STATUS IN ITS TOPIC
(defun +my/telegram-crew-card-show (agent chat &optional thread)
  "AGENT's card as it is now, a new message in CHAT (topic THREAD) with
its buttons."
  (+my/telegram-bot--enqueue
   "sendMessage"
   (append (list :chat_id chat :text (+my/telegram-crew-card-text agent) :parse_mode "HTML"
                 :link_preview_options '(:is_disabled t) :reply_markup (+my/telegram-crew-cards--keyboard agent))
           (and thread (list :message_thread_id thread)))
   #'ignore))
