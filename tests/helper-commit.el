;;; tests/helper-commit.el -*- lexical-binding: t; -*-
;; What the commit panel's tests (tests/unit/test-commit-*.el) share:
;; config/commit.el loaded, then Magit, which loads its parts (`after!'); a
;; temp git repository to run in (a temp HOME and global gitconfig: the user's
;; never read). Loaded by each of them, after tests/helper.el.

(let ((build (file-name-directory
              (directory-file-name (file-name-directory (locate-library "magit"))))))
  (dolist (package '("magit" "magit-section"))
    (load (expand-file-name (format "%s/%s-autoloads" package package) build) t t)))

(+test-load "config/commit")
(require 'magit)                        ; the parts load with it

;; ====== A REPOSITORY ======

(defun +test-commit-git (&rest args)
  "Run git with ARGS in `default-directory'; its output (an error if it failed)."
  (with-temp-buffer
    (let ((status (apply #'call-process "git" nil t nil args)))
      (unless (zerop status)
        (error "git %s: %s" (string-join args " ") (buffer-string)))
      (buffer-string))))

(defun +test-commit-write (file content)
  (make-directory (file-name-directory (expand-file-name file)) t)
  (let ((coding-system-for-write 'utf-8-unix))
    (with-temp-file (expand-file-name file) (insert content))))

(defun +test-commit-lines (n &optional prefix)
  "N lines, \"PREFIX1\\n\"..."
  (mapconcat (lambda (i) (format "%s%d\n" (or prefix "line") i)) (number-sequence 1 n) ""))

(defmacro +test-commit-with-repo (&rest body)
  "BODY in a new git repository (`default-directory') on main, a temp HOME
and global gitconfig."
  (declare (indent 0))
  `(let* ((home (file-name-as-directory (make-temp-file (+test-tmp-file "commit-home-") t)))
          (repo (file-name-as-directory (make-temp-file (+test-tmp-file "commit-repo-") t)))
          (process-environment
           (append (list (concat "HOME=" home)
                         (concat "GIT_CONFIG_GLOBAL=" home ".gitconfig")
                         "GIT_CONFIG_NOSYSTEM=1"
                         (concat "XDG_CONFIG_HOME=" home ".config")
                         "GIT_TERMINAL_PROMPT=0" "GIT_EDITOR=true")
                   process-environment))
          (default-directory repo))
     (with-temp-file (expand-file-name ".gitconfig" home)
       (insert "[user]\n\tname = Tester\n\temail = tester@example.invalid\n"
               "[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n"))
     (+test-commit-git "init" "-q")
     ,@body))


(defun +test-commit-read (file)
  "FILE's text, as it is on the disk."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8-unix))
      (insert-file-contents (expand-file-name file)))
    (buffer-string)))
