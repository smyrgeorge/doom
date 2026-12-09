;;; $DOOMDIR/config/lsp/shutdown.el -*- lexical-binding: t; -*-
;; Servers with no buffer left shut down. Loaded from config/lsp.el.

;; SERVERS WITH NO BUFFER SHUT DOWN
;; Doom waits `+lsp-defer-shutdown' seconds (3) once a server's last buffer
;; closes before shutting it down (reopening it meanwhile keeps the server),
;; but with one timer for all: a buffer closed meanwhile, in another project
;; (a workspace's or a pane's tabs closed one after another), cancelled the
;; first one's, and those servers ran on with no buffer for the rest of the
;; session (tsgo, eslint, html-ls and bash-ls, ~250 MB, after two days). The
;; timer, as it runs, now shuts down every server left with no buffer, not
;; only the last buffer's (`lsp-keep-workspace-alive' still keeps them all).
(declare-function lsp-session "lsp-mode")
(declare-function lsp--session-workspaces "lsp-mode")
(declare-function lsp--workspace-buffers "lsp-mode")
(declare-function lsp-buffer-live-p "lsp-mode")
(defvar lsp-keep-workspace-alive)
(defvar lsp-restart)
(defvar lsp--cur-workspace)
(defvar lsp--buffer-workspaces)
(defvar +lsp-defer-shutdown)

(defvar +my/lsp--shutdown-timer nil
  "The timer shutting down the servers left with no buffer (see above).")

(defun +my/lsp--idle-workspaces ()
  "The workspaces (servers) whose buffers are all gone."
  (seq-remove (lambda (workspace)
                (seq-some #'lsp-buffer-live-p (lsp--workspace-buffers workspace)))
              (lsp--session-workspaces (lsp-session))))

(defun +my/lsp-shutdown-idle (&optional shutdown)
  "Shut down the servers left with no buffer (see above), each with SHUTDOWN
\(`lsp--shutdown-workspace' as it is unadvised; default: as advised, so a
few seconds later)."
  (dolist (workspace (+my/lsp--idle-workspaces))
    (let ((lsp--cur-workspace workspace)
          (lsp--buffer-workspaces (list workspace))
          (lsp-restart 'ignore))
      (funcall (or shutdown #'lsp--shutdown-workspace)))))

(defun +my/lsp-defer-shutdown-a (fn &optional restart)
  "Around `lsp--shutdown-workspace', instead of Doom's
`+lsp-defer-server-shutdown-a': a few seconds later, every server left with
no buffer shut down (see above)."
  (if (or (bound-and-true-p lsp-keep-workspace-alive)
          restart
          (not (bound-and-true-p +lsp-defer-shutdown))
          (eql +lsp-defer-shutdown 0))
      (funcall fn restart)
    (when (timerp +my/lsp--shutdown-timer)
      (cancel-timer +my/lsp--shutdown-timer))
    (setq +my/lsp--shutdown-timer
          (run-at-time (if (numberp +lsp-defer-shutdown) +lsp-defer-shutdown 3) nil
                       (lambda ()
                         (setq +my/lsp--shutdown-timer nil)
                         (+my/lsp-shutdown-idle fn))))))

(after! lsp-mode
  (advice-remove #'lsp--shutdown-workspace '+lsp-defer-server-shutdown-a)
  (advice-add #'lsp--shutdown-workspace :around #'+my/lsp-defer-shutdown-a))
