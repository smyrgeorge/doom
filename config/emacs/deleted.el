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
(defconst +my/deleted--window-parameters
  '(hl-line-overlay internal-region-overlay +my/region-prefixes +my/region-prefixes-key)
  "A window's parameters holding its own overlays, or what they were made
from (see above).")

(defun +my/deleted-windows-h (&rest _)
  "The deleted windows' own overlays deleted, their parameters cleared: the
windows, and their frames, can go (see above). A window brought back (a
window configuration put back) gets them anew as it's drawn."
  (when (hash-table-p (bound-and-true-p window-dead-windows-table))
    (maphash (lambda (_ window)
               (when (and (windowp window) (not (window-live-p window)))
                 (dolist (parameter +my/deleted--window-parameters)
                   (let ((value (window-parameter window parameter)))
                     (when value
                       (dolist (overlay (if (listp value) value (list value)))
                         (when (overlayp overlay)
                           (delete-overlay overlay)))
                       (set-window-parameter window parameter nil))))))
             window-dead-windows-table)))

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
