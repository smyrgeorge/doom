;;; tests/unit/test-presence.el -*- lexical-binding: t; -*-
;; config/presence.el: here, away or quiet; its hook; the commands (a note,
;; quiet until a time, SPC t a); quiet ending; away by itself (idle and not
;; in front, the screen locked: a stand-in ioreg / loginctl), back by
;; itself (a key, Emacs in front; not just after going away by hand); the
;; mode line; the system kept awake while away and something works (a
;; stand-in caffeinate). With config/agent-shell: a session's turn is
;; something working; a session is told how to ask.

(+test-load "config/emacs" "config/presence" "config/agent-shell")

(defmacro +test-presence (&rest body)
  "BODY from here, nothing timed, no inhibitor; the same after."
  (declare (indent 0))
  `(let ((+my/presence-change-functions (default-value '+my/presence-change-functions))
         (+my/presence-busy-functions nil))
     (cl-flet ((reset ()
                 (+my/presence-set 'here)
                 (setq +my/presence--grace 0)
                 (+my/presence--let-sleep)))
       (reset)
       (unwind-protect (progn ,@body)
         (reset)))))

(defun +test-presence--program (name script)
  "A stand-in program NAME running SCRIPT (sh), in a folder of its own: the
folder."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "presence/bin-") t))))
    (with-temp-file (expand-file-name name dir)
      (insert "#!/bin/sh\n" script "\n"))
    (set-file-modes (expand-file-name name dir) #o755)
    dir))

;; ====== THE STATES ======

(ert-deftest presence/here-by-default ()
  (should (eq (default-value '+my/presence--state) 'here))
  (should (eq (lookup-key doom-leader-map (kbd "t a")) #'+my/presence-toggle)))

(ert-deftest presence/each-change-said-once ()
  "The hook gets (OLD NEW) on a change, not when it stays; a state it
doesn't know: an error."
  (+test-presence
    (let (changes)
      (add-hook '+my/presence-change-functions (lambda (old new) (push (list old new) changes)))
      (+my/presence-set 'away :by 'idle)
      (+my/presence-set 'away :by 'idle)
      (+my/presence-set 'quiet :until (time-add nil 3600))
      (+my/presence-set 'here)
      (should (equal (nreverse changes) '((here away) (away quiet) (quiet here))))
      (should-error (+my/presence-set 'gone)))))

(ert-deftest presence/a-hook-failing-said-the-others-run ()
  (+test-presence
    (let (ran)
      (add-hook '+my/presence-change-functions (lambda (&rest _) (error "Broken")))
      (add-hook '+my/presence-change-functions (lambda (&rest _) (setq ran t)) t)
      (cl-letf (((symbol-function 'message) #'ignore))
        (+my/presence-set 'away))
      (should ran))))

;; ====== THE COMMANDS ======

(ert-deftest presence/away-with-a-note-and-back ()
  (+test-presence
    (cl-letf (((symbol-function 'read-string) (lambda (&rest _) "back at 15:00"))
              ((symbol-function 'message) #'ignore))
      (+my/presence-toggle)
      (should (eq (+my/presence) 'away))
      (should (equal (plist-get (+my/presence-info) :note) "back at 15:00"))
      (should (eq (plist-get (+my/presence-info) :by) 'hand))
      (should (plist-get (+my/presence-info) :since))
      (+my/presence-toggle)
      (should (eq (+my/presence) 'here))
      (should-not (plist-get (+my/presence-info) :note)))))

(ert-deftest presence/until-when ()
  "Quiet's end: \"08:00\" its next time (today, else tomorrow), \"2h\",
\"30m\"; anything else: nil."
  (let ((in-2h (+my/presence-parse-until "2h"))
        (next (+my/presence-parse-until "08:00")))
    (should (< (abs (- (float-time in-2h) (+ (float-time) 7200))) 2))
    (should (< (abs (- (float-time (+my/presence-parse-until "30m")) (+ (float-time) 1800))) 2))
    (should (equal (format-time-string "%H:%M" next) "08:00"))
    (should (time-less-p nil next))
    (should (< (- (float-time next) (float-time)) 86401))
    (should-not (+my/presence-parse-until "tomorrow"))))

(ert-deftest presence/quiet-then-away ()
  "Quiet until a time: then away (input brings you back)."
  (+test-presence
    (cl-letf (((symbol-function 'message) #'ignore))
      (+my/quiet (time-add nil 0.05)))
    (should (eq (+my/presence) 'quiet))
    (should (eq (plist-get (+my/presence-info) :by) 'hand))
    (sleep-for 0.2)
    (accept-process-output nil 0.05)
    (should (eq (+my/presence) 'away))
    (should (eq (plist-get (+my/presence-info) :by) 'quiet))))

;; ====== BY ITSELF ======

(ert-deftest presence/away-when-idle-and-not-in-front ()
  (+test-presence
    (cl-letf (((symbol-function '+my/presence-emacs-in-front-p) (lambda () t)))
      (+my/presence--idle-h))
    (should (eq (+my/presence) 'here))
    (cl-letf (((symbol-function '+my/presence-emacs-in-front-p) #'ignore))
      (+my/presence--idle-h))
    (should (eq (+my/presence) 'away))
    (should (eq (plist-get (+my/presence-info) :by) 'idle))))

(ert-deftest presence/back-on-a-key-not-right-after-going-away ()
  "A key: here again; but not in the seconds after going away by hand (the
keys that did it)."
  (+test-presence
    (cl-letf (((symbol-function 'message) #'ignore))
      (+my/away "lunch"))
    (+my/presence--input-h)
    (should (eq (+my/presence) 'away))
    (setq +my/presence--grace 0)
    (+my/presence--input-h)
    (should (eq (+my/presence) 'here))))

(ert-deftest presence/back-when-emacs-comes-to-the-front ()
  (+test-presence
    (+my/presence-set 'away :by 'idle)
    (cl-letf (((symbol-function 'frame-focus-state) (lambda (&rest _) nil)))
      (+my/presence--focus-h))
    (should (eq (+my/presence) 'away))
    (cl-letf (((symbol-function 'frame-focus-state) (lambda (&rest _) t)))
      (+my/presence--focus-h))
    (should (eq (+my/presence) 'here))))

(ert-deftest presence/what-says-the-screen-is-locked ()
  (should (+my/presence--locked-p "    | |   \"IOConsoleUsers\" = ({\"IOConsoleLocked\" = Yes,\"kCGSSessionOnConsoleKey\"=Yes})"))
  (should-not (+my/presence--locked-p "{\"IOConsoleLocked\" = No}"))
  (should (+my/presence--locked-p "yes\n"))
  (should-not (+my/presence--locked-p "no\n")))

(ert-deftest presence/away-when-the-screen-locks ()
  "macOS: ioreg says locked, Emacs not in front: away; in front: not asked."
  (+test-presence
    (+test-on-macos
      (let ((+my/presence-ioreg-program
             (expand-file-name "ioreg" (+test-presence--program "ioreg" "echo '{\"IOConsoleLocked\" = Yes}'"))))
        (cl-letf (((symbol-function '+my/presence-emacs-in-front-p) (lambda () t)))
          (+my/presence--check-lock)
          (should-not +my/presence--lock-process))
        (cl-letf (((symbol-function '+my/presence-emacs-in-front-p) #'ignore))
          (+my/presence--check-lock)
          (let ((end (+ (float-time) 3)))
            (while (and (eq (+my/presence) 'here) (< (float-time) end))
              (accept-process-output nil 0.02))))
        (should (eq (+my/presence) 'away))
        (should (eq (plist-get (+my/presence-info) :by) 'lock))
        ;; Nothing left behind: no buffer for its stderr (one named
        ;; /dev/null was), its own killed.
        (should-not (get-buffer "/dev/null"))
        (should-not (seq-find (lambda (b) (string-prefix-p " *presence-lock" (buffer-name b))) (buffer-list)))))))

(ert-deftest presence/the-timers ()
  "Started with Emacs: away by itself after +my/away-after minutes idle, the
lock checked every +my/presence-poll seconds; nil: none."
  (let ((timer-idle-list nil) (timer-list nil))
    (let ((+my/away-after 10) (+my/presence-poll 30))
      (+my/presence-start-h))
    (should (equal (timer--time +my/presence--idle-timer) (time-convert 600 'list)))
    (should (timerp +my/presence--lock-timer))
    (let ((+my/away-after nil) (+my/presence-poll nil))
      (+my/presence-start-h))
    (should-not +my/presence--idle-timer)
    (should-not +my/presence--lock-timer)))

;; ====== THE MODE LINE ======

(ert-deftest presence/mode-line ()
  (+test-presence
    (should (equal +my/presence--mode-line ""))
    (+my/presence-set 'away)
    (should (string-match-p "\\` ☾ away since [0-9][0-9]:[0-9][0-9] \\'" (substring-no-properties +my/presence--mode-line)))
    (+my/presence-set 'quiet :until (+my/presence-parse-until "08:00"))
    (should (equal (substring-no-properties +my/presence--mode-line) " ◌ quiet until 08:00 "))
    (let ((+my/presence-mode-line nil))
      (+my/presence-set 'away)
      (should (equal +my/presence--mode-line "")))
    (should (memq '+my/presence--mode-line global-mode-string))))

;; ====== KEPT AWAKE ======

(ert-deftest presence/kept-awake-while-away-and-something-works ()
  "Away and something works: the inhibitor runs; nothing works: stopped;
back: stopped; +my/away-keep-awake nil: never."
  (+test-presence
    (+test-on-macos
      (let ((exec-path (cons (+test-presence--program "caffeinate" "exec sleep 30") exec-path))
            (working t))
        (add-hook '+my/presence-busy-functions (lambda () working))
        (+my/presence-set 'away)
        (should (+my/presence-awake-p))
        (should (equal (process-command +my/presence--awake-process) '("caffeinate" "-i")))
        (setq working nil)
        (+my/presence--awake-tick)
        (should-not (+my/presence-awake-p))
        (setq working t)
        (+my/presence--awake-tick)
        (should (+my/presence-awake-p))
        (+my/presence-set 'here)
        (should-not (+my/presence-awake-p))
        (should-not (get-buffer "/dev/null"))
        (let ((+my/away-keep-awake nil))
          (+my/presence-set 'away)
          (should-not (+my/presence-awake-p)))))))

;; ====== YOUR AGENT ======

(ert-deftest presence/a-session-s-turn-keeps-it-awake ()
  (should (memq #'+my/agent-shell-busy-p (default-value '+my/presence-busy-functions)))
  (let ((session (+test-buffer "Claude Agent @ presence")))
    (unwind-protect
        (progn
          (with-current-buffer session (setq major-mode 'agent-shell-mode))
          (cl-letf (((symbol-function 'shell-maker-busy) (lambda () t)))
            (should (+my/agent-shell-busy-p)))
          (cl-letf (((symbol-function 'shell-maker-busy) #'ignore))
            (should-not (+my/agent-shell-busy-p))))
      (kill-buffer session))))

(ert-deftest presence/a-session-told-how-to-ask ()
  (should (memq #'+my/agent-shell-presence-context +my/agent-shell-context-functions))
  (should (string-search "(+my/presence)" (+my/agent-shell-presence-context))))
