;;; $DOOMDIR/config/editor/smooth.el -*- lexical-binding: t; -*-
;; Scrolling, whatever does it (ultra-scroll's and the glide of glide.el;
;; neomacs's own, neomacs.el): its limit past the end, the line you're on kept
;; whole, whether a scroll goes on, the wheel over the minibuffer.
;; Loaded from config/editor.el.

;; SCROLL LIMIT
;; ultra-scroll lets a window scroll until its last line is at the top; past
;; that, each wheel notch went a bit further and bounced back. Like file windows
;; (config/stripe.el), all windows now stop with at most `+my/stripe-overscroll'
;; (a quarter of the window) empty below the last line, held before each frame.
;; Not in buffers that scroll within a line (images, PDFs) or manage their own
;; view (terminals).
(defun +my/smooth--limit-p (window)
  "Non-nil if WINDOW's scrolling past the end should be limited here."
  (with-current-buffer (window-buffer window)
    (not (or (bound-and-true-p +my/stripe-mode) ; the stripe does it
             (derived-mode-p 'image-mode 'pdf-view-mode 'doc-view-mode
                             'term-mode 'vterm-mode)
             (string-match-p "ghostel\\|xwidget" (symbol-name major-mode))))))

(defun +my/smooth--limit-h (window)
  (when (and (windowp window)
             (not (window-minibuffer-p window))
             (fboundp '+my/stripe--clamp-start))
    (let ((key (cons (window-start window) (window-vscroll window t))))
      ;; Only when it scrolled.
      (unless (equal key (window-parameter window '+my/smooth-limit))
        (when (+my/smooth--limit-p window)
          (with-current-buffer (window-buffer window)
            (+my/stripe--clamp-start window)))
        (set-window-parameter window '+my/smooth-limit
                              (cons (window-start window) (window-vscroll window t)))))))

(add-hook 'pre-redisplay-functions #'+my/smooth--limit-h)

;; THE LINE YOU'RE ON, WHOLE
;; Smooth scrolling (ultra-scroll, through pixel-scroll-precision-mode) turns
;; `make-cursor-line-fully-visible' off everywhere: otherwise redisplay undoes a
;; scroll that leaves the cursor's line cut by the window's edge (Emacs's
;; bug#65214), and slows down while scrolling (ultra-scroll's #32). But then a
;; cut line counts as shown: typing at a window's bottom (an agent's prompt
;; is always there) went on in the sliver of a row the window doesn't fit, and
;; Emacs scrolled only as far as that sliver, line after line. Now redisplay
;; shows the cursor's line whole again in the selected window after anything
;; but a scroll; a scroll (the wheel, the trackpad, a glide, C-d, C-e...)
;; still leaves it cut, and other windows aren't moved under it.
(defun +my/smooth--scroll-command-p (command)
  "Non-nil if COMMAND scrolls: the wheel, the trackpad, C-d, C-e..."
  (and command (symbolp command)
       (string-match-p "scroll" (symbol-name command))))

;; WHILE A SCROLL GOES ON
;; A wheel or trackpad scroll goes by pixels (ultra-scroll's, neomacs's), so
;; Emacs redraws the whole window at each of its frames, reusing none of its
;; rows. What's drawn beside the text (the stripe, the mode line) needn't be
;; made anew each time: config/stripe/gui.el and config/editor/modeline.el make
;; it a few times a second meanwhile, then once more, as it ends.
;; The built-in pixel scrolling keeps no timer that says a scroll goes on: its
;; last step's time does (config/editor/neomacs.el notes it).
(defvar +my/smooth--pixel-last nil
  "When the built-in pixel scrolling's last step came (`float-time').")

(defun +my/smooth-scrolling-p ()
  "Non-nil while a wheel or trackpad scroll goes on (see above): a glide,
ultra-scroll's scroll (until `ultra-scroll-idle-time' without one) or the
built-in pixel scrolling's (until `+my/smooth-scroll-idle' without one), with
nothing but a scroll since."
  (and (or (timerp (bound-and-true-p +my/smooth--timer))
           (timerp (bound-and-true-p ultra-scroll--timer))
           (and +my/smooth--pixel-last
                (< (- (float-time) +my/smooth--pixel-last) +my/smooth-scroll-idle)))
       (+my/smooth--scroll-command-p (or this-command last-command))))

(defun +my/smooth-cursor-line-whole-p (window)
  "Non-nil if redisplay should scroll WINDOW to show the cursor's line whole
\(`make-cursor-line-fully-visible'): the selected window, after anything but a
scroll (see above). Between commands (a timer, a process's output), the last
command decides."
  (and (eq window (selected-window))
       (not (+my/smooth--scroll-command-p (or this-command last-command)))))

(defun +my/smooth-cursor-line-whole-h (&rest _)
  "Once smooth scrolling has turned `make-cursor-line-fully-visible' off."
  (when (or (bound-and-true-p ultra-scroll-mode)
            (bound-and-true-p pixel-scroll-precision-mode))
    (setq-default make-cursor-line-fully-visible #'+my/smooth-cursor-line-whole-p)))

;; ultra-scroll turns it off after pixel-scroll-precision-mode's hook. Already
;; on: the config loaded again.
(add-hook 'pixel-scroll-precision-mode-hook #'+my/smooth-cursor-line-whole-h)
(add-hook 'ultra-scroll-mode-hook #'+my/smooth-cursor-line-whole-h)
(+my/smooth-cursor-line-whole-h)

;; THE MINIBUFFER
;; The echo area / minibuffer window always fits what it shows, so scrolling it
;; only made it jump and come back. The wheel leaves it alone; with a
;; completion list open (vertico), it moves through the candidates instead,
;; about one per line scrolled.
(defvar +my/smooth--minibuffer-pixels 0
  "Wheel pixels over the minibuffer not yet worth a candidate.")

(defun +my/smooth--minibuffer-wheel (event)
  "If wheel EVENT is over a minibuffer window, handle it there and return
non-nil (see above)."
  (let ((window (mwheel-event-window event)))
    (when (window-minibuffer-p window)
      (let* ((pixels (and (consp (nth 4 event)) (cdr (nth 4 event))))
             (delta (round (or pixels ; negative: down
                               (* (or (nth 3 event) 1) (frame-char-height)
                                  (if (memq (event-basic-type event) '(wheel-down mouse-5))
                                      -1 1))))))
        (when (and (eq window (active-minibuffer-window))
                   (memq (event-basic-type event) '(wheel-up wheel-down mouse-4 mouse-5))
                   (bound-and-true-p vertico-mode)
                   (buffer-local-value 'vertico--input (window-buffer window)))
          (setq +my/smooth--minibuffer-pixels (+ +my/smooth--minibuffer-pixels delta))
          (let ((lines (truncate +my/smooth--minibuffer-pixels (frame-char-height))))
            (unless (zerop lines)
              (setq +my/smooth--minibuffer-pixels
                    (- +my/smooth--minibuffer-pixels (* lines (frame-char-height))))
              (with-selected-window window
                (if (< lines 0)
                    (vertico-next (- lines))
                  (vertico-previous lines)))))))
      t)))

;; In an open minibuffer the wheel runs `mwheel-scroll' (elsewhere ultra-scroll:
;; glide.el; in neomacs `pixel-scroll-precision': neomacs.el).
(defadvice! +my/smooth-minibuffer-wheel-a (fn event &optional arg)
  :around #'mwheel-scroll
  (unless (+my/smooth--minibuffer-wheel event)
    (funcall fn event arg)))
