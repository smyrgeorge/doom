;;; tests/unit/test-features.el -*- lexical-binding: t; -*-
;; run.sh: slow
;; Whole features turned off from .local/init.el (config/emacs/features.el,
;; docs/local.md): `+my/feature!' loading a feature unless it's off,
;; `+my/feature-p', the warning of a name that can't be off. Then the whole
;; config, each time in an Emacs of its own (this file, loaded there, its
;; `+test-features--child'), with a .local/init.el of the test's turning off:
;; each feature that can be off alone, all of them at once, a feature the
;; others need and no feature (refused), none (the list empty). It loads with
;; no error, the features off not loaded, every other one loaded, and no hook,
;; function variable or key left holding a function of a feature off.

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it
(defvar +my/features-off nil)           ; config.el's, let-bound here
(setq native-comp-enable-subr-trampolines nil) ; mocking primitives compiles none

(defconst +test-features--file (or load-file-name buffer-file-name) "This file.")

(defun +test-features--write (file text)
  "FILE (a full name) written with TEXT, its folders made."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text)))

(defun +test-features--warnings (fn)
  "The warnings FN, called, gave: their messages."
  (let (warnings)
    (cl-letf (((symbol-function 'display-warning)
               (lambda (_type message &rest _) (push message warnings))))
      (funcall fn))
    (nreverse warnings)))

;; ====== THE MACRO, THE PREDICATE, THE WARNING ======

(defvar +test-features--log nil "The test's features loaded, the latest first.")

(ert-deftest features/feature-p ()
  "On unless named in `+my/features-off'; a name alone, not in a list, as
its list."
  (let ((+my/features-off '(email telegram)))
    (should-not (+my/feature-p 'email))
    (should-not (+my/feature-p 'telegram))
    (should (+my/feature-p 'calendar)))
  (let ((+my/features-off nil))
    (should (+my/feature-p 'email)))
  (let ((+my/features-off 'email))
    (should-not (+my/feature-p 'email))
    (should (+my/feature-p 'calendar))))

(ert-deftest features/feature!-loads-unless-off ()
  "A config of the test's, config.el loading config/a and config/b with
`+my/feature!': b turned off, only a loads; both said to be features that
can be off."
  (let* ((dir (file-name-as-directory (+test-tmp-file "macro/")))
         (+my/features-optional nil)
         (+my/features-off '(b))
         (+test-features--log nil))
    (+test-features--write (expand-file-name "config.el" dir) "(+my/feature! a)\n(+my/feature! b)\n")
    (dolist (name '("a" "b"))
      (+test-features--write (expand-file-name (format "config/%s.el" name) dir)
                             (format "(push '%s +test-features--log)\n" name)))
    (load (expand-file-name "config.el" dir) nil t)
    (should (equal +test-features--log '(a)))
    (should (equal (sort (copy-sequence +my/features-optional) #'string<) '(a b)))
    ;; Loaded again (config-reload.sh): each named once.
    (let ((+my/features-off nil))
      (load (expand-file-name "config.el" dir) nil t))
    (should (equal +test-features--log '(b a a)))
    (should (= (length +my/features-optional) 2))))

(ert-deftest features/check-says-nothing-of-a-good-list ()
  (let ((+my/features-optional '(email telegram)))
    (dolist (off '(nil (email) (email telegram)))
      (let ((+my/features-off off))
        (should-not (+test-features--warnings #'+my/features-check))))))

(ert-deftest features/check-refuses-a-feature-the-others-need ()
  "A feature the others need (a config/NAME.el, loaded with `load!'): can't
be off, loaded; no feature: said; the features that can be off listed."
  (let ((+my/features-optional '(telegram email))
        (+my/features-off '(email tiling)))
    (should (equal (+test-features--warnings #'+my/features-check)
                   '("+my/features-off (.local/init.el): tiling can't be off, the other features need it: loaded. Those that can be off: email, telegram."))))
  (let ((+my/features-optional '(email))
        (+my/features-off '(editor tiling nope "email")))
    (should (equal (+test-features--warnings #'+my/features-check)
                   '("+my/features-off (.local/init.el): editor, tiling can't be off, the other features need them: loaded. No feature nope, \"email\". Those that can be off: email.")))))

(ert-deftest features/feature-of-a-file ()
  "The feature turned off a file of config/ is of: its config/NAME.el, or
one in config/NAME/; not another's part about it (config/notify/email.el)."
  (let ((+my/features-optional '(email telegram))
        (+my/features-off '(email tiling))
        (file (lambda (name) (expand-file-name name doom-user-dir))))
    (should (eq (+my/feature-of (funcall file "config/email.el")) 'email))
    (should (eq (+my/feature-of (funcall file "config/email/agent.el")) 'email))
    (should-not (+my/feature-of (funcall file "config/emailer.el")))
    (should-not (+my/feature-of (funcall file "config/notify/email.el")))
    (should-not (+my/feature-of (funcall file "config/telegram.el"))) ; on
    (should-not (+my/feature-of (funcall file "config/tiling.el"))))) ; can't be off

(ert-deftest features/loaded-off ()
  "A feature turned off this Emacs has loaded (off since it started): said,
off once it restarts."
  (let ((+my/features-optional '(email telegram))
        (+my/features-off '(email telegram))
        (load-history (cons (list (+my/feature--file 'email)) load-history)))
    (should (equal (+my/features-loaded-off) '(email)))))

;; ====== THE WHOLE CONFIG, FEATURES OFF ======

(defconst +test-features--marker "+test-features-result:"
  "What a child Emacs prints before what came of its config.")

(defun +test-features--config-forms ()
  "config.el's top-level forms."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" +test-root))
    (let (forms)
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file))
      (nreverse forms))))

(defun +test-features--optional ()
  "The features config.el loads with `+my/feature!', that can be off."
  (cl-loop for form in (+test-features--config-forms)
           when (eq (car-safe form) '+my/feature!) collect (cadr form)))

(defun +test-features--all ()
  "Every feature config.el loads: config/NAME's NAMEs."
  (cl-loop for form in (+test-features--config-forms)
           when (eq (car-safe form) '+my/feature!) collect (cadr form)
           when (and (eq (car-safe form) 'load!) (string-prefix-p "config/" (cadr form)))
           collect (intern (substring (cadr form) (length "config/")))))

(defun +test-features--functions (names)
  "The functions the features NAMES define (their files' defuns, modes...),
not defined here: theirs only."
  (let (found)
    (dolist (name names)
      (let ((dir (expand-file-name (format "config/%s/" name) +test-root)))
        (dolist (file (cons (expand-file-name (format "config/%s.el" name) +test-root)
                            (and (file-directory-p dir) (directory-files-recursively dir "\\`[^.#].*\\.el\\'"))))
          (with-temp-buffer
            (insert-file-contents file)
            (goto-char (point-min))
            (while (re-search-forward
                    (concat "^[ \t]*(\\(?:cl-\\)?\\(?:defun\\|defmacro\\|defsubst\\|define-minor-mode"
                            "\\|define-derived-mode\\|define-globalized-minor-mode\\|transient-define-prefix"
                            "\\|evil-define-command\\|defalias\\)\\*? +'?\\([^ ()\n]+\\)")
                    nil t)
              (let ((symbol (intern (match-string 1))))
                (unless (fboundp symbol)
                  (push symbol found))))))))
    (delete-dups found)))

(defun +test-features--dangling (functions)
  "Where a hook, a function variable (named ...-function, ...-functions,
...-hook), a key of a keymap a variable holds or a timer names one of
FUNCTIONS: (VARIABLE . FUNCTION)..., a timer's VARIABLE `timer-list' or
`timer-idle-list'."
  (let ((found nil)
        (seen (make-hash-table :test #'eq)))
    (cl-labels ((hit (variable value)
                  (when (and (symbolp value) (memq value functions))
                    (push (cons variable value) found)))
                (keys (variable map)
                  (unless (gethash map seen)
                    (puthash map t seen)
                    (map-keymap
                     (lambda (_key binding)
                       (let ((def (cond ((and (consp binding) (stringp (car binding))) (cdr binding))
                                        ((eq (car-safe binding) 'menu-item) (nth 2 binding))
                                        (t binding))))
                         (if (and def (not (symbolp def)) (keymapp def))
                             (keys variable def)
                           (hit variable def))))
                     map))))
      (mapatoms
       (lambda (symbol)
         (when (and (boundp symbol) (not (keywordp symbol)))
           (let ((value (ignore-errors (default-value symbol))))
             (cond ((and value (not (symbolp value)) (keymapp value))
                    (keys symbol value))
                   ((string-match-p "\\(?:-functions?\\|-hook\\)\\'" (symbol-name symbol))
                    (if (consp value)
                        (let ((tail value))
                          (while (consp tail)
                            (hit symbol (car tail))
                            (setq tail (cdr tail))))
                      (hit symbol value))))))))
      (dolist (list '(timer-list timer-idle-list))
        (dolist (timer (symbol-value list))
          (hit list (timer--function timer)))))
    found))

(defun +test-features--child (off)
  "In an Emacs of its own: the whole config loaded with OFF turned off in a
.local/init.el of the test's, as Doom loads it, no program allowed to run;
what came of it printed after `+test-features--marker', then Emacs exits."
  (let ((warnings nil)
        (error nil))
    (setq +my/local-root (+test-tmp-file "own/"))
    (+test-features--write (expand-file-name ".local/init.el" +my/local-root)
                           (format ";;; -*- lexical-binding: t; -*-\n(setq +my/features-off '%S)\n" off))
    (advice-add 'display-warning :before
                (lambda (type message &rest _)
                  (push (substring-no-properties (format "%s: %s" type message)) warnings))
                '((name . +test-features)))
    (with-temp-buffer
      (cl-letf (((symbol-function 'make-process) #'ignore)
                ((symbol-function 'start-process) #'ignore)
                ((symbol-function 'start-file-process) #'ignore)
                ((symbol-function 'call-process) (lambda (&rest _) 1))
                ((symbol-function 'process-file) (lambda (&rest _) 1))
                ((symbol-function 'make-network-process) #'ignore))
        (condition-case err
            (+test-load "config")
          (error (setq error (format "%S" err))))))
    (let* ((config (expand-file-name "config/" +test-root))
           (loaded (cl-loop for (file) in load-history
                            when (and (stringp file) (string-prefix-p config file))
                            collect (file-relative-name file +test-root)))
           (functions (+test-features--functions
                       (seq-filter (lambda (name) (memq name +my/features-optional)) off)))
           (print-escape-newlines t)
           (print-length nil)
           (print-level nil))
      (princ (format "\n%s %s\n" +test-features--marker
                     (prin1-to-string
                      (list :error error
                            :loaded loaded
                            :optional +my/features-optional
                            :warnings (nreverse warnings)
                            :functions (length functions)
                            :dangling (+test-features--dangling functions)
                            :presence-function (bound-and-true-p agent-workspace-telegram-presence-function)
                            :voice-function (bound-and-true-p agent-workspace-telegram-voice-transcribe-function)))))))
  (kill-emacs 0))

(defun +test-features--configs ()
  "The lists turned off, each its own Emacs: each feature that can be off
alone, all of them, two that can't be (a feature the others need, none), the
list empty."
  (append (mapcar #'list (+test-features--optional))
          (list (+test-features--optional)
                '(tiling no-such-feature)
                nil)))

(defconst +test-features--at-once 4 "Child Emacsen running at once.")

(defvar +test-features--results nil
  "Each list turned off -> what its Emacs said (a plist), or its output if it
said nothing; once run.")

(defun +test-features--start (off index)
  "A child Emacs for OFF, the INDEXth, in a temp folder of its own."
  (let* ((home (file-name-as-directory (+test-tmp-file (format "child-%d/" index))))
         (process-environment (cons (concat "TEST_TMP=" home) process-environment)))
    (make-process
     :name (format "features-%d" index) :buffer (generate-new-buffer (format " *features-%d*" index))
     :noquery t :connection-type 'pipe
     :command (list (expand-file-name invocation-name invocation-directory)
                    "--batch" "-Q" (concat "--init-directory=" home "home/")
                    "-l" (expand-file-name "helper.el" +test-dir)
                    "-l" +test-features--file
                    "--eval" (format "(+test-features--child '%S)" off))
     :sentinel #'+test-process-sentinel)))

(defun +test-features--said (process)
  "What PROCESS's Emacs said after `+test-features--marker' (a plist), or
its whole output if nothing."
  (with-current-buffer (process-buffer process)
    (goto-char (point-max))
    (if (search-backward +test-features--marker nil t)
        (progn (goto-char (match-end 0))
               (read (current-buffer)))
      (buffer-string))))

(defun +test-features--run ()
  "Each of `+test-features--configs' run in its Emacs, a few at once: what
each said, by its list."
  (let ((waiting (seq-map-indexed #'cons (+test-features--configs)))
        (running nil)
        (results (make-hash-table :test #'equal)))
    (with-timeout (600 (mapc #'delete-process (mapcar #'cdr running))
                       (error "The children Emacsen didn't end: %S" (mapcar #'car running)))
      (while (or waiting running)
        (while (and waiting (< (length running) +test-features--at-once))
          (pcase-let ((`(,off . ,index) (pop waiting)))
            (push (cons off (+test-features--start off index)) running)))
        (accept-process-output nil 0.1)
        (dolist (child running)
          (when (+test-process-ended-p (cdr child))
            (puthash (car child) (+test-features--said (cdr child)) results)
            (kill-buffer (process-buffer (cdr child)))
            (setq running (delq child running))))))
    results))

(defun +test-features--result (off)
  "What the Emacs with OFF turned off said: a plist (the children all run
the first time one is asked for)."
  (unless +test-features--results
    (setq +test-features--results (+test-features--run)))
  (let ((result (gethash off +test-features--results)))
    (unless (plistp result)
      (ert-fail (list "Its Emacs said nothing of its config" off result)))
    result))

(defun +test-features--file-of-p (file name)
  "Non-nil if FILE (config/...) is feature NAME's: config/NAME.el, or in
config/NAME/."
  (string-match-p (format "\\`config/%s\\(?:\\.el\\'\\|/\\)" (regexp-quote (symbol-name name))) file))

(defun +test-features--check-off (off)
  "The whole config with OFF turned off: loaded with no error and no
warning; OFF's files not loaded (nor notify's part about each), every
other feature's loaded; nothing left holding a function of OFF."
  (let* ((result (+test-features--result off))
         (loaded (plist-get result :loaded)))
    (should-not (plist-get result :error))
    (should-not (plist-get result :warnings))
    ;; Theirs looked for. agent-workspace-remote's file defines none: it only
    ;; loads its package.
    (if (equal off '(agent-workspace-remote))
        (should (= (plist-get result :functions) 0))
      (should (> (plist-get result :functions) 0)))
    (should-not (plist-get result :dangling))
    (dolist (name off)
      (should-not (seq-filter (lambda (file) (+test-features--file-of-p file name)) loaded))
      (should-not (member (format "config/notify/%s.el" name) loaded)))
    (dolist (name (+test-features--all))
      (unless (memq name off)
        (should (member (format "config/%s.el" name) loaded))))
    (should (equal (sort (copy-sequence (plist-get result :optional)) #'string<)
                   (sort (+test-features--optional) #'string<)))
    result))

;; Each feature that can be off, alone: the others, those that can be off
;; too, do without it.
(dolist (name (+test-features--optional))
  (eval `(ert-deftest ,(intern (format "features/%s-off" name)) ()
           ,(format "The whole config with %s turned off (.local/init.el)." name)
           (+test-features--check-off '(,name)))
        t))

(ert-deftest features/all-of-them-off ()
  "Every feature that can be off, off at once: the others never need them."
  (+test-features--check-off (+test-features--optional)))

(ert-deftest features/presence-and-voice-off-telegram-asks-neither ()
  "Telegram on, presence or voice input off: the crew's side not told to
ask it (nil: none kept, none heard)."
  (should-not (plist-get (+test-features--result '(presence)) :presence-function))
  (should (eq (plist-get (+test-features--result '(presence)) :voice-function) '+my/voice-transcribe-file))
  (should-not (plist-get (+test-features--result '(voice)) :voice-function))
  (should (eq (plist-get (+test-features--result '(voice)) :presence-function) '+my/presence-info)))

(ert-deftest features/the-list-empty ()
  "Nothing turned off (the template's .local/init.el, a list empty): every
feature loaded, nothing said."
  (let* ((result (+test-features--result nil))
         (loaded (plist-get result :loaded)))
    (should-not (plist-get result :error))
    (should-not (plist-get result :warnings))
    (dolist (name (+test-features--all))
      (should (member (format "config/%s.el" name) loaded)))
    ;; Notify's parts about them too.
    (dolist (name '(agent-workspace agent-workflow database telegram))
      (should (member (format "config/notify/%s.el" name) loaded)))
    (should (eq (plist-get result :presence-function) '+my/presence-info))
    (should (eq (plist-get result :voice-function) '+my/voice-transcribe-file))))

(ert-deftest features/refused-the-others-loaded ()
  "A feature the others need (tiling) and no feature: nothing left out, a
warning naming both and the features that can be off."
  (let* ((result (+test-features--result '(tiling no-such-feature)))
         (loaded (plist-get result :loaded)))
    (should-not (plist-get result :error))
    (dolist (name (+test-features--all))
      (should (member (format "config/%s.el" name) loaded)))
    (should (equal (plist-get result :warnings)
                   (list (format "features: +my/features-off (.local/init.el): tiling can't be off, the other features need it: loaded. No feature no-such-feature. Those that can be off: %s."
                                 (mapconcat #'symbol-name (sort (+test-features--optional) #'string<) ", ")))))))
