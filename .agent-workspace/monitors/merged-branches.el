;;; merged-branches.el --- Monitor: delete the crew's merged branches -*- lexical-binding: t; -*-
;; Every 2 hours, the crew's issue branches fully merged into main are
;; deleted: local ones only, nothing pushed or deleted on origin. An issue's
;; branch is TYPE/doom-ID-..., as agent-workspace names it (feat/, fix/,
;; task/, chore/, docs/ and bd's other types); never main, an agent's
;; agent/NAME, or a branch of yours named otherwise. Never one checked out
;; in a worktree either (an agent's, even while it naps), and only with
;; git branch -d, which refuses a branch not merged. git runs without
;; waiting: Emacs isn't frozen, no agent is woken. The branches it deleted
;; are said in the room once git has deleted them; with none, nothing is.
;; Its function returns before git ends, so it returns (:quiet t): its
;; firing isn't said in the room, only in the crew's log.
;; It runs once trusted: M-x agent-workspace-trust-monitor.
(agent-workspace-monitor
 :version 1
 :when (:every 120)
 :do (lambda (monitor _event)
       (let ((issue-branch
              "\\`\\(?:feat\\|fix\\|task\\|chore\\|docs\\|epic\\|decision\\|spike\\|story\\|milestone\\)/doom-[0-9a-z]+\\(?:\\.[0-9]+\\)*\\(?:-[0-9a-z-]*\\)?\\'"))
         ;; The local branches merged into main, each with the worktree it's
         ;; checked out in (none: empty).
         (agent-workspace-monitor-run
          monitor
          '("git" "for-each-ref" "--merged=main" "--format=%(refname:short)%09%(worktreepath)" "refs/heads/")
          (lambda (merged)
            (when-let* ((branches (and (stringp merged)
                                       (seq-keep (lambda (line)
                                                   (pcase (split-string line "\t")
                                                     (`(,branch "")
                                                      (and (string-match-p issue-branch branch) branch))))
                                                 (split-string merged "\n" t)))))
              ;; One at a time: what git refuses (checked out since, not
              ;; merged in HEAD or its upstream) is skipped; the deleted are
              ;; printed.
              (agent-workspace-monitor-run
               monitor
               (append '("sh" "-c"
                         "for b; do git branch -d \"$b\" >/dev/null 2>&1 && printf '%s\\n' \"$b\"; done; exit 0"
                         "merged-branches")
                       branches)
               (lambda (deleted)
                 (when-let* ((deleted (and (stringp deleted) (split-string deleted "\n" t))))
                   (agent-workspace-room-post
                    (plist-get monitor :project)
                    :kind 'monitor :monitor (plist-get monitor :name)
                    :text (format "deleted %d merged %s: %s" (length deleted)
                                  (if (cdr deleted) "branches" "branch")
                                  (string-join deleted ", ")))))))))
         '(:quiet t))))
