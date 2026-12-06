;;; tests/unit/test-commit-tree.el -*- lexical-binding: t; -*-
;; config/commit/tree.el: the changed files as a tree, in treemacs. Real
;; treemacs (treemacs-treelib) and real git in a temp repository: the tree
;; drawn (the repository, its groups and their files, checkboxes, counts);
;; s / u on a file and a group, a click on a checkbox; x on each kind of
;; file, asked first; drawn again with what's closed kept closed and point
;; on its node; RET opening Magit's diff of a file where files go (its
;; staged one from Staged, an untracked file itself); e on a conflict.

(load (expand-file-name "../helper-commit" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(setq treemacs-persist-file (+test-tmp-file "treemacs/persist")
      treemacs-last-error-persist-file (+test-tmp-file "treemacs/last-error"))

(defmacro +test-commit-tree (&rest body)
  "BODY in a temp repository with changes of each kind, its tree's buffer
`tree' made (not shown); questions answered yes; files deleted, not
trashed; one window on *scratch* before and after."
  (declare (indent 0))
  `(+test-with-reset
     (+test-commit-with-repo
       (+test-commit-write "a.txt" (+test-commit-lines 3))
       (+test-commit-write "b.txt" (+test-commit-lines 3))
       (+test-commit-write "c.txt" (+test-commit-lines 3))
       (+test-commit-git "add" ".")
       (+test-commit-git "commit" "-qm" "one")
       (+test-commit-write "a.txt" (concat (+test-commit-lines 3) "four\n")) ; unstaged
       (+test-commit-write "b.txt" "changed\n")                             ; staged
       (+test-commit-git "add" "b.txt")
       (+test-commit-write "dir/new.txt" "n\n")                             ; untracked
       (let ((tree (+my/commit-tree-buffer))
             (delete-by-moving-to-trash nil))
         (unwind-protect
             (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t)))
               (with-current-buffer tree ,@body))
           (kill-buffer tree))))))

(defun +test-commit-tree-lines ()
  "The tree's lines as shown: text without what's invisible, trimmed."
  (let (lines)
    (save-excursion
      (goto-char (point-min))
      (while (not (eobp))
        (let ((line (string-trim (+test-commit-tree--visible (line-beginning-position) (line-end-position)))))
          (unless (string-empty-p line) (push line lines)))
        (forward-line 1)))
    (nreverse lines)))

