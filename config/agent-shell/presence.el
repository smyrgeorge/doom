;;; $DOOMDIR/config/agent-shell/presence.el -*- lexical-binding: t; -*-
;; Your presence (config/presence.el) and your agent's sessions. Loaded from
;; config/agent-shell.el. A session's turn keeps the system from sleeping
;; while you're away; a session is told how to ask whether you're here.

(declare-function shell-maker-busy "shell-maker")

(defun +my/agent-shell-busy-p ()
  "Non-nil if a session's turn is running: yours, a crew's, a workflow
run's (each an agent-shell session). In `+my/presence-busy-functions'."
  (seq-some (lambda (buffer)
              (with-current-buffer buffer
                (and (derived-mode-p 'agent-shell-mode)
                     (fboundp 'shell-maker-busy)
                     (shell-maker-busy))))
            (buffer-list)))

(add-hook '+my/presence-busy-functions #'+my/agent-shell-busy-p)

(defun +my/agent-shell-presence-context ()
  "What a session is told of your presence (nil without config/presence);
with the Telegram bot set up (config/telegram.el), that what needs you
reaches you there while you're away."
  (when (fboundp '+my/presence)
    (concat
     "The user may be away from Emacs. `emacsclient --eval '(+my/presence)'` \
prints here, away or quiet (away, and nothing is to reach them until a time \
they set); `emacsclient --eval '(+my/presence-info)'` adds since when, until \
when, and the note they left (\"back at 15:00\")."
     (if (and (fboundp '+my/telegram-bot-paired-p) (+my/telegram-bot-paired-p))
         " While they're away, what you ask them (a permission, AskUserQuestion, \
a question on your canvas) and the messages you send them \
reach them on Telegram: keep asking the usual way."
       ""))))

(add-hook '+my/agent-shell-context-functions #'+my/agent-shell-presence-context t)
