;;; tests/unit/test-sync-script.el -*- lexical-binding: t; -*-
;; scripts/sync.sh: `doom sync' for this config, its arguments passed on,
;; DOOMDIR this folder unless set; doom sync's exit status; no Doom: says so;
;; the config's repository pulled first (a bare remote ahead: pulled, the
;; script run again, doom sync once; local commits: synced as it is). Run on
;; a copy of the scripts with a fake doom that notes what it's asked and the
;; DOOMDIR it got, HOME a temp folder (no ~/dev working copy pulled): no
;; package is touched. A working copy with nothing in it yet (a new library's):
;; said, doom sync run all the same.

(require 'cl-lib)

(defun +test-sync-script--dir (&optional status)
  "A throwaway config folder (the scripts copied) and its fake doom, which
exits STATUS (default 0) and notes its arguments and DOOMDIR in calls.log:
its path."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "sync-script/config-") t)))
         (log (expand-file-name "calls.log" dir))
         (doom (expand-file-name "doom/bin/doom" dir)))
    (make-directory (expand-file-name "scripts" dir) t)
    (dolist (script '("sync.sh" "ui.sh"))
      (copy-file (expand-file-name (concat "scripts/" script) +test-root)
                 (expand-file-name (concat "scripts/" script) dir) t))
    (make-directory (file-name-directory doom) t)
    (with-temp-file doom
      (insert (format "#!/bin/sh\necho \"doom $* DOOMDIR=$DOOMDIR${SYNC_SH_PULLED+ SYNC_SH_PULLED=$SYNC_SH_PULLED}\" >> %s\nexit %d\n"
                      log (or status 0))))
    (set-file-modes doom #o755)
    dir))

(defun +test-sync-script--run (dir env &rest args)
  "Run DIR's scripts/sync.sh with ARGS and ENV (\"NAME=VALUE\"s, before
the rest; DOOM_BIN the fake doom unless ENV names another): (STATUS . OUTPUT)."
  (with-temp-buffer
    (let* ((default-directory dir)
           (process-environment
            (append env
                    (list (concat "DOOM_BIN=" (expand-file-name "doom/bin/doom" dir)) "NO_COLOR=1"
                          (concat "HOME=" (make-temp-file (+test-tmp-file "sync-script/home-") t)))
                    (seq-remove (lambda (v) (string-match-p "\\`\\(DOOMDIR\\|SYNC_SH_PULLED\\)=" v))
                                process-environment)))
           (status (apply #'call-process "bash" nil t nil (expand-file-name "scripts/sync.sh" dir) args)))
      (cons status (buffer-string)))))

