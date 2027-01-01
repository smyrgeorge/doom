;;; $DOOMDIR/config/editor/neomacs.el -*- lexical-binding: t; -*-
;; The editor in neomacs: its own scrolling, by pixels, instead of ultra-scroll,
;; its glide and good-scroll (glide.el); the bars without an image; Dirvish's two
;; lines; the tabs' hover and ✕; the ligatures; the hex view's program, the
;; usual Emacs's. Loaded from config/editor.el, in neomacs only
;; (docs/neomacs.md).

(defvar dirvish-mode-line-bar-image-width)
(declare-function dirvish--mode-line-height "dirvish")
(declare-function dirvish--special-buffer "dirvish")
(declare-function dv-curr-layout "dirvish")

;; ITS OWN SCROLLING
;; Neomacs scrolls Emacs's built-in way (`pixel-scroll-precision') fast;
;; ultra-scroll, the glide and good-scroll ran in Lisp at each step, without
;; native compilation there, and the trackpad lagged. Doom's smooth-scroll module
;; starts them with the first key and the first file: taken off those hooks.
;; The module stays on in init.el: both programs share one Doom build.
;; (Neomacs can even move the text before any Lisp runs, but only with nothing
;; unknown on `pre-command-hook', where Evil and others are, and this command
;; not advised, as it is below: not here.)
(remove-hook 'doom-first-input-hook #'ultra-scroll-mode)
(remove-hook 'doom-first-file-hook #'ultra-scroll-mode)
(remove-hook 'doom-first-input-hook #'good-scroll-mode)

(pixel-scroll-precision-mode 1)

(defadvice! +my/smooth-pixel-scroll-a (fn event)
  "The step's time noted, before it scrolls (`+my/smooth-scrolling-p'); over
the minibuffer, handled there (see THE MINIBUFFER in smooth.el)."
  :around #'pixel-scroll-precision
  (unless (+my/smooth--minibuffer-wheel event)
    (setq +my/smooth--pixel-last (float-time))
    (funcall fn event)))

;; A trackpad can send several steps before neomacs redraws. It then finds no
;; position where a step looks for one, and the built-in functions went on with
;; nil: a step down set the window's start to it, on which the stripe and the
;; scroll limit failed, over and over; a step up moved the cursor to it, an
;; error (doom-8coj). Redrawn first, neomacs finds one.
(defun +my/neomacs-position-p (y)
  "Non-nil if neomacs finds the position Y pixels down the window's text,
after a redraw if need be."
  (cl-flet ((found ()
              ;; The lines' heights asked each time: the redraw can change them.
              (posn-point (posn-at-x-y 0 (+ y (window-tab-line-height) (window-header-line-height))))))
    (or (found)
        (progn (redisplay t)
               (found)))))

(defadvice! +my/neomacs-scroll-down-a (delta)
  "No step down whose position isn't found (see above)."
  :before-while #'pixel-scroll-precision-scroll-down-page
  (+my/neomacs-position-p delta))

(defadvice! +my/neomacs-scroll-up-a (delta)
  "No step up whose position isn't found (see above)."
  :before-while #'pixel-scroll-precision-scroll-up-page
  (+my/neomacs-position-p (- (window-body-height nil t) delta)))

;; THE BARS
;; The bar at the left of each tab (tabs.el), of the mode line (doom-modeline)
;; and of Dirvish's two lines is a PBM image coloured with `:foreground'.
;; Neomacs ignores that colour in a PBM: every bar was black. Here a bar is a
;; space as wide and as tall as the image, the colour its background: nothing
;; to decode.
(defun +my/neomacs-bar (color width height face)
  "A bar WIDTH and HEIGHT pixels in size, in COLOR, for a line in FACE.
COLOR nil: in the line's own foreground, as Emacs paints an image whose
colour is none. The line's text is centred in it, as beside an image with
`:ascent' `center'."
  (let* ((font (and (display-graphic-p) (ignore-errors (font-info (face-font face)))))
         ;; Emacs's `image_ascent': the font's ascent less its descent.
         (above (if font (- (aref font 8) (aref font 9)) 0)))
    (propertize " "
                'display `(space :width (,width) :height (,height)
                                 :ascent (,(/ (+ height above 1) 2)))
                'face (if color (list :background color) '(:inverse-video t)))))

