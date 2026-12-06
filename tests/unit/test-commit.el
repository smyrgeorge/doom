;;; tests/unit/test-commit.el -*- lexical-binding: t; -*-
;; config/commit.el: the commit panel's entry file. Its settings; its parts
;; loaded with Magit (`after!'), not as it loads; its commands autoloaded from
;; Magit, so the first one run loads Magit and the parts.

(let ((build (file-name-directory
              (directory-file-name (file-name-directory (locate-library "magit"))))))
  (dolist (package '("magit" "magit-section"))
    (load (expand-file-name (format "%s/%s-autoloads" package package) build) t t)))

(+test-load "config/commit")

(ert-deftest commit/settings ()
  (should (= +my/commit-count-max-size (* 1024 1024))))

(ert-deftest commit/parts-load-with-magit ()
  (should-not (featurep 'magit))
  (should (autoloadp (symbol-function '+my/commit-read)))
  (should-not (fboundp '+my/commit--parse-status))
  ;; Outside a repository: nil, Magit and the parts loaded.
  (let ((default-directory (file-name-as-directory (make-temp-file (+test-tmp-file "commit-none-") t))))
    (should-not (+my/commit-read)))
  (should (featurep 'magit))
  (should-not (autoloadp (symbol-function '+my/commit-read)))
  (should (fboundp '+my/commit--parse-status)))
