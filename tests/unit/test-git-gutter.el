;;; tests/unit/test-git-gutter.el -*- lexical-binding: t; -*-
;; config/git/gutter.el: the git gutter (diff-hl) following git outside
;; Emacs. A real repository, real git: a commit made outside Emacs, the
;; file unchanged, redraws a shown buffer's gutter (its hunks gone, its
;; state up to date); a hidden one's once shown; one with unsaved changes
;; left alone; a worktree's git folder found; the watch removed once no
;; buffer is left.

(+test-load "config/emacs/childframe" "config/stripe" "config/git")
(require 'diff-hl)
(require 'filenotify)

;; ====== HELPERS ======

(defun +test-gutter--git (dir &rest args)
  "git ARGS in DIR (an author set), its output; an error if it fails."
  (with-temp-buffer
    (let ((default-directory dir)
          (process-environment (append '("GIT_AUTHOR_NAME=t" "GIT_AUTHOR_EMAIL=t@t"
                                         "GIT_COMMITTER_NAME=t" "GIT_COMMITTER_EMAIL=t@t")
                                       process-environment)))
      (unless (eql 0 (apply #'call-process "git" nil t nil args))
        (error "git %s: %s" (string-join args " ") (buffer-string)))
      (buffer-string))))

(defun +test-gutter--repo ()
  "A repository with a.txt committed (two lines); its root."
  (let ((root (file-name-as-directory (file-truename (make-temp-file (+test-tmp-file "gutter-") t)))))
    (+test-gutter--git root "init" "-q")
    (write-region "one\ntwo\n" nil (expand-file-name "a.txt" root))
    (+test-gutter--git root "add" "a.txt")
    (+test-gutter--git root "commit" "-qm" "init")
    root))

(defun +test-gutter--hunks (buffer)
  "BUFFER's diff-hl hunks."
  (with-current-buffer buffer
    (length (seq-filter (lambda (ov) (overlay-get ov 'diff-hl-hunk)) (overlays-in (point-min) (point-max))))))

(defun +test-gutter--wait (predicate &optional seconds)
  "Wait up to SECONDS (10) for PREDICATE, processes, timers and file
notifications run meanwhile."
  (let ((end (+ (float-time) (or seconds 10))))
    (while (and (not (funcall predicate)) (< (float-time) end))
      ;; File notifications come as events (kqueue's, inotify's): read.
      (read-event nil nil 0.05)
      (accept-process-output nil 0.01))
    (funcall predicate)))

(defun +test-gutter--open (root)
  "ROOT's a.txt changed outside Emacs (a third line), opened with diff-hl
on, its gutter drawn (one hunk); its buffer."
  (write-region "one\ntwo\nthree\n" nil (expand-file-name "a.txt" root))
  (let ((buffer (find-file-noselect (expand-file-name "a.txt" root))))
    (with-current-buffer buffer
      (diff-hl-mode 1)
      (diff-hl-update))
    (should (+test-gutter--wait (lambda () (= (+test-gutter--hunks buffer) 1))))
    buffer))

(defmacro +test-gutter--cleanly (&rest body)
  "BODY, diff-hl drawing at once; then its buffers killed, the watches
removed."
  (declare (indent 0))
  `(let ((diff-hl-update-async nil))
     (unwind-protect (progn ,@body)
       (dolist (buffer (buffer-list))
         (when (buffer-local-value 'diff-hl-mode buffer)
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer)))
       (maphash (lambda (git _) (+my/git-gutter--unwatch git)) (copy-hash-table +my/git-gutter--watches)))))

;; ====== FOLLOWED ======

(ert-deftest git-gutter/the-stripe-follows-too ()
  "The stripe on, a commit made outside Emacs: its git marks gone too (it
reads diff-hl's highlights: their redraw makes its next drawing anew)."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (save-window-excursion
      (let* ((root (+test-gutter--repo))
             (buffer (+test-gutter--open root))
             (git-marks (lambda ()
                          (with-current-buffer buffer
                            (seq-filter (lambda (mark) (memq (nth 2 mark) '(insert change delete)))
                                        (cdr (+my/stripe--marks)))))))
        (switch-to-buffer buffer)
        (+my/stripe-mode 1)
        (should (equal (funcall git-marks) '((3 3 insert))))
        (let ((tick +my/stripe--diff-hl-tick))
          (+test-gutter--git root "commit" "-qam" "three")
          (should (+test-gutter--wait (lambda () (> (buffer-local-value '+my/stripe--diff-hl-tick buffer) tick))))
          (should (+test-gutter--wait (lambda () (null (funcall git-marks))))))
        (+my/stripe-mode -1)))))

(ert-deftest git-gutter/a-commit-outside-emacs-redraws-it ()
  "A shown buffer, its change committed outside Emacs (the file the same):
its gutter redrawn without a hunk, its state up to date, soon."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (save-window-excursion
      (let* ((root (+test-gutter--repo))
             (buffer (+test-gutter--open root)))
        (switch-to-buffer buffer)
        (should (gethash (expand-file-name ".git/" root) +my/git-gutter--watches))
        (should (eq (vc-state buffer-file-name) 'edited))
        (+test-gutter--git root "commit" "-qam" "three")
        (should (+test-gutter--wait (lambda () (= (+test-gutter--hunks buffer) 0))))
        (should (eq (vc-state (buffer-file-name buffer)) 'up-to-date))))))

(ert-deftest git-gutter/a-hidden-buffer-once-shown ()
  "A buffer not shown, its repository changed: marked stale, not refreshed
\(no git run for it); shown: refreshed."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (save-window-excursion
      (let* ((root (+test-gutter--repo))
             (buffer (+test-gutter--open root)))
        (switch-to-buffer (get-buffer-create "*elsewhere*"))
        (+test-gutter--git root "commit" "-qam" "three")
        (should (+test-gutter--wait (lambda () (buffer-local-value '+my/git-gutter--stale buffer))))
        (should (= (+test-gutter--hunks buffer) 1))
        (switch-to-buffer buffer)
        ;; What a redisplay runs: the windows' buffers changed.
        (+my/git-gutter-shown-h (selected-frame))
        (should-not (buffer-local-value '+my/git-gutter--stale buffer))
        (should (+test-gutter--wait (lambda () (= (+test-gutter--hunks buffer) 0))))
        (kill-buffer "*elsewhere*")))))

(ert-deftest git-gutter/unsaved-changes-left-alone ()
  "A buffer with unsaved changes, its repository changed: left alone (its
gutter follows its text, not the file's)."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (save-window-excursion
      (let* ((root (+test-gutter--repo))
             (buffer (+test-gutter--open root))
             (refreshed nil))
        (switch-to-buffer buffer)
        (goto-char (point-max))
        (insert "four\n")
        (cl-letf (((symbol-function '+my/git-gutter--refresh-buffer) (lambda (b) (push b refreshed))))
          (+my/git-gutter-refresh root))
        (should-not refreshed)
        (should-not (buffer-local-value '+my/git-gutter--stale buffer))))))

(ert-deftest git-gutter/only-what-changes-diffs ()
  "The index, HEAD, ORIG_HEAD, packed-refs changed: a refresh soon, once
for a burst; index.lock, FETCH_HEAD: none; the watch stopped: forgotten."
  (let ((+my/git-gutter--timers (make-hash-table :test #'equal))
        (+my/git-gutter--watches (make-hash-table :test #'equal))
        (refreshed 0))
    (cl-letf (((symbol-function '+my/git-gutter-refresh) (lambda (&rest _) (cl-incf refreshed))))
      (+my/git-gutter--changed "/r/" "/r/.git/" '(1 created "/r/.git/index.lock"))
      (+my/git-gutter--changed "/r/" "/r/.git/" '(1 changed "/r/.git/FETCH_HEAD"))
      (should-not (gethash "/r/" +my/git-gutter--timers))
      (+my/git-gutter--changed "/r/" "/r/.git/" '(1 renamed "/r/.git/index.lock" "/r/.git/index"))
      (+my/git-gutter--changed "/r/" "/r/.git/" '(1 changed "/r/.git/HEAD"))
      (should (timerp (gethash "/r/" +my/git-gutter--timers)))
      (should (+test-gutter--wait (lambda () (> refreshed 0)) 2))
      (should (= refreshed 1))
      (puthash "/r/.git/" 'watch +my/git-gutter--watches)
      (+my/git-gutter--changed "/r/" "/r/.git/" '(1 stopped "/r/.git/"))
      (should-not (gethash "/r/.git/" +my/git-gutter--watches)))))

(ert-deftest git-gutter/a-worktree-s-git-folder ()
  "A worktree: its .git a file naming its git folder, that one watched."
  (skip-unless (executable-find "git"))
  (let* ((root (+test-gutter--repo))
         (tree (file-name-as-directory (concat (directory-file-name root) "-tree"))))
    (+test-gutter--git root "worktree" "add" "-q" (directory-file-name tree))
    (should (equal (+my/git-gutter--git-dir root) (expand-file-name ".git/" root)))
    (should (string-prefix-p (file-truename (expand-file-name ".git/worktrees/" root))
                             (file-truename (+my/git-gutter--git-dir tree))))
    (should-not (+my/git-gutter--git-dir (file-name-as-directory temporary-file-directory)))))

(ert-deftest git-gutter/no-buffer-left-no-watch ()
  "Its last buffer killed: the next change removes the repository's watch."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (let* ((root (+test-gutter--repo))
           (git (expand-file-name ".git/" root))
           (buffer (+test-gutter--open root)))
      (should (gethash git +my/git-gutter--watches))
      (kill-buffer buffer)
      (+my/git-gutter-refresh root git)
      (should-not (gethash git +my/git-gutter--watches)))))

(ert-deftest git-gutter/others-told-and-watching ()
  "`+my/git-changed-functions' told after the refresh; a repository with no
buffer left stays watched while one of `+my/git-watch-wanted-functions'
wants it (the commit panel's tree), and `+my/git-watch' watches one."
  (skip-unless (and (executable-find "git") file-notify--library))
  (+test-gutter--cleanly
    (let* ((root (+test-gutter--repo))
           (git (expand-file-name ".git/" root))
           (told nil)
           (+my/git-changed-functions (list (lambda (r) (push r told))))
           (+my/git-watch-wanted-functions (list (lambda (r) (equal r root)))))
      (+my/git-watch root)
      (should (gethash git +my/git-gutter--watches))
      (+my/git-gutter-refresh root git)
      (should (equal told (list root)))
      (should (gethash git +my/git-gutter--watches))
      (let ((+my/git-watch-wanted-functions nil))
        (+my/git-gutter-refresh root git))
      (should-not (gethash git +my/git-gutter--watches)))))
