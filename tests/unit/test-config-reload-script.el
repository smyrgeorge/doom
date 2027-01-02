;;; tests/unit/test-config-reload-script.el -*- lexical-binding: t; -*-
;; run.sh: slow
;; scripts/config-reload.sh: what a change did to this config loaded into
;; your running Emacs. On a config of the test's (a git repository: the
;; script, scripts/ui.sh and config/emacs/reload.el copied in, a config.el
;; and files of its own) and an Emacs of the test's, never yours: a batch
;; Emacs with Doom's library, its own server socket (EMACS_SOCKET_NAME),
;; that config loaded as Doom loads it. A merge: its config files loaded
;; (a new part, a default changed), what waits for a restart said
;; (packages.el, init.el, a file gone), sync.sh named, not run, and a
;; restart asked for. A file failing: said, the others loaded, 1. FILE...:
;; those, as they are (a .local/ one: config.el, which loads it); COMMIT: that commit's; BRANCH: the merge that brought it in;
;; OLD..NEW: every commit's between (a default changed in the first); nothing of Emacs's changed: said, no Emacs
;; reached. No Emacs: 3. An Emacs loading another config: refused. Wrong
;; uses: 2. Another load going: waited for. scripts/flow-load.sh, a flow's step the coordinator runs: the
;; branch's merge loaded, each exit status, run twice; of two merged
;; together, each its own; a struct's slots changed that Emacs holds: nothing
;; loaded, a restart asked for.

