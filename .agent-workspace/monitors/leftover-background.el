;;; leftover-background.el --- Monitor: a looping agent asked to stop what it left running -*- lexical-binding: t; -*-
;; Every 5 minutes, a looping agent whose turn is over but that waits on
;; what it left running in the background (a command, a watcher: its state
;; waiting), holding no issue, is asked to stop it: its loop takes its next
;; issue only at rest, nothing of it in the background. Not at the first
;; check that finds it so, only once it was so at the check before too, 5
;; to 10 minutes after its turn ended: a command about to end is left to
;; end. Asked once per leftover: the message starts a turn, after which
;; the agent rests (it stopped it), or waits again, a leftover of its own,
;; asked in turn at the second check that finds it so. After 3 asks with
;; it still waiting, you're told in the Activity panel, and it's asked no
;; more until it rests (at the desk, done or napping). It kills nothing:
;; the agent decides, stopping it or saying why it's still needed. It runs
;; no command and waits for nothing. Asking nobody, it returns (:quiet t):
;; its firing isn't said in the room, only in the crew's log.
;; It runs once trusted: M-x agent-workspace-trust-monitor.
(agent-workspace-monitor
 :version 1
 :when (:every 5)
 :do (lambda (monitor event)
       ;; What the checks found of each agent: :seen, when one last found it
       ;; so (a `float-time'; nil once it's asked or its turn runs), :asks,
       ;; :told.  Weak: an agent gone from its crew is forgotten.
       (defvar +leftover-background--agents (make-hash-table :test #'eq :weakness 'key))
       (let* ((name (plist-get monitor :name))
              (project (plist-get monitor :project))
              (now (float-time))
              ;; The check before, not one before a pause: twice its minutes.
              (gap (* 2 60 (or (plist-get event :minutes) 5)))
              (asks-before-telling 3)
              (asked nil))
         (dolist (agent (agent-workspace-agents project))
           (let* ((known (gethash agent +leftover-background--agents))
                  (state (agent-workspace-agent-state agent))
                  (looping (and (agent-workspace-loop-p agent) (not (agent-workspace-agent-issue agent)))))
             (cond
              ;; Its turn running (asked, or something else): its next wait
              ;; is a leftover of its own, its asks counted on.
              ((and known looping (memq state '(working hand)))
               (puthash agent (plist-put known :seen nil) +leftover-background--agents))
              ;; At rest, its loop off, an issue held, its session gone...
              ((not (and looping (eq state 'waiting)))
               (remhash agent +leftover-background--agents))
              ;; Told already: nothing until it rests.
              ((plist-get known :told))
              ;; The first check to find it so.
              ((not (and (plist-get known :seen) (<= (- now (plist-get known :seen)) gap)))
               (puthash agent (plist-put known :seen now) +leftover-background--agents))
              ;; Asked enough: you're told, once.
              ((>= (or (plist-get known :asks) 0) asks-before-telling)
               (puthash agent (plist-put known :told t) +leftover-background--agents)
               (agent-workspace-room-post
                project :kind 'monitor :monitor name :level 'warning
                :text (format "%s asked %d times to stop what it left running, still %s: its loop takes no issue"
                              (agent-workspace-agent-name agent) asks-before-telling
                              (agent-workspace-state-text agent))))
              (t
               (agent-workspace-send
                agent
                (format "Monitor %s: your turn is over, but you left something running in the background (%s), and it keeps your loop from taking your next issue. Stop it unless it's still needed, and say which."
                        name (agent-workspace-state-text agent))
                :submit t :no-branch t)
               (setq known (plist-put known :asks (1+ (or (plist-get known :asks) 0))))
               (puthash agent (plist-put known :seen nil) +leftover-background--agents)
               (push (agent-workspace-agent-name agent) asked)))))
         (if asked
             (list :did (format "asked %s to stop what %s left running"
                                (string-join (reverse asked) ", ") (if (cdr asked) "they" "it")))
           '(:quiet t)))))
