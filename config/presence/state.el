;;; $DOOMDIR/config/presence/state.el -*- lexical-binding: t; -*-
;; Here, away or quiet: the state, its changes, the commands, the mode line
;; (config/presence.el, THE STATES). Loaded from config/presence.el.

(defvar +my/presence--state 'here "here, away or quiet.")
(defvar +my/presence--since nil "When the state began (a time), or nil.")
(defvar +my/presence--note nil "Away's note (\"back at 15:00\"), or nil.")
(defvar +my/presence--until nil "Quiet's end (a time), or nil.")
(defvar +my/presence--by nil
  "What set the state: hand (a command), idle, lock, or another module's
name (telegram: from your phone).")
(defvar +my/presence--grace 0
  "Until when (`float-time') input doesn't bring you back: the keys that
just set you away by hand.")
(defvar +my/presence--quiet-timer nil "Quiet's end, timed.")

(defvar +my/presence-change-functions nil
  "Functions called with (OLD NEW) when the state changes (here, away,
quiet). One failing is said; the others still run.")

(defvar +my/presence-grace-seconds 5
  "Seconds after going away by hand during which input doesn't bring you
back.")

;; THE STATE
(defun +my/presence ()
  "Where you are: here, away or quiet."
  +my/presence--state)

(defun +my/presence-info ()
  "The state as a plist: :state :since :note :until :by."
  (list :state +my/presence--state :since +my/presence--since :note +my/presence--note
        :until +my/presence--until :by +my/presence--by))

(cl-defun +my/presence-set (state &key note until by)
  "Set the state to STATE (here, away, quiet): away's NOTE, quiet's UNTIL (a
time), BY what (hand, idle, lock, or a module's name). The hook runs if it
changed; the mode line says it."
  (unless (memq state '(here away quiet))
    (error "No presence %s: here, away or quiet" state))
  (let ((old +my/presence--state))
    (setq +my/presence--state state
          +my/presence--since (unless (eq state 'here) (or (and (eq state old) +my/presence--since) (current-time)))
          +my/presence--note (and (eq state 'away) note)
          +my/presence--until (and (eq state 'quiet) until)
          +my/presence--by (unless (eq state 'here) by))
    (when (timerp +my/presence--quiet-timer)
      (cancel-timer +my/presence--quiet-timer)
      (setq +my/presence--quiet-timer nil))
    (when (and (eq state 'quiet) until)
      (setq +my/presence--quiet-timer
            (run-at-time (max 0 (float-time (time-subtract until (current-time)))) nil
                         #'+my/presence--quiet-over)))
    (+my/presence--update-mode-line)
    (unless (eq old state)
      (dolist (function +my/presence-change-functions)
        (condition-case err
            (funcall function old state)
          (error (message "Presence: %s failed: %s" function (error-message-string err))))))
    state))

(defun +my/presence--quiet-over ()
  "Quiet's time is over: away (input brings you back, here)."
  (setq +my/presence--quiet-timer nil)
  (when (eq +my/presence--state 'quiet)
    (+my/presence-set 'away :by 'quiet)))

;; THE COMMANDS
(defun +my/presence--by-hand (state &rest args)
  "STATE set by hand: input during the next seconds doesn't bring you back."
  (setq +my/presence--grace (+ (float-time) +my/presence-grace-seconds))
  (apply #'+my/presence-set state :by 'hand args))

(defun +my/here ()
  "You're at Emacs."
  (interactive)
  (+my/presence-set 'here)
  (message "Presence: here"))

(defun +my/away (&optional note)
  "You're away, with NOTE if you leave one (\"back at 15:00\")."
  (interactive (list (let ((note (read-string "Away; a note (when you're back), or none: ")))
                       (unless (string-empty-p (string-trim note)) (string-trim note)))))
  (+my/presence--by-hand 'away :note note)
  (message "Presence: away%s" (if note (format " (%s)" note) "")))

(defun +my/presence-parse-until (text)
  "TEXT as quiet's end: \"08:00\" (its next time), \"2h\", \"30m\". Nil if
it's neither."
  (let ((text (string-trim text)))
    (cond ((string-match "\\`\\([0-9]+\\)\\s-*\\(h\\|m\\)\\'" text)
           (time-add (current-time) (* (string-to-number (match-string 1 text))
                                       (if (equal (match-string 2 text) "h") 3600 60))))
          ((string-match "\\`\\([0-9]\\{1,2\\}\\):\\([0-9]\\{2\\}\\)\\'" text)
           (let* ((now (decode-time))
                  (then (encode-time (list 0 (string-to-number (match-string 2 text))
                                           (string-to-number (match-string 1 text))
                                           (decoded-time-day now) (decoded-time-month now) (decoded-time-year now)
                                           nil -1 (decoded-time-zone now)))))
             (if (time-less-p then (current-time)) (time-add then 86400) then))))))

(defun +my/quiet (until)
  "Quiet until UNTIL (a time): nothing sent anywhere till then, away after."
  (interactive (list (or (+my/presence-parse-until (read-string "Quiet until (08:00, or 2h): "))
                         (user-error "A time (08:00) or a while (2h, 30m)"))))
  (+my/presence--by-hand 'quiet :until until)
  (message "Presence: quiet until %s" (format-time-string "%H:%M" until)))

(defun +my/presence-toggle ()
  "Here / away (SPC t a): away when here, else here."
  (interactive)
  (if (eq +my/presence--state 'here)
      (call-interactively #'+my/away)
    (+my/here)))

;; THE MODE LINE
(defvar +my/presence--mode-line ""
  "What the mode line shows of your presence (see config/presence.el).")
(put '+my/presence--mode-line 'risky-local-variable t)

(defun +my/presence--update-mode-line ()
  (setq +my/presence--mode-line
        (if (or (not +my/presence-mode-line) (eq +my/presence--state 'here))
            ""
          (propertize (pcase +my/presence--state
                        ('away (format " ☾ away since %s " (format-time-string "%H:%M" +my/presence--since)))
                        ('quiet (format " ◌ quiet%s " (if +my/presence--until
                                                         (format " until %s" (format-time-string "%H:%M" +my/presence--until))
                                                       ""))))
                      'help-echo "Presence (mouse-1: here)"
                      'mouse-face 'mode-line-highlight
                      'local-map (make-mode-line-mouse-map 'mouse-1 #'+my/here))))
  (force-mode-line-update t))

(unless (memq '+my/presence--mode-line global-mode-string)
  (setq global-mode-string (append global-mode-string '(+my/presence--mode-line))))
