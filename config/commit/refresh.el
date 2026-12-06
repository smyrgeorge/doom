;;; $DOOMDIR/config/commit/refresh.el -*- lexical-binding: t; -*-
;; The commit trees following git, also outside Emacs (config/commit.el,
;; FOLLOWING GIT). Loaded from config/commit.el, once Magit is.
;;
;; A commit, git add, a reset or a checkout made by the agent or in a terminal
;; changes what they show: the gutter's watch on the git folder sees it
;; (config/git/gutter.el, `+my/git-changed-functions'), and keeps watching a
;; repository while its tree is open, no file of it open. Magit's own
;; operations and a file saved too. Those shown are drawn again at once, the
;; hidden ones once shown; a burst of changes, once.

(require 'cl-lib)

(defvar-local +my/commit--stale nil
  "Non-nil in a tree whose repository changed while it wasn't shown: drawn
again once it is.")

(defvar +my/commit--refresh-timers (make-hash-table :test #'equal)
  "A repository's root (its true name) -> its redraw to come.")

(defun +my/commit--same-root-p (a b)
  "Non-nil if A and B (folders) are the same repository's root."
  (and a b (equal (file-name-as-directory (file-truename a))
                  (file-name-as-directory (file-truename b)))))

(defun +my/commit--followers (root)
  "The buffers following ROOT's changes: its trees."
  (seq-filter (lambda (buffer)
                (with-current-buffer buffer
                  (and +my/commit-tree-mode (+my/commit--same-root-p +my/commit--root root))))
              (buffer-list)))

(defun +my/commit--redraw-buffer (buffer)
  "BUFFER (a tree) drawn again with its repository's changes."
  (with-current-buffer buffer
    (setq +my/commit--stale nil)
    (ignore-errors (+my/commit-tree-refresh))))

(defun +my/commit--refresh (root)
  "ROOT's followers drawn again: those shown now, the others once shown."
  (remhash (file-truename root) +my/commit--refresh-timers)
  (dolist (buffer (+my/commit--followers root))
    (if (get-buffer-window buffer t)
        (+my/commit--redraw-buffer buffer)
      (with-current-buffer buffer (setq +my/commit--stale t)))))

(defun +my/commit-refresh-soon (root)
  "ROOT's followers drawn again in a moment (several in a row: once)."
  (when (and root (+my/commit--followers root))
    (let ((key (file-truename root)))
      (when-let* ((timer (gethash key +my/commit--refresh-timers)))
        (cancel-timer timer))
      (puthash key (run-with-timer 0.2 nil #'+my/commit--refresh root) +my/commit--refresh-timers))))

;; Git changed outside Emacs (the gutter's watch).
(add-hook '+my/git-changed-functions #'+my/commit-refresh-soon)

(defun +my/commit-tree-open-p (root)
  "Non-nil while a tree of ROOT is open (`+my/git-watch-wanted-functions')."
  (seq-some (lambda (buffer)
              (and (buffer-local-value '+my/commit-tree-mode buffer)
                   (+my/commit--same-root-p (buffer-local-value '+my/commit--root buffer) root)))
            (buffer-list)))

(add-hook '+my/git-watch-wanted-functions #'+my/commit-tree-open-p)

(defun +my/commit--watch-h ()
  "A tree drawn: its repository watched (the gutter's watch)."
  (when (and +my/commit--root (fboundp '+my/git-watch))
    (+my/git-watch +my/commit--root)))

(add-hook '+my/commit-tree-drawn-hook #'+my/commit--watch-h)

(defun +my/commit-magit-refreshed-h ()
  "After Magit's refresh: its repository's followers drawn again."
  (when-let* ((root (ignore-errors (magit-toplevel))))
    (+my/commit-refresh-soon root)))

(add-hook 'magit-post-refresh-hook #'+my/commit-magit-refreshed-h)

(defun +my/commit-saved-h ()
  "A file saved: its repository's trees drawn again (its counts)."
  (when-let* ((file buffer-file-name)
              (root (locate-dominating-file file ".git")))
    (+my/commit-refresh-soon root)))

(add-hook 'after-save-hook #'+my/commit-saved-h)

(defun +my/commit-shown-h (frame)
  "A window of FRAME shows another buffer: a stale tree in one drawn again."
  (dolist (window (window-list frame 'nomini))
    (let ((buffer (window-buffer window)))
      (when (buffer-local-value '+my/commit--stale buffer)
        (+my/commit--redraw-buffer buffer)))))

(add-hook 'window-buffer-change-functions #'+my/commit-shown-h)
