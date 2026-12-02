;;; $DOOMDIR/config/agent-shell/submit.el -*- lexical-binding: t; -*-
;; Enter in a long session froze Emacs (doom-djc.63). Loaded from
;; config/agent-shell.el.
;;
;; On every submit, shell-maker (`shell-maker--eval-input-on-buffer-v2')
;; walks the whole session buffer to build every past exchange (a substring
;; each, trimmed) and hands them to the shell's executor as :history.
;; agent-shell's executor never reads it (only :buffer): the work was thrown
;; away, and it grows with the session: 1.2 s per Enter in a 2 MB one, a
;; third of it garbage collection. That one extraction is skipped for
;; agent-shell's submits; shell-maker's other uses of the history (its
;; transcript restore, anything the executor itself asks for) are other
;; calls, untouched. Any other shell-maker shell (chatgpt-shell, which sends
;; the history to its model) is left alone.

(defvar +my/agent-shell--skip-history nil
  "Non-nil while an agent-shell submit's history, unused, is still to be
skipped (see above).")

(defun +my/agent-shell-submit-without-history-a (fn &rest args)
  "`shell-maker--eval-input-on-buffer-v2' in an agent-shell session: its
first history extraction, the :history agent-shell never reads, skipped."
  (let ((+my/agent-shell--skip-history (derived-mode-p 'agent-shell-mode)))
    (apply fn args)))

(defun +my/agent-shell-history-skipped-a (fn &rest args)
  "`shell-maker--extract-history': nil, once, for an agent-shell submit (see
above); else as it is."
  (if +my/agent-shell--skip-history
      (setq +my/agent-shell--skip-history nil)
    (apply fn args)))

(advice-add 'shell-maker--eval-input-on-buffer-v2 :around #'+my/agent-shell-submit-without-history-a)
(advice-add 'shell-maker--extract-history :around #'+my/agent-shell-history-skipped-a)
