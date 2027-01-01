;;; tests/unit/test-sync-script.el -*- lexical-binding: t; -*-
;; scripts/sync.sh: `doom sync' for this config, its arguments passed on,
;; DOOMDIR this folder unless set; doom sync's exit status; no Doom: says so;
;; the config's repository pulled first (a bare remote ahead: pulled, the
;; script run again, doom sync once; local commits: synced as it is). Run on
;; a copy of the scripts with a fake doom that notes what it's asked and the
;; DOOMDIR it got, HOME a temp folder (no ~/dev working copy pulled): no
;; package is touched. A working copy with nothing in it yet (a new library's):
;; said, doom sync run all the same.
;; What was pulled loaded into your Emacs after, by stand-ins of
;; lib-reload.sh and config-reload.sh (and of emacsclient: yours never
;; reached), each noting what it's asked: the libraries pulled, then the
;; config's whole range; nothing with nothing pulled, --no-reload, doom sync
;; failing, no Emacs; a restart asked for, and why; the libraries built on one
;; whose struct's slots changed not loaded; a reload failing named, the others
;; run, 5.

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
    ;; What each says and ends with: NAME.status in the config's folder.
    (dolist (script '("lib-reload.sh" "config-reload.sh"))
      (with-temp-file (expand-file-name (concat "scripts/" script) dir)
        (insert (format "#!/bin/sh
[ \"$2\" != --note ] || echo defaults > \"$3\"
said=
[ \"$2\" != --noted ] || [ ! -s \"$3\" ] || said=' (noted)'
case $1 in *..*) name=config ;; *) name=$1 ;; esac
echo \"%s $1${2+ $2}$said${SYNC_SH_PULLED+ SYNC_SH_PULLED}\" >> %s
[ -z \"$CONFIG_RELOAD_WAITS\" ] || [ ! -f %swaits ] || cat %swaits > \"$CONFIG_RELOAD_WAITS\"
[ \"$2\" = --note ] || [ ! -f %s$name.status ] || exit \"$(cat %s$name.status)\"
" script log dir dir dir dir))))
    (let ((client (expand-file-name "doom/emacsclient" dir)))
      (with-temp-file client (insert "#!/bin/sh\n[ -z \"$NO_SERVER\" ]\n"))
      (set-file-modes client #o755))
    dir))

(defun +test-sync-script--run (dir env &rest args)
  "Run DIR's scripts/sync.sh with ARGS and ENV (\"NAME=VALUE\"s, before
the rest; DOOM_BIN the fake doom unless ENV names another): (STATUS . OUTPUT)."
  (with-temp-buffer
    (let* ((default-directory dir)
           (process-environment
            (append env
                    (list (concat "DOOM_BIN=" (expand-file-name "doom/bin/doom" dir)) "NO_COLOR=1"
                          (concat "EMACSCLIENT=" (expand-file-name "doom/emacsclient" dir))
                          (concat "HOME=" (make-temp-file (+test-tmp-file "sync-script/home-") t)))
                    (seq-remove (lambda (v) (string-match-p "\\`\\(DOOMDIR\\|SYNC_SH_PULLED\\)=" v))
                                process-environment)))
           (status (apply #'call-process "bash" nil t nil (expand-file-name "scripts/sync.sh" dir) args)))
      (cons status (buffer-string)))))

