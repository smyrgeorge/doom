;;; $DOOMDIR/config/emacs/structs.el -*- lexical-binding: t; -*-
;; Structs (cl-defstruct) and classes (defclass) whose slots a change moved,
;; while the running Emacs holds records of them: what scripts/lib-reload.sh,
;; scripts/config-reload.sh and scripts/packages-reload.sh ask before they load
;; anything. Loaded from config/emacs.el; the scripts load it again first, so
;; it runs as it is now.

;; A struct's accessors are compiled to fixed positions. A slot added, removed
;; or moved, and the code loaded again reads and writes the records made
;; before it in the wrong places: a running crew's agents took a buffer for
;; their state (doom-8wkz). Making the records again isn't enough: a live
;; session's handlers, compiled before, keep the old positions. So nothing is
;; loaded, and Emacs is to restart.

;; The new slots are read from the files, nothing of them run; the old ones
;; from Emacs (`cl-struct-slot-info'). The records are looked for from the
;; variables of the agent packages and of this config, what buffers, timers
;; and processes have, through lists, vectors, hash tables, records and
;; closures. Not done in `+my/structs-seconds': taken as held. For a package
;; (EVERYWHERE), from every variable and symbol property, as its records can
;; be anyone's (transient's menus are properties of their commands).

;; A class's objects are records too, their slots found by place in the class
;; they were made with, its methods compiled for the new one: the same.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defvar byte-compile-warnings)

(defvar +my/structs-seconds 3
  "Seconds to look for a struct's records at most; then taken as held.")

