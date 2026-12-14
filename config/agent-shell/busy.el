;;; $DOOMDIR/config/agent-shell/busy.el -*- lexical-binding: t; -*-
;; A working session's busy indicators, slower. Loaded from config/agent-shell.el.

;; BUSY INDICATORS
;; agent-shell animates them on a session's heartbeat: a timer started as a turn
;; starts, stopped as it ends, ticking 10 times a second. A tick whose frames
;; changed redraws the session's header line and its prompt's marker, where the
;; session shows; with agent-shell's frames, every tick. The frames stay
;; agent-shell's (`agent-shell-busy-indicator-frames',
;; `agent-shell-prompt-busy-frames'): the heartbeat ticks
;; `+my/agent-shell-busy-frames-per-second' times a second instead, set each
;; time a turn starts it, so a session opened before this loaded, or a changed
;; setting, follows from its next turn. Its ticks also tell agent-shell's
;; listeners that a turn started or waits for a permission: up to a tick later.

(defun +my/agent-shell-busy-rate-a (&rest args)
  "Before `agent-shell-heartbeat-start': its heartbeat (ARGS' :heartbeat)
ticking `+my/agent-shell-busy-frames-per-second' times a second (see above)."
  (when-let* ((heartbeat (plist-get args :heartbeat)))
    (map-put! heartbeat :beats-per-second +my/agent-shell-busy-frames-per-second)))

(advice-add 'agent-shell-heartbeat-start :before #'+my/agent-shell-busy-rate-a)
