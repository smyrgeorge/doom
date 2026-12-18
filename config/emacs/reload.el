;;; $DOOMDIR/config/emacs/reload.el -*- lexical-binding: t; -*-
;; This config's files a change touched loaded again into the running Emacs:
;; scripts/config-reload.sh's Emacs side (docs/config-reload.md). Loaded from
;; config/emacs.el; the script loads it again first, so it runs as it is now.

;; WHICH, IN WHICH ORDER
;; The changed files (config.el, config/**/*.el) your Emacs has loaded, in
;; the order Doom loads them: config.el's load!s in turn, each file's where
;; it loads them (`+my/reload--order'). Each loaded again from its file, and
;; a load! in it of:
;; - a file changed too: loaded there, in its place, once;
;; - a file loaded already, unchanged: skipped, it is as it is;
;; - a file your Emacs never loaded (a new part): loaded.
;; A changed file your Emacs hasn't loaded (a part loaded on first use, as
;; config/commit/'s with Magit): left, its new code loads when first used.
;; Each file's error caught: said (the file, the error), the others loaded.

;; AS LOADING IT ONCE
;; A file loaded again does again what it does as it loads: its defuns,
;; setqs, keys and hooks (add-hook, advice-add: the same function again, not
;; a second one) as loading it once. But, told from the file as it was (OLD)
;; against now:
;; - a defvar or defcustom doesn't set a variable already set: one whose
;;   default changed gets its new one, as a restart would, while its value
;;   is still its old default (told by running that, when it only gives a
;;   value: `+my/reload--pure-p'); a keymap changed in place (what holds it
;;   sees it), its evil states' maps kept. One customized, set since it
;;   loaded, or whose old default can't be told: kept, said;
;; - a defface doesn't set its face's spec again: one whose spec changed
;;   is, as eval-defun does, unless customized or a theme's (kept, said);
;; - a hook or an advice the file no longer adds isn't taken off: taken off
;;   (add-hook, add-hook!, advice-add, defadvice!, add-function);
;; - a repeating timer started as it loads runs twice: the earlier stopped;
;; - Doom's popup rules (set-popup-rule!) pushed again, keys waiting for a
;;   keymap not loaded yet (map!'s, evil's) waiting again: the later of the
;;   same dropped;
;; - a walk binding a map's keys into its evil states again binds evil's
;;   state maps into themselves, a level deeper each time (doom-0buf's
;;   freeze): such a map taken out, said;
;; - its caches (a hash table named ...cache) emptied.
;; What stays until a restart (docs/config-reload.md): a function, a key
;; binding the file no longer has; an (after! FEATURE ...) changed before
;; FEATURE loads (the block as it was runs too).

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

(defvar doom-user-dir)
(defvar +popup--display-buffer-alist)

;; ====== THE STATE OF A RELOAD ======

(defvar +my/reload--dir nil "This config's folder, as your Emacs loaded it.")
(defvar +my/reload--old-dir nil "The files as they were, by their names here.")
(defvar +my/reload--changed nil "The changed files' full names.")
(defvar +my/reload--done nil "File -> t, once loaded by this reload.")
(defvar +my/reload--added nil "What the changed files add to hooks and advise, now.")
(defvar +my/reload--lines nil "What's said: (KIND TEXT), the latest first.")
(defvar +my/reload--failed 0 "How many files failed.")