(defun +test-sync-script--log (dir)
  "What the fake doom and the stand-in reloads were asked, a line each."
  (let ((log (expand-file-name "calls.log" dir)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(defun +test-sync-script--calls (dir)
  "What the fake doom was asked, a line each."
  (seq-filter (lambda (line) (string-prefix-p "doom " line)) (+test-sync-script--log dir)))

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
    (with-temp-file (expand-file-name ".gitignore" dir) (insert "calls.log\n*.status\nwaits\n"))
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

;; ====== WHAT IT PULLED, LOADED ======

(defun +test-sync-script--library (home name &optional requires)
  "NAME's working copy in HOME's dev/, a commit behind its remote, its .el
requiring REQUIRES, a library."
  (let* ((remote (make-temp-file (+test-tmp-file "sync-script/remote-") t))
         (library (expand-file-name (concat "dev/" name) home)))
    (make-directory library t)
    (+test-sync-script--git remote "init" "-q" "--bare")
    (+test-sync-script--git library "init" "-q")
    (+test-sync-script--git library "remote" "add" "origin" remote)
    (with-temp-file (expand-file-name (concat name ".el") library)
      (when requires (insert (format "(require '%s)\n" requires)))
      (insert (format "(provide '%s)\n" name)))
    (+test-sync-script--git library "add" ".")
    (+test-sync-script--git library "commit" "-q" "-m" "Begun")
    (+test-sync-script--git library "commit" "-q" "--allow-empty" "-m" "More")
    (+test-sync-script--git library "push" "-qu" "origin" "main")
    (+test-sync-script--git library "reset" "-q" "--hard" "HEAD~1")))

(defun +test-sync-script--pulled (files libraries &optional status)
  "A config whose remote has a commit more for each of FILES, and a HOME
with LIBRARIES (each a name, or (NAME REQUIRED)) a commit behind theirs; doom
sync ends with STATUS:
\(DIR HOME-VARIABLE RANGE), RANGE what the config's reload is given."
  (let* ((dir (+test-sync-script--dir status))
         (other (+test-sync-script--repo dir))
         (home (make-temp-file (+test-tmp-file "sync-script/home-") t))
         (old (+test-sync-script--git dir "rev-parse" "HEAD")))
    (dolist (file files) (+test-sync-script--commit other file))
    (dolist (library libraries) (apply #'+test-sync-script--library home (ensure-list library)))
    (list dir (concat "HOME=" home)
          (concat old ".." (+test-sync-script--git other "rev-parse" "HEAD")))))

(defun +test-sync-script--status (dir name status)
  "NAME's reload in DIR (config, or a library) ends with STATUS."
  (with-temp-file (expand-file-name (concat name ".status") dir) (insert (format "%d" status))))

(defun +test-sync-script--steps (dir)
  "What was run, in order, without doom sync's DOOMDIR."
  (mapcar (lambda (line) (car (split-string line " DOOMDIR="))) (+test-sync-script--log dir)))

(defun +test-sync-script--last (run)
  "RUN's last line."
  (car (last (split-string (cdr run) "\n" t))))

(ert-deftest sync-script/what-it-pulled-loaded ()
  "The libraries that got commits, those only, their defaults noted before
doom sync, then the config's whole range; no restart needed. Again, nothing
pulled: nothing loaded."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled
                                      '("a.el" "b.el") '("agent-ui" "agent-workspace"))))
    (+test-sync-script--git (expand-file-name "dev/agent-ui" (substring home 5)) "pull" "-q")
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (+test-sync-script--steps dir)
                     (list "lib-reload.sh agent-workspace --note"
                           "doom sync"
                           "lib-reload.sh agent-workspace --noted (noted)"
                           (concat "config-reload.sh " range))))
      (should (equal (+test-sync-script--last run) "  ✔ synced and loaded: no restart needed")))
    (delete-file (expand-file-name "calls.log" dir))
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (+test-sync-script--steps dir) '("doom sync")))
      (should (string-match-p "nothing pulled to load: restart Emacs if you changed init\\.el or packages\\.el"
                              (+test-sync-script--last run))))))

(ert-deftest sync-script/a-library-alone-pulled ()
  "A library's commits, the config up to date: the library's reload alone."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled nil '("agent-panel")))
               (run (+test-sync-script--run dir (list home))))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir)
                   '("lib-reload.sh agent-panel --note" "doom sync" "lib-reload.sh agent-panel --noted (noted)")))
    (should (string-match-p "no restart needed$" (+test-sync-script--last run)))))

(ert-deftest sync-script/no-reload ()
  "--no-reload, wherever it is: nothing loaded, a restart asked for; not
passed to doom sync."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui")))
               (run (+test-sync-script--run dir (list home) "-j" "4" "--no-reload")))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir) '("doom sync -j 4")))
    (should (string-match-p "restart Emacs .*--no-reload" (+test-sync-script--last run)))))

(ert-deftest sync-script/doom-sync-failing-loads-nothing ()
  "doom sync failing: nothing loaded, its status."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui") 3))
               (run (+test-sync-script--run dir (list home))))
    (should (= (car run) 3))
    (should (equal (+test-sync-script--steps dir) '("lib-reload.sh agent-ui --note" "doom sync")))))

(ert-deftest sync-script/no-emacs-to-load-into ()
  "No Emacs: the reload skipped, said, 0."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui")))
               (run (+test-sync-script--run dir (list home "NO_SERVER=1"))))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir) '("doom sync")))
    (should (string-match-p "no Emacs to reach .*: the reload skipped" (cdr run)))
    (should (string-match-p "no restart needed" (+test-sync-script--last run)))))