(require 'server)

;; ====== HELPERS ======

(defconst +test-crs--emacs (expand-file-name invocation-name invocation-directory))
(defconst +test-crs--client (executable-find "emacsclient"))
(defvar +test-crs--count 0 "Emacsen this file started: each its own server.")

(defun +test-crs--write (dir files)
  "FILES ((NAME . TEXT)...) written in DIR; a name with no text removed."
  (pcase-dolist (`(,name . ,text) files)
    (let ((file (expand-file-name name dir)))
      (if (not text)
          (delete-file file)
        (make-directory (file-name-directory file) t)
        (with-temp-file file
          (insert (if (string-suffix-p ".el" name) ";;; -*- lexical-binding: t; -*-\n" "") text "\n"))))))

(defun +test-crs--git (dir &rest args)
  "git ARGS in DIR, its output; the test fails if it does."
  (with-temp-buffer
    (let ((default-directory (file-name-as-directory dir)))
      (unless (eql 0 (apply #'call-process "git" nil t nil
                            "-c" "user.name=t" "-c" "user.email=t@t" "-c" "init.defaultBranch=main"
                            "-c" "commit.gpgsign=false" args))
        (ert-fail (list 'git args (buffer-string))))
      (string-trim (buffer-string)))))

(defun +test-crs--commit (dir message files)
  "FILES written in DIR (`+test-crs--write'), committed with MESSAGE."
  (+test-crs--write dir files)
  (+test-crs--git dir "add" "-A")
  (+test-crs--git dir "commit" "-q" "-m" message))

(defun +test-crs--merge (dir files)
  "FILES changed on a branch of DIR, merged into main as the flow merges
\(a merge commit)."
  (+test-crs--git dir "checkout" "-q" "-b" "feature")
  (+test-crs--commit dir "On the branch" files)
  (+test-crs--git dir "checkout" "-q" "main")
  (+test-crs--commit dir "On main meanwhile" '(("docs/x.md" . "x")))
  (+test-crs--git dir "merge" "-q" "--no-ff" "--no-edit" "feature"))

(defun +test-crs--history (dir count)
  "COUNT merges added to DIR's main (git fast-import: one process), each of
a side commit: a long history, as this config's."
  (let ((head (+test-crs--git dir "rev-parse" "HEAD")))
    (with-temp-buffer
      (dotimes (i count)
        (insert (format "commit refs/heads/side\nmark :%d\ncommitter t <t@t> %d +0000\ndata 4\nside\nfrom %s\n\n"
                        (1+ (* 2 i)) (+ 1000 i) (if (zerop i) head (format ":%d" (* 2 i)))))
        (insert (format "commit refs/heads/main\nmark :%d\ncommitter t <t@t> %d +0000\ndata 5\nmerge\nfrom %s\nmerge :%d\n\n"
                        (* 2 (1+ i)) (+ 1000 i) (if (zerop i) head (format ":%d" (* 2 i))) (1+ (* 2 i)))))
      (let ((default-directory (file-name-as-directory dir)))
        (unless (eql 0 (call-process-region (point-min) (point-max) "git" nil nil nil "fast-import" "--quiet"))
          (ert-fail "git fast-import"))))
    (+test-crs--git dir "reset" "-q" "--hard" "main")))

(defun +test-crs--config ()
  "A config of the test's: a git repository with the script and its
Emacs side, config.el loading config/a.el, which loads config/a/one.el;
packages.el, init.el. Its folder."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "config-reload/config-") t))))
    (dolist (file '("scripts/config-reload.sh" "scripts/flow-load.sh" "scripts/ui.sh" "scripts/lock.sh"
                    "config/emacs/reload.el" "config/emacs/structs.el"))
      (make-directory (file-name-directory (expand-file-name file dir)) t)
      (copy-file (expand-file-name file +test-root) (expand-file-name file dir)))
    (+test-crs--git dir "init" "-q")
    (+test-crs--commit dir "First"
                       '(("config.el" . "(load! \"config/a\")")
                         ("config/a.el" . "(defvar +test-crs-a 1)\n(load! \"a/one\")")
                         ("config/a/one.el" . "(defvar +test-crs-one 'old)\n(defun +test-crs-one () 'one-old)")
                         ("packages.el" . ";; packages")
                         ("init.el" . ";; init")))
    dir))

(defun +test-crs--setup (dir &optional user-dir)
  "An Emacs of the test's, not started, loading DIR's config as Doom does
\(USER-DIR, default DIR, its `doom-user-dir'): (:dir :socket :start)."
  (let* ((home (file-name-as-directory (make-temp-file (+test-tmp-file "config-reload/emacs-") t)))
         (name (format "doom-test-config-reload-%d-%d" (emacs-pid) (setq +test-crs--count (1+ +test-crs--count))))
         (socket-dir (file-name-as-directory (or server-socket-dir (temporary-file-directory))))
         (init (expand-file-name "init.el" home))
         (start (expand-file-name "start.sh" home)))
    (with-temp-file init
      (prin1 `(progn
                (require 'server)
                (setq server-socket-dir ,socket-dir server-name ,name)
                (defvar doom-emacs-dir ,+test-doom-emacs-dir)
                (defvar doom-core-dir ,doom-core-dir)
                (defvar doom-user-dir ,(or user-dir dir))
                (load ,(expand-file-name "doom-lib.el" doom-core-dir) nil t)
                (doom-load ,(expand-file-name "config.el" dir))
                (server-start)
                (while t (sleep-for 0.05)))
             (current-buffer)))
    (with-temp-file start
      (insert (format "#!/bin/sh\nexec %s --batch -Q --init-directory=%s -l %s </dev/null >>%s 2>&1\n"
                      (shell-quote-argument +test-crs--emacs)
                      (shell-quote-argument (expand-file-name "home" home))
                      (shell-quote-argument init)
                      (shell-quote-argument (expand-file-name "log" home)))))
    (set-file-modes start #o755)
    (list :dir dir :socket (expand-file-name name socket-dir) :start start)))

(defun +test-crs--eval (setup form)
  "FORM's value in SETUP's Emacs (read back), or `:none' if it doesn't
answer."
  (with-temp-buffer
    (let ((process-environment (cons (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket)) process-environment)))
      (if (eql 0 (call-process +test-crs--client nil (list t nil) nil "--timeout=5" "--eval" (prin1-to-string form)))
          (condition-case nil (car (read-from-string (buffer-string))) (error :unreadable))
        :none))))

