;;; tests/unit/test-local.el -*- lexical-binding: t; -*-
;; Your own settings in .local/ (config.el's YOUR OWN, docs/local.md): the
;; whole config loaded with a .local/ of the test's, its init.el's values seen
;; by every feature, its config.el run after them; .local/ made from
;; templates/local/ only when it isn't there; a file missing skipped. Each in
;; a folder of the test's temp folder, never this config's .local/
;; (tests/unit/test-config.el: the .local/ made from the template).

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it
(setq native-comp-enable-subr-trampolines nil) ; mocking primitives compiles none

(defvar +test-local--ran nil "The .local/ files that ran, the latest first.")

(defvar +test-local--init-saw nil "What .local/init.el saw as it loaded.")

(defvar +test-local--config-saw nil "What .local/config.el saw as it loaded.")

(defvar +test-local--error nil "What loading config.el signalled, if anything.")

(defun +test-local--write (file text)
  "FILE (a full name) written with TEXT, its folders made."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text)))

;; ====== THE WHOLE CONFIG ======

;; A .local/ of your own values and code, then the config loaded once, as
;; Doom does at startup, no program allowed to run.
(setq +my/local-root (+test-tmp-file "own/"))

(+test-local--write
 (expand-file-name ".local/init.el" +my/local-root)
 ";;; $DOOMDIR/.local/init.el -*- lexical-binding: t; -*-
(push 'init +test-local--ran)
(setq +test-local--init-saw
      (list :strategy +my/tiling-strategy
            :tiling (fboundp '+my/tiling-split)
            :emacs (fboundp '+my/compile-config-functions-h)))
(setq user-full-name \"Jo Doe\"
      user-mail-address \"jo@example.com\")
(setq +my/tiling-strategy 'wide)
(setq-default fill-column 100)
(setq +my/pdf-dark-pages nil)
")

(+test-local--write
 (expand-file-name ".local/config.el" +my/local-root)
 ";;; $DOOMDIR/.local/config.el -*- lexical-binding: t; -*-
(push 'config +test-local--ran)
(setq +test-local--config-saw (fboundp '+my/search-everywhere))
(define-key +my/excalidraw-mode-map [down-mouse-1] #'ignore)
")

(with-temp-buffer
  (cl-letf (((symbol-function 'make-process) #'ignore)
            ((symbol-function 'start-process) #'ignore)
            ((symbol-function 'start-file-process) #'ignore)
            ((symbol-function 'call-process) (lambda (&rest _) 1))
            ((symbol-function 'process-file) (lambda (&rest _) 1))
            ((symbol-function 'make-network-process) #'ignore))
    (condition-case err
        (+test-load "config")
      (error (setq +test-local--error err)))))

(ert-deftest local/loads-both-files-once ()
  (should-not +test-local--error)
  (should (equal (reverse +test-local--ran) '(init config))))

(ert-deftest local/init-before-any-feature ()
  "config.el's own settings set when .local/init.el loads, no feature loaded
yet: not config/emacs (the first), not tiling."
  (should (equal +test-local--init-saw '(:strategy tall :tiling nil :emacs nil))))

(ert-deftest local/its-values-over-config-el ()
  ".local/init.el's values win over config.el's, and the features that read
theirs as they load (tiling's strategy, dark PDF pages, the line length)
keep them."
  (should (equal user-full-name "Jo Doe"))
  (should (equal user-mail-address "jo@example.com"))
  (should (eq +my/tiling-strategy 'wide))
  (should (eq (default-value '+my/tiling-strategy) 'wide))
  (should (= (default-value 'fill-column) 100))
  (with-temp-buffer
    (should (= fill-column 100)))
  (should-not +my/pdf-dark-pages))

(ert-deftest local/config-after-every-feature ()
  ".local/config.el runs last: the last feature's commands defined, and a
key it binds over the config's (config/excalidraw.el's) stays."
  (should (eq +test-local--config-saw t))
  (should (eq (lookup-key +my/excalidraw-mode-map [down-mouse-1]) #'ignore)))

(ert-deftest local/a-folder-there-left-as-it-is ()
  "Your .local/ there: nothing copied over it from the template."
  (should (equal (directory-files (expand-file-name ".local/" +my/local-root) nil "\\`[^.]")
                 '("config.el" "init.el")))
  (with-temp-buffer
    (insert-file-contents (expand-file-name ".local/init.el" +my/local-root))
    (should (search-forward "Jo Doe" nil t))))

;; ====== MADE, OR NOT ======

(defun +test-local--forms ()
  "config.el's forms that make .local/ and load its files: those naming
`+my/local-root', but its defvar."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" +test-root))
    (let (forms)
      (condition-case nil
          (while t
            (let ((form (read (current-buffer))))
              (when (and (not (eq (car-safe form) 'defvar))
                         (string-match-p "+my/local-root" (format "%S" form)))
                (push form forms))))
        (end-of-file))
      (nreverse forms))))

(defun +test-local--run (root)
  "Those forms run with `+my/local-root' ROOT (a folder of the test's): the
.local/ there made if missing, its files loaded. The files that ran."
  (let ((+my/local-root root)
        (+test-local--ran nil))
    (dolist (form (+test-local--forms))
      (eval form t))
    (reverse +test-local--ran)))

(defun +test-local--root (name &rest files)
  "A folder NAME of the test's, with FILES in its .local/ (\"init.el\"...),
each saying it ran; .local/ made, empty, when FILES is (nil)."
  (let ((root (+test-tmp-file (concat name "/"))))
    (dolist (file files)
      (if file
          (+test-local--write (expand-file-name (concat ".local/" file) root)
                              (format "(push '%s +test-local--ran)\n" (file-name-base file)))
        (make-directory (expand-file-name ".local/" root) t)))
    root))

(defun +test-local--files (root)
  (directory-files (expand-file-name ".local/" root) nil "\\`[^.]"))

(ert-deftest local/the-forms ()
  "Three: the copy, then .local/init.el's load; .local/config.el's, last."
  (should (= (length (+test-local--forms)) 3)))

(ert-deftest local/made-from-the-template-when-missing ()
  (let ((root (+test-local--root "made")))
    (should-not (file-exists-p (expand-file-name ".local" root)))
    (should (equal (+test-local--run root) nil)) ; the template's files only comments
    (should (equal (+test-local--files root) '("config.el" "init.el")))
    (dolist (file '("init.el" "config.el"))
      (should (equal (with-temp-buffer
                       (insert-file-contents (expand-file-name (concat ".local/" file) root))
                       (buffer-string))
                     (with-temp-buffer
                       (insert-file-contents (expand-file-name (concat "templates/local/" file) +test-root))
                       (buffer-string)))))))

(ert-deftest local/a-file-you-deleted-stays-deleted ()
  "With .local/ there, nothing is copied, even a file of the template it
hasn't: its init.el deleted, its config.el still loads, alone."
  (let ((root (+test-local--root "deleted" "config.el")))
    (should (equal (+test-local--run root) '(config)))
    (should (equal (+test-local--files root) '("config.el")))))

(ert-deftest local/init-el-alone ()
  (let ((root (+test-local--root "init-alone" "init.el")))
    (should (equal (+test-local--run root) '(init)))
    (should (equal (+test-local--files root) '("init.el")))))

(ert-deftest local/an-empty-folder-stays-empty ()
  "Both files missing: skipped, no error, nothing copied."
  (let ((root (+test-local--root "empty" nil)))
    (should (equal (+test-local--run root) nil))
    (should-not (+test-local--files root))))

(ert-deftest local/no-template-nothing-made ()
  "templates/local/ not there: no .local/ made, no error."
  (let ((root (+test-local--root "no-template"))
        (doom-user-dir (+test-tmp-file "no-templates/")))
    (should (equal (+test-local--run root) nil))
    (should-not (file-exists-p (expand-file-name ".local" root)))))
