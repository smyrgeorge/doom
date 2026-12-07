;;; $DOOMDIR/config/commit/sidebar.el -*- lexical-binding: t; -*-
;; The commit tree in the sidebar's place (config/commit.el, THE SIDEBAR).
;; Loaded from config/commit.el, once Magit is.

(require 'cl-lib)
(require 'text-property-search)

;; ====== THE SIDEBAR'S WINDOW ======

(defun +my/commit--sidebar-window (&optional frame)
  "FRAME's window showing a commit tree in the sidebar's place, or nil."
  (seq-find (lambda (window) (buffer-local-value '+my/commit-tree-mode (window-buffer window)))
            (window-list frame 'nomini)))

(defun +my/commit--project-window (&optional frame)
  "FRAME's window showing treemacs's sidebar (the project tree), or nil."
  (seq-find (lambda (window)
              (with-current-buffer (window-buffer window)
                (and (fboundp '+my/treemacs--sidebar-p) (+my/treemacs--sidebar-p))))
            (window-list frame 'nomini)))

(defun +my/commit--put-in (window buffer)
  "Show BUFFER in WINDOW, a dedicated side window, dedicated to it then."
  (set-window-dedicated-p window nil)
  (set-window-buffer window buffer)
  (set-window-dedicated-p window t)
  ;; The sidebar's width kept as the sidebar's (config/treemacs/width.el).
  (set-window-parameter window '+my/sidebar t))

(defun +my/commit--open-window (buffer)
  "A side window for BUFFER where treemacs puts its sidebar, as treemacs
makes it, at the sidebar's width in this frame: the window."
  (let* ((side (if (boundp 'treemacs-position) treemacs-position 'left))
         (width (+my/commit--project-width-in (selected-frame)))
         (window (display-buffer-in-side-window
                  buffer `((side . ,side) (slot . -1) (window-width . ,width) (dedicated . t)))))
    (set-window-parameter window '+my/sidebar t)
    (when (fboundp '+my/treemacs--keep-width)
      (+my/treemacs--keep-width window))
    window))

(defun +my/commit--show-in-sidebar (buffer)
  "BUFFER, a commit tree, in the sidebar's place: in the project tree's
window (it comes back there, `+my/commit-project-tree'), else in a window
of its own where the sidebar goes. That window."
  (let ((window (or (+my/commit--sidebar-window) (+my/commit--project-window))))
    (if (not window)
        (+my/commit--open-window buffer)
      (unless (buffer-local-value '+my/commit-tree-mode (window-buffer window))
        (set-window-parameter window '+my/commit-project-buffer (window-buffer window)))
      (unless (eq (window-buffer window) buffer)
        (+my/commit--put-in window buffer))
      window)))

;; ====== ITS WIDTH ======

;; Opened, the sidebar's window widens to fit the tree, as treemacs's = fits
;; its own: as wide as its widest line drawn (its icons and checkboxes as
;; drawn, its counts after two spaces, its title too, its folders whole), at
;; most `+my/commit-max-width' columns and half the frame; never narrower than
;; the project tree (a tree that fits in it: its width kept). The project
;; tree's width stays the sidebar's own (noted as kept, not as one set by
;; hand: config/treemacs/width.el), back with it.
(defun +my/commit--line-pixels (line)
  "LINE's (a string of the tree) width in pixels, its stretch before the
counts as two spaces, its tabs as the tree draws them (`tab-width' columns:
treemacs's is 1; nerd-icons' theme puts tabs after each icon), its folders
whole (not as shortened to fit)."
  (let ((line (replace-regexp-in-string "\t" (make-string (max 1 tab-width) ?\s) line t t))
        (pos 0))
    (dotimes (i (length line))
      (let ((display (get-text-property i 'display line)))
        (when (and (eq (car-safe display) 'space) (plist-get (cdr display) :align-to))
          (put-text-property i (1+ i) 'display '(space :width 2) line))))
    (while (setq pos (text-property-not-all pos (length line) '+my/commit-folder nil line))
      (let ((end (or (next-single-property-change pos '+my/commit-folder line) (length line))))
        (remove-text-properties pos end '(display nil) line)
        (setq pos end)))
    (string-pixel-width line)))

(defun +my/commit--natural-width (window)
  "The columns WINDOW (showing a tree) needs for its widest line (see above)."
  (with-current-buffer (window-buffer window)
    (let ((widest (if +my/commit--repo (+my/commit--line-pixels (+my/commit--repo-label +my/commit--repo)) 0)))
      (save-excursion
        (goto-char (point-min))
        (while (not (eobp))
          (unless (invisible-p (point))
            (setq widest (max widest (+my/commit--line-pixels
                                      (buffer-substring (line-beginning-position) (line-end-position))))))
          (forward-line 1)))
      (+ (ceiling widest (frame-char-width (window-frame window)))
         1                              ; a column to spare
         (- (window-total-width window) (window-body-width window))))))

(defun +my/commit--set-width (window width)
  "WINDOW (the sidebar's) WIDTH columns wide, kept as the sidebar's width."
  (if (fboundp '+my/treemacs--set-window-width)
      (+my/treemacs--set-window-width window width)
    (window-resize window (window-resizable window (- width (window-total-width window)) t) t)))

(defun +my/commit--project-width-in (frame)
  "The project tree's width in FRAME, in columns: the sidebar's."
  (if (fboundp '+my/treemacs--width-in)
      (+my/treemacs--width-in frame)
    (if (boundp 'treemacs-width) treemacs-width 35)))

(defun +my/commit--fit-width (window)
  "WINDOW (the sidebar's, showing a tree) widened to fit it (see above), its
folders shortened to the width it has then."
  (let ((frame (window-frame window)))
    (+my/commit--set-width window (max (+my/commit--project-width-in frame)
                                       (min (+my/commit--natural-width window)
                                            +my/commit-max-width
                                            (/ (frame-width frame) 2))))
    (+my/commit--fit-folders window)))

(defun +my/commit-fit-width ()
  "The commit tree's window fitted to it, as when it's opened (see above)."
  (interactive)
  (unless +my/commit-tree-mode (user-error "Not in a commit tree"))
  (+my/commit--fit-width (selected-window)))

(defun +my/commit--project-width (window)
  "WINDOW (the sidebar's) back to the project tree's width."
  (+my/commit--set-width window (+my/commit--project-width-in (window-frame window))))

;; ====== ITS FOLDERS ======

;; A folder too long for its line (a file's, a folder's name grouped by
;; folder: marked by `+my/commit--folder-text') shown shortened to its end:
;; as many of its last folders as fit after …/, … alone if not even the last
;; one does; whole on hover. Shortened again after each draw and as its
;; window's width changes, for the narrowest window showing the tree; the
;; buffer's text, the folder whole, kept (the shortened one is its display).

(defun +my/commit--short-folder (folder room)
  "FOLDER shortened to ROOM columns (see above), or nil if it fits whole."
  (unless (<= (string-width folder) room)
    (let ((parts (split-string folder "/" t))
          (i 1)
          short)
      (while (and (not short) (< i (length parts)))
        (let ((candidate (concat "…/" (string-join (nthcdr i parts) "/"))))
          (when (<= (string-width candidate) room)
            (setq short candidate)))
        (cl-incf i))
      (or short (if (>= room 1) "…" "")))))

(defvar-local +my/commit--folders-width nil
  "The width (pixels) the tree's folders were shortened for last.")

(defun +my/commit--fit-folders (window)
  "The folders in WINDOW's tree shortened to the room their lines have
there (see above): its width less the rest of their line, a column spared."
  (with-current-buffer (window-buffer window)
    (let ((body (window-body-width window t))
          (char (frame-char-width (window-frame window))))
      (setq +my/commit--folders-width body)
      (with-silent-modifications
        (save-excursion
          (goto-char (point-min))
          (let (match)
            (while (setq match (text-property-search-forward '+my/commit-folder))
              (let* ((start (prop-match-beginning match))
                     (end (prop-match-end match))
                     (rest (concat (buffer-substring (save-excursion (goto-char start) (line-beginning-position))
                                                     start)
                                   (buffer-substring end (save-excursion (goto-char end) (line-end-position)))))
                     (room (floor (- body (+my/commit--line-pixels rest) char) char)))
                (put-text-property start end 'display
                                   (when-let* ((short (+my/commit--short-folder (prop-match-value match) room)))
                                     (propertize short 'face (get-text-property start 'face))))))))))))

(defun +my/commit--folders-window (buffer)
  "The narrowest window showing BUFFER (a tree), or nil."
  (car (sort (get-buffer-window-list buffer nil t)
             (lambda (a b) (< (window-body-width a t) (window-body-width b t))))))

(defun +my/commit--folders-setup ()
  "Its folders shortened in this tree now (it's just drawn) and as its
windows change."
  (add-hook 'window-size-change-functions #'+my/commit--window-changed-h nil t)
  (add-hook 'window-buffer-change-functions #'+my/commit--window-changed-h nil t)
  ;; Drawn hidden: shortened once shown, whatever the width then.
  (setq +my/commit--folders-width nil)
  (when-let* ((window (+my/commit--folders-window (current-buffer))))
    (+my/commit--fit-folders window)))

(defun +my/commit--window-changed-h (window)
  "WINDOW, showing this tree, resized or now showing it: its folders
shortened again if its width changed."
  (with-current-buffer (window-buffer window)
    (when-let* ((narrowest (+my/commit--folders-window (current-buffer))))
      (unless (eql +my/commit--folders-width (window-body-width narrowest t))
        (+my/commit--fit-folders narrowest)))))

(add-hook '+my/commit-tree-drawn-hook #'+my/commit--folders-setup)

;; ====== SWAPPING ======

(defun +my/commit--file-node (path)
  "Point on PATH's node in this tree: its unstaged change first, then its
staged one, its conflict, untracked. Non-nil if it's there."
  (when-let* ((button
               (cl-loop for group in '(unstaged staged conflicted untracked)
                        thereis (seq-find (lambda (button)
                                            (let ((item (treemacs-button-get button :+my/commit)))
                                              (and (+my/commit-file-p item)
                                                   (eq (+my/commit-file-group item) group)
                                                   (equal (+my/commit-file-path item) path))))
                                          (+my/commit--buttons)))))
    (goto-char button)
    (treemacs--evade-image)
    t))

(defun +my/commit--path-here ()
  "The current buffer's file relative to its repository's top, or nil."
  (when-let* ((file (or buffer-file-name
                        (and (bound-and-true-p magit-buffer-file-name) magit-buffer-file-name)))
              (root (magit-toplevel (file-name-directory file))))
    (file-relative-name (file-truename file) (file-truename root))))

(defun +my/commit-project-tree ()
  "The project tree back in the sidebar's place, selected: in the window
the commit tree took from it, else as SPC o p opens it."
  (interactive)
  (when-let* ((window (+my/commit--sidebar-window)))
    (+my/commit--hide-message)
    (let ((project (window-parameter window '+my/commit-project-buffer)))
      (if (buffer-live-p project)
          (progn (+my/commit--put-in window project)
                 (set-window-parameter window '+my/commit-project-buffer nil)
                 (+my/commit--project-width window)
                 (select-window window))
        (when-let* ((files (+my/commit--files-window)))
          (select-window files))
        (let ((ignore-window-parameters t))
          (delete-window window))
        (if (fboundp '+treemacs/toggle)
            (+treemacs/toggle)
          (treemacs-select-window))))))

(defun +my/commit--source-buffer ()
  "The buffer the commit panel is for: the current one, or from a side
window (the project tree), the one where files go."
  (if (window-parameter (selected-window) 'window-side)
      (if-let* ((window (+my/commit--files-window))) (window-buffer window) (current-buffer))
    (current-buffer)))

(defun +my/commit ()
  "The commit panel in the sidebar's place (the project tree's), selected,
its changes read again; from a changed file, on that file. Selected
already: the project tree back."
  (interactive)
  (let ((shown (+my/commit--sidebar-window)))
    (if (and shown (eq shown (selected-window)))
        (+my/commit-project-tree)
      (let* ((source (+my/commit--source-buffer))
             (path (with-current-buffer source (+my/commit--path-here)))
             (directory (cond (path (buffer-local-value 'default-directory source))
                              (shown (buffer-local-value '+my/commit--root (window-buffer shown)))
                              (t (buffer-local-value 'default-directory source))))
             (buffer (+my/commit-tree-buffer directory))
             (window (+my/commit--show-in-sidebar buffer)))
        (+my/commit--fit-width window)
        (+my/commit--show-message (buffer-local-value '+my/commit--root buffer))
        (select-window window)
        (with-current-buffer buffer
          (when path (+my/commit--file-node path))
          (set-window-point window (point)))))))

(defun +my/commit-quit ()
  "Close the commit panel: the project tree back in its place, as SPC o p
opens it (`+my/commit-project-tree')."
  (interactive)
  (+my/commit-project-tree))

;; SPC o p (treemacs) while the commit tree is in the sidebar's place: the
;; project tree there instead, not a second sidebar beside it.
(defadvice! +my/commit-project-tree-instead-a (&rest _)
  :before #'treemacs--popup-window
  (when-let* ((window (+my/commit--sidebar-window)))
    (+my/commit--hide-message)
    (let ((ignore-window-parameters t))
      (delete-window window))))

;; ====== FOLLOWING THE PROJECT ======

(defvar +my/commit--follow-timer nil)

(defun +my/commit--root-of (buffer)
  "The top of BUFFER's repository (by its .git, no git run), or nil: a
file's, a folder's (dired), Magit's."
  (with-current-buffer buffer
    (when-let* ((dir (cond (buffer-file-name (file-name-directory buffer-file-name))
                           ((derived-mode-p 'dired-mode 'magit-mode) default-directory)))
                (root (locate-dominating-file dir ".git")))
      (file-name-as-directory (file-truename root)))))

(defun +my/commit--follow ()
  "The commit tree in the sidebar's place on the selected window's
repository, if it's another one."
  (setq +my/commit--follow-timer nil)
  (when-let* ((window (+my/commit--sidebar-window))
              (selected (selected-window))
              ((not (window-parameter selected 'window-side)))
              ((not (minibufferp (window-buffer selected))))
              (root (+my/commit--root-of (window-buffer selected)))
              ((not (equal root (file-truename (buffer-local-value '+my/commit--root (window-buffer window)))))))
    (let ((buffer (ignore-errors (+my/commit-tree-buffer root))))
      (when buffer
        (+my/commit--put-in window buffer)
        (when (+my/commit--message-window)
          (+my/commit--show-message (buffer-local-value '+my/commit--root buffer)))))))

(defun +my/commit-follow-soon-h (&rest _)
  "A moment after a window shows another buffer, or another is selected:
the commit tree follows its repository (several in a row: once). A message
box left without its tree (the tree's window closed otherwise) goes."
  (when (and (not (+my/commit--sidebar-window)) (+my/commit--message-window))
    (+my/commit--hide-message))
  (when (+my/commit--sidebar-window)
    (when (timerp +my/commit--follow-timer)
      (cancel-timer +my/commit--follow-timer))
    (setq +my/commit--follow-timer (run-at-time 0.1 nil #'+my/commit--follow))))

(add-hook 'window-buffer-change-functions #'+my/commit-follow-soon-h)
(add-hook 'window-selection-change-functions #'+my/commit-follow-soon-h)

;; ====== THE TITLE ======

;; As the sidebar's sticky title (config/treemacs/sticky.el): the header line
;; shows the repository's line (its folder, branch, ↑↓), in the sidebar's
;; background; the tree's own line for it hidden (not twice). A click on it:
;; the top of the tree.
(defvar +my/commit-title-map
  (let ((map (make-sparse-keymap)))
    (define-key map [header-line mouse-1] #'+my/commit-title-click)
    map)
  "Keys on the commit tree's title.")

(defun +my/commit--title ()
  "The commit tree's header line: its repository's line."
  (concat (if (fboundp '+my/treemacs--sticky-indent) (+my/treemacs--sticky-indent (selected-window)) " ")
          (propertize (string-replace "%" "%%" (if +my/commit--repo (+my/commit--repo-label +my/commit--repo) ""))
                      'local-map +my/commit-title-map
                      'mouse-face 'highlight
                      'help-echo "mouse-1: the top of the tree")))

(defun +my/commit-title-click (event)
  "The top of the tree whose title was clicked (EVENT)."
  (interactive "e")
  (let ((window (posn-window (event-start event))))
    (when (window-live-p window)
      (select-window window)
      (goto-char (point-min))
      (+my/commit--off-title-h)
      (set-window-start window (point-min)))))

(defvar-local +my/commit--title-overlay nil
  "The overlay hiding the tree's repository line (the title shows it).")

(defun +my/commit--hide-repo-line ()
  "Hide the tree's repository line, the title showing it (when on)."
  (when (overlayp +my/commit--title-overlay)
    (delete-overlay +my/commit--title-overlay)
    (setq +my/commit--title-overlay nil))
  (when (and header-line-format (bound-and-true-p +my/treemacs-sticky-title))
    (when-let* ((button (seq-find (lambda (b) (+my/commit-repo-p (treemacs-button-get b :+my/commit)))
                                  (+my/commit--buttons))))
      (save-excursion
        (goto-char button)
        (setq +my/commit--title-overlay
              (make-overlay (line-beginning-position) (min (point-max) (line-beginning-position 2))))
        (overlay-put +my/commit--title-overlay 'invisible t)))))

(defun +my/commit--off-title-h ()
  "Point on the hidden repository line: onto the line after it."
  (when (and (overlayp +my/commit--title-overlay)
             (overlay-buffer +my/commit--title-overlay)
             (< (point) (overlay-end +my/commit--title-overlay)))
    (goto-char (overlay-end +my/commit--title-overlay))
    (ignore-errors (treemacs--evade-image))))

(defun +my/commit--title-setup ()
  "The title in this commit tree (see above), if the sidebar's is on."
  (setq-local header-line-format
              (and (bound-and-true-p +my/treemacs-sticky-title) '(:eval (+my/commit--title))))
  (when (and header-line-format (fboundp '+my/treemacs--sticky-faces))
    (+my/treemacs--sticky-faces))
  (add-hook 'pre-command-hook #'+my/commit--off-title-h -10 t)
  (add-hook 'post-command-hook #'+my/commit--off-title-h -60 t)
  (+my/commit--hide-repo-line)
  (+my/commit--off-title-h))

(add-hook '+my/commit-tree-drawn-hook #'+my/commit--title-setup)

(defun +my/commit-title-theme-h (&rest _)
  "The titles in the sidebar's background again (a new theme)."
  (dolist (buffer (buffer-list))
    (when (buffer-local-value '+my/commit-tree-mode buffer)
      (with-current-buffer buffer
        (+my/commit--title-setup)))))

(add-hook 'doom-load-theme-hook #'+my/commit-title-theme-h 91)

;; ====== COPYING ======

(defun +my/commit--file-name-at ()
  "The absolute name of the file at point in the tree, or an error."
  (pcase (+my/commit--at)
    (`(file . ,file) (expand-file-name (+my/commit-file-path file) +my/commit--root))
    (_ (user-error "Not on a file"))))

(defun +my/commit-copy-file ()
  "The file at point itself on the clipboard, to paste in other apps, as
the sidebar's Cmd+C."
  (interactive)
  (let ((file (+my/commit--file-name-at)))
    (unless (file-exists-p file) (user-error "Deleted: %s" file))
    (+my/os-copy-file file)
    (treemacs-pulse-on-success "Copied file: %s"
      (propertize (string-replace "%" "%%" file) 'face 'font-lock-string-face))))

(defun +my/commit-copy-path ()
  "The file at point's absolute path in the kill ring, as the sidebar's
Option+Cmd+C (ya)."
  (interactive)
  (let ((file (+my/commit--file-name-at)))
    (kill-new file)
    (treemacs-pulse-on-success "Copied absolute path: %s"
      (propertize (string-replace "%" "%%" file) 'face 'font-lock-string-face))))
