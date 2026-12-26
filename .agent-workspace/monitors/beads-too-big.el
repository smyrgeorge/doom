;;; beads-too-big.el --- Monitor: clean up the Beads database when its journal has grown -*- lexical-binding: t; -*-
;; Every 30 minutes, the project's Beads database is cleaned up if its
;; journal (what bd wrote since the last time) is 150 MB or more: each bd
;; command opens the database again, and is slower the bigger that is. Not
;; while an agent works (or wakes, or waits on what it left running), nor
;; while a bd command runs, any project's: then the next time. A raised hand
;; doesn't hold it back: that agent waits for you.
;; 150 MB, measured on copies (doom-a63g), bd show: 0.2 s with no journal,
;; 0.55 s from the first write on, whatever is cleaned, 0.65 s at 150 MB,
;; 0.7 s at 230 MB, 0.95 s at 680 MB. Smaller, a cleanup gains next to nothing.
;; --skip-decay is needed: without it, bd gc deletes the issues closed more
;; than 90 days ago. Every issue and commit stays; --sandbox: nothing pushed.
;; bd runs without waiting: Emacs isn't frozen, no agent is woken. What it
;; did, or why it failed, is said in the room once it ends; its function
;; returns before that, so it returns (:quiet t): with nothing to do,
;; nothing is said, its firing only in the crew's log.
;; It runs once trusted: M-x agent-workspace-trust-monitor.
(agent-workspace-monitor
 :version 1
 :when (:every 30)
 :do (lambda (monitor _event)
       (let* ((project (plist-get monitor :project))
              (beads (expand-file-name ".beads" project))
              ;; Dolt's journal: always this name, gone once cleaned up.
              (journal (file-attribute-size
                        (file-attributes
                         (expand-file-name (concat "embeddeddolt/doom/.dolt/noms/" (make-string 32 ?v)) beads))))
              (say (lambda (text &optional level)
                     (agent-workspace-room-post project :kind 'monitor :monitor (plist-get monitor :name)
                                                :level level :text text))))
         (when (and journal
                    (>= journal 150000000)
                    (not (seq-some (lambda (agent)
                                     (memq (agent-workspace-agent-state agent) '(waking working waiting)))
                                   (agent-workspace-agents project))))
           (let ((process
                  (agent-workspace-monitor-run
                   monitor
                   ;; A bd running: nothing printed. bd failing: its error.
                   (list "sh" "-c"
                         "pgrep -x bd >/dev/null && exit 0
{ error=$(BEADS_DIR=\"$1\" bd --sandbox gc --skip-decay --full --force --json 2>&1 >&3); } 3>&1 ||
  printf '\\nfailed: %s\\n' \"$error\""
                         "beads-too-big" beads)
                   (lambda (done)
                     (let ((sizes (and (consp done) (alist-get 'dolt_gc done))))
                       (cond
                        (sizes
                         (funcall say (format "cleaned up the Beads database, its journal at %.0f MB: %.0f MB → %.0f MB"
                                              (/ journal 1e6)
                                              (/ (alist-get 'size_before_bytes sizes) 1e6)
                                              (/ (alist-get 'size_after_bytes sizes) 1e6))))
                        ((equal done ""))
                        (t (funcall say (format "couldn't clean up the Beads database: %s"
                                                (if (and (stringp done) (string-match "^failed: \\(.+\\)" done))
                                                    (match-string 1 done)
                                                  "bd gc's answer has no sizes"))
                                    'error)))))
                   :timeout 600)))
             ;; Killed, its callback isn't called.
             (add-function :after (process-sentinel process)
                           (lambda (process _event)
                             (when (eq (process-status process) 'signal)
                               (funcall say "couldn't clean up the Beads database: stopped before it ended" 'error))))))
         '(:quiet t))))
