;;; $DOOMDIR/config/emacs/gc.el -*- lexical-binding: t; -*-
;; Garbage collection when idle only once there's garbage enough
;; (config/emacs.el, GARBAGE COLLECTION). Loaded from config/emacs.el.

;; IDLE, WITH GARBAGE ENOUGH
;; gcmh collects every time Emacs has been idle a few seconds, however little
;; was allocated since the last collection. A collection walks the whole live
;; heap: it costs nearly as much after 30 MB of garbage as after 128 (145 ms
;; with none, 180 ms after 128 MB, measured on a heap like this one's), so
;; most of those were spent for little. Now gcmh's idle collection runs once
;; `+my/gc-idle-garbage' bytes were allocated since the last one, else waits
;; for a later pause; gcmh's high limit stays meanwhile (one collection when
;; it's reached, as before). That limit must stay well above the gate (256
;; MB, config/emacs.el): at the gate's own, a collection always comes first
;; and this one never runs.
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

(defun +my/gc-idle-a (fn &rest args)
  "Around `gcmh-idle-garbage-collect': collect only once there's garbage
enough (see above)."
  (when (>= (+my/gc-garbage) +my/gc-idle-garbage)
    (apply fn args)))

(advice-add 'gcmh-idle-garbage-collect :around #'+my/gc-idle-a)
