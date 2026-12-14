;;; $DOOMDIR/config/editor/fontify.el -*- lexical-binding: t; -*-
;; Highlighting after a file's first display.
;; Loaded from config/editor.el.

;; HIGHLIGHTING AFTER THE FIRST DISPLAY
;; A file just opened shows right away, plain, and gets its colours a moment
;; later. Highlighting the screen (in Markdown: a tree-sitter parser per
;; paragraph, see tree-sitter.el) used to come first, everything that opening a
;; file does measured the screen (restoring the saved place and centring it, the
;; stripe...) and so highlighted it, while the previous file stayed on screen.
;; Like jit-lock's own deferral (`jit-lock-defer-time'), but only until a file
;; just opened is first displayed: scrolling isn't deferred, so no plain text
;; flashes by. Not when a file shown already is reverted (changed on disk).
(defvar-local +my/defer-fontification nil
  "Non-nil while highlighting waits for this buffer's first display.")

(defadvice! +my/jit-lock-defer-first-a (fn start)
  :around #'jit-lock-function
  (if (not +my/defer-fontification)
      (funcall fn start)
    ;; As jit-lock's deferral does: redisplay takes it as done, for now.
    (with-silent-modifications
      (put-text-property start
                         (next-single-property-change
                          start 'fontified nil
                          (min (point-max) (+ start jit-lock-chunk-size)))
                         'fontified 'defer))))

(defun +my/defer-fontification-h ()
  (when (and (bound-and-true-p jit-lock-mode)
             (not (get-buffer-window (current-buffer) t)))
    (setq +my/defer-fontification t)
    (add-hook 'pre-redisplay-functions #'+my/defer-fontification-shown-h nil t)))

(defun +my/defer-fontification-shown-h (_window)
  "A window is drawing the buffer, plain: highlight it right after."
  (remove-hook 'pre-redisplay-functions #'+my/defer-fontification-shown-h t)
  (let ((buffer (current-buffer)))
    ;; Not an idle timer: opening a file can wait for input on the way
    ;; (Emacs is "idle" then), before anything was displayed.
    (run-at-time 0 nil (lambda ()
                         (when (buffer-live-p buffer)
                           (with-current-buffer buffer
                             (setq +my/defer-fontification nil)
                             (jit-lock-refontify)))))))

;; Before saveplace (and Doom's centring after it) measures the screen.
(add-hook 'find-file-hook #'+my/defer-fontification-h -90)

;; COLOURED AHEAD OF A SCROLL
;; Text gets its colours as it first shows (jit-lock), ~30 lines at a time: a
;; scroll into a part of a file not shown yet coloured each new piece in the
;; frame that showed it, frames of 14-21 ms instead of ~7 (60 Hz's budget:
;; 16.7), the scroll stuttering where it hadn't been before. Once Emacs is
;; idle (`+my/fontify-ahead-idle'), the files shown in windows are coloured
;; whole, a piece at a time from the end of the window, stopping at the first
;; key and going on at the next pause: a scroll draws text coloured already.
;; Files of code, text and configuration up to `+my/fontify-ahead-max-size';
;; not those opened light (`so-long'), nor one whose first colours wait for
;; its display (see above).
;;
;; Whole until the file is edited. An edit uncolours it from there to its end
;; (half a second later, for the colours that depend on the text before:
;; jit-lock's contextual pass), and colouring all that again at each pause in
;; typing was a burst of work and garbage each time, up to a whole big file.
;; Once edited (an agent's edit reverted in too), only the text from the end
;; of each window showing it to `+my/fontify-ahead-screens' screens past it,
;; then as many before its start, is coloured again.
(defun +my/fontify-ahead-p (buffer)
  "Non-nil if BUFFER is to be coloured ahead of a scroll (see above)."
  (with-current-buffer buffer
    (and buffer-file-name
         (bound-and-true-p jit-lock-mode)
         (not +my/defer-fontification)
         (<= (buffer-size) +my/fontify-ahead-max-size)
         (derived-mode-p 'prog-mode 'text-mode 'conf-mode)
         (not (derived-mode-p 'so-long-mode))
         (not (bound-and-true-p so-long-minor-mode)))))

(defvar-local +my/fontify-ahead--tick nil
  "The buffer's `buffer-chars-modified-tick' as it was first coloured ahead.")

(defun +my/fontify-ahead-whole-p ()
  "Non-nil if the current buffer is to be coloured whole: its text not edited
since it was first coloured ahead (see above)."
  (let ((tick (buffer-chars-modified-tick)))
    (eql tick (or +my/fontify-ahead--tick
                  (setq +my/fontify-ahead--tick tick)))))

(defun +my/fontify-ahead-region (start end)
  "Colour the current buffer's text from START to END not coloured yet, a
jit-lock chunk at a time, until input arrives. Non-nil if it's all coloured."
  (let ((pos (text-property-any start end 'fontified nil))
        (last nil))
    ;; A piece left uncoloured (it can't be): stop there, not again and again.
    (while (and pos (not (eql pos last)) (not (input-pending-p)))
      (setq last pos)
      (jit-lock-fontify-now pos (min end (+ pos jit-lock-chunk-size)))
      (setq pos (text-property-any pos end 'fontified nil)))
    (not pos)))

(defun +my/fontify-ahead-buffer (from)
  "Colour the current buffer's text not coloured yet, from FROM to its end
then from its start, until input arrives. Non-nil if it's all coloured."
  (save-restriction
    (widen)
    (let ((from (min from (point-max))))
      (and (+my/fontify-ahead-region from (point-max))
           (+my/fontify-ahead-region (point-min) from)))))

(defun +my/fontify-ahead-window (window)
  "Colour the current buffer's text not coloured yet from the end of WINDOW
\(showing it) to `+my/fontify-ahead-screens' screens past it, then as many
before its start, until input arrives. Non-nil if it's all coloured."
  (save-excursion
    (let* ((lines (* +my/fontify-ahead-screens (window-body-height window)))
           (end (progn (goto-char (window-end window)) (point)))
           (after (progn (forward-line lines) (point)))
           (start (progn (goto-char (window-start window)) (point)))
           (before (progn (forward-line (- lines)) (point))))
      (and (+my/fontify-ahead-region end after)
           (+my/fontify-ahead-region before start)))))

(defun +my/fontify-ahead ()
  "Colour the files shown in windows ahead of a scroll (see above)."
  (let ((whole nil))
    (dolist (window (window-list-1 nil 'nomini 'visible))
      (let ((buffer (window-buffer window)))
        (unless (or (memq buffer whole) (input-pending-p)
                    (not (+my/fontify-ahead-p buffer)))
          (with-current-buffer buffer
            (with-demoted-errors "Colouring ahead: %S"
              (if (not (+my/fontify-ahead-whole-p))
                  (+my/fontify-ahead-window window)
                (push buffer whole)
                (+my/fontify-ahead-buffer (window-end window))))))))))

(defvar +my/fontify-ahead--timer nil)

(when (timerp +my/fontify-ahead--timer)
  (cancel-timer +my/fontify-ahead--timer))
(setq +my/fontify-ahead--timer
      (run-with-idle-timer +my/fontify-ahead-idle t #'+my/fontify-ahead))
