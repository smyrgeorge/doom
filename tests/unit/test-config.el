;;; tests/unit/test-config.el -*- lexical-binding: t; -*-
;; config.el: the whole config loads, in order, without errors; the files it
;; loads exist, Doom's pdf module stays out; its own settings (CUSTOM CONFIG);
;; your own .local/, made from templates/local/ (tests/unit/test-local.el: one
;; of your own); the load order the files' comments ask for; nothing from
;; tests/ is loaded.

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it
(setq native-comp-enable-subr-trampolines nil) ; mocking primitives compiles none
(setq +test-compile t)                  ; its pass runs, as in Emacs (tests/helper.el)

;; ====== LOADING IT ======

(defun +test-config--forms (&optional file)
  "config.el's top-level forms (FILE's, a full name), in order."
  (with-temp-buffer
    (insert-file-contents (or file (expand-file-name "config.el" +test-root)))
    (let (forms)
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file))
      (nreverse forms))))

(defun +test-config--loads ()
  "The files config.el loads (\"config/emacs\"...), in order: its `load!'s,
and its `+my/feature!'s (config/NAME, a feature that can be off)."
  (cl-loop for form in (+test-config--forms)
           when (eq (car-safe form) 'load!) collect (cadr form)
           when (eq (car-safe form) '+my/feature!) collect (format "config/%s" (cadr form))))

(defun +test-config--optional ()
  "The features config.el loads with `+my/feature!', that can be off: their
names, in order."
  (cl-loop for form in (+test-config--forms)
           when (eq (car-safe form) '+my/feature!) collect (cadr form)))

(defun +test-config--file (name)
  "NAME (\"config/emacs\") as a file of this config."
  (expand-file-name (concat name ".el") +test-root))

(defun +test-config--parts (name)
  "The parts file NAME (\"config/merge\") loads (\"config/merge/git\"...), in
order, theirs included: the `load!'s among its top-level forms, and in a
top-level `when' (another feature's part, loaded while that one is on:
config/notify.el's). Of those `+my/neomacs-p' decides, this program's (bound
by the test: the other's)."
  (with-temp-buffer
    (insert-file-contents (+test-config--file name))
    (let (parts)
      (condition-case nil
          (while t
            (let ((form (read (current-buffer))))
              (dolist (load (pcase form
                              (`(if +my/neomacs-p ,neomacs . ,emacs) (if +my/neomacs-p (list neomacs) emacs))
                              (`(when +my/neomacs-p . ,neomacs) (and +my/neomacs-p neomacs))
                              (`(when ,_ . ,loads) loads)
                              (_ (list form))))
                (when (eq (car-safe load) 'load!)
                  (push (concat (file-name-directory name) (cadr load)) parts)))))
        (end-of-file))
      (cl-loop for part in (nreverse parts)
               append (append (+test-config--parts part) (list part))))))

(defun +test-config--all-parts (name)
  "The parts file NAME loads in Emacs, then those it loads in neomacs only."
  (delete-dups (append (let ((+my/neomacs-p nil)) (+test-config--parts name))
                       (let ((+my/neomacs-p t)) (+test-config--parts name)))))

(defun +test-config--deferred-parts (name)
  "The parts file NAME (\"config/commit\") loads once a package has
\(\"config/commit/git\"...), in order: the `load!'s in its top-level
`after!'s."
  (with-temp-buffer
    (insert-file-contents (+test-config--file name))
    (let (parts)
      (condition-case nil
          (while t
            (let ((form (read (current-buffer))))
              (when (eq (car-safe form) 'after!)
                (dolist (inner (cddr form))
                  (when (eq (car-safe inner) 'load!)
                    (push (concat (file-name-directory name) (cadr inner)) parts))))))
        (end-of-file))
      (nreverse parts))))

(defvar +test-config--history-before
  (seq-difference (mapcar #'car load-history)
                  (mapcar (lambda (part) (expand-file-name (concat "config/emacs/" part ".el") +test-root))
                          '("libraries" "os" "features")))
  "The files loaded before config.el; but config/emacs/libraries.el, os.el
and features.el, which tests/helper.el loads too (config.el loads them again,
with config/emacs.el).")

(defvar +test-config--features-before features
  "The features loaded before config.el.")

(defvar +test-config--features-after nil
  "The features loaded once config.el has, before any test ran.")

(defvar +test-config--error nil "What loading config.el signalled, if anything.")

(defvar +test-config--processes nil "The programs loading config.el tried to run.")

(defvar +test-config--default-directory nil
  "`default-directory' in the buffer config.el was loaded in.")

(defvar +test-config--fill-column-buffer nil
  "`fill-column' in that buffer.")

(defvar +test-config--loaded-files nil
  "This config's files loading config.el loaded, in the order they were.")

(defvar +test-config--history nil
  "Every file loading config.el loaded (.local/'s too), in the order they
were.")

;; Loaded once, as Doom does at startup, no program allowed to run.
(with-temp-buffer
  (cl-letf* ((record (lambda (name result)
                       (lambda (&rest args) (push (cons name args) +test-config--processes) result)))
             ((symbol-function 'make-process) (funcall record 'make-process nil))
             ((symbol-function 'start-process) (funcall record 'start-process nil))
             ((symbol-function 'start-file-process) (funcall record 'start-file-process nil))
             ((symbol-function 'call-process) (funcall record 'call-process 1))
             ((symbol-function 'process-file) (funcall record 'process-file 1))
             ((symbol-function 'make-network-process) (funcall record 'make-network-process nil)))
    (condition-case err
        (+test-load "config")
      (error (setq +test-config--error err))))
  (setq +test-config--default-directory default-directory
        +test-config--fill-column-buffer fill-column
        +test-config--features-after features))

(let ((root (file-name-as-directory (expand-file-name +test-root))))
  (setq +test-config--loaded-files
        (cl-loop for file in (reverse (mapcar #'car load-history))
                 when (and (stringp file)
                           (string-prefix-p root file)
                           (not (member file +test-config--history-before)))
                 collect file)))

(setq +test-config--history
      (cl-loop for file in (reverse (mapcar #'car load-history))
               when (and (stringp file) (not (member file +test-config--history-before)))
               collect file))

(defun +test-config--loaded ()
  "This config's files loaded by config.el, in the order they were."
  +test-config--loaded-files)

;; ====== IT LOADS ======

(ert-deftest config/loads-without-errors ()
  (should-not +test-config--error)
  (should (assoc (expand-file-name "config.el" +test-root) load-history)))

(ert-deftest config/loading-runs-no-program ()
  "Loading the config starts nothing (servers, git, Claude...): that waits
until something is used."
  (should-not +test-config--processes))

(ert-deftest config/loads-every-file-in-order ()
  "Each file config.el names, once, in its order, config.el itself last. A
file is recorded once it has loaded: its parts (config/merge/...) before it."
  (let ((expected (append (cl-loop for name in (+test-config--loads)
                                   append (mapcar #'+test-config--file
                                                  (append (+test-config--parts name) (list name))))
                          (list (expand-file-name "config.el" +test-root)))))
    (should (equal (+test-config--loaded) expected))))

(ert-deftest config/loaded-files-exist ()
  (let ((loads (+test-config--loads)))
    (should (> (length loads) 20))
    (dolist (name loads)
      (should (string-prefix-p "config/" name))
      (should (file-exists-p (+test-config--file name)))
      ;; Its parts, in its folder.
      (dolist (part (+test-config--parts name))
        (should (string-prefix-p (concat name "/") part))
        (should (file-exists-p (+test-config--file part)))))
    ;; Each once.
    (should (equal loads (delete-dups (copy-sequence loads))))))

(ert-deftest config/pdf-module-off-our-pdf-on ()
  "Doom's pdf module (pdf-tools) is off: PDFs are this config's own viewer
(config/pdf, WebKit), loaded; pdf-tools' old setup is gone."
  (should-not (+test-module-p :tools 'pdf))
  (should (member "config/pdf" (+test-config--loads))))

(defun +test-config--el-files (dir)
  "DIR's Emacs Lisp files, not an editor's own copies while a file is edited:
lock files (.#NAME.el) and flycheck's (flycheck_NAME.el)."
  (seq-remove (lambda (file) (string-prefix-p "flycheck_" file))
              (directory-files dir nil "\\`[^.#].*\\.el\\'")))

(defun +test-config--all-el-files ()
  "Every Emacs Lisp file under config/, its folders' too, but an editor's own
copies while a file is edited (`+test-config--el-files'): flycheck's, made
and deleted as it checks (the user's Emacs on a file edited meanwhile), gone
before a test read it."
  (seq-remove (lambda (file)
                (let ((name (file-name-nondirectory file)))
                  (or (string-prefix-p "flycheck_" name) (string-prefix-p ".#" name))))
              (directory-files-recursively (expand-file-name "config/" +test-root) "\\.el\\'")))

(ert-deftest config/every-config-file-accounted-for ()
  "Each config/*.el is loaded, and each config/NAME/*.el a part
config/NAME.el loads: none forgotten."
  (let ((loads (+test-config--loads))
        (dir (expand-file-name "config/" +test-root)))
    (dolist (file (+test-config--el-files dir))
      (let ((name (concat "config/" (file-name-sans-extension file))))
        (should (member name loads))))
    (dolist (folder (directory-files dir nil "\\`[^.]"))
      (when (file-directory-p (expand-file-name folder dir))
        (let ((entry (concat "config/" folder)))
          (should (member entry loads))
          (dolist (file (+test-config--el-files (expand-file-name folder dir)))
            (should (member (concat entry "/" (file-name-sans-extension file))
                            (append (+test-config--all-parts entry)
                                    (+test-config--deferred-parts entry))))))))))

(ert-deftest config/deferred-parts-wait-for-their-package ()
  "A feature's parts loaded in an `after!' (the commit panel's, with Magit)
aren't loaded as Emacs starts, nor is their package: the feature's commands
are autoloads from it."
  (let ((deferred (cl-loop for name in (+test-config--loads)
                           append (+test-config--deferred-parts name))))
    (should (member "config/commit/git" deferred))
    (dolist (part deferred)
      (should-not (member (+test-config--file part) (+test-config--loaded)))))
  (should-not (memq 'magit +test-config--features-after))
  (should (autoloadp (symbol-function '+my/commit-read))))

(ert-deftest config/files-are-lexical-and-say-so ()
  "Every config file uses lexical binding (compile.el relies on it) and its
header says what loads it: config.el, or for a part its file (config/merge.el)."
  (dolist (name (+test-config--loads))
    (dolist (file (cons name (append (+test-config--all-parts name) (+test-config--deferred-parts name))))
      (with-temp-buffer
        (insert-file-contents (+test-config--file file))
        (goto-char (point-min))
        (should (looking-at-p (format ";;; \\$DOOMDIR/%s\\.el -\\*- lexical-binding: t; -\\*-"
                                      (regexp-quote file))))
        (should (re-search-forward
                 (format "Loaded \\(?:last \\)?from\\(?:\n;;\\)? %s\\.el"
                         (if (equal file name)
                             "config"
                           (regexp-quote (directory-file-name (file-name-directory file)))))
                 (save-excursion (forward-line 5) (point)) t)))))
  (with-temp-buffer
    (insert-file-contents (expand-file-name "config.el" +test-root))
    (should (looking-at-p ";;; \\$DOOMDIR/config\\.el -\\*- lexical-binding: t; -\\*-"))))

(ert-deftest config/no-function-defined-twice ()
  "No function or macro is defined in two of the config's files, nor twice
in one: the one loaded last replaces the other for its callers too. The
sidebar's follow (config/treemacs/follow.el) compared the projects its git
poll means, those of a tree on screen, not its workspace's (doom-u8b6)."
  (let ((seen (make-hash-table :test #'equal))
        (twice nil))
    (dolist (file (cons (expand-file-name "config.el" +test-root) (+test-config--all-el-files)))
      (with-temp-buffer
        (insert-file-contents file)
        (goto-char (point-min))
        (while (re-search-forward "^(\\(?:cl-\\)?\\(?:defun\\|defmacro\\|defsubst\\)\\*? +\\([^ ()\n]+\\)" nil t)
          (let ((name (match-string 1)))
            (when-let* ((other (gethash name seen)))
              (push (list name (file-relative-name other +test-root) (file-relative-name file +test-root))
                    twice))
            (puthash name file seen)))))
    (should (> (hash-table-count seen) 500))
    (should-not twice)))

(ert-deftest config/nothing-from-tests ()
  "The config never loads anything under tests/ (only tests/run.sh does)."
  (let ((tests (file-name-as-directory (expand-file-name "tests" +test-root))))
    (dolist (file (+test-config--loaded))
      (should-not (string-prefix-p tests file)))
    (dolist (name (+test-config--loads))
      (should-not (string-match-p "\\`tests\\b\\|/tests/" name))))
  (let ((text (mapconcat (lambda (name)
                           (with-temp-buffer
                             (insert-file-contents (+test-config--file name))
                             (buffer-string)))
                         (cons "config" (+test-config--loads)) "\n")))
    (should-not (string-match-p "(load!? +\"[^\"]*tests/" text))
    (should-not (string-match-p "test-helper\\|tests/helper" text))))

(ert-deftest config/loads-again ()
  "Loaded a second time (doom/reload): no error, still one compile timer."
  (with-temp-buffer
    (+test-load "config"))
  (should (= (cl-count #'+my/compile-config-functions-h timer-idle-list
                       :key #'timer--function)
             1))
  (should (= (cl-count #'+my/compile-pending-h after-load-functions) 1)))

;; ====== CUSTOM CONFIG ======

(ert-deftest config/identity ()
  (should (equal user-full-name "Yorgos S."))
  (should (equal user-mail-address "smyrgeorge@gmail.com")))

(ert-deftest config/font-theme-line-numbers ()
  (should (fontp doom-font))
  (should (equal (format "%s" (font-get doom-font :family)) "JetBrains Mono"))
  ;; macOS: 13 px; Linux: 10 pt (the screen's DPI followed).
  (should (eql (font-get doom-font :size) (if (eq system-type 'darwin) 13 10.0)))
  (should (eq doom-theme 'doom-one))
  (should (eq display-line-numbers-type t)))

(ert-deftest config/org-directory ()
  (should (equal org-directory "~/dev/org/")))

(ert-deftest config/default-directory-home ()
  (should (equal +test-config--default-directory "~")))

(ert-deftest config/fill-column-120-everywhere ()
  "Maximum line length 120, as every buffer's default (setq-default)."
  (should (= (default-value 'fill-column) 120))
  (should (= +test-config--fill-column-buffer 120))
  (with-temp-buffer
    (should (= fill-column 120)))
  (should (member '(setq-default fill-column 120) (+test-config--forms))))

(ert-deftest config/projects-under-dev ()
  "Where Projectile finds projects: set here, config/projectile.el sets none."
  (should (equal projectile-project-search-path '("~/dev")))
  (should (member '(setq projectile-project-search-path '("~/dev")) (+test-config--forms))))

(ert-deftest config/email-synced-every-5-minutes ()
  "Mail synced every 5 minutes while it's open: set here (config/email.el)."
  (should (= +my/email-sync-every 5)))

(ert-deftest config/tiling-strategy-tall ()
  (should (eq +my/tiling-strategy 'tall))
  (should (eq (default-value '+my/tiling-strategy) 'tall)))

(ert-deftest config/tiling-first ()
  "Tiling first (config/tiling/apps.el): applications in new panes."
  (should (equal display-buffer-overriding-action '((+my/tiling--display))))
  (should (memq 'ghostel-mode (+my/tiling--apps)))
  ;; Mail left out for now (config.el): Doom's *notmuch* workspace.
  (should-not (memq 'notmuch-hello-mode (+my/tiling--apps)))
  ;; The calendar left out (SPC o k): a tab in the window you're in.
  (should-not (memq 'calfw-calendar-mode (+my/tiling--apps)))
  (should (memq 'agent-shell-mode (+my/tiling--apps))))

(ert-deftest config/tiling-can-be-taken-out ()
  "Tiling first lives in config/tiling.el and config/tiling/: config.el loads
it and chooses its strategy and applications; no other file uses it, so
without that `load!' each feature opens its windows as it does alone."
  (let ((users nil))
    (dolist (file (+test-config--all-el-files))
      (unless (string-match-p "/config/tiling\\(?:\\.el\\|/\\)" file)
        (with-temp-buffer
          (insert-file-contents file)
          (when (re-search-forward "+my/tiling" nil t)
            (push (file-relative-name file +test-root) users)))))
    (should-not users))
  (let ((forms (seq-filter (lambda (form) (string-match-p "+my/tiling" (format "%S" form)))
                           (+test-config--forms))))
    (should (equal (mapcar (lambda (form) (seq-take form 2)) forms)
                   '((setq +my/tiling-strategy) (setq +my/tiling-apps))))))

(ert-deftest config/notifications-can-be-taken-out ()
  "Notifications live in config/notify.el and config/notify/ (the desktop's
side, `+my/os-notify', in config/emacs/os.el): config.el loads them, a feature
that can be off (`+my/feature!'), no other file fires one, so off nothing
notifies and nothing breaks."
  (let ((users nil))
    (dolist (file (+test-config--all-el-files))
      (unless (string-match-p "/config/notify\\(?:\\.el\\|/\\)" file)
        (with-temp-buffer
          (insert-file-contents file)
          (when (re-search-forward "+my/notify" nil t)
            (push (file-relative-name file +test-root) users)))))
    (should-not users))
  (should (equal (seq-filter (lambda (form) (string-match-p "notify" (format "%S" form)))
                             (+test-config--forms))
                 '((+my/feature! notify)))))

(ert-deftest config/your-agent-claude-code ()
  "Your agent is Claude Code, chosen here: SPC o c starts it without asking
which (config/agent-shell.el chooses none)."
  (should (eq agent-shell-preferred-agent-config 'claude-code)))

(ert-deftest config/claude-carries-over-what-you-chose ()
  "A new session's prompt gets the buffer's comments, the selection, dired's
marked files, an image; not the line you're on, nor the error there (agent-shell's
default: every new prompt started with the line)."
  (should (equal agent-shell-context-sources '(annotations files region))))

(ert-deftest config/pdf-dark-pages ()
  "PDFs open with dark pages (config/pdf.el's own default: light)."
  (should (eq +my/pdf-dark-pages t)))

(ert-deftest config/agent-workspace-agents-talk-nothing-from-outside ()
  "The agent workspace's agents talk to each other (config/agent-workspace.el's
own default), but no event from outside reaches them, for now (its own
default: on)."
  (should (eq agent-workspace-agents-talk t))
  (should-not agent-workspace-outside-events))

;; ====== YOUR OWN (.local/) ======

(defun +test-config--local (file)
  "FILE (\"init.el\") of the .local/ config.el made, in the tests' folder."
  (expand-file-name (concat ".local/" file) +my/local-root))

(defun +test-config--text (file)
  (with-temp-buffer
    (insert-file-contents file)
    (buffer-string)))

(ert-deftest config/local-made-from-its-template ()
  "Started without .local/, Emacs made it from templates/local/: its two
files, as they are there. In the tests' temp folder (tests/helper.el), never
this config's."
  (should-not (string-prefix-p (file-truename +test-root) (file-truename +my/local-root)))
  (should (equal (directory-files (expand-file-name ".local/" +my/local-root) nil "\\`[^.]")
                 '("config.el" "init.el")))
  (dolist (file '("init.el" "config.el"))
    (should (equal (+test-config--text (+test-config--local file))
                   (+test-config--text (expand-file-name (concat "templates/local/" file) +test-root))))))

(ert-deftest config/local-template-loads-and-sets-nothing ()
  "The .local/ made from the template loaded, with no error, and set nothing:
its files only comments (config.el's settings, above, as they are)."
  (should-not +test-config--error)
  (dolist (file '("init.el" "config.el"))
    (should (member (+test-config--local file) +test-config--history))
    (should-not (+test-config--forms (+test-config--local file)))
    (with-temp-buffer
      (insert-file-contents (+test-config--local file))
      (should (looking-at-p (format ";;; \\$DOOMDIR/\\.local/%s -\\*- lexical-binding: t; -\\*-"
                                    (regexp-quote file)))))))

(ert-deftest config/local-template-name-and-email-commented-out ()
  "templates/local/init.el: your name and email, commented out, with
placeholders; uncommented, they are a setq of the two. Its config.el only
says what it's for."
  (let ((text (+test-config--text (expand-file-name "templates/local/init.el" +test-root))))
    (should (string-match "^;; (setq user-full-name .*\n;; +user-mail-address .*$" text))
    (should (equal (read (replace-regexp-in-string "^;; " "" (match-string 0 text)))
                   '(setq user-full-name "Your Name" user-mail-address "you@example.com"))))
  (should-not (+test-config--forms (expand-file-name "templates/local/config.el" +test-root)))
  (should (equal (directory-files (expand-file-name "templates/local/" +test-root) nil "\\`[^.]")
                 '("config.el" "init.el"))))

(ert-deftest config/local-kept-out-of-git ()
  "/.local/ in .gitignore: git ignores your .local/ (never committed),
not templates/local/."
  (should (member "/.local/" (split-string (+test-config--text (expand-file-name ".gitignore" +test-root))
                                           "\n")))
  ;; Git there to ask (not in a copy, nor a worktree mounted alone in Docker).
  (skip-unless (and (executable-find "git")
                    (let ((default-directory +test-root))
                      (= (call-process "git" nil nil nil "rev-parse" "--git-dir") 0))))
  (let ((default-directory +test-root))
    (should (= (call-process "git" nil nil nil "check-ignore" "-q" ".local/init.el") 0))
    (should (= (call-process "git" nil nil nil "check-ignore" "-q" "templates/local/init.el") 1))
    (should (equal (process-lines "git" "ls-files" "--" ".local") nil))))

;; ====== FEATURES TURNED OFF ======
;; tests/unit/test-features.el: the whole config with them off.

(ert-deftest config/no-feature-off ()
  "Nothing turned off (the template's .local/init.el): `+my/features-off'
empty, every feature that can be off loaded, said to be one."
  (should-not +my/features-off)
  (should (equal (sort (copy-sequence +my/features-optional) #'string<)
                 (sort (+test-config--optional) #'string<)))
  (dolist (name (+test-config--optional))
    (should (member (+test-config--file (format "config/%s" name)) (+test-config--loaded)))))

(ert-deftest config/features-that-can-be-off-documented ()
  "Those config.el loads with `+my/feature!', each its config/NAME.el:
docs/local.md's table of the features that can be off, no more, no fewer."
  (let ((names (+test-config--optional))
        (documented nil))
    (should (> (length names) 2))
    (dolist (name names)
      (should (file-exists-p (+test-config--file (format "config/%s" name)))))
    (with-temp-buffer
      (insert-file-contents (expand-file-name "docs/local.md" +test-root))
      (should (re-search-forward "^## Turning a feature off$" nil t))
      (let ((end (save-excursion (if (re-search-forward "^## " nil t) (point) (point-max)))))
        (while (re-search-forward "^| `\\([a-z-]+\\)` |" end t)
          (push (intern (match-string 1)) documented))))
    (should (equal (sort documented #'string<) (sort (copy-sequence names) #'string<)))))

(ert-deftest config/feature-p-asked-of-those-only ()
  "The features the others ask `+my/feature-p' about (to do without one) are
those that can be off: one that can't is always on."
  (let ((optional (+test-config--optional))
        (asked nil))
    (dolist (file (+test-config--all-el-files))
      (with-temp-buffer
        (insert-file-contents file)
        (while (re-search-forward "(\\+my/feature-p '\\([a-z-]+\\))" nil t)
          (push (intern (match-string 1)) asked))))
    (should (memq 'telegram asked))
    (dolist (name asked)
      (should (memq name optional)))))

;; ====== LOAD ORDER ======

(defun +test-config--position (form)
  (seq-position (+test-config--forms) form))

(defun +test-config--load-position (name)
  (seq-position (+test-config--loads) name))

(ert-deftest config/order-settings-before-files ()
  "The settings the files read when they load come first: the tiling strategy,
dark PDF pages, the agent workspace's switches (their files' defvars keep
them)."
  (should (< (+test-config--position '(setq +my/tiling-strategy 'tall))
             (+test-config--position '(load! "config/tiling"))))
  (should (< (+test-config--position '(setq +my/pdf-dark-pages t))
             (+test-config--position '(load! "config/pdf"))))
  (should (< (+test-config--position '(setq agent-workspace-outside-events nil))
             (+test-config--position '(+my/feature! agent-workspace))))
  (should (< (+test-config--position '(setq-default fill-column 120))
             (+test-config--position '(load! "config/editor"))))
  (should (< (+test-config--position '(setq +my/email-sync-every 5))
             (+test-config--position '(+my/feature! email)))))

(ert-deftest config/order-local-around-the-features ()
  "config.el loads .local/init.el after its own settings, before its first
load!: its values over config.el's, every feature seeing them; and
.local/config.el after its last load!, last."
  (let* ((forms (+test-config--forms))
         (init (+test-config--position '(load (expand-file-name ".local/init.el" +my/local-root) t t t)))
         (config (+test-config--position '(load (expand-file-name ".local/config.el" +my/local-root) t t t)))
         (settings (cl-position-if (lambda (form) (memq (car-safe form) '(setq setq-default))) forms
                                   :from-end t))
         (loads (cl-loop for form in forms for i from 0 when (eq (car-safe form) 'load!) collect i)))
    (should (< settings init (car loads)))
    (should (< (car (last loads)) config))
    (should (= config (1- (length forms)))))
  ;; As they loaded: .local/ made first.
  (let ((at (lambda (file) (seq-position +test-config--history file))))
    (should (< (funcall at (+test-config--local "init.el"))
               (funcall at (+test-config--file "config/emacs/libraries"))))
    (should (< (funcall at (+test-config--file "config/search"))
               (funcall at (+test-config--local "config.el"))))))

(ert-deftest config/order-webkit-before-its-pages ()
  "config/webkit.el, before the Markdown and Mermaid previews, the PDF viewer
and drawings built on it (config/markdown.el binds its clicks as it loads)."
  (should (< (+test-config--load-position "config/webkit")
             (+test-config--load-position "config/markdown")))
  (should (< (+test-config--load-position "config/webkit")
             (+test-config--load-position "config/mermaid")))
  (should (< (+test-config--load-position "config/webkit")
             (+test-config--load-position "config/pdf")))
  (should (< (+test-config--load-position "config/webkit")
             (+test-config--load-position "config/excalidraw")))
  (should (eq (lookup-key +my/excalidraw-mode-map [down-mouse-1]) #'+my/webkit-mouse-select))
  (should (eq (lookup-key +md-preview-page-mode-map [down-mouse-1]) #'+my/webkit-mouse-select))
  (should (eq (lookup-key +my/mermaid-preview-page-mode-map [down-mouse-1]) #'+my/webkit-mouse-select)))

(ert-deftest config/order-childframe-before-its-users ()
  "config/emacs/childframe.el (config/emacs.el's) before the notices, the
error stripe and WebKit's cover, which make their frames with it."
  (should (member "config/emacs/childframe"
                  (+test-config--parts "config/emacs")))
  (dolist (name '("config/banner" "config/stripe" "config/webkit"))
    (should (< (+test-config--load-position "config/emacs")
               (+test-config--load-position name)))))

(ert-deftest config/order-actions-before-pdf ()
  "config/editor.el (Option+Enter's providers) before config/pdf.el, which puts
its provider first in the Option+Enter menu, and config/excalidraw.el, which
puts its last."
  (should (< (+test-config--load-position "config/editor")
             (+test-config--load-position "config/pdf")))
  (should (< (+test-config--load-position "config/editor")
             (+test-config--load-position "config/excalidraw")))
  (should (eq (car +my/context-action-providers) '+my/context-actions-pdf))
  (should (equal (cdr +my/context-action-providers)
                 '(+my/context-actions-spelling +my/context-actions-lsp +my/context-actions-agent-shell
                   +my/context-actions-excalidraw))))

(ert-deftest config/order-window-before-tiling ()
  "Window behaviour (new windows get focus: config/emacs/window.el, part of
config/emacs.el) is set up before tiling uses it."
  (should (member "config/emacs/window" (+test-config--parts "config/emacs")))
  (should (< (+test-config--load-position "config/emacs")
             (+test-config--load-position "config/tiling"))))

(ert-deftest config/order-emacs-first ()
  "config/emacs.el is the first file config.el loads, and its parts for
Emacs's libraries (config/emacs/libraries.el, their autoloads) and what
differs between macOS and Linux (config/emacs/os.el) its first: the other
files use them."
  (should (equal (car (+test-config--loads)) "config/emacs"))
  (should (equal (seq-take (+test-config--parts "config/emacs") 2)
                 '("config/emacs/libraries" "config/emacs/os")))
  (should (equal (car (+test-config--loaded)) (+test-config--file "config/emacs/libraries"))))

(ert-deftest config/loads-no-library-it-defers ()
  "Loading config.el loads none of Emacs's libraries it uses but defers to
their first use (config/emacs/libraries.el): each costs ~8 ms as Emacs
starts, and its top-level requires loaded 33 of them, 0.26 s (doom-djc.36)."
  (should-not (seq-filter (lambda (feature)
                            (and (memq feature '(map svg dom xml color parse-time iso8601 mailcap browse-url
                                                     url url-util url-parse auth-source eieio
                                                     text-property-search ansi-color filenotify crm json))
                                 (not (memq feature +test-config--features-before))))
                          +test-config--features-after)))

(ert-deftest config/compile-sees-every-file ()
  "config/emacs/compile.el loads first, with config/emacs.el, but compiles
nothing then: its first pass waits for Emacs to be idle, so it sees every
config function, from the first file to the last."
  (should (memq +my/compile--timer timer-idle-list))
  (let ((candidates (+my/compile--candidates)))
    (should (memq '+my/tiling-split candidates))
    (should (memq '+my/context-actions candidates))
    (should (memq '+my/goto-declaration-or-usages candidates))))

(ert-deftest config/everything-defined ()
  "A command from each part of the config is there after loading."
  (dolist (fn '(+my/tiling-split +my/goto-declaration-or-usages +my/context-actions
                +my/agent-shell-theme-context +my/lsp-gitignored-directories
                +my/peek--title +my/compile-config-functions-h +my/excalidraw-insert))
    (should (fboundp fn))))

;; ====== THE TESTS' DOOM ======

(ert-deftest config/the-tests-modulep-as-doom-s ()
  "tests/helper.el's `modulep!': a module and flags from init.el; in a
module's file (`+test-load-module'), flags only ask about that module."
  (should (modulep! :ui vc-gutter))
  (should (modulep! :ui vc-gutter +pretty))
  (should-not (modulep! :ui vc-gutter +no-such-flag))
  (should-not (eval '(modulep! +pretty) t))     ; no module being loaded
  (let ((+test-module-context '(:ui vc-gutter)))
    (should (eval '(modulep! +pretty) t))
    (should-not (eval '(modulep! +no-such-flag) t)))
  (should-error (+test-load-module :ui 'no-such-module))
  ;; Doom's :system feature.
  (should (featurep :system (if (eq system-type 'darwin) 'macos 'linux))))
