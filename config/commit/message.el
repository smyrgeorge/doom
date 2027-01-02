;;; $DOOMDIR/config/commit/message.el -*- lexical-binding: t; -*-
;; The message box under the tree: Commit, Commit and Push (config/commit.el,
;; THE MESSAGE). Loaded from config/commit.el, once Magit is: git-commit with
;; it.

(require 'cl-lib)
(require 'svg)
(require 'git-commit)

(defvar-local +my/commit--message-root nil
  "The repository's top folder this message box is for.")

(defvar-local +my/commit--running nil
  "The commit's git process while it runs.")

(defvar +my/commit--push-after nil
  "The repositories (their roots) whose commit running now is pushed once
it's done.")

;; ====== THE BUFFER ======

(define-minor-mode +my/commit-message-mode
  "The commit panel's message box (config/commit.el, THE MESSAGE)."
  :keymap +my/commit-message-mode-map)

(defun +my/commit-message-buffer (root)
  "ROOT's (a repository's top) message box: its buffer, made once and kept
\(a message written stays there, the panel closed and opened again)."
  (or (seq-find (lambda (b) (equal (buffer-local-value '+my/commit--message-root b) root))
                (buffer-list))
      (with-current-buffer (get-buffer-create
                            (format " *commit message: %s*" (file-name-nondirectory (directory-file-name root))))
        (funcall (or git-commit-major-mode #'text-mode))
        (setq default-directory root
              +my/commit--message-root root)
        (setq-local comment-start "#")
        ;; git-commit's: the summary's length marked, its history (M-p / M-n),
        ;; filling but the summary.
        (git-commit-setup-font-lock)
        (git-commit-prepare-message-ring)
        (git-commit-setup-auto-fill)
        (git-commit-mode 1)
        (+my/commit-message-mode 1)
        (setq-local mode-line-format (+my/commit--message-mode-line))
        ;; A box, not a file: no line numbers (an empty one drew their
        ;; column's background alone), no current line's highlight, no ~
        ;; on the lines past its end.
        (when (fboundp 'display-line-numbers-mode) (display-line-numbers-mode -1))
        (setq-local display-line-numbers nil)
        (when (fboundp 'hl-line-mode) (hl-line-mode -1))
        (setq-local global-hl-line-mode nil)
        (when (fboundp 'vi-tilde-fringe-mode) (vi-tilde-fringe-mode -1))
        (+my/commit--message-rule)
        (add-hook 'after-change-functions #'+my/commit--placeholder-h nil t)
        ;; Its bar's button: Commit once there's a message.
        (add-hook 'after-change-functions #'+my/commit--bar-redraw-h nil t)
        (+my/commit--placeholder-h)
        (current-buffer))))

;; Magit takes any buffer in git-commit-mode for a commit in progress: the box,
;; kept once the panel is closed, was shown in the main window by c in the
;; status, in place of Magit's menu.
(defadvice! +my/commit-message-not-magit-s-a (fn)
  "The message of a commit Magit has in progress, never a message box."
  :around #'magit-commit-message-buffer
  (let ((buffer (funcall fn)))
    (if (not (and buffer (buffer-local-value '+my/commit-message-mode buffer)))
        buffer
      (let* ((find-file-visit-truename t) ; as Magit's
             (root (magit-toplevel)))
        (seq-find (lambda (b)
                    (with-current-buffer b
                      (and git-commit-mode
                           (not +my/commit-message-mode)
                           (equal root (magit-toplevel)))))
                  (append (buffer-list (selected-frame)) (buffer-list)))))))

;; ====== ITS LOOK ======

(defvar-local +my/commit--placeholder nil
  "The overlay showing \"Commit message\" while the box is empty.")

(defun +my/commit--placeholder-h (&rest _)
  "\"Commit message\", dimmed, while the box is empty (the cursor before
it); gone once something's typed."
  (unless (overlayp +my/commit--placeholder)
    (setq +my/commit--placeholder (make-overlay (point-min) (point-min) nil t nil)))
  (move-overlay +my/commit--placeholder (point-min) (point-min))
  (overlay-put +my/commit--placeholder 'before-string
               (and (zerop (buffer-size))
                    (propertize "Commit message" 'face '+my/commit-placeholder 'cursor t))))

(defvar +my/commit--rule nil
  "(COLOUR . IMAGE): the thin line's image in COLOUR.")

(defun +my/commit--rule-string ()
  "The thin line over the box: an image 2 pixels high, wider than any window,
in the windows' border's colour (a header line of text would be a line of
text high, whatever its face's size); none where images can't show."
  (when (display-images-p)
    (let ((colour (or (face-foreground '+my/commit-message-rule nil t) "gray50")))
      (unless (equal (car +my/commit--rule) colour)
        (let ((svg (svg-create 4000 2)))
          (svg-rectangle svg 0 0 4000 2 :fill colour)
          (setq +my/commit--rule (cons colour (svg-image svg :ascent 100)))))
      (propertize " " 'display (cdr +my/commit--rule)))))

(defun +my/commit--message-rule ()
  "The box's header line: the thin line (see `+my/commit--rule-string')."
  (setq-local header-line-format '(:eval (+my/commit--rule-string))))



(defun +my/commit--message-text ()
  "The box's message, trimmed; nil when there's none (blank, or comments)."
  (git-commit-buffer-message))

;; ====== ITS WINDOW ======

(defun +my/commit--message-window (&optional frame)
  "FRAME's side window showing a message box, or nil: a main window showing
one isn't the panel's, never closed with it."
  (seq-find (lambda (window)
              (and (window-parameter window 'window-side)
                   (buffer-local-value '+my/commit-message-mode (window-buffer window))))
            (window-list frame 'nomini)))

(defun +my/commit--show-message (root)
  "ROOT's message box under the commit tree, in the sidebar's column."
  (let ((buffer (+my/commit-message-buffer root))
        (window (+my/commit--message-window)))
    (if window
        (unless (eq (window-buffer window) buffer)
          (set-window-dedicated-p window nil)
          (set-window-buffer window buffer)
          (set-window-dedicated-p window t))
      (when-let* ((tree (+my/commit--sidebar-window)))
        (setq window (display-buffer-in-side-window
                      buffer `((side . ,(or (window-parameter tree 'window-side) 'left))
                               (slot . 1)
                               (window-height . ,+my/commit-message-height)
                               (dedicated . t))))
        (when window
          (window-preserve-size window nil t))))
    window))

(defun +my/commit--hide-message ()
  "Close the message box's window (its buffer kept, the message in it)."
  (when-let* ((window (+my/commit--message-window)))
    (let ((ignore-window-parameters t))
      (delete-window window))))

(defun +my/commit-message-focus ()
  "Into the message box (shown if it isn't), insert state if it's empty."
  (interactive)
  (let* ((root (or +my/commit--root +my/commit--message-root
                   (user-error "Not in the commit panel")))
         (window (+my/commit--show-message root)))
    (unless window (user-error "Open the commit panel first (SPC o g)"))
    (select-window window)
    (when (and (null (+my/commit--message-text)) (fboundp 'evil-insert-state))
      (evil-insert-state))))

;; ====== ITS BAR ======

;; On its left what the commit takes (3 staged +42 −7), Committing… or
;; Pushing… with a spinner, the commit's hash a moment once done; on its
;; right the button: Commit, its ↑ half Commit and Push, or Push alone (↑2)
;; when the branch is ahead with nothing to commit. A half that can't be
;; used is dimmed, why said on hover. Images as tall as the bar, their
;; corners rounded; text in a terminal.

(defvar-local +my/commit--pushing nil
  "The push's git process while it runs.")

(defvar-local +my/commit--flash nil
  "(TEXTS . TIMER): what the bar's left says a moment once a commit or a
push ended, TEXTS the longest first; TIMER ends it `+my/commit-done-seconds'
after the bar first said it (nil until then, see `+my/commit--flash-start').")

(defvar +my/commit-message-bar-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mode-line mouse-1] #'+my/commit-message-bar-click)
    (define-key map [mode-line down-mouse-1] #'ignore)
    map)
  "Clicks on the message box's bar.")

(defun +my/commit--key (command)
  "COMMAND's key in the message box (C-c C-c), as bound now."
  (substitute-command-keys (format "\\<+my/commit-message-mode-map>\\[%s]" command)))

(defun +my/commit--busy-p ()
  "Non-nil while this box commits or pushes."
  (or +my/commit--running +my/commit--pushing))

(defun +my/commit--tree-repo (root)
  "ROOT's changes as its tree read them last, or nil (no tree)."
  (when-let* ((tree (seq-find (lambda (buffer)
                                (and (buffer-local-value '+my/commit-tree-mode buffer)
                                     (equal (buffer-local-value '+my/commit--root buffer) root)))
                              (buffer-list))))
    (buffer-local-value '+my/commit--repo tree)))

(defun +my/commit--why-not-commit (repo)
  "Why this box can't commit now, or nil if it can. REPO: its changes as
the tree read them (nil: not read, git says at the commit)."
  (cond (+my/commit--running "Committing…")
        (+my/commit--pushing "Pushing…")
        ((and repo (+my/commit-group-files repo 'conflicted)) "Resolve the conflicts first")
        ((and repo (null (+my/commit-group-files repo 'staged)))
         "Nothing staged: stage files with s or their checkboxes")
        ((null (+my/commit--message-text)) "Write a message first")))

(defun +my/commit--push-half (repo why-not)
  "The button's ↑ half, (ACTION LABEL HELP): ACTION commit-push (WHY-NOT
nil: the box can commit), push (the branch ahead of its upstream), or nil
\(it can't: HELP says why). No upstream: Commit and Push only, Magit asking
where (there may be no remote: knowing would take git, at each redraw)."
  (let ((branch (and repo (+my/commit-repo-branch repo)))
        (ahead (and repo (+my/commit-repo-ahead repo))))
    (cond ((null why-not)
           (list 'commit-push "↑" (format "mouse-1: Commit and Push (%s)"
                                          (+my/commit--key '+my/commit-commit-and-push))))
          ((+my/commit--busy-p) (list nil "↑" why-not))
          ((and branch ahead (> ahead 0))
           (list 'push (format "↑%d" ahead)
                 (format "mouse-1: Push %d commit%s to %s" ahead (if (= ahead 1) "" "s")
                         (+my/commit-repo-upstream repo))))
          ((and repo (null branch)) (list nil "↑" "No branch to push (a detached HEAD)"))
          ((and repo (null (+my/commit-repo-upstream repo)))
           (list nil "↑" "No upstream yet: Commit and Push asks where"))
          (t (list nil "↑" "Nothing to push")))))

;; THE LEFT

(defvar +my/commit--spinner-images (make-hash-table :test #'equal)
  "(STEP SIZE COLOURS) -> the spinner's image at STEP: made once each.")

(defun +my/commit--spinner ()
  "A ring turning by the clock (an image; | / - \\ in a terminal)."
  (let ((step (mod (floor (* (float-time) 8)) 8)))
    (if (display-images-p)
        (let* ((size (- (frame-char-height) 5))
               (ink (or (face-foreground '+my/commit-busy nil t) "#51afef"))
               (track (or (face-foreground 'shadow nil t) "gray50"))
               (key (list step size ink track)))
          (propertize "-" 'display
                      (or (gethash key +my/commit--spinner-images)
                          (puthash key
                                   (let* ((svg (svg-create size size))
                                          (c (/ size 2.0))
                                          (r (- c 1.5))
                                          (arc (* 2 float-pi r 0.3)))
                                     (svg-circle svg c c r :fill "none" :stroke track :stroke-width 1.5)
                                     (svg-circle svg c c r :fill "none" :stroke ink :stroke-width 2
                                                 :stroke-linecap "round"
                                                 :stroke-dasharray (format "%.2f %.2f" arc (* 4 r float-pi))
                                                 :transform (format "rotate(%d %.2f %.2f)" (* step 45) c c))
                                     (svg-image svg :ascent 'center))
                                   +my/commit--spinner-images))))
      (propertize (string (aref "|/-\\" (mod step 4))) 'face '+my/commit-busy))))

(defun +my/commit--bar-texts (repo)
  "What the bar's left can say, the longest first (the first that fits is
shown): committing or pushing; a moment once either ended, how; else, from
REPO (the tree's changes), the conflicts or what's staged."
  (cond
   ((+my/commit--busy-p)
    (list (concat (+my/commit--spinner) " "
                  (propertize (if +my/commit--running "Committing…" "Pushing…") 'face '+my/commit-busy))))
   (+my/commit--flash
    (+my/commit--flash-start)
    (car +my/commit--flash))
   ((null repo) nil)
   ((when-let* ((conflicts (length (+my/commit-group-files repo 'conflicted)))
                ((> conflicts 0)))
      (let ((text (format "%d conflict%s" conflicts (if (= conflicts 1) "" "s"))))
        (list (propertize text 'face '+my/commit-failed)))))
   (t
    (let ((staged (+my/commit-group-files repo 'staged)))
      (if (null staged)
          (list (propertize "Nothing staged" 'face '+my/commit-status))
        (let* ((label (format "%d staged" (length staged)))
               (totals (+my/commit-totals staged))
               (counts (+my/commit--counts (car totals) (cdr totals))))
          (delq nil (list (and (not (string-empty-p counts)) (concat label " " counts))
                          label
                          (number-to-string (length staged))))))))))

(defun +my/commit--flash (texts)
  "The bar's left says TEXTS (the longest first) a moment: for
`+my/commit-done-seconds' from when the bar says it (`+my/commit--flash-start')."
  (+my/commit--unflash)
  (setq +my/commit--flash (list texts))
  ;; A box no window shows (the panel closed meanwhile): the moment now, as
  ;; nobody's to see it; not kept for when the panel opens again.
  (unless (get-buffer-window nil t)
    (+my/commit--flash-start))
  (force-mode-line-update))

(defun +my/commit--flash-start ()
  "The moment starts, if it hadn't yet: called as the bar says its texts.
Not as the commit or the push ended: Emacs busy after it (the tree's git
on a loaded machine, the redraw Magit's refresh asks for, on a timer), the
timers due run one after the other before anything is drawn, the moment's
too: it would end unseen."
  (unless (cdr +my/commit--flash)
    (let ((buffer (current-buffer)))
      (setcdr +my/commit--flash
              (run-at-time +my/commit-done-seconds nil
                           (lambda ()
                             (when (buffer-live-p buffer)
                               (with-current-buffer buffer
                                 (setq +my/commit--flash nil)
                                 (force-mode-line-update)))))))))

(defun +my/commit--unflash ()
  "The bar's left back to what the commit takes."
  (when (timerp (cdr +my/commit--flash))
    (cancel-timer (cdr +my/commit--flash)))
  (setq +my/commit--flash nil))

;; THE BUTTON

(defvar +my/commit--button-images (make-hash-table :test #'equal)
  "(LABEL ON SHAPE HEIGHT FONT COLOURS) -> a half's image: made once each.")

(defun +my/commit--bar-height ()
  "The bar's height in pixels: doom-modeline's, else a line's."
  (if (and (bound-and-true-p doom-modeline-height) (fboundp 'doom-modeline--font-height))
      (max doom-modeline-height (doom-modeline--font-height))
    (frame-char-height)))

(defun +my/commit--half-image (label on shape)
  "A half of the button: LABEL, ON (it can be used) or dimmed; SHAPE left or
right (the two halves joined, filled), or whole (on its own, outlined)."
  (let* ((height (max 8 (- (+my/commit--bar-height) 4)))
         (info (font-info (face-font 'mode-line)))
         (size (aref info 2))
         (char (max 1 (aref info 10)))
         (family (face-attribute 'mode-line :family nil 'default))
         (colour (or (face-foreground (if on '+my/commit-button '+my/commit-button-off) nil t) "gray60"))
         (back (or (face-background 'mode-line nil t) "black"))
         (key (list label on shape height size family colour back)))
    (or (gethash key +my/commit--button-images)
        (puthash
         key
         (let* ((width (round (+ (* (string-width label) char) (* 2.5 char))))
                (svg (svg-create width height))
                (radius 4)
                (filled (not (eq shape 'whole))))
           (pcase shape
             ;; Wider than the image on the side the halves meet: its
             ;; corners there cut off, square.
             ('left (svg-rectangle svg 0 0 (+ width radius) height :rx radius :fill colour))
             ('right (svg-rectangle svg (- radius) 0 (+ width radius) height :rx radius :fill colour)
                     (svg-line svg 0.75 3 0.75 (- height 3) :stroke back :stroke-width 1.5))
             (_ (svg-rectangle svg 0.5 0.5 (1- width) (1- height) :rx radius
                               :fill "none" :stroke colour :stroke-width 1)))
           (svg-text svg label :x (/ width 2.0) :y (+ (/ height 2.0) (* size 0.36))
                     :text-anchor "middle" :font-family (if (stringp family) family "monospace")
                     :font-size size :font-weight "bold" :fill (if filled back colour))
           (svg-image svg :ascent 'center))
         +my/commit--button-images))))

(defun +my/commit--half (label action help shape)
  "A half of the bar's button: LABEL, doing ACTION on a click (nil: it can't
now, dimmed), HELP on hover; SHAPE: left or right (joined), or whole."
  (let ((text (concat " " label " ")))
    (if (display-images-p)
        (setq text (propertize text 'display (+my/commit--half-image label (and action t) shape)))
      (setq text (propertize text 'face (cond ((null action) '+my/commit-button-off)
                                              ((eq shape 'whole) '+my/commit-button)
                                              (t '(:inherit +my/commit-button :inverse-video t))))))
    (if action
        (propertize text 'local-map +my/commit-message-bar-map 'pointer 'hand
                    'mouse-face (unless (display-images-p) 'highlight)
                    '+my/commit-action action 'help-echo help)
      (propertize text 'help-echo help))))

(defun +my/commit--bar-button (repo)
  "The bar's button, from REPO (the tree's changes): Commit, then its ↑
half, joined while the box can commit; else apart."
  (let* ((why-not (+my/commit--why-not-commit repo))
         (push (+my/commit--push-half repo why-not))
         (graphic (display-images-p)))
    (concat (+my/commit--half "✓ Commit"
                              (unless why-not 'commit)
                              (or why-not (format "mouse-1: Commit (%s)" (+my/commit--key '+my/commit-commit)))
                              (if why-not 'whole 'left))
            (when why-not
              (if graphic (propertize " " 'display '(space :width (3))) " "))
            (+my/commit--half (nth 1 push) (nth 0 push) (nth 2 push) (if why-not 'whole 'right))
            (if graphic (propertize " " 'display '(space :width (4))) " "))))

;; THE BAR

(defun +my/commit--width (string)
  "STRING's width on the bar: pixels (a terminal's columns)."
  (if (display-graphic-p)
      (let ((string (copy-sequence string)))
        (add-face-text-property 0 (length string) 'mode-line t string)
        (string-pixel-width string))
    (string-width string)))

(defun +my/commit--bar-window ()
  "The window whose bar is drawn: the selected one, showing this buffer;
else (Emacs measuring a mode line for another window) one showing it."
  (if (eq (window-buffer) (current-buffer)) (selected-window) (get-buffer-window nil t)))

(defun +my/commit--bar-left (button)
  "The bar's left: the longest of its texts that fits beside BUTTON."
  (let* ((repo (+my/commit--tree-repo +my/commit--message-root))
         (texts (+my/commit--bar-texts repo))
         (window (+my/commit--bar-window)))
    (if (not (window-live-p window))
        (or (car texts) "")
      (let ((room (- (if (display-graphic-p)
                         (- (window-pixel-width window) (window-right-divider-width window)
                            (window-scroll-bar-width window))
                       (window-total-width window))
                     (+my/commit--width button)
                     ;; doom-modeline's bar and the spaces around.
                     (+my/commit--width "   "))))
        (or (seq-find (lambda (text) (<= (+my/commit--width text) room)) texts) "")))))

(defun +my/commit--message-bar ()
  "The bar under the message, without doom-modeline: its left, its button
aligned right."
  (let* ((repo (+my/commit--tree-repo +my/commit--message-root))
         (button (+my/commit--bar-button repo))
         (width (+my/commit--width button)))
    (list " " (+my/commit--bar-left button)
          (propertize " " 'display `(space :align-to (- right ,(if (display-graphic-p) (list width) width))))
          button)))

;; With doom-modeline, the bar is a mode line of its own, so it's as tall and
;; coloured as the mode lines beside it (the file's, Magit's): doom-modeline's
;; bar (its height), the left, the button on the right, as Agent UI's views
;; have theirs (config/editor/modeline.el).
(after! doom-modeline
  (doom-modeline-def-segment commit-status
    "The commit panel's message box's bar: what the commit takes, how it
went (config/commit/message.el)."
    (+my/commit--bar-left (+my/commit--bar-button (+my/commit--tree-repo +my/commit--message-root))))
  (doom-modeline-def-segment commit-buttons
    "The commit panel's message box's button (config/commit/message.el)."
    (+my/commit--bar-button (+my/commit--tree-repo +my/commit--message-root)))
  (doom-modeline-def-modeline 'commit-message '(bar commit-status) '(commit-buttons)))

(defun +my/commit--message-mode-line ()
  "The box's mode line: doom-modeline's commit-message layout, else the bar."
  (if-let* (((featurep 'doom-modeline))
            (modeline (doom-modeline 'commit-message)))
      (list "%e" modeline)
    '(:eval (+my/commit--message-bar))))

(defun +my/commit-message-bar-click (event)
  "A click on the bar's button: Commit, Commit and Push, or Push."
  (interactive "e")
  (let* ((posn (event-start event))
         (string (posn-string posn)))
    (select-window (posn-window posn))
    (pcase (and (car string) (get-text-property (or (cdr string) 0) '+my/commit-action (car string)))
      ('commit (+my/commit-commit))
      ('commit-push (+my/commit-commit-and-push))
      ('push (+my/commit-push)))))

;; Drawn again as it changes: its message typed, its tree read again, its
;; spinner turning.
(defun +my/commit--bar-redraw-h (&rest _)
  "This box's bar drawn again."
  (force-mode-line-update))

(defun +my/commit--tree-drawn-h ()
  "A tree drawn: its repository's box's bar drawn again (what's staged)."
  (let ((root +my/commit--root))
    (dolist (buffer (buffer-list))
      (when (and (buffer-local-value '+my/commit-message-mode buffer)
                 (equal (buffer-local-value '+my/commit--message-root buffer) root))
        (with-current-buffer buffer (force-mode-line-update))))))

(add-hook '+my/commit-tree-drawn-hook #'+my/commit--tree-drawn-h)

(defvar +my/commit--spinner-timer nil
  "Turns the spinners while a box commits or pushes.")

(defun +my/commit--spin ()
  "The bars of the boxes committing or pushing drawn again (their spinner
turned); none left, the timer stops."
  (let ((busy (seq-filter (lambda (buffer)
                            (and (buffer-local-value '+my/commit-message-mode buffer)
                                 (or (buffer-local-value '+my/commit--running buffer)
                                     (buffer-local-value '+my/commit--pushing buffer))))
                          (buffer-list))))
    (if busy
        (dolist (buffer busy)
          (with-current-buffer buffer (force-mode-line-update)))
      (when (timerp +my/commit--spinner-timer)
        (cancel-timer +my/commit--spinner-timer))
      (setq +my/commit--spinner-timer nil))))

(defun +my/commit--spin-start ()
  "The spinners turning (see `+my/commit--spin')."
  (unless (timerp +my/commit--spinner-timer)
    (setq +my/commit--spinner-timer (run-at-time 0.125 0.125 #'+my/commit--spin))))

;; ====== COMMITTING ======

(defun +my/commit--replace-text (text)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert text)
    (goto-char (point-min))))

(defun +my/commit--refresh-tree (root)
  "ROOT's tree drawn again, if it has one."
  (when-let* ((tree (seq-find (lambda (b) (equal (buffer-local-value '+my/commit--root b) root))
                              (buffer-list))))
    (with-current-buffer tree (+my/commit-tree-refresh))))

(defun +my/commit--committed (buffer process file)
  "PROCESS, BUFFER's commit, ended: FILE (its message) deleted; done, the box
emptied, the bar saying the commit's hash a moment (and pushed, if it was
to be); failed, the message kept, the bar saying so, Magit's log shown.
The tree drawn again either way, then the bar's moment, which starts once
the bar says it (`+my/commit--flash-start': a slow redraw doesn't take it)."
  (ignore-errors (delete-file file))
  (when (buffer-live-p buffer)
    (let* ((root (buffer-local-value '+my/commit--message-root buffer))
           (ok (zerop (process-exit-status process)))
           (hash (and ok (let ((default-directory root)) (magit-rev-parse "--short" "HEAD")))))
      (with-current-buffer buffer
        (setq +my/commit--running nil)
        (when ok (+my/commit--replace-text "")))
      (+my/commit--refresh-tree root)
      (with-current-buffer buffer
        (+my/commit--flash
         (if ok
             (mapcar (lambda (text) (propertize text 'face '+my/commit-done))
                     (delq nil (list (and hash (format "✓ %s committed" hash))
                                     (and hash (format "✓ %s" hash))
                                     "✓ Committed")))
           (mapcar (lambda (text) (propertize text 'face '+my/commit-failed))
                   '("✗ Commit failed" "✗ Failed")))))
      (when (member root +my/commit--push-after)
        (setq +my/commit--push-after (delete root +my/commit--push-after))
        (when ok (+my/commit--push root hash)))
      (unless ok (magit-process-buffer)))))

(defun +my/commit-commit ()
  "Commit the staged changes with the box's message, through Magit, in the
background: git's hooks run, Magit logs it. Nothing staged: says so,
nothing done."
  (interactive)
  (unless +my/commit-message-mode (user-error "Not in the commit panel's message box"))
  (when +my/commit--running (user-error "Committing already"))
  (when +my/commit--pushing (user-error "Pushing: commit once it's done"))
  (let* ((message (or (+my/commit--message-text) (user-error "Write a message first")))
         (default-directory +my/commit--message-root))
    (unless (magit-anything-staged-p)
      (user-error "Nothing staged: stage files with s or their checkboxes"))
    (git-commit-save-message)
    (let* ((file (make-temp-file "commit-message-" nil ".txt" (concat message "\n")))
           (buffer (current-buffer))
           (process (magit-run-git-async "commit" "--file" file)))
      (setq +my/commit--running process)
      (+my/commit--unflash)
      (+my/commit--spin-start)
      (force-mode-line-update)
      (let ((sentinel (process-sentinel process)))
        (set-process-sentinel
         process
         (lambda (proc event)
           (when sentinel (funcall sentinel proc event))
           (when (memq (process-status proc) '(exit signal))
             (+my/commit--committed buffer proc file)))))
      process)))

;; ====== COMMIT AND PUSH ======

(defun +my/commit-commit-and-push ()
  "Commit (as `+my/commit-commit'), then push the branch with Magit once
the commit is done: to its push-remote, else its upstream; neither, Magit
asks for the push-remote."
  (interactive)
  (unless +my/commit-message-mode (user-error "Not in the commit panel's message box"))
  (let ((root +my/commit--message-root))
    (push root +my/commit--push-after)
    (condition-case err
        (+my/commit-commit)
      (error (setq +my/commit--push-after (delete root +my/commit--push-after))
             (signal (car err) (cdr err))))))

(defun +my/commit-push ()
  "Push the branch, nothing committed (the bar's ↑2 while it's ahead): as
Commit and Push does once its commit is done."
  (interactive)
  (let ((root (or +my/commit--message-root +my/commit--root
                  (user-error "Not in the commit panel"))))
    (when (with-current-buffer (+my/commit-message-buffer root) (+my/commit--busy-p))
      (user-error "Committing or pushing already"))
    (+my/commit--push root)))

(defun +my/commit--pushed (root process target hash)
  "PROCESS, ROOT's push to TARGET (nil: Magit asked), ended: the tree drawn
again (the commits ahead), then the bar saying how a moment (HASH: the
commit pushed, if one was just made; see `+my/commit--committed'); failed,
Magit's log shown."
  (let ((ok (zerop (process-exit-status process))))
    (with-current-buffer (+my/commit-message-buffer root)
      (setq +my/commit--pushing nil))
    (+my/commit--refresh-tree root)
    (with-current-buffer (+my/commit-message-buffer root)
      (+my/commit--flash
       (if ok
           (mapcar (lambda (text) (propertize text 'face '+my/commit-done))
                   (delq nil (list (and hash target (format "✓ %s pushed to %s" hash target))
                                   (and hash (format "✓ %s pushed" hash))
                                   (and target (format "✓ Pushed to %s" target))
                                   "✓ Pushed")))
         (mapcar (lambda (text) (propertize text 'face '+my/commit-failed))
                 '("✗ Push failed" "✗ Failed")))))
    (unless ok (magit-process-buffer))))

(defun +my/commit--push (root &optional hash)
  "Push ROOT's branch with Magit (see `+my/commit-commit-and-push'), in the
background, the bar saying Pushing… then how it went (HASH: the commit
just made); a failure shows Magit's log."
  (let* ((default-directory root)
         (args (magit-push-arguments))
         (target nil)
         (process (cond ((not (magit-get-current-branch))
                         (user-error "No branch to push (a detached HEAD)"))
                        ((setq target (magit-get-push-branch))
                         (magit-push-current-to-pushremote args))
                        ((setq target (magit-get-upstream-branch))
                         (magit-push-current-to-upstream args))
                        (t (call-interactively #'magit-push-current-to-pushremote)))))
    (when (processp process)
      (with-current-buffer (+my/commit-message-buffer root)
        (setq +my/commit--pushing process)
        (+my/commit--unflash)
        (+my/commit--spin-start)
        (force-mode-line-update))
      (let ((sentinel (process-sentinel process))
            (target (and target (substring-no-properties target))))
        (set-process-sentinel
         process
         (lambda (proc event)
           (when sentinel (funcall sentinel proc event))
           (when (memq (process-status proc) '(exit signal))
             (+my/commit--pushed root proc target hash)))))
      process)))