(defun +test-sync-script--calls (dir)
  "What the fake doom was asked, a line each."
  (let ((log (expand-file-name "calls.log" dir)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(ert-deftest sync-script/doom-sync-for-this-config ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
      (should (= status 0))
      (should (string-match-p "doom sync" output))
      (should (string-match-p "restart Emacs" output)))
    (should (equal (+test-sync-script--calls dir)
                   (list (concat "doom sync DOOMDIR=" (directory-file-name (file-truename dir))))))))

(ert-deftest sync-script/its-arguments-passed-on ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir nil "-u")
    (+test-sync-script--run dir nil "--rebuild" "-j" "4")
    (should (equal (mapcar (lambda (line) (car (split-string line " DOOMDIR=")))
                           (+test-sync-script--calls dir))
                   '("doom sync -u" "doom sync --rebuild -j 4")))))

(ert-deftest sync-script/doomdir-kept-when-set ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir '("DOOMDIR=/elsewhere/doom"))
    (should (equal (+test-sync-script--calls dir) '("doom sync DOOMDIR=/elsewhere/doom")))))

(ert-deftest sync-script/doom-sync-s-failure-its-status ()
  (let ((dir (+test-sync-script--dir 3)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
      (should (= status 3))
      (should (string-match-p "doom sync failed (exit 3)" output)))))

(ert-deftest sync-script/no-doom ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir '("DOOM_BIN=/no/such/doom"))))
      (should (= status 1))
      (should (string-match-p "no doom at /no/such/doom" output)))
    (should-not (+test-sync-script--calls dir))))

(ert-deftest sync-script/help ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil "--help")))
      (should (= status 0))
      (should (string-match-p "scripts/sync.sh -u" output)))
    (should-not (+test-sync-script--calls dir))))

;; ====== THE CONFIG'S REPOSITORY ======

(defun +test-sync-script--git (dir &rest args)
  "git ARGS in DIR, as a test user: its output (an error if it failed)."
  (with-temp-buffer
    (let* ((default-directory (file-name-as-directory dir))
           (status (apply #'call-process "git" nil t nil
                          "-c" "user.name=Tester" "-c" "user.email=tester@example.invalid"
                          "-c" "init.defaultBranch=main" "-c" "commit.gpgsign=false" args)))
      (unless (zerop status) (error "git %s: %s" (string-join args " ") (buffer-string)))
      (string-trim (buffer-string)))))

(defun +test-sync-script--repo (dir)
  "DIR (a config folder) made a clone of a bare remote, its files committed,
and a second clone of it: that clone's folder (to push from)."
  (let ((remote (make-temp-file (+test-tmp-file "sync-script/remote-") t))
        (other (make-temp-file (+test-tmp-file "sync-script/other-") t)))
    (+test-sync-script--git remote "init" "-q" "--bare")
    (with-temp-file (expand-file-name ".gitignore" dir) (insert "calls.log\n"))
    (+test-sync-script--git dir "init" "-q")
    (+test-sync-script--git dir "add" ".")
    (+test-sync-script--git dir "commit" "-qm" "config")
    (+test-sync-script--git dir "remote" "add" "origin" remote)
    (+test-sync-script--git dir "push" "-qu" "origin" "main")
    (delete-directory other)
    (+test-sync-script--git (file-name-directory (directory-file-name other)) "clone" "-q" remote other)
    other))

(defun +test-sync-script--commit (repo file)
  "A commit adding FILE in REPO, pushed."
  (with-temp-file (expand-file-name file repo) (insert file "\n"))
  (+test-sync-script--git repo "add" file)
  (+test-sync-script--git repo "commit" "-qm" file)
  (+test-sync-script--git repo "push" "-q"))

(ert-deftest sync-script/the-config-pulled-first ()
  "The remote ahead: the config pulled (its new commits said), before doom
sync; the script run again from them, not pulling again; doom sync once."
  (let* ((dir (+test-sync-script--dir))
         (other (+test-sync-script--repo dir)))
    (+test-sync-script--commit other "packages.el")
    (+test-sync-script--commit other "init.el")
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil "-u")))
      (should (= status 0))
      (should (string-match-p "This config pulled in" output))
      (should (string-match-p "config: 2 new commits" output))
      (should (string-match-p "sync.sh run again, as pulled" output))
      ;; Pulled once, before doom sync.
      (should (= (cl-count-if (lambda (line) (string-match-p "This config pulled" line))
                              (split-string output "\n"))
                 1))
      (should (< (string-match "config: 2 new commits" output) (string-match "doom sync" output))))
    (should (file-exists-p (expand-file-name "init.el" dir)))
    (should (equal (+test-sync-script--git dir "rev-parse" "HEAD")
                   (+test-sync-script--git other "rev-parse" "HEAD")))
    ;; Its arguments kept through the run again.
    (should (equal (mapcar (lambda (line) (car (split-string line " DOOMDIR=")))
                           (+test-sync-script--calls dir))
                   '("doom sync -u")))
    ;; Again, up to date: said, not run again.
    (pcase-let ((`(,_ . ,output) (+test-sync-script--run dir nil)))
      (should (string-match-p "config: up to date" output))
      (should-not (string-match-p "run again" output)))))

(ert-deftest sync-script/its-flag-not-in-doom-s-environment ()
  "Pulled, run again: doom sync doesn't get SYNC_SH_PULLED (it would write it
into Doom's env file). A SYNC_SH_PULLED it's run with (an Emacs's, from such
an env file): pulled all the same."
  (let* ((dir (+test-sync-script--dir))
         (other (+test-sync-script--repo dir)))
    (+test-sync-script--commit other "packages.el")
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir '("SYNC_SH_PULLED=1"))))
      (should (= status 0))
      (should (string-match-p "config: 1 new commit" output))
      (should (string-match-p "sync.sh run again, as pulled" output)))
    (should (equal (+test-sync-script--git dir "rev-parse" "HEAD")
                   (+test-sync-script--git other "rev-parse" "HEAD")))
    (should (equal (+test-sync-script--calls dir)
                   (list (concat "doom sync DOOMDIR=" (directory-file-name (file-truename dir))))))))

(ert-deftest sync-script/a-new-library-with-nothing-in-it ()
  "~/dev/agent-workspace-remote with nothing in it, its GitHub empty: no
commit yet, or an empty one, said; doom sync run all the same."
  (dolist (commit '(nil t))
    (ert-info ((format "commit: %s" commit))
      (let* ((dir (+test-sync-script--dir))
             (home (make-temp-file (+test-tmp-file "sync-script/home-") t))
             (remote (make-temp-file (+test-tmp-file "sync-script/remote-") t))
             (library (expand-file-name "dev/agent-workspace-remote" home)))
        (make-directory library t)
        (+test-sync-script--git remote "init" "-q" "--bare")
        (+test-sync-script--git (file-name-directory library) "clone" "-q" remote library)
        (when commit (+test-sync-script--git library "commit" "-q" "--allow-empty" "-m" "Begun"))
        (pcase-let ((`(,status . ,output) (+test-sync-script--run dir (list (concat "HOME=" home)))))
          (should (= status 0))
          (should (string-search (if commit
                                     "agent-workspace-remote: not pulled: synced as it is"
                                   "agent-workspace-remote: no commit yet: synced as it is")
                                 output)))
        (should (= (length (+test-sync-script--calls dir)) 1))))))

(ert-deftest sync-script/the-config-not-pulled-synced-as-it-is ()
  "A local commit the remote hasn't, the remote ahead too: not pulled, said;
doom sync run all the same. Not a repository: said too."
  (let* ((dir (+test-sync-script--dir))
         (other (+test-sync-script--repo dir)))
    (+test-sync-script--commit other "remote.el")
    (with-temp-file (expand-file-name "local.el" dir) (insert "local\n"))
    (+test-sync-script--git dir "add" "local.el")
    (+test-sync-script--git dir "commit" "-qm" "local")
    (let ((head (+test-sync-script--git dir "rev-parse" "HEAD")))
      (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
        (should (= status 0))
        (should (string-match-p "config: not pulled: synced as it is" output)))
      (should (equal (+test-sync-script--git dir "rev-parse" "HEAD") head)))
    (should (= (length (+test-sync-script--calls dir)) 1)))
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
      (should (= status 0))
      (should (string-match-p "config: not a git repository: synced as it is" output)))))
