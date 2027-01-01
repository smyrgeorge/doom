;;; $DOOMDIR/config/stripe/neomacs.el -*- lexical-binding: t; -*-
;; The stripe in neomacs: painted without an image, at each step of a scroll,
;; the arrow of a cut line beside it. Loaded from config/stripe.el, in neomacs
;; only (docs/neomacs.md), before its settings and its other parts.

;; AT EACH STEP
;; The wait between a strip's images while a scroll goes on (config/stripe.el)
;; saves making one at each step. Here there's no image, and painting the rows
;; at each step takes no longer, while with the wait the band lagged behind
;; the text: a step in three painted. Defined before config/stripe.el's own
;; default, so this one holds, and a value you set over both.
(defvar +my/stripe-scroll-interval 0)

;; NO IMAGE
;; Neomacs decodes an image in the background and draws nothing in its place
;; until that's done. The strip's is a new one each time the band moves, so
;; each move showed the strip empty for a frame: it flashed (seen in what
;; neomacs put on the screen: one empty frame per image, `redraw-frame' or not,
;; the image's size asked first or not). So the strip is text there: a row for
;; each run of pixels of one colour, as tall as the run, in that colour. Nothing to
;; decode, no image to flush, and no frame to draw anew.
(defun +my/stripe--rows (pixels width palette)
  "The strip's text: a row WIDTH pixels wide for each run of the same
character in PIXELS, in its colour (`+my/stripe--image' has the same arguments)."
  (let ((end (length pixels))
        (y 0)
        rows)
    (while (< y end)
      (let* ((char (aref pixels y))
             (next (or (cl-position char pixels :start y :test-not #'eq) end))
             (colour (alist-get char palette)))
        (push (propertize " "
                          'display `(space :width (,width) :height (,(- next y)) :ascent 100)
                          'face (unless (equal colour "None") (list :background colour)))
              rows)
        (when (< next end)
          ;; `line-height' t: a row no taller than its run, in the frame's own
          ;; font. No smaller one: neomacs makes every window's line numbers
          ;; wide enough for the lines it could hold in the smallest font
          ;; opened so far, so one a pixel tall widened them by a digit.
          (push (propertize "\n" 'line-height t) rows))
        (setq y next)))
    (apply #'concat (nreverse rows))))

(defun +my/stripe--paint-rows (entry pixels width palette)
  "ENTRY's strip painted as rows of text (see NO IMAGE)."
  (let ((window (frame-root-window (nth 1 entry))))
    (+my/stripe--fill (nth 1 entry) (+my/stripe--rows pixels width palette))
    ;; From its first row: point went to the end with the text.
    (set-window-start window 1)
    (set-window-point window 1)))

;; config/stripe/gui.el, loaded after this, keeps it.
(defvar +my/stripe--paint-function #'+my/stripe--paint-rows)

;; THE TEXT'S HEIGHT
;; `set-window-vscroll', in each step of a scroll, makes neomacs forget how tall
;; the window's tab bar, header line and mode line are: each counts as a line
;; of text until the next redisplay has drawn them. The strip, painted right
;; before that, came out some pixels too tall, and was painted again right
;; after. So while they count so, the text's place last measured is used, if
;; the window hasn't moved, changed size, gained or lost one of these lines.
(defun +my/stripe--lines-measured-p (window)
  "Non-nil if neomacs knows how tall WINDOW's tab bar, header line and mode
line are (see THE TEXT'S HEIGHT)."
  (let ((line (frame-char-height (window-frame window))))
    (seq-some (lambda (height) (not (memql height (list 0 line))))
              (list (window-tab-line-height window)
                    (window-header-line-height window)
                    (window-mode-line-height window)))))

(defadvice! +my/stripe-text-area-a (fn window)
  "WINDOW's text area as last measured, while neomacs has forgotten it (see
THE TEXT'S HEIGHT)."
  :around #'+my/stripe--text-area
  (let ((key (list (window-pixel-edges window)
                   (zerop (window-tab-line-height window))
                   (zerop (window-header-line-height window))
                   (zerop (window-mode-line-height window))))
        (kept (window-parameter window '+my/stripe-text-area)))
    (if (and (equal (car kept) key)
             (not (+my/stripe--lines-measured-p window)))
        (cdr kept)
      (let ((area (funcall fn window)))
        (when (+my/stripe--lines-measured-p window)
          (set-window-parameter window '+my/stripe-text-area (cons key area)))
        area))))

;; THE ARROW OF A CUT LINE
;; Emacs centres it in the right fringe. Neomacs centres it over the fringe and
;; the right margin together, and the strip lies over the margin: all of the
;; arrow but a dot was under it. So here its bitmap is twice as wide (the fringe
;; and the margin, 8 px each), Emacs's own arrow in its left half, the right one
;; empty. In a window without a margin, neomacs cuts the bitmap to the fringe
;; from its left edge: the arrow is where it was.
(when (fboundp 'define-fringe-bitmap)
  (define-fringe-bitmap 'right-arrow
    [#x1800 #x0c00 #x0600 #x3f00 #x3f00 #x0600 #x0c00 #x1800] nil 16))
