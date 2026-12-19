;;; unstick.el --- Monitor: report a stalled agent to the lead -*- lexical-binding: t; -*-
;; An agent holding an issue with no progress for 20 minutes (no tool call, no
;; change of state, no commit), or a command past 3 times its usual time, is
;; reported to the lead, ada: who stalled and on what is added under the text.
;; The lead acts on it by its role's standing permission
;; (.agent-workspace/roles/lead.md), which takes only a message naming this
;; monitor: hence the text's first words. Tried 3 times, 15 minutes apart,
;; then the user is told.
;; It runs once trusted: M-x agent-workspace-trust-monitor.
(agent-workspace-monitor
 :version 1
 :when (:stalled 20)
 :do (:send "Monitor unstick: an agent has stalled (below). Check it, then nudge it or stop its hung command, as your role allows, and tell the user what you found and what you did."
            :to "ada")
 :tries 3 :cooldown 15
 :then (:tell-user))
