;;; $DOOMDIR/config/editor/glide.el -*- lexical-binding: t; -*-
;; Smooth mouse-wheel scrolling (ultra-scroll's, a wheel's notches gliding),
;; and the keyboard's (good-scroll). Not in neomacs (neomacs.el).
;; Loaded from config/editor.el.

;; A GLIDE
(defvar +my/smooth--window nil "The window gliding.")

(defvar +my/smooth--remaining 0 "Pixels left to scroll (negative: down).")

(defvar +my/smooth--last 0 "When the last frame was (`float-time').")

(defvar +my/smooth--timer nil)

(defun +my/smooth--stop ()
  (when (timerp +my/smooth--timer)
    (cancel-timer +my/smooth--timer))
  (setq +my/smooth--timer nil
        +my/smooth--remaining 0))

(defun +my/smooth--frame ()
  "Scroll the share of what's left that's due since the last frame."
  (let ((window +my/smooth--window))
    (if (or (not (window-live-p window))
            (zerop +my/smooth--remaining))
        (+my/smooth--stop)
      (let* ((now (float-time))
             (share (- 1 (exp (/ (- +my/smooth--last now)
                                 +my/smooth-scroll-time-constant))))
             (step (round (* +my/smooth--remaining share))))
        (setq +my/smooth--last now)
        ;; The last few pixels in one go (no crawl at the end), and at least
        ;; one each frame.
        (when (< (abs (- +my/smooth--remaining step)) 4)
          (setq step +my/smooth--remaining))
        (when (zerop step)
          (setq step (if (> +my/smooth--remaining 0) 1 -1)))
        (setq +my/smooth--remaining (- +my/smooth--remaining step))
        (condition-case nil
            (ultra-scroll--scroll step window)
          (error (+my/smooth--stop)))))))

