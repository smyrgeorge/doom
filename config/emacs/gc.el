;;; $DOOMDIR/config/emacs/gc.el -*- lexical-binding: t; -*-
;; Garbage collection at pauses, once there's garbage enough, and the limit
;; kept while a language server runs (config/emacs.el, GARBAGE COLLECTION).
;; Loaded from config/emacs.el.

;; IDLE, WITH GARBAGE ENOUGH
;; gcmh collects once, a moment after a command (10 times its last
;; collection's length: ~1 s), however little was allocated since the last
;; collection. Here that's a look: it collects if `+my/gc-idle-garbage' bytes
;; were allocated, and looks again every `+my/gc-idle-check' seconds until the
;; next command, whose own look takes over (gcmh has one timer). Looking
;; costs nothing: Emacs counts what it allocates. During a scroll's glide it
;; waits (config/editor/smooth.el).
(defvar gcmh-idle-timer)
(defvar gcmh-high-cons-threshold)
(declare-function gcmh-set-high-threshold "gcmh")

(defvar +my/gc--counts nil
  "`memory-use-counts' right after the last garbage collection.")

(defconst +my/gc--sizes '(16 8 8 48 1 56 32)
  "Bytes of each kind `memory-use-counts' counts: conses, floats, vector
slots, symbols, string bytes, intervals, strings (as `garbage-collect' says
here).")

(defun +my/gc-note-h ()
  "After a garbage collection: what's been allocated so far, noted."
  (setq +my/gc--counts (memory-use-counts)))

(add-hook 'post-gc-hook #'+my/gc-note-h)

(defun +my/gc-garbage ()
  "Bytes allocated since the last garbage collection (none noted yet: as
many as could be)."
  (if (null +my/gc--counts)
      most-positive-fixnum
    (cl-loop for now in (memory-use-counts)
             for then in +my/gc--counts
             for size in +my/gc--sizes
             sum (* size (max 0 (- now then))))))

(defun +my/gc-look-again ()
  "Look for garbage enough again in `+my/gc-idle-check' seconds, unless a
command comes first (its own look replaces this one)."
  (when (timerp gcmh-idle-timer)
    (cancel-timer gcmh-idle-timer))
  (setq gcmh-idle-timer
        (run-with-timer +my/gc-idle-check nil #'gcmh-idle-garbage-collect)))

(defun +my/gc-idle-a (fn &rest args)
  "Around `gcmh-idle-garbage-collect': collect only once there's garbage
enough, and look again later (see above)."
  (when (>= (+my/gc-garbage) +my/gc-idle-garbage)
    (apply fn args))
  (when (bound-and-true-p gcmh-mode)
    (+my/gc-look-again)))

(advice-add 'gcmh-idle-garbage-collect :around #'+my/gc-idle-a)

;; THE SAME LIMIT WITH A LANGUAGE SERVER
;; Doom's `+lsp-optimization-mode', on while one runs, doubles gcmh's limit
;; (and has Emacs read more of a process's output at once: kept).
(defun +my/gc-keep-limit-h ()
  "gcmh's limit back to `+my/gc-limit', now too if gcmh is on."
  (setq gcmh-high-cons-threshold +my/gc-limit)
  (when (bound-and-true-p gcmh-mode)
    (gcmh-set-high-threshold)))

(add-hook '+lsp-optimization-mode-hook #'+my/gc-keep-limit-h)
