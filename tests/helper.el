;;; tests/helper.el -*- lexical-binding: t; -*-
;; What every test file shares. Loaded by tests/run.sh only, in a throwaway
;; Emacs (`emacs -Q --init-directory=<temp>`): Doom never loads tests/
;; (config.el only loads config/), and the tests never touch Doom's profile,
;; its state (places, history...), a running Emacs or the project's issues.
;;
;; - Doom's packages come from its build folder (read-only), its macros
;;   (`after!', `defadvice!', `map!', `use-package!'...) from its own source,
;;   `modulep!' answers from this config's init.el, and Doom's folders
;;   (`doom-data-dir'...) are in the test's temp folder.
;; - `+test-load' loads config files as Doom does (with `map!' binding keys:
;;   Doom's `map!' does nothing in batch mode).
;; - Unit tests run in `emacs --batch'; end-to-end tests (tests/e2e) in a GUI
;;   Emacs, for WebKit and child frames, through `+test-e2e-run'.

(require 'ert)
(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;; ====== FOLDERS ======

(defconst +test-dir
  (file-name-directory (or load-file-name buffer-file-name))
  "tests/.")

(defconst +test-root (expand-file-name "../" +test-dir)
  "This config's folder ($DOOMDIR).")

(defconst +test-doom-emacs-dir
  (file-name-as-directory (or (getenv "DOOM_EMACS_DIR") (expand-file-name "~/.config/emacs/")))
  "Doom's own folder, read from only.")

(defconst +test-tmp
  (file-name-as-directory
   (file-truename (or (getenv "TEST_TMP") (make-temp-file "doom-tests-" t))))
  "This test run's temp folder: Doom's folders, files the tests write. Its true
name (macOS's /var is a link to /private/var): buffers visit files by theirs
(`find-file-visit-truename', as in Doom), so paths made here match them.")

(defun +test-tmp-file (name)
  "NAME in the test run's temp folder (its folders made)."
  (let ((file (expand-file-name name +test-tmp)))
    (make-directory (file-name-directory file) t)
    file))

;; Doom's packages (evil, magit, treemacs...), first as in Doom.
(let ((build (car (file-expand-wildcards
                   (expand-file-name ".local/straight/build-*/" +test-doom-emacs-dir)))))
  (when build
    (dolist (dir (nreverse (directory-files build t "\\`[^.]")))
      (when (file-directory-p dir)
        (push dir load-path)))))

;; Doom's folders, in the temp folder.
(defvar doom-emacs-dir +test-doom-emacs-dir)
(defvar doom-core-dir (expand-file-name "lisp/" +test-doom-emacs-dir))
(defvar doom-modules-dir (expand-file-name "modules/" +test-doom-emacs-dir))
(defvar doom-user-dir +test-root)
(defvar doom-local-dir (+test-tmp-file "local/"))
(defvar doom-data-dir (+test-tmp-file "local/etc/"))
(defvar doom-state-dir (+test-tmp-file "local/state/"))
(defvar doom-cache-dir (+test-tmp-file "local/cache/"))

;; What Doom has set up before a config loads: `use-package!' reads it.
(defvar doom-disabled-packages nil)

;; Your own settings' folder (.local/, config.el's YOUR OWN), made and read
;; in the temp folder: never this config's own.
(defvar +my/local-root (+test-tmp-file "local-root/"))

;; Nothing written outside the temp folder when Emacs exits (org-persist
;; wrote to ~/.cache once org was loaded).
(setq org-persist-directory (expand-file-name "org-persist/" doom-cache-dir))

;; The config's temp files (PDF pages, the Markdown preview's) in the test's
;; temp folder too.
(setq temporary-file-directory (+test-tmp-file "tmp/"))

;; As Doom: lsp-mode built for plists (its packages were compiled so).
(setenv "LSP_USE_PLISTS" "1")

;; As Doom: files by their true name (the temp folder is under /var, a link
;; to /private/var: a project's root and a file's name disagreed).
(setq find-file-visit-truename t
      vc-follow-symlinks t)

;; Doom's tree-sitter grammars, read from only.
(with-eval-after-load 'treesit
  (add-to-list 'treesit-extra-load-path
               (expand-file-name ".local/etc/tree-sitter/" +test-doom-emacs-dir)))

;; `cl-letf' on a built-in would compile a trampoline for it in another Emacs
;; process: slow, and a process a test didn't start.
(setq native-comp-enable-subr-trampolines nil)

;; Nor packages compiled to native code as they load, in Emacs processes of
;; their own: a test's reset killed their log buffer, their sentinels failed
;; on it, and the bell rang (macOS's alert sound) in each GUI test Emacs.
(setq native-comp-jit-compilation nil)

;; ====== NOT THE PROJECT'S ISSUES ======

;; No test sees the shell's Beads (bd) settings, nor does what it runs: an
;; agent of a crew runs the tests with BEADS_DIR set to the project's issues,
;; BEADS_ACTOR and AGENT_WORKSPACE_AGENT to its name
;; (the agent-workspace package's session part). Inherited, bd in a test's throwaway
;; project used the project's issues (bd init failed there, already
;; initialized; a test's writes landed in them) and wrote as the agent.
;; Every BEADS_ and BD_ variable (bd's settings) and AGENT_WORKSPACE_AGENT
;; are dropped from this Emacs's environment.
(defconst +test-dropped-variables
  "\\`\\(?:BEADS_\\|BD_\\|AGENT_WORKSPACE_AGENT\\(?:=\\|\\'\\)\\)"
  "The environment variables no test sees (see above): a regexp on
\"NAME=VALUE\".")

(dolist (var '(process-environment initial-environment))
  (set var (seq-remove (lambda (v) (string-match-p +test-dropped-variables v))
                       (symbol-value var))))

;; Nor does a test's bd send anonymous usage metrics (on by default, from each
;; test's fresh HOME, its first command printing a notice about it where its
;; output is read): DO_NOT_TRACK, which bd honours.
(setenv "DO_NOT_TRACK" "1")

;; ====== A BEADS PROJECT, FAST ======

;; `bd init' takes ~5 s (it makes an embedded Dolt database), and every test
;; making a throwaway project paid it. `+test-bd-init' runs it once per test
;; process for the same arguments, in a template folder, and copies what it
;; made: the repository as bd init leaves it (its commit, .beads, the files it
;; adds, its git config), the one absolute path it writes (core.hooksPath)
;; pointed at the copy. A copy takes ~0.1 s; bd works on it as on the
;; original, from any HOME, and never touches the template.
;;
;; bd init commits what it adds, as git's user. The tests have none
;; (GIT_CONFIG_GLOBAL=/dev/null): git makes one up from the host's name where
;; it has a domain (a Mac), and refuses where it hasn't (a Linux container),
;; and bd init says nothing: its files left staged, a merge in the project
;; later refused ("Your local changes would be overwritten"). So a template
;; has a test user in its own git config (each copy too), and one bd init
;; left with anything uncommitted is an error, there.

(defvar +test-bd--templates nil
  "Projects `bd init' made, to copy: (ARGS . FOLDER) each.")

(defun +test-bd--call (program &rest args)
  "Run PROGRAM with ARGS in `default-directory': an error with its output if
it fails."
  (with-temp-buffer
    (let ((status (apply #'call-process program nil t nil args)))
      (unless (eql status 0)
        (error "%s %s: %s" program (string-join args " ") (string-trim (buffer-string)))))))

(defun +test-git-user ()
  "`default-directory', a git repository, commits as a test user (in its own
config: its copies too, and git run by the code under test)."
  (+test-bd--call "git" "config" "user.name" "T")
  (+test-bd--call "git" "config" "user.email" "t@t"))

(defun +test-bd-init-check ()
  "An error if bd init, just run in `default-directory', left anything
uncommitted."
  (when-let* ((left (process-lines "git" "status" "--porcelain")))
    (error "bd init left these uncommitted in %s: %s" default-directory
           (string-join left ", "))))

(defun +test-bd-init (&rest args)
  "Make `default-directory' (a folder: empty, or a new git repository) a bd
project, as `bd init ARGS' there would: copied from the one bd init made
in a template folder, the first time this process asked for ARGS."
  (let* ((dir (file-name-as-directory (expand-file-name default-directory)))
         (template (or (cdr (assoc args +test-bd--templates))
                       (let ((folder (file-name-as-directory (make-temp-file (+test-tmp-file "bd-template-") t))))
                         (let ((default-directory folder))
                           (+test-bd--call "git" "init" "-q")
                           (+test-git-user)
                           ;; No maintenance in the background after bd
                           ;; init's commit: its lock file, gone while cp
                           ;; copied it, failed the copy (and a test).
                           (+test-bd--call "git" "config" "maintenance.auto" "false")
                           (apply #'+test-bd--call "bd" "init" args)
                           (+test-bd-init-check))
                         (push (cons args folder) +test-bd--templates)
                         folder))))
    ;; Its own repository (a git init there) replaced by the template's.
    (when (file-exists-p (expand-file-name ".git" dir))
      (delete-directory (expand-file-name ".git" dir) t))
    (+test-bd--call "cp" "-R" (concat template ".") dir)
    (let ((default-directory dir))
      (+test-bd--call "git" "config" "core.hooksPath"
                      (expand-file-name ".beads/hooks" (file-truename dir))))))

;; ====== DOOM ======

;; `modulep!': the modules (and flags) init.el's `doom!' block enables.
(defun +test--modules ()
  "((GROUP MODULE . FLAGS)...) from init.el's `doom!' block."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "init.el" +test-root))
    (goto-char (point-min))
    (let (form modules group)
      (condition-case nil
          (while (not (eq (car-safe form) 'doom!))
            (setq form (read (current-buffer))))
        (end-of-file (error "No doom! block in init.el")))
      (dolist (item (cdr form))
        (cond ((keywordp item) (setq group item))
              ((symbolp item) (push (list group item) modules))
              ((consp item) (push (cons group item) modules))))
      (nreverse modules))))

(defvar +test-modules (+test--modules)
  "The modules init.el enables: ((GROUP MODULE . FLAGS)...).")

(defun +test-module-p (group module &rest flags)
  "Non-nil if init.el enables GROUP MODULE, with FLAGS (a -flag: without it)."
  (when-let* ((entry (seq-find (lambda (m) (and (eq (car m) group) (eq (cadr m) module)))
                               +test-modules)))
    (seq-every-p (lambda (flag)
                   (let ((name (symbol-name flag)))
                     (if (string-prefix-p "-" name)
                         (not (memq (intern (concat "+" (substring name 1))) (cddr entry)))
                       (memq flag (cddr entry)))))
                 flags)))

(defvar +test-module-context nil
  "(GROUP MODULE) whose file `+test-load-module' is loading: `modulep!' with
flags only asks about it, as in Doom.")

(defmacro modulep! (group &optional module &rest flags)
  "Doom's `modulep!', answered from init.el (see `+test-modules'). With
flags only, about the module being loaded (`+test-module-context')."
  (cond ((keywordp group) (and (apply #'+test-module-p group module flags) t))
        (+test-module-context
         (and (apply #'+test-module-p (car +test-module-context) (cadr +test-module-context)
                     (delq nil (cons group (cons module flags))))
              t))))

;; Doom's :system feature, as doom.el announces it: (featurep :system 'macos).
(unless (featurep :system)
  (push :system features)
  (put :system 'subfeatures
       (cond ((eq system-type 'darwin) '(macos bsd))
             ((memq system-type '(cygwin windows-nt ms-dos)) '(windows))
             ((memq system-type '(gnu gnu/linux)) '(linux))
             ((memq system-type '(gnu/kfreebsd berkeley-unix)) '(linux bsd))
             ((eq system-type 'android) '(android)))))

(defun +test--no-popup-rules (&rest _)
  "Doom's `set-popup-rule!' / `set-popup-rules!': its :ui popup module isn't
loaded here, rules for its windows don't matter. (Doom's vc-gutter calls it
as diff-hl loads: the rest of its setup was skipped, an error.)"
  nil)
(unless (fboundp 'set-popup-rule!) (defalias 'set-popup-rule! #'+test--no-popup-rules))
(unless (fboundp 'set-popup-rules!) (defalias 'set-popup-rules! #'+test--no-popup-rules))

(defun +test-load-module (group module)
  "Load Doom's module GROUP MODULE (its config.el) as Doom does: its
`modulep!' about it."
  (let ((+test-module-context (list group module))
        (file (seq-find #'file-exists-p
                        (mapcar (lambda (dir)
                                  (expand-file-name (format "%s/%s/%s/config.el" dir (substring (symbol-name group) 1) module)
                                                    +test-doom-emacs-dir))
                                '("sources/doom+/modules" "modules")))))
    (unless file
      (error "No Doom module %s %s" group module))
    (load file nil t)))

(defvar +popup-mode)
(declare-function +popup-mode "ui/popup/config")

(defmacro +test-with-doom-popups (&rest body)
  "BODY with Doom's popups on (its :ui popup module loaded the first time,
its rules as init.el's flags have them): *Messages*, *Help*... in a window
at the bottom. Off after."
  (declare (indent 0))
  `(progn
     (unless (fboundp '+popup-buffer)
       (let ((dir (expand-file-name "sources/doom+/modules/ui/popup/autoload/" +test-doom-emacs-dir)))
         (unless (file-directory-p dir)
           (setq dir (expand-file-name "modules/ui/popup/autoload/" +test-doom-emacs-dir)))
         (load (expand-file-name "settings.el" dir) nil t)
         (load (expand-file-name "popup.el" dir) nil t))
       (+test-load-module :ui 'popup))
     (+popup-mode 1)
     (unwind-protect (progn ,@body)
       (+popup-mode -1))))

;; Loaded in a running Emacs (Doom, config/emacs/compile.el compile): otherwise
;; code let-binding `byte-compile-warnings' before it's special (doom-modeline's
;; segments) fails as bytecomp loads in it.
(require 'bytecomp)

;; Doom's macros and helpers, its own source.
(load (expand-file-name "doom-lib.el" doom-core-dir) nil t)
(setq evil-want-keybinding nil              ; as Doom: evil-collection's keys
      evil-want-C-u-scroll t
      evil-want-C-i-jump t)
(require 'evil)
(evil-mode 1)
(load (expand-file-name "doom/compat/+keybinds.el" doom-modules-dir) nil t)
(load (expand-file-name "doom/compat/+use-package.el" doom-modules-dir) nil t)
(dolist (lib '("buffers" "projects" "files"))
  (load (expand-file-name (format "lib/%s.el" lib) doom-core-dir) nil t))

;; After Doom's library, which defines its own (it needs Doom's profiles).
(defun doom-profile-data-dir (&optional _profile &rest segments)
  "Doom's profile data folder (in the temp folder), SEGMENTS under it."
  (apply #'file-name-concat (+test-tmp-file "local/profile/") segments))

;; ====== NOTHING OPENS OUTSIDE ======

;; No test opens the browser: `browse-url' only records the URL (an advice, so
;; loading browse-url.el later doesn't bring the real one back, as a `defun'
;; stub let happen once: the user's browser opened a test link).
(defvar +test-browsed nil
  "The URLs `browse-url' was given, the latest first.")

(require 'browse-url)
(advice-add 'browse-url :override
            (lambda (url &rest _) (push url +test-browsed))
            '((name . +test-no-browser)))

;; No test opens another app or the file manager: what config/emacs/os.el would
;; start is only recorded (see LOADING THE CONFIG).
(defvar +test-os-runs nil
  "(PROGRAM ARGS...) config/emacs/os.el was asked to start, the latest first.")

;; ====== NO SOUND ======

;; Emacs's bell (macOS's alert sound, in the GUI Emacs of the end-to-end
;; tests) is silent: each ring is said on stderr instead, with the test it
;; rang in and how it came (an error a command signalled, say: worth a look).
(defvar +test-bells nil
  "The tests the bell rang in, the latest first.")

(defun +test--bell ()
  (let* ((test (and (fboundp 'ert-running-test) (ert-running-test)))
         (name (and test (ert-test-name test))))
    (push name +test-bells)
    (princ (format "BELL in %s:\n%s\n" (or name "no test")
                   (mapconcat (lambda (frame) (format "  %S" (cadr frame)))
                              (seq-take (backtrace-frames) 12) "\n"))
           #'external-debugging-output)))

(setq ring-bell-function #'+test--bell
      visible-bell nil)

(add-function :before command-error-function
              (lambda (data context _caller)
                (princ (format "COMMAND ERROR %S %S (last event %S)\n" data context last-input-event)
                       #'external-debugging-output))
              '((name . +test-command-errors)))

;; ====== A FAILURE'S REPORT ======

;; ERT reports a failed test with its backtrace, then its condition. Printing
;; the backtrace reads files: each built-in function's in Emacs's DOC file,
;; libraries loaded as frames are printed. An error there (once, in a full
;; run beside another: a file not read) escaped ERT's reporter, and the whole
;; run was aborted: the failure's condition never printed, the tests after it
;; not run (UNKNOWN). A backtrace that can't be printed so is printed plainly
;; (each frame's function and arguments, no file read), saying why; the
;; condition and the other tests are reported as ever.
(require 'backtrace)

(defun +test--backtrace-to-string (fn &optional frames)
  "`backtrace-to-string' (FN) of FRAMES; printed plainly if it fails (see
above)."
  (condition-case err
      (funcall fn frames)
    (error
     (condition-case nil
         (let ((print-level 3)
               (print-length 6)
               (print-escape-newlines t))
           (concat (format "  (printed plainly: %s)\n" (error-message-string err))
                   (mapconcat (lambda (frame)
                                (let* ((args (backtrace-frame-args frame))
                                       (line (format "  %S%s" (backtrace-frame-fun frame)
                                                     (if args (prin1-to-string args) "()"))))
                                  ;; Not `truncate-string-to-width': a library
                                  ;; to load.
                                  (substring line 0 (min 200 (length line)))))
                              (or frames (backtrace-get-frames '+test--backtrace-to-string))
                              "\n")
                   "\n"))
       (error (format "  (no backtrace: %s)\n" (error-message-string err)))))))

(advice-add 'backtrace-to-string :around #'+test--backtrace-to-string
            '((name . +test-backtrace-printed)))

;; ====== LOADING THE CONFIG ======

;; Nothing compiled behind a test's back: config/emacs/compile.el's pass, once
;; Emacs is idle, byte-compiles this config's functions in place (a test's
;; stand-ins too) and takes its time. Stopped as it loads (with config/emacs),
;; but in its own tests.
(defvar +test-compile nil
  "Non-nil: config/emacs/compile.el's pass runs (tests/unit/test-compile.el).")

(defun +test-load (&rest files)
  "Load FILES of this config (\"config/tiling\"...), as Doom does: `map!'
binds keys (Doom's does nothing in batch mode). config/emacs/compile.el's
pass stopped, unless `+test-compile'."
  (dolist (file files)
    (let ((noninteractive nil)
          (inhibit-message t))
      (load (expand-file-name file +test-root) nil t)))
  (unless +test-compile
    (when (timerp (bound-and-true-p +my/compile--timer))
      (cancel-timer +my/compile--timer))
    (remove-hook 'after-load-functions '+my/compile-pending-h)))

;; As config.el: whether this is neomacs, which the features' entry files ask.
(defvar +my/neomacs-p (boundp 'neomacs-compositor-scrolling))

;; What config.el loads first, which the other files use (config/emacs/
;; libraries.el, os.el, config/emacs.el's first part; features.el, whether a
;; feature is on: every feature on, as no .local/init.el turned one off); the
;; apps it starts only recorded (see NOTHING OPENS OUTSIDE). Advice stays when
;; a test loads it again.
(+test-load "config/emacs/libraries")
(+test-load "config/emacs/os")
(+test-load "config/emacs/features")
(advice-add '+my/os--run :override
            (lambda (program &rest args) (push (cons program args) +test-os-runs) 0)
            '((name . +test-no-apps)))
(advice-add '+my/os--reveal-dbus :override #'ignore '((name . +test-no-apps)))

;; No test shows a desktop notification: what config/emacs/os.el would post is
;; only recorded, macOS's (AppleScript) and Linux's (D-Bus; notify-send goes
;; through `+my/os--run', recorded above).
(defvar +test-notifications nil
  "The notifications config/emacs/os.el posted, the latest first: (applescript
SCRIPT) or (dbus ARGS...).")

(advice-add 'do-applescript :override
            (lambda (script &rest _) (push (list 'applescript script) +test-notifications) "")
            '((name . +test-no-notifications)))
(require 'notifications nil t)
(advice-add 'notifications-notify :override
            (lambda (&rest args) (push (cons 'dbus args) +test-notifications) 1)
            '((name . +test-no-notifications)))

(defmacro +test-on-linux (&rest body)
  "BODY as on Linux: `system-type' gnu/linux (config/emacs/os.el's `+my/macos-p'
nil); files BODY loads bind Linux's keys."
  (declare (indent 0))
  `(let ((system-type 'gnu/linux)) ,@body))

(defmacro +test-on-macos (&rest body)
  "BODY as on macOS."
  (declare (indent 0))
  `(let ((system-type 'darwin)) ,@body))

;; ====== A FILE'S TESTS IN PARTS ======

;; A test file with a line ";; run.sh: split N" runs in N Emacsen at once,
;; each its share of the tests (tests/run.sh): its minutes, run side by side,
;; no longer the run's last ones.

(defvar +test-selector t
  "The tests an end-to-end Emacs runs (`+test-e2e-run'): an ERT selector,
all of them unless tests/run.sh gives this Emacs a part of its file's.")

(defun +test-part-selector (part parts)
  "An ERT selector for part PART (from 1) of PARTS of the tests loaded:
by name, every PARTS-th from the PART-th, the parts together the tests
once each."
  (let ((names (sort (mapcar #'ert-test-name (ert-select-tests t t)) #'string<)))
    (cons 'member (cl-loop for name in names
                           for i from 0
                           when (= (mod i parts) (1- part)) collect name))))

;; ====== TEST TOOLS ======

(defun +test-reset ()
  "One window, on *scratch*; the buffers tests made killed."
  (when (and (featurep 'evil) (bound-and-true-p evil-mode))
    (evil-normal-state))
  ;; Side panels first: `delete-other-windows' can't make one the only window.
  (dolist (window (window-list nil 'nomini))
    (when (window-parameter window 'window-side)
      (let ((ignore-window-parameters t))
        (ignore-errors (delete-window window)))))
  (select-window (frame-first-window))
  ;; Its parameters ignored: a layout kept whole (a merge's, an atomic
  ;; window) can't be made the only one otherwise.
  (let ((ignore-window-parameters t))
    (delete-other-windows))
  ;; The window left may be one only its buffer goes in (a merge's bar...).
  (set-window-dedicated-p nil nil)
  ;; Or still say it's a side panel: persp-mode, putting a workspace's
  ;; windows back, may make a side panel of it, and ERT's
  ;; `save-window-excursion' brings it back after the test without taking
  ;; that off. Emacs can't split it then (its check of side panels loops).
  (set-window-parameter nil 'window-side nil)
  (set-window-parameter nil 'window-slot nil)
  (switch-to-buffer (get-buffer-create "*scratch*"))
  (dolist (buffer (buffer-list))
    ;; Killing one can kill others (a page's covers, a preview...).
    (unless (or (not (buffer-live-p buffer))
                (eq buffer (current-buffer))
                (string-prefix-p " " (buffer-name buffer))
                (member (buffer-name buffer) '("*Messages*" "*scratch*")))
      (let ((kill-buffer-query-functions nil))
        (with-current-buffer buffer (set-buffer-modified-p nil))
        (kill-buffer buffer)))))

(defmacro +test-with-reset (&rest body)
  "BODY from one window on *scratch*, and again after."
  (declare (indent 0))
  `(progn (+test-reset)
          (unwind-protect (progn ,@body)
            (+test-reset))))

(defun +test-buffer (name &optional content mode)
  "A buffer NAME (made anew) with CONTENT, in MODE."
  (when (get-buffer name)
    (let ((kill-buffer-query-functions nil))
      (kill-buffer name)))
  (let ((buffer (get-buffer-create name)))
    (with-current-buffer buffer
      (when content (insert content))
      (goto-char (point-min))
      (when mode (funcall mode)))
    buffer))

(defun +test-file (name content)
  "Write CONTENT to NAME in the temp folder; return its path."
  (let ((file (+test-tmp-file name)))
    (with-temp-file file (insert content))
    file))

(defun +test-messages (regexp)
  "How many lines of *Messages* match REGEXP."
  (with-current-buffer (messages-buffer)
    (count-matches regexp (point-min) (point-max))))

(defun +test-clear-messages ()
  (with-current-buffer (messages-buffer)
    (let ((inhibit-read-only t))
      (erase-buffer))))

(defun +test-json-lines (file)
  "FILE's lines, a JSON object each (JSON Lines), as plists (null and false
nil, arrays lists); nil if there's no FILE. Only the lines ended: another
process appending to FILE (a stand-in agent's log) may be writing its last
one as it's read. Its write is no line at once to a reader: on Linux's
tmpfs about one read in a thousand ends mid-line, and CI's once got a
line's first 164 bytes (json-end-of-file)."
  (when (file-exists-p file)
    (with-temp-buffer
      (insert-file-contents file)
      (goto-char (point-max))
      (skip-chars-backward "^\n")
      (mapcar (lambda (line) (json-parse-string line :object-type 'plist :null-object nil :false-object nil
                                                :array-type 'list))
              (split-string (buffer-substring (point-min) (point)) "\n" t)))))

(defun +test-timers-run (&optional seconds)
  "Timers due now run, and those they make due at once (a timer at 0 s):
until no timer that runs once is due; SECONDS at least (default 0.1),
processes' output read meanwhile; 20 s at most. Not by the clock alone:
Emacs runs the due timers in its list's order, but stops at a repeating
one it has just set again (its next time to come): those due behind it
wait for the next `accept-process-output'. Under CI's load, one call took
the whole wait, an answer's timer not run yet (Linux)."
  (let* ((start (float-time))
         (end (+ start (or seconds 0.1)))
         (limit (+ start 20)))
    (while (and (< (float-time) limit)
                (or (< (float-time) end)
                    (seq-some (lambda (timer) (and (not (timer--repeat-delay timer))
                                                   (time-less-p (timer--time timer) nil)))
                              timer-list)))
      (accept-process-output nil 0.02))))

;; PDFS
(defun +test-make-pdf (file &rest args)
  "Write a PDF to FILE: :pages (default 3) pages saying \"Page N text\",
:outline ((TITLE . PAGE)...) headings, :links ((PAGE . URL)...) a link on
that page's text. Its xref table is right (offsets counted)."
  (let* ((pages (or (plist-get args :pages) 3))
         (outline (plist-get args :outline))
         (links (plist-get args :links))
         (objects nil)
         (n 0)
         (new (lambda () (setq n (1+ n))))
         (catalog (funcall new))
         (pages-obj (funcall new))
         (font (funcall new))
         (page-objs (cl-loop repeat pages collect (funcall new)))
         (content-objs (cl-loop repeat pages collect (funcall new)))
         (link-objs (mapcar (lambda (link) (cons link (funcall new))) links))
         (outlines-obj (and outline (funcall new)))
         (item-objs (cl-loop repeat (length outline) collect (funcall new))))
    (push (cons catalog (format "<< /Type /Catalog /Pages %d 0 R%s >>" pages-obj
                                (if outline (format " /Outlines %d 0 R" outlines-obj) "")))
          objects)
    (push (cons pages-obj (format "<< /Type /Pages /Kids [%s] /Count %d >>"
                                  (mapconcat (lambda (o) (format "%d 0 R" o)) page-objs " ")
                                  pages))
          objects)
    (push (cons font "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>") objects)
    (cl-loop for page from 1 for obj in page-objs for content in content-objs
             do (let ((annots (cl-loop for (link . lobj) in link-objs
                                       when (eql (car link) page) collect (format "%d 0 R" lobj)))
                      (text (format "BT /F1 28 Tf 72 700 Td (Page %d text) Tj ET" page)))
                  (push (cons obj (format "<< /Type /Page /Parent %d 0 R /MediaBox [0 0 612 792] /Contents %d 0 R /Resources << /Font << /F1 %d 0 R >> >>%s >>"
                                          pages-obj content font
                                          (if annots (format " /Annots [%s]" (string-join annots " ")) "")))
                        objects)
                  (push (cons content (format "<< /Length %d >>\nstream\n%s\nendstream" (length text) text))
                        objects)))
    (cl-loop for ((_page . url) . obj) in link-objs
             do (push (cons obj (format "<< /Type /Annot /Subtype /Link /Rect [72 690 320 730] /Border [0 0 0] /A << /S /URI /URI (%s) >> >>" url))
                      objects))
    (when outline
      (push (cons outlines-obj (format "<< /Type /Outlines /First %d 0 R /Last %d 0 R /Count %d >>"
                                       (car item-objs) (car (last item-objs)) (length item-objs)))
            objects)
      (cl-loop for (title . page) in outline for obj in item-objs for i from 0
               do (push (cons obj (format "<< /Title (%s) /Parent %d 0 R%s%s /Dest [%d 0 R /XYZ 0 792 0] >>"
                                          title outlines-obj
                                          (if (> i 0) (format " /Prev %d 0 R" (nth (1- i) item-objs)) "")
                                          (if (< i (1- (length item-objs))) (format " /Next %d 0 R" (nth (1+ i) item-objs)) "")
                                          (nth (1- page) page-objs)))
                        objects)))
    (setq objects (sort objects (lambda (a b) (< (car a) (car b)))))
    (let ((coding-system-for-write 'no-conversion))
      (with-temp-file file
        (set-buffer-multibyte nil)
        (insert "%PDF-1.4\n")
        (let (offsets)
          (dolist (object objects)
            (push (1- (point)) offsets)
            (insert (format "%d 0 obj\n%s\nendobj\n" (car object) (cdr object))))
          (let ((xref (1- (point))))
            (insert (format "xref\n0 %d\n0000000000 65535 f \n" (1+ n)))
            (dolist (offset (nreverse offsets))
              (insert (format "%010d 00000 n \n" offset)))
            (insert (format "trailer\n<< /Size %d /Root %d 0 R >>\nstartxref\n%d\n%%%%EOF\n"
                            (1+ n) catalog xref))))))
    file))

(defun +test-pdfjs-dir ()
  "A copy of PDF.js in the temp Doom's data folder, from the real one (never
downloaded by a test); nil if Doom has none."
  (let* ((version (if (boundp '+my/pdf-js-version) +my/pdf-js-version "3.11.174"))
         (name (format "pdfjs-%s" version))
         (real (expand-file-name (concat ".local/etc/" name) +test-doom-emacs-dir))
         (copy (expand-file-name name doom-data-dir)))
    (cond ((file-directory-p copy) copy)
          ((file-directory-p real) (copy-directory real copy nil t t) copy))))

;; DRAWINGS
(defun +test-excalidraw-dir ()
  "A copy of Excalidraw in the temp Doom's data folder, from the real one
(never downloaded by a test); nil if Doom has none."
  (let* ((version (if (boundp '+my/excalidraw-version) +my/excalidraw-version "0.17.6"))
         (name (format "excalidraw-%s" version))
         (real (expand-file-name (concat ".local/etc/" name) +test-doom-emacs-dir))
         (copy (expand-file-name name doom-data-dir)))
    (cond ((file-directory-p copy) copy)
          ((file-directory-p real) (copy-directory real copy nil t t) copy))))

;; MERMAID.JS
(defun +test-mermaid-js-dir ()
  "A copy of mermaid.js in the temp Doom's data folder, from the real one
\(never downloaded by a test); nil if Doom has none."
  (let* ((version (if (boundp '+my/mermaid-js-version) +my/mermaid-js-version "12.3.0"))
         (name (format "mermaid-%s" version))
         (real (expand-file-name (concat ".local/etc/" name) +test-doom-emacs-dir))
         (copy (expand-file-name name doom-data-dir)))
    (cond ((file-directory-p copy) copy)
          ((file-directory-p real) (copy-directory real copy nil t t) copy))))

;; AGENT UI'S SKILL
;; THE EXAMPLES' MESSAGES
(defun +test-example-messages ()
  "What the examples (examples/NAME.el) say in the echo area: (NAME . TEXT)
for each `message' they call, read from their code: TEXT as shown, of a
string written there, or of \"%s\" and a constant of the file (`defconst');
nil for any other (it can't be checked)."
  (let (messages)
    (dolist (file (directory-files (expand-file-name "examples/" +test-root) t "\\`[^.].*\\.el\\'"))
      (let ((name (file-name-base file))
            forms constants)
        (with-temp-buffer
          (insert-file-contents file)
          (condition-case nil
              (while t (push (read (current-buffer)) forms))
            (end-of-file)))
        (dolist (form forms)
          (when (and (eq (car-safe form) 'defconst) (stringp (nth 2 form)))
            (push (cons (nth 1 form) (nth 2 form)) constants)))
        (named-let walk ((form (nreverse forms)))
          (when (consp form)
            (when (eq (car form) 'message)
              (push (cons name (pcase (cdr form)
                                 (`(,(and (pred stringp) text)) (format-message text))
                                 (`("%s" ,(and (pred symbolp) constant)) (alist-get constant constants))))
                    messages))
            (while (consp form)
              (walk (car form))
              (setq form (cdr form)))))))
    (nreverse messages)))

;; ====== A SERVER ======
;; A test of emacsclient (cmd/calendar...) serves it from its own Emacs,
;; with `+test-with-server'. `server-start' puts `server-force-stop' on
;; `kill-emacs-hook' for good: as the Emacs exits, it probes the socket of
;; the global `server-name' ("server") in the global `server-socket-dir',
;; and deletes it if the probe is refused, its own server long stopped. In
;; your folder, that's your Emacs's socket, refused while your Emacs is busy
;; (5 waiting): a test Emacs deleted it so, every agent of the crew losing
;; Emacs (doom-30bw). tests/run.sh gives each test Emacs a folder of its own
;; (XDG_RUNTIME_DIR); this macro takes the hook off too.

(defmacro +test-with-server (socket &rest body)
  "BODY with this Emacs serving emacsclient, SOCKET bound to its socket's
path, in a folder of its own (in /tmp: a socket's path is short). After,
the server stopped, `server-force-stop' taken off `kill-emacs-hook', the
folder deleted."
  (declare (indent 1))
  `(progn
     (require 'server)
     (let* ((server-socket-dir (make-temp-file "/tmp/doom-server-" t))
            (server-name "test")
            (,socket (expand-file-name server-name server-socket-dir)))
       (unwind-protect
           (progn (server-start) ,@body)
         (server-force-delete)
         (remove-hook 'kill-emacs-hook #'server-force-stop)
         ;; `server-stop' deletes a folder of /tmp's itself.
         (when (file-directory-p server-socket-dir)
           (delete-directory server-socket-dir t))))))

;; ====== END TO END (GUI) ======

;; NO REOPEN-WINDOWS ALERT
;; Once an Emacs.app crashed (a test's, yours), macOS asks the next one, as it
;; starts (`x-open-connection', before any argument runs), whether to reopen
;; its windows, and it waits on that alert until someone answers it at the
;; Mac: after a test Emacs crashed, every end-to-end file after it timed out
;; at run.sh's cap (doom-0ke2). So each GUI Emacs of the tests (run.sh's,
;; scripts/screenshots.sh's) starts with -ApplePersistenceIgnoreState YES:
;; Cocoa reads it from the process's arguments on its own, and neither asks
;; nor reopens anything. Emacs doesn't know it ("Unknown option", the
;; arguments after it never run): skipped here, with its value, so it comes
;; after -l helper.el.
(add-to-list 'command-switch-alist
             (cons "-ApplePersistenceIgnoreState"
                   (lambda (_switch) (pop command-line-args-left))))

(defun +test--pump (seconds)
  "Up to SECONDS of Emacs at work, as its command loop would: a full redisplay
(it runs the window change functions: views start there), timers, WebKit's
events (read with the input). Not `sit-for': once a frame was made (a cover),
an input event (focus, a frame switch) stayed pending, and `sit-for' then
returned at once, without redisplaying or reading WebKit's events. Input
events are read and dropped: nothing types into a test."
  (redisplay t)
  (read-event nil nil seconds))

(defun +test-process-sentinel (process _event)
  "A test's process's sentinel: it ended, all its output read. A process is
no longer live as soon as it exits, its last output maybe still unread (a
reply missing, on a busy machine); Emacs reads what's left before it runs
the sentinel. Wait with `+test-process-ended-p', not `process-live-p'."
  (unless (process-live-p process)
    (process-put process '+test-ended t)))

(defun +test-process-ended-p (process)
  "Whether PROCESS, made with `+test-process-sentinel', ended and all its
output was read."
  (process-get process '+test-ended))

;; A PAGE HIDDEN
;; WebKit draws nothing in a page macOS takes as hidden: its frame covered (a
;; window over the run's corner of the screen, a call's picture in picture) or
;; on a Space not shown (another desktop, a video full screen). What waited
;; for it to draw (PDF.js's pages, a scroll or a resize told to a page) failed
;; in a row while it lasted. So in a GUI frame showing a page, a wait's clock
;; stops while the page is hidden, for 2 minutes at most: what's tested is the
;; config, which can't draw there either, not the screen. A wait that failed
;; says on stderr (its log) how long its page was hidden. Nor does run.sh's
;; cap on the file count those seconds: they're written to E2E_HIDDEN.
;;
;; ITS FRAME ON ANOTHER SPACE
;; Another Space shown (a swipe to another desktop) leaves the frames on the
;; one before, their pages hidden until it's shown again: a page in the
;; middle of a resize never put its line back, and its wait failed at its 2
;; minutes (doom-1tse). macOS puts a window ordered out, then in again, on
;; the Space shown. So a wait whose page was hidden 5 s in a row, the screen
;; not locked, hides `+test-e2e-run''s frame and shows it again, back at its
;; place (`+test-e2e-frame-put'), once: hidden all the same (a window over
;; its corner), it waits on to its 2 minutes. Its app not the one in front,
;; the keyboard and the Space shown stay the user's.
;;
;; THE SCREEN LOCKED
;; With the screen locked, macOS takes every page as hidden, until it's
;; unlocked: no wait outlasts that. So a wait in a test that finds its page
;; hidden asks whether the screen is locked, as presence does (config/
;; presence/lock.el: macOS's ioreg, Linux's loginctl); locked, its test is
;; skipped at once, saying why (on stderr too: ERT's log says a skip's reason
;; only if asked). A lock in the middle of a run skips the tests from there.
(defvar +test--visibility nil
  "The visibility the selected frame's page said last (\"hidden\"...).")

(defvar +test--waiting nil
  "Non-nil in a wait: one inside it (a JS answer's) keeps its own clock.")

(defvar +test-hidden 0.0
  "The seconds the last wait spent with its page hidden.")

(defvar +test-hidden-total 0.0
  "The seconds this Emacs's waits spent with their page hidden, not counted
by them: written to the file E2E_HIDDEN (tests/run.sh's) as they pass, in
whole seconds, for its cap on the file not to count them either.")

(defun +test--hidden-add (seconds)
  "SECONDS a wait spent with its page hidden, added to `+test-hidden-total'
and written to E2E_HIDDEN, if run.sh gave one."
  (setq +test-hidden-total (+ +test-hidden-total seconds))
  (when-let* ((file (getenv "E2E_HIDDEN")))
    (ignore-errors
      (let ((coding-system-for-write 'utf-8-unix)
            (create-lockfiles nil))
        (write-region (format "%d\n" (floor +test-hidden-total)) nil file nil 'quiet)))))

(defvar +test-hidden-bring-back 5
  "Seconds a wait's page is hidden in a row before its frame is brought to
the Space shown, once (see ITS FRAME ON ANOTHER SPACE).")

(defvar +test-e2e-frame nil
  "The frame `+test-e2e-run' placed, its tests': the one a wait brings to the
Space shown (see ITS FRAME ON ANOTHER SPACE).")

(defun +test--frame-bring-back ()
  "The selected frame, if `+test-e2e-run''s, hidden and shown again, back at
its place: on the Space shown (see ITS FRAME ON ANOTHER SPACE). Non-nil if
it was; another frame (a test's own), nothing done."
  (let ((frame (selected-frame)))
    (when (and (eq frame +test-e2e-frame) (frame-live-p frame))
      (make-frame-invisible frame t)
      (make-frame-visible frame)
      (+test-e2e-frame-put)
      t)))

(defun +test--watch-pages-p ()
  "Non-nil if a wait's page can be hidden: a GUI frame, config/webkit.el's
views."
  (and (display-graphic-p) (fboundp '+my/webkit-ask) (fboundp '+my/webkit-xwidget)))

(defun +test--visibility-answered (state)
  "The page's visibility STATE, answered (see `+test--visibility-ask')."
  (setq +test--visibility state))

(defun +test--visibility-ask ()
  "The selected frame's page (the first window's showing one) asked its
visibility, not waited for: the answer in `+test--visibility' (not
`+test-js': its one answer, waited for by the wait it's asked in, would be
lost). Asked as the config asks (`+my/webkit-ask'): its function a symbol (a
closure, taken by the garbage collector before WebKit answered, had the
answer go to what took its place), the view not closed while it's on its
way."
  (let ((xwidget (seq-some (lambda (window)
                             (with-current-buffer (window-buffer window)
                               (ignore-errors (+my/webkit-xwidget window))))
                           (window-list))))
    (if (not xwidget)
        (setq +test--visibility nil)
      (+my/webkit-ask "document.visibilityState" #'+test--visibility-answered xwidget))))

(defun +test-screen-locked-p ()
  "Non-nil if the screen is locked, asked as config/presence asks (its
lock.el, loaded alone the first time) and waited for (ioreg: some 30 ms),
2 s at most (loginctl asks logind over D-Bus, which can take 25 s to fail);
not known (no command, it failed, no answer in time): nil."
  (unless (fboundp '+my/presence--lock-command)
    (+test-load "config/presence/lock"))
  (when-let* ((command (+my/presence--lock-command)))
    (with-temp-buffer
      (let ((process (ignore-errors
                       ;; Its sentinel the tests' (not the default one: its
                       ;; "Process ... finished" would be in its output).
                       (make-process :name "test-lock" :buffer (current-buffer) :command command
                                     :connection-type 'pipe :noquery t
                                     :sentinel #'+test-process-sentinel)))
            (end (+ (float-time) 2)))
        (while (and process (not (+test-process-ended-p process)) (< (float-time) end))
          (accept-process-output process 0.02))
        (and process
             (if (+test-process-ended-p process)
                 (+my/presence--locked-p (buffer-string))
               (delete-process process)
               nil))))))

(defconst +test-screen-locked "The screen is locked: WebKit draws no page"
  "Why a test waiting on a page is skipped while the screen is locked.")

(defun +test--skip-if-locked ()
  "In a test, the screen locked (its page hidden): skip it, saying why (see
THE SCREEN LOCKED)."
  (when (and (ert-running-test) (+test-screen-locked-p))
    (+test--stderr (format "Skipped: %s\n" +test-screen-locked))
    (ert-skip +test-screen-locked)))

(defun +test--wait (predicate timeout)
  "Wait until PREDICATE returns non-nil, TIMEOUT seconds at most: its value.
A page's question in PREDICATE not answered in its time (`+test-js': a
loaded machine, its page hidden) is PREDICATE's nil: asked again, under
this wait's clock, not an error ending it."
  (let ((end (+ (float-time) timeout))
        value)
    (while (and (not (setq value (condition-case nil (funcall predicate)
                                   (+test-js-no-answer nil))))
                (< (float-time) end))
      (+test--pump 0.05))
    value))

(defun +test-wait-for (predicate &optional timeout)
  "Wait until PREDICATE returns non-nil (timers, redisplay and WebKit's events
run meanwhile, see `+test--pump'), TIMEOUT seconds at most (default 10), not
counting those with the selected frame's page hidden (see A PAGE HIDDEN);
return its value, or nil if it never did. Its page hidden in a test and the
screen locked: the test skipped (see THE SCREEN LOCKED). Hidden
`+test-hidden-bring-back' seconds in a row: its frame brought to the Space
shown, once (see ITS FRAME ON ANOTHER SPACE)."
  (let ((timeout (or timeout 10)))
    (cond
     (+test--waiting (+test--wait predicate timeout))
     ((not (+test--watch-pages-p))
      (setq +test-hidden 0.0)
      (+test--wait predicate timeout))
     (t
      (let ((+test--waiting t)
            (left timeout)
            (hidden 0.0)
            (in-a-row 0.0)
            (brought nil)
            (add nil)
            result)
        (setq add (lambda (seconds)
                    (setq hidden (+ hidden seconds)
                          in-a-row (+ in-a-row seconds))
                    (+test--hidden-add seconds)))
        ;; Its first answer waited for: the first half second counted right.
        (setq +test--visibility 'asked)
        (+test--visibility-ask)
        (let ((end (+ (float-time) 0.5)))
          (while (and (eq +test--visibility 'asked) (< (float-time) end))
            (+test--pump 0.02)))
        ;; Half a second at a time, those with the page hidden not counted.
        (while (and (not (setq result
                               (let ((start (float-time)))
                                 (+test--visibility-ask)
                                 (let ((value (+test--wait predicate (min left 0.5)))
                                       (spent (- (float-time) start)))
                                   (if (equal +test--visibility "hidden")
                                       (progn (funcall add spent)
                                              (unless value
                                                (let ((asked (float-time)))
                                                  ;; Not drawn, the screen locked: skipped.
                                                  (+test--skip-if-locked)
                                                  ;; Its frame on another Space, maybe.
                                                  (when (and (not brought)
                                                             (>= in-a-row +test-hidden-bring-back))
                                                    (setq brought t)
                                                    (unless (+test-screen-locked-p)
                                                      (+test--frame-bring-back)))
                                                  ;; Asking takes a while on a loaded machine
                                                  ;; (ioreg started): hidden all along.
                                                  (funcall add (- (float-time) asked)))))
                                     (setq left (- left spent)
                                           in-a-row 0.0))
                                   value))))
                    (> left 0)
                    (< hidden 120)))
        (setq +test-hidden hidden)
        (when (and (not result) (> hidden 0))
          (+test--stderr (format "A wait failed, its page hidden %.1f s of it\n" hidden)))
        result)))))

(defun +test-sleep (seconds)
  "Let SECONDS pass, timers, redisplay and WebKit's events running."
  (let ((end (+ (float-time) seconds)))
    (while (< (float-time) end)
      (+test--pump (min 0.05 (max 0.001 (- end (float-time))))))))

(defun +test-views-gone (xwidgets)
  "Wait until no view of XWIDGETS is alive (in `xwidget-list'), 6 s at
most; non-nil if none is. A view closed while an answer from its page is
on its way (a wait's own visibility question, see A PAGE HIDDEN) is killed
once it has come, 5 s at most (JAVASCRIPT in config/webkit/js.el), not at
once."
  (+test--wait (lambda ()
                 (not (seq-some (lambda (xwidget) (memq xwidget (bound-and-true-p xwidget-list)))
                                xwidgets)))
               6))

(defun +test-visible-frames ()
  "How many frames are on screen (a WebKit page's cover is one while it
loads; a window's notices frame stays, invisible, once they're gone): those
`frame-visible-p' calls t (X calls one hidden at once `icon')."
  (seq-count (lambda (frame) (eq (frame-visible-p frame) t)) (frame-list)))

(defvar +test--js-answer nil)

(defun +test--js-answered (value)
  "WebKit's answer to `+test-js' (a symbol: see config/webkit.el)."
  (setq +test--js-answer (list value)))

(define-error '+test-js-no-answer "No answer from WebKit to")

(defun +test-js (xwidget script &optional timeout)
  "SCRIPT's value in XWIDGET's page, waited for (no answer left pending: a
view closed while one was crashed Emacs), TIMEOUT seconds at most (default
5): none then, a `+test-js-no-answer' error; in a wait's predicate, the
predicate's nil (see `+test--wait')."
  (setq +test--js-answer nil)
  (xwidget-webkit-execute-script xwidget script #'+test--js-answered)
  (unless (+test-wait-for (lambda () +test--js-answer) (or timeout 5))
    (signal '+test-js-no-answer (list script)))
  (car +test--js-answer))

(defun +test-needs-webkit ()
  "Skip unless this Emacs has xwidgets (WebKit): most Linux distributions'
hasn't (the config falls back there: DocView, the file, eww)."
  (unless (featurep 'xwidget-internal)
    (ert-skip "No xwidgets (WebKit) in this Emacs")))

(defun +test--stderr (text)
  (princ text #'external-debugging-output))

(defconst +test-e2e-frame-size '(142 . 50)
  "The end-to-end tests' frame, (COLUMNS . LINES): the same on every system.
In pixels (1000×700) it was 142×50 with macOS's font (Menlo, 7×14) but
111×38 with Linux's (DejaVu Sans Mono, 9×18): what fits a pane differed.")

;; A FRAME AS BIG AS THE SCREEN
;; macOS keeps a window within its screen's work area: a frame asked bigger
;; is made smaller. GitHub's macOS runner's screen is too small for 700 px
;; and a title bar (its first reset waited its 5 s in vain). Emacs takes the size it asks for before
;; macOS answers (nsterm.m, ns_set_window_size), and hears of the window's
;; size only when it changes: a frame of that clamped size asked to be
;; 142×50 again stayed as it was, but Emacs believed it 50 lines tall. Its
;; next scroll copied rows past the end of the window's pixels (-[EmacsView
;; copyRect:to:]): Emacs crashed, test-stripe's (exit 134), after its tests
;; that call `+test-e2e-frame-reset'. So no more lines are asked for than
;; the work area holds. Columns as asked: macOS keeps a window within the
;; screen only up and down (a frame of 230 columns is wider than that screen:
;; e2e-agent-workspace/the-room).
(defun +test-e2e-frame-fit (lines)
  "LINES, as many as the frame's screen's work area holds at most."
  (pcase-let ((`(,_ ,_ ,_ ,height) (frame-monitor-workarea))
              (`(,_ . ,outer-height) (alist-get 'outer-size (frame-geometry))))
    (min lines (/ (- height (- outer-height (frame-text-height))) (frame-char-height)))))

(defun +test-e2e-frame-reset ()
  "The frame at `+test-e2e-frame-size' (or as big as its screen holds: see A
FRAME AS BIG AS THE SCREEN), once it is (on X, at the next redisplay)."
  (let ((columns (car +test-e2e-frame-size))
        (lines (+test-e2e-frame-fit (cdr +test-e2e-frame-size))))
    (set-frame-size nil columns lines)
    (+test-wait-for (lambda () (and (= (frame-width) columns) (= (frame-height) lines)))
                    5)))

(defconst +test-e2e-corner 24
  "Pixels of an end-to-end test frame's top left corner left on the screen,
each way: the rest of it off the screen.")

(defun +test-e2e-frame-place (slot slots)
  "This frame out of the way at the bottom right of the screen's work area
\(above the Dock), off the screen but for its top left corner: SLOT's of
SLOTS (run.sh's E2E_SLOT, E2E_SLOTS: the end-to-end Emacsen at once).
Their corners a staircase, each a step right of and above the one before:
a frame covers the screen right of and below its corner, so no frame
covers another's (macOS takes a window covered by others as hidden, and
WebKit doesn't draw there: PDF.js renders no page)."
  (let ((step +test-e2e-corner))
    (pcase-let* ((`(,x ,y ,width ,height) (frame-monitor-workarea))
                 (left (- (+ x width) (* (- slots slot) step)))
                 (bottom (- (+ y height) step)))
      ;; macOS keeps a window's top higher (52 px above the screen's bottom:
      ;; asked lower, two frames' corners would be one): the lowest it takes,
      ;; read back at once, is the first step. On X it's read only later.
      (when (eq (window-system) 'ns)
        (set-frame-position nil left bottom)
        (setq bottom (min bottom (cdr (frame-position)))))
      (set-frame-position nil left (- bottom (* slot step))))))

(defun +test-e2e-frame-put ()
  "This frame at its place: its corner of the screen, run.sh's E2E_SLOT of
E2E_SLOTS (`+test-e2e-frame-place'); E2E_WINDOW=front, all of it on the
screen, each a step down and right of the one before."
  (let* ((slots (max 1 (string-to-number (or (getenv "E2E_SLOTS") "1"))))
         (slot (min (1- slots) (max 0 (string-to-number (or (getenv "E2E_SLOT") "0"))))))
    (if (equal (getenv "E2E_WINDOW") "front")
        (set-frame-position nil (+ 60 (* slot 40)) (+ 60 (* slot 40)))
      (+test-e2e-frame-place slot slots))))

;; A FILE STUCK
;; run.sh ends an end-to-end file still running at its time limit
;; (E2E_TIMEOUT). Killed at once, its log said only "TIMED OUT", not where it
;; was stuck: test-treemacs, once, under the whole suite (doom-u8b6). So
;; run.sh sends it SIGUSR2 first, which Emacs takes as a quit entering the
;; debugger (`debug-on-event'), wherever it is: a Lisp loop, or idle in a
;; wait for a process. Its debugger writes the backtrace to the log, then
;; exits with 124, as run.sh's time limit does (run.sh kills it if it hasn't
;; within 5 s). Emacs's own debugger waited for keys no one would type.
;;
;; A GUI Emacs idle in a wait (macOS's: in its event loop) sees SIGUSR2 only
;; once something wakes it, a timer, a process's output, an event: its
;; backtrace came with run.sh's kill 5 s later. A timer each second wakes it
;; (`+test--e2e-wake'). In a Lisp loop, the quit can come first, the
;; debugger's own call quitting: ERT records the test as QUIT then, with its
;; backtrace, and goes on to the next (run.sh's report shows that backtrace
;; too). A test failing or erroring still reports as before: ERT records
;; them with `handler-bind', its debugger never entered.
(defun +test-e2e-debugger (&rest args)
  "An end-to-end Emacs's `debugger' (see A FILE STUCK): its backtrace on
stderr, then exit 124. ARGS, the debugger's, say why it was entered."
  (unwind-protect
      (+test--stderr
       (format "Backtrace (the debugger entered, %S: run.sh's SIGUSR2 at its time limit):\n%s\n"
               args
               (condition-case err
                   (let ((print-length 20))
                     (backtrace-to-string (backtrace-get-frames #'+test-e2e-debugger)))
                 (error (format "(no backtrace: %s)" (error-message-string err))))))
    (kill-emacs 124)))

(defun +test--e2e-wake ()
  "Nothing: run each second, it wakes an end-to-end Emacs idle in a wait (see
A FILE STUCK).")

(defun +test-e2e-run ()
  "Run this GUI Emacs's tests once it's up, report them on stderr (ERT's batch
report), and exit with their status. Up: idle in its command loop, as a
user's Emacs is between keys, so the config's idle timers (a preview redrawn
once typing pauses) run in the tests' waits. Not a clock timer: due before
the command loop's first read (a start slower than its delay, on a loaded
machine), Emacs runs it before it counts itself idle, and no idle timer then
ran for the whole run. Stuck, run.sh's SIGUSR2 has its backtrace (see A FILE
STUCK)."
  (setq debugger #'+test-e2e-debugger)
  (run-with-timer 1 1 #'+test--e2e-wake)
  (run-with-idle-timer
   0.5 nil
   (lambda ()
     ;; On top of other windows while the tests run: macOS takes a window
     ;; covered by others as hidden, and WebKit doesn't draw there (PDF.js
     ;; renders no page). Out of the way all the same, its own corner of the
     ;; screen (`+test-e2e-frame-place'), not taking the keyboard.
     ;; E2E_WINDOW=front: all of it on screen, focused (to watch the tests),
     ;; each a step down and right of the one before.
     (set-frame-parameter nil 'z-group 'above)
     ;; Not maximized, as config/emacs/window.el has it.
     (set-frame-parameter nil 'fullscreen nil)
     (+test-e2e-frame-reset)
     (+test-e2e-frame-put)
     (when (equal (getenv "E2E_WINDOW") "front")
       (select-frame-set-input-focus (selected-frame)))
     ;; The frame a wait whose page is hidden brings to the Space shown.
     (setq +test-e2e-frame (selected-frame))
     (+test-wait-for (lambda () (frame-visible-p (selected-frame))) 5)
     (+test-sleep 0.3)
     (let ((status 1))
       (unwind-protect
           (cl-letf* ((message-fn (symbol-function 'message))
                      ((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (when format-string
                           (+test--stderr (concat (apply #'format-message format-string args) "\n")))
                         (apply message-fn format-string args))))
             (let ((stats (ert-run-tests-batch +test-selector)))
               (setq status (if (zerop (ert-stats-completed-unexpected stats)) 0 1))))
         (kill-emacs status))))))

(provide 'test-helper)
;;; helper.el ends here
