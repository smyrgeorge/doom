;;; $DOOMDIR/config/agent-workspace.el -*- lexical-binding: t; -*-
;; The agent workspace: a crew of coding agents on one project, each with a
;; name, a role, a colour and a state, run from one app. Loaded from
;; config.el. Its own package (~/dev/agent-workspace, packages.el; its docs:
;; docs/ there); here, this config's layer over it: its keys (Doom's leader,
;; evil's states, in an agent's session), what a session is told, its
;; permissions, a terminal for git init, Beads' look and issue view, its
;; avatar on tabs, its display rule under Doom's popups
;; (docs/agent-workspace.md). Its code in config/agent-workspace/.

(require 'agent-workspace)

;; Only agent-workspace.el is loaded with Emacs: its parts the first time
;; it's used (SPC o w, cmd/agent-workspace).

;; ====== VARIABLES ======

;; WHAT AN AGENT IS TOLD: this config's lines (config/agent-shell/
;; context.el: every session, any agent, those that take no system prompt
;; too), not the package's own system prompt, which would say them twice.
(setq agent-workspace-system-prompt nil)

;; ====== KEY BINDINGS ======

;; Only in its own workspace, as mail opens in its own (SPC o e): no key to
;; open it in the window you're in.
(map! :leader
      :desc "Agent crew" "o w" #'agent-workspace-open)

;; In an agent's own session (agent-shell's keys): the app's keys after
;; SPC m w or C-c w (`agent-workspace-session-map'). The app's own, in its
;; buffers, are the package's, in evil's states too (config/agent-workspace/
;; doom.el).
(map! :after agent-shell
      :map agent-shell-mode-map
      "C-c w" agent-workspace-session-map
      :localleader
      :desc "Agent crew" "w" agent-workspace-session-map)

;; ====== CODE ======

(load! "agent-workspace/doom")          ; evil's states, asked without loading, git init, Doom's popups

;; ====== ON ======

;; What a crew's agent is told, after what every session is.
(add-hook '+my/agent-shell-context-functions #'+my/agent-workspace-agent-context t)
;; An agent other than Claude Code: its requests answered by its role's rules
;; (config/agent-shell/permissions.el).
(setq agent-workspace-session-rules-function #'+my/agent-shell-session-rules)
;; NO CREW HERE (a project not in git, or without a commit): a terminal
;; offered, git init typed in it.
(setq agent-workspace-no-crew-function #'+my/agent-workspace-git-init)
;; AN AGENT'S ISSUE SHOWN (I): Beads' issue view (config/agent-ui.el's,
;; config/beads.el). RET in the issue list reads one below the list (o
;; there: in the stage's place), the app's own reader; e there edits it in
;; Beads' issue view too.
(setq agent-workspace-open-issue-function #'+my/agent-ui-open-issue
      agent-workspace-issue-edit-function #'+my/agent-ui-open-issue)
;; AN ISSUE'S TYPE as the issue list draws it (config/beads/look.el, loaded
;; after this file, at startup; the workspace's parts later, when first
;; used): read there, never copied, the two never differ.
(after! agent-workspace-app-look
  (when (boundp '+my/beads--types-look)
    (setq agent-workspace-issue-types +my/beads--types-look)))
;; ITS AVATAR on its worktree's tabs (config/editor/tabs.el).
(add-hook '+my/tabs-prefix-functions #'+my/agent-workspace-tab-prefix)

;; Its agents named on their worktrees, the app's buffers where they belong,
;; its agents' canvases on their panes; the crews' agents stop with Emacs.
(agent-workspace-mode 1)
