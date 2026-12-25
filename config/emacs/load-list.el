;;; $DOOMDIR/config/emacs/load-list.el -*- lexical-binding: t; -*-
;; Emacs's list of what the file being loaded defined, emptied when it's no
;; file's (config/emacs.el, LOAD LIST). Loaded from config/emacs.el.

(defvar +my/load-list--timer nil)

(defun +my/load-list-empty-h ()
  "Empty the top-level value of `current-load-list'.
Only that one: a file being loaded has a value of its own (bound), which
becomes its `load-history' entry."
  (set-default-toplevel-value 'current-load-list nil))

;; The native versions of a batch of files all in.
(add-hook 'native-comp-async-all-done-hook #'+my/load-list-empty-h)

;; The rest (a new agent session's functions, code evaluated): once idle.
(when (timerp +my/load-list--timer)     ; reloading this file
  (cancel-timer +my/load-list--timer))

(setq +my/load-list--timer
      (run-with-idle-timer +my/load-list-idle-delay t #'+my/load-list-empty-h))
