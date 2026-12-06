;;; tests/unit/test-commit-refresh.el -*- lexical-binding: t; -*-
;; config/commit/refresh.el: the trees following git. Real git in a temp
;; repository, with config/git.el's gutter loaded: git changed outside Emacs
;; (its hook) draws a shown tree again, a hidden one once shown; a burst,
;; once; Magit's refresh and a save too; an open tree keeps its repository
;; watched.

(+test-load "config/emacs/childframe" "config/stripe" "config/git")
(load (expand-file-name "../helper-commit" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(setq treemacs-persist-file (+test-tmp-file "treemacs/persist")
      treemacs-last-error-persist-file (+test-tmp-file "treemacs/last-error"))

(defmacro +test-commit-refresh (&rest body)
  "BODY in a temp repository with f.txt changed (not staged) and visited,
its tree `tree' (not shown). Buffers killed after."
  (declare (indent 0))
  `(+test-with-reset
     (+test-commit-with-repo
       (+test-commit-write "f.txt" "one\n")
       (+test-commit-git "add" ".")
       (+test-commit-git "commit" "-qm" "one")
       (+test-commit-write "f.txt" "two\n")
       (find-file "f.txt")
       (let ((tree (+my/commit-tree-buffer)))
         (unwind-protect (progn ,@body)
           (dolist (buffer (buffer-list))
             (when (buffer-local-value '+my/commit-tree-mode buffer)
               (kill-buffer buffer)))
           (maphash (lambda (git _) (+my/git-gutter--unwatch git)) (copy-hash-table +my/git-gutter--watches)))))))

(defun +test-commit-refresh-staged-p (tree)
  "Non-nil if TREE shows f.txt staged."
  (with-current-buffer tree
    (and (+my/commit-group-files +my/commit--repo 'staged) t)))

(defun +test-commit-refresh-wait ()
  "The redraw to come run (its timer)."
  (+test-wait-for (lambda () (zerop (hash-table-count +my/commit--refresh-timers))) 5))

(ert-deftest commit-refresh/git-changed-outside ()
  (+test-commit-refresh
    (+test-commit-git "add" "f.txt")
    ;; Hidden: once shown.
    (run-hook-with-args '+my/git-changed-functions default-directory)
    (+test-commit-refresh-wait)
    (should-not (+test-commit-refresh-staged-p tree))
    (should (buffer-local-value '+my/commit--stale tree))
    (switch-to-buffer tree)
    (+my/commit-shown-h (selected-frame))
    (should (+test-commit-refresh-staged-p tree))
    (should-not (buffer-local-value '+my/commit--stale tree))
    ;; Shown: at once.
    (+test-commit-git "reset" "-q")
    (run-hook-with-args '+my/git-changed-functions default-directory)
    (+test-commit-refresh-wait)
    (should-not (+test-commit-refresh-staged-p tree))))

(ert-deftest commit-refresh/a-burst-once ()
  (+test-commit-refresh
    (switch-to-buffer tree)
    (let ((drawn 0))
      (cl-letf* ((redraw (symbol-function '+my/commit--redraw-buffer))
                 ((symbol-function '+my/commit--redraw-buffer)
                  (lambda (buffer) (cl-incf drawn) (funcall redraw buffer))))
        (dotimes (_ 5)
          (run-hook-with-args '+my/git-changed-functions default-directory))
        (+test-commit-refresh-wait))
      (should (= drawn 1)))))

(ert-deftest commit-refresh/magit-and-saves ()
  (+test-commit-refresh
    (should (memq #'+my/commit-magit-refreshed-h magit-post-refresh-hook))
    (should (memq #'+my/commit-saved-h (default-value 'after-save-hook)))
    (switch-to-buffer tree)
    (+test-commit-git "add" "f.txt")
    (run-hooks 'magit-post-refresh-hook)
    (should (gethash (file-truename default-directory) +my/commit--refresh-timers))
    (+test-commit-refresh-wait)
    (should (+test-commit-refresh-staged-p tree))))

(ert-deftest commit-refresh/an-open-tree-keeps-its-repository-watched ()
  (skip-unless file-notify--library)
  (+test-commit-refresh
    (let ((git (expand-file-name ".git/" (file-truename default-directory))))
      (should (+my/commit-tree-open-p default-directory))
      (with-current-buffer tree (+my/commit-tree-refresh))
      (should (seq-some (lambda (key) (+my/commit--same-root-p key git))
                        (hash-table-keys +my/git-gutter--watches)))
      (kill-buffer tree)
      (should-not (+my/commit-tree-open-p default-directory)))))
