;;; $DOOMDIR/config/agent-shell/nyan.el -*- lexical-binding: t; -*-
;; Nyan Cat in a session's mode line. Loaded from config/agent-shell.el.

;; NYAN CAT
;; A session's mode line shows Nyan Cat (nyan-mode) for where you are in the
;; conversation: doom-modeline's position draws it in a buffer where
;; `nyan-mode' is non-nil. Set in the session's buffer alone (with its width,
;; `+my/agent-shell-nyan-bar-length'), the mode never turned on: other
;; buffers keep their mode line.
;; Animated: nyan draws its next frame while `nyan-animation-timer' is a timer.
;; Ours, not nyan's (whose every frame redraws the current buffer's mode line,
;; whatever it is): each frame redraws the mode lines where the cat shows,
;; nothing else. doom-modeline draws it in the selected window alone (its
;; `doom-modeline-current-window', none while Emacs isn't in front), and nyan
;; in a window wide enough: a session's in another window, idle or not, is
;; never built again for a cat it doesn't show (~70 KB of garbage each time,
;; 5 times a second). With the cat shown nowhere, the animation stops; a
;; session's window shown, selected or resized, or Emacs coming to the front,
;; starts it again.
(defvar nyan-mode)
(defvar nyan-bar-length)
(defvar nyan-animation-timer)
(defvar nyan-animation-frame-interval)
(defvar nyan-current-frame)
(defvar nyan-minimum-window-width)
(defvar doom-modeline-current-window)
(defvar doom-modeline-always-visible-segments)
(declare-function nyan-stop-animation "ext:nyan-mode")

(defun +my/agent-shell-nyan-h ()
  "Nyan Cat in this session's mode line, animated (see above)."
  (when (require 'nyan-mode nil t)
    (setq-local nyan-mode t
                nyan-bar-length +my/agent-shell-nyan-bar-length)
    (add-hook 'window-state-change-functions #'+my/agent-shell-nyan-start nil t)
    (+my/agent-shell-nyan-start)))

(add-hook 'agent-shell-mode-hook #'+my/agent-shell-nyan-h)
(with-eval-after-load 'nyan-mode
  (add-function :after after-focus-change-function #'+my/agent-shell-nyan-start))

(defun +my/agent-shell-nyan-window-p (window)
  "Non-nil if WINDOW shows a session, wide enough for Nyan Cat (nyan's
`nyan-minimum-window-width')."
  (and (local-variable-p 'nyan-mode (window-buffer window))
       (>= (window-width window) nyan-minimum-window-width)))

(defun +my/agent-shell-nyan-windows ()
  "The windows whose mode line shows Nyan Cat (see above): the selected one,
or, the position among doom-modeline's segments shown in every window
\(`doom-modeline-always-visible-segments'), each visible one."
  (if (memq 'buffer-position (bound-and-true-p doom-modeline-always-visible-segments))
      (seq-filter #'+my/agent-shell-nyan-window-p (window-list-1 nil nil 'visible))
    (let ((window (bound-and-true-p doom-modeline-current-window)))
      (and (window-live-p window)
           (+my/agent-shell-nyan-window-p window)
           (list window)))))

(defun +my/agent-shell-nyan-frame ()
  "Nyan Cat's next frame, in the mode lines where it shows; the animation
stopped if it shows nowhere (see above)."
  ;; nyan's 6 frames (`nyan-animation-frames').
  (setq nyan-current-frame (% (1+ nyan-current-frame) 6))
  (if-let* ((windows (+my/agent-shell-nyan-windows)))
      (dolist (window windows)
        (with-current-buffer (window-buffer window)
          (force-mode-line-update)))
    (nyan-stop-animation)))

(defun +my/agent-shell-nyan-start (&rest _)
  "Nyan Cat's animation started if a visible window shows a session, unless
it runs already (ours or nyan's). A session's `window-state-change-functions'
and `after-focus-change-function' (see above): each frame checks where the
cat shows."
  (when (and (not (timerp nyan-animation-timer))
             (get-window-with-predicate #'+my/agent-shell-nyan-window-p nil 'visible))
    (setq nyan-animation-timer
          (run-at-time nyan-animation-frame-interval nyan-animation-frame-interval
                       #'+my/agent-shell-nyan-frame))))
