;;; $DOOMDIR/config/presence/auto.el -*- lexical-binding: t; -*-
;; Away by itself, back by itself (config/presence.el, AWAY BY ITSELF).
;; Loaded from config/presence.el.

(defvar +my/presence-ioreg-program "/usr/sbin/ioreg"
  "macOS's registry tool, for the screen being locked (the tests use a
stand-in).")

(defvar +my/presence--idle-timer nil "The idle timer for away by itself.")
(defvar +my/presence--lock-timer nil "The timer checking the screen's lock.")
(defvar +my/presence--lock-process nil "The check running, if one is.")

;; EMACS IN FRONT
(defun +my/presence-emacs-in-front-p ()
  "Non-nil if a frame of Emacs has the focus. Not known (a terminal that
doesn't say): taken as in front. Not the daemon's first frame (it's no
window)."
  (seq-some (lambda (frame)
              (and (not (frame-initial-p frame))
                   (frame-focus-state frame)))
            (frame-list)))

;; AWAY BY ITSELF
(defun +my/presence--idle-h ()
  "Emacs idle `+my/away-after' minutes: away, if it isn't in front."
  (when (and (eq (+my/presence) 'here)
             (not (+my/presence-emacs-in-front-p)))
    (+my/presence-set 'away :by 'idle)))

(defun +my/presence--locked-p (output)
  "Non-nil if OUTPUT (the check's) says the screen is locked: macOS's
ioreg (\"IOConsoleLocked\" = Yes), Linux's loginctl (yes)."
  (and (string-match-p "\"IOConsoleLocked\" = Yes\\|\\`yes\\'" (string-trim output)) t))

(defun +my/presence--lock-command ()
  "The command saying whether the screen is locked, or nil."
  (if (+my/macos-p)
      (and (file-executable-p +my/presence-ioreg-program)
           (list +my/presence-ioreg-program "-n" "Root" "-d1" "-k" "IOConsoleLocked"))
    (and (executable-find "loginctl")
         (list "loginctl" "show-session" (or (getenv "XDG_SESSION_ID") "self")
               "-p" "LockedHint" "--value"))))

(defun +my/presence--check-lock ()
  "While here and Emacs isn't in front: is the screen locked? Asked of a
process, its answer read when it ends (never waited for); locked: away."
  (when-let* (((eq (+my/presence) 'here))
              ((not (+my/presence-emacs-in-front-p)))
              ((not (process-live-p +my/presence--lock-process)))
              (command (+my/presence--lock-command)))
    (let ((buffer (generate-new-buffer " *presence-lock*")))
      (setq +my/presence--lock-process
            (make-process
             :name "presence-lock" :buffer buffer :command command :noquery t
             ;; Its stderr with its output, in its buffer (killed after).
             ;; Not :stderr null-device: :stderr takes a buffer, so Emacs
             ;; made one named /dev/null, filled at each check.
             :connection-type 'pipe
             :sentinel (lambda (process _event)
                         (unless (process-live-p process)
                           (let ((output (with-current-buffer (process-buffer process) (buffer-string))))
                             (kill-buffer (process-buffer process))
                             (when (and (eq (+my/presence) 'here) (+my/presence--locked-p output))
                               (+my/presence-set 'away :by 'lock))))))))))

;; BACK BY ITSELF
(defun +my/presence--back ()
  "You're at Emacs again: here, unless you just went away by hand."
  (when (and (not (eq +my/presence--state 'here))
             (> (float-time) +my/presence--grace))
    (+my/presence-set 'here)))

(defun +my/presence--input-h ()
  "A key or a click (in `pre-command-hook'): back."
  (unless (eq +my/presence--state 'here)
    (+my/presence--back)))

(defun +my/presence--focus-h ()
  "Emacs's frames' focus changed (`after-focus-change-function'): in front
again, back."
  (when (and (not (eq +my/presence--state 'here))
             (seq-some (lambda (frame) (eq (frame-focus-state frame) t)) (frame-list)))
    (+my/presence--back)))

;; STARTED
(defun +my/presence-start-h ()
  "The timers for away by itself, once Emacs has started."
  (when (timerp +my/presence--idle-timer) (cancel-timer +my/presence--idle-timer))
  (when (timerp +my/presence--lock-timer) (cancel-timer +my/presence--lock-timer))
  (setq +my/presence--idle-timer (and +my/away-after
                                      (run-with-idle-timer (* 60 +my/away-after) t #'+my/presence--idle-h))
        +my/presence--lock-timer (and +my/presence-poll
                                      (run-with-timer +my/presence-poll +my/presence-poll #'+my/presence--check-lock))))

(add-hook 'emacs-startup-hook #'+my/presence-start-h)
(add-hook 'pre-command-hook #'+my/presence--input-h)
(add-function :after after-focus-change-function #'+my/presence--focus-h)
