;;; refresh-idle.el --- Monitor: the lead and the scribe started again, fresh, after 10 minutes at rest -*- lexical-binding: t; -*-
;; The roles with no labels never loop through issues, so they keep one
;; conversation, each turn reading all of it again: the lead's turns were $82
;; of the crew's $574 over 7 days (2026-12-20). Once at the desk or done 10
;; minutes since its last turn ended, each is started again, fresh, as r does:
;; its worktree, branch and issue stay, its conversation goes. The room says
;; it, with why: "ada started again, fresh: 10m idle". Not while something
;; would be lost (its hand raised, an event or a prompt queued for it, its
;; background work, text typed at its prompt): it waits for its next rest.
;; 10 minutes is the user's choice (their prompt cache keeps an hour); what
;; matters goes in issues and memories, as a restart loses the rest.
;; It runs once trusted: M-x agent-workspace-trust-monitor.
(agent-workspace-monitor
 :version 1
 :when (:idle 10 :agents ("#lead" "#scribe"))
 :do (:restart))