(defun +my/structs--read (files)
  "The structs FILES define: (NAME PARENT SLOTS) each, as written."
  (let (structs)
    (dolist (file files)
      (with-temp-buffer
        (insert-file-contents file)
        (with-syntax-table emacs-lisp-mode-syntax-table
          (while (re-search-forward "^[ \t]*(cl-defstruct[ \t\n]" nil t)
            (let ((next (point)))
              (goto-char (match-beginning 0))
              (pcase-let* ((`(,_ ,name . ,slots) (read (current-buffer)))
                           (options (and (consp name) (cdr name))))
                (push (list (if (consp name) (car name) name)
                            (cadr (seq-find (lambda (option) (eq (car-safe option) :include)) options))
                            (mapcar (lambda (slot) (if (consp slot) (car slot) slot))
                                    (if (stringp (car slots)) (cdr slots) slots)))
                      structs))
              (goto-char next))))))
    structs))

(defun +my/structs--read-classes (files)
  "The classes FILES define with defclass: (NAME PARENTS SLOTS) each, as
written, without the slots the whole class shares (:allocation :class)."
  (let (classes)
    (dolist (file files)
      (with-temp-buffer
        (insert-file-contents file)
        (with-syntax-table emacs-lisp-mode-syntax-table
          (while (re-search-forward "^[ \t]*(defclass[ \t\n]" nil t)
            (let ((next (point)))
              (goto-char (match-beginning 0))
              (pcase-let ((`(,_ ,name ,parents ,slots . ,_) (read (current-buffer))))
                (push (list name parents
                            (delq nil (mapcar (lambda (slot)
                                                (cond ((symbolp slot) slot)
                                                      ((memq (plist-get (cdr slot) :allocation) '(:class (quote :class))) nil)
                                                      (t (car slot))))
                                              slots)))
                      classes))
              (goto-char next))))))
    classes))

(defun +my/structs--here (name)
  "Struct or class NAME's slots in this Emacs, in order; `none' if it has no
NAME."
  (let ((class (cl-find-class name)))
    (cond ((cl-typep class 'cl-structure-class)
           (remq 'cl-tag-slot (mapcar #'car (cl-struct-slot-info name))))
          ((and (fboundp 'eieio--class-p) (eieio--class-p class))
           (mapcar #'cl--slot-descriptor-name (append (cl--class-slots class) nil)))
          (t 'none))))

(defun +my/structs--new-class (class classes)
  "CLASS's slots, its parents' first, each once: a parent's of CLASSES, else
Emacs's."
  (pcase-let ((`(,_ ,parents ,slots) class))
    (seq-uniq (append (mapcan (lambda (parent)
                                (if-let* ((known (assq parent classes)))
                                    (+my/structs--new-class known classes)
                                  (let ((here (+my/structs--here parent)))
                                    (and (listp here) (copy-sequence here)))))
                              parents)
                      slots)
              #'eq)))

(defun +my/structs--new (struct structs)
  "STRUCT's slots, its parent's first: that one's of STRUCTS, else Emacs's."
  (pcase-let ((`(,_ ,parent ,slots) struct))
    (append (when parent
              (let ((known (assq parent structs)))
                (if known
                    (+my/structs--new known structs)
                  (let ((here (+my/structs--here parent)))
                    (if (eq here 'none) nil here)))))
            slots)))

(defun +my/structs--gone (files structs)
  "The structs Emacs loaded from FILES that STRUCTS hasn't."
  (let ((names (mapcar #'file-name-base files))
        (files (mapcar #'file-truename files))
        gone)
    (pcase-dolist (`(,file . ,items) load-history)
      (when (and (stringp file)
                 (member (file-name-base file) names)
                 (member (file-truename (concat (file-name-sans-extension file) ".el")) files))
        (dolist (item items)
          (when (and (eq (car-safe item) 'define-type)
                     (not (assq (cdr item) structs))
                     (listp (+my/structs--here (cdr item))))
            (cl-pushnew (cdr item) gone)))))
    gone))

(defun +my/structs--difference (old new)
  "What changed from the slots OLD to NEW, in words."
  (let ((added (seq-difference new old #'eq))
        (removed (seq-difference old new #'eq))
        (names (lambda (slots) (mapconcat #'symbol-name slots ", "))))
    (string-join
     (delq nil
           (list (and added (concat "added " (funcall names added)))
                 (and removed (concat "removed " (funcall names removed)))
                 (and (not (equal (seq-intersection old new #'eq) (seq-intersection new old #'eq)))
                      (concat "reordered, now " (funcall names new)))))
     "; ")))

(defun +my/structs--roots (&optional everywhere)
  "Where records are looked for from. EVERYWHERE: every variable, and the
symbols' properties, too."
  (let ((roots (list timer-list timer-idle-list)))
    (mapatoms (lambda (symbol)
                (when everywhere
                  (push (symbol-plist symbol) roots))
                (when (and (boundp symbol)
                           (if everywhere
                               (not (memq symbol '(load-history obarray roots)))
                             (string-match-p "\\`\\(?:agent-\\|\\+my/\\)" (symbol-name symbol))))
                  (push (symbol-value symbol) roots)
                  (when (default-boundp symbol)
                    (push (default-value symbol) roots)))))
    (dolist (process (process-list))
      (push (list (process-plist process) (process-filter process) (process-sentinel process)) roots))
    (dolist (buffer (buffer-list))
      (dolist (local (buffer-local-variables buffer))
        (when (and (consp local) (not (eq (car local) 'buffer-undo-list)))
          (push (cdr local) roots)))
      (with-current-buffer buffer
        (save-restriction
          (widen)
          (dolist (overlay (overlays-in (point-min) (point-max)))
            (push (overlay-properties overlay) roots)))))
    roots))

(defun +my/structs--held (names roots seconds)
  "Those of the structs NAMES that ROOTS lead to a record of, or of a
struct including it. All those left, after SECONDS."
  (let ((seen (make-hash-table :test #'eq))
        (kinds (make-hash-table :test #'eq)) ; a record's type -> those of NAMES it is
        (end (+ (float-time) seconds))
        (count 0)
        (left names)
        held)
    (while (and left roots)
      (let ((value (pop roots)))
        (when (and (or (consp value) (vectorp value) (recordp value) (hash-table-p value) (functionp value))
                   (not (symbolp value))
                   (not (gethash value seen)))
          (puthash value t seen)
          (setq count (1+ count))
          (when (and (zerop (% count 10000)) (> (float-time) end))
            (setq held (append left held)
                  left nil))
          (cond ((consp value)
                 (push (cdr value) roots)
                 (push (car value) roots))
                ((hash-table-p value)
                 (maphash (lambda (key each) (push key roots) (push each roots)) value))
                ;; A closure's own values: its constants, or its environment.
                ((functionp value)
                 (when (or (byte-code-function-p value)
                           (and (fboundp 'interpreted-function-p) (interpreted-function-p value)))
                   (push (aref value 2) roots)))
                (t
                 (when (recordp value)
                   (let* ((type (type-of value))
                          (known (gethash type kinds 'unknown)))
                     (when (eq known 'unknown)
                       (setq known (let ((class (cl-find-class type)))
                                     (and class (seq-intersection names (cl--class-allparents class) #'eq))))
                       (puthash type known kinds))
                     (dolist (name known)
                       (when (memq name left)
                         (push name held)
                         (setq left (remq name left))))))
                 ;; Not in a class itself: it holds an object of its own.
                 (unless (and (recordp value)
                              (memq (type-of value) '(eieio--class cl-structure-class)))
                   (dotimes (i (length value))
                     (push (aref value i) roots))))))))
    held))

(defun +my/structs-changed (files &optional everywhere)
  "The structs and classes of FILES, as they are now, that can't be loaded
into this Emacs: their slots changed, and it holds records of them. \"NAME:
what changed\" each, a | between them; empty if none. EVERYWHERE:
`+my/structs--roots''s."
  (let* ((structs (+my/structs--read files))
         (classes (+my/structs--read-classes files))
         (changed (delq nil
                        (mapcar (lambda (struct)
                                  (let ((old (+my/structs--here (car struct)))
                                        (new (+my/structs--new struct structs)))
                                    (unless (or (eq old 'none) (equal old new))
                                      (cons (car struct) (+my/structs--difference old new)))))
                                structs))))
    (dolist (class classes)
      (let ((old (+my/structs--here (car class)))
            (new (+my/structs--new-class class classes)))
        (unless (or (eq old 'none) (equal old new))
          (push (cons (car class) (+my/structs--difference old new)) changed))))
    (dolist (name (+my/structs--gone files (append structs classes)))
      (push (cons name "gone") changed))
    (when changed
      ;; Interpreted, it takes ten times as long. Its package first: a `let' of
      ;; its option would be in its way.
      (require 'bytecomp)
      (let ((byte-compile-warnings nil))
        (unless (byte-code-function-p (symbol-function '+my/structs--held))
          (byte-compile '+my/structs--held)))
      (let* ((names (mapcar #'car changed))
             ;; One made of lists or vectors: its records can't be told.
             (untold (seq-filter (lambda (name)
                                       (let ((class (cl-find-class name)))
                                         (and (cl-typep class 'cl-structure-class)
                                              (cl--struct-class-type class))))
                                     names))
             (held (append untold
                           (+my/structs--held (seq-difference names untold #'eq)
                                              (+my/structs--roots everywhere) +my/structs-seconds))))
        (setq changed (seq-filter (lambda (each) (memq (car each) held)) changed))))
    (mapconcat (lambda (each) (format "%s: %s" (car each) (cdr each)))
               (sort changed (lambda (a b) (string< (car a) (car b))))
               "|")))
