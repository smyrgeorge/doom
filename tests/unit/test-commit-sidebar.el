;;; tests/unit/test-commit-sidebar.el -*- lexical-binding: t; -*-
;; config/commit/sidebar.el: the commit tree in the sidebar's place. With the
;; sidebar's own config (config/treemacs.el) loaded: SPC o g opens it in the
;; project tree's window (the same window, its width) or where the sidebar
;; goes, selected, on the file it was pressed in; again there, the project
;; tree back; q closes it; treemacs opening its sidebar meanwhile takes its
;; place; it follows the repository of the window you're in; the title
;; (the repository's line, its own line hidden); copying the file and its
;; path; the sidebar's width code sees its window.

(let ((build (file-name-directory
              (directory-file-name (file-name-directory (locate-library "treemacs"))))))
  (dolist (package '("treemacs" "persp-mode" "winum"))
    (load (expand-file-name (format "%s/%s-autoloads" package package) build) t t)))

(setq treemacs-persist-file (+test-tmp-file "treemacs/persist")
      treemacs-last-error-persist-file (+test-tmp-file "treemacs/last-error"))

(+test-load "config/treemacs")
(when (timerp +my/treemacs--git-poll-timer)
  (cancel-timer +my/treemacs--git-poll-timer))

(load (expand-file-name "../helper-commit" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-commit-sidebar (&rest body)
  "BODY in a temp repository with a.txt changed and b.txt staged, a.txt
shown in the only window; the commit trees killed after."
  (declare (indent 0))
  `(+test-with-reset
     (+test-commit-with-repo
       (+test-commit-write "a.txt" "a\n")
       (+test-commit-write "b.txt" "b\n")
       (+test-commit-git "add" ".")
       (+test-commit-git "commit" "-qm" "one")
       (+test-commit-write "a.txt" "A\n")
       (+test-commit-write "b.txt" "B\n")
       (+test-commit-git "add" "b.txt")
       (find-file "a.txt")
       (unwind-protect (progn ,@body)
         (dolist (buffer (buffer-list))
           (when (buffer-local-value '+my/commit-tree-mode buffer)
             (kill-buffer buffer)))))))

(defun +test-commit-sidebar-project ()
  "A stand-in project tree: a treemacs-mode buffer named as treemacs's, in
a dedicated side window on the left, 30 columns wide. That window."
  (let ((buffer (get-buffer-create (concat treemacs-buffer-name-prefix "Test*"))))
    (with-current-buffer buffer
      (let ((treemacs--in-this-buffer t)) (treemacs-mode)))
    (display-buffer-in-side-window buffer '((side . left) (slot . -1) (window-width . 30) (dedicated . t)))))

(defun +test-commit-sidebar-at ()
  "The path of the file at point in the commit tree."
  (+my/commit-file-path (cdr (+my/commit--at))))

;; ====== SPC o g ======

(ert-deftest commit-sidebar/key ()
  (should (eq (lookup-key doom-leader-map (kbd "o g")) #'+my/commit))
  (dolist (binding '(("q" . +my/commit-quit) ("s-c" . +my/commit-copy-file) ("M-s-c" . +my/commit-copy-path)))
    (should (eq (lookup-key +my/commit-tree-mode-map (kbd (car binding))) (cdr binding)))))

(ert-deftest commit-sidebar/opens-where-the-sidebar-goes ()
  (+test-commit-sidebar
    (let ((file-window (selected-window)))
      (+my/commit)
      (let ((window (selected-window)))
        (should-not (eq window file-window))
        (should (eq (window-parameter window 'window-side) 'left))
        (should (window-parameter window '+my/sidebar))
        (should (window-dedicated-p window))
        (should (buffer-local-value '+my/commit-tree-mode (window-buffer window)))
        ;; On the file it was pressed in: its unstaged change.
        (should (equal (+test-commit-sidebar-at) "a.txt"))
        (should (eq (+my/commit-file-group (cdr (+my/commit--at))) 'unstaged))
        ;; The width code sees it as the sidebar.
        (should (eq (+my/treemacs--sidebar-window (selected-frame)) window))
        ;; Fitted to the tree: its widest line, at most half the frame, at
        ;; least the project tree's width.
        (should (= (window-total-width window)
                   (max (+my/treemacs--width-in (selected-frame))
                        (min (+my/commit--natural-width window) (/ (frame-width) 2)))))
        ;; q: the project tree in its place, as SPC o p opens it (here,
        ;; with no project tree before: treemacs asked for it).
        (let ((asked nil))
          (cl-letf (((symbol-function 'treemacs-select-window) (lambda () (setq asked t))))
            (+my/commit-quit))
          (should asked))
        (should-not (window-live-p window))
        (should-not (+my/commit--sidebar-window))))))

(ert-deftest commit-sidebar/in-the-project-tree-s-window-and-back ()
  (+test-commit-sidebar
    (let* ((project-window (+test-commit-sidebar-project))
           (project (window-buffer project-window))
           (width (window-total-width project-window)))
      (ignore width)
      (+my/commit)
      (should (eq (selected-window) project-window))
      (should (buffer-local-value '+my/commit-tree-mode (window-buffer project-window)))
      ;; Fitted to the tree, at least the project tree's width.
      (should (= (window-total-width project-window)
                 (max (+my/treemacs--width-in (selected-frame))
                      (min (+my/commit--natural-width project-window) (/ (frame-width) 2)))))
      (should (window-dedicated-p project-window))
      ;; Again, selected: the project tree back, in the same window, at its
      ;; width; and q does the same.
      (+my/commit)
      (should (eq (window-buffer project-window) project))
      (should (eq (selected-window) project-window))
      (should (window-dedicated-p project-window))
      (should (= (window-total-width project-window) (+my/treemacs--width-in (selected-frame))))
      (should-not (+my/commit--sidebar-window))
      (+my/commit)
      (+my/commit-quit)
      (should (eq (window-buffer project-window) project)))))

(ert-deftest commit-sidebar/widens-the-project-tree-only ()
  "In the project tree's window: a tree that fits in its width keeps it; a
wider one widens it to fit. q: the project tree's width back."
  (+test-commit-sidebar
    (let* ((project-window (+test-commit-sidebar-project))
           (+my/treemacs--width-set-at 1)   ; `treemacs-width' as it is
           (natural (progn (+my/commit)
                           (prog1 (+my/commit--natural-width project-window)
                             (+my/commit-quit)))))
      (should (<= natural (/ (frame-width) 2)))
      (dolist (case `((,(+ natural 6) . ,(+ natural 6))     ; fits: kept
                      (,(- natural 6) . ,natural)))         ; too narrow: widened
        (let ((treemacs-width (car case)))
          (+my/treemacs--set-window-width project-window (car case))
          (should (= (window-total-width project-window) (car case)))
          (+my/commit)
          (should (= (window-total-width project-window) (cdr case)))
          (+my/commit-quit)
          (should (= (window-total-width project-window) (car case))))))))

(ert-deftest commit-sidebar/not-selected-selects-it ()
  (+test-commit-sidebar
    (+my/commit)
    (let ((window (selected-window)))
      (select-window (+my/commit--files-window))
      (+my/commit)
      (should (eq (selected-window) window))
      (should (+my/commit--sidebar-window)))))

(ert-deftest commit-sidebar/from-the-project-tree-on-the-file-shown ()
  "Pressed in the project tree (a side window): for the file where files go."
  (+test-commit-sidebar
    (let ((project-window (+test-commit-sidebar-project)))
      (select-window project-window)
      (+my/commit)
      (should (equal (+test-commit-sidebar-at) "a.txt")))))

(ert-deftest commit-sidebar/treemacs-takes-its-place ()
  "SPC o p while the commit tree is in the sidebar's place: treemacs's
window then, not a second sidebar."
  (+test-commit-sidebar
    (+my/commit)
    (should (+my/commit--sidebar-window))
    (should (advice-member-p #'+my/commit-project-tree-instead-a #'treemacs--popup-window))
    (+my/commit-project-tree-instead-a)
    (should-not (+my/commit--sidebar-window))))

;; ====== FOLLOWING ======

(ert-deftest commit-sidebar/follows-the-repository ()
  (+test-commit-sidebar
    (let ((other (file-name-as-directory (make-temp-file (+test-tmp-file "commit-other-") t))))
      (let ((default-directory other))
        (+test-commit-git "init" "-q")
        (+test-commit-write "o.txt" "o\n"))
      (+my/commit)
      (let ((sidebar (selected-window)))
        (select-window (+my/commit--files-window))
        (find-file (expand-file-name "o.txt" other))
        (+my/commit--follow)
        (with-current-buffer (window-buffer sidebar)
          (should (equal +my/commit--root (file-truename other)))
          (should (member "[ ] o.txt +1"
                          (mapcar (lambda (l) (replace-regexp-in-string "  +" " " (string-trim l)))
                                  (split-string (buffer-substring-no-properties (point-min) (point-max)) "\n")))))
        ;; The same repository again: nothing read.
        (cl-letf (((symbol-function '+my/commit-tree-buffer) (lambda (&rest _) (error "Read again"))))
          (+my/commit--follow))))))

;; ====== THE TITLE ======

(ert-deftest commit-sidebar/title ()
  (+test-commit-sidebar
    (let ((+my/treemacs-sticky-title t))
      (+my/commit)
      (should (equal header-line-format '(:eval (+my/commit--title))))
      (let ((title (substring-no-properties (+my/commit--title))))
        (should (string-match-p (concat (regexp-quote (file-name-nondirectory (directory-file-name default-directory)))
                                        "  main\\'")
                                title)))
      ;; The tree's own repository line hidden; point never there.
      (should (overlayp +my/commit--title-overlay))
      (goto-char (point-min))
      (+my/commit--off-title-h)
      (should (>= (point) (overlay-end +my/commit--title-overlay)))
      ;; Drawn again: hidden still.
      (+my/commit-tree-refresh)
      (should (overlay-buffer +my/commit--title-overlay))
      (should (invisible-p (overlay-start +my/commit--title-overlay))))))

(ert-deftest commit-sidebar/no-title-without-the-sidebar-s ()
  (+test-commit-sidebar
    (let ((+my/treemacs-sticky-title nil))
      (+my/commit)
      (should-not header-line-format)
      (should-not +my/commit--title-overlay))))

;; ====== COPYING ======

(ert-deftest commit-sidebar/copy ()
  (+test-commit-sidebar
    (+my/commit)
    (let ((copied nil))
      (cl-letf (((symbol-function '+my/os-copy-file) (lambda (file) (setq copied file))))
        (+my/commit-copy-file))
      (should (equal copied (expand-file-name "a.txt" (file-truename default-directory)))))
    (+my/commit-copy-path)
    (should (equal (current-kill 0) (expand-file-name "a.txt" (file-truename default-directory))))))

(ert-deftest commit-sidebar/a-line-s-width-its-tabs-as-the-tree-draws-them ()
  "nerd-icons' theme puts tabs after each icon; treemacs draws a tab one
column wide (its `tab-width'): measured so, not as 8 columns."
  (with-temp-buffer
    (setq tab-width 1)
    (should (= (+my/commit--line-pixels "a\t\tb") (string-pixel-width "a  b")))
    (setq tab-width 4)
    (should (= (+my/commit--line-pixels "a\tb") (string-pixel-width "a    b")))))
