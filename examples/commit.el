;;; $DOOMDIR/examples/commit.el -*- lexical-binding: t; -*-
;; Example: the commit panel (config/commit.el, docs/git.md). M-x
;; +my/example-commit (or M-x +my/example, commit) makes a Git repository in
;; the temp folder with changes of each kind: config/git/magit.el staged in
;; part (one change staged, two not), docs/commit.md new and staged,
;; config/merge/panes.el changed, old-notes.el deleted, config/commit.el new
;; and untracked. It opens the panel in the sidebar's place, and Magit's diff
;; of magit.el. Try anything: s / u and the checkboxes in the tree, RET on a
;; file for its diff (Magit's keys there: s / u / x on a hunk), a message and
;; Commit. The repository is deleted once magit.el is closed, the panel and
;; Magit's buffers with it.

;; ====== VARIABLES ======

(defconst +my/example-commit--magit-head ";;; magit.el -*- lexical-binding: t; -*-

(after! magit
  ;; Magit opens in the window you're in.
  (setq magit-display-buffer-function #'magit-display-buffer-traditional)
  (setq magit-bury-buffer-function #'magit-restore-window-configuration))

(defun +my/magit-todos-h ()
  \"Show the repository's TODOs in its status.\"
  (magit-todos-mode 1))

(add-hook 'magit-mode-hook #'+my/magit-todos-h)
"
  "config/git/magit.el as committed.")

(defconst +my/example-commit--magit-staged ";;; magit.el -*- lexical-binding: t; -*-

(after! magit
  ;; Magit opens in the window you're in.
  (setq magit-display-buffer-function
        #'magit-display-buffer-same-window-except-diff-v1)
  (setq magit-bury-buffer-function #'magit-restore-window-configuration))

(defun +my/magit-todos-h ()
  \"Show the repository's TODOs in its status.\"
  (magit-todos-mode 1))

(add-hook 'magit-mode-hook #'+my/magit-todos-h)
"
  "config/git/magit.el as staged: its first change.")

(defconst +my/example-commit--magit-now ";;; magit.el -*- lexical-binding: t; -*-

(after! magit
  ;; Magit opens in the window you're in.
  (setq magit-display-buffer-function
        #'magit-display-buffer-same-window-except-diff-v1)
  (setq magit-bury-buffer-function #'magit-restore-window-configuration))

(defun +my/magit-todos-h ()
  \"Show the repository's TODOs in its status.\"
  (when (+my/project-p)
    (magit-todos-mode 1)))

(add-hook 'magit-mode-hook #'+my/magit-todos-h)
(setq magit-diff-refine-hunk 'all)
"
  "config/git/magit.el as it is: two more changes, not staged.")

(defconst +my/example-commit--panes-head ";;; panes.el -*- lexical-binding: t; -*-

(defun +my/merge--width ()
  \"The panes' width.\"
  (/ (frame-width) 3))
"
  "config/merge/panes.el as committed.")

(defconst +my/example-commit--panes-now ";;; panes.el -*- lexical-binding: t; -*-

(defun +my/merge--width ()
  \"The panes' width, at least 40 columns.\"
  (max 40 (/ (frame-width) 3)))

(defun +my/merge--height ()
  \"The panes' height.\"
  (frame-height))
"
  "config/merge/panes.el as it is.")

(defconst +my/example-commit--message
  "Commit example: s / u stage in the tree, RET a file's diff (Magit's keys there)"
  "What the example says first.")

;; ====== CODE ======

(defun +my/example-commit--git (&rest args)
  "Run git with ARGS in the current folder, as no one in particular (not
your name, hooks or signing): an error if it fails."
  (let ((process-environment (append '("GIT_EDITOR=true" "GIT_TERMINAL_PROMPT=0")
                                     process-environment)))
    (unless (zerop (apply #'call-process "git" nil nil nil
                          "-c" "user.name=Example" "-c" "user.email=example@example.invalid"
                          "-c" "commit.gpgsign=false" "-c" "core.hooksPath=/dev/null"
                          "-c" "init.defaultBranch=main"
                          args))
      (error "Example: git %s failed" (string-join args " ")))))

(defun +my/example-commit--repo ()
  "A new repository in the temp folder with its changes (see above); its
folder."
  (let ((default-directory (+my/example-folder "commit")))
    (+my/example-commit--git "init" "-q")
    ;; The repository's own settings, for the commits made from the panel.
    (+my/example-commit--git "config" "user.name" "Example")
    (+my/example-commit--git "config" "user.email" "example@example.invalid")
    (+my/example-commit--git "config" "commit.gpgsign" "false")
    (+my/example-commit--git "config" "core.hooksPath" "/dev/null")
    (+my/example-write default-directory "config/git/magit.el" +my/example-commit--magit-head)
    (+my/example-write default-directory "config/merge/panes.el" +my/example-commit--panes-head)
    (+my/example-write default-directory "old-notes.el" ";;; old-notes.el\n\n;; Notes, moved to the docs.\n")
    (+my/example-commit--git "add" ".")
    (+my/example-commit--git "commit" "-qm" "Magit and the merge's panes")
    (+my/example-write default-directory "config/git/magit.el" +my/example-commit--magit-staged)
    (+my/example-write default-directory "docs/commit.md" "# Committing\n\nThe panel, in the sidebar's place.\n")
    (+my/example-commit--git "add" "config/git/magit.el" "docs/commit.md")
    (+my/example-write default-directory "config/git/magit.el" +my/example-commit--magit-now)
    (+my/example-write default-directory "config/merge/panes.el" +my/example-commit--panes-now)
    (delete-file "old-notes.el")
    (+my/example-write default-directory "config/commit.el" ";;; commit.el\n\n(defvar +my/commit-panel t)\n")
    default-directory))

(defun +my/example-commit--close (root)
  "The example's repository ROOT gone: its panel closed, its buffers and
Magit's on it too."
  (dolist (buffer (buffer-list))
    (when (or (equal (buffer-local-value '+my/commit--root buffer) root)
              (equal (buffer-local-value '+my/commit--message-root buffer) root)
              (and (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'magit-mode)
                   (string-prefix-p root (expand-file-name (buffer-local-value 'default-directory buffer)))))
      (dolist (window (get-buffer-window-list buffer nil t))
        (let ((ignore-window-parameters t))
          (ignore-errors (delete-window window))))
      (kill-buffer buffer))))

(defun +my/example-commit ()
  "Example: the commit panel, on a temp repository (deleted once its files
are closed). See examples/commit.el."
  (interactive)
  (let* ((root (+my/example-commit--repo))
         (default-directory root))
    (require 'magit)                    ; the panel's parts load with it
    (+my/example-alone)
    (let ((file (find-file (expand-file-name "config/git/magit.el" root))))
      (+my/commit)
      (+my/commit-open-at-point)        ; Magit's diff of magit.el
      (+my/example-delete-when-closed root (list file)
                                      (lambda () (+my/example-commit--close root))))
    (message "%s" +my/example-commit--message)))

(provide 'example-commit)
