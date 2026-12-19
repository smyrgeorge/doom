;;; $DOOMDIR/config/telegram/commands.el -*- lexical-binding: t; -*-
;; The bot's commands, from your phone (config/telegram.el, THE BOT'S
;; COMMANDS). Loaded from config/telegram.el.
;;
;; /status: what waits for you first (each sent again below, with its
;; buttons), then your crews' agents (a linked crew's board, a message of
;; its own: config/telegram/crew-board.el), and your presence; in a linked
;; group, its crew's board. /pulse: each linked crew's pulse
;; (config/telegram/crew-pulse.el). /away [note], /quiet [until 08:00 or 2h],
;; /here: your presence
;; (config/presence.el). /help. Registered with Telegram (setMyCommands) so
;; its menu shows them. Taken before anything else sees your message.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")

(defconst +my/telegram-commands
  '(("status" . "What waits for you, and what your crews' agents are doing")
    ("pulse" . "Each linked crew's pulse: what it closed, what it costs, where work waits")
    ("away" . "You're away (a note: when you're back)")
    ("quiet" . "Nothing reaches you until a time: /quiet 08:00, /quiet 2h")
    ("here" . "You're back at Emacs: nothing comes here")
    ("help" . "These commands"))
  "The bot's commands and what they do, as Telegram's menu shows them.")

;; /STATUS
(defun +my/telegram--status-crews ()
  "Each crew open in Emacs: its name, then its group if linked (its board
below), else its agents a line each."
  (when (featurep 'agent-workspace-core)
    (mapcar (lambda (project)
              (if (+my/telegram-group project)
                  (format "%s (%s): its board below." (+my/telegram-crew-name project) (+my/telegram-group-title project))
                (concat (+my/telegram-crew-name project) " (no group: /link in one):\n"
                        (mapconcat (lambda (agent)
                                     (format "• %s (%s): %s" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)
                                             (agent-workspace-state-text agent)))
                                   (agent-workspace-agents project) "\n"))))
            (agent-workspace-crews))))

(defun +my/telegram--status-you ()
  "Your presence, as /status says it."
  (if (not (fboundp '+my/presence-info))
      ""
    (let ((info (+my/presence-info)))
      (pcase (plist-get info :state)
        ('here "You: here.")
        ('away (format "You: away since %s%s." (format-time-string "%H:%M" (plist-get info :since))
                       (if (plist-get info :note) (format " (%s)" (plist-get info :note)) "")))
        ('quiet (format "You: quiet until %s." (format-time-string "%H:%M" (plist-get info :until))))))))

(defun +my/telegram-status-text (waiting)
  "What /status says, WAITING the messages still waiting for you."
  (let ((sections (delq nil (append (list (and waiting (format "Waiting on you: %d (sent again below)." (length waiting))))
                                     (+my/telegram--status-crews)))))
    (concat (if sections (string-join sections "\n\n") "No crew is open in Emacs.")
            "\n\n" (+my/telegram--status-you))))

(defun +my/telegram--status ()
  "/status: in a linked group, its crew's board, where you wrote
\(config/telegram/crew-board.el). In your chat with the bot, what waits
for you (each sent again), what your agents do: each linked crew's
board."
  (if-let* ((chat +my/telegram-bot--reply-chat)
            (project (+my/telegram-group-crew chat)))
      (+my/telegram-crew-board-show project chat +my/telegram-bot--reply-thread)
    (let ((waiting (+my/telegram-bot-waiting)))
      (+my/telegram-bot-say (+my/telegram-status-text waiting))
      (dolist (link (+my/telegram-groups--read))
        (+my/telegram-crew-board-show (car link) (+my/telegram-bot-chat)))
      (mapc #'+my/telegram-bot-resend waiting))))

;; THE COMMANDS
(defun +my/telegram--command-h (message _about)
  "Your MESSAGE, a command (/status...): done. Non-nil if it was one
\(`+my/telegram-bot-message-functions', before the others)."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match "\\`/\\([a-z_]+\\)\\(?:@[A-Za-z0-9_]+\\)?\\(?:\\s-+\\(\\(?:.\\|\n\\)*\\)\\)?\\'" text)
      (let ((command (match-string 1 text))
            (arg (string-trim (or (match-string 2 text) ""))))
        (pcase command
          ("status" (+my/telegram--status) t)
          ("away"
           (+my/presence-set 'away :note (unless (string-empty-p arg) arg) :by 'telegram)
           (+my/telegram-bot-say (format "Away%s: what needs you comes here." (if (string-empty-p arg) "" (format " (%s)" arg))))
           t)
          ("quiet"
           (if-let* ((until (+my/presence-parse-until (if (string-empty-p arg) "08:00" arg))))
               (progn (+my/presence-set 'quiet :until until :by 'telegram)
                      (+my/telegram-bot-say (format "Quiet until %s: nothing reaches you till then."
                                                    (format-time-string "%H:%M" until))))
             (+my/telegram-bot-say "Until when? /quiet 08:00, or /quiet 2h"))
           t)
          ("here"
           (+my/presence-set 'here)
           (+my/telegram-bot-say "Here: nothing comes to Telegram until you're away again.")
           t)
          ((or "help" "start")
           (+my/telegram-bot-say (concat "Your crews' agents are in their groups, a topic each (M-x +my/telegram-crew-link in Emacs links one). Here:\n\n"
                                         (mapconcat (lambda (c) (format "/%s: %s" (car c) (cdr c)))
                                                    +my/telegram-commands "\n")))
           t))))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram--command-h -50)

(defun +my/telegram--register-commands ()
  "The commands in Telegram's menu (setMyCommands)."
  (+my/telegram-bot-call "setMyCommands"
                         (list :commands (mapcar (lambda (c) (list :command (car c) :description (cdr c)))
                                                 +my/telegram-commands))))

(add-hook '+my/telegram-bot-started-functions #'+my/telegram--register-commands)
(add-hook '+my/telegram-bot-paired-functions #'+my/telegram--register-commands)
