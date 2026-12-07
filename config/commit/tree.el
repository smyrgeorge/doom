;;; $DOOMDIR/config/commit/tree.el -*- lexical-binding: t; -*-
;; The tree of changed files, in treemacs (config/commit.el, THE TREE).
;; Loaded from config/commit.el, once Magit is: treemacs loads with it.

(require 'cl-lib)
(require 'svg)
(require 'treemacs)
(require 'treemacs-treelib)

(defvar-local +my/commit--root nil
  "The repository's top folder the tree in this buffer is of.")

(defvar-local +my/commit--repo nil
  "Its changes as last read: a `+my/commit-repo'.")

(cl-defstruct (+my/commit-dir (:constructor +my/commit--dir) (:copier nil))
  "A folder of a group's files, the tree grouped by folder."
  name group files)

(defvar-local +my/commit--by-folder nil
  "Non-nil while the tree's files are grouped under their folders.")

(defvar +my/commit--folder-repos (make-hash-table :test #'equal)
  "The repositories (their roots) whose trees group files by folder.")

(defconst +my/commit--group-names
  '((conflicted . "Conflicts") (staged . "Staged") (unstaged . "Unstaged") (untracked . "Untracked"))
  "Each group's name in the tree.")

;; ====== THE CHECKBOXES ======

(defvar +my/commit--checkbox-images (make-hash-table :test #'equal)
  "(CHECKED HEIGHT COLOUR) -> its image: made once each.")

(defun +my/commit--checkbox-image (checked)
  "The checkbox's image, CHECKED or not, a line high, in the faces' colours."
  (let* ((height (frame-char-height))
         (colour (face-foreground (if checked '+my/commit-checked '+my/commit-unchecked) nil t))
         (key (list checked height colour)))
    (or (gethash key +my/commit--checkbox-images)
        (puthash key
                 (let* ((size (min 12 (- height 4)))
                        (svg (svg-create (+ size 6) height))
                        (top (/ (- height size) 2.0)))
                   (if checked
                       (progn
                         (svg-rectangle svg 1 top size size :rx 3 :fill colour)
                         (svg-polyline svg (list (cons (+ 1 (* size 0.22)) (+ top (* size 0.52)))
                                                 (cons (+ 1 (* size 0.42)) (+ top (* size 0.72)))
                                                 (cons (+ 1 (* size 0.78)) (+ top (* size 0.28))))
                                       :stroke (face-background 'default nil t) :stroke-width 2
                                       :fill "none"))
                     (svg-rectangle svg 1.5 (+ top 0.5) (1- size) (1- size) :rx 3
                                    :fill "none" :stroke colour :stroke-width 1))
                   (svg-image svg :ascent 'center))
                 +my/commit--checkbox-images))))

(defun +my/commit--checkbox (checked)
  "A checkbox, CHECKED or not: an image, [x] / [ ] in a terminal. A click on
it stages or unstages what its line is (`+my/commit-checkbox-map')."
  (propertize (if checked "[x] " "[ ] ")
              'display (and (display-images-p) (+my/commit--checkbox-image checked))
              'face (if checked '+my/commit-checked '+my/commit-unchecked)
              'keymap +my/commit-checkbox-map
              'mouse-face 'highlight
              'help-echo (if checked "Unstage" "Stage")
              '+my/commit-checkbox t))

;; ====== LABELS ======

(defun +my/commit--right (text)
  "TEXT aligned to the window's right edge (a space stretched before it)."
  (concat (propertize " " 'display `(space :align-to (- right ,(1+ (string-width text)))))
          text))

(defun +my/commit--counts (added removed &optional face)
  "\"+ADDED −REMOVED\" (those not nil or zero), in FACE or green and red."
  (string-join
   (delq nil (list (and added (> added 0) (propertize (format "+%d" added) 'face (or face '+my/commit-added)))
                   (and removed (> removed 0) (propertize (format "−%d" removed) 'face (or face '+my/commit-removed)))))
   " "))

(defun +my/commit--file-face (file)
  "FILE's name's face: its state's colour, as the sidebar's git colours."
  (pcase (+my/commit-file-state file)
    ('deleted '+my/commit-deleted)
    ('added 'treemacs-git-added-face)
    ('untracked 'treemacs-git-untracked-face)
    ('conflicted 'treemacs-git-conflict-face)
    ((or 'renamed 'copied) 'treemacs-git-renamed-face)
    (_ 'treemacs-git-modified-face)))

(defun +my/commit--folder-text (folder face)
  "FOLDER (a path) in FACE, marked to be shortened to its end when its line
hasn't room for it (`+my/commit--fit-folders'), whole on hover."
  (propertize folder 'face face '+my/commit-folder folder 'help-echo folder))

(defun +my/commit--file-label (file)
  "FILE's (a `+my/commit-file') line, after its checkbox and icon: its name,
its folder, where it came from (renamed), its counts at the right."
  (let* ((path (+my/commit-file-path file))
         (name (file-name-nondirectory (directory-file-name path)))
         (dir (file-name-directory (directory-file-name path)))
         (old (+my/commit-file-old-path file))
         (counts (cond ((+my/commit-file-binary file) (propertize "binary" 'face '+my/commit-folder))
                       ((+my/commit-file-submodule file) (propertize "repository" 'face '+my/commit-folder))
                       (t (+my/commit--counts (+my/commit-file-added file) (+my/commit-file-removed file))))))
    (concat (propertize name 'face (+my/commit--file-face file))
            (and dir (not +my/commit--by-folder)
                 (concat " " (+my/commit--folder-text (directory-file-name dir) '+my/commit-folder)))
            (and old (concat " " (propertize (concat "← " old) 'face '+my/commit-folder)))
            (unless (string-empty-p counts) (+my/commit--right counts)))))

(defun +my/commit--file-icon (file)
  "FILE's checkbox (checked when staged; none in Conflicts) and icon."
  (concat (pcase (+my/commit-file-group file)
            ('conflicted "")
            (group (+my/commit--checkbox (eq group 'staged))))
          (treemacs-icon-for-file (+my/commit-file-path file))))

(defun +my/commit--group-label (group files)
  "GROUP's line: its name, how many FILES, their counts at the right."
  (let ((totals (+my/commit-totals files)))
    (concat (propertize (alist-get group +my/commit--group-names) 'face '+my/commit-group)
            " " (propertize (number-to-string (length files)) 'face '+my/commit-count)
            (let ((counts (+my/commit--counts (car totals) (cdr totals) '+my/commit-count)))
              (unless (string-empty-p counts) (+my/commit--right counts))))))

(defun +my/commit--group-icon (group open)
  "GROUP's caret, OPEN or not, and its checkbox (none for Conflicts)."
  (concat (propertize (if open "▾ " "▸ ") 'face '+my/commit-count)
          (if (eq group 'conflicted) "" (+my/commit--checkbox (eq group 'staged)))))

(defun +my/commit--repo-label (repo)
  "REPO's line: its folder's name, its branch (a detached HEAD: its commit),
the commits ahead of and behind its upstream; with nothing changed, so."
  (let ((name (file-name-nondirectory (directory-file-name (+my/commit-repo-root repo))))
        (branch (or (+my/commit-repo-branch repo)
                    (and (+my/commit-repo-commit repo) (substring (+my/commit-repo-commit repo) 0 7))))
        (ahead (+my/commit-repo-ahead repo))
        (behind (+my/commit-repo-behind repo)))
    (concat (propertize name 'face '+my/commit-repo)
            (and branch (propertize (concat "  " branch) 'face '+my/commit-branch))
            (and ahead (> ahead 0) (propertize (format " ↑%d" ahead) 'face 'treemacs-git-commit-diff-face))
            (and behind (> behind 0) (propertize (format " ↓%d" behind) 'face 'treemacs-git-commit-diff-face))
            (unless (+my/commit-repo-files repo)
              (propertize "  nothing to commit" 'face '+my/commit-folder)))))

(defun +my/commit--folders (files repo)
  "FILES (a group's) under their folders, by name: `+my/commit-dir's,
the top's under REPO's folder's name."
  (let ((folders nil))
    (dolist (file files)
      (let ((dir (file-name-directory (directory-file-name (+my/commit-file-path file)))))
        (push file (alist-get (if dir (directory-file-name dir) "") folders nil nil #'equal))))
    (mapcar (lambda (entry)
              (+my/commit--dir
               :name (if (string-empty-p (car entry))
                         (file-name-nondirectory (directory-file-name (+my/commit-repo-root repo)))
                       (car entry))
               :group (+my/commit-file-group (cadr entry))
               :files (nreverse (cdr entry))))
            (sort folders (lambda (a b) (string< (car a) (car b)))))))

(defun +my/commit--folder-label (folder)
  "FOLDER's line: its name, how many files, their counts at the right."
  (let* ((files (+my/commit-dir-files folder))
         (totals (+my/commit-totals files))
         (counts (+my/commit--counts (car totals) (cdr totals) '+my/commit-count)))
    (concat (+my/commit--folder-text (+my/commit-dir-name folder) '+my/commit-folder-name)
            " " (propertize (number-to-string (length files)) 'face '+my/commit-count)
            (unless (string-empty-p counts) (+my/commit--right counts)))))

(defun +my/commit--folder-icon (folder open)
  "FOLDER's checkbox (none in Conflicts) and its icon, OPEN or not."
  (concat (if (eq (+my/commit-dir-group folder) 'conflicted)
              ""
            (+my/commit--checkbox (eq (+my/commit-dir-group folder) 'staged)))
          (if open (treemacs-get-icon-value 'dir-open) (treemacs-get-icon-value 'dir-closed))))

(defun +my/commit--groups (repo)
  "REPO's groups with files, in order: (GROUP . FILES) each."
  (cl-loop for group in +my/commit-groups
           for files = (+my/commit-group-files repo group)
           when files collect (cons group files)))

;; ====== THE NODES ======

(treemacs-define-leaf-node-type +my/commit-file-node
  :icon (+my/commit--file-icon item)
  :label (+my/commit--file-label item)
  :key (+my/commit-file-path item)
  :more-properties (list :+my/commit item)
  :ret-action #'+my/commit-open-at-point
  :double-click-action #'+my/commit-open-at-point)

(treemacs-define-expandable-node-type +my/commit-group-node
  :closed-icon (+my/commit--group-icon (car item) nil)
  :open-icon (+my/commit--group-icon (car item) t)
  :label (+my/commit--group-label (car item) (cdr item))
  :key (car item)
  :children (cdr item)
  :child-type '+my/commit-file-node
  :more-properties (list :+my/commit item)
  :double-click-action #'treemacs-TAB-action)

(treemacs-define-expandable-node-type +my/commit-repo-node
  :closed-icon (concat (propertize "▸ " 'face '+my/commit-count))
  :open-icon (concat (propertize "▾ " 'face '+my/commit-count))
  :label (+my/commit--repo-label item)
  :key 'repo
  :children (+my/commit--groups item)
  :child-type '+my/commit-group-node
  :more-properties (list :+my/commit item)
  :double-click-action #'treemacs-TAB-action)

(treemacs-define-variadic-entry-node-type +my/commit-root
  :key '+my/commit-root
  :children (and +my/commit--repo (list +my/commit--repo))
  :child-type '+my/commit-repo-node)

;; Grouped by folder: the same, a level of folders between the groups and
;; their files (treelib's nodes have one kind of child each: a tree of its
;; own, drawn instead).
(treemacs-define-expandable-node-type +my/commit-folder-node
  :closed-icon (+my/commit--folder-icon item nil)
  :open-icon (+my/commit--folder-icon item t)
  :label (+my/commit--folder-label item)
  :key (+my/commit-dir-name item)
  :children (+my/commit-dir-files item)
  :child-type '+my/commit-file-node
  :more-properties (list :+my/commit item)
  :double-click-action #'treemacs-TAB-action)

(treemacs-define-expandable-node-type +my/commit-folder-group-node
  :closed-icon (+my/commit--group-icon (car item) nil)
  :open-icon (+my/commit--group-icon (car item) t)
  :label (+my/commit--group-label (car item) (cdr item))
  :key (car item)
  :children (+my/commit--folders (cdr item) +my/commit--repo)
  :child-type '+my/commit-folder-node
  :more-properties (list :+my/commit item)
  :double-click-action #'treemacs-TAB-action)

(treemacs-define-expandable-node-type +my/commit-folder-repo-node
  :closed-icon (concat (propertize "▸ " 'face '+my/commit-count))
  :open-icon (concat (propertize "▾ " 'face '+my/commit-count))
  :label (+my/commit--repo-label item)
  :key 'repo
  :children (+my/commit--groups item)
  :child-type '+my/commit-folder-group-node
  :more-properties (list :+my/commit item)
  :double-click-action #'treemacs-TAB-action)

(treemacs-define-variadic-entry-node-type +my/commit-folder-root
  :key '+my/commit-folder-root
  :children (and +my/commit--repo (list +my/commit--repo))
  :child-type '+my/commit-folder-repo-node)

;; ====== THE BUFFER ======

(define-minor-mode +my/commit-tree-mode
  "The commit panel's tree of changed files (config/commit.el, THE TREE)."
  :keymap +my/commit-tree-mode-map)

(defun +my/commit--buffer-name (root)
  (format " *commit: %s*" (file-name-nondirectory (directory-file-name root))))

(defun +my/commit-tree-buffer (&optional directory)
  "The tree of the changes of the repository DIRECTORY (`default-directory'
by default) is in, drawn anew: its buffer. An error outside a repository."
  (let* ((repo (or (+my/commit-read directory)
                   (user-error "Not in a git repository: %s" (or directory default-directory))))
         (root (+my/commit-repo-root repo))
         (buffer (seq-find (lambda (b) (equal (buffer-local-value '+my/commit--root b) root))
                           (buffer-list))))
    (if buffer
        (with-current-buffer buffer
          (+my/commit--redraw repo))
      (setq buffer (get-buffer-create (+my/commit--buffer-name root)))
      (with-current-buffer buffer
        (treemacs-initialize +my/commit-root
          :with-expand-depth 2          ; the repository and its groups open
          :and-do (progn
                    (setq default-directory root
                          +my/commit--root root
                          +my/commit--repo repo)
                    (setq-local window-size-fixed nil
                                treemacs--width-is-locked nil)
                    (+my/commit-tree-mode)))
        (if (gethash root +my/commit--folder-repos)
            (progn (setq +my/commit--by-folder t)
                   (+my/commit--redraw repo))  ; drawn as the folders' tree
          (run-hooks '+my/commit-tree-drawn-hook))))
    buffer))

(defun +my/commit--buttons ()
  "The tree's nodes, its buttons, in order."
  (let ((button (point-min)) buttons)
    (while (setq button (next-button button))
      (push button buttons))
    (nreverse buttons)))

(defun +my/commit--path-button (path)
  "The node at PATH (its keys from the top), or nil."
  (seq-find (lambda (button) (equal (treemacs-button-get button :path) path))
            (+my/commit--buttons)))

(defun +my/commit--closed ()
  "The paths of the repository's and groups' nodes drawn closed."
  (cl-loop for button in (+my/commit--buttons)
           for item = (treemacs-button-get button :+my/commit)
           when (and item (not (+my/commit-file-p item)) (treemacs-is-node-collapsed? button))
           collect (treemacs-button-get button :path)))

(defun +my/commit--redraw (repo)
  "Draw this buffer's tree again with REPO: everything open but what was
closed, point on its node (or its line), each window's view where it was.
\(Not `treemacs-update-node': it reopens no node of a tree of anything.)"
  (let* ((closed (+my/commit--closed))
         (path (ignore-errors (treemacs-button-get (treemacs-current-button) :path)))
         (line (line-number-at-pos))
         (starts (mapcar (lambda (window) (cons window (line-number-at-pos (window-start window))))
                         (get-buffer-window-list nil nil t))))
    (setq +my/commit--repo repo)
    (treemacs-with-writable-buffer
     (erase-buffer)
     (treemacs--reset-dom)
     (treemacs--render-extension (treemacs--ext-symbol-to-instance
                                  (if +my/commit--by-folder '+my/commit-folder-root '+my/commit-root))
                                 (if +my/commit--by-folder 3 2)))
    (dolist (closed-path closed)
      (when-let* ((button (+my/commit--path-button closed-path)))
        (goto-char button)
        (when (treemacs-is-node-expanded? button)
          (treemacs-collapse-extension-node))))
    (goto-char (point-min))
    (if-let* ((button (and path (+my/commit--path-button path))))
        (goto-char button)
      (forward-line (1- line)))
    (treemacs--evade-image)
    (pcase-dolist (`(,window . ,start) starts)
      (set-window-start window (save-excursion (goto-char (point-min))
                                               (forward-line (1- start))
                                               (point))
                        t)
      (set-window-point window (point))))
  (run-hooks '+my/commit-tree-drawn-hook))

(defun +my/commit-tree-toggle-folders ()
  "The files under their folders, or not: kept for the repository."
  (interactive)
  (unless +my/commit--root (user-error "Not in a commit tree"))
  (setq +my/commit--by-folder (not +my/commit--by-folder))
  (if +my/commit--by-folder
      (puthash +my/commit--root t +my/commit--folder-repos)
    (remhash +my/commit--root +my/commit--folder-repos))
  (+my/commit--redraw +my/commit--repo))

(defun +my/commit-tree-refresh ()
  "Read the repository's changes again and draw the tree with them."
  (interactive)
  (unless +my/commit--root (user-error "Not in a commit tree"))
  (+my/commit--redraw (+my/commit-read +my/commit--root)))

;; ====== AT POINT ======

(defun +my/commit--at (&optional pos)
  "The node at POS (point by default): (TYPE . ITEM), TYPE `file' (ITEM a
`+my/commit-file'), `group' ((GROUP . FILES)) or `repo' (a
`+my/commit-repo'); nil elsewhere."
  (save-excursion
    (when pos (goto-char pos))
    (when-let* ((button (ignore-errors (treemacs-current-button)))
                (item (treemacs-button-get button :+my/commit)))
      (cons (cond ((+my/commit-file-p item) 'file)
                  ((+my/commit-repo-p item) 'repo)
                  ((+my/commit-dir-p item) 'folder)
                  (t 'group))
            item))))

(defun +my/commit--files-at (&optional pos)
  "The files of the node at POS: a file's, a group's; nil for the repository."
  (pcase (+my/commit--at pos)
    (`(file . ,file) (list file))
    (`(folder . ,folder) (+my/commit-dir-files folder))
    (`(group . ,item) (cdr item))))

;; ====== STAGING ======

(defun +my/commit--paths (files)
  "FILES' paths, a renamed one's old path too (its removal goes with it)."
  (delete-dups (cl-loop for file in files
                        collect (+my/commit-file-path file)
                        when (+my/commit-file-old-path file) collect it)))

(defun +my/commit--after-change ()
  "Draw the tree again after git changed (Magit's own buffers it refreshes)."
  (when +my/commit--root
    (+my/commit-tree-refresh)))

(defun +my/commit--stage (files)
  "Stage FILES (`+my/commit-file's, staged ones left out): Magit's git add.
A conflicted file is marked resolved, asked first; a repository inside
isn't staged (Magit's status adds it as a submodule)."
  (let* ((default-directory +my/commit--root)
         (files (cl-remove-if (lambda (f) (eq (+my/commit-file-group f) 'staged)) files))
         (repos (cl-remove-if-not #'+my/commit-file-submodule
                                  (cl-remove-if-not (lambda (f) (eq (+my/commit-file-group f) 'untracked))
                                                    files)))
         (files (cl-set-difference files repos))
         (conflicts (cl-remove-if-not (lambda (f) (eq (+my/commit-file-group f) 'conflicted)) files)))
    (when repos
      (message "Not staged, a repository inside: %s (Magit's status adds it as a submodule)"
               (string-join (mapcar #'+my/commit-file-path repos) ", ")))
    (when (and conflicts
               (not (y-or-n-p (format "Mark %s resolved, as it is? "
                                      (if (cdr conflicts) (format "%d files" (length conflicts))
                                        (+my/commit-file-path (car conflicts)))))))
      (setq files (cl-set-difference files conflicts)))
    (when files
      (magit-stage-files (+my/commit--paths files))
      (+my/commit--after-change))))

(defun +my/commit--unstage (files)
  "Unstage FILES (`+my/commit-file's, only staged ones): Magit's."
  (let ((default-directory +my/commit--root)
        (files (cl-remove-if-not (lambda (f) (eq (+my/commit-file-group f) 'staged)) files)))
    (when files
      (magit-unstage-files (+my/commit--paths files))
      (+my/commit--after-change))))

(defun +my/commit-stage ()
  "Stage the file at point, or every file of the group at point."
  (interactive)
  (pcase (+my/commit--at)
    (`(file . ,file) (if (eq (+my/commit-file-group file) 'staged)
                         (user-error "Already staged")
                       (+my/commit--stage (list file))))
    (`(,(or 'group 'folder) . ,_)
     (let ((files (+my/commit--files-at)))
       (if (eq (+my/commit-file-group (car files)) 'staged)
           (user-error "Already staged")
         (+my/commit--stage files))))
    (_ (user-error "Not on a file, a folder or a group"))))

(defun +my/commit-unstage ()
  "Unstage the file at point, or every file of Staged."
  (interactive)
  (let ((files (+my/commit--files-at)))
    (unless files (user-error "Not on a file or a group"))
    (unless (seq-some (lambda (f) (eq (+my/commit-file-group f) 'staged)) files)
      (user-error "Not staged"))
    (+my/commit--unstage files)))

(defun +my/commit-toggle (&optional pos)
  "Stage what's at POS (point by default), or unstage it if it's staged:
a file, a group."
  (interactive)
  (let ((files (+my/commit--files-at pos)))
    (unless files (user-error "Not on a file or a group"))
    (save-excursion
      (when pos (goto-char pos))
      (if (eq (+my/commit-file-group (car files)) 'staged)
          (+my/commit--unstage files)
        (+my/commit--stage files)))))

(defun +my/commit-checkbox-click (event)
  "A click on a checkbox: stage or unstage its line."
  (interactive "e")
  (let* ((posn (event-start event))
         (window (posn-window posn)))
    (select-window window)
    (goto-char (posn-point posn))
    (+my/commit-toggle (point))))

;; ====== REVERTING ======

(defun +my/commit--trash (path)
  "Delete PATH (relative to the root), to the trash if Emacs's setting says."
  (let ((file (expand-file-name path +my/commit--root)))
    (when (file-exists-p file)
      (delete-file file delete-by-moving-to-trash))))

(defun +my/commit--revert-file (file)
  "Put FILE (a `+my/commit-file') back as it was: untracked, deleted; not
staged, as the index has it; staged, as HEAD has it (its unstaged changes
too). Magit's git calls."
  (let ((path (+my/commit-file-path file))
        (old (+my/commit-file-old-path file)))
    (pcase (list (+my/commit-file-group file) (+my/commit-file-state file))
      (`(untracked ,_) (+my/commit--trash path))
      (`(conflicted ,_) (user-error "%s is in conflict: e resolves it" path))
      ;; An intent to add (git add -N): forgotten, and the file deleted.
      (`(unstaged ,(or 'added 'renamed 'copied))
       (magit-run-git "rm" "--cached" "-q" "--" path)
       (+my/commit--trash path))
      (`(unstaged ,_) (magit-run-git "checkout" "--" path))
      (`(staged ,(or 'added 'copied))
       (magit-run-git "rm" "--cached" "-q" "-f" "--" path)
       (+my/commit--trash path))
      (`(staged renamed)
       (magit-run-git "reset" "-q" "--" old path)
       (magit-run-git "checkout" "HEAD" "--" old)
       (+my/commit--trash path))
      (`(staged ,_) (magit-run-git "checkout" "HEAD" "--" path)))))

(defun +my/commit-revert ()
  "Revert the file at point, or every file of the group at point, asked
first: an untracked file deleted; a change not staged undone; a staged file
back to HEAD's, its unstaged changes too."
  (interactive)
  (let* ((files (or (+my/commit--files-at) (user-error "Not on a file or a group")))
         (group (+my/commit-file-group (car files)))
         (what (if (cdr files) (format "%d files" (length files)) (+my/commit-file-path (car files)))))
    (when (eq group 'conflicted)
      (user-error "In conflict: e resolves a file"))
    (when (y-or-n-p (pcase group
                      ('untracked (format "Delete %s? " what))
                      ('staged (format "Revert %s to its last commit, staged and unstaged changes? " what))
                      (_ (format "Revert %s's unstaged changes? " what))))
      (let ((default-directory +my/commit--root))
        (dolist (file files)
          (+my/commit--revert-file file)))
      (+my/commit--after-change))))

;; ====== OPENING ======

(defun +my/commit--files-window ()
  "The window a file opened from the tree goes in: the one last used that
isn't a side panel, the tree's or another's."
  (car (sort (seq-remove (lambda (w) (or (window-parameter w 'window-side)
                                         (window-dedicated-p w)
                                         (eq w (selected-window))))
                         (window-list nil 'nomini))
             (lambda (a b) (> (window-use-time a) (window-use-time b))))))

(defun +my/commit--to-files-window ()
  "Select the window files go in (`+my/commit--files-window'), else the one
last used but the tree's."
  (select-window (or (+my/commit--files-window) (get-mru-window nil nil t))))

(defun +my/commit-open-at-point (&optional _arg)
  "Magit's diff of the file at point, in the window files go in: its
changes not staged, or in Staged its staged ones (a rename's old name with
it); Magit's keys there. An untracked file: the file itself."
  (interactive)
  (pcase (+my/commit--at)
    (`(file . ,file)
     (let ((root +my/commit--root)
           (path (+my/commit-file-path file))
           (old (+my/commit-file-old-path file)))
       (+my/commit--to-files-window)
       ;; In the files window's buffer now: Magit diffs the tree's repository,
       ;; in that window (as config/git.el's Magit does, whatever its own
       ;; setting).
       (let ((default-directory root)
             (magit-display-buffer-function
              (lambda (buffer) (display-buffer buffer '(display-buffer-same-window)))))
         (pcase (+my/commit-file-group file)
           ('untracked (find-file (expand-file-name path root)))
           ('staged (magit-diff-staged nil (car (magit-diff-arguments 'magit-diff-mode))
                                       (delq nil (list path old))))
           (_ (magit-diff-unstaged (car (magit-diff-arguments 'magit-diff-mode)) (list path)))))))
    (`(,(or 'group 'repo 'folder) . ,_) (treemacs-TAB-action))))

(defun +my/commit-merge-at-point ()
  "Resolve the conflicted file at point in three panes (config/merge.el)."
  (interactive)
  (pcase (+my/commit--at)
    (`(file . ,(and file (guard (eq (+my/commit-file-group file) 'conflicted))))
     (let ((default-directory +my/commit--root))
       (when-let* ((window (+my/commit--files-window)))
         (select-window window))
       (+my/merge (+my/commit-file-path file))))
    (_ (user-error "Not on a file in conflict"))))
