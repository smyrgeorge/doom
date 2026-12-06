;;; tests/unit/test-commit-git.el -*- lexical-binding: t; -*-
;; config/commit/git.el: a repository's changes as the commit panel shows
;; them. Real git in temp repositories (a temp HOME and global gitconfig: the
;; user's never read): each group (conflicted, staged, unstaged, untracked),
;; each state, renames, a file staged in part in two groups, the counts
;; (binary files, untracked ones counted here, too large ones not), paths with
;; spaces, the branch and its upstream, a detached HEAD, before the first
;; commit; and that reading never writes the index.

(load (expand-file-name "../helper-commit" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defun +test-commit-find (repo group path)
  "REPO's file PATH in GROUP, or nil."
  (seq-find (lambda (file) (and (eq (+my/commit-file-group file) group)
                                (equal (+my/commit-file-path file) path)))
            (+my/commit-repo-files repo)))

(defun +test-commit-summary (repo)
  "REPO's files as (GROUP PATH STATE ADDED REMOVED), in its order."
  (mapcar (lambda (file) (list (+my/commit-file-group file) (+my/commit-file-path file)
                               (+my/commit-file-state file)
                               (+my/commit-file-added file) (+my/commit-file-removed file)))
          (+my/commit-repo-files repo)))

;; ====== TESTS ======

(ert-deftest commit-git/outside-a-repository ()
  (let ((default-directory (file-name-as-directory (make-temp-file (+test-tmp-file "commit-none-") t))))
    (should-not (+my/commit-read))))

(ert-deftest commit-git/before-the-first-commit ()
  (+test-commit-with-repo
    (+test-commit-write "new.txt" (+test-commit-lines 3))
    (+test-commit-write "staged.txt" (+test-commit-lines 2))
    (+test-commit-git "add" "staged.txt")
    (let ((repo (+my/commit-read)))
      (should (equal (+my/commit-repo-root repo) (file-truename default-directory)))
      (should (equal (+my/commit-repo-branch repo) "main"))
      (should-not (+my/commit-repo-commit repo))
      (should-not (+my/commit-repo-upstream repo))
      (should (equal (+test-commit-summary repo)
                     '((staged "staged.txt" added 2 0)
                       (untracked "new.txt" untracked 3 0))))
      (should (+my/commit-staged-p repo)))))

(ert-deftest commit-git/each-group-and-state ()
  (+test-commit-with-repo
    (+test-commit-write "a.txt" (+test-commit-lines 5))
    (+test-commit-write "b.txt" (+test-commit-lines 5))
    (+test-commit-write "c.txt" (+test-commit-lines 4))
    (+test-commit-write "d.txt" (+test-commit-lines 6))
    (+test-commit-write "with space.txt" (+test-commit-lines 2))
    (+test-commit-git "add" ".")
    (+test-commit-git "commit" "-qm" "first")
    ;; a: changed, not staged (one line changed, one added).
    (+test-commit-write "a.txt" (concat "LINE1\n" (substring (+test-commit-lines 5) 6) "line6\n"))
    ;; b: one change staged, then another made.
    (+test-commit-write "b.txt" (concat (+test-commit-lines 5) "staged\n"))
    (+test-commit-git "add" "b.txt")
    (+test-commit-write "b.txt" (concat (+test-commit-lines 5) "staged\nnot yet\n"))
    ;; c: deleted, not staged; d: renamed, staged.
    (delete-file "c.txt")
    (+test-commit-git "mv" "d.txt" "e.txt")
    ;; A path with a space, changed; a new file, staged; an intent to add.
    (+test-commit-write "with space.txt" "changed\n")
    (+test-commit-write "added.txt" (+test-commit-lines 7))
    (+test-commit-git "add" "added.txt")
    (+test-commit-write "intent.txt" "other\nwords\n") ; not like c.txt: no rename
    (+test-commit-git "add" "-N" "intent.txt")
    (+test-commit-write "dir/untracked one.txt" (+test-commit-lines 4))
    (let ((repo (+my/commit-read)))
      (should (equal (+test-commit-summary repo)
                     '((staged "added.txt" added 7 0)
                       (staged "b.txt" modified 1 0)
                       (staged "e.txt" renamed 0 0)
                       (unstaged "a.txt" modified 2 1)
                       (unstaged "b.txt" modified 1 0)
                       (unstaged "c.txt" deleted 0 4)
                       (unstaged "intent.txt" added 2 0)
                       (unstaged "with space.txt" modified 1 2)
                       (untracked "dir/untracked one.txt" untracked 4 0))))
      (should (equal (+my/commit-file-old-path (+test-commit-find repo 'staged "e.txt")) "d.txt"))
      (should-not (+my/commit-file-old-path (+test-commit-find repo 'staged "b.txt")))
      (should (equal (mapcar #'+my/commit-file-path (+my/commit-group-files repo 'staged))
                     '("added.txt" "b.txt" "e.txt")))
      (should (equal (+my/commit-totals (+my/commit-group-files repo 'unstaged)) '(6 . 7)))
      (should (equal (+my/commit-file-name repo (+test-commit-find repo 'unstaged "a.txt"))
                     (expand-file-name "a.txt" (file-truename default-directory)))))))

(ert-deftest commit-git/binary-and-large-files ()
  (+test-commit-with-repo
    (+test-commit-write "keep.txt" "x\n")
    (+test-commit-git "add" ".")
    (+test-commit-git "commit" "-qm" "first")
    (let ((coding-system-for-write 'binary))
      (with-temp-file "image.bin" (set-buffer-multibyte nil) (insert "\x89PNG\0\0\x01"))
      (with-temp-file "new.bin" (set-buffer-multibyte nil) (insert "a\0b")))
    (+test-commit-git "add" "image.bin")
    (+test-commit-write "large.txt" (+test-commit-lines 50))
    (+test-commit-write "empty.txt" "")
    (let* ((+my/commit-count-max-size 100)
           (repo (+my/commit-read)))
      (let ((image (+test-commit-find repo 'staged "image.bin"))
            (new (+test-commit-find repo 'untracked "new.bin"))
            (large (+test-commit-find repo 'untracked "large.txt"))
            (empty (+test-commit-find repo 'untracked "empty.txt")))
        (should (+my/commit-file-binary image))
        (should-not (+my/commit-file-added image))
        (should (+my/commit-file-binary new))
        (should-not (+my/commit-file-added new))
        (should-not (+my/commit-file-binary large))
        (should-not (+my/commit-file-added large))
        (should (equal (+my/commit-file-added empty) 0))
        (should (equal (+my/commit-totals (list image new large empty)) '(0 . 0)))))))

(ert-deftest commit-git/a-repository-inside ()
  (+test-commit-with-repo
    (+test-commit-write "inner/file.txt" "x\n")
    (let ((default-directory (expand-file-name "inner/")))
      (+test-commit-git "init" "-q"))
    (let ((inner (+test-commit-find (+my/commit-read) 'untracked "inner/")))
      (should (+my/commit-file-submodule inner))
      (should-not (+my/commit-file-added inner)))))

(ert-deftest commit-git/conflicts ()
  (+test-commit-with-repo
    (+test-commit-write "f.txt" "base\n")
    (+test-commit-git "add" ".")
    (+test-commit-git "commit" "-qm" "base")
    (+test-commit-git "checkout" "-qb" "feature")
    (+test-commit-write "f.txt" "theirs\n")
    (+test-commit-git "commit" "-qam" "theirs")
    (+test-commit-git "checkout" "-q" "main")
    (+test-commit-write "f.txt" "yours\n")
    (+test-commit-write "other.txt" "o\n")
    (+test-commit-git "add" "other.txt")
    (+test-commit-git "commit" "-qam" "yours")
    (with-temp-buffer (call-process "git" nil t nil "merge" "-q" "feature"))
    (let* ((repo (+my/commit-read))
           (file (car (+my/commit-repo-files repo))))
      (should (eq (+my/commit-file-group file) 'conflicted))
      (should (eq (+my/commit-file-state file) 'conflicted))
      (should (equal (+my/commit-file-conflict file) "UU"))
      (should (equal (+my/commit-file-path file) "f.txt"))
      (should-not (+my/commit-file-added file)))))

(ert-deftest commit-git/upstream-ahead-behind-detached ()
  (+test-commit-with-repo
    (let ((remote (file-name-as-directory (make-temp-file (+test-tmp-file "commit-remote-") t))))
      (let ((default-directory remote))
        (+test-commit-git "init" "-q" "--bare"))
      (+test-commit-write "f.txt" "1\n")
      (+test-commit-git "add" ".")
      (+test-commit-git "commit" "-qm" "one")
      (+test-commit-git "remote" "add" "origin" remote)
      (+test-commit-git "push" "-qu" "origin" "main")
      (+test-commit-write "f.txt" "2\n")
      (+test-commit-git "commit" "-qam" "two")
      (+test-commit-write "f.txt" "3\n")
      (+test-commit-git "commit" "-qam" "three")
      (let ((repo (+my/commit-read)))
        (should (equal (+my/commit-repo-upstream repo) "origin/main"))
        (should (equal (+my/commit-repo-ahead repo) 2))
        (should (equal (+my/commit-repo-behind repo) 0))
        (should (string-match-p "\\`[0-9a-f]\\{40\\}\\'" (+my/commit-repo-commit repo)))
        (should-not (+my/commit-repo-files repo)))
      (+test-commit-git "checkout" "-q" "--detach")
      (should-not (+my/commit-repo-branch (+my/commit-read))))))

(ert-deftest commit-git/reading-never-writes-the-index ()
  "The gutter's watcher takes a written index for a change
\(config/git/gutter.el): reading the changes mustn't write it, though a
file's times changed (plain git status would refresh them in the index)."
  (+test-commit-with-repo
    (+test-commit-write "f.txt" "1\n")
    (+test-commit-git "add" ".")
    (+test-commit-git "commit" "-qm" "one")
    (let ((index (expand-file-name ".git/index")))
      (set-file-times index (time-subtract nil 100))
      (set-file-times "f.txt" (time-subtract nil 50))
      (let ((before (file-attribute-modification-time (file-attributes index))))
        (+my/commit-read)
        (should (equal (file-attribute-modification-time (file-attributes index)) before))))))

(ert-deftest commit-git/parse-status-paths-and-headers ()
  "The status's lines as git writes them: a path with spaces in an ordinary
entry (its score field absent), a rename's old path in the next item."
  (let ((parsed (+my/commit--parse-status
                 (list "# branch.oid abc" "# branch.head main"
                       "1 .M N... 100644 100644 100644 aaa aaa my file.txt"
                       "2 R. N... 100644 100644 100644 aaa aaa R100 new name.txt" "old name.txt"
                       "1 M. SC.. 160000 160000 160000 bbb ccc sub"
                       "? un tracked"))))
    (should (equal (alist-get "head" (car parsed) nil nil #'equal) "main"))
    (should (equal (mapcar (lambda (f) (list (+my/commit-file-group f) (+my/commit-file-path f)
                                             (+my/commit-file-state f) (+my/commit-file-old-path f)
                                             (+my/commit-file-submodule f)))
                           (cdr parsed))
                   '((unstaged "my file.txt" modified nil nil)
                     (staged "new name.txt" renamed "old name.txt" nil)
                     (staged "sub" modified nil t)
                     (untracked "un tracked" untracked nil nil))))))
