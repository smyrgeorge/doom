;;; $DOOMDIR/config/agent-shell/name.el -*- lexical-binding: t; -*-
;; An agent's buffer named after the agent alone (see AGENT BUFFERS in
;; config/agent-shell.el). Loaded from config/agent-shell.el.

(defvar agent-shell--state)

(defun +my/agent-shell-buffer-name (agent _project)
  "An agent-shell buffer's name, as `agent-shell-buffer-name-format' asks:
AGENT, the agent's own name (its config's :buffer-name: \"Claude\",
\"Codex\", \"Gemini\"...), alone. Every session runs in a project, so the
project's name says nothing. A second session is AGENT<2>: agent-shell
makes a new session's name unique, as Emacs does same-named files.
Asked again in the session's buffer (agent-shell does, as its title or
status changes), the name it started with: \"Claude<2>\" stays so once
\"Claude\" is closed, never renamed under you."
  (or (and (derived-mode-p 'agent-shell-mode)
           (boundp 'agent-shell--state)
           (map-elt agent-shell--state :base-buffer-name))
      agent))
