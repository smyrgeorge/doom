;;; tests/unit/test-markdown-tiling.el -*- lexical-binding: t; -*-
;; config/markdown with config/tiling: the live preview attached to its file's
;; pane (config/emacs/attached.el), not a pane of its own: tiling skips it and
;; lays the panes out with it out of the way; closed, by SPC m p or q, the
;; file's pane whole again. WebKit is said to work
;; (`+my/markdown-preview-live-p'), its views never started (no redisplay in
;; batch); pandoc not run.

(require 'markdown-mode)
(+test-load "config/emacs" "config/tiling" "config/webkit" "config/markdown")

(defmacro +test-md-tiling (&rest body)
  "BODY from one window, tiling (tall), the live preview working, its temp
files in the test's folder."
  (declare (indent 0))
  `(let ((temporary-file-directory
          (file-name-as-directory (make-temp-file (+test-tmp-file "md-tiling-") t)))
         (+my/markdown-preview-notice nil))
     (cl-letf (((symbol-function '+my/markdown-preview-live-p) (lambda () t))
               ((symbol-function '+my/webkit-p) (lambda () t))
               ((symbol-function '+md-preview--fragment) (lambda () "<p>x</p>")))
       (+test-with-reset
         (let ((this-command 'test)
               (+my/tiling-strategy 'tall)
               (+my/tiling-tall-ratio 0.5)
               (+my/tiling-apps 'all)
               (+my/focus-new-windows t))
           ,@body)))))

(defun +test-md-tiling--file (name)
  "A Markdown file NAME, visited in the selected window; its buffer."
  (let ((buffer (find-file-noselect (+test-file (concat "md-tiling/" name) "# Title\n"))))
    (switch-to-buffer buffer)
    (markdown-mode)
    buffer))

(defun +test-md-tiling--beside-p (host cell)
  "Non-nil if CELL is on HOST's right, the two alone in their pane."
  (and (eq (window-next-sibling host) cell)
       (null (window-next-sibling cell))
       (null (window-prev-sibling host))
       (window-combined-p cell t)))

(ert-deftest markdown-tiling/preview-in-its-file-s-pane ()
  "SPC m p: the preview in its file's pane, not a pane of its own; SPC m p or
q closes it, the file's pane whole again."
  (dolist (close '(toggle quit))
    (+test-md-tiling
      (let* ((+my/markdown-preview-min-width 30)
             (md (+test-md-tiling--file "README.md"))
             (window (selected-window)))
        (+my/markdown-preview-toggle)
        (let* ((preview (buffer-local-value '+md-preview--buffer md))
               (cell (get-buffer-window preview)))
          (should (+test-md-tiling--beside-p window cell))
          (should (equal (+my/tiling--panes) (list window)))
          (should (eq (window-buffer (selected-window)) md))
          (if (eq close 'toggle)
              (with-current-buffer md (+my/markdown-preview-toggle))
            (with-selected-window cell (+my/markdown-preview-quit)))
          (should-not (buffer-live-p preview))
          (should-not (buffer-local-value '+md-preview-mode md))
          (should (equal (window-list) (list window))))))))

(ert-deftest markdown-tiling/a-new-pane-keeps-the-preview-with-its-file ()
  "SPC w SPC from the preview's file (tall): a new pane on the right (the
file in it too), the preview still in its first pane, below the file now
\(the pane half as wide); SPC w a from the preview: laid out the same, the
preview selected again."
  (+test-md-tiling
    (let* ((+my/markdown-preview-min-width 30)
           (md (+test-md-tiling--file "layout.md"))
           (window (selected-window)))
      (+my/markdown-preview-toggle)
      (let* ((new (+my/tiling-split))
             (preview (buffer-local-value '+md-preview--buffer md))
             (buffers (list md (window-buffer new))))
        (should (equal (+my/tiling--panes) (list window new)))
        (let ((cell (get-buffer-window preview)))
          (should (eq (window-next-sibling window) cell))
          (should (window-combined-p cell))
          (should (= (window-total-width cell) (window-total-width window)))
          (select-window cell)
          ;; Its panes made anew: the same buffers.
          (+my/tiling-arrange)
          (should (equal (mapcar #'window-buffer (+my/tiling--panes)) buffers))
          (should (eq (window-buffer (selected-window)) preview))
          ;; The file in both panes (SPC w SPC shows it): beside the one
          ;; it was shown from.
          (should (eq (window-next-sibling window) (selected-window))))))))

(ert-deftest markdown-tiling/a-pane-closed-the-preview-beside-again ()
  "The pane beside its file's closed: its file's pane as wide as the frame,
the preview beside the file again once the resizing stops."
  (+test-md-tiling
    (let* ((+my/markdown-preview-min-width 30)
           (md (+test-md-tiling--file "closed.md"))
           (window (selected-window)))
      (+my/markdown-preview-toggle)
      (let ((new (+my/tiling-split))
            (preview (buffer-local-value '+md-preview--buffer md)))
        (set-window-buffer new (find-file-noselect (+test-file "md-tiling/other.txt" "other\n")))
        (should (window-combined-p (get-buffer-window preview)))
        (delete-window new)
        (+my/attached--sync-h (selected-frame))
        (+my/attached--resized-now)
        (should (equal (+my/tiling--panes) (list window)))
        (should (+test-md-tiling--beside-p window (get-buffer-window preview)))))))
