;;; $DOOMDIR/config/agent-workflow/crew.el -*- lexical-binding: t; -*-
;; The agent workspace's crew and agent workflow's runs, side by side.
;; Loaded from config/agent-workflow.el.
;;
;; A run on an issue a crew agent holds (given it by you or by the crew)
;; is refused: both would work on it. Every other run runs: one on no
;; ticket or a task takes no issue, and one on an issue no agent holds
;; marks it in progress as it starts, which the crew gives to no agent (it
;; gives ready issues). Read from the crew's agents in this Emacs, never
;; requiring it.

(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")

(defun +my/agent-workflow-crew-holds (project issue)
  "Why a run may not take ISSUE of PROJECT: an agent of PROJECT's
agent-workspace crew holds it; nil if none does. One of
`agent-workflow-issue-busy-functions'."
  (when-let* (((featurep 'agent-workspace-core))
              (agent (seq-find (lambda (agent) (equal (agent-workspace-agent-issue agent) issue))
                               (ignore-errors (agent-workspace-agents project)))))
    (format "%s is %s's, in the agent-workspace crew of %s: a run would work on it too"
            issue (agent-workspace-agent-name agent)
            (file-name-nondirectory (directory-file-name project)))))
