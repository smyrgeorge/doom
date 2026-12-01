;;; $DOOMDIR/config/database/running.el -*- lexical-binding: t; -*-
;; What you see while a query runs (see WHILE IT RUNS in
;; config/database.el). Loaded from config/database.el.

;; ====== THE CLOCK ======

(defconst +my/database--spinner-glow [1.0 0.8 0.55 0.35 0.2 0.35 0.55 0.8]
  "The spinner's frames: how much of its colour shows over the background,
as Agent UI's glows (a ● whose colour fades in and out: braille's frames
came from a fallback font, wider than a column, cut at a mode line's end).")

(defvar +my/database--busy nil
  "The buffers something runs for: .sql buffers with a run going on,
sessions waiting for output. The clock ticks while there's one.")

(defvar +my/database--ticks 0
  "The clock's ticks so far: the spinner's frame.")

(defvar +my/database--clock nil
  "The timer ticking while something runs (`+my/database--busy').")

(defun +my/database-spinner ()
  "The spinner's frame now: a ●, `warning''s colour blended with the
background by the tick's glow (as it is, where they can't be read)."
  (let* ((glow (aref +my/database--spinner-glow (mod +my/database--ticks (length +my/database--spinner-glow))))
         (fg (face-foreground 'warning nil t))
         (bg (face-background 'default nil t))
         (rgb-fg (and (stringp fg) (color-name-to-rgb fg)))
         (rgb-bg (and (stringp bg) (color-name-to-rgb bg))))
    (propertize "●" 'face
                (if (and rgb-fg rgb-bg)
                    (list :foreground (apply #'color-rgb-to-hex
                                             (append (cl-mapcar (lambda (a b) (+ (* glow a) (* (- 1 glow) b)))
                                                                rgb-fg rgb-bg)
                                                     '(2))))
                  'warning))))

(defun +my/database-duration (seconds)
  "SECONDS as said: 12 s, 1 min 3 s, 1 h 2 min."
  (let ((seconds (floor seconds)))
    (cond ((< seconds 60) (format "%d s" seconds))
          ((< seconds 3600) (format "%d min %d s" (/ seconds 60) (% seconds 60)))
          (t (format "%d h %d min" (/ seconds 3600) (/ (% seconds 3600) 60))))))

(defun +my/database--busy-add (buffer)
  "BUFFER busy (see `+my/database--busy'): the clock ticking."
  (cl-pushnew buffer +my/database--busy)
  (unless (timerp +my/database--clock)
    (setq +my/database--clock (run-at-time 0.2 0.2 #'+my/database--tick))))

(defun +my/database--busy-p (buffer)
  "Non-nil if something runs for BUFFER: a .sql buffer's run, a session's
statement waiting for its output."
  (and (buffer-live-p buffer)
       (with-current-buffer buffer
         (or (process-live-p (bound-and-true-p +my/database--run))
             (bound-and-true-p +my/database--session-waiting)))))

(defun +my/database--tick ()
  "A tick: the busy buffers' mode lines (theirs, their grids') redrawn, a
.sql buffer's notice once its seconds change; the clock stopped once
nothing runs."
  (cl-incf +my/database--ticks)
  (setq +my/database--busy (seq-filter #'+my/database--busy-p +my/database--busy))
  (dolist (buffer +my/database--busy)
    (with-current-buffer buffer
      (force-mode-line-update)
      (when (derived-mode-p 'sql-mode)
        (when-let* ((grid (+my/database-results-buffer buffer)))
          (with-current-buffer grid (force-mode-line-update)))
        (let ((seconds (floor (- (float-time) (process-get +my/database--run 'started)))))
          (unless (eql seconds (process-get +my/database--run 'said))
            (process-put +my/database--run 'said seconds)
            (when (fboundp '+my/database-notice-update)
              (+my/database-notice-update)))))))
  (unless +my/database--busy
    (cancel-timer +my/database--clock)
    (setq +my/database--clock nil)))

;; ====== A RUN ======

(defface +my/database-running-statement
  '((t :inherit secondary-selection :extend t))
  "The statement of a .sql buffer running.")

(defvar +my/database-run-done-functions nil
  "Functions called once a .sql buffer's run is done (it ended, failed or
was cancelled), with its buffer and its result (a plist: :connection
:seconds :items :error :cancelled...): its notification
\(config/notify/database.el).")

(defun +my/database--running-start (process &optional begin end)
  "PROCESS, the current .sql buffer's run, started: its statement (BEGIN to
END, if given) highlighted, the clock ticking, the notice saying it, the
grid's rows dimmed."
  (when begin
    ;; Its last line's newline too: past a line's end, the background is
    ;; its newline's (the current line's highlight's, else).
    (let ((overlay (make-overlay begin (save-excursion
                                         (goto-char end)
                                         (if (and (eolp) (< end (point-max))) (1+ end) end))
                                 nil nil t)))
      (overlay-put overlay 'face '+my/database-running-statement)
      ;; Over the current line's highlight: the cursor is on the statement
      ;; just run, and a one-line one would show none. hl-line in a
      ;; window of its own (`global-hl-line-sticky-flag' window, this
      ;; config's) is redisplay's overlay, priority (nil . 100): 0.
      (overlay-put overlay 'priority 1)
      (process-put process 'overlay overlay)))
  (+my/database--busy-add (current-buffer))
  (when (fboundp '+my/database-notice-update)
    (+my/database-notice-update))
  (force-mode-line-update))

(defun +my/database--running-stop (process source result)
  "PROCESS, SOURCE's run, done with RESULT: its highlight gone, the notice
back, `+my/database-run-done-functions' called."
  (when-let* ((overlay (process-get process 'overlay)))
    (delete-overlay overlay))
  (when (buffer-live-p source)
    (with-current-buffer source
      (when (fboundp '+my/database-notice-update)
        (+my/database-notice-update))
      (force-mode-line-update))
    (run-hook-with-args '+my/database-run-done-functions source result)))

(defun +my/database-running-text (process)
  "What a run PROCESS going on says: spinner, seconds."
  (concat (+my/database-spinner) " "
          (propertize (concat "running " (+my/database-duration (- (float-time) (process-get process 'started))))
                      'face 'warning)))

;; ====== A SESSION ======

(defvar-local +my/database--session-waiting nil
  "In a session's buffer: when its last statement was sent (a float
time), until its output comes; nil when it isn't waiting.")

(defun +my/database--session-sent (input)
  "A session's INPUT sent (`comint-input-filter-functions'): waiting if it
ends a statement (its ; or a \\ command), until the output comes."
  (let ((text (string-trim input)))
    (when (or (string-suffix-p ";" text) (string-prefix-p "\\" text))
      (setq +my/database--session-waiting (float-time))
      (+my/database--busy-add (current-buffer)))))

(defun +my/database--session-output (_output)
  "A session's output came (`comint-output-filter-functions'): not waiting
any more."
  (when +my/database--session-waiting
    (setq +my/database--session-waiting nil)
    (force-mode-line-update)))

(defun +my/database-session-mode-line ()
  "A session's mode line: waiting for its output, said, with the seconds."
  (when +my/database--session-waiting
    (concat " " (+my/database-spinner) " "
            (propertize (format "waiting %s · C-c C-c cancels"
                                (+my/database-duration (- (float-time) +my/database--session-waiting)))
                        'face 'warning))))