(defun +test-crs--start (setup)
  "SETUP's Emacs started, and answering."
  (call-process "/bin/sh" nil 0 nil (plist-get setup :start))
  (should (+test-wait-for (lambda () (integerp (+test-crs--eval setup '(emacs-pid)))) 30)))

(defun +test-crs--stop (setup)
  "SETUP's Emacs gone, if it runs."
  (let ((pid (+test-crs--eval setup '(emacs-pid))))
    (when (integerp pid)
      (+test-crs--eval setup '(progn (run-at-time 0.05 nil (lambda () (kill-emacs 0))) t))
      (+test-wait-for (lambda () (not (process-attributes pid))) 10)
      (when (process-attributes pid)
        (signal-process pid 'KILL)))))

(defmacro +test-crs (spec &rest body)
  "BODY with SETUP bound to an Emacs of the test's loading DIR's config,
started, gone after. SPEC: (SETUP DIR [USER-DIR])."
  (declare (indent 1))
  `(progn
     (skip-unless +test-crs--client)
     (let ((,(car spec) (+test-crs--setup ,@(cdr spec))))
       (unwind-protect (progn (+test-crs--start ,(car spec)) ,@body)
         (+test-crs--stop ,(car spec))))))

(defun +test-crs--run (dir socket &rest args)
  "DIR's scripts/config-reload.sh run with ARGS, its Emacs SOCKET's:
\(STATUS . OUTPUT)."
  (with-temp-buffer
    (let ((process-environment
           (append (list (concat "EMACS_SOCKET_NAME=" socket)
                         (concat "EMACSCLIENT=" (or +test-crs--client "emacsclient"))
                         (concat "LOAD_LOCK=" dir ".git/load.lock") "LOCK_POLL=0.1"
                         "NO_COLOR=1")
                   process-environment)))
      (cons (apply #'call-process "bash" nil t nil (expand-file-name "scripts/config-reload.sh" dir) args)
            (buffer-string)))))

(defun +test-crs--said (run regexp)
  "Non-nil if RUN's output has a line matching REGEXP."
  (string-match-p (concat "^" regexp) (cdr run)))

;; ====== A MERGE ======

(ert-deftest config-reload-script/a-merge-loaded ()
  "The last commit a merge: its config files loaded into the Emacs, in
Doom's order (a new part, a default changed set again), each said;
packages.el and init.el waiting for a restart: sync.sh named, not run, and
a restart asked for."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (+test-crs--merge dir '(("config/a.el" . "(defvar +test-crs-a 1)\n(load! \"a/one\")\n(load! \"a/two\")")
                              ("config/a/one.el" . "(defvar +test-crs-one 'new)\n(defun +test-crs-one () 'one-new)")
                              ("config/a/two.el" . "(defvar +test-crs-two 2)")
                              ("packages.el" . ";; packages, changed")
                              ("docs/a.md" . "a")))
      (let ((run (+test-crs--run dir (plist-get setup :socket))))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: [0-9a-f]+ Merge branch 'feature'"))
        (should (+test-crs--said run (concat "  ✔ config/a\\.el ([0-9.]+ s)\n"
                                             "  ✔ config/a/one\\.el ([0-9.]+ s)\n"
                                             "  • config/a/one\\.el: set to its new default: \\+test-crs-one\n"
                                             "  ✔ config/a/two\\.el, new ([0-9.]+ s)\n")))
        (should (+test-crs--said run "==> Waits for a restart"))
        (should (+test-crs--said run "  • packages\\.el: Doom reads it as it starts, after doom sync"))
        (should (+test-crs--said run "  \\$ scripts/sync\\.sh\n  ⚠ restart Emacs for these"))
        (should-not (string-match-p "docs/a\\.md" (cdr run))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'one-new))
      (should (eq (+test-crs--eval setup '+test-crs-one) 'new))
      (should (eql (+test-crs--eval setup '+test-crs-two) 2))
      ;; Not run: the same Emacs.
      (should (integerp (+test-crs--eval setup '(emacs-pid)))))))

(ert-deftest config-reload-script/packages-el-already-synced ()
  "CONFIG_RELOAD_SYNCED (scripts/sync.sh's): packages.el waits for nothing,
init.el still does."
  (let ((dir (+test-crs--config))
        (process-environment (cons "CONFIG_RELOAD_SYNCED=1" process-environment)))
    (+test-crs--commit dir "Pins" '(("packages.el" . ";; a pin moved")))
    (let ((run (+test-crs--run dir "/no/such")))
      (should (eql (car run) 0))
      (should-not (string-search "packages.el:" (cdr run))))
    (+test-crs--commit dir "Modules" '(("packages.el" . ";; another") ("init.el" . ";; more")))
    (let ((run (+test-crs--run dir "/no/such")))
      (should (+test-crs--said run "  • init\\.el: Doom reads it"))
      (should-not (string-search "packages.el:" (cdr run))))))

(ert-deftest config-reload-script/a-branch-s-merge ()
  "BRANCH: the merge that brought it in, though another landed since; in
a long history (looking for it went on after it was found: git log's
output cut, the script ended with no word, 141)."
  (let ((dir (+test-crs--config)))
    (+test-crs--history dir 1000)
    (+test-crs (setup dir)
      (+test-crs--merge dir '(("config/a/one.el" . "(defun +test-crs-one () 'merged)")))
      (+test-crs--commit dir "Another since" '(("config/a.el" . "(defvar +test-crs-a 1)\n(load! \"a/one\")\n(error \"Not this one\")")))
      (let ((run (+test-crs--run dir (plist-get setup :socket) "feature")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: [0-9a-f]+ Merge branch 'feature'"))
        (should (+test-crs--said run "  ✔ config/a/one\\.el ("))
        (should-not (string-match-p "config/a\\.el" (cdr run))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'merged)))))

(ert-deftest config-reload-script/a-file-failing ()
  "A file failing to load: said (its error), the others loaded; 1."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (+test-crs--merge dir '(("config/a.el" . "(error \"Broken a\")")
                              ("config/a/one.el" . "(defun +test-crs-one () 'one-new)")))
      (let ((run (+test-crs--run dir (plist-get setup :socket))))
        (should (eql (car run) 1))
        (should (+test-crs--said run "  ✖ config/a\\.el: .*Broken a"))
        (should (+test-crs--said run "  ✔ config/a/one\\.el ("))
        (should (string-match-p "1 file failed to load" (cdr run))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'one-new)))))

(ert-deftest config-reload-script/files-and-a-commit ()
  "FILE...: those files as they are, against their last commit; COMMIT:
that commit's changes; nothing of Emacs's changed: said, no Emacs
reached."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (+test-crs--write dir '(("config/a/one.el" . "(defvar +test-crs-one 'edited)\n(defun +test-crs-one () 'edited)")))
      (let ((run (+test-crs--run dir (plist-get setup :socket) "config/a/one.el")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: 1 file"))
        (should (+test-crs--said run "  • config/a/one\\.el: set to its new default: \\+test-crs-one$")))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'edited))
      ;; Named from where it runs.
      (+test-crs--write dir '(("config/a/one.el" . "(defun +test-crs-one () 'from-here)")))
      (let* ((default-directory (expand-file-name "config/" dir))
             (run (+test-crs--run dir (plist-get setup :socket) "a/one.el")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "  ✔ config/a/one\\.el (")))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'from-here))
      ;; A commit's, then one of the docs only.
      (+test-crs--commit dir "One" '(("config/a/one.el" . "(defun +test-crs-one () 'committed)")))
      (+test-crs--commit dir "Docs" '(("docs/b.md" . "b")))
      (let ((run (+test-crs--run dir "/nonexistent/socket")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "  ✔ nothing of your Emacs's changed")))
      (let ((run (+test-crs--run dir (plist-get setup :socket) "HEAD~1")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: [0-9a-f]+ One"))
        (should (+test-crs--said run "  ✔ config/a/one\\.el (")))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'committed)))))

(ert-deftest config-reload-script/a-range ()
  "OLD..NEW: the files of each of its commits, against OLD (a default
changed in the first set again, though the last has it too); a file gone
written in CONFIG_RELOAD_WAITS. Ends that are no commits: 2. Nothing in it:
said."
  (let* ((dir (+test-crs--config))
         (old (+test-crs--git dir "rev-parse" "HEAD"))
         (waits (concat dir ".git/waits")))
    (+test-crs (setup dir)
      (+test-crs--commit dir "One" '(("config/a/one.el" . "(defvar +test-crs-one 'new)\n(defun +test-crs-one () 'one-new)")
                                     ("config/a/two.el" . "(error \"Gone by NEW\")")))
      (+test-crs--commit dir "Two" '(("config/a.el" . "(defvar +test-crs-a 2)\n(load! \"a/one\")")
                                     ("config/a/two.el")))
      (+test-crs--commit dir "Three" '(("docs/b.md" . "b")))
      (let ((run (+test-crs--run dir (plist-get setup :socket) (concat old "..HEAD"))))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: [0-9a-f]+\\.\\.[0-9a-f]+, 3 commits$"))
        (should (+test-crs--said run "  • config/a\\.el: set to its new default: \\+test-crs-a$"))
        (should (+test-crs--said run "  • config/a/one\\.el: set to its new default: \\+test-crs-one$"))
        (should-not (string-match-p "two\\.el" (cdr run))))
      (should (eq (+test-crs--eval setup '+test-crs-one) 'new))
      (should (eql (+test-crs--eval setup '+test-crs-a) 2))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'one-new))
      (+test-crs--commit dir "Four" '(("config/a.el" . "(defvar +test-crs-a 2)") ("config/a/one.el")))
      (let* ((process-environment (cons (concat "CONFIG_RELOAD_WAITS=" waits) process-environment))
             (run (+test-crs--run dir (plist-get setup :socket) "HEAD~1..HEAD")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: .*, 1 commit$"))
        (should (string-search "config/a/one.el: gone" (with-temp-buffer (insert-file-contents waits) (buffer-string))))))
    (let ((run (+test-crs--run dir "/nonexistent/socket" "HEAD..HEAD")))
      (should (eql (car run) 0))
      (should (+test-crs--said run "  ✔ nothing of your Emacs's changed")))
    (dolist (range '("nosuch..HEAD" "HEAD..nosuch" "HEAD~1...HEAD"))
      (should (eql (car (+test-crs--run dir "/nonexistent/socket" range)) 2)))))

(ert-deftest config-reload-script/your-own-files ()
  "FILE... your own .local/init.el (docs/local.md, kept out of git):
config.el loaded again, which loads it in its place, after its settings
and before the features; .local/config.el still last. Said."
  (let ((dir (+test-crs--config)))
    (+test-crs--commit dir "Your own"
                       '(("config.el" . "(defvar +test-crs-mine nil)
\(load (expand-file-name \".local/init.el\" doom-user-dir) t t t)
\(load! \"config/a\")
\(load (expand-file-name \".local/config.el\" doom-user-dir) t t t)")))
    (+test-crs--write dir '((".local/init.el" . "(setq +test-crs-mine 'init)")
                            (".local/config.el" . "(setq +test-crs-last (list +test-crs-mine +test-crs-a))")))
    (+test-crs (setup dir)
      (should (equal (+test-crs--eval setup '+test-crs-last) '(init 1)))
      (+test-crs--write dir '((".local/init.el" . "(setq +test-crs-mine 'edited)")))
      (let ((run (+test-crs--run dir (plist-get setup :socket) ".local/init.el")))
        (should (eql (car run) 0))
        (should (+test-crs--said run "==> Loaded into your Emacs: 1 file"))
        (should (+test-crs--said run "  ✔ config\\.el ("))
        (should (+test-crs--said run "  • \\.local/init\\.el: loaded by config\\.el, in its place"))
        (should-not (string-match-p "config/a\\.el" (cdr run))))
      (should (eq (+test-crs--eval setup '+test-crs-mine) 'edited))
      (should (equal (+test-crs--eval setup '+test-crs-last) '(edited 1))))))

(ert-deftest config-reload-script/gone-and-init ()
  "A file gone, init.el changed: waiting for a restart, said; the file
loading the gone one loaded."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (+test-crs--merge dir '(("config/a.el" . "(defvar +test-crs-a 3)")
                              ("config/a/one.el")
                              ("init.el" . ";; init, changed")))
      (let ((run (+test-crs--run dir (plist-get setup :socket))))
        (should (eql (car run) 0))
        (should (+test-crs--said run "  ✔ config/a\\.el ("))
        (should (+test-crs--said run "  • config/a/one\\.el: gone, what it defined stays"))
        (should (+test-crs--said run "  • init\\.el: Doom reads it as it starts, after doom sync")))
      ;; Its default changed, its value the old one: set again.
      (should (eql (+test-crs--eval setup '+test-crs-a) 3)))))

;; ====== REFUSED ======

(ert-deftest config-reload-script/no-emacs ()
  "No Emacs to reach: said, 3."
  (let ((dir (+test-crs--config)))
    (+test-crs--merge dir '(("config/a/one.el" . "(defun +test-crs-one () 'x)")))
    (let ((run (+test-crs--run dir "/nonexistent/socket")))
      (should (eql (car run) 3))
      (should (string-match-p "no Emacs to reach" (cdr run))))))

(ert-deftest config-reload-script/another-config ()
  "The Emacs loading its config from another folder: refused, its own
script named, nothing loaded."
  (let ((dir (+test-crs--config))
        (other (file-name-as-directory (make-temp-file (+test-tmp-file "config-reload/other-") t))))
    (+test-crs (setup dir other)
      (+test-crs--merge dir '(("config/a/one.el" . "(defun +test-crs-one () 'other)")))
      (let ((run (+test-crs--run dir (plist-get setup :socket))))
        (should (eql (car run) 2))
        (should (string-match-p (concat "loads its config from " (regexp-quote (directory-file-name other)) ", not") (cdr run))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'one-old)))))

(ert-deftest config-reload-script/wrong-uses ()
  "An option it hasn't, a file not in the config or not there, a commit
with no parent: 2."
  (let ((dir (+test-crs--config)))
    (dolist (args `(("--sync") ("/tmp/elsewhere.el") ("config/nosuch.el")
                    (,(+test-crs--git dir "rev-list" "--max-parents=0" "HEAD"))))
      (let ((run (apply #'+test-crs--run dir "/nonexistent/socket" args)))
        (should (eql (car run) 2))
        (should (string-match-p "config-reload\\.sh: " (cdr run)))))))

;; ====== ONE LOAD AT A TIME ======

(ert-deftest config-reload-script/waits-for-another-load ()
  "Another load into Emacs going (lib-reload.sh's): it waits, saying which,
your Emacs not asked meanwhile, then loads; the lock let go. Nothing to
load: it waits for none."
  (let* ((dir (+test-crs--config))
         (lock (concat dir ".git/load.lock"))
         (asked (concat dir ".git/asked"))
         (client (concat dir ".git/client"))
         (output (generate-new-buffer " *config-reload*"))
         (other (start-process "lib-reload.sh" nil "sh" "-c" "sleep 60; :" "lib-reload.sh"))
         process)
    (+test-crs--merge dir '(("config/a/one.el" . "(defun +test-crs-one () 'x)")))
    (with-temp-file client (insert (format "#!/bin/sh\n: >'%s'\nexit 1\n" asked)))
    (set-file-modes client #o755)
    (unwind-protect
        (progn
          (make-symbolic-link (format "%d lib-reload.sh 10:00:00 lib-reload.sh agent-ui" (process-id other)) lock)
          (+test-crs--write dir '(("docs/y.md" . "y")))
          (should (eql (car (+test-crs--run dir "/nonexistent/socket" "docs/y.md")) 0))
          (setq process
                (let ((process-environment (append (list (concat "EMACSCLIENT=" client) (concat "LOAD_LOCK=" lock)
                                                         "LOCK_POLL=0.1" "NO_COLOR=1")
                                                   process-environment)))
                  (make-process :name "config-reload" :buffer output :connection-type 'pipe
                                :command (list "bash" (expand-file-name "scripts/config-reload.sh" dir)))))
          (should (+test-wait-for
                   (lambda ()
                     (string-search (format "waiting to load into your Emacs: lib-reload.sh agent-ui (pid %d, since 10:00:00)"
                                            (process-id other))
                                    (with-current-buffer output (buffer-string))))
                   10))
          (should-not (file-exists-p asked))
          (delete-file lock)
          (should (+test-wait-for (lambda () (not (process-live-p process))) 10))
          ;; It went on: this client answers for no Emacs.
          (should (file-exists-p asked))
          (should (eql (process-exit-status process) 3))
          (should-not (file-symlink-p lock)))
      (dolist (each (list process other))
        (when (process-live-p each) (delete-process each)))
      (kill-buffer output))))

;; ====== FLOW-LOAD ======

(defun +test-crs--load (dir socket &rest env)
  "DIR's scripts/flow-load.sh run for the branch feature, its Emacs
SOCKET's, ENV over its environment: (STATUS . OUTPUT)."
  (with-temp-buffer
    (let ((process-environment
           (append env
                   (list "AGENT_WORKSPACE_BRANCH=feature" "AGENT_WORKSPACE_ISSUE=doom-x"
                         (concat "EMACS_SOCKET_NAME=" socket)
                         (concat "EMACSCLIENT=" (or +test-crs--client "emacsclient"))
                         (concat "LOAD_LOCK=" dir ".git/load.lock") "LOCK_POLL=0.1"
                         "NO_COLOR=1")
                   process-environment)))
      (cons (call-process "bash" nil t nil (expand-file-name "scripts/flow-load.sh" dir))
            (buffer-string)))))

(ert-deftest config-reload-script/a-flow-s-load ()
  "The branch's merge loaded, though another commit landed since and a
file has the branch's name, what waits for a restart said; again: 0. A
file failing: 1."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (+test-crs--merge dir '(("config/a/one.el" . "(defun +test-crs-one () 'merged)")
                              ("packages.el" . ";; packages, changed")))
      (+test-crs--commit dir "Another since" '(("feature" . "a file")))
      (dotimes (_ 2)
        (let ((run (+test-crs--load dir (plist-get setup :socket))))
          (should (eql (car run) 0))
          (should (+test-crs--said run "  ✔ config/a/one\\.el ("))
          (should (+test-crs--said run "==> Waits for a restart"))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'merged))
      (+test-crs--git dir "checkout" "-q" "feature" "--")
      (+test-crs--commit dir "Broken" '(("config/a/one.el" . "(error \"Broken one\")")))
      (+test-crs--git dir "checkout" "-q" "main")
      (+test-crs--git dir "merge" "-q" "--no-ff" "--no-edit" "refs/heads/feature")
      (should (eql (car (+test-crs--load dir (plist-get setup :socket))) 1)))))

(ert-deftest config-reload-script/a-flow-s-load-of-a-changed-struct ()
  "A struct's slot added, Emacs holding a record of it: 4, nothing of the merge
loaded, the struct, its slot and the restart said. No record: 0, loaded."
  (let* ((dir (+test-crs--config))
         (one (lambda (slots value)
                (format "(cl-defstruct +test-crs-rec %s)\n(defun +test-crs-one () '%s)" slots value))))
    (+test-crs--commit dir "A struct" `(("config/a/one.el" . ,(funcall one "name state" "old"))))
    (+test-crs (setup dir)
      (+test-crs--eval setup '(progn (setq +my/test-crs-held (list (make-+test-crs-rec :name 1 :state 2))) t))
      (+test-crs--merge dir `(("config/a/one.el" . ,(funcall one "name effort state" "merged"))))
      (let ((run (+test-crs--load dir (plist-get setup :socket))))
        (should (eql (car run) 4))
        (should (string-search "✖ +test-crs-rec: added effort\n" (cdr run)))
        (should (string-search "holds records made before. Restart Emacs" (cdr run)))
        (should (string-search "flow-load.sh: feature not loaded: nothing to fix, restart Emacs" (cdr run))))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'old))
      (+test-crs--eval setup '(progn (setq +my/test-crs-held nil) t))
      (should (eql (car (+test-crs--load dir (plist-get setup :socket))) 0))
      (should (eq (+test-crs--eval setup '(+test-crs-one)) 'merged)))))

(ert-deftest config-reload-script/a-flow-s-load-of-two-merged-together ()
  "Two branches merged one after the other, main moved to the last merge: each
one's load has its own files, not the other's."
  (let ((dir (+test-crs--config)))
    (+test-crs (setup dir)
      (dolist (branch '(("feature" "config/a/one.el" . "(defun +test-crs-one () 'merged)")
                        ("other" "config/a.el" . "(defvar +test-crs-a 1)\n(defvar +test-crs-b 2)\n(load! \"a/one\")")))
        (+test-crs--git dir "checkout" "-q" "-b" (car branch) "main")
        (+test-crs--commit dir "On the branch" (list (cdr branch))))
      (+test-crs--git dir "checkout" "-q" "--detach" "main")
      (dolist (branch '("feature" "other"))
        (+test-crs--git dir "merge" "-q" "--no-ff" "--no-edit" (concat "refs/heads/" branch)))
      (+test-crs--git dir "checkout" "-q" "-B" "main")
      (pcase-dolist (`(,branch ,own ,not) '(("feature" "config/a/one\\.el" "config/a\\.el")
                                            ("other" "config/a\\.el" "config/a/one\\.el")))
        (let ((run (+test-crs--load dir (plist-get setup :socket) (concat "AGENT_WORKSPACE_BRANCH=" branch))))
          (should (eql (car run) 0))
          (should (+test-crs--said run (concat "  ✔ " own " (")))
          (should-not (+test-crs--said run (concat "  ✔ " not " ("))))))))

(ert-deftest config-reload-script/a-flow-s-load-of-nothing ()
  "No branch, none of that name, one with nothing of its own, one changing
the docs alone: 0, no Emacs reached. Not merged, or no
AGENT_WORKSPACE_BRANCH: 2. No Emacs: 3."
  (let ((dir (+test-crs--config))
        (loads (lambda (dir &rest env) (apply #'+test-crs--load dir "/nonexistent/socket" env))))
    (+test-crs--git dir "branch" "feature")
    (dolist (env '(nil ("AGENT_WORKSPACE_BRANCH=") ("AGENT_WORKSPACE_BRANCH=feat/other")))
      (let ((run (apply loads dir env)))
        (should (eql (car run) 0))
        (should (string-search "nothing to load" (cdr run)))))
    (should (eql (car (funcall loads dir "AGENT_WORKSPACE_BRANCH")) 2))
    (+test-crs--git dir "branch" "-D" "feature")
    (+test-crs--merge dir '(("docs/a.md" . "a")))
    (should (eql (car (funcall loads dir)) 0))
    (+test-crs--git dir "checkout" "-q" "feature")
    (+test-crs--commit dir "More" '(("config/a/one.el" . "(defun +test-crs-one () 'more)")))
    (+test-crs--git dir "checkout" "-q" "main")
    (let ((run (funcall loads dir)))
      (should (eql (car run) 2))
      (should (string-search "feature isn't merged into main" (cdr run))))
    (+test-crs--git dir "merge" "-q" "--no-ff" "--no-edit" "feature")
    (should (eql (car (funcall loads dir)) 3))))