(defun +test-commit-tree--visible (start end)
  "The text from START to END without its invisible parts, its spaces (the
counts' alignment, a terminal's icon) one each."
  (let ((text ""))
    (while (< start end)
      (let ((next (next-single-char-property-change start 'invisible nil end)))
        (unless (invisible-p start)
          (setq text (concat text (buffer-substring-no-properties start next))))
        (setq start next)))
    (replace-regexp-in-string "  +" " " text)))

(defun +test-commit-tree-goto (text)
  "Point on the tree's line showing TEXT (a file's or a group's name)."
  (goto-char (point-min))
  (unless (re-search-forward (concat "\\_<" (regexp-quote text) "\\_>") nil t)
    (error "No line %s in: %S" text (+test-commit-tree-lines)))
  (beginning-of-line)
  (treemacs--evade-image))

(defun +test-commit-tree-status ()
  "git status --porcelain's lines."
  (split-string (+test-commit-git "status" "--porcelain") "\n" t))

;; ====== DRAWN ======

(ert-deftest commit-tree/drawn ()
  (+test-commit-tree
    (should (derived-mode-p 'treemacs-mode))
    (should +my/commit-tree-mode)
    (should (equal (+test-commit-tree-lines)
                   (list (format "▾ %s main" (file-name-nondirectory (directory-file-name default-directory)))
                         "▾ [x] Staged 1 +1 −3"
                         "[x] b.txt +1 −3"
                         "▾ [ ] Unstaged 1 +1"
                         "[ ] a.txt +1"
                         "▾ [ ] Untracked 1 +1"
                         "[ ] new.txt dir +1")))
    (+test-commit-tree-goto "a.txt")
    (pcase-let ((`(,type . ,file) (+my/commit--at)))
      (should (eq type 'file))
      (should (equal (+my/commit-file-path file) "a.txt")))
    (+test-commit-tree-goto "Untracked")
    (should (eq (car (+my/commit--at)) 'group))
    ;; The checkbox clicks.
    (goto-char (point-min))
    (let ((box (text-property-search-forward '+my/commit-checkbox t t)))
      (should box)
      (should (eq (lookup-key (get-text-property (prop-match-beginning box) 'keymap) [mouse-1])
                  #'+my/commit-checkbox-click)))))

(ert-deftest commit-tree/nothing-to-commit ()
  (+test-with-reset
    (+test-commit-with-repo
      (+test-commit-write "a.txt" "a\n")
      (+test-commit-git "add" ".")
      (+test-commit-git "commit" "-qm" "one")
      (let ((tree (+my/commit-tree-buffer)))
        (unwind-protect
            (with-current-buffer tree
              (should (string-match-p "main nothing to commit\\'" (car (+test-commit-tree-lines))))
              (should (= (length (+test-commit-tree-lines)) 1)))
          (kill-buffer tree))))))

(ert-deftest commit-tree/one-buffer-per-repository ()
  (+test-commit-tree
    (should (eq (+my/commit-tree-buffer) tree))
    (should (equal (buffer-name tree)
                   (format " *commit: %s*" (file-name-nondirectory (directory-file-name default-directory)))))
    (let ((default-directory (file-name-as-directory (make-temp-file (+test-tmp-file "commit-none-") t))))
      (should-error (+my/commit-tree-buffer) :type 'user-error))))

;; ====== STAGING ======

(ert-deftest commit-tree/stage-and-unstage-a-file ()
  (+test-commit-tree
    (+test-commit-tree-goto "a.txt")
    (+my/commit-stage)
    (should (member "M  a.txt" (+test-commit-tree-status)))
    (should (member "[x] a.txt +1" (+test-commit-tree-lines)))
    (+test-commit-tree-goto "b.txt")
    (+my/commit-unstage)
    (should (member " M b.txt" (+test-commit-tree-status)))
    (should (member "[ ] b.txt +1 −3" (+test-commit-tree-lines)))
    (+test-commit-tree-goto "a.txt")
    (should-error (+my/commit-stage) :type 'user-error)))

(ert-deftest commit-tree/stage-and-unstage-a-group ()
  (+test-commit-tree
    (+test-commit-tree-goto "Untracked")
    (+my/commit-stage)
    (should (member "A  dir/new.txt" (+test-commit-tree-status)))
    (should-not (seq-some (lambda (l) (string-match-p "Untracked" l)) (+test-commit-tree-lines)))
    (+test-commit-tree-goto "Staged")
    (+my/commit-unstage)
    (should (equal (sort (+test-commit-tree-status) #'string<)
                   '(" M a.txt" " M b.txt" "?? dir/")))))

(ert-deftest commit-tree/checkbox-click ()
  (+test-commit-tree
    (switch-to-buffer tree)
    (+test-commit-tree-goto "a.txt")
    (let* ((box (save-excursion (text-property-search-forward '+my/commit-checkbox t t)))
           (pos (prop-match-beginning box)))
      (goto-char (point-min))
      (+my/commit-checkbox-click (list 'mouse-1 (list (selected-window) pos '(0 . 0) 0)))
      (should (member "M  a.txt" (+test-commit-tree-status))))))

;; ====== REVERTING ======

(ert-deftest commit-tree/revert ()
  (+test-commit-tree
    (+test-commit-git "mv" "c.txt" "renamed.txt")
    (+test-commit-write "added.txt" "x\n")
    (+test-commit-git "add" "added.txt")
    (+my/commit-tree-refresh)
    ;; Not staged: as the index has it.
    (+test-commit-tree-goto "a.txt")
    (+my/commit-revert)
    (should (equal (+test-commit-read "a.txt") (+test-commit-lines 3)))
    ;; Untracked: deleted.
    (+test-commit-tree-goto "new.txt")
    (+my/commit-revert)
    (should-not (file-exists-p "dir/new.txt"))
    ;; Staged: back to HEAD's; a new file gone; a rename undone.
    (+test-commit-tree-goto "b.txt")
    (+my/commit-revert)
    (should (equal (+test-commit-read "b.txt") (+test-commit-lines 3)))
    (+test-commit-tree-goto "added.txt")
    (+my/commit-revert)
    (should-not (file-exists-p "added.txt"))
    (+test-commit-tree-goto "renamed.txt")
    (+my/commit-revert)
    (should (file-exists-p "c.txt"))
    (should-not (file-exists-p "renamed.txt"))
    (should-not (+test-commit-tree-status))
    (should (string-match-p "nothing to commit" (car (+test-commit-tree-lines))))))

(ert-deftest commit-tree/revert-asks-first ()
  (+test-commit-tree
    (+test-commit-tree-goto "a.txt")
    (let ((asked nil))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (prompt) (setq asked prompt) nil)))
        (+my/commit-revert))
      (should (equal asked "Revert a.txt's unstaged changes? ")))
    (should (member " M a.txt" (+test-commit-tree-status)))))

;; ====== DRAWN AGAIN ======

(ert-deftest commit-tree/drawn-again-keeps-what-s-closed-and-point ()
  (+test-commit-tree
    (+test-commit-tree-goto "Untracked")
    (treemacs-TAB-action)
    (should-not (member "[ ] new.txt dir +1" (+test-commit-tree-lines)))
    (+test-commit-write "z.txt" "z\n")
    (+test-commit-tree-goto "a.txt")
    (+my/commit-tree-refresh)
    (should (equal (+my/commit-file-path (cdr (+my/commit--at))) "a.txt"))
    (should (member "▸ [ ] Untracked 2 +2" (+test-commit-tree-lines)))
    (should-not (member "[ ] z.txt +1" (+test-commit-tree-lines)))))

;; ====== OPENING ======

(defun +test-commit-tree-open (tree name)
  "RET on NAME in TREE, shown in a side window beside a files window: the
files window's buffer after it."
  (let ((files-window (selected-window)))
    (switch-to-buffer (get-buffer-create "*commit-test-files*"))
    (select-window (display-buffer-in-side-window tree '((side . left))))
    (+test-commit-tree-goto name)
    (+my/commit-open-at-point)
    (should (eq (selected-window) files-window))
    (window-buffer files-window)))

(ert-deftest commit-tree/open-a-file-in-magit-s-diff ()
  "RET: Magit's diff of the file where files go: its unstaged changes;
from Staged its staged ones; an untracked file itself."
  (+test-commit-tree
    (with-current-buffer (+test-commit-tree-open tree "a.txt")
      (should (derived-mode-p 'magit-diff-mode))
      (should (eq magit-buffer-diff-type 'unstaged))
      (should (equal magit-buffer-diff-files '("a.txt")))
      (should (string-match-p "^\\+four$" (buffer-substring-no-properties (point-min) (point-max)))))
    (with-current-buffer tree
      (with-current-buffer (+test-commit-tree-open tree "b.txt")
        (should (derived-mode-p 'magit-diff-mode))
        (should (eq magit-buffer-diff-type 'staged))
        (should (equal magit-buffer-diff-files '("b.txt")))))
    (let ((expected (expand-file-name "dir/new.txt" (file-truename default-directory))))
      (with-current-buffer tree
        (should (equal (buffer-file-name (+test-commit-tree-open tree "new.txt")) expected))))))

(ert-deftest commit-tree/open-a-deleted-file ()
  (+test-commit-tree
    (delete-file "c.txt")
    (+my/commit-tree-refresh)
    (with-current-buffer (+test-commit-tree-open tree "c.txt")
      (should (derived-mode-p 'magit-diff-mode))
      (should (string-match-p "^-line1$" (buffer-substring-no-properties (point-min) (point-max)))))))

(ert-deftest commit-tree/merge-a-conflict ()
  (+test-with-reset
    (+test-commit-with-repo
      (+test-commit-write "f.txt" "base\n")
      (+test-commit-git "add" ".")
      (+test-commit-git "commit" "-qm" "base")
      (+test-commit-git "checkout" "-qb" "feature")
      (+test-commit-write "f.txt" "theirs\n")
      (+test-commit-git "commit" "-qam" "theirs")
      (+test-commit-git "checkout" "-q" "main")
      (+test-commit-write "f.txt" "yours\n")
      (+test-commit-git "commit" "-qam" "yours")
      (with-temp-buffer (call-process "git" nil t nil "merge" "-q" "feature"))
      (let ((tree (+my/commit-tree-buffer))
            (merged nil))
        (unwind-protect
            (with-current-buffer tree
              (should (member "▾ Conflicts 1" (+test-commit-tree-lines)))
              (should (member "f.txt" (+test-commit-tree-lines)))
              (cl-letf (((symbol-function '+my/merge) (lambda (file) (setq merged file))))
                (+test-commit-tree-goto "f.txt")
                (+my/commit-merge-at-point))
              (should (equal merged "f.txt")))
          (kill-buffer tree))))))

(ert-deftest commit-tree/keys ()
  (dolist (binding '(("s" . +my/commit-stage) ("u" . +my/commit-unstage) ("x" . +my/commit-revert)
                     ("e" . +my/commit-merge-at-point) ("g" . +my/commit-tree-refresh)))
    (should (eq (lookup-key +my/commit-tree-mode-map (kbd (car binding))) (cdr binding)))))

;; ====== BY FOLDER ======

(ert-deftest commit-tree/by-folder ()
  "F: the files under their folders (the top's under the repository's
name), kept for the repository; s on a folder stages its files; F again:
flat."
  (+test-commit-tree
    (+test-commit-write "dir/other.txt" "o\n")
    (+my/commit-tree-refresh)
    (+my/commit-tree-toggle-folders)
    (should +my/commit--by-folder)
    (let ((name (file-name-nondirectory (directory-file-name default-directory))))
      (should (equal (+test-commit-tree-lines)
                     (list (format "▾ %s main" name)
                           "▾ [x] Staged 1 +1 −3"
                           (format "[x] %s 1 +1 −3" name)
                           "[x] b.txt +1 −3"
                           "▾ [ ] Unstaged 1 +1"
                           (format "[ ] %s 1 +1" name)
                           "[ ] a.txt +1"
                           "▾ [ ] Untracked 2 +2"
                           "[ ] dir 2 +2"
                           "[ ] new.txt +1"
                           "[ ] other.txt +1"))))
    ;; s on a folder: its files.
    (+test-commit-tree-goto "dir")
    (should (eq (car (+my/commit--at)) 'folder))
    (+my/commit-stage)
    (should (member "A  dir/new.txt" (+test-commit-tree-status)))
    (should (member "A  dir/other.txt" (+test-commit-tree-status)))
    ;; Kept for the repository: a tree drawn again, or made anew.
    (let ((root default-directory))
      (kill-buffer tree)
      (setq tree (+my/commit-tree-buffer root)))
    (with-current-buffer tree
      (should +my/commit--by-folder)
      (+my/commit-tree-toggle-folders)
      (should-not +my/commit--by-folder)
      (should (member "[x] new.txt dir +1" (+test-commit-tree-lines))))))
