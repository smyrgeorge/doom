;;; $DOOMDIR/config/stripe/neomacs.el -*- lexical-binding: t; -*-
;; The stripe in neomacs: painted without an image. Loaded from
;; config/stripe.el, in neomacs only (docs/neomacs.md).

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

(setq +my/stripe--paint-function #'+my/stripe--paint-rows)
