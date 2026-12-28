;;; $DOOMDIR/config/agent-panel.el -*- lexical-binding: t; -*-
;; Agent panel: an agent-shell session's running subagents and background
;; shells, a one-line strip under its input, and a panel beside it (their
;; list, then a live view of each). Loaded from config.el. Its own package
;; (~/dev/agent-panel, packages.el; its docs: README.md there); here, this
;; config's layer over it: its key under Doom's leader, evil-snipe kept off
;; its keys (docs/agent-panel.md). Its pane a tiling one: config/tiling.el's.

;; Nothing of it loaded with Emacs: `agent-panel-mode' and `agent-panel-open'
;; are its autoloads, the rest loaded when agent-shell is.

;; ====== VARIABLES ======

;; THE KEY THE MODE LINE NAMES after its count: Doom's, below.
(setq agent-panel-key-hint "SPC m p")

;; ====== KEY BINDINGS ======

;; In a session: C-c C-j (the package's own, while `agent-panel-mode' is on)
;; and SPC m p.
(map! :after agent-shell
      :map agent-shell-mode-map
      :localleader
      :desc "Subagents and shells" "p" #'agent-panel-open)

;; ====== ON ======

;; The strip in every session, once agent-shell loads.
(after! agent-shell (agent-panel-mode 1))

;; Its list and its live views use s (stop) and the like: evil-snipe, on in
;; every buffer, would take them.
(defun +my/agent-panel-no-snipe ()
  "evil-snipe off in an agent panel's buffer, its keys the panel's."
  (when (fboundp 'evil-snipe-local-mode)
    (evil-snipe-local-mode -1)))

(dolist (hook '(agent-panel-list-mode-hook agent-panel-follow-mode-hook))
  (add-hook hook #'+my/agent-panel-no-snipe))
