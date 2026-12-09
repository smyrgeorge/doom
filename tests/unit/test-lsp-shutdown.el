;;; tests/unit/test-lsp-shutdown.el -*- lexical-binding: t; -*-
;; config/lsp/shutdown.el: a few seconds after a server's last buffer closes,
;; every server left with no buffer shuts down (Doom's one timer kept only the
;; last buffer's). Workspaces are stand-ins: symbols, their buffers listed in
;; `servers'.

(load (expand-file-name "../helper-lsp" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +lsp-defer-shutdown)

(defmacro +test-lsp-shutdown (servers &rest body)
  "BODY with lsp's session holding SERVERS ((WORKSPACE BUFFER-LIVE-P...)...),
`run-at-time' recording its function in `timers' instead, the shut-down
workspaces pushed on `shut'."
  (declare (indent 1))
  `(let ((servers ,servers) (timers nil) (shut nil) (+lsp-defer-shutdown 3)
         (lsp-keep-workspace-alive nil) (+my/lsp--shutdown-timer nil))
     (cl-letf (((symbol-function 'lsp-session) (lambda () 'session))
               ((symbol-function 'lsp--session-workspaces) (lambda (_) (mapcar #'car servers)))
               ((symbol-function 'lsp--workspace-buffers) (lambda (w) (cdr (assq w servers))))
               ((symbol-function 'lsp-buffer-live-p) #'identity)
               ((symbol-function 'run-at-time)
                (lambda (_time _repeat fn &rest _) (push fn timers) (timer-create))))
       (let ((inner (lambda (&optional _restart) (push lsp--cur-workspace shut))))
         ,@body))))

(ert-deftest lsp-shutdown/instead-of-doom-s ()
  (should (advice-member-p #'+my/lsp-defer-shutdown-a #'lsp--shutdown-workspace)))

(ert-deftest lsp-shutdown/every-server-left-with-no-buffer ()
  "Two projects' last buffers closed within the delay: one timer, and both
projects' servers shut down as it runs; one still with a buffer kept."
  (+test-lsp-shutdown '((tsgo nil) (eslint nil) (bash-ls nil) (pyright t))
    (let ((lsp--cur-workspace 'tsgo)) (+my/lsp-defer-shutdown-a inner))
    (let ((lsp--cur-workspace 'bash-ls)) (+my/lsp-defer-shutdown-a inner))
    (should-not shut)                           ; waits
    (should (= (length timers) 2))              ; the first cancelled
    (funcall (car timers))
    (should (equal (sort (mapcar #'symbol-name shut) #'string<) '("bash-ls" "eslint" "tsgo")))
    (should-not +my/lsp--shutdown-timer)))

(ert-deftest lsp-shutdown/at-once-when-kept-alive-or-restarting ()
  (+test-lsp-shutdown '((tsgo nil))
    (let ((lsp--cur-workspace 'tsgo))
      (let ((lsp-keep-workspace-alive t)) (+my/lsp-defer-shutdown-a inner))
      (+my/lsp-defer-shutdown-a inner 'restart)
      (let ((+lsp-defer-shutdown 0)) (+my/lsp-defer-shutdown-a inner)))
    (should (equal shut '(tsgo tsgo tsgo)))
    (should-not timers)))
