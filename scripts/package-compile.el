;;; scripts/package-compile.el -*- lexical-binding: t; -*-
;; Every package of straight's build on the load path, the files of one
;; (LIB_BUILD, its folder there) compiled; one that doesn't compile stops it.
;; LIB_FILES: only those have to, by their names without a suffix (a package
;; can have a file for another that isn't installed). Its warnings were the
;; checks' (scripts/lib-check.sh). For scripts/lib-reload.sh and
;; scripts/packages-reload.sh.
(setq load-prefer-newer t
      byte-compile-warnings nil)
(let ((build (getenv "LIB_BUILD"))
      (files (and (getenv "LIB_FILES") (split-string (getenv "LIB_FILES") " " t))))
  (dolist (dir (directory-files (file-name-directory (directory-file-name build)) t "\\`[^.]"))
    (when (file-directory-p dir)
      (push dir load-path)))
  (dolist (file (if files
                    (directory-files-recursively build "\\.el\\'")
                  (directory-files build t "\\.el\\'")))
    (unless (or (string-match-p "-\\(?:autoloads\\|pkg\\)\\.el\\'" file)
                (byte-compile-file file)
                (and files
                     (not (member (file-name-sans-extension (file-relative-name file build)) files))))
      (message "lib-reload: %s didn't compile" file)
      (kill-emacs 1))))
