;;; $DOOMDIR/config/presence/awake.el -*- lexical-binding: t; -*-
;; The system kept from sleeping while you're away and an agent works
;; (config/presence.el, KEEPING THE MAC AWAKE). Loaded from config/presence.el.
;;
;; While away or quiet, checked every `+my/presence-awake-check' seconds:
;; something works (`+my/presence-busy-functions': your agent's sessions,
;; config/agent-shell/presence.el) and `+my/away-keep-awake': an inhibitor
;; runs (macOS's caffeinate -i, Linux's systemd-inhibit), else it's stopped.
;; Back: stopped, the checks too.

(defvar +my/presence-busy-functions nil
  "Functions called with no argument: non-nil if something works that the
system's sleep would stop (an agent's turn). Any non-nil: kept awake.")

(defvar +my/presence-awake-check 60
  "Seconds between checks, while away, of whether something works.")

(defvar +my/presence--awake-timer nil "The checks while away.")
(defvar +my/presence--awake-process nil "The inhibitor, while it runs.")

(defun +my/presence--inhibitor ()
  "The command holding the system's idle sleep off, or nil."
  (cond ((and (+my/macos-p) (executable-find "caffeinate")) (list "caffeinate" "-i"))
        ((executable-find "systemd-inhibit")
         (list "systemd-inhibit" "--what=idle:sleep" "--who=Emacs"
               "--why=Your agents are working while you're away" "sleep" "infinity"))))

(defun +my/presence-awake-p ()
  "Non-nil if the system is being kept awake."
  (process-live-p +my/presence--awake-process))

(defun +my/presence--busy-p ()
  (run-hook-with-args-until-success '+my/presence-busy-functions))

(defun +my/presence--keep-awake ()
  "The inhibitor started, if it isn't running."
  (unless (+my/presence-awake-p)
    (when-let* ((command (+my/presence--inhibitor)))
      (setq +my/presence--awake-process
            ;; No buffer: its output and stderr dropped (:stderr takes a
            ;; buffer, not a file: null-device made one named /dev/null).
            (make-process :name "presence-awake" :command command :noquery t
                          :connection-type 'pipe :buffer nil)))))

(defun +my/presence--let-sleep ()
  "The inhibitor stopped, if it runs."
  (when (process-live-p +my/presence--awake-process)
    (delete-process +my/presence--awake-process))
  (setq +my/presence--awake-process nil))

(defun +my/presence--awake-tick ()
  "Away: kept awake while something works, else let sleep."
  (if (and +my/away-keep-awake
           (not (eq (+my/presence) 'here))
           (+my/presence--busy-p))
      (+my/presence--keep-awake)
    (+my/presence--let-sleep)))

(defun +my/presence--awake-h (_old new)
  "The state changed (`+my/presence-change-functions'): away or quiet, the
checks start (one at once); here, they stop and the system may sleep."
  (when (timerp +my/presence--awake-timer)
    (cancel-timer +my/presence--awake-timer)
    (setq +my/presence--awake-timer nil))
  (if (eq new 'here)
      (+my/presence--let-sleep)
    (+my/presence--awake-tick)
    (setq +my/presence--awake-timer
          (run-with-timer +my/presence-awake-check +my/presence-awake-check #'+my/presence--awake-tick))))

(add-hook '+my/presence-change-functions #'+my/presence--awake-h)
