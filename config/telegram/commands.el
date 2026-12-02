;;; $DOOMDIR/config/telegram/commands.el -*- lexical-binding: t; -*-
;; The bot's commands, from your phone (config/telegram.el, THE BOT'S
;; COMMANDS). Loaded from config/telegram.el.
;;
;; /status: what waits for you first (each sent again below, with its
;; buttons), then your agent's sessions, numbered, by their labels (working,
;; idle, waiting on you: config/telegram/sessions.el), workflows' runs,
;; crews' agents, and your presence. /away [note], /quiet [until 08:00 or
;; 2h], /here: your presence (config/presence.el). /to NAME TEXT: a
;; session's number, else a crew's agent or role, else a session whose name
;; has NAME, its next prompt (with `+my/telegram-control' prompt). /clean:
;; the ended sessions' topics deleted (config/telegram/topics.el). /help.
;; Registered with
;; Telegram (setMyCommands) so its menu shows them. Taken before anything
;; else sees your message.

(declare-function shell-maker-busy "shell-maker")
(declare-function agent-shell--state "agent-shell")
(declare-function agent-shell-elicitation--pending-p "agent-shell-elicitation")
(declare-function agent-workflow-runs-of "agent-workflow-runs")
(declare-function agent-workflow-run-state "agent-workflow-runs")
(declare-function agent-workflow-run-name "agent-workflow-runs")
(declare-function agent-workflow-asking "agent-workflow-back")
(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")

(defconst +my/telegram-commands
  '(("status" . "What waits for you, and what your agents are doing")
    ("away" . "You're away (a note: when you're back)")
    ("quiet" . "Nothing reaches you until a time: /quiet 08:00, /quiet 2h")
    ("here" . "You're back at Emacs: nothing comes here")
    ("to" . "A message to an agent: /to NAME TEXT, or its number in /status")
    ("clean" . "Delete the ended sessions' topics (asked first)")
    ("help" . "These commands"))
  "The bot's commands and what they do, as Telegram's menu shows them.")

;; /STATUS
(defun +my/telegram--session-waiting-p (buffer)
  "Non-nil if BUFFER's session waits on you: a permission, a question."
  (ignore-errors
    (with-current-buffer buffer
      (or (seq-some (lambda (tool-call) (map-elt (cdr tool-call) :permission-request-id))
                    (map-elt (agent-shell--state) :tool-calls))
          (and (fboundp 'agent-shell-elicitation--pending-p)
               (agent-shell-elicitation--pending-p :shell-buffer buffer))))))

(defun +my/telegram--status-sessions ()
  "Your agent's sessions (not a crew's agents': theirs below), a line each,
numbered (/to N), by their labels."
  ;; Every one labelled first: its marker given, its number known.
  (mapc #'+my/telegram-session-marker (+my/telegram-sessions))
  (seq-map-indexed
   (lambda (buffer index)
     (format "%d. %s: %s" (1+ index) (+my/telegram-session-label buffer)
             (cond ((+my/telegram--session-waiting-p buffer) "waiting on you")
                   ((with-current-buffer buffer (and (fboundp 'shell-maker-busy) (shell-maker-busy)))
                    "working")
                   (t "idle"))))
   (+my/telegram-sessions)))

(defun +my/telegram--status-runs ()
  "Workflows' runs not over, a line each."
  (when (fboundp 'agent-workflow-runs-of)
    (cl-loop for run in (agent-workflow-runs-of)
             unless (memq (agent-workflow-run-state run) (bound-and-true-p agent-workflow--ended))
             collect (format "• %s: %s" (agent-workflow-run-name run)
                             (if (agent-workflow-asking run) "waiting on you" (agent-workflow-run-state run))))))

(defun +my/telegram--status-crews ()
  "Crews' agents, a line each."
  (when (featurep 'agent-workspace-core)
    (cl-loop for project in (agent-workspace-crews)
             append (mapcar (lambda (agent)
                              (format "• %s (%s): %s" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent)
                                      (agent-workspace-state-text agent)))
                            (agent-workspace-agents project)))))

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
  (let ((sections (delq nil (list (and waiting (format "Waiting on you: %d (sent again below)." (length waiting)))
                                   (let ((lines (+my/telegram--status-sessions)))
                                     (and lines (concat "Sessions:\n" (string-join lines "\n"))))
                                   (let ((lines (+my/telegram--status-runs)))
                                     (and lines (concat "Workflows:\n" (string-join lines "\n"))))
                                   (let ((lines (+my/telegram--status-crews)))
                                     (and lines (concat "Crews:\n" (string-join lines "\n"))))))))
    (concat (if sections (string-join sections "\n\n") "No agent is running.")
            "\n\n" (+my/telegram--status-you))))

(defun +my/telegram--status ()
  "/status: what waits for you (each sent again), what your agents do."
  (let ((waiting (+my/telegram-bot-waiting)))
    (+my/telegram-bot-say (+my/telegram-status-text waiting))
    (mapc #'+my/telegram-bot-resend waiting)))

;; /TO
(defun +my/telegram--to (arg)
  "/to NAME TEXT: a session's number (in /status), else a crew's agent or
role, else a session whose name has NAME: its next prompt. Said where it
went."
  (if (not (string-match "\\`[#@]?\\([^[:space:]]+\\)\\s-+\\(\\(?:.\\|\n\\)+\\)\\'" arg))
      (+my/telegram-bot-say "Say who and what: /to ada fix the docs, or /to 2 fix the docs")
    (let* ((name (match-string 1 arg))
           (text (string-trim (match-string 2 arg)))
           (number (and (string-match-p "\\`[0-9]+\\'" name) (string-to-number name)))
           (numbered (and number (+my/telegram-session-numbered number)))
           (session (or numbered
                        (and (not number)
                             (seq-find (lambda (buffer)
                                         (string-search (downcase name) (downcase (+my/telegram-session-title buffer))))
                                       (+my/telegram-sessions))))))
      (+my/telegram-bot-say
       (condition-case err
           (let ((crew (and (not numbered) (ignore-errors (+my/telegram-crew-send name text)))))
             (cond (crew (format "→ %s" crew))
                   (session (+my/telegram--prompt session text)
                            (format "→ %s" (+my/telegram-session-label session)))
                   (number (format "No session %d: /status numbers them." number))
                   (t (format "No session, agent or role %s." name))))
         (error (error-message-string err)))))))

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
          ("to"
           (if (eq +my/telegram-control 'prompt)
               (+my/telegram--to arg)
             (+my/telegram-bot-say "Telegram may answer your agents here, not prompt them: (setq +my/telegram-control 'prompt) in config.el."))
           t)
          ("clean"
           (if (+my/telegram-topics-p)
               (+my/telegram-topics-clean-ask)
             (+my/telegram-bot-say "Topics are off: nothing to clean."))
           t)
          ((or "help" "start")
           (+my/telegram-bot-say (concat "Emacs reaches you here while you're away.\n\n"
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
