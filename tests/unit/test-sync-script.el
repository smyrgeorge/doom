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
;; doom sync -u always, -u passed once, -U obeyed; without -u, said, when a
;; host the packages come from can't be reached, not on another failure. The
;; packages (a stand-in of packages-reload.sh): noted before, loaded after,
;; before the libraries and the config; the libraries built on one loaded, or
;; held back with it; the config's files that configure one loaded, but those
;; pulled; Doom itself moved since your Emacs started.

(require 'cl-lib)

(defun +test-sync-script--dir (&optional status)
  "A throwaway config folder (the scripts copied) and its fake doom, which
exits STATUS (default 0) and notes its arguments and DOOMDIR in calls.log:
its path."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "sync-script/config-") t)))
         (log (expand-file-name "calls.log" dir))
         (doom (expand-file-name "doom/bin/doom" dir)))
    (make-directory (expand-file-name "scripts" dir) t)
    (dolist (script '("sync.sh" "load-changed.sh" "ui.sh"))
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
    ;; What it writes in --out: the files of DIR's packages/.
    (with-temp-file (expand-file-name "scripts/packages-reload.sh" dir)
      (insert (format "#!/bin/sh
echo \"packages-reload.sh $1${6:+ pulled: $6}\" >> %s
case $1 in
  --changed) cat %spackages/changed 2>/dev/null; exit 0 ;;
  --noted) mkdir -p \"$4\"; cp %spackages/* \"$4\" 2>/dev/null ;;
  --note) mkdir -p \"$2\"; exit 0 ;;
esac
[ ! -f %spackages.status ] || exit \"$(cat %spackages.status)\"
" log dir dir dir dir)))
    (let ((client (expand-file-name "doom/emacsclient" dir)))
      (with-temp-file client (insert "#!/bin/sh\n[ -z \"$NO_SERVER\" ] && echo \"$STARTED\"\n"))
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
      (should (string-match-p "no restart needed" output)))
    (should (equal (+test-sync-script--calls dir)
                   (list (concat "doom sync -u DOOMDIR=" (directory-file-name (file-truename dir))))))))

(ert-deftest sync-script/its-arguments-passed-on ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir nil "-u")
    (+test-sync-script--run dir nil "--rebuild" "-j" "4")
    (should (equal (mapcar (lambda (line) (car (split-string line " DOOMDIR=")))
                           (+test-sync-script--calls dir))
                   '("doom sync -u" "doom sync -u --rebuild -j 4")))))

(ert-deftest sync-script/doomdir-kept-when-set ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir '("DOOMDIR=/elsewhere/doom"))
    (should (equal (+test-sync-script--calls dir) '("doom sync -u DOOMDIR=/elsewhere/doom")))))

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
      (should (string-match-p "scripts/sync.sh --rebuild" output)))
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
    (with-temp-file (expand-file-name ".gitignore" dir) (insert "calls.log\n*.status\nwaits\npackages/\n"))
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
                   (list (concat "doom sync -u DOOMDIR=" (directory-file-name (file-truename dir))))))))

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
  "What was run, in order, without doom sync's DOOMDIR, but the packages'
\(`+test-sync-script--all-steps')."
  (seq-remove (lambda (line) (string-prefix-p "packages-reload.sh" line)) (+test-sync-script--all-steps dir)))

(defun +test-sync-script--all-steps (dir)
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
                           "doom sync -u"
                           "lib-reload.sh agent-workspace --noted (noted)"
                           (concat "config-reload.sh " range))))
      (should (equal (+test-sync-script--last run) "  ✔ synced and loaded: no restart needed, unless you changed init.el")))
    (delete-file (expand-file-name "calls.log" dir))
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (+test-sync-script--steps dir) '("doom sync -u")))
      (should (string-match-p "no restart needed, unless you changed init\\.el"
                              (+test-sync-script--last run))))))

(ert-deftest sync-script/a-library-alone-pulled ()
  "A library's commits, the config up to date: the library's reload alone."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled nil '("agent-panel")))
               (run (+test-sync-script--run dir (list home))))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir)
                   '("lib-reload.sh agent-panel --note" "doom sync -u" "lib-reload.sh agent-panel --noted (noted)")))
    (should (string-match-p "no restart needed, unless" (+test-sync-script--last run)))))

(ert-deftest sync-script/no-reload ()
  "--no-reload, wherever it is: nothing loaded, a restart asked for; not
passed to doom sync."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui")))
               (run (+test-sync-script--run dir (list home) "-j" "4" "--no-reload")))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir) '("doom sync -u -j 4")))
    (should (string-match-p "restart Emacs: .*--no-reload" (+test-sync-script--last run)))))

(ert-deftest sync-script/doom-sync-failing-loads-nothing ()
  "doom sync failing: nothing loaded, its status."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui") 3))
               (run (+test-sync-script--run dir (list home))))
    (should (= (car run) 3))
    (should (equal (+test-sync-script--steps dir) '("lib-reload.sh agent-ui --note" "doom sync -u")))))

(ert-deftest sync-script/no-emacs-to-load-into ()
  "No Emacs: the reload skipped, said, 0."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled '("a.el") '("agent-ui")))
               (run (+test-sync-script--run dir (list home "NO_SERVER=1"))))
    (should (= (car run) 0))
    (should (equal (+test-sync-script--steps dir) '("doom sync -u")))
    (should (string-match-p "no Emacs to reach .*: the reload skipped" (cdr run)))
    (should (string-match-p "no restart needed" (+test-sync-script--last run)))))

(ert-deftest sync-script/a-restart-and-why ()
  "init.el changed (in any commit pulled), a struct's slots changed (4, no
failure), --rebuild, -b: the last line asks for a restart, saying why. Not
packages.el, nor -u."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled '("packages.el" "init.el" "a.el") '("agent-workspace"))))
    (+test-sync-script--status dir "agent-workspace" 4)
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (member (concat "config-reload.sh " range) (+test-sync-script--steps dir)))
      (should (string-match-p
               "restart Emacs: init\\.el changed; agent-workspace: a struct's slots changed, not loaded$"
               (+test-sync-script--last run)))))
  (let ((dir (+test-sync-script--dir)))
    (pcase-dolist (`(,option . ,why) '(("--rebuild" . "packages built again (--rebuild)")
                                       ("-b" . "packages built again (-b)")))
      (let ((run (+test-sync-script--run dir nil option)))
        (should (= (car run) 0))
        (should (string-suffix-p (concat ": " why) (+test-sync-script--last run)))))
    (should (string-search "no restart needed" (+test-sync-script--last (+test-sync-script--run dir nil "-u"))))))

