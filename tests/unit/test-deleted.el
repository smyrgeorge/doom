;;; tests/unit/test-deleted.el -*- lexical-binding: t; -*-
;; config/emacs/deleted.el: deleted windows and frames let go: a deleted
;; window's own overlays (hl-line's, the region's, the selection's prefixes)
;; deleted; deleted frames forgotten by winner, each workspace's copy of its
;; history, doom-modeline's cache. (Batch Emacs makes no second frame: a
;; frame stands for a deleted one by `frame-live-p' saying so. Nor does it run
;; `window-state-change-hook': the tests call its function, once a window is
;; open too, as neomacs needs to have seen it.)

(+test-load "config/emacs")

;; Not loaded here: special for this file's `let's.
(defvar persp-mode)
(defvar doom-modeline--font-height-cache)

(ert-deftest deleted/hooks ()
  (should (memq #'+my/deleted-windows-h window-state-change-hook))
  (should (memq #'+my/deleted-frames-h after-delete-frame-functions)))

(ert-deftest deleted/a-deleted-window-s-overlays ()
  "Its overlays deleted from their buffer (they pointed at it, and so kept it
and its frame), its parameters cleared; a live window's left."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "deleted" "one\ntwo\nthree\n"))
    (let* ((live (selected-window))
           (gone (split-window))
           (line (make-overlay 1 4))
           (region (make-overlay 1 8))
           (prefixes (list (make-overlay 1 4) (make-overlay 5 8)))
           (kept (make-overlay 1 4)))
      (overlay-put line 'window gone)
      (set-window-parameter gone 'hl-line-overlay line)
      (set-window-parameter gone 'internal-region-overlay region)
      (set-window-parameter gone '+my/region-prefixes prefixes)
      (set-window-parameter gone '+my/region-prefixes-key '(1 8 region))
      (set-window-parameter live 'hl-line-overlay kept)
      (+my/deleted-windows-h)           ; seen open
      (delete-window gone)
      (should (gethash (window-parameter gone 'hl-line-overlay)   ; still there
                       (let ((h (make-hash-table :test 'eq)))
                         (puthash line t h) h)))
      (+my/deleted-windows-h)
      (should-not (overlay-buffer line))
      (should-not (overlay-buffer region))
      (should-not (seq-some #'overlay-buffer prefixes))
      (dolist (parameter '(hl-line-overlay internal-region-overlay +my/region-prefixes
                           +my/region-prefixes-key))
        (should-not (window-parameter gone parameter)))
      (should (overlay-buffer kept))
      (should (eq (window-parameter live 'hl-line-overlay) kept))
      (delete-overlay kept))))

(defmacro +test-deleted--frame-gone (&rest body)
  "BODY with the selected frame taken as deleted (`gone'); the symbol `live'
as a live frame."
  (declare (indent 0))
  `(let ((gone (selected-frame)))
     (cl-letf (((symbol-function 'frame-live-p) (lambda (f) (eq f 'live))))
       ,@body)))

(ert-deftest deleted/winner-forgets-deleted-frames ()
  (require 'winner)
  (+test-deleted--frame-gone
    (let ((winner-ring-alist (list (cons gone 'ring) (cons 'live 'ring2)))
          (winner-currents (list (cons gone 'conf) (cons 'live 'conf2)))
          (winner-last-frames (list gone 'live)))
      (+my/deleted-frames-h gone)
      (should (equal winner-ring-alist '((live . ring2))))
      (should (equal winner-currents '((live . conf2))))
      (should (equal winner-last-frames '(live))))))

(ert-deftest deleted/each-workspace-s-winner-history ()
  "Doom's copy of winner's history per workspace: (CURRENTS RINGS PENDING)."
  (+test-deleted--frame-gone
    (let ((params (list (cons 'a (list (list (cons gone 'c) (cons 'live 'c2))
                                       (list (cons gone 'r) (cons 'live 'r2))
                                       'pending)))))
      (cl-letf (((symbol-function 'persp-persps) (lambda () '(a b)))
                ((symbol-function 'persp-parameter)
                 (lambda (name persp) (and (eq name 'winner-ring) (alist-get persp params))))
                ((symbol-function 'set-persp-parameter)
                 (lambda (name value persp) (when (eq name 'winner-ring) (setf (alist-get persp params) value)))))
        (let ((persp-mode t))
          (+my/deleted-frames-h gone))
        (should (equal (alist-get 'a params) '(((live . c2)) ((live . r2)) pending)))
        (should-not (alist-get 'b params))))))

(ert-deftest deleted/doom-modeline-s-cache ()
  (+test-deleted--frame-gone
    (let ((doom-modeline--font-height-cache (make-hash-table :test 'eq)))
      (puthash gone 17 doom-modeline--font-height-cache)
      (puthash 'live 18 doom-modeline--font-height-cache)
      (+my/deleted-frames-h gone)
      (should-not (gethash gone doom-modeline--font-height-cache))
      (should (= (gethash 'live doom-modeline--font-height-cache) 18)))))

(ert-deftest deleted/a-deleted-window-s-older-overlays ()
  "Overlays of its own kinds still pointing at it, not held by its
parameters (left as a window layout was put back): deleted too, in any
buffer; others pointing at it left; a window done once is marked."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "deleted" "one\ntwo\nthree\n"))
    (let* ((gone (split-window))
           (other (+test-buffer "deleted other" "four\nfive\n"))
           (current (make-overlay 1 4))
           (older (make-overlay 5 8))
           (older-elsewhere (with-current-buffer other (make-overlay 1 5)))
           (prefix (make-overlay 9 14))
           (unrelated (make-overlay 1 4)))
      (dolist (ov (list current older older-elsewhere prefix unrelated))
        (overlay-put ov 'window gone))
      (overlay-put current 'face 'hl-line)
      (overlay-put older 'face 'hl-line-nonselected)
      (overlay-put older-elsewhere 'face 'hl-line)
      (overlay-put prefix '+my/region-prefix t)
      (overlay-put unrelated 'face 'bold)
      (set-window-parameter gone 'hl-line-overlay current)
      (+my/deleted-windows-h)           ; seen open
      (delete-window gone)
      (+my/deleted-windows-h)
      (should-not (overlay-buffer current))
      (should-not (overlay-buffer older))
      (should-not (overlay-buffer older-elsewhere))
      (should-not (overlay-buffer prefix))
      (should (overlay-buffer unrelated))
      (should (window-parameter gone '+my/deleted))
      (delete-overlay unrelated))))

;; With hl-line's overlay, as Doom's `hl-line-mode' makes one for each window.
(defun +test-deleted--line (window)
  "An overlay of hl-line's for WINDOW, in its buffer."
  (with-current-buffer (window-buffer window)
    (let ((overlay (make-overlay 1 4)))
      (overlay-put overlay 'face 'hl-line)
      (overlay-put overlay 'window window)
      (set-window-parameter window 'hl-line-overlay overlay)
      overlay)))

(defun +test-deleted--left ()
  "The current buffer's overlays whose window is closed."
  (seq-filter (lambda (overlay)
                (let ((window (overlay-get overlay 'window)))
                  (and window (not (window-live-p window)))))
              (overlays-in (point-min) (point-max))))

(ert-deftest deleted/many-splits-closed ()
  "20 splits, one after the other: no overlay of a closed window left."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "deleted" "one\ntwo\nthree\n"))
    (dotimes (_ 20)
      (let ((window (split-window)))
        (+test-deleted--line window)
        (+my/deleted-windows-h)
        (delete-window window)
        (should (+test-deleted--left))
        (+my/deleted-windows-h)
        (should-not (+test-deleted--left))))))

(ert-deftest deleted/a-window-brought-back-then-closed-again ()
  "By winner's undo: not taken as closed while it's back, its overlays kept;
closed again, cleaned again."
  (require 'winner)
  (+test-with-reset
    (switch-to-buffer (+test-buffer "deleted" "one\ntwo\nthree\n"))
    (let ((window (split-window))
          (noninteractive nil))
      (+test-deleted--line window)
      (+my/deleted-windows-h)
      (let ((layout (winner-conf)))
        (dotimes (_ 2)
          (delete-window window)
          (+my/deleted-windows-h)
          (should-not (+test-deleted--left))
          (should (window-parameter window '+my/deleted))
          (winner-set layout)
          (should (window-live-p window))
          (+my/deleted-windows-h)
          (should-not (window-parameter window '+my/deleted))
          (let ((overlay (+test-deleted--line window)))
            (+my/deleted-windows-h)
            (should (overlay-buffer overlay))))))))

(ert-deftest deleted/the-selection-s-prefixes-marked ()
  "config/editor/wrapped.el marks its overlays as a window's own."
  (+test-load "config/editor")
  (+test-with-reset
    (switch-to-buffer (+test-buffer "deleted prefixes" (concat (make-string 30 ?x) "\n" (make-string 30 ?y) "\n")))
    (setq-local line-prefix "  ")
    (transient-mark-mode 1)
    (goto-char (point-min))
    (push-mark (point) t t)
    (goto-char (point-max))
    (let ((window (selected-window)))
      (cl-letf (((symbol-function 'window-parameter)
                 (let ((orig (symbol-function 'window-parameter)))
                   (lambda (w p)
                     (if (eq p 'internal-region-overlay)
                         (let ((ov (make-overlay (region-beginning) (region-end))))
                           (overlay-put ov 'face 'region) ov)
                       (funcall orig w p))))))
        (+my/region-prefixes window))
      (let ((made (window-parameter window '+my/region-prefixes)))
        (should made)
        (should (seq-every-p (lambda (ov) (overlay-get ov '+my/region-prefix)) made))
        (mapc #'delete-overlay made)))))
