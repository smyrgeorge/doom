;;; $DOOMDIR/config/emacs/package-reload.el -*- lexical-binding: t; -*-
;; Packages loaded again into the running Emacs, as `doom sync' built them:
;; scripts/packages-reload.sh's Emacs side (docs/config-reload.md, THE
;; PACKAGES), and scripts/lib-reload.sh's load. Loaded from config/emacs.el;
;; the scripts load it again first, so it runs as it is now.

;; The script asks, in turn: what Emacs has loaded (`+my/packages-state'),
;; what can't be loaded live (`+my/packages-held'), each package loaded
;; (`+my/packages-load'), what a second load leaves behind mended
;; (`+my/packages-finish'). What's slow (which is built on which, compiling,
;; which default changed) runs in processes of its own, not here.

;; The config's `after!' blocks run again as a package's file is loaded (Emacs
;; calls them each time its feature is provided), and an advice outlives its
;; function's new definition. What else a load undoes (a generic's methods, a
;; keymap the file sets): the config's files that configure the package are
;; loaded again after it, by scripts/config-reload.sh.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defvar doom-local-dir)
(defvar doom-user-dir)

(defvar +my/packages-restart '("org" "evil")
  "Packages never loaded again into a running Emacs, nor what is built on
them: a new version waits for a restart.")

(defvar +my/packages-waiting nil
  "Packages whose new version this Emacs doesn't run, until a restart:
\(PACKAGE KIND REASON) each, KIND held (not loaded) or failed.")

(defun +my/packages--build ()
  "The folder straight builds this Emacs's packages in."
  (file-name-as-directory
   (expand-file-name (format "straight/build-%s" emacs-version) doom-local-dir)))

(defun +my/packages--write (file value)
  "VALUE printed in FILE, whole."
  (let ((print-length nil) (print-level nil) (print-circle nil)
        (coding-system-for-write 'utf-8-emacs))
    (with-temp-file file (prin1 value (current-buffer)))))

(defun +my/packages--read (file)
  (let ((coding-system-for-read 'utf-8-emacs))
    (with-temp-buffer
      (insert-file-contents file)
      (read (current-buffer)))))

;; ====== WHAT EMACS HAS ======

(defun +my/packages-id ()
  "This Emacs, told from another: its process and when it started."
  (format "%d-%s" (emacs-pid) (format-time-string "%s" before-init-time)))

(defun +my/packages-state (out)
  "What this Emacs has of its packages, written in OUT: a plist.
:files (PACKAGE FILE REQUIRED...) each file loaded, in the order they were,
FILE its name in the package's folder without its suffix."
  (let ((build (+my/packages--build))
        (config (file-name-as-directory (expand-file-name doom-user-dir)))
        (seen (make-hash-table :test #'equal))
        files configs)
    ;; The latest first there.
    (pcase-dolist (`(,file . ,items) load-history)
      (when (stringp file)
        (let ((name (file-name-sans-extension file)))
          (unless (gethash name seen)
            (puthash name t seen)
            (cond ((string-prefix-p build name)
                   (let* ((parts (split-string (substring name (length build)) "/"))
                          (package (car parts))
                          (rest (string-join (cdr parts) "/")))
                     (unless (or (string-empty-p rest) (string-suffix-p "-autoloads" rest))
                       (push (append (list package rest)
                                     (delq nil (mapcar (lambda (item)
                                                         (and (eq (car-safe item) 'require) (cdr item)))
                                                       items)))
                             files))))
                  ((string-prefix-p config name)
                   (push (concat name ".el") configs)))))))
    (+my/packages--write
     out (list :build build
               :emacs (expand-file-name invocation-name invocation-directory)
               :id (+my/packages-id)
               :files files
               :config configs
               :features features
               :load-path (delq nil (mapcar (lambda (dir)
                                              (let ((dir (directory-file-name (expand-file-name dir))))
                                                (and (string-prefix-p build dir)
                                                     (file-name-nondirectory dir))))
                                            load-path))
               :waiting +my/packages-waiting))
    t))

;; ====== HELD BACK ======

(declare-function +my/structs-changed "structs")

(defun +my/packages--why-held (package changed files modules)
  "Why PACKAGE can't be loaded into this Emacs, or nil. CHANGED: its commit
did (not only built on one that did); FILES its .el; MODULES the names of
its native modules."
  (cond ((member package +my/packages-restart) "never loaded into a running Emacs")
        ((not changed) nil)
        ((seq-some (lambda (module) (featurep (intern module))) modules)
         "its native module is loaded")
        (t (condition-case err
               (let ((structs (+my/structs-changed files t)))
                 (unless (string-empty-p structs)
                   (format "slots changed (%s)" (string-replace "|" "; " structs))))
             (error (format "its structs couldn't be compared (%s)" (error-message-string err)))))))

(defun +my/packages-held (in out)
  "Of the packages IN lists, (PACKAGE CHANGED FILES MODULES) each, those that
can't be loaded: (PACKAGE . REASON) each, written in OUT."
  (+my/packages--write
   out (delq nil (mapcar (lambda (each)
                           (when-let* ((why (apply #'+my/packages--why-held each)))
                             (cons (car each) why)))
                         (+my/packages--read in))))
  t)

(defun +my/packages-wait (in)
  "The packages IN lists, (PACKAGE KIND REASON) each, wait for a restart."
  (dolist (each (+my/packages--read in))
    (setf (alist-get (car each) +my/packages-waiting nil nil #'equal) (cdr each)))
  t)

;; ====== LOADED ======

(defun +my/package-load (build files changed faces)
  "FILES, names in the folder BUILD without their suffix, loaded in order.
CHANGED: the variables whose default changed, (VARIABLE FILE OLD [NEW]), FILE
a symbol, its base name: a fresh Emacs's value of it, the files as this one
loaded them, and as they are now. FACES: (FACE FILE) each whose defface's
spec changed. (AGAIN KEPT FACES-AGAIN FACES-KEPT): those set again, and those
kept as you have them. An error if a file's load fails."
  (let ((same (lambda (a b) (condition-case nil (equal a b) (error nil))))
        (names (mapcar #'file-name-nondirectory files))
        again kept fresh locals emptied
        faces-again faces-kept faces-fresh faces-emptied)
    ;; A variable whose default changed, its value still the one its load
    ;; gave it: emptied as its file is loaded, for it to set it as a fresh
    ;; start does; one buffer-local wherever set, its default set to its new
    ;; one after, buffers' own values left. Customized, or set since it was
    ;; loaded (yours, or what the library has going): kept.
    (dolist (entry changed)
      (let ((variable (car entry)))
        (when (and (member (symbol-name (nth 1 entry)) names)
                   (default-boundp variable)
                   (not (memq variable kept))
                   (not (assq variable fresh))
                   (not (assq variable locals)))
          (cond ((or (get variable 'saved-value)
                     (get variable 'customized-value)
                     (get variable 'theme-value)
                     (not (funcall same (default-value variable) (nth 2 entry))))
                 (push variable kept))
                ((with-temp-buffer (local-variable-if-set-p variable))
                 (when (nthcdr 3 entry)
                   (push (list variable (default-value variable) (nth 3 entry)) locals)))
                (t (push (list variable (symbol-name (nth 1 entry))) fresh))))))
    ;; A face whose spec changed: its defface's spec emptied as its file is
    ;; loaded, for its defface to set it again, as eval-defun does.
    ;; Customized, a theme's (this config's custom-set-faces! too), or set
    ;; since it was defined (set-face-attribute, face-spec-set): kept.
    (dolist (entry faces)
      (let ((face (car entry)))
        (when (and (member (symbol-name (nth 1 entry)) names)
                   (get face 'face-defface-spec)
                   (not (memq face faces-kept))
                   (not (assq face faces-fresh)))
          (if (or (get face 'saved-face)
                  (get face 'customized-face)
                  (get face 'theme-face)
                  (get face 'face-override-spec)
                  (get face 'face-modified))
              (push face faces-kept)
            (push (list face (symbol-name (nth 1 entry))) faces-fresh)))))
    (unwind-protect
        (dolist (file files)
          (let ((name (file-name-nondirectory file)))
            (dolist (variable fresh)
              (when (and (equal (nth 1 variable) name)
                         (not (assq (car variable) emptied)))
                (push (cons (car variable) (default-value (car variable))) emptied)
                (with-temp-buffer (makunbound (car variable)))))
            (dolist (face faces-fresh)
              (when (and (equal (nth 1 face) name)
                         (not (assq (car face) faces-emptied)))
                (push (cons (car face) (get (car face) 'face-defface-spec)) faces-emptied)
                (put (car face) 'face-defface-spec nil))))
          (load (expand-file-name file build) nil t))
      ;; Its load failing before it was set: as it was.
      (dolist (was emptied)
        (unless (default-boundp (car was))
          (set-default (car was) (cdr was))))
      (dolist (was faces-emptied)
        (unless (get (car was) 'face-defface-spec)
          (put (car was) 'face-defface-spec (cdr was)))))
    (dolist (was faces-emptied)
      (unless (equal (get (car was) 'face-defface-spec) (cdr was))
        (push (car was) faces-again)))
    (dolist (local locals)
      (set-default (car local) (nth 2 local))
      (push (cons (car local) (nth 1 local)) emptied))
    (dolist (was emptied)
      (unless (funcall same (default-value (car was)) (cdr was))
        (push (car was) again)))
    (mapcar (lambda (symbols) (sort symbols #'string<))
            (list again kept faces-again faces-kept))))

(defun +my/package-names (symbols)
  (mapconcat #'symbol-name symbols " "))

(declare-function +my/reload--timers "reload")
(declare-function +my/reload--nested-states "reload")
(declare-function +my/reload--popup-rules "reload")
(declare-function +my/reload--pending-keys "reload")

(defun +my/packages-path (packages)
  "PACKAGES, new ones, where Emacs finds them: their folders on the load
path, their autoloads loaded. Those whose autoloads fail."
  (let (failed)
    (dolist (package packages)
      (let* ((dir (directory-file-name (expand-file-name package (+my/packages--build))))
             (autoloads (expand-file-name (concat package "-autoloads.el") dir)))
        (add-to-list 'load-path dir)
        (when (file-exists-p autoloads)
          (condition-case nil (load autoloads nil t t)
            (error (push package failed))))))
    (string-join (nreverse failed) " ")))

(defun +my/packages-load (in)
  "The package IN describes loaded: (PACKAGE NEW FILES CHANGED FACES), NEW
non-nil if its commit changed (its autoloads are loaded first then), the
rest `+my/package-load''s. What's said: SUMMARY|AGAIN|KEPT|FACES|KEPT, or
\"error: ...\"."
  (pcase-let ((`(,package ,new ,files ,changed ,faces) (+my/packages--read in)))
    (condition-case err
        (let* ((build (expand-file-name package (+my/packages--build)))
               (start (float-time))
               (timers (append timer-list timer-idle-list nil))
               (inhibit-message t)
               (said (progn
                       (when new (+my/packages-path (list package)))
                       (+my/package-load build files changed faces))))
          (+my/reload--timers timers)
          (setq +my/packages-waiting
                (seq-remove (lambda (each) (equal (car each) package)) +my/packages-waiting))
          (format "%d file%s in %.2f s|%s" (length files) (if (= (length files) 1) "" "s")
                  (- (float-time) start) (mapconcat #'+my/package-names said "|")))
      (error (format "error: %s" (replace-regexp-in-string "[\n\t|\"\\\\]+" " " (error-message-string err)))))))

(defun +my/packages-finish (packages out)
  "Once PACKAGES are loaded: what their config's blocks added twice dropped.
What they define, for the config's files that configure them to be found,
written in OUT. How many agent sessions are open."
  (let ((build (+my/packages--build))
        symbols)
    (+my/reload--nested-states)
    (+my/reload--popup-rules)
    (+my/reload--pending-keys)
    (pcase-dolist (`(,file . ,items) load-history)
      (when (and (stringp file)
                 (string-prefix-p build file)
                 (member (car (split-string (substring file (length build)) "/")) packages))
        (dolist (item items)
          (pcase item
            ((pred symbolp) (push item symbols))
            (`(,(or 'defun 'provide 'defface 'define-type) . ,(and name (pred symbolp)))
             (push name symbols))
            (`(cl-defmethod ,(and name (pred symbolp)) . ,_) (push name symbols))))))
    (+my/packages--write out (delete-dups symbols))
    (length (seq-filter (lambda (buffer)
                          (eq (buffer-local-value 'major-mode buffer) 'agent-shell-mode))
                        (buffer-list)))))