(ert-deftest sync-script/built-on-one-whose-slots-changed ()
  "A library refused as a struct's slots changed (4): those pulled that
require it aren't loaded, named, and why; the others and the config are. 0."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled
                                      '("a.el") '("agent-workspace" ("agent-workspace-telegram" "agent-workspace")
                                                  "agent-panel"))))
    (+test-sync-script--status dir "agent-workspace" 4)
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (cdr (member "doom sync -u" (+test-sync-script--steps dir)))
                     (list "lib-reload.sh agent-workspace --noted (noted)"
                           "lib-reload.sh agent-panel --noted (noted)"
                           (concat "config-reload.sh " range))))
      (should (string-search "agent-workspace-telegram: not loaded: it's built on agent-workspace, held back" (cdr run)))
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
          (should (equal (cdr (member "doom sync -u" (+test-sync-script--steps dir)))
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
          (should (equal (seq-drop-while (lambda (step) (not (equal step "doom sync -u"))) (+test-sync-script--steps dir))
                         (list "doom sync -u" "lib-reload.sh agent-ui --noted (noted)"
                               "lib-reload.sh agent-workflow --noted (noted)" (concat "config-reload.sh " range))))
          (should (string-search (format "✖ %s: its reload failed (exit %d)" name status) (cdr run)))
          (should (string-match-p (format "restart Emacs: %s: its reload failed" name)
                                  (+test-sync-script--last run))))))))

;; ====== THE PACKAGES ======

