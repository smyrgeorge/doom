;;; scripts/packages-plan.el -*- lexical-binding: t; -*-
;; What scripts/packages-reload.sh works out in a process of its own, not in
;; your Emacs: PHASE (the environment) says what, DIR has its files.
;;
;; changed  which packages changed since DIR was noted: a line each, its name.
;;          STATE not needed.
;; plan     from DIR/state (`+my/packages-state') and straight's build cache,
;;          before and now: the packages to load, those changed and the loaded
;;          ones built on them, each after the ones it's built on. DIR/plan:
;;          KIND TAB PACKAGE TAB WHY TAB FILES TAB COMPILE each; DIR/graph; DIR/ask, for
;;          `+my/packages-held'.
;; hold     DIR/held's with what is built on them: DIR/held.tsv, PACKAGE TAB
;;          KIND TAB REASON each, and DIR/wait, for `+my/packages-wait'.
;; form     DIR/form for `+my/packages-load'.
;; config   the config's files that advise or configure what DIR/symbols has:
;;          DIR/config, a line each, from DIR/state's.
;;
;; CACHE: straight's build cache now. PULLED: the agent libraries pulled,
;; changed too.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(setq coding-system-for-read 'utf-8-emacs
      coding-system-for-write 'utf-8-emacs)

(defvar pp-dir (file-name-as-directory (getenv "DIR")))

(defun pp-file (name) (expand-file-name name pp-dir))

(defun pp-read (name)
  (with-temp-buffer
    (insert-file-contents (pp-file name))
    (read (current-buffer))))

(defun pp-write (name value)
  (with-temp-file (pp-file name) (prin1 value (current-buffer))))

(defun pp-lines (name)
  (with-temp-buffer
    (when (file-exists-p (pp-file name))
      (insert-file-contents (pp-file name)))
    (split-string (buffer-string) "\n" t)))

(defun pp-write-lines (name lines)
  (with-temp-file (pp-file name)
    (dolist (line lines) (insert line "\n"))))

(defun pp-words (variable) (split-string (or (getenv variable) "") " " t))

;; ====== WHAT CHANGED ======

(defun pp-cache (file)
  "FILE's, straight's build cache: PACKAGE -> (TIME DEPENDENCIES RECIPE)."
  (or (and (file-exists-p file)
           (with-temp-buffer
             (insert-file-contents file)
             (let (table)
               (condition-case nil
                   (while (not table)
                     (let ((form (read (current-buffer))))
                       (when (hash-table-p form) (setq table form))))
                 (error nil))
               table)))
      (make-hash-table :test #'equal)))

(defun pp-commits (name)
  "DIR/NAME's: REPOSITORY -> COMMIT."
  (let ((table (make-hash-table :test #'equal)))
    (dolist (line (pp-lines name) table)
      (pcase-let ((`(,repo ,commit) (split-string line "\t")))
        (puthash repo commit table)))))

(defun pp-recipe (entry)
  "What of ENTRY's recipe changes what is built, its commit the same."
  (let ((recipe (nth 2 entry)))
    (mapcar (lambda (key) (plist-get recipe key)) '(:files :repo :host :fork :local-repo))))

(defun pp-changed (cache)
  "The packages of CACHE whose repository's commit, or whose recipe, changed."
  (let ((cache-before (pp-cache (pp-file "cache")))
        (before (pp-commits "commits"))
        (now (pp-commits "commits-now"))
        changed)
    (maphash (lambda (package entry)
               (let* ((repo (or (plist-get (nth 2 entry) :local-repo) package))
                      (old (gethash repo before))
                      (new (gethash repo now))
                      (was (gethash package cache-before)))
                 (when (and new was old
                            (or (not (equal old new))
                                (not (equal (pp-recipe was) (pp-recipe entry)))))
                   (push package changed))))
             cache)
    (sort changed #'string<)))

;; ====== WHICH IS BUILT ON WHICH ======

(defun pp-owners (build)
  "FEATURE's name -> the package that has its file, in BUILD."
  (let ((owners (make-hash-table :test #'equal)))
    (dolist (dir (directory-files build t "\\`[^.]"))
      (when (file-directory-p dir)
        (let ((package (file-name-nondirectory dir)))
          (dolist (file (directory-files-recursively dir "\\.el\\'"))
            (let ((name (file-name-base file)))
              (when (or (equal name package) (not (gethash name owners)))
                (puthash name package owners)))))))
    owners))

(defun pp-required (file)
  "What FILE requires as it loads or compiles, its features' names."
  (when (file-exists-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (let ((regexp "(require[ \t\n]+'\\([^] \t\n()'\"]+\\)")
            found)
        (while (re-search-forward (concat "^" regexp) nil t)
          (push (match-string 1) found))
        (goto-char (point-min))
        (with-syntax-table emacs-lisp-mode-syntax-table
          (while (re-search-forward "^(eval-\\(?:when\\|and\\)-compile\\_>" nil t)
            (let ((end (save-excursion
                         (goto-char (match-beginning 0))
                         (condition-case nil (progn (forward-sexp) (point)) (error (point-max))))))
              (while (re-search-forward regexp end t)
                (push (match-string 1) found))
              (goto-char end))))
        (delete-dups found)))))

(defun pp-sort (items before)
  "ITEMS, each after those of them BEFORE gives for it; else as they are."
  (let ((seen (make-hash-table :test #'equal))
        sorted)
    (cl-labels ((visit (item)
                  (unless (gethash item seen)
                    (puthash item t seen)
                    (dolist (each (funcall before item))
                      (when (member each items) (visit each)))
                    (push item sorted))))
      (mapc #'visit items))
    (nreverse sorted)))

(defun pp-stale-p (package files build on affected declared)
  "Non-nil if PACKAGE is to be compiled again: one of its FILES is compiled
as it was when noted, or one of those it's built ON that is AFFECTED isn't
DECLARED as needed. Doom builds those declared itself, in order."
  (or (seq-difference (seq-intersection on affected) declared)
      (seq-some (lambda (file)
                  (let ((compiled (expand-file-name (concat package "/" file ".elc") build)))
                    (and (file-exists-p compiled)
                         (not (file-newer-than-file-p compiled (pp-file "id"))))))
                files)))

(defun pp-plan ()
  (let* ((state (pp-read "state"))
         (build (plist-get state :build))
         (cache (pp-cache (getenv "CACHE")))
         (pulled (pp-words "PULLED"))
         (changed (append (pp-changed cache) pulled))
         (owners (pp-owners build))
         (there (seq-filter (lambda (name) (file-directory-p (expand-file-name name build)))
                            (directory-files build nil "\\`[^.]")))
         (noted (pp-lines "packages"))
         (files (make-hash-table :test #'equal)) ; PACKAGE -> its files loaded
         (graph (make-hash-table :test #'equal)) ; PACKAGE -> those it's built on
         (requires (make-hash-table :test #'equal)) ; (PACKAGE . FILE) -> features
         loaded affected lines gone)
    (pcase-dolist (`(,package ,file . ,features) (plist-get state :files))
      (unless (member package loaded) (push package loaded))
      (if (and (member package there)
               (not (file-exists-p (expand-file-name (concat package "/" file ".el") build))))
          (push (cons package file) gone)
        (push file (gethash package files)))
      (let ((names (append (mapcar (lambda (feature) (format "%s" feature)) features)
                           (pp-required (expand-file-name (concat package "/" file ".el") build)))))
        (puthash (cons package file) names requires)
        (dolist (name names)
          (when-let* ((owner (gethash name owners)))
            (unless (equal owner package)
              (cl-pushnew owner (gethash package graph) :test #'equal))))))
    (setq loaded (nreverse loaded))
    (dolist (package loaded)
      (dolist (name (nth 1 (gethash package cache)))
        (unless (or (equal name package) (equal name "emacs"))
          (cl-pushnew name (gethash package graph) :test #'equal)))
      (puthash package (nreverse (gethash package files)) files))
    ;; Those changed, and those loaded built on one of them, through others.
    (setq affected (seq-filter (lambda (package) (member package changed)) loaded))
    (let ((more t))
      (while more
        (setq more nil)
        (dolist (package loaded)
          (unless (member package affected)
            (when (seq-intersection (gethash package graph) affected)
              (push package affected)
              (setq more t))))))
    (setq affected (pp-sort (seq-filter (lambda (package) (and (member package affected) (member package there)))
                                        loaded)
                            (lambda (package) (gethash package graph))))
    (let ((line (lambda (&rest fields) (push (string-join fields "\t") lines))))
      (dolist (package there)
        (unless (or (member package (plist-get state :load-path)) (member package noted))
          (funcall line "new" package "-" "-")))
      (dolist (package loaded)
        (unless (member package there)
          (funcall line "removed" package "-" "-")))
      (dolist (package changed)
        (unless (or (member package loaded) (member package pulled))
          (funcall line "unloaded" package "-" "-")))
      (dolist (package affected)
        (let* ((names (gethash package files))
               (library (file-name-absolute-p
                         (or (plist-get (nth 2 (gethash package cache)) :local-repo) "")))
               (sorted (pp-sort names
                                (lambda (file)
                                  (seq-filter (lambda (other)
                                                (member (file-name-nondirectory other)
                                                        (gethash (cons package file) requires)))
                                              names)))))
          (funcall line (if library "library" "load") package
                   (if (member package changed) "changed" "built")
                   (if sorted (string-join sorted " ") "-")
                   (if (pp-stale-p package names build (gethash package graph) affected
                                   (nth 1 (gethash package cache)))
                       "compile"
                     "compiled")))))
    (pcase-dolist (`(,package . ,file) gone)
      (when (member package affected)
        (push (format "gone\t%s\t-\t%s" package file) lines)))
    (pp-write-lines "plan" (nreverse lines))
    (let (all)
      (maphash (lambda (package on) (push (cons package on) all)) graph)
      (pp-write "graph" all))
    (pp-write "ask"
              (mapcar (lambda (package)
                        (let ((dir (expand-file-name package build)))
                          (list package
                                ;; A library's structs: lib-reload.sh's to ask.
                                (and (member package changed) (not (member package pulled)) t)
                                (seq-remove (lambda (file) (string-match-p "-\\(?:autoloads\\|pkg\\)\\.el\\'" file))
                                            (directory-files-recursively dir "\\.el\\'"))
                                (delq nil (mapcar (lambda (line)
                                                    (pcase-let ((`(,owner ,module) (split-string line "\t")))
                                                      (and (equal owner package) module)))
                                                  (pp-lines "modules"))))))
                      affected))))

;; ====== HELD BACK ======

(defun pp-hold ()
  "Each package of the plan held, for its own reason or as it's built on
one that is, now or since an earlier run."
  (let* ((own (pp-read "held"))
         (graph (pp-read "graph"))
         (waiting (plist-get (pp-read "state") :waiting))
         ;; PACKAGE -> the one it comes from.
         (held (delq nil (mapcar (pcase-lambda (`(,package ,kind . ,_))
                                   (and (eq kind 'held) (cons package package)))
                                 waiting)))
         lines wait)
    (dolist (line (pp-lines "plan"))
      (pcase-let ((`(,kind ,package . ,_) (split-string line "\t")))
        (when (member kind '("load" "library"))
          (let* ((reason (cdr (assoc package own)))
                 (before (nth 2 (assoc package waiting)))
                 (on (seq-some (lambda (name) (and (not (equal name package)) (assoc name held)))
                               (cdr (assoc package graph))))
                 (reason (cond (reason)
                               (on (format "built on %s" (cdr on)))
                               ((assoc package held) before))))
            (when reason
              (unless (assoc package held)
                (push (cons package (if (and on (not (assoc package own))) (cdr on) package)) held))
              (push (string-join (list package kind reason) "\t") lines)
              (push (list package 'held reason) wait))))))
    (pp-write-lines "held.tsv" (nreverse lines))
    (pp-write "wait" (nreverse wait))))

;; ====== LOADED ======

(defun pp-form ()
  "The form's file, for scripts/package-defaults.el to fill in."
  (with-temp-file (pp-file "form")
    (insert (format "(%S %S %S @CHANGED@ @FACES@)"
                    (getenv "PACKAGE") (equal (getenv "WHY") "changed") (pp-words "FILES")))))

;; ====== THE CONFIG'S FILES ======

(defconst pp-configuring
  '(after! with-eval-after-load eval-after-load use-package! use-package
    advice-add advice-remove defadvice! define-advice add-function
    cl-defmethod add-hook add-hook! remove-hook remove-hook!
    add-to-list push setf map! define-key keymap-set evil-define-key evil-define-key*
    evil-make-overriding-map set-keymap-parent
    set-face-attribute face-spec-set custom-set-faces! custom-theme-set-faces!
    set-default customize-set-variable put function-put)
  "Forms that advise or configure what their first arguments name.")

(defconst pp-setting '(setq setq! setq-default setopt setq-hook!)
  "Forms that set every other argument.")

(defun pp-named (argument)
  "The symbols ARGUMENT names: itself, quoted, or a list's."
  (pcase argument
    ((pred symbolp) (and argument (list argument)))
    (`(,(or 'quote 'function) ,what) (pp-named what))
    ((pred proper-list-p)
     (mapcan (lambda (each)
               (pcase each
                 ((pred symbolp) (and each (list each)))
                 (`(,(or 'quote 'function) ,(and what (pred symbolp))) (and what (list what)))))
             argument))))

(declare-function +my/reload--forms "reload")
(declare-function +my/reload--walk "reload")

(defun pp-configures-p (file symbols)
  "Non-nil if FILE, as it loads, advises or configures one of SYMBOLS."
  (catch 'yes
    (+my/reload--walk
     (+my/reload--forms file)
     (lambda (form)
       (when (proper-list-p form)
         (let ((named (cond ((memq (car form) pp-setting)
                             (cl-loop for (name _) on (cdr form) by #'cddr append (pp-named name)))
                            ((memq (car form) '(map! defadvice!))
                             (mapcan #'pp-named (copy-sequence (cdr form))))
                            ((memq (car form) pp-configuring)
                             (mapcan #'pp-named (seq-take (cdr form) 3))))))
           (when (seq-some (lambda (name) (gethash name symbols)) named)
             (throw 'yes t))))))
    nil))

(defun pp-config ()
  (load (expand-file-name "../config/emacs/reload.el" (file-name-directory load-file-name)) nil t t)
  (let ((symbols (make-hash-table :test #'eq)))
    (dolist (symbol (pp-read "symbols")) (puthash symbol t symbols))
    (pp-write-lines "config"
                    (seq-filter (lambda (file) (and (file-exists-p file) (pp-configures-p file symbols)))
                                (plist-get (pp-read "state") :config)))))

(pcase (getenv "PHASE")
  ("changed" (dolist (package (pp-changed (pp-cache (getenv "CACHE")))) (princ (concat package "\n"))))
  ("plan" (pp-plan))
  ("hold" (pp-hold))
  ("form" (pp-form))
  ("config" (pp-config)))
