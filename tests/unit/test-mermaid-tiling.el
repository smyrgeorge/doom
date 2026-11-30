;;; tests/unit/test-mermaid-tiling.el -*- lexical-binding: t; -*-
;; config/mermaid with config/tiling: the preview (mmdc's image: no WebKit)
;; attached to its file's pane (config/emacs/attached.el), not a pane of its
;; own; closed, by SPC m p or q, the file's pane whole again. mmdc is a
;; stand-in (tests/helper-mermaid.el).

(+test-load "config/emacs" "config/tiling" "config/webkit" "config/mermaid")
(require 'mermaid-mode)
(load (expand-file-name "../helper-mermaid" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-mermaid-tiling (&rest body)
  "BODY from one window, tiling (tall), in a GUI without WebKit (faked), the
stand-in mmdc drawing, panes shown by `display-buffer' itself (not as
`+test-mermaid--with-mmdc' fakes it)."
  (declare (indent 0))
  `(let* ((mmdc (+test-mermaid--make-mmdc))
          (+my/mermaid-mmdc mmdc)
          (+my/mermaid-cache-directory (file-name-as-directory (make-temp-file (+test-tmp-file "mermaid/cache-") t)))
          (+my/mermaid--waiting (make-hash-table :test #'equal))
          (+my/mermaid--queue nil)
          (+my/mermaid--running 0)
          (+my/mermaid--pruned t)
          (+my/mermaid--written nil)
          (+my/mermaid-preview-notice nil))
     (cl-letf (((symbol-function '+my/webkit-p) #'ignore)
               ((symbol-function 'display-graphic-p) (lambda (&rest _) t))
               ((symbol-function 'image-type-available-p) (lambda (&rest _) t)))
       (+test-mermaid--theme +test-mermaid--dark
         (+test-with-reset
           (unwind-protect
               (let ((this-command 'test)
                     (+my/tiling-strategy 'tall)
                     (+my/tiling-tall-ratio 0.5)
                     (+my/tiling-apps 'all)
                     (+my/focus-new-windows t))
                 ,@body)
             (dolist (process (process-list))
               (when (equal (process-name process) "mmdc") (delete-process process)))))))))

(defun +test-mermaid-tiling--file (name)
  "A Mermaid file NAME, visited in the selected window; its buffer."
  (let ((buffer (find-file-noselect (+test-file (concat "mermaid/tiling/" name) "flowchart TD\n"))))
    (switch-to-buffer buffer)
    buffer))

(ert-deftest mermaid-tiling/preview-in-its-file-s-pane ()
  "SPC m p: the preview in its file's pane, not a pane of its own; SPC m p or
q closes it, the file's pane whole again; a new pane (SPC w SPC) leaves it
with its file."
  (dolist (close '(toggle quit))
    (+test-mermaid-tiling
      (let* ((+my/mermaid-preview-min-width 30)
             (mmd (+test-mermaid-tiling--file "flow.mmd"))
             (window (selected-window)))
        (+my/mermaid-preview-toggle)
        (let ((preview (buffer-local-value '+my/mermaid-preview--buffer mmd)))
          (should (eq (window-next-sibling window) (get-buffer-window preview)))
          (should (window-combined-p (get-buffer-window preview) t))
          (should (equal (+my/tiling--panes) (list window)))
          (let ((new (+my/tiling-split)))
            (should (equal (+my/tiling--panes) (list window new)))
            (should (eq (window-next-sibling window) (get-buffer-window preview)))
            (delete-window new))
          (if (eq close 'toggle)
              (with-current-buffer mmd (+my/mermaid-preview-toggle))
            (with-selected-window (get-buffer-window preview) (+my/mermaid-preview-quit)))
          (should-not (buffer-live-p preview))
          (should (equal (window-list) (list window))))))))
