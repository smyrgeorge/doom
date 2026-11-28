;;; $DOOMDIR/config/agent-workflow/context.el -*- lexical-binding: t; -*-
;; What an agent of agent workflow's pool is told. Loaded from
;; config/agent-workflow.el.

;; WHAT THE AGENT IS TOLD: through this config's (config/agent-shell/
;; context.el), which tells every session about Emacs itself (also the
;; agents that take no system prompt): an agent of the pool, its job; every
;; session, where the skill is.
(defun +my/agent-workflow-agent-context ()
  "What an agent of the pool starting is told (`agent-workflow-agent-context');
nil for any other session, the pool not loaded (none of its agents then)."
  (and (featurep 'agent-workflow-pool) (agent-workflow-agent-context)))

