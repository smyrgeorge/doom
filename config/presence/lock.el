;;; $DOOMDIR/config/presence/lock.el -*- lexical-binding: t; -*-
;; Whether the screen is locked: the command that says it, and what it says.
;; Loaded from config/presence.el (for away by itself: auto.el), and alone by
;; the tests (tests/helper.el, THE SCREEN LOCKED): nothing here starts or
;; hooks anything.

(defvar +my/presence-ioreg-program "/usr/sbin/ioreg"
  "macOS's registry tool, for the screen being locked (the tests use a
stand-in).")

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