(defun +test-sync-script--packages (dir &rest files)
  "What the stand-in packages-reload.sh writes: FILES, (NAME . TEXT) each."
  (make-directory (expand-file-name "packages" dir) t)
  (pcase-dolist (`(,name . ,text) files)
    (with-temp-file (expand-file-name (concat "packages/" name) dir) (insert text))))

(ert-deftest sync-script/u-once-and-not-with-U ()
  "-u given: once, with others too; -U: none."
  (let ((dir (+test-sync-script--dir)))
    (dolist (args '(nil ("-u") ("-bu") ("-U")))
      (apply #'+test-sync-script--run dir nil args))
    (should (equal (+test-sync-script--steps dir)
                   '("doom sync -u" "doom sync -u" "doom sync -bu" "doom sync -U")))))

(ert-deftest sync-script/no-network ()
  "doom sync -u failing as a host can't be reached: without it, its
arguments kept, said, last too. Failing with every host there: its status,
once."
  (pcase-dolist (`(,url . ,offline) '(("https://packages.invalid/x/y" . t) (nil)))
    (let* ((dir (+test-sync-script--dir))
           (doom (expand-file-name "doom/bin/doom" dir))
           (repo (expand-file-name "doom/.local/straight/repos/x" dir)))
      (make-directory repo t)
      (+test-sync-script--git repo "init" "-q")
      (when url (+test-sync-script--git repo "remote" "add" "origin" url))
      (with-temp-file doom
        (insert (format "#!/bin/sh\necho \"doom $*\" >> %scalls.log\ncase \" $* \" in *' -u '*) exit 7 ;; esac\n" dir)))
      (let ((run (+test-sync-script--run dir '("https_proxy=" "HTTPS_PROXY=" "ALL_PROXY=" "all_proxy=") "-j" "4")))
        (should (= (car run) (if offline 0 7)))
        (should (equal (+test-sync-script--steps dir)
                       (if offline '("doom sync -u -j 4" "doom sync -j 4") '("doom sync -u -j 4"))))
        (when offline
          (should (string-search "the packages weren't updated, no network (packages.invalid)"
                                 (+test-sync-script--last run))))))))

(ert-deftest sync-script/the-packages-in-their-order ()
  "Noted before doom sync, loaded after, told the libraries pulled; then the
libraries, one built on a package too, then the config's commits, then its
files that configure a package, but those pulled."
  (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled '("a.el") '("agent-ui" "agent-panel"))))
    (+test-sync-script--git (expand-file-name "dev/agent-panel" (substring home 5)) "pull" "-q")
    (+test-sync-script--packages dir '("libraries" . "agent-panel\n")
                                 `("config" . ,(format "%sa.el\n%sb.el\n" dir dir)))
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should (equal (+test-sync-script--all-steps dir)
                     (list "lib-reload.sh agent-ui --note" "packages-reload.sh --note" "doom sync -u"
                           "packages-reload.sh --noted pulled: agent-ui"
                           "lib-reload.sh agent-ui --noted (noted)" "lib-reload.sh agent-panel"
                           (concat "config-reload.sh " range)
                           (format "config-reload.sh %sb.el" dir))))
      (should (string-search "no restart needed" (+test-sync-script--last run))))))

(ert-deftest sync-script/a-package-held-back ()
  "Its reason last, with the restart; a library built on it not loaded,
pulled or not; 0."
  (pcase-let* ((`(,dir ,home ,_) (+test-sync-script--pulled nil '("agent-ui"))))
    (+test-sync-script--packages dir '("held" . "agent-ui\tbuilt on acp\n")
                                 '("reasons" . "acp: slots changed (x: added y)\nagent-ui: built on acp\n"))
    (let ((run (+test-sync-script--run dir (list home))))
      (should (= (car run) 0))
      (should-not (member "lib-reload.sh agent-ui --noted (noted)" (+test-sync-script--steps dir)))
      (should (string-suffix-p "restart Emacs: acp: slots changed (x: added y); agent-ui: built on acp"
                               (+test-sync-script--last run))))))

(ert-deftest sync-script/a-package-failing ()
  "5, its reason last; the library and the config loaded all the same. Its
notes gone once your Emacs knows (5), kept when it was never asked (3)."
  (dolist (status '(5 3))
    (pcase-let* ((`(,dir ,home ,range) (+test-sync-script--pulled '("a.el") '("agent-ui"))))
      (+test-sync-script--status dir "packages" status)
      (+test-sync-script--packages dir '("reasons" . "acp: its reload failed\n"))
      (let ((run (+test-sync-script--run dir (list home))))
        (should (= (car run) 5))
        (should (string-search "acp: its reload failed" (+test-sync-script--last run)))
        (should (equal (last (+test-sync-script--steps dir) 2)
                       (list "lib-reload.sh agent-ui --noted (noted)" (concat "config-reload.sh " range))))
        (should (eq (= status 3)
                    (file-directory-p (expand-file-name ".cache/agent-libraries/packages" (substring home 5)))))))))

(ert-deftest sync-script/the-packages-reload-stopped ()
  "It ended with 1, nothing loaded, no reason written: 5, a restart asked
for, not \"synced and loaded\"; its notes kept for the next run."
  (let* ((dir (+test-sync-script--dir))
         (home (make-temp-file (+test-tmp-file "sync-script/home-") t)))
    (+test-sync-script--status dir "packages" 1)
    (let ((run (+test-sync-script--run dir (list (concat "HOME=" home)))))
      (should (= (car run) 5))
      (should (string-suffix-p "restart Emacs: the packages that changed: not loaded, see above"
                               (+test-sync-script--last run))))
    (should (file-directory-p (expand-file-name ".cache/agent-libraries/packages" home)))))

(ert-deftest sync-script/packages-not-loaded-with-no-reload ()
  "--no-reload: a package that changed asks for a restart, its notes kept;
none changed: no restart."
  (dolist (changed '("magit\n" ""))
    (let ((dir (+test-sync-script--dir)))
      (+test-sync-script--packages dir (cons "changed" changed))
      (let ((run (+test-sync-script--run dir nil "--no-reload")))
        (should (= (car run) 0))
        (should (string-search "nothing loaded into your Emacs (--no-reload)" (cdr run)))
        (should (equal (+test-sync-script--all-steps dir)
                       '("packages-reload.sh --note" "doom sync -u" "packages-reload.sh --changed")))
        (should (eq (string-empty-p changed)
                    (not (string-search "restart Emacs: " (+test-sync-script--last run)))))))))

(ert-deftest sync-script/doom-itself-changed ()
  "Doom's HEAD moved since your Emacs started: a restart. Before: none."
  (pcase-dolist (`(,started . ,restart) '(("STARTED=1000" . t) ("STARTED=99999999999")))
    (let ((dir (+test-sync-script--dir)))
      (+test-sync-script--git (expand-file-name "doom" dir) "init" "-q")
      (+test-sync-script--git (expand-file-name "doom" dir) "commit" "-q" "--allow-empty" "-m" "Doom")
      (should (eq restart (and (string-search ": Doom itself changed"
                                              (+test-sync-script--last (+test-sync-script--run dir (list started))))
                               t))))))