(defun +my/smooth--glide (window delta)
  "Add DELTA pixels to WINDOW's glide, or start one."
  ;; Another window, or the other way: drop the rest of the glide.
  (when (or (not (eq window +my/smooth--window))
            (< (* delta +my/smooth--remaining) 0))
    (+my/smooth--stop))
  (ultra-scroll--prepare-to-scroll window)
  (setq +my/smooth--window window
        +my/smooth--remaining (+ +my/smooth--remaining delta))
  (unless +my/smooth--timer
    ;; From rest: the first frame right away, as if one had just passed.
    (setq +my/smooth--last (- (float-time) +my/smooth-scroll-frame))
    (+my/smooth--frame)
    (setq +my/smooth--timer
          (run-at-time +my/smooth-scroll-frame +my/smooth-scroll-frame
                       #'+my/smooth--frame))))

;; A STREAM OF BIG STEPS
;; A trackpad's flick (its momentum) or a wheel spun very fast sends big steps
;; at the display's rate. Each glided over ~150 ms on top of the last: the
;; window trailed the hand, ~50 ms, up to ~230 ms (30 px at 60 Hz, measured).
;; Steps closer than `+my/smooth-scroll-stream' scroll as they come, as a
;; trackpad's small steps always did, with what the glide still had: nothing
;; trails. A wheel's notches, farther apart, still glide.
(defvar +my/smooth--wheel-last nil "When the last wheel step came (`float-time').")

(defun +my/smooth--stream-p ()
  "Non-nil if this wheel step comes within `+my/smooth-scroll-stream' of the
last (see above); its time noted."
  (let* ((now (float-time))
         (since (and +my/smooth--wheel-last (- now +my/smooth--wheel-last))))
    (setq +my/smooth--wheel-last now)
    (and since (< since +my/smooth-scroll-stream))))

(defun +my/smooth--direct (window delta)
  "Scroll WINDOW by DELTA pixels now, with what its glide had left the same
way, its glide stopped (see above). Less than the window's height at once,
as ultra-scroll needs."
  (let* ((delta (if (and (eq window +my/smooth--window)
                         (>= (* delta +my/smooth--remaining) 0))
                    (+ delta +my/smooth--remaining)
                  delta))
         (most (max 1 (- (window-body-height window t)
                         (window-default-line-height window)))))
    (+my/smooth--stop)
    (ultra-scroll--prepare-to-scroll window)
    (ultra-scroll--scroll (max (- most) (min most delta)) window)))

;; NOTHING HEAVY MID-GLIDE
;; A glide runs from a timer, so meanwhile Emacs counts as idle: gcmh's garbage
;; collection when idle (~80 ms with this heap) or treemacs' refresh after a
;; git change (~130 ms) could start in the middle of one and freeze it for a
;; few frames. They wait until the glide ends.
(defun +my/smooth--after-glide-a (fn &rest args)
  "Run FN now, or once the glide in progress ends."
  (if (timerp +my/smooth--timer)
      (run-at-time 0.1 nil (lambda () (apply #'+my/smooth--after-glide-a fn args)))
    (apply fn args)))

(advice-add 'gcmh-idle-garbage-collect :around #'+my/smooth--after-glide-a)
(advice-add '+my/treemacs-refresh-all :around #'+my/smooth--after-glide-a)

;; GOOD-SCROLL, ONLY WHEN SCROLLING
;; good-scroll (Doom's +interpolate: it animates keyboard scrolling, C-d, C-v...)
;; runs a timer every 20 ms forever, even with nothing to scroll. Each tick made
;; Emacs redraw, ~50 times a second, and on macOS that took time from
;; everything else (opening a file too); Doom's own docs warn about it. Its
;; timer now runs only while a scroll is animating.
(defun +my/good-scroll-stop-timer ()
  (when (timerp (bound-and-true-p good-scroll--timer))
    (cancel-timer good-scroll--timer))
  (setq good-scroll--timer nil))

(after! good-scroll
  (add-hook 'good-scroll-mode-hook
            (defun +my/good-scroll-idle-h ()
              (when good-scroll-mode (+my/good-scroll-stop-timer))))
  (when good-scroll-mode (+my/good-scroll-stop-timer))

  (defadvice! +my/good-scroll-start-timer-a (&rest _)
    :after #'good-scroll-move
    (when (and good-scroll-mode (not (timerp good-scroll--timer)))
      (setq good-scroll--timer
            (run-at-time 0 good-scroll-render-rate #'good-scroll--render))))

  (defadvice! +my/good-scroll-stop-when-done-a (&rest _)
    :after #'good-scroll--render
    (when (zerop good-scroll-destination)
      (+my/good-scroll-stop-timer))))

;; GOOD-SCROLL AND THE MINIBUFFER
;; good-scroll keeps the window it scrolled last, with its start and vscroll,
;; and puts that vscroll back whenever the window's start comes back to it
;; (`good-scroll--restore-vscroll', on `window-scroll-functions'). Once a scroll
;; ran in the minibuffer (Doom sends every `scroll-up' and `scroll-down'
;; through good-scroll), the minibuffer window was that window: a prompt
;; opening after a message of several lines got the vscroll back, its input
;; line hidden above the window until a key was pressed (SPC SPC, SPC .). The
;; minibuffer scrolls plainly now, and good-scroll puts no vscroll back on it.
(defvar good-scroll-mode)

(defun +my/smooth-minibuffer-plain-scroll-a (fn &rest args)
  "`scroll-up' or `scroll-down' (FN with ARGS) in a minibuffer window
without good-scroll (see GOOD-SCROLL AND THE MINIBUFFER)."
  (if (window-minibuffer-p)
      (let ((good-scroll-mode nil))
        (apply fn args))
    (apply fn args)))

(after! good-scroll
  ;; Outermost: around Doom's own advice, which hands them to good-scroll.
  (advice-add 'scroll-up :around #'+my/smooth-minibuffer-plain-scroll-a '((depth . -90)))
  (advice-add 'scroll-down :around #'+my/smooth-minibuffer-plain-scroll-a '((depth . -90)))

  (defadvice! +my/good-scroll-not-in-minibuffer-a (&rest _)
    "No vscroll put back on a minibuffer window (see GOOD-SCROLL AND THE
MINIBUFFER)."
    :before-until #'good-scroll--restore-vscroll
    (window-minibuffer-p)))

;; THE WHEEL
(after! ultra-scroll
  (defadvice! +my/smooth-scroll-glide-a (fn event &optional arg)
    "Spread big wheel steps (mouse wheels) over a few frames, unless they come
as a stream (see A STREAM OF BIG STEPS); see THE MINIBUFFER in
smooth.el."
    :around #'ultra-scroll
    (let ((delta (and (consp (nth 4 event)) (round (cdr (nth 4 event))))))
      (cond
       ((+my/smooth--minibuffer-wheel event))
       ((not (and delta (> (abs delta) +my/smooth-scroll-min-step)))
        (+my/smooth--stream-p)          ; its time noted: a stream starts small
        (funcall fn event arg))
       ((+my/smooth--stream-p)
        (+my/smooth--direct (mwheel-event-window event) delta))
       (t
        (+my/smooth--glide (mwheel-event-window event) delta))))))
