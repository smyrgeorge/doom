;;; tests/unit/test-neomacs.el -*- lexical-binding: t; -*-
;; Neomacs (docs/neomacs.md): how config.el tells it from Emacs, and when; the
;; parts each program loads; then, loaded here as in neomacs, its own
;; scrolling and its bars (config/editor/neomacs.el) and its stripe
;; (config/stripe/neomacs.el), both without an image. Its sidebar's rows:
;; test-treemacs.el; its web pages' answers: test-webkit.el.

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

(defvar +test-neomacs--in-emacs (+test-neomacs--loads nil "config/stripe" "config/editor" "config/treemacs" "config/webkit")
  "The stripe's, the editor's, the sidebar's and the web pages' parts, in Emacs.")

(defvar +test-neomacs--in-neomacs (+test-neomacs--loads t "config/stripe" "config/editor" "config/treemacs" "config/webkit")
  "The stripe's, the editor's, the sidebar's and the web pages' parts, in neomacs.")

;; As in neomacs: Doom's module, then this config.
(setq +my/neomacs-p t)
(+test-load-module :ui 'smooth-scroll)
(defvar +test-neomacs--module-hooks (list doom-first-input-hook doom-first-file-hook)
  "What Doom's smooth-scroll module waits for, before the config loads.")
(+test-load "config/emacs" "config/emacs/childframe" "config/stripe" "config/editor")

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
                 '("stripe/neomacs" "editor/neomacs" "treemacs/neomacs" "webkit/neomacs")))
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
              (should (eq (get-text-property 0 'mouse-face text) 'tab-line-highlight)))))))))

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
pixels as the image's, down to a single one."
  (let ((palette '((?\s . "None") (?t . "#111111") (?6 . "#ff0000"))))
    (dolist (pixels '("   ttt66 6  " "t" "6t6" "      " ""))
      (let ((text (+my/stripe--rows pixels 7 palette)))
        (should (equal (+test-neomacs--rows-pixels text palette) pixels))
        (should-not (string-suffix-p "\n" text))
        (dotimes (i (length text))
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
