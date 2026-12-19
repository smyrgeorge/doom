;;; $DOOMDIR/config/treemacs/processes.el -*- lexical-binding: t; -*-
;; treemacs's processes, on pipes. Loaded from config/treemacs.el.

;; ON PIPES
;; treemacs asks python, through pfuture, which folders show as one
;; (`treemacs-collapse-dirs') and what git says of its files, then reads what
;; it printed (`read'). `pfuture-new' starts it as `process-connection-type'
;; says: a pseudo-terminal by default (pfuture's other way, `pfuture-callback',
;; uses a pipe). On macOS a pseudo-terminal's output can be lost: python
;; printed it and exited 0, Emacs busy meanwhile (the timers it runs while
;; treemacs waits: a crew's panel, workflow runs), and Emacs read nothing.
;; (read "") failed then, "End of file during parsing", and treemacs didn't
;; open: every time it first opened on a crew's project just after two runs
;; started there. On a pipe, what python printed waits until Emacs reads it.

(defadvice! +my/treemacs-on-pipes-a (fn &rest command)
  "`pfuture-new' (FN) with COMMAND, on a pipe (see above)."
  :around #'pfuture-new
  (let ((process-connection-type nil))
    (apply fn command)))

;; A WAIT WITH AN END
;; treemacs waits for those processes to end (`pfuture-await-to-finish') as
;; it draws the tree, with no limit: one that never ended, or whose end Emacs
;; never heard, froze Emacs. An end-to-end test stuck 3 minutes while treemacs
;; drew its tree most likely was (doom-u8b6). Now it waits
;; `+my/treemacs-process-timeout' seconds at most, then stops the process:
;; treemacs takes it as failed, and draws the tree without what it would have
;; said (its folders not shown as one, no git status), as when python fails.
;; Innermost of the wait's advice: the follow's (`+my/treemacs-waiting-a')
;; waits through it.
(defun +my/treemacs-process-timeout-a (fn process)
  "`pfuture-await-to-finish' (FN) of PROCESS, `+my/treemacs-process-timeout'
seconds at most (see above)."
  ;; As FN does first: no sentinel deletes its stderr's process meanwhile.
  (set-process-sentinel process nil)
  (let ((end (+ (float-time) +my/treemacs-process-timeout))
        (inhibit-quit nil))
    (while (and (process-live-p process) (< (float-time) end))
      (accept-process-output process 0.1)))
  (when (process-live-p process)
    (delete-process process)
    (message "treemacs: %s still running after %s s, stopped"
             (string-join (mapcar #'file-name-nondirectory (seq-take (process-command process) 3)) " ")
             +my/treemacs-process-timeout))
  (funcall fn process))

(advice-add 'pfuture-await-to-finish :around #'+my/treemacs-process-timeout-a '((depth . 100)))
