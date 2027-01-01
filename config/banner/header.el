;;; $DOOMDIR/config/banner/header.el -*- lexical-binding: t; -*-
;; Room for the notices in the header line. Loaded from config/banner.el.

;;; Room in the header line

(defun +my/banner--row-height (&optional window)
  "The height of a notice's row in WINDOW: a line of the header line's font."
  (or (ignore-errors (window-font-height window 'header-line))
      (frame-char-height (window-frame window))))

(defun +my/banner--columns (window)
  "The columns of WINDOW's notices' frame: as wide as its text area (no
divider, no scroll bar), in its frame's font."
  (/ (- (window-pixel-width window)
        (window-right-divider-width window)
        (window-scroll-bar-width window))
     (frame-char-width (window-frame window))))

(defun +my/banner--descent (&optional window)
  "The descent of the header line's font in WINDOW."
  (or (ignore-errors
        (aref (font-info (face-font 'header-line (window-frame window) ?a)
                         (window-frame window))
              9))
      0))

(defun +my/banner--spacer (rows alone)
  "An invisible space, a pixel wide and tall enough for ROWS notice rows above
the header line's text (none if ALONE): it makes the header line that much
taller, its text in the bottom row."
  ;; A space and not an image: an image's rows sit on the baseline, and Emacs
  ;; added the font's descent under them where neomacs didn't, the notices over
  ;; the first line there (doom-zdzx). A space has its own, the same in both.
  (let* ((row (+my/banner--row-height))
         (height (* (if alone rows (1+ rows)) row)))
    (propertize " " 'display
                `(space :width (1) :height (,height)
                        :ascent (,(max 1 (- height (+my/banner--descent))))))))

(defun +my/banner--header-line ()
  "Before the header line's own content: room for the notices, as many rows as
they take at the window's width (in a terminal, the first one, which takes the
whole row). Its window is the selected one while it's drawn."
  (when +my/banner--list
    (if (display-graphic-p)
        (+my/banner--spacer (+my/banner--rows +my/banner--list (+my/banner--columns (selected-window)))
                            (null +my/banner--saved-header))
      (+my/banner--row (car +my/banner--list) (current-buffer) t
                       (length (cdr +my/banner--list))
                       (window-body-width (selected-window))))))