(defun +my/reload--say (kind format-string &rest args)
  "A line said (KIND: ok, info, warn, fail, restart): its cell."
  (car (push (list kind (apply #'format format-string args)) +my/reload--lines)))

(defun +my/reload--name (file)
  "FILE by its name in this config."
  (file-relative-name file +my/reload--dir))

;; ====== FILES AND THEIR FORMS ======

(defun +my/reload--el (path)
  "PATH (load!'s: no suffix, or .el) as the file it names, or nil."
  (let ((file (expand-file-name (if (string-suffix-p ".el" path) path (concat path ".el")))))
    (and (file-regular-p file) file)))

(defun +my/reload--loaded-p (file)
  "Non-nil if your Emacs has loaded FILE (its source, or compiled)."
  (or (assoc file load-history)
      (assoc (concat (file-name-sans-extension file) ".elc") load-history)))

(defun +my/reload--forms (file)
  "FILE's forms, read (those before one that doesn't read)."
  (when (and file (file-readable-p file))
    (with-temp-buffer
      (insert-file-contents file)
      (let (forms)
        (condition-case nil
            (while t (push (read (current-buffer)) forms))
          (error nil))
        (nreverse forms)))))

(defconst +my/reload--bodies
  '(quote function defun defmacro defsubst define-inline cl-defun cl-defmacro
    cl-defmethod cl-defgeneric lambda define-minor-mode define-globalized-minor-mode
    define-derived-mode defadvice! cl-flet cl-labels)
  "Forms whose insides run later (a function's body), not as the file loads.")

(defun +my/reload--walk (forms fn &optional all)
  "FN called on each form of FORMS and those inside them, but inside a
quote or (unless ALL) a function's body: what runs as the file loads."
  (cl-labels ((walk (form)
                (when (consp form)
                  (funcall fn form)
                  (unless (memq (car form) (if all '(quote) +my/reload--bodies))
                    (let ((tail form))
                      (while (consp tail)
                        (walk (car tail))
                        (setq tail (cdr tail))))))))
    (mapc #'walk forms)))

(defun +my/reload--loads (file)
  "The files FILE load!s, in order (a regexp over its text, not its forms
read: every file of the config is looked at, quickly; one in a comment
or a string skipped)."
  (let ((dir (file-name-directory file))
        found)
    (with-temp-buffer
      (set-syntax-table emacs-lisp-mode-syntax-table)
      (insert-file-contents file)
      (goto-char (point-min))
      (while (re-search-forward "(load! \"\\([^\"]+\\)\")" nil t)
        (unless (nth 8 (save-excursion (syntax-ppss (match-beginning 0)))) ; a comment's, a string's
          (when-let* ((part (+my/reload--el (expand-file-name (match-string 1) dir))))
            (push part found)))))
    (nreverse found)))

(defun +my/reload--order (dir)
  "This config's files in the order Doom loads them: config.el, then each
file its load!s name, where they name it (depth first)."
  (let ((seen (make-hash-table :test #'equal))
        order)
    (cl-labels ((walk (file)
                  (unless (gethash file seen)
                    (puthash file t seen)
                    (push file order)
                    (mapc #'walk (+my/reload--loads file)))))
      (walk (expand-file-name "config.el" dir)))
    (nreverse order)))

;; ====== DEFAULTS ======

(defconst +my/reload--value-functions
  '(expand-file-name file-name-as-directory file-name-directory abbreviate-file-name
    locate-user-emacs-file executable-find intern alist-get plist-get
    make-sparse-keymap make-keymap define-keymap copy-keymap make-composed-keymap)
  "Functions that give a value and do nothing else, besides those Emacs
marks so (`side-effect-free').")

(defconst +my/reload--keymap-setters
  '(define-key keymap-set keymap-unset set-keymap-parent suppress-keymap)
  "Functions changing a keymap, their first argument: in a default, on a
map it binds with let (the one it builds).")

(defun +my/reload--pure-p (form)
  "Non-nil if FORM, its macros expanded, only gives a value: it calls
functions that give one and do nothing else, or build a keymap of its own.
Run, it tells a default's value without doing anything."
  (condition-case nil
      (cl-labels
          ((all (forms bound) (seq-every-p (lambda (form) (pure form bound)) forms))
           (pure (form bound)
             (cond
              ((atom form) t)
              ((memq (car form) '(quote function)) t)
              ((memq (car form) '(let let*))
               (let ((names (append (mapcar (lambda (b) (if (consp b) (car b) b)) (cadr form)) bound)))
                 (and (seq-every-p (lambda (b) (or (atom b) (pure (cadr b) names))) (cadr form))
                      (all (cddr form) names))))
              ((eq (car form) 'cond)
               (seq-every-p (lambda (clause) (all clause bound)) (cdr form)))
              ((memq (car form) '(if and or progn prog1 prog2))
               (all (cdr form) bound))
              ((not (symbolp (car form))) nil)
              ((memq (car form) +my/reload--keymap-setters)
               (and (memq (cadr form) bound) (all (cddr form) bound)))
              ((or (function-get (car form) 'side-effect-free)
                   (and (memq (car form) +my/reload--value-functions)
                        (not (memq :keymap form))))
               (all (cdr form) bound)))))
        (pure (macroexpand-all form) nil))
    (error nil)))

(defun +my/reload--defaults (forms)
  "The variables FORMS define with a default: ((VARIABLE LOCAL DEFAULT)...),
LOCAL non-nil for a buffer-local one."
  (let (found)
    (+my/reload--walk forms
                      (lambda (form)
                        (pcase form
                          (`(,(and head (or 'defvar 'defcustom 'defvar-local)) ,(and variable (pred symbolp)) ,default . ,_)
                           (push (list variable (eq head 'defvar-local) default) found))
                          (`(defvar-keymap ,(and variable (pred symbolp)) . ,_)
                           (pcase (ignore-errors (macroexpand-1 form))
                             (`(defvar ,_ ,default . ,_) (push (list variable nil default) found)))))))
    (nreverse found)))

(defun +my/reload--aux-p (element)
  "Non-nil if ELEMENT of a keymap is an evil state's map: (STATE . KEYMAP)."
  (and (consp element)
       (symbolp (car element))
       (string-suffix-p "-state" (symbol-name (car element)))
       (keymapp (cdr element))))

(defun +my/reload--own (map)
  "MAP's own elements, not its parent's."
  (let ((tail (cdr map))
        own)
    (while (and (consp tail) (not (eq (car tail) 'keymap)))
      (push (car tail) own)
      (setq tail (cdr tail)))
    (nreverse own)))

(defun +my/reload--bindings (map)
  "MAP's own elements but evil's states' maps."
  (seq-remove #'+my/reload--aux-p (+my/reload--own map)))

(defun +my/reload--value (form)
  "(VALUE) FORM gives, if it only gives one (`+my/reload--pure-p'); nil."
  (and (+my/reload--pure-p form)
       (condition-case nil (list (eval form t)) (error nil))))

(defun +my/reload--customized-p (variable)
  (or (get variable 'saved-value)
      (get variable 'customized-value)
      (get variable 'theme-value)))

(defun +my/reload--variables (old new)
  "Before a file loads again, its variables whose default changed from OLD's
\(its forms as they were) to NEW's (as they are): the ones to set emptied,
for its load to set them, as a restart does; a keymap changed in place.
\((EMPTIED...) (LOCALS...) (AGAIN...) (KEPT...)): EMPTIED (VARIABLE .
VALUE), set back if its load doesn't set it; LOCALS (VARIABLE . DEFAULT),
a buffer-local one's default to set after."
  (let ((before (+my/reload--defaults old))
        emptied locals again kept)
    (pcase-dolist (`(,variable ,local ,default) (+my/reload--defaults new))
      (let ((was (assq variable before)))
        (when (and was
                   (default-boundp variable)
                   (not (equal (nth 2 was) default))
                   (not (assq variable emptied))
                   (not (memq variable (append again kept (mapcar #'car locals)))))
          (condition-case nil
              (let ((value (default-value variable))
                    (old-value (and (not (+my/reload--customized-p variable))
                                    (+my/reload--value (nth 2 was)))))
                (cond
                 ((not old-value) (push variable kept))
                 ;; A keymap: what holds it (a mode, a text property) keeps
                 ;; it, its bindings changed in place, evil's states' maps
                 ;; (bound by the file's map!s, or another's) kept.
                 ((and (consp value) (keymapp value) (keymapp (car old-value)))
                  (let ((map (and (equal (+my/reload--bindings value) (+my/reload--bindings (car old-value)))
                                  (car (+my/reload--value default)))))
                    (if (not (keymapp map))
                        (push variable kept)
                      (setcdr value (append (seq-filter #'+my/reload--aux-p (+my/reload--own value))
                                            (+my/reload--own map)
                                            (or (keymap-parent map) (keymap-parent value))))
                      (push variable again))))
                 ((not (equal value (car old-value))) (push variable kept))
                 ((or local (with-temp-buffer (local-variable-if-set-p variable)))
                  (if (+my/reload--pure-p default)
                      (push (cons variable default) locals)
                    (push variable kept)))
                 (t
                  (push (cons variable value) emptied)
                  (with-temp-buffer (makunbound variable)))))
            ;; Not told (a keymap bound into itself, `equal' lost in it):
            ;; kept.
            (error (push variable kept))))))
    (list emptied locals again kept)))

;; ====== FACES ======

(defun +my/reload--face-specs (forms)
  "The faces FORMS define: ((FACE . SPEC)...)."
  (let (found)
    (+my/reload--walk forms
                      (lambda (form)
                        (pcase form
                          (`(defface ,(and face (pred symbolp)) ,spec . ,_)
                           (push (cons face spec) found)))))
    found))

(defun +my/reload--faces (old new)
  "Faces whose defface's spec changed from OLD's forms to NEW's: emptied,
for their defface to set them again, as eval-defun does. Customized, a
theme's, or set since (set-face-attribute): kept. ((EMPTIED...) (KEPT...)),
EMPTIED (FACE . SPEC)."
  (let ((before (+my/reload--face-specs old))
        emptied kept)
    (pcase-dolist (`(,face . ,spec) (+my/reload--face-specs new))
      (let ((was (assq face before)))
        (when (and was (not (equal (cdr was) spec)) (get face 'face-defface-spec))
          (if (or (get face 'saved-face)
                  (get face 'customized-face)
                  (get face 'theme-face)
                  (get face 'face-override-spec)
                  (get face 'face-modified))
              (push face kept)
            (push (cons face (get face 'face-defface-spec)) emptied)
            (put face 'face-defface-spec nil)))))
    (list emptied kept)))

;; ====== HOOKS AND ADVICE ======

(defun +my/reload--function (form)
  "The function FORM gives a hook or an advice: a symbol (#\\='F, \\='F,
\(defun F ...)), a lambda's form; nil if neither."
  (pcase form
    (`(,(or 'function 'quote) ,(and f (pred symbolp))) (and f (not (keywordp f)) f))
    (`(,(or 'defun 'cl-defun) ,(and f (pred symbolp)) . ,_) f)
    (`(function (lambda . ,_)) form)
    (`(lambda . ,_) form)))

(defun +my/reload--symbols (form)
  "The symbols FORM names: #\\='S, \\='S, \\='(S...)."
  (pcase form
    (`(,(or 'function 'quote) ,(and s (pred symbolp))) (list s))
    (`(quote ,(and symbols (pred proper-list-p))) (seq-filter #'symbolp symbols))))

(defun +my/reload--hooks (forms)
  "What FORMS add as they load: ((hook HOOK FUNCTION) (advice SYMBOL
FUNCTION) (function PLACE FUNCTION)...), FUNCTION a symbol or a lambda's
form."
  (let (found)
    (+my/reload--walk
     forms
     (lambda (form)
       (pcase form
         (`(add-hook (quote ,(and hook (pred symbolp))) ,fn . ,rest)
          (when-let* (((not (nth 1 rest)))     ; not a buffer's own
                      (f (+my/reload--function fn)))
            (push (list 'hook hook f) found)))
         (`(add-hook! ,hooks . ,rest)
          (let ((hooks (pcase hooks
                         (`(quote ,(and h (pred symbolp))) (list h))
                         (`(quote ,(and hs (pred proper-list-p))) hs)
                         ((pred symbolp) (list (intern (format "%s-hook" hooks))))
                         ((pred proper-list-p) (mapcar (lambda (h) (intern (format "%s-hook" h))) hooks))))
                local)
            (while (keywordp (car rest))
              (when (memq (car rest) '(:local :remove)) (setq local t))
              (when (eq (car rest) :depth) (pop rest))
              (pop rest))
            (unless local
              (dolist (fn rest)
                (when-let* ((f (+my/reload--function fn)))
                  (dolist (hook hooks)
                    (when (symbolp hook) (push (list 'hook hook f) found))))))))
         (`(advice-add ,place ,_ ,fn . ,_)
          (when-let* ((f (+my/reload--function fn)))
            (dolist (symbol (+my/reload--symbols place))
              (push (list 'advice symbol f) found))))
         (`(defadvice! ,(and name (pred symbolp)) ,_ . ,rest)
          (when (stringp (car rest)) (pop rest))
          (while (keywordp (car rest))
            (pop rest)
            (dolist (symbol (+my/reload--symbols (pop rest)))
              (push (list 'advice symbol name) found))))
         (`(add-function ,_ ,(and place (pred symbolp)) ,fn . ,_)
          (when-let* ((f (+my/reload--function fn)))
            (when (symbolp f) (push (list 'function place f) found)))))))
    (nreverse found)))

(defun +my/reload--unhook (old new)
  "What OLD's forms added that NEW's no longer do (nor another changed
file's: moved there), taken off: its lines."
  (let ((now (+my/reload--hooks new))
        said)
    (pcase-dolist ((and entry `(,kind ,where ,fn)) (+my/reload--hooks old))
      (unless (or (member entry now) (member entry +my/reload--added))
        (let ((function (if (symbolp fn) fn (ignore-errors (eval fn t)))))
          (when function
            (pcase kind
              ('hook
               (when (and (default-boundp where)
                          (let ((value (default-value where)))
                            (if (functionp value) (equal value function) (member function value))))
                 (remove-hook where function)
                 (push (format "%s from %s" (if (symbolp fn) fn "a lambda") where) said)))
              ('advice
               (when (advice-member-p function where)
                 (advice-remove where function)
                 (push (format "%s's advice %s" where (if (symbolp fn) fn "a lambda")) said)))
              ('function
               (when (and (default-boundp where)
                          (advice-function-member-p function (default-value where)))
                 (eval `(remove-function ,where #',function) t)
                 (push (format "%s from %s" fn where) said))))))))
    (nreverse said)))

;; ====== AFTER A LOAD ======

(defun +my/reload--timers (before)
  "Repeating timers started since BEFORE (the timers then) as one then
was, the same function and arguments: the earlier of each stopped. Their
functions."
  (let (stopped)
    (dolist (timer (append timer-list timer-idle-list))
      (when (and (not (memq timer before)) (timer--repeat-delay timer))
        (dolist (old before)
          (when (and (or (memq old timer-list) (memq old timer-idle-list))
                     (timer--repeat-delay old)
                     (eq (null (timer--idle-delay old)) (null (timer--idle-delay timer)))
                     (equal (timer--function old) (timer--function timer))
                     (equal (timer--args old) (timer--args timer)))
            (cancel-timer old)
            (push (timer--function timer) stopped)))))
    stopped))

(defun +my/reload--empty-caches (file)
  "The hash tables FILE defines named ...cache... emptied."
  (when-let* ((entry (assoc file load-history)))
    (dolist (item (cdr entry))
      (when (and (symbolp item)
                 (string-match-p "cache" (symbol-name item))
                 (default-boundp item)
                 (hash-table-p (default-value item)))
        (clrhash (default-value item))))))

(defun +my/reload--nested-states ()
  "Evil's state maps bound inside a state's map (a walk binding a map's
keys into its evil states again, as doom-0buf's did: a level deeper each
time, till Emacs froze), in the keymaps variables hold: taken out. Each
said, MAP (STATE). Only each map's own elements are looked at: walking a
map's parents (map-keymap) over such maps took a minute."
  (let (found)
    (mapatoms
     (lambda (symbol)
       (when (and (default-boundp symbol) (not (keywordp symbol)))
         (let ((map (default-value symbol)))
           (when (and (consp map) (eq (car map) 'keymap))
             (dolist (aux (seq-filter #'+my/reload--aux-p (+my/reload--own map)))
               (let ((tail (cdr aux))
                     cut)
                 (while (and (consp (cdr tail)) (not (eq (cadr tail) 'keymap)))
                   (if (+my/reload--aux-p (cadr tail))
                       (progn (setcdr tail (cddr tail)) (setq cut t))
                     (setq tail (cdr tail))))
                 (when cut
                   (push (format "%s (%s)" symbol (car aux)) found)))))))))
    (sort found #'string<)))

(defun +my/reload--popup-rules ()
  "Doom's popup rules pushed again (`set-popup-rule!'): the later of each
dropped, the first being the one used."
  (when (and (boundp '+popup--display-buffer-alist) (consp +popup--display-buffer-alist))
    (let* ((was +popup--display-buffer-alist)
           (rules (seq-uniq was (lambda (a b) (equal (car-safe a) (car-safe b))))))
      (unless (= (length rules) (length was))
        (setq +popup--display-buffer-alist rules)
        (when (eq display-buffer-alist was)
          (setq display-buffer-alist rules))))))

(defun +my/reload--pending-keys ()
  "Keys bound into a keymap not there yet (its package not loaded) wait
for it on `after-load-functions': evil's and general's (Doom's map!)
delays, a function of its own each (an uninterned symbol), one more each
load. The later of the same dropped."
  (let (seen)
    (dolist (fn (default-value 'after-load-functions))
      (when (and (symbolp fn)
                 (not (eq fn (intern-soft (symbol-name fn))))
                 (fboundp fn))
        (let ((key (cl-subst 'self fn (symbol-function fn))))
          (if (member key seen)
              (remove-hook 'after-load-functions fn)
            (push key seen)))))))

;; ====== LOADING ======

(defmacro +my/reload--guard (name &rest body)
  "BODY's value, nil if it fails: said, NAME the file it was for."
  (declare (indent 1))
  `(condition-case err
       (progn ,@body)
     (error (+my/reload--say 'warn "%s: not compared with how it was: %s" ,name (error-message-string err))
            nil)))

(defun +my/reload--load (file &optional new)
  "FILE (a full name) loaded again, as above; NEW: your Emacs never loaded
it. Non-nil if it loaded."
  (puthash file t +my/reload--done)
  (let* ((name (+my/reload--name file))
         (line (+my/reload--say 'ok "%s" name))
         (old-file (and +my/reload--old-dir (expand-file-name name +my/reload--old-dir)))
         (old (and old-file (file-readable-p old-file) (+my/reload--forms old-file)))
         (now (and old (+my/reload--forms file)))
         (start (float-time))
         ;; Copied whole: a timer started goes into the lists in place.
         (timers (append timer-list timer-idle-list nil))
         (unhooked (and old (+my/reload--guard name (+my/reload--unhook old now))))
         (variables (or (and old (+my/reload--guard name (+my/reload--variables old now)))
                        (list nil nil nil nil)))
         (faces (or (and old (+my/reload--guard name (+my/reload--faces old now)))
                    (list nil nil)))
         (emptied (nth 0 variables))
         (again (nth 2 variables))
         (kept (nth 3 variables))
         faces-again
         (loaded
          (unwind-protect
              (condition-case err
                  (progn
                    (load file nil t t)
                    t)
                (error
                 (cl-incf +my/reload--failed)
                 (setcar line 'fail)
                 (setcar (cdr line)
                         (format "%s: %s" name (replace-regexp-in-string
                                                "[\n\t]+" " " (error-message-string err))))
                 nil))
            ;; Its load not reaching a variable's defvar (an error before
            ;; it, or in an after! not run yet): as it was, kept.
            (pcase-dolist (`(,variable . ,value) emptied)
              (if (default-boundp variable)
                  (unless (equal (default-value variable) value)
                    (push variable again))
                (set-default variable value)
                (push variable kept)))
            (pcase-dolist (`(,face . ,spec) (car faces))
              (if (get face 'face-defface-spec)
                  (push face faces-again)
                (put face 'face-defface-spec spec))))))
    (when loaded
      (pcase-dolist (`(,variable . ,default) (nth 1 variables))
        (condition-case nil
            (progn (set-default variable (eval default t))
                   (push variable again))
          (error (push variable kept))))
      (+my/reload--empty-caches file)
      (setcar (cdr line) (format "%s%s (%.2f s)" name (if new ", new" "") (- (float-time) start))))
    (when-let* ((stopped (+my/reload--timers timers)))
      (+my/reload--say 'info "%s: its timer started again, the one before stopped: %s"
                       name (mapconcat (lambda (f) (if (symbolp f) (symbol-name f) "a lambda")) stopped ", ")))
    (when unhooked
      (+my/reload--say 'info "%s: no longer added, taken off: %s" name (string-join unhooked ", ")))
    (when again
      (+my/reload--say 'info "%s: set to its new default: %s" name (+my/reload--names again)))
    (when kept
      (+my/reload--say 'restart "%s: its default changed, kept as it is (customized, set since it loaded, or not told): %s"
                       name (+my/reload--names kept)))
    (when faces-again
      (+my/reload--say 'info "%s: face set to its new spec: %s" name (+my/reload--names faces-again)))
    (when (cadr faces)
      (+my/reload--say 'restart "%s: its face spec changed, kept as it is (customized, or a theme's): %s"
                       name (+my/reload--names (cadr faces))))
    loaded))

(defun +my/reload--names (symbols)
  (mapconcat #'symbol-name (sort (delete-dups (copy-sequence symbols)) #'string<) ", "))

(defun +my/reload--doom-load (load path &optional noerror)
  "Doom's `doom-load' (LOAD, load!'s) while reloading: a file of this
config loaded again if changed (in its place, once), skipped if loaded and
unchanged, loaded if new; the others as Doom loads them."
  (let ((file (+my/reload--el path)))
    (cond ((not (and file (string-prefix-p +my/reload--dir file)))
           (funcall load path noerror))
          ((gethash file +my/reload--done) t)
          ((member file +my/reload--changed)
           (+my/reload--load file (not (+my/reload--loaded-p file)))
           t)
          ((+my/reload--loaded-p file) t)
          (t (+my/reload--load file t) t))))

(defun +my/reload (files &optional old-dir report)
  "FILES of this config (names in `doom-user-dir': config.el, config/...el)
loaded again into this Emacs, as the file's commentary says. OLD-DIR: each
as it was before they changed, by the same name (none: new). REPORT: a
file the lines said are written to, KIND TAB TEXT each (ok, info, warn,
fail, restart). The number of files that failed."
  (let* ((+my/reload--dir (file-name-as-directory (expand-file-name doom-user-dir)))
         (+my/reload--old-dir (and old-dir (file-name-as-directory (expand-file-name old-dir))))
         (+my/reload--changed (mapcar (lambda (file) (expand-file-name file +my/reload--dir)) files))
         (+my/reload--done (make-hash-table :test #'equal))
         (+my/reload--added (mapcan (lambda (file) (ignore-errors (+my/reload--hooks (+my/reload--forms file))))
                                    +my/reload--changed))
         (+my/reload--lines nil)
         (+my/reload--failed 0)
         (order (+my/reload--order +my/reload--dir))
         (rank (lambda (file) (or (seq-position order file) (length order))))
         (inhibit-message t))
    (advice-add 'doom-load :around #'+my/reload--doom-load '((name . +my/reload)))
    (unwind-protect
        (dolist (file (sort (copy-sequence +my/reload--changed)
                            (lambda (a b)
                              (let ((ra (funcall rank a)) (rb (funcall rank b)))
                                (if (= ra rb) (string< a b) (< ra rb))))))
          (cond ((gethash file +my/reload--done))
                ((not (file-exists-p file))
                 (+my/reload--say 'restart "%s: gone, what it defined stays" (+my/reload--name file)))
                ((+my/reload--loaded-p file) (+my/reload--load file))))
      (advice-remove 'doom-load '+my/reload))
    (dolist (file +my/reload--changed)
      (when (and (file-exists-p file) (not (gethash file +my/reload--done)))
        (+my/reload--say 'info "%s: not loaded in your Emacs, its new code loads when first used"
                         (+my/reload--name file))))
    (when-let* ((nested (+my/reload--nested-states)))
      (+my/reload--say 'warn "evil's state maps bound into themselves (a key walk binding a map's evil states again, as doom-0buf's), taken out: %s"
                       (string-join nested ", ")))
    (+my/reload--popup-rules)
    (+my/reload--pending-keys)
    (when report
      (with-temp-file report
        (pcase-dolist (`(,kind ,text) (reverse +my/reload--lines))
          (insert (format "%s\t%s\n" kind (replace-regexp-in-string "[\n\t]+" " " text))))))
    +my/reload--failed))
