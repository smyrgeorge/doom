;;; tests/e2e/test-modeline.el -*- lexical-binding: t; -*-
;; config/editor/modeline.el in a GUI Emacs: doom-modeline's mode line as
;; drawn, in pixels. A deep project path in a 100-column pane leaves the
;; position and the right side on the screen; a 60-column pane shows the
;; name, the position and the check; a narrow pane not selected gets the
;; narrow layout; 40 and 30 columns still show the name and the position.

(+test-load "config/emacs" "config/editor")
(require 'doom-modeline)
(require 'flymake)

;; As Doom has doom-modeline (modules/ui/modeline).
(setq doom-modeline-bar-width 3
      doom-modeline-minor-modes nil
      doom-modeline-major-mode-icon nil
      doom-modeline-check 'simple
      doom-modeline-buffer-file-name-style 'relative-from-project
      doom-modeline-buffer-encoding 'nondefault)
(doom-modeline-mode 1)
(column-number-mode 1)

;; As Doom: no scroll bars, a divider of a pixel between windows.
(scroll-bar-mode -1)
(setq window-divider-default-places t
      window-divider-default-right-width 1
      window-divider-default-bottom-width 1)
(window-divider-mode 1)

(defconst +test-modeline--path
  "src/main/kotlin/com/example/agreements/renewals/AgreementController.kt"
  "A deep path in a project (\"app\").")

;; ====== HELPERS ======

(defun +test-modeline--visit (name)
  "A file NAME (under the project \"app\", made) visited, flymake on (the
check shown), doom-modeline's project root set; its buffer."
  (let* ((root (file-truename (+test-tmp-file "modeline/app/")))
         (file (expand-file-name name root)))
    (make-directory (file-name-directory file) t)
    (with-temp-file file (insert "class AgreementController\n"))
    (with-current-buffer (find-file-noselect file)
      (setq-local doom-modeline--project-root root)
      ;; Its names again, in the project.
      (doom-modeline-update-buffer-file-name)
      (flymake-mode 1)
      (current-buffer))))

(defun +test-modeline--drawn ()
  "The windows' mode lines drawn, again."
  (force-mode-line-update t)
  (redisplay t)
  (+test-sleep 0.1))

(defun +test-modeline--sides (window)
  "WINDOW's mode line as drawn: (LEFT RIGHT ROOM), its left and right sides'
text and the width of both and of the mode line, in pixels."
  (with-selected-window window
    (let* ((format (doom-modeline-format--main))
           (left (format-mode-line (car format)))
           (right (format-mode-line (nth 2 format))))
      (list left right (+my/modeline--string-width left) (+my/modeline--string-width right)
            (+my/modeline--room)))))

(defun +test-modeline--fits-p (window)
  "Non-nil if WINDOW's mode line has room for both its sides."
  (pcase-let ((`(,_ ,_ ,left ,right ,room) (+test-modeline--sides window)))
    (<= (+ left right) room)))

(defun +test-modeline--but-element (text)
  "TEXT, a mode line's as drawn, but the number of the element each
character came from (`mode-line-elt-no', Emacs's: the left side's text is
one element)."
  (let ((text (copy-sequence text)))
    (remove-list-of-text-properties 0 (length text) '(mode-line-elt-no) text)
    text))

(defun +test-modeline--runs (window)
  "How many times WINDOW's mode line, drawn once, runs a segment of its left
side (the buffer's name) and one of its right side (the check): (LEFT RIGHT)."
  (let ((left 0) (right 0))
    (cl-letf* ((info (symbol-function 'doom-modeline-segment--buffer-info))
               (check (symbol-function 'doom-modeline-segment--check))
               ((symbol-function 'doom-modeline-segment--buffer-info)
                (lambda () (cl-incf left) (funcall info)))
               ((symbol-function 'doom-modeline-segment--check)
                (lambda () (cl-incf right) (funcall check))))
      (format-mode-line (buffer-local-value 'mode-line-format (window-buffer window)) nil window))
    (list left right)))

;; ====== TESTS ======

(ert-deftest e2e-modeline/a-deep-path-in-100-columns ()
  "A deep path in a 100-column pane: shortened, the position and the right
side (the check last) on the screen; in a wider frame, the whole path."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let ((buffer (+test-modeline--visit +test-modeline--path))
          (window (selected-window)))
      (switch-to-buffer buffer)
      (delete-other-windows)
      (set-window-buffer (split-window window 100 'right) (+test-buffer "other"))
      (should (= (window-total-width window) 100))
      (+test-modeline--drawn)
      (with-current-buffer buffer
        (should-not doom-modeline--limited-width-p)
        (should (string-suffix-p "AgreementController.kt" doom-modeline--buffer-file-name))
        (should (< (length doom-modeline--buffer-file-name) (length (car +my/modeline--names)))))
      (should (+test-modeline--fits-p window))
      (pcase-let ((`(,left ,right . ,_) (+test-modeline--sides window)))
        (should (string-search "1:0" left))
        (should (string-search "AgreementController.kt" left))
        ;; flymake's, last but the space.
        (should (string-search (substring-no-properties (format-mode-line (doom-modeline-segment--check)))
                               right)))
      ;; Room for it all: the whole path.
      (delete-other-windows)
      (+test-modeline--drawn)
      (with-current-buffer buffer
        (should (equal doom-modeline--buffer-file-name (car +my/modeline--names)))
        (should (string-search +test-modeline--path doom-modeline--buffer-file-name)))
      (should (+test-modeline--fits-p window)))))

(ert-deftest e2e-modeline/sixty-columns-name-position-check ()
  "A 60-column pane: the narrow layout, its name, position and check shown."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let ((buffer (+test-modeline--visit +test-modeline--path))
          (window (selected-window)))
      (switch-to-buffer buffer)
      (delete-other-windows)
      (set-window-buffer (split-window window 60 'right) (+test-buffer "other"))
      (+test-modeline--drawn)
      (with-current-buffer buffer
        (should doom-modeline--limited-width-p))
      (should (+test-modeline--fits-p window))
      (pcase-let ((`(,left ,right . ,_) (+test-modeline--sides window)))
        (should (string-search "AgreementController.kt" left))
        (should (string-search "1:0" left))
        (should (string-search (substring-no-properties
                                (with-selected-window window
                                  (format-mode-line (doom-modeline-segment--check))))
                               right))))))

(ert-deftest e2e-modeline/a-narrow-pane-not-selected ()
  "A narrow pane not selected, beside a wide one: the narrow layout (it got
the wide one, worked out from the selected window)."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let ((wide (+test-modeline--visit +test-modeline--path))
          (narrow (+test-modeline--visit "src/main/kotlin/com/example/agreements/Agreement.kt"))
          (window (selected-window)))
      (switch-to-buffer wide)
      (delete-other-windows)
      (set-window-buffer (split-window window 110 'right) narrow)
      (should (eq (window-buffer (selected-window)) wide))
      (+test-modeline--drawn)
      (with-current-buffer narrow
        (should doom-modeline--limited-width-p))
      (with-current-buffer wide
        (should-not doom-modeline--limited-width-p)))))

(ert-deftest e2e-modeline/forty-and-thirty-columns ()
  "A pane of 40 columns, then 30: the buffer's name (cut if need be) and the
position shown, nothing past the window's edge (the right side's segments
dropped first)."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let ((buffer (+test-modeline--visit +test-modeline--path))
          (window (selected-window)))
      (switch-to-buffer buffer)
      (dolist (columns '(40 30))
        (delete-other-windows)
        (set-window-buffer (split-window window columns 'right) (+test-buffer "other"))
        (should (= (window-total-width window) columns))
        (+test-modeline--drawn)
        (pcase-let ((`(,left ,right ,left-width ,right-width ,room) (+test-modeline--sides window)))
          (should (equal (list columns left right (<= (+ left-width right-width) room))
                         (list columns left right t)))
          (should (string-match-p "Agree" left))
          (should (string-search "1:0" left)))))))

;;; test-modeline.el ends here

(ert-deftest e2e-modeline/its-geometry-asked-another-window-selected ()
  "Lisp asks for a window's geometry, another window selected (the treemacs
pane: its evil state has no tag, doom-modeline's modals failed there): Emacs
works out the window's mode line, its segments in its own buffer, none in the
selected window's (`void-function nil' logged hundreds of times); nothing
kept on the selected window."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (+test-clear-messages)
    (let* ((buffer (+test-modeline--visit +test-modeline--path))
           (window (selected-window))
           (other (+test-buffer "tagless"))
           (pane (progn (switch-to-buffer buffer)
                        (delete-other-windows)
                        (split-window window 60 'left)))
           (ran nil))
      (set-window-buffer pane other)
      (+test-modeline--drawn)
      ;; What earlier tests' windows kept.
      (set-window-parameter pane '+my/modeline-fit nil)
      (set-window-parameter pane '+my/modeline-narrower nil)
      (cl-letf* ((modals (symbol-function 'doom-modeline-segment--modals))
                 ((symbol-function 'doom-modeline-segment--modals)
                  (lambda ()
                    (push (buffer-name) ran)
                    (if (eq (current-buffer) other) (funcall nil) (funcall modals)))))
        (with-selected-window pane
          (with-current-buffer buffer
            (pos-visible-in-window-p (point-max) window)
            (window-text-pixel-size window nil nil nil nil t))
          (with-current-buffer buffer
            (should (string-search "AgreementController.kt"
                                   (format-mode-line mode-line-format nil nil buffer))))
          (should-not (window-parameter nil '+my/modeline-fit))
          (should-not (window-parameter nil '+my/modeline-narrower)))
        (should (member (buffer-name buffer) ran))
        (should-not (member (buffer-name other) ran))
        (should (= (+test-messages "void-function") 0))))))

(ert-deftest e2e-modeline/kept-while-scrolling-drawn-the-same ()
  "While a scroll goes on, the mode line is kept as text (config/editor/
modeline.el): it shows the same as when built from its layout, a % in the
file's name too (alone, it would start a %-construct), with the same faces."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let* ((buffer (+test-modeline--visit "src/100%.kt"))
           (window (selected-window)))
      (switch-to-buffer buffer)
      (delete-other-windows)
      (set-window-parameter window '+my/modeline-kept nil)
      (+test-modeline--drawn)
      (let ((built (format-mode-line mode-line-format nil window)))
        (should (string-search "100%.kt" built))
        (cl-letf (((symbol-function '+my/smooth-scrolling-p) #'always))
          (+test-modeline--drawn)
          (should (stringp (nth 3 (window-parameter window '+my/modeline-kept))))
          (let ((kept (format-mode-line mode-line-format nil window)))
            (should (equal (substring-no-properties kept) (substring-no-properties built)))
            (let ((at (string-search "100%.kt" built)))
              (should (equal (get-text-property at 'face kept)
                             (get-text-property at 'face built))))))))))

(ert-deftest e2e-modeline/each-side-run-once-a-render ()
  "Drawn again (the choice kept from the render before), a mode line runs
its left side once, its right side twice (doom-modeline formats it once
to measure it): in a wide pane with a deep path (its left side ran twice,
formatted to measure it, then by Emacs), in a narrow one (its right side
three times), in one so narrow the right side's segments are dropped, in
one where the name is cut. Shown as doom-modeline's left side makes it."
  (+test-with-reset
    (+test-e2e-frame-reset)
    (let ((buffer (+test-modeline--visit +test-modeline--path))
          (window (selected-window))
          (lhs (doom-modeline--prepare-segments (nth 1 (assq 'main doom-modeline--modelines)))))
      (switch-to-buffer buffer)
      (dolist (case '((100 1 2) (60 1 2) (40 1 1) (30 1 1)))
        (delete-other-windows)
        (set-window-buffer (split-window window (car case) 'right) (+test-buffer "other"))
        (+test-modeline--drawn)
        (should (equal (cons (car case) (+test-modeline--runs window)) case))
        (with-selected-window window
          (let ((drawn (format-mode-line mode-line-format))
                (left (format-mode-line lhs)))
            (unless (= (car case) 30)       ; its name cut
              (should (equal-including-properties
                       (+test-modeline--but-element (substring drawn 0 (length left)))
                       (+test-modeline--but-element left))))))))))