(defadvice! +my/neomacs-tabs-bar-a (color)
  "A tab's bar, as `+my/tabs-bar', without an image (see THE BARS)."
  :override #'+my/tabs-bar
  (+my/neomacs-bar color +my/tabs-bar-width +my/tabs-height 'tab-line))

(defadvice! +my/neomacs-modeline-bar-a (face width height)
  "The mode line's bar without an image (see THE BARS)."
  :override #'doom-modeline--create-bar-image
  (when (and (numberp width) (> width 0) (numberp height) (> height 0))
    (+my/neomacs-bar (face-background face nil t) width height 'mode-line)))

(defadvice! +my/neomacs-dirvish-bar-a (fullframe-p header)
  "The bar of Dirvish's mode line, or of its HEADER line, without an image
\(see THE BARS). It has no colour of its own."
  :override #'dirvish--mode-line-bar-img
  (when (and (display-graphic-p) (numberp dirvish-mode-line-bar-image-width))
    (+my/neomacs-bar nil dirvish-mode-line-bar-image-width
                     (dirvish--mode-line-height fullframe-p header)
                     (if header 'header-line 'mode-line))))

;; DIRVISH'S TWO LINES
;; In a full frame, Dirvish's path and status lines are the header line and the
;; mode line of two windows of their own, fitted to that line's height. Neomacs
;; draws neither line in a window with no room for text under it: both were
;; empty. Those windows get a few pixels for text here.
(defvar +my/neomacs-dirvish-room 5
  "The pixels left for text in the windows of Dirvish's two lines.")

(defun +my/neomacs-dirvish-fit (window height)
  "Make WINDOW, one of Dirvish's two lines HEIGHT pixels tall, tall enough for
neomacs to draw it, as far as its frame has room. One taller already (Dirvish
fits none whose line is no taller than the text) is left so."
  (let ((window-resize-pixelwise t)     ; else rounded to whole lines of text
        (window-min-height 0)
        (window-safe-min-height 0)
        (missing (- (+ height +my/neomacs-dirvish-room) (window-pixel-height window))))
    (when (> missing 0)
      (with-current-buffer (window-buffer window)
        ;; Dirvish fixes their height, against other windows' changes.
        (let* ((window-size-fixed nil)
               (delta (window-resizable window missing nil 'ignore t)))
          (when (> delta 0)
            (window-resize window delta nil 'ignore t)))))))

(defadvice! +my/neomacs-dirvish-lines-a (dv)
  "Dirvish's path and status lines drawn (see DIRVISH'S TWO LINES)."
  :after #'dirvish--build-layout
  (when (and (display-graphic-p) (dv-curr-layout dv))
    (dolist (line '(header footer))
      (when-let* ((window (get-buffer-window (dirvish--special-buffer line dv))))
        (+my/neomacs-dirvish-fit window (dirvish--mode-line-height t (eq line 'header)))))))

;; THE TABS' HOVER
;; With `tab-line-highlight' as their `mouse-face', neomacs lost a tab's
;; highlight and its help from letter to letter (doom-dwft); over the current
;; tab, whose own colours themes give that face, only the icon and the ✕ had
;; one: it makes no hover area of text whose `mouse-face' looks as its face.
;; With a face in explicit colours, each tab its own, both stay. Found by
;; trying: why the named face doesn't hold isn't known. Neither no help nor
;; help in a tooltip changed it.
;; The background is a little of the current tab's text over its own: lighter
;; in a dark theme, darker in a light one.
(defun +my/neomacs-tab-hover ()
  "A new face for a tab under the mouse, unlike the tabs' own, in the theme's
colours."
  (let ((bg (face-background 'tab-line-tab-current nil t))
        (fg (face-foreground 'tab-line-tab-current nil t)))
    (if (and (fboundp 'doom-blend) bg fg (color-defined-p bg) (color-defined-p fg))
        (list (list :background (doom-blend fg bg 0.1)) 'tab-line-highlight)
      (list 'tab-line-highlight))))

(defadvice! +my/neomacs-tabs-hover-a (tab)
  "TAB with a hover face of its own (see THE TABS' HOVER)."
  :filter-return #'+my/tabs-format
  (propertize tab 'mouse-face (+my/neomacs-tab-hover)))

;; THE TABS' CLOSE BUTTON
;; Emacs's ✕ is an image with a margin. Neomacs leaves the tab's background
;; out of that margin, and the tab bar's own showed there: a box around the ✕
;; of a tab in another colour. Here it's a text ×, about as wide as the image
;; with its margin, its click, help and highlight Emacs's. On a text terminal
;; Emacs's is text already, and stays.
(after! tab-line
  (when (eq (car-safe (get-text-property 0 'display tab-line-close-button)) 'image)
    (let ((cross (apply #'propertize "×" (text-properties-at 0 tab-line-close-button)))
          (room (apply #'propertize " " (text-properties-at 0 tab-line-close-button))))
      (remove-text-properties 0 1 '(display nil) cross)
      (put-text-property 0 1 'display '(space :width 0.6) room)
      (setq tab-line-close-button (concat room cross room)))))

;; THE LIGATURES
;; Doom's ligatures module turns them on only in a build that names NS or
;; HarfBuzz. Neomacs names neither, yet draws them: done here as the module
;; does, unless the module did it (a neomacs that passes its check), or there's
;; no module or no ligature package.
(defvar +ligatures-alist)
(declare-function ligature-set-ligatures "ligature")

(when (and (bound-and-true-p +ligatures-alist)
           (fboundp 'global-ligature-mode)
           (not (bound-and-true-p global-ligature-mode))
           (not (memq 'global-ligature-mode (bound-and-true-p doom-init-ui-hook))))
  (after! ligature
    (pcase-dolist (`(,modes . ,ligatures) +ligatures-alist)
      (ligature-set-ligatures modes ligatures)))
  (add-hook 'doom-init-ui-hook #'global-ligature-mode 'append))

;; THE HEX VIEW
;; `hexl-mode' runs the program hexl, which Emacs ships beside itself; neomacs
;; 0.0.24 ships none, and the view failed. The usual Emacs's is run instead;
;; neomacs's own once it has one. With neither, hexl-mode's error says what's
;; missing.
(defvar hexl-program)

(defvar +my/neomacs-emacs-apps '("/Applications/Emacs.app" "~/Applications/Emacs.app")
  "Where the usual Emacs is on macOS, when no `emacs' on the path is it.")

(defun +my/neomacs-hexl ()
  "The usual Emacs's hexl, or nil: beside the `emacs' on the path (in its
app's libexec on macOS, in libexec/emacs/VERSION/SYSTEM on Linux), or in
`+my/neomacs-emacs-apps'."
  (let ((emacs (executable-find "emacs")))
    (seq-find #'file-executable-p
              (append
               (when emacs
                 (let ((libexec (expand-file-name "../libexec/" (file-name-directory (file-truename emacs)))))
                   (cons (expand-file-name "hexl" libexec)
                         (file-expand-wildcards (expand-file-name "emacs/*/*/hexl" libexec)))))
               (mapcar (lambda (app) (expand-file-name "Contents/MacOS/libexec/hexl" app))
                       +my/neomacs-emacs-apps)))))

(after! hexl
  (unless (file-executable-p (expand-file-name hexl-program exec-directory))
    (when-let* ((hexl (+my/neomacs-hexl)))
      (setq hexl-program hexl))))
