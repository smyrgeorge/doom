;;; scripts/package-defaults.el -*- lexical-binding: t; -*-
;; Which default or face a package's new version changed, told by a fresh
;; Emacs (scripts/lib-reload.sh, scripts/packages-reload.sh):
;; its variables and faces as a fresh Emacs has them, each file of
;; LIB_BUILD loaded as it's compiled there. Without LIB_BEFORE (before it's
;; compiled: what your Emacs loaded): (VARIABLES FACES) into LIB_OUT,
;; (VARIABLE FEATURE VALUE) each whose value prints and reads back as
;; itself (no buffer, no hash table), (FACE FEATURE SPEC) each its defface
;; gave a spec that does. With it (that file): the variables whose value is
;; no longer what it was there, (VARIABLE FEATURE OLD [NEW]), NEW if it
;; reads back, put in LIB_FORM for its @CHANGED@; the faces whose spec
;; isn't, (FACE FEATURE), for its @FACES@. LIB_FILES: those files alone, by
;; their names in LIB_BUILD without a suffix, a space between them.
(require 'seq)
(setq load-prefer-newer nil
      byte-compile-warnings nil
      coding-system-for-read 'utf-8-emacs
      coding-system-for-write 'utf-8-emacs)
(let* ((build (file-name-as-directory (getenv "LIB_BUILD")))
       (before (getenv "LIB_BEFORE"))
       (print-circle t)
       (print-length nil)
       (print-level nil)
       (print-escape-newlines t)
       (print-escape-control-characters t)
       (readable (lambda (value)
                   (condition-case nil
                       (equal (car (read-from-string (prin1-to-string value))) value)
                     (error nil))))
       vars faces)
  (dolist (dir (directory-files (file-name-directory (directory-file-name build)) t "\\`[^.]"))
    (when (file-directory-p dir)
      (push dir load-path)))
  (dolist (file (if (getenv "LIB_FILES")
                    (split-string (getenv "LIB_FILES") " " t)
                  (mapcar #'file-name-sans-extension
                          (directory-files build nil "\\.el\\'"))))
    (unless (or (string-suffix-p "-autoloads" file)
                ;; By another before it.
                (seq-some (lambda (suffix) (assoc (concat build file suffix) load-history))
                          '(".elc" ".el")))
      (condition-case err
          (load (expand-file-name file build) nil t)
        (error (message "lib-reload: %s not loaded: %s" file (error-message-string err))))))
  (dolist (entry load-history)
    (when (and (stringp (car entry)) (string-prefix-p build (car entry)))
      (let ((feature (intern (file-name-base (car entry)))))
        (dolist (item (cdr entry))
          (cond ((and (symbolp item) (default-boundp item))
                 (push (list item feature (default-value item)) vars))
                ((eq (car-safe item) 'defface)
                 (push (list (cdr item) feature (get (cdr item) 'face-defface-spec)) faces)))))))
  (if (not before)
      (with-temp-file (getenv "LIB_OUT")
        (prin1 (list (seq-filter (lambda (var) (funcall readable (nth 2 var))) vars)
                     (seq-filter (lambda (face) (funcall readable (nth 2 face))) faces))
               (current-buffer)))
    (let* ((old (with-temp-buffer
                  (insert-file-contents before)
                  (read (current-buffer))))
           (form (getenv "LIB_FORM"))
           changed changed-faces)
      (dolist (var vars)
        (let ((was (assq (car var) (car old)))
              (value (nth 2 var)))
          (when (and was (not (condition-case nil (equal (nth 2 was) value) (error t))))
            (push (append (list (car var) (nth 1 var) (nth 2 was))
                          (and (funcall readable value) (list value)))
                  changed))))
      (dolist (face faces)
        (let ((was (assq (car face) (cadr old))))
          (when (and was (not (equal (nth 2 was) (nth 2 face))))
            (push (list (car face) (nth 1 face)) changed-faces))))
      (let ((template (with-temp-buffer
                        (insert-file-contents form)
                        (buffer-string))))
        (with-temp-file form
          ;; Its variables' values last: none read for a placeholder.
          (insert (string-replace "@CHANGED@" (prin1-to-string changed)
                                  (string-replace "@FACES@" (prin1-to-string changed-faces) template))))))))