(ert-deftest sync-script/a-restart-and-why ()
  "init.el or packages.el changed (in any commit pulled), a struct's slots
changed (4, no failure), -u, --rebuild, -b: the last line asks for a restart,
saying why."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled '("packages.el" "a.el") '("agent-workspace"))))
    (+test-sync-script--status dir "agent-workspace" 4)
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (member (concat "config-reload.sh " range) (+test-sync-script--steps dir)))
      (should (string-match-p
               "restart Emacs .*: packages\\.el changed; agent-workspace: a struct's slots changed, not loaded$"
               (+test-sync-script--last run)))))
  (let ((dir (+test-sync-script--dir)))
    (pcase-dolist (`(,option . ,why) '(("-u" . "packages updated (-u)")
                                       ("--rebuild" . "packages built again (--rebuild)")
                                       ("-b" . "packages built again (-b)")))
      (let ((run (+test-sync-script--run dir nil option)))
        (should (= (car run) 0))
        (should (string-suffix-p (concat ": " why) (+test-sync-script--last run)))))))

(ert-deftest sync-script/built-on-one-whose-slots-changed ()
  "A library refused as a struct's slots changed (4): those pulled that
require it aren't loaded, named, and why; the others and the config are. 0."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled
                                      '("a.el") '("agent-workspace" ("agent-workspace-telegram" "agent-workspace")
                                                  "agent-panel"))))
    (+test-sync-script--status dir "agent-workspace" 4)
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (cdr (member "doom sync" (+test-sync-script--steps dir)))
                     (list "lib-reload.sh agent-workspace --noted (noted)"
                           "lib-reload.sh agent-panel --noted (noted)"
                           (concat "config-reload.sh " range))))
      (should (string-search "agent-workspace-telegram: not loaded: it's built on agent-workspace" (cdr run)))
      (should (string-suffix-p (concat ": agent-workspace: a struct's slots changed, not loaded; "
                                       "agent-workspace-telegram: built on agent-workspace, not loaded")
                               (+test-sync-script--last run))))))

(ert-deftest sync-script/built-on-it-through-another ()
  "Through a library between them, pulled or not (then not named): the same."
  (dolist (between '(t nil))
    (ert-info ((format "the one between pulled: %s" between))
      (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled
                                      nil '("agent-ui" ("agent-workflow" "agent-ui")
                                            ("agent-workspace" "agent-workflow")))))
        (unless between
          (+test-sync-script--git (expand-file-name "dev/agent-workflow" (substring home 5)) "pull" "-q"))
        (+test-sync-script--status dir "agent-ui" 4)
        (let ((run (+test-sync-script--run dir (list home))))
          (should (= (car run) 0))
          (should (equal (cdr (member "doom sync" (+test-sync-script--steps dir)))
                         '("lib-reload.sh agent-ui --noted (noted)")))
          (should (string-suffix-p "agent-workspace: built on agent-ui, not loaded" (+test-sync-script--last run)))
          (should (eq between (and (string-search "agent-workflow: built on agent-ui" (+test-sync-script--last run))
                                   t))))))))

(ert-deftest sync-script/what-else-waits-for-a-restart ()
  "config-reload.sh naming something that waits for a restart (a file gone):
the last line doesn't say otherwise."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") nil)))
    (with-temp-file (expand-file-name "waits" dir) (insert "config/a.el: gone\n"))
    (should (string-match-p "no restart needed, but for what's said above"
                            (+test-sync-script--last (+test-sync-script--run dir (list home)))))))

(ert-deftest sync-script/a-reload-failing ()
  "A library's reload failing: named, the others run all the same, 5. The
config's: the same."
  (pcase-dolist (`(,name ,status) '(("agent-ui" 1) ("config" 2)))
    (ert-info (name)
      (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled '("a.el") '("agent-ui" "agent-workflow"))))
        (+test-sync-script--status dir name status)
        (let ((run (+test-sync-script--run dir (list home))))
          (should (= (car run) 5))
          (should (equal (seq-drop-while (lambda (step) (not (equal step "doom sync"))) (+test-sync-script--steps dir))
                         (list "doom sync" "lib-reload.sh agent-ui --noted (noted)"
                               "lib-reload.sh agent-workflow --noted (noted)" (concat "config-reload.sh " range))))
          (should (string-search (format "✖ %s: its reload failed (exit %d)" name status) (cdr run)))
          (should (string-match-p (format "restart Emacs .*: %s: its reload failed" name)
                                  (+test-sync-script--last run))))))))
