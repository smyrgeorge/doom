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
