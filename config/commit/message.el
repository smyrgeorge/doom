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
        ;; column's background alone), no current line's highlight.
        (when (fboundp 'display-line-numbers-mode) (display-line-numbers-mode -1))
        (setq-local display-line-numbers nil)
        (when (fboundp 'hl-line-mode) (hl-line-mode -1))
        (setq-local global-hl-line-mode nil)
        (+my/commit--message-rule)
        (add-hook 'after-change-functions #'+my/commit--placeholder-h nil t)
        (+my/commit--placeholder-h)
        (current-buffer))))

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
  "FRAME's window showing a message box, or nil."
  (seq-find (lambda (window) (buffer-local-value '+my/commit-message-mode (window-buffer window)))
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

(defvar +my/commit-message-bar-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mode-line mouse-1] #'+my/commit-message-bar-click)
    map)
  "Clicks on the message box's bar.")

(defun +my/commit--key (command)
  "COMMAND's key in the message box (C-c C-c), as bound now."
  (substitute-command-keys (format "\\<+my/commit-message-mode-map>\\[%s]" command)))

(defun +my/commit--bar-button (label action face command)
  "A button LABEL for the bar, doing ACTION (a symbol) on a click; its key,
COMMAND's, said on hover (not on the bar)."
  (propertize (concat " " label " ")
              'face face 'mouse-face 'highlight 'local-map +my/commit-message-bar-map
              '+my/commit-action action
              'help-echo (format "mouse-1: %s (%s)" label (+my/commit--key command))))

(defun +my/commit--message-buttons ()
  "The bar's buttons: Commit, Commit and Push (their keys on hover)."
  (concat (+my/commit--bar-button (if +my/commit--running "Committing…" "Commit")
                                  'commit '+my/commit-button '+my/commit-commit)
          (unless +my/commit--running
            (concat "  " (+my/commit--bar-button "Commit and Push" 'push '+my/commit-push-button
                                                 '+my/commit-commit-and-push)))))

(defun +my/commit--message-bar ()
  "The bar under the message, without doom-modeline: its buttons."
  (concat " " (+my/commit--message-buttons)))

;; With doom-modeline, the bar is a mode line of its own, so it's as tall and
;; coloured as the mode lines beside it (the file's, Magit's): doom-modeline's
;; bar (its height), then the buttons, as Agent UI's views have theirs
;; (config/editor/modeline.el).
(after! doom-modeline
  (doom-modeline-def-segment commit-buttons
    "The commit panel's message box's buttons (config/commit/message.el)."
    (+my/commit--message-buttons))
  (doom-modeline-def-modeline 'commit-message '(bar commit-buttons) '()))

(defun +my/commit--message-mode-line ()
  "The box's mode line: doom-modeline's commit-message layout, else the bar."
  (if-let* (((featurep 'doom-modeline))
            (modeline (doom-modeline 'commit-message)))
      (list "%e" modeline)
    '(:eval (+my/commit--message-bar))))

(defun +my/commit-message-bar-click (event)
  "A click on the bar: Commit, or Commit and Push."
  (interactive "e")
  (let* ((posn (event-start event))
         (string (posn-string posn)))
    (select-window (posn-window posn))
    (pcase (and (car string) (get-text-property (or (cdr string) 0) '+my/commit-action (car string)))
      ('commit (+my/commit-commit))
      ('push (+my/commit-commit-and-push)))))

;; ====== COMMITTING ======

(defun +my/commit--replace-text (text)
  (let ((inhibit-read-only t))
    (erase-buffer)
    (insert text)
    (goto-char (point-min))))

(defun +my/commit--committed (buffer process file)
  "PROCESS, BUFFER's commit, ended: FILE (its message) deleted; done, the box
emptied (and pushed, if it was to be); failed, the message kept and Magit's
log shown. The tree drawn again either way."
  (ignore-errors (delete-file file))
  (when (buffer-live-p buffer)
    (let ((root (buffer-local-value '+my/commit--message-root buffer))
          (ok (zerop (process-exit-status process))))
      (with-current-buffer buffer
        (setq +my/commit--running nil)
        (when ok (+my/commit--replace-text ""))
        (force-mode-line-update t))
      (when-let* ((tree (seq-find (lambda (b) (equal (buffer-local-value '+my/commit--root b) root))
                                  (buffer-list))))
        (with-current-buffer tree (+my/commit-tree-refresh)))
      (when (member root +my/commit--push-after)
        (setq +my/commit--push-after (delete root +my/commit--push-after))
        (when ok (+my/commit--push root)))
      (unless ok (magit-process-buffer)))))

(defun +my/commit-commit ()
  "Commit the staged changes with the box's message, through Magit, in the
background: git's hooks run, Magit logs it. Nothing staged: says so,
nothing done."
  (interactive)
  (unless +my/commit-message-mode (user-error "Not in the commit panel's message box"))
  (when +my/commit--running (user-error "Committing already"))
  (let* ((message (or (+my/commit--message-text) (user-error "Write a message first")))
         (default-directory +my/commit--message-root))
    (unless (magit-anything-staged-p)
      (user-error "Nothing staged: stage files with s or their checkboxes"))
    (git-commit-save-message)
    (let* ((file (make-temp-file "commit-message-" nil ".txt" (concat message "\n")))
           (buffer (current-buffer))
           (process (magit-run-git-async "commit" "--file" file)))
      (setq +my/commit--running process)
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

(defun +my/commit--push (root)
  "Push ROOT's branch with Magit (see `+my/commit-commit-and-push'), in the
background; a failure shows Magit's log."
  (let* ((default-directory root)
         (args (magit-push-arguments))
         (process (cond ((not (magit-get-current-branch))
                         (user-error "No branch to push (a detached HEAD)"))
                        ((magit-get-push-branch) (magit-push-current-to-pushremote args))
                        ((magit-get-upstream-branch) (magit-push-current-to-upstream args))
                        (t (call-interactively #'magit-push-current-to-pushremote)))))
    (when (processp process)
      (let ((sentinel (process-sentinel process)))
        (set-process-sentinel
         process
         (lambda (proc event)
           (when sentinel (funcall sentinel proc event))
           (when (and (memq (process-status proc) '(exit signal))
                      (not (zerop (process-exit-status proc))))
             (magit-process-buffer)))))
      process)))
