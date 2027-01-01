;;; tests/unit/test-neomacs.el -*- lexical-binding: t; -*-
;; Neomacs (docs/neomacs.md): how config.el tells it from Emacs, and when; the
;; parts each program loads; then, loaded here as in neomacs, its own
;; scrolling, its bars, Dirvish's two lines, its tabs' hover and close button,
;; its ligatures and its hex view's program (config/editor/neomacs.el), its
;; stripe (config/stripe/neomacs.el), bars and stripe without an image, a cut
;; line's arrow, the window parameters a pane brought back keeps (the other
;; neomacs.el parts), its closed windows and a pane fitted once drawn
;; (config/emacs/neomacs.el, config/database/neomacs.el).
;; Its sidebar's rows: test-treemacs.el; its web pages' answers:
;; test-webkit.el; its agent sessions' header: test-agent-shell.el;
;; its avatars' letters: test-telegram-neomacs.el.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(defvar doom-first-input-hook nil)
(defvar doom-first-file-hook nil)
(defvar ultra-scroll-mode)
(defvar good-scroll-mode)

(defun +test-neomacs--loads (neomacs &rest files)
  "The parts FILES (\"config/editor\"...) load! in neomacs (NEOMACS non-nil),
or in Emacs: their names, none loaded."
  (let ((+my/neomacs-p neomacs)
        loaded)
    (cl-letf (((symbol-function 'doom-load)
               (lambda (path &rest _) (push (file-relative-name path (expand-file-name "config/" +test-root)) loaded))))
      (apply #'+test-load files))
    (mapcar #'file-name-sans-extension (nreverse loaded))))

(defvar +test-neomacs--features
  '("config/emacs" "config/tiling" "config/treemacs" "config/commit" "config/merge" "config/stripe" "config/editor"
    "config/webkit" "config/agent-shell" "config/database" "config/telegram")
  "The features with a part for neomacs.")

(defvar +test-neomacs--in-emacs (apply #'+test-neomacs--loads nil +test-neomacs--features)
  "Their parts, in Emacs.")

(defvar +test-neomacs--in-neomacs (apply #'+test-neomacs--loads t +test-neomacs--features)
  "Their parts, in neomacs.")

;; Emacs's pixel scrolling from its bytecode, before the config loads it. In an
;; Emacs with native compilation (macOS's), `load' takes its .eln instead,
;; unless the name ends in .elc; native code calls Emacs's primitives directly,
;; and a test's `cl-letf' of one (`posn-at-x-y', `set-window-start') isn't seen
;; there (tests/helper.el turns off the trampolines that would show it).
(load "pixel-scroll.elc" nil t)

;; As in neomacs: Doom's module, then this config.
(setq +my/neomacs-p t)
(+test-load-module :ui 'smooth-scroll)
(defvar +test-neomacs--module-hooks (list doom-first-input-hook doom-first-file-hook)
  "What Doom's smooth-scroll module waits for, before the config loads.")
(+test-load "config/emacs" "config/emacs/childframe" "config/stripe" "config/editor" "config/database")
(dolist (feature '("tiling" "treemacs" "commit" "merge"))
  (+test-load (format "config/%s/neomacs" feature)))

;; ====== WHICH PROGRAM ======

(defun +test-neomacs--config-forms ()
  "config.el's top-level forms, in order."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" +test-root))
    (let (forms)
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file))
      (nreverse forms))))

(ert-deftest neomacs/told-by-its-own-variable ()
  "config.el's `+my/neomacs-p': non-nil where neomacs's variable is bound,
nil where it isn't."
  (let ((form (seq-find (lambda (form) (eq (car-safe (cdr-safe form)) '+my/neomacs-p))
                        (+test-neomacs--config-forms))))
    (should form)
    (unless (boundp 'neomacs-compositor-scrolling)
      (should-not (eval (nth 2 form) t)))
    (cl-progv '(neomacs-compositor-scrolling) '(nil)
      (should (eval (nth 2 form) t)))))

(ert-deftest neomacs/told-before-your-own-settings ()
  "Set before .local/init.el loads: it can ask."
  (let ((forms (+test-neomacs--config-forms)))
    (should (< (cl-position-if (lambda (form) (eq (car-safe (cdr-safe form)) '+my/neomacs-p)) forms)
               (cl-position-if (lambda (form) (string-match-p "\\.local/init\\.el" (format "%S" form)))
                               forms)))))

(ert-deftest neomacs/each-program-its-parts ()
  "The glide in Emacs only; the neomacs.el parts in neomacs only; the others
in both."
  (should (equal (seq-difference +test-neomacs--in-emacs +test-neomacs--in-neomacs)
                 '("editor/glide")))
  (should (equal (seq-difference +test-neomacs--in-neomacs +test-neomacs--in-emacs)
                 '("emacs/neomacs" "tiling/neomacs" "treemacs/neomacs" "commit/neomacs" "merge/neomacs"
                   "stripe/neomacs" "editor/neomacs" "webkit/neomacs" "agent-shell/neomacs" "database/neomacs"
                   "telegram/neomacs")))
  (should (member "editor/smooth" +test-neomacs--in-neomacs)))

(ert-deftest neomacs/a-part-per-neomacs-el ()
  "Every config/NAME/neomacs.el is loaded by config/NAME.el, in neomacs."
  (dolist (file (file-expand-wildcards (expand-file-name "config/*/neomacs.el" +test-root)))
    (let ((name (file-name-nondirectory (directory-file-name (file-name-directory file)))))
      (should (member (concat name "/neomacs") +test-neomacs--in-neomacs)))))

;; ====== ITS OWN SCROLLING ======

(ert-deftest neomacs/its-own-scrolling-on ()
  "After the first key and the first file: ultra-scroll and good-scroll, which
Doom's module would have started, off; the built-in pixel scrolling on, the
wheel its."
  (should (memq 'ultra-scroll-mode (car +test-neomacs--module-hooks)))
  (should (memq 'good-scroll-mode (car +test-neomacs--module-hooks)))
  (should (memq 'ultra-scroll-mode (cadr +test-neomacs--module-hooks)))
  (run-hooks 'doom-first-input-hook 'doom-first-file-hook)
  (should-not (bound-and-true-p ultra-scroll-mode))
  (should-not (bound-and-true-p good-scroll-mode))
  (should pixel-scroll-precision-mode)
  (with-temp-buffer
    (should (eq (key-binding [wheel-down] t) 'pixel-scroll-precision))))

(defmacro +test-neomacs--wheel (&rest body)
  "BODY with the clock at `now' (setq it to move) and the steps scrolled
counted in `steps', none done; `(step)' a wheel step over the window."
  (declare (indent 0))
  `(let ((now 1000.0) (steps 0) (+my/smooth--pixel-last nil)
         (this-command 'pixel-scroll-precision) (last-command nil))
     (cl-letf (((symbol-function 'float-time) (lambda (&optional _) now))
               ((symbol-function 'pixel-scroll-precision-scroll-down) (lambda (_) (cl-incf steps)))
               ((symbol-function 'pixel-scroll-accumulate-velocity) #'ignore)
               ((symbol-function 'device-class) (lambda (&rest _) 'touchpad)))
       (cl-flet ((step (&optional window)
                   (pixel-scroll-precision
                    (list 'wheel-down (list (or window (selected-window)) 1 '(0 . 0) 0) 1 '(0 . -5) '(0 . -5)))))
         ,@body))))

(ert-deftest neomacs/scrolling-p-with-the-built-in-scrolling ()
  "Non-nil from a step on, between the steps too, until none came for
`+my/smooth-scroll-idle'; nil at once after another command."
  (+test-neomacs--wheel
    (should-not (+my/smooth-scrolling-p))
    (step)
    (should (= steps 1))
    (should (+my/smooth-scrolling-p))
    (setq this-command nil last-command 'pixel-scroll-precision
          now (+ now (* 0.9 +my/smooth-scroll-idle)))
    (should (+my/smooth-scrolling-p))
    (step)
    (setq now (+ now (* 0.9 +my/smooth-scroll-idle)))
    (should (+my/smooth-scrolling-p))
    (setq last-command 'evil-next-line)
    (should-not (+my/smooth-scrolling-p))
    (setq last-command 'pixel-scroll-precision)
    (setq now (+ now +my/smooth-scroll-idle))
    (should-not (+my/smooth-scrolling-p))))

(ert-deftest neomacs/scrolling-p-while-the-step-scrolls ()
  "Non-nil already as the first step scrolls (a mouse's notch redisplays
several times within it)."
  (+test-neomacs--wheel
    (let (seen)
      (cl-letf (((symbol-function 'pixel-scroll-precision-scroll-down)
                 (lambda (_) (setq seen (+my/smooth-scrolling-p)))))
        (step))
      (should seen))))

(ert-deftest neomacs/the-wheel-leaves-the-minibuffer ()
  (+test-neomacs--wheel
    (step (minibuffer-window))
    (should (= steps 0))
    (should-not (+my/smooth-scrolling-p))))

(ert-deftest neomacs/the-cursor-s-line-whole ()
  "As in Emacs: asked of redisplay once pixel scrolling is on."
  (should (eq (default-value 'make-cursor-line-fully-visible) #'+my/smooth-cursor-line-whole-p)))

(defun +test-neomacs--steps (scroll answers)
  "SCROLL called with a step of 1 pixel in a window 100 pixels tall, under
lines of 23 (3 until a redraw, when the first look finds none), each look for
a position given the next of ANSWERS: (Ys looked at, looks before each redraw,
starts set, the error or nil)."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "*steps*" "one\ntwo\nthree\n" #'text-mode))
    (let ((tab-line (if (car answers) 20 0))
          asked redraws starts failed)
      (cl-letf (((symbol-function 'posn-at-x-y)
                 (lambda (_x y &rest _)
                   (push y asked)
                   (when-let* ((position (pop answers))) (list (selected-window) position '(0 . 0) 0))))
                ((symbol-function 'window-tab-line-height) (lambda (&rest _) tab-line))
                ((symbol-function 'window-header-line-height) (lambda (&rest _) 3))
                ((symbol-function 'window-body-height) (lambda (&rest _) 100))
                ((symbol-function 'window-edges) (lambda (&rest _) '(0 0 100 100)))
                ((symbol-function 'window-text-height) (lambda (&rest _) 100))
                ((symbol-function 'window-text-pixel-size) (lambda (&rest _) '(10 1 2)))
                ((symbol-function 'redisplay) (lambda (&rest _) (setq tab-line 20) (push (length asked) redraws)))
                ((symbol-function 'set-window-start) (lambda (_window start &rest _) (push start starts)))
                ((symbol-function 'set-window-vscroll) #'ignore)
                ;; The cursor out of the window: a step moves it.
                ((symbol-function 'pos-visible-in-window-p) #'ignore))
        (condition-case err (funcall scroll 1) (error (setq failed err))))
      (list (nreverse asked) redraws starts failed))))

(ert-deftest neomacs/a-step-only-where-a-position-is-found ()
  "No position found for a step, down or up: a redraw, then the step; still
none after it: no step, no error. One found: the step at once. The window's
start never nil."
  (pcase-dolist (`(,scroll ,y ,start) '((pixel-scroll-precision-scroll-down 24 5)
                                        (pixel-scroll-precision-scroll-up 122 2)))
    (should (equal (+test-neomacs--steps scroll '(nil nil)) `((,(- y 20) ,y) (1) nil nil)))
    (should (equal (+test-neomacs--steps scroll '(nil 5 5)) `((,(- y 20) ,y ,y) (1) (,start) nil)))
    (should (equal (+test-neomacs--steps scroll '(5 5)) `((,y ,y) nil (,start) nil)))))

;; ====== ITS BARS ======

(defun +test-neomacs--bar (bar)
  "BAR's width, height, ascent and face; an error if it isn't a space."
  (should (equal (substring-no-properties bar) " "))
  (pcase (get-text-property 0 'display bar)
    (`(space :width (,width) :height (,height) :ascent (,ascent))
     (list width height ascent (get-text-property 0 'face bar)))
    (other (ert-fail (list "not a space" other)))))

(defmacro +test-neomacs--graphic (&rest body)
  "BODY as in a graphical frame, its font 13 pixels above the line, 4 below."
  (declare (indent 0))
  `(cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
             ((symbol-function 'face-font) (lambda (&rest _) "font"))
             ((symbol-function 'font-info) (lambda (&rest _) (vector "" "" 13 17 0 0 0 8 13 4))))
     ,@body))

(ert-deftest neomacs/the-tabs-bar-without-an-image ()
  "As wide and tall as the image, in its colour, the text centred in it."
  (+test-neomacs--graphic
    (let ((+my/tabs-bar-width 2) (+my/tabs-height 22))
      (should (equal (+test-neomacs--bar (+my/tabs-bar "#51afef"))
                     '(2 22 16 (:background "#51afef")))))
    (let ((+my/tabs-bar-width 3) (+my/tabs-height 30))
      (should (equal (+test-neomacs--bar (+my/tabs-bar "#ff0000"))
                     '(3 30 20 (:background "#ff0000")))))))

(ert-deftest neomacs/a-tab-s-bar-is-the-tab-s ()
  "In the tab's text: the accent colour on the current tab, the tab's own on
the others; a click on it and the hover the tab's."
  (require 'tab-line)
  (+test-with-reset
    (let ((a (generate-new-buffer "a")) (b (generate-new-buffer "b")))
      (switch-to-buffer a)
      (cl-letf (((symbol-function '+my/tabs--fit) (lambda (label make _) (funcall make label)))
                ((symbol-function 'face-background) (lambda (face &rest _) (symbol-name face))))
        (+test-neomacs--graphic
          (pcase-dolist (`(,tab ,colour) `((,a "highlight") (,b "tab-line-tab-inactive")))
            (let ((text (+my/tabs-format tab (list a b))))
              (should (equal (nth 3 (+test-neomacs--bar (substring text 0 1))) (list :background colour)))
              (should (eq (get-text-property 0 'tab text) tab))
              (should (eq (get-text-property 0 'keymap text) tab-line-tab-map))
              (should (get-text-property 0 'mouse-face text)))))))))

(ert-deftest neomacs/a-tab-s-hover-in-colours-of-its-own ()
  "All over a tab, the current one or not, its window selected or not: a
hover face in explicit colours, each tab its own, its background unlike the
current tab's, in a dark theme and in a light one."
  (require 'tab-line)
  (require 'doom-themes)                ; `doom-blend'
  (+test-with-reset
    (let ((a (generate-new-buffer "a")) (b (generate-new-buffer "b")))
      (switch-to-buffer a)
      (pcase-dolist (`(,bg ,fg) '(("#282c34" "#bbc2cf") ("#fafafa" "#383a42") ("#000000" "#ffffff")))
        (dolist (selected '(t nil))
          (cl-letf (((symbol-function '+my/tabs--fit) (lambda (label make _) (funcall make label)))
                    ((symbol-function 'face-background) (lambda (&rest _) bg))
                    ((symbol-function 'face-foreground) (lambda (&rest _) fg))
                    ((symbol-function 'color-defined-p) #'stringp)
                    ((symbol-function 'mode-line-window-selected-p) (lambda () selected)))
            (let (hovers)
              (dolist (buffer (list a b))
                (let* ((tab (+my/tabs-format buffer (list a b)))
                       (hover (get-text-property 0 'mouse-face tab)))
                  (should (consp hover))
                  (should (string-prefix-p "#" (plist-get (car hover) :background)))
                  (should-not (equal (plist-get (car hover) :background) bg))
                  (should (eq (cadr hover) 'tab-line-highlight))
                  (should-not (text-property-not-all 0 (length tab) 'mouse-face hover tab))
                  (push hover hovers)))
              (should-not (eq (car hovers) (cadr hovers))))))))))

(defun +test-neomacs--close-button (button)
  "The tabs' close button in neomacs, where Emacs's is BUTTON."
  (require 'tab-line)
  (let ((tab-line-close-button button)
        (after-load-alist nil))
    ;; tab-line is loaded: its `after!' runs at once.
    (+test-load "config/editor/neomacs")
    tab-line-close-button))

(ert-deftest neomacs/a-tab-s-close-button-without-an-image ()
  "A text ×, no image, in the tab's own background all over, the current tab or
not; its click, help and highlight as Emacs's."
  (require 'tab-line)
  (+test-with-reset
    (let* ((a (generate-new-buffer "a")) (b (generate-new-buffer "b"))
           (tab-line-close-button
            (+test-neomacs--close-button
             (propertize " " 'display '(image :type svg :margin (2 . 0)) 'face 'shadow 'rear-nonsticky nil
                         'keymap tab-line-tab-close-map 'mouse-face 'tab-line-close-highlight
                         'help-echo "Click to close tab")))
           (size (length tab-line-close-button)))
      (should (equal (string-trim (substring-no-properties tab-line-close-button)) "×"))
      (dotimes (i size)
        (should-not (eq (car-safe (get-text-property i 'display tab-line-close-button)) 'image))
        (should (eq (get-text-property i 'mouse-face tab-line-close-button) 'tab-line-close-highlight)))
      (switch-to-buffer a)
      (pcase-dolist (`(,tab ,face) `((,a tab-line-tab-current) (,b tab-line-tab-inactive)))
        (let* ((text (+my/tabs-format tab (list a b)))
               (end (1- (length text))))
          (cl-loop for i from (- end size) below end
                   do (should (equal (get-text-property i 'face text) (list 'shadow face)))
                   (should (equal (get-text-property i 'help-echo text) "Click to close tab"))
                   (should (eq (keymap-lookup (get-text-property i 'keymap text) "<tab-line> <mouse-1>")
                               #'tab-line-close-tab))))))))

(ert-deftest neomacs/a-tab-s-close-button-in-text-stays ()
  "On a text terminal Emacs's has no image: left as it is."
  (let ((button (propertize " x" 'face 'shadow)))
    (should (equal-including-properties (+test-neomacs--close-button (copy-sequence button)) button))))

(ert-deftest neomacs/the-mode-line-s-bar-without-an-image ()
  "In its face's background; with none (other windows'), in the line's own
foreground, as Emacs paints it. None without a size, as the package's."
  (require 'doom-modeline)
  (cl-letf (((symbol-function 'face-background)
             (lambda (face &rest _) (and (eq face 'doom-modeline-bar) "#51afef"))))
    (+test-neomacs--graphic
      (should (equal (+test-neomacs--bar (doom-modeline--create-bar-image 'doom-modeline-bar 3 21))
                     '(3 21 15 (:background "#51afef"))))
      (should (equal (+test-neomacs--bar (doom-modeline--create-bar-image 'doom-modeline-bar-inactive 3 21))
                     '(3 21 15 (:inverse-video t))))
      (should-not (doom-modeline--create-bar-image 'doom-modeline-bar 0 21))
      (should-not (doom-modeline--create-bar-image 'doom-modeline-bar 3 nil)))))

(ert-deftest neomacs/dirvish-s-bars-without-an-image ()
  "Its mode line's and its header line's, each as tall as its line, in the
line's own foreground; none on a text terminal."
  (require 'dirvish)
  (let ((dirvish-mode-line-bar-image-width 3)
        (dirvish-mode-line-height 21)
        (dirvish-header-line-height '(25 . 35)))
    (+test-neomacs--graphic
      (should (equal (+test-neomacs--bar (dirvish--mode-line-bar-img nil nil)) '(3 21 15 (:inverse-video t))))
      (should (equal (+test-neomacs--bar (dirvish--mode-line-bar-img nil t)) '(3 25 17 (:inverse-video t))))
      (should (equal (+test-neomacs--bar (dirvish--mode-line-bar-img t t)) '(3 35 22 (:inverse-video t)))))
    (should-not (dirvish--mode-line-bar-img nil nil))))

(ert-deftest neomacs/dirvish-s-two-lines-have-room ()
  "In a full frame, the windows of Dirvish's path and status lines are their
line's height and a little more, though their height is fixed, and stay so once
built again; one taller already stays so. Left alone with no such layout, or on
a text terminal."
  (require 'dirvish)
  (should (advice-member-p #'+my/neomacs-dirvish-lines-a 'dirvish--build-layout))
  (let ((dirvish-mode-line-height 3)
        (dirvish-header-line-height '(2 . 4))
        (+my/neomacs-dirvish-room 1)    ; a text frame's pixels are lines
        (layout '(1 0.11 0.55))
        (buffers (mapcar (lambda (type) (cons type (generate-new-buffer (format " *test-%s*" type))))
                         '(header footer))))
    (unwind-protect
        (save-window-excursion
          (delete-other-windows)
          (let* ((window-min-height 1)
                 (header (split-window nil -2 'above))
                 (footer (split-window nil -2 'below))
                 (heights (lambda () (list (window-pixel-height header) (window-pixel-height footer)))))
            (set-window-buffer header (alist-get 'header buffers))
            (set-window-buffer footer (alist-get 'footer buffers))
            (dolist (buffer buffers)
              (with-current-buffer (cdr buffer) (setq window-size-fixed 'height)))
            (cl-letf (((symbol-function 'dirvish--special-buffer) (lambda (type &rest _) (alist-get type buffers)))
                      ((symbol-function 'dv-curr-layout) (lambda (_) layout)))
              (+my/neomacs-dirvish-lines-a 'dv)
              (should (equal (funcall heights) '(2 2)))
              (+test-neomacs--graphic
                (setq layout nil)
                (+my/neomacs-dirvish-lines-a 'dv)
                (should (equal (funcall heights) '(2 2)))
                (setq layout '(1 0.11 0.55))
                (let* (pixelwise
                       (note (lambda (&rest _) (push window-resize-pixelwise pixelwise))))
                  (advice-add 'window-resize :before note)
                  (unwind-protect
                      (dotimes (_ 2)
                        (+my/neomacs-dirvish-lines-a 'dv)
                        (should (equal (funcall heights) '(5 4))))
                    (advice-remove 'window-resize note))
                  ;; By pixels (else a GUI frame rounds to lines), and once.
                  (should (equal pixelwise '(t t))))
                (setq dirvish-mode-line-height 1)
                (+my/neomacs-dirvish-lines-a 'dv)
                (should (equal (funcall heights) '(5 4)))
                ;; More than the frame has: no error, and no window lost.
                (setq dirvish-mode-line-height 1000)
                (+my/neomacs-dirvish-lines-a 'dv)
                (should (window-live-p header))
                (should (< 4 (window-pixel-height footer) 1000))))
            (dolist (buffer buffers)
              (should (eq (buffer-local-value 'window-size-fixed (cdr buffer)) 'height)))))
      (mapc (lambda (buffer) (kill-buffer (cdr buffer))) buffers))))

;; ====== ITS LIGATURES ======

(defvar +ligatures-alist)
(defvar doom-init-ui-hook)
(defvar ligature-composition-table)
(defvar global-ligature-mode)

(defun +test-neomacs--ligatures (alist hook)
  "`doom-init-ui-hook', HOOK before, and the ligatures set, once the part loads
with ALIST as the module's."
  (let ((+ligatures-alist alist)
        (doom-init-ui-hook hook)
        (ligature-composition-table nil)
        (after-load-alist nil))
    (+test-load "config/editor/neomacs")
    (list doom-init-ui-hook ligature-composition-table)))

(ert-deftest neomacs/ligatures-as-doom-s-module-sets-them ()
  "The module's own for each mode, the mode on as the UI starts, after the
others there: in code they're composed, in text they aren't."
  (require 'ligature)
  (pcase-let ((`(,hook ,table) (+test-neomacs--ligatures '((prog-mode "->" "!=" "==") (t)) '(ignore))))
    (should (equal hook '(ignore global-ligature-mode)))
    (let ((ligature-composition-table table))
      (pcase-dolist (`(,mode ,composed) '((emacs-lisp-mode t) (text-mode nil)))
        (with-temp-buffer
          (funcall mode)
          (ligature-mode 1)
          (dolist (text '("->" "!=" "=="))
            (let ((rule (seq-find (lambda (rule) (and (vectorp rule) (eq (aref rule 2) 'font-shape-gstring)
                                                      (equal (string-match (aref rule 0) text) 0)
                                                      (= (match-end 0) 2)))
                                  (aref composition-function-table (aref text 0)))))
              (should (eq (and rule t) composed)))))))))

(ert-deftest neomacs/ligatures-left-alone ()
  "Nothing set when the module did it, or the mode is on; without the module;
without the package: no error."
  (require 'ligature)
  (let ((alist '((prog-mode "->"))))
    (should (equal (+test-neomacs--ligatures alist '(global-ligature-mode)) '((global-ligature-mode) nil)))
    (let ((global-ligature-mode t))
      (should (equal (+test-neomacs--ligatures alist nil) '(nil nil))))
    (should (equal (+test-neomacs--ligatures nil nil) '(nil nil)))
    (cl-letf (((symbol-function 'global-ligature-mode) nil))
      (should (equal (+test-neomacs--ligatures alist nil) '(nil nil))))))

;; ====== ITS HEX VIEW ======

(defvar hexl-program)

(defun +test-neomacs--program (name)
  "An executable file NAME in the temp folder; its path."
  (make-directory (file-name-directory (+test-tmp-file name)) t)
  (let ((file (+test-file name "#!/bin/sh\n")))
    (set-file-modes file #o755)
    file))

(defun +test-neomacs--hexl-program (own path &optional apps)
  "`hexl-program' once hexl loads, in a neomacs whose own programs are in the
folder OWN, with the folder PATH as the path and the Emacs.app's APPS."
  (require 'hexl)
  (let ((hexl-program "hexl")
        (exec-directory (file-name-as-directory own))
        (exec-path (list path))
        (+my/neomacs-emacs-apps apps)
        (after-load-alist nil))
    ;; hexl is loaded: its `after!' runs at once.
    (+test-load "config/editor/neomacs")
    hexl-program))

(ert-deftest neomacs/hexl-the-usual-emacs-s ()
  "Found from the `emacs' on the path, a link to it followed: in its app, or
where Linux has it; else in an Emacs.app."
  (let* ((none (+test-tmp-file "hexl/none/"))
         (app (+test-neomacs--program "hexl/Emacs.app/Contents/MacOS/libexec/hexl"))
         (linux (+test-neomacs--program "hexl/usr/libexec/emacs/31.1/x86_64-linux-gnu/hexl"))
         (link (+test-tmp-file "hexl/bin/emacs")))
    (make-directory none t)
    (make-directory (file-name-directory link) t)
    (make-symbolic-link (+test-neomacs--program "hexl/Emacs.app/Contents/MacOS/bin/emacs") link t)
    (should (equal (+test-neomacs--hexl-program none (file-name-directory link)) app))
    (should (equal (+test-neomacs--hexl-program
                    none (file-name-directory (+test-neomacs--program "hexl/usr/bin/emacs")))
                   linux))
    (should (equal (+test-neomacs--hexl-program none none (list (+test-tmp-file "hexl/Emacs.app"))) app))
    ;; None anywhere: as it was.
    (should (equal (+test-neomacs--hexl-program none none) "hexl"))))

(ert-deftest neomacs/hexl-its-own-once-it-ships-one ()
  (let ((own (+test-neomacs--program "hexl/own/hexl")))
    (+test-neomacs--program "hexl/Emacs.app/Contents/MacOS/libexec/hexl")
    (should (equal (+test-neomacs--hexl-program (file-name-directory own) "/nowhere/"
                                                (list (+test-tmp-file "hexl/Emacs.app")))
                   "hexl"))))

;; ====== ITS STRIPE ======

(defun +test-neomacs--rows-pixels (text palette)
  "TEXT (`+my/stripe--rows') back as a pixel string, PALETTE's characters."
  (let ((pixels ""))
    (dotimes (i (length text) pixels)
      (when-let* ((space (get-text-property i 'display text)))
        (let ((colour (or (plist-get (get-text-property i 'face text) :background) "None")))
          (setq pixels (concat pixels (make-string (car (plist-get (cdr space) :height))
                                                   (car (rassoc colour palette))))))))))

(ert-deftest neomacs/the-strip-as-rows ()
  "A row for each run of a colour, as tall as the run, no image: the same
pixels as the image's, down to a single one. In the frame's own font: a
smaller one widens the line numbers of every window."
  (let ((palette '((?\s . "None") (?t . "#111111") (?6 . "#ff0000"))))
    (dolist (pixels '("   ttt66 6  " "t" "6t6" "      " ""))
      (let ((text (+my/stripe--rows pixels 7 palette)))
        (should (equal (+test-neomacs--rows-pixels text palette) pixels))
        (should-not (string-suffix-p "\n" text))
        (dotimes (i (length text))
          (should-not (plist-member (get-text-property i 'face text) :height))
          (pcase (get-text-property i 'display text)
            ('nil (should (eq (aref text i) ?\n))
                  (should (eq (get-text-property i 'line-height text) t)))
            (`(space . ,spec) (should (equal (plist-get spec :width) '(7))))
            (other (ert-fail (list "not a row" other)))))))))

(ert-deftest neomacs/the-strip-painted-without-an-image ()
  "Painted in its frame as rows, the strip's keys on them all, shown from the
first; no image made or flushed, the frame not drawn anew."
  (should (eq +my/stripe--paint-function #'+my/stripe--paint-rows))
  (+test-with-reset
    (let ((buffer (generate-new-buffer " *strip*"))
          (+my/stripe--to-redraw nil))
      (unwind-protect
          (cl-letf (((symbol-function '+my/stripe--image) (lambda (&rest _) (ert-fail "an image made")))
                    ((symbol-function 'image-flush) (lambda (&rest _) (ert-fail "an image flushed"))))
            (switch-to-buffer buffer)
            (setq buffer-read-only t)
            (dolist (pixels '("  tt  " "    tt"))
              (funcall +my/stripe--paint-function (list nil (selected-frame) nil nil)
                       pixels 7 '((?\s . "None") (?t . "#111111")))
              (should (equal (+test-neomacs--rows-pixels (buffer-string) '((?\s . "None") (?t . "#111111")))
                             pixels))
              (should (= (window-start) (window-point) 1))
              (should-not (text-property-not-all (point-min) (point-max) 'keymap +my/stripe--strip-map)))
            (should-not +my/stripe--to-redraw))
        (kill-buffer buffer)))))

(defun +test-neomacs--interval (neomacs &optional own)
  "The stripe's wait once config/stripe.el has loaded, in neomacs (NEOMACS
non-nil) or Emacs, with OWN set before, or nothing."
  (let ((+my/neomacs-p neomacs)
        (was +my/stripe-scroll-interval))
    (unwind-protect
        (progn
          (makunbound '+my/stripe-scroll-interval)
          (when own (set '+my/stripe-scroll-interval own))
          ;; The entry file and neomacs's part alone.
          (cl-letf* ((load (symbol-function 'doom-load))
                     ((symbol-function 'doom-load)
                      (lambda (path &rest args)
                        (when (string-match-p "stripe/neomacs" path)
                          (apply load path args)))))
            (+test-load "config/stripe"))
          (default-value '+my/stripe-scroll-interval))
      (set '+my/stripe-scroll-interval was))))

(ert-deftest neomacs/the-strip-at-each-step-of-a-scroll ()
  "No wait between a strip's paints in neomacs; Emacs's stays; a value set
before (.local/init.el) holds in both."
  (should (equal (+test-neomacs--interval t) 0))
  (should (equal (+test-neomacs--interval nil) 0.05))
  (should (equal (+test-neomacs--interval t 0.05) 0.05))
  (should (equal (+test-neomacs--interval t 0.2) 0.2))
  (should (equal (+test-neomacs--interval nil 0.2) 0.2)))

(defmacro +test-neomacs--window-lines (&rest body)
  "BODY in a window 1121 pixels tall at `top', its tab bar, header line and
mode line as tall as `tab', `header' and `mode' (setq them), text lines 17."
  (declare (indent 0))
  `(let ((top 0) (tab 22) (header 34) (mode 21))
     (cl-letf (((symbol-function 'frame-char-height) (lambda (&rest _) 17))
               ((symbol-function 'window-tab-line-height) (lambda (&rest _) tab))
               ((symbol-function 'window-header-line-height) (lambda (&rest _) header))
               ((symbol-function 'window-mode-line-height) (lambda (&rest _) mode))
               ((symbol-function 'window-pixel-edges) (lambda (&rest _) (list 0 top 800 (+ top 1121))))
               ((symbol-function 'window-inside-pixel-edges)
                (lambda (&rest _) (list 0 (+ top tab header) 800 (- (+ top 1121) mode))))
               ((symbol-function 'window-body-height)
                (lambda (_ &optional pixels)
                  (let ((height (- 1121 tab header mode)))
                    (if pixels height (/ height 17))))))
       (set-window-parameter nil '+my/stripe-text-area nil)
       (unwind-protect (progn ,@body)
         (set-window-parameter nil '+my/stripe-text-area nil)))))

(ert-deftest neomacs/the-text-s-height-kept-in-a-scroll ()
  "Each of the window's lines counted as a line of text, as neomacs does once
it's scrolled: the text area last measured. Measured again, or the window
moved, or its header line gone: as it is."
  (+test-neomacs--window-lines
    (cl-flet ((area () (+my/stripe--text-area (selected-window)))
              (forgotten () (setq tab 17 header 17 mode 17)))
      ;; Never measured: what neomacs says.
      (forgotten)
      (should (equal (area) '(34 1070 62)))
      (setq tab 22 header 34 mode 21)
      (should (equal (area) '(56 1044 61)))
      (forgotten)
      (should (equal (area) '(56 1044 61)))
      ;; The header line a row shorter, drawn.
      (setq tab 22 header 17 mode 21)
      (should (equal (area) '(39 1061 62)))
      (forgotten)
      (should (equal (area) '(39 1061 62)))
      (setq header 0)
      (should (equal (area) '(17 1087 63)))
      (setq header 17 top 100)
      (should (equal (area) '(134 1070 62))))))

(ert-deftest neomacs/a-press-on-a-row ()
  "How far down the strip a press is: in its frame on a row (its place in the
row isn't), in its image in Emacs."
  (should (= (+my/stripe--press-y '(w 5 (3 . 150) 0 nil 5 (0 . 0) nil (3 . 7) (7 . 40))) 150))
  (should (= (+my/stripe--press-y '(w 1 (3 . 9) 0 nil 1 (0 . 0) (image :type xpm) (3 . 150) (7 . 294))) 150)))

(ert-deftest neomacs/the-image-stays-emacs-s ()
  "gui.el's own default, Emacs's: the image, and its frame drawn anew."
  (let ((+my/stripe--to-redraw nil)
        (entry (list nil (selected-frame) nil nil)))
    (cl-letf (((symbol-function '+my/stripe--fill) #'ignore)
              ((symbol-function 'run-at-time) #'ignore))
      (+my/stripe--paint-image entry "tt" 7 '((?t . "#111111"))))
    (should (eq (plist-get (cdr (nth 3 entry)) :type) 'xpm))
    (should (equal +my/stripe--to-redraw (list (selected-frame))))))

;; Emacs can't read a bitmap back: what the part defines is caught as it loads.
(ert-deftest neomacs/a-cut-line-s-arrow-in-the-left-half ()
  "The arrow of a cut line: as wide as the fringe and the strip's margin, drawn
in the fringe's half only, with Emacs's own pixels."
  (let (bitmaps)
    (cl-letf (((symbol-function 'define-fringe-bitmap)
               (lambda (name &rest args) (push (cons name args) bitmaps))))
      (+test-load "config/stripe/neomacs"))
    (pcase-let ((`(,bits ,height ,width . ,_) (alist-get 'right-arrow bitmaps)))
      (should (= width 16))
      (should (= (or height (length bits)) 8))
      (should (equal (mapcar (lambda (row) (logand row #xff)) bits) (make-list 8 0)))
      (should (equal (mapcar (lambda (row) (ash row -8)) bits)
                     '(#x18 #x0c #x06 #x3f #x3f #x06 #x0c #x18))))))

(ert-deftest neomacs/the-arrow-stays-emacs-s ()
  "The stripe's other parts leave Emacs's arrow alone."
  (let ((+my/neomacs-p nil)
        bitmaps)
    (cl-letf (((symbol-function 'define-fringe-bitmap)
               (lambda (name &rest _) (push name bitmaps))))
      (+test-load "config/stripe"))
    (should-not (memq 'right-arrow bitmaps))))

;; ====== A PANE BROUGHT BACK ======

(defconst +test-neomacs--kept
  '(tab-line-buffers quit-restore quit-restore-prev window-preserved-size no-other-window
    no-delete-other-windows +my/tiling-main +my/tiling-share +my/treemacs-width +my/sidebar
    +my/commit-project-buffer window-atom delete-other-windows +my/merge-view)
  "The window parameters a pane brought back needs.")

(defun +test-neomacs--close (window)
  "WINDOW deleted, without the parameters neomacs doesn't bring back with its
layout: all but those in `window-persistent-parameters' (Emacs brings back
all: those not listed are cleared here)."
  (let ((parameters (mapcar #'car (window-parameters window)))
        (ignore-window-parameters t))
    (delete-window window)
    (dolist (parameter parameters)
      (set-window-parameter window parameter nil))))

(ert-deftest neomacs/a-pane-back-with-its-parameters ()
  "A pane closed and its layout put back: the parameters this config needs
there as they were; its overlays not."
  (+test-with-reset
    (let ((window (split-window))
          (overlay (make-overlay 1 1)))
      (dolist (parameter +test-neomacs--kept)
        (set-window-parameter window parameter (list parameter)))
      (dolist (parameter +my/deleted--window-parameters)
        (set-window-parameter window parameter overlay))
      (let ((layout (current-window-configuration)))
        (+test-neomacs--close window)
        (set-window-configuration layout))
      (should (window-live-p window))
      (dolist (parameter +test-neomacs--kept)
        (should (equal (window-parameter window parameter) (list parameter))))
      (dolist (parameter +my/deleted--window-parameters)
        (should-not (window-parameter window parameter)))
      ;; None left that keeps a window of the next test from being deleted.
      (dolist (parameter +test-neomacs--kept)
        (set-window-parameter window parameter nil)))))

(ert-deftest neomacs/winner-undo-keeps-the-tabs-order ()
  "Three files in a pane, the first shown again, the pane closed, winner's
undo: the tabs in the same order."
  (require 'winner)
  (require 'tab-line)
  (+test-with-reset
    (let ((files (mapcar (lambda (name) (find-file-noselect (+test-file name "text\n")))
                         '("a.txt" "b.txt" "c.txt")))
          (window (split-window))
          (winner-was winner-mode)
          (last-command 'test))
      ;; What winner does as COMMAND ends, windows changed (no redisplay here
      ;; to run its hooks).
      (cl-flet ((ends (command)
                  (let ((this-command command))
                    (winner-change-fun)
                    (winner-save-old-configurations))))
        (unwind-protect
            (progn
              (winner-mode 1)
              (with-selected-window window
                (switch-to-buffer (car files))
                (set-window-prev-buffers nil nil)
                (+my/tabs-window-buffers)
                (dolist (file (list (nth 1 files) (nth 2 files) (car files)))
                  (switch-to-buffer file)
                  (+my/tabs-window-buffers))
                (should (equal (+my/tabs-window-buffers) files)))
              (ends 'show)
              (+test-neomacs--close window)
              (ends 'close)
              (let ((this-command 'winner-undo))
                (winner-undo))
              (should (window-live-p window))
              (with-selected-window window
                (should (equal (+my/tabs-window-buffers) files))))
          (unless winner-was (winner-mode -1)))))))

(ert-deftest neomacs/a-layout-as-text-without-them ()
  "A layout kept as text (a workspace's, its file) has none of them, buffers
or windows: it can be read back."
  (+test-with-reset
    (let ((window (split-window)))
      (dolist (parameter '(tab-line-buffers quit-restore +my/commit-project-buffer))
        (set-window-parameter window parameter (list (current-buffer) window)))
      (let ((state (prin1-to-string (window-state-get (frame-root-window) t))))
        (should-not (string-search "#<" state))
        (should (read state))))))

;; ====== CLOSED WINDOWS ======

(ert-deftest neomacs/its-closed-windows ()
  "Those seen open and closed since, each given once; one brought back, then
closed again, given again. The clean-up (deleted.el) asks for them there."
  (should (eq +my/deleted--windows-function #'+my/neomacs-dead-windows))
  (+test-with-reset
    (let* ((+my/neomacs--windows (make-hash-table :test 'eq :weakness 'key))
           (window (split-window))
           (layout (current-window-configuration)))
      (should-not (+my/neomacs-dead-windows))
      (dotimes (_ 2)
        (delete-window window)
        (should (equal (+my/neomacs-dead-windows) (list window)))
        (should-not (+my/neomacs-dead-windows))
        (set-window-configuration layout)
        (should-not (+my/neomacs-dead-windows))))))

;; ====== A PANE FITTED ONCE DRAWN ======

(defmacro +test-neomacs--fitting (&rest body)
  "BODY with a buffer `view' of 3 lines attached below its source, in the
window `cell', its mode line a line until drawn (`drawn'), then 2; each fit's
lines in `fits', the last first."
  (declare (indent 0))
  `(+test-with-reset
     (let* ((+my/attached--buffers nil)
            (+my/neomacs--refits nil)
            (source (+test-buffer "source.txt" "source"))
            (view (+test-buffer "view" "one\ntwo\nthree"))
            (drawn nil) (fits nil) cell)
       (cl-letf (((symbol-function 'redisplay) (lambda (&rest _) (setq drawn t)))
                 ((symbol-function 'fit-window-to-buffer)
                  (lambda (window _max least &rest _)
                    (let ((lines (max least (+ 3 (if drawn 2 1)))))
                      (push lines fits)
                      (window-resize window (- lines (window-total-height window)) nil t)))))
         (unwind-protect
             (progn
               (switch-to-buffer source)
               (setq cell (+my/attached-show view source 'below))
               ,@body)
           (+my/attached-close view))))))

(ert-deftest neomacs/an-attached-pane-fitted-again-once-drawn ()
  "Fitted before it's drawn, several times: once more after, its last row
whole; then never by itself: a height you give it stays."
  (+test-neomacs--fitting
    (+my/attached-fit view 1)
    (+my/attached-fit view 1)
    (should (equal fits '(4 4)))
    (should (= (window-total-height cell) 4))
    (+test-timers-run)
    (should (equal fits '(5 4 4)))
    (should (= (window-total-height cell) 5))
    (should-not +my/neomacs--refits)
    (window-resize cell 2 nil t)
    (+test-timers-run)
    (should (= (window-total-height cell) 7))
    (should (= (length fits) 3))))

(ert-deftest neomacs/an-attached-pane-gone-not-fitted-again ()
  "Closed, or showing another buffer, before it's drawn: left alone."
  (+test-neomacs--fitting
    (+my/attached-fit view 1)
    (+my/attached-close view)
    (should-not (window-live-p cell))
    (+test-timers-run)
    (should (= (length fits) 1))
    (should-not +my/neomacs--refits))
  (+test-neomacs--fitting
    (+my/attached-fit view 1)
    (set-window-dedicated-p cell nil)
    (cl-letf (((symbol-function 'redisplay)
               (lambda (&rest _) (set-window-buffer cell (+test-buffer "other" "x")))))
      (+test-timers-run))
    (should (= (length fits) 1))
    (should-not +my/neomacs--refits)))

(ert-deftest neomacs/a-grid-s-fewest-lines-counted-once-drawn ()
  "The results grid's fewest lines (with pins, from its lines' heights):
counted again once it's drawn; another attached buffer's left."
  (+test-neomacs--fitting
    (+my/attached-fit view 6)
    (cl-letf (((symbol-function '+my/database-results--min-lines) (lambda () (if drawn 8 7))))
      (+test-timers-run)
      (should (equal fits '(6 6)))
      (with-current-buffer view (setq major-mode '+my/database-results-mode))
      (setq drawn nil)
      (+my/attached-fit view 7)
      (+test-timers-run)
      (should (equal fits '(8 7 6 6))))))
