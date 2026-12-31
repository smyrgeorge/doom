;;; $DOOMDIR/config/git/magit.el -*- lexical-binding: t; -*-
;; Magit's additions: git-delta diffs, TODOs in the status buffer, the commit
;; graph drawn with lines, the status buffer's commits with their author and
;; date. Loaded from config/git.el.

;; MAGIT
;; Render diffs with git-delta (brew install git-delta), without the delta
;; settings of ~/.gitconfig (--no-gitconfig): they're for the terminal (line
;; numbers, side by side), and delta applies line numbers even in
;; magit-delta's --color-only mode, writing them into the diff's text
;; ("  1 ⋮  1 │ a"), which staging or discarding a hunk (s, x) sends to git:
;; "corrupt patch". Only where delta is installed (brew install git-delta;
;; Linux: the git-delta package): without it magit-delta left every diff
;; empty.
(use-package! magit-delta
  :defer t
  :config
  (add-to-list 'magit-delta-delta-args "--no-gitconfig" t))

(defun +my/magit-delta-maybe-h ()
  "Diffs through delta, if it's installed (see above)."
  (when (executable-find "delta")
    (magit-delta-mode 1)))

(add-hook 'magit-mode-hook #'+my/magit-delta-maybe-h)

;; List TODO/FIXME/... comments of the repo in the magit status buffer (uses rg).
;; rg runs on a pty there, so it coloured its output whenever TERM allowed it
;; (terminal Emacs, or one started from a shell) and magit-todos found none in
;; it: never in colour.
(use-package! magit-todos
  :after magit
  :config
  (setq magit-todos-rg-extra-args '("--color=never"))
  (magit-todos-mode +1))

;; With --color, magit marks the graph's characters with the lane colours (or
;; `magit-log-graph'): only those are redrawn, never the commit messages.
(defun +my/magit--graph-face-p (face)
  (or (and (consp face) (keywordp (car face))) ; a lane's colour, (:foreground ..)
      (cl-some (lambda (f)
                 (or (eq f 'magit-log-graph)
                     (and (symbolp f) (string-prefix-p "ansi-color-" (symbol-name f)))
                     (and (consp f) (keywordp (car f)))))
               (ensure-list face))))

(defun +my/magit-pretty-graph-h ()
  "Draw the commit graph with box-drawing characters."
  (when (derived-mode-p 'magit-log-mode 'magit-status-mode)
    (with-silent-modifications
      (save-excursion
        (goto-char (point-min))
        (while (re-search-forward "[*|/\\\\-]" nil t)
          (let ((pos (match-beginning 0)))
            (when (+my/magit--graph-face-p (get-text-property pos 'font-lock-face))
              (put-text-property pos (1+ pos) 'display
                                 (alist-get (char-after pos) +my/magit-graph-glyphs)))))))))

(add-hook 'magit-refresh-buffer-hook #'+my/magit-pretty-graph-h)

;; The margin in a narrow pane (see config/git.el): magit sets a window's
;; margins when it shows the buffer and again whenever the window's size
;; changes (`window-configuration-change-hook'); after it, the right margin is
;; taken off if it leaves too few columns of text.
(defun +my/magit-margin-fit-a (&optional window)
  "After `magit-set-window-margins': WINDOW's right margin hidden if it leaves
fewer than `+my/magit-margin-min-text' columns of text."
  (when-let* ((window (or window (get-buffer-window)))
              ((window-live-p window))
              ((cdr (window-margins window)))
              ((< (window-body-width window) +my/magit-margin-min-text)))
    (set-window-margins window (car (window-margins window)) nil)))

(advice-add 'magit-set-window-margins :after #'+my/magit-margin-fit-a)

;; The status buffer's commits, each with its author and date at the right end
;; of its line (see config/git.el), not in a margin. Magit makes the margin's
;; text of every commit line there even while the margin is off: that text is
;; what's drawn, so its look is `magit-status-margin's. Drawn with overlays,
;; one set per window (each has its width): the buffer's text stays the same.
(defvar-local +my/magit--commit-margins nil
  "The status buffer's commit lines: ((OVERLAY . TEXT)...), magit's margin
overlay of each and the text it has for the margin.")

(defvar-local +my/magit--commit-info-overlays nil
  "The overlays that draw the commit lines' author and date.")

(defvar-local +my/magit--commit-info-drawn nil
  "What the author and date were last drawn for: ((WINDOW COLUMNS CHAR)...).")

(defun +my/magit--margin-text (overlay)
  "The text OVERLAY shows in the right margin, nil if none (or blank)."
  (let* ((string (overlay-get overlay 'before-string))
         (display (and (stringp string) (> (length string) 0)
                       (get-text-property 0 'display string)))
         (text (and (equal (car-safe display) '(margin right-margin)) (cadr display))))
    (and (stringp text) (not (string-blank-p text)) text)))

(defun +my/magit--commit-info-draw (window columns char)
  "Draw the commits' author and date in WINDOW, COLUMNS wide, a column being
CHAR pixels; none where they'd leave fewer than `+my/magit-margin-min-text'
columns of text."
  (pcase-dolist (`(,margin . ,text) +my/magit--commit-margins)
    (when-let* ((pos (overlay-start margin))
                (room (- columns (string-width text)))
                ((>= room +my/magit-margin-min-text)))
      (let* ((start (save-excursion (goto-char pos) (line-beginning-position)))
             (end (overlay-end margin))
             (line (buffer-substring-no-properties start end))
             (text (string-trim-right text)) ; the margin's gap after the date
             (long (> (string-width line) (1- room)))
             ;; A line too long for the room left is cut, as at a margin.
             (from (if long
                       (+ start (length (truncate-string-to-width line (- room 2))))
                     start))
             (overlay (make-overlay from end)))
        (overlay-put overlay 'evaporate t)
        (overlay-put overlay 'window window)
        (when long (overlay-put overlay 'display "…"))
        (overlay-put overlay 'after-string
                     (concat (propertize " " 'cursor t 'display
                                         `(space :align-to
                                           (- right (,(* char (1+ (string-width text)))))))
                             text))
        (push overlay +my/magit--commit-info-overlays)))))

(defun +my/magit-commit-info-fit-h (&rest _)
  "Fit the status buffer's authors and dates to its windows; none while its
margin (L L) shows them."
  (when (derived-mode-p 'magit-status-mode)
    (let ((windows (unless (magit--right-margin-active)
                     (mapcar (lambda (window)
                               (let ((char (window-font-width window)))
                                 (list window (/ (window-body-width window t) char) char)))
                             (get-buffer-window-list nil nil t)))))
      (unless (equal windows +my/magit--commit-info-drawn)
        (mapc #'delete-overlay +my/magit--commit-info-overlays)
        (setq +my/magit--commit-info-overlays nil
              +my/magit--commit-info-drawn windows)
        (pcase-dolist (`(,window ,columns ,char) windows)
          (+my/magit--commit-info-draw window columns char))))))

(defun +my/magit-commit-info-h ()
  "Draw the author and date of the status buffer's commits, just read."
  (when (derived-mode-p 'magit-status-mode)
    (setq +my/magit--commit-margins
          (cl-loop for overlay in (overlays-in (point-min) (point-max))
                   for text = (+my/magit--margin-text overlay)
                   for section = (and text (magit-section-at (overlay-start overlay)))
                   when (and section (magit-section-match 'commit section))
                   collect (cons overlay text))
          +my/magit--commit-info-drawn nil)
    (+my/magit-commit-info-fit-h)
    (add-hook 'window-configuration-change-hook #'+my/magit-commit-info-fit-h nil t)
    (add-hook 'text-scale-mode-hook #'+my/magit-commit-info-fit-h nil t)))

(add-hook 'magit-refresh-buffer-hook #'+my/magit-commit-info-h)
(advice-add 'magit-set-buffer-margins :after #'+my/magit-commit-info-fit-h) ; L L

;; Magit in the window you're in (see MAGIT IN THE WINDOW YOU'RE IN in
;; config/git.el): its status, a log, a diff, a commit, a stash replace the
;; buffer shown (q brings it back); magit's process log and what a commit
;; message shows beside it (its diff), or a commit picked while rebasing, as
;; Doom has them (below). SPC g d's diff: its own pane (config/git/diff-pane.el
;; binds its own display).
(defun +my/magit-display-buffer-fn (buffer)
  "`magit-display-buffer-function': BUFFER in the selected window; magit's
process log, a buffer shown from a commit message or over the log a rebase
picks from, as Doom has them (`+magit-display-buffer-fn': below)."
  (if (or (eq (buffer-local-value 'major-mode buffer) 'magit-process-mode)
          (bound-and-true-p git-commit-mode)
          (derived-mode-p 'magit-log-select-mode))
      (if (fboundp '+magit-display-buffer-fn)
          (+magit-display-buffer-fn buffer)
        (display-buffer buffer '(display-buffer-below-selected)))
    (display-buffer buffer '(display-buffer-same-window))))

(after! magit
  (setq magit-display-buffer-function #'+my/magit-display-buffer-fn))
