;;; $DOOMDIR/config/emacs/deleted.el -*- lexical-binding: t; -*-
;; Deleted windows and frames let go. Loaded from config/emacs.el.

;; DELETED WINDOWS AND FRAMES LET GO
;; Child frames come and go all day (a notice, a pop-up, completion's), and a
;; deleted one stayed in memory with a copy of every face (~40k slots), as
;; long as something still pointed at it or at one of its windows:
;; - hl-line's overlay per window (Doom's `global-hl-line-sticky-flag'
;;   `window'): left in the window's buffer as the window goes, its `window'
;;   property the deleted window, which points at its frame; the region's
;;   overlay and this config's selection prefixes (config/editor/wrapped.el)
;;   likewise, with a selection on;
;; - winner-mode's history, a ring for every frame it has seen, never
;;   dropped, and Doom's copy of it in each workspace (`winner-ring');
;; - doom-modeline's font heights, by frame.
;; In two days: 327 deleted frames and 887 windows kept, ~13M of the live
;; heap's ~15M vector slots, walked by every garbage collection (~250 ms each,
;; ~90 without). As windows and frames are deleted, those let them go now.
;;
;; A window's older overlays too: a window layout put back (a
;; `save-window-excursion', winner's undo, a workspace switch) puts its
;; parameters back, hl-line's overlay one with them, so hl-line makes a new
;; overlay and the old one stays in the buffer, pointing at the window (146
;; left after the above). As a window is found deleted, every overlay of its
;; own kinds still pointing at it goes; a window seen once is marked, so the
;; buffers are looked through only when one has newly gone.
(defconst +my/deleted--window-parameters
  '(hl-line-overlay internal-region-overlay +my/region-prefixes +my/region-prefixes-key)
  "A window's parameters holding its own overlays, or what they were made
from (see above).")

(defconst +my/deleted--own-faces '(hl-line hl-line-nonselected region)
  "Faces of the overlays a window gets for itself: hl-line's, the region's.")

(defun +my/deleted--own-overlay-p (overlay)
  "Non-nil if OVERLAY is of a window's own kinds (see above)."
  (or (memq (overlay-get overlay 'face) +my/deleted--own-faces)
      (overlay-get overlay '+my/region-prefix)))

(defun +my/deleted--dead-windows ()
  "The deleted windows Emacs still holds, from its own table of them."
  (when (hash-table-p (bound-and-true-p window-dead-windows-table))
    (hash-table-values window-dead-windows-table)))

(defvar +my/deleted--windows-function #'+my/deleted--dead-windows
  "Gives the deleted windows, those done before or not (neomacs has its own:
config/emacs/neomacs.el).")

(defun +my/deleted--unmark-live ()
  "The mark taken off the windows brought back: closed again, they're done
again."
  (dolist (frame (frame-list))
    (dolist (window (window-list frame t))
      (when (window-parameter window '+my/deleted)
        (set-window-parameter window '+my/deleted nil)))))

(defun +my/deleted-windows-h (&rest _)
  "The deleted windows' own overlays deleted, their parameters cleared: the
windows, and their frames, can go (see above). A window brought back (a
window configuration put back) gets them anew as it's drawn."
  (+my/deleted--unmark-live)
  (let ((gone (make-hash-table :test 'eq)))
    (dolist (window (funcall +my/deleted--windows-function))
      (when (and (windowp window) (not (window-live-p window))
                 (not (window-parameter window '+my/deleted)))
        (puthash window t gone)
        (dolist (parameter +my/deleted--window-parameters)
          (let ((value (window-parameter window parameter)))
            (when value
              (dolist (overlay (if (listp value) value (list value)))
                (when (overlayp overlay)
                  (delete-overlay overlay)))
              (set-window-parameter window parameter nil))))
        (set-window-parameter window '+my/deleted t)))
    ;; Their older overlays, wherever they are (see above).
    (when (> (hash-table-count gone) 0)
      (dolist (buffer (buffer-list))
        (with-current-buffer buffer
          (save-restriction
            (widen)
            (dolist (overlay (overlays-in (point-min) (point-max)))
              (when (and (gethash (overlay-get overlay 'window) gone)
                         (+my/deleted--own-overlay-p overlay))
                (delete-overlay overlay)))))))))

(defun +my/deleted--live (alist)
  "ALIST's entries keyed by a live frame."
  (seq-filter (lambda (entry) (frame-live-p (car-safe entry))) alist))

(defun +my/deleted-frames-h (&rest _)
  "The deleted frames forgotten where they were kept, their windows' own
overlays deleted (see above)."
  (+my/deleted-windows-h)
  (when (boundp 'winner-ring-alist)
    (setq winner-ring-alist (+my/deleted--live winner-ring-alist)
          winner-currents (+my/deleted--live winner-currents))
    (when (boundp 'winner-last-frames)
      (setq winner-last-frames (seq-filter #'frame-live-p winner-last-frames))))
  (when (and (bound-and-true-p persp-mode) (fboundp 'persp-persps))
    (dolist (persp (persp-persps))
      (when-let* ((ring (persp-parameter 'winner-ring persp)))
        (set-persp-parameter 'winner-ring
                             (list (+my/deleted--live (nth 0 ring))
                                   (+my/deleted--live (nth 1 ring))
                                   (nth 2 ring))
                             persp))))
  (let ((cache (bound-and-true-p doom-modeline--font-height-cache)))
    (when (hash-table-p cache)
      (maphash (lambda (frame _)
                 (when (and (framep frame) (not (frame-live-p frame)))
                   (remhash frame cache)))
               cache))))

(add-hook 'window-state-change-hook #'+my/deleted-windows-h)
(add-hook 'after-delete-frame-functions #'+my/deleted-frames-h)
