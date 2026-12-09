;;; tests/unit/test-deleted.el -*- lexical-binding: t; -*-
;; config/emacs/deleted.el: deleted windows and frames let go: a deleted
;; window's own overlays (hl-line's, the region's, the selection's prefixes)
;; deleted; deleted frames forgotten by winner, each workspace's copy of its
;; history, doom-modeline's cache. (Batch Emacs makes no second frame: a
;; frame stands for a deleted one by `frame-live-p' saying so.)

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
