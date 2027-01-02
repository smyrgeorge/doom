;;; tests/unit/test-upgrade-script.el -*- lexical-binding: t; -*-
;; scripts/upgrade.sh: packages.el's pins moved to their packages' latest
;; commits (scripts/upgrade.el, run by Doom's doomscript), `doom sync -u',
;; the tests; they pass: packages.el committed, its new pins alone; one fails:
;; the old pins put back and `doom sync' (--keep: the new ones left,
;; uncommitted). Run on a copy of the scripts in a throwaway repository, with a
;; fake doom, doomscript and tests/run.sh that note what they're asked: no
;; package is touched. What changed loaded into your Emacs, once committed, by
;; stand-ins of packages-reload.sh, lib-reload.sh and config-reload.sh (and of
;; emacsclient: yours never reached), each noting what it's asked: no pin moved
;; too; nothing when the tests fail, --keep or not, doom sync or the commit
;; fails, said; held back or failing (5, the commit kept), named last; no Emacs:
;; skipped, 0. And scripts/upgrade.el's own part, Doom's bump stubbed.
;; First, packages.el's own pins: none missing but the agent libraries'.

(require 'cl-lib)

(defconst +test-upgrade-script--old "1111111111111111111111111111111111111111")
(defconst +test-upgrade-script--new "2222222222222222222222222222222222222222")

(defun +test-upgrade-script--packages (pin &optional other-pin)
  "A packages.el: package a pinned to PIN, b (its recipe first) to OTHER-PIN
\(default PIN), c unpinned, and a commented-out pinned one."
  (format ";;; packages.el\n
;; (package! old-one :pin \"%s\")
(package! a :pin \"%s\")
(package! b :recipe (:host github :repo \"x/b\")
  :pin \"%s\")
(package! c)\n" pin pin (or other-pin pin)))

(defun +test-upgrade-script--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(defun +test-upgrade-script--read (file)
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

(cl-defun +test-upgrade-script--repo (&key (moved '(a b)) (tests 0) (sync 0) (bump 0))
  "A throwaway config repository (packages.el committed, the scripts copied)
and its fakes; its path. MOVED: the packages whose pin the fake doomscript
moves (old → new); TESTS: tests/run.sh's exit status; SYNC: `doom sync -u''s;
BUMP: doomscript's. Each fake notes its arguments in calls.log."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "upgrade-script/repo-") t)))
         (log (expand-file-name "calls.log" dir))
         (old +test-upgrade-script--old)
         (new +test-upgrade-script--new))
    (make-directory (expand-file-name "scripts" dir) t)
    (dolist (script '("upgrade.sh" "upgrade.el" "load-changed.sh" "ui.sh"))
      (copy-file (expand-file-name (concat "scripts/" script) +test-root)
                 (expand-file-name (concat "scripts/" script) dir) t))
    (+test-upgrade-script--write (expand-file-name "packages.el" dir) (+test-upgrade-script--packages old))
    (+test-upgrade-script--write
     (expand-file-name "tests/run.sh" dir)
     (format "#!/bin/sh\necho \"run.sh $*\" >> %s\nexit %d\n" log tests) #o755)
    (+test-upgrade-script--write
     (expand-file-name "doom/bin/doom" dir)
     (format "#!/bin/sh\necho \"doom $*\" >> %s\n[ \"$*\" = 'sync -u' ] && exit %d\nexit 0\n" log sync) #o755)
    ;; doomscript upgrade.el PACKAGES REPORT: the new packages.el and its report.
    (+test-upgrade-script--write
     (expand-file-name "new-packages.el" dir)
     (+test-upgrade-script--packages (if (memq 'a moved) new old) (if (memq 'b moved) new old)))
    (+test-upgrade-script--write
     (expand-file-name "report" dir)
     (mapconcat (lambda (name) (format "%s %s %s -\n" name old new)) moved ""))
    (+test-upgrade-script--write
     (expand-file-name "doom/bin/doomscript" dir)
     (format "#!/bin/sh\necho \"doomscript $(basename \"$1\")\" >> %s\n[ %d -eq 0 ] || { echo 'no network' >&2; exit %d; }\ncp %s \"$2\"\ncp %s \"$3\"\n"
             log bump bump (expand-file-name "new-packages.el" dir) (expand-file-name "report" dir))
     #o755)
    ;; The load's: what packages-reload.sh writes in --out, or says changed, is
    ;; in packages/; what each ends with in NAME.status.
    (+test-upgrade-script--write
     (expand-file-name "scripts/packages-reload.sh" dir)
     (format "#!/bin/sh
cd %s
echo \"packages-reload.sh $1 at $(git log -1 --format=%%s)\" >> %s
case $1 in
  --note) mkdir -p \"$2\"; exit 0 ;;
  --changed) cat packages/changed 2>/dev/null; exit 0 ;;
esac
mkdir -p \"$4\"
cp packages/* \"$4\" 2>/dev/null
[ ! -f packages.status ] || exit \"$(cat packages.status)\"
" dir log))
    (dolist (script '("lib-reload.sh" "config-reload.sh"))
      (+test-upgrade-script--write
       (expand-file-name (concat "scripts/" script) dir)
       (format "#!/bin/sh\necho \"%s $*\" >> %s\n[ ! -f %s%s.status ] || exit \"$(cat %s%s.status)\"\n"
               script log dir script dir script)))
    (+test-upgrade-script--write (expand-file-name "doom/emacsclient" dir)
                                 "#!/bin/sh\n[ -z \"$NO_SERVER\" ] && echo t\n" #o755)
    (+test-upgrade-script--write (expand-file-name ".gitignore" dir)
                                 "calls.log\ndoom/\nhome/\nnew-packages.el\nreport\npackages/\n*.status\n")
    (let ((default-directory dir))
      (+test-bd--call "git" "init" "-q" "-b" "main")
      (+test-git-user)
      (+test-bd--call "git" "add" ".")
      (+test-bd--call "git" "commit" "-q" "-m" "Start"))
    dir))

(defvar +test-upgrade-script--env nil
  "Variables a test sets for the script (\"NAME=VALUE\"), before the rest.")

(defun +test-upgrade-script--run (dir &rest args)
  "Run DIR's scripts/upgrade.sh with ARGS: (STATUS . OUTPUT)."
  (with-temp-buffer
    (let* ((default-directory dir)
           (process-environment
            (append +test-upgrade-script--env
                    (list (concat "DOOM_BIN=" dir "doom/bin/doom")
                          (concat "TMPDIR=" (+test-tmp-file "upgrade-script/tmp/"))
                          ;; Never your Emacs, nor its packages' notes.
                          (concat "EMACSCLIENT=" dir "doom/emacsclient")
                          (concat "PACKAGES_NOTES=" dir "home/notes")
                          (concat "HOME=" dir "home")
                          "TESTS" "DOOMSCRIPT_BIN" "DOOMDIR" "STRAIGHT_DIR" "NO_COLOR=1")
                    process-environment))
           (status (apply #'call-process "bash" nil t nil
                          (expand-file-name "scripts/upgrade.sh" dir) args)))
      (cons status (buffer-string)))))

(defun +test-upgrade-script--calls (dir)
  "What the fakes were asked, but the load's (`+test-upgrade-script--all-calls')."
  (seq-remove (lambda (line) (string-match-p "\\`[a-z]+-reload\\.sh " line))
              (+test-upgrade-script--all-calls dir)))

(defun +test-upgrade-script--loads (dir)
  "What was loaded into the stand-in Emacs, in order."
  (seq-filter (lambda (line)
                (string-match-p "\\`\\(packages-reload\\.sh --noted\\|lib-reload\\|config-reload\\)" line))
              (+test-upgrade-script--all-calls dir)))

(defun +test-upgrade-script--last (run)
  "RUN's last line."
  (car (last (split-string (cdr run) "\n" t))))

(defun +test-upgrade-script--all-calls (dir)
  (let ((log (expand-file-name "calls.log" dir)))
    (and (file-exists-p log)
         (split-string (+test-upgrade-script--read log) "\n" t))))

(defun +test-upgrade-script--git (dir &rest args)
  (let ((default-directory dir))
    (string-trim (with-output-to-string
                   (with-current-buffer standard-output
                     (apply #'call-process "git" nil t nil args))))))

(defun +test-upgrade-script--pins (dir)
  "DIR's packages.el pins: (A-PIN B-PIN)."
  (let ((text (+test-upgrade-script--read (expand-file-name "packages.el" dir))))
    (list (and (string-match "(package! a :pin \"\\([0-9a-f]+\\)\"" text) (match-string 1 text))
          (and (string-match ":repo \"x/b\")\n  :pin \"\\([0-9a-f]+\\)\"" text) (match-string 1 text)))))

;; ====== PACKAGES.EL ======

(defun +test-upgrade-script--declared (form)
  "The `package!' forms in FORM, in its branches (`if', `when') too."
  (cond ((not (proper-list-p form)) nil)
        ((eq (car form) 'package!) (list form))
        (t (mapcan #'+test-upgrade-script--declared (copy-sequence form)))))

(ert-deftest upgrade-script/every-package-pinned-but-the-agent-libraries ()
  "packages.el's own packages each have a commit: an unpinned one stays, in
GitHub's cache, at the commit it was first cloned at (doom-x75i)."
  (let (unpinned (pinned 0))
    (with-temp-buffer
      (insert-file-contents (expand-file-name "packages.el" +test-root))
      (condition-case nil
          (while t
            (dolist (form (+test-upgrade-script--declared (read (current-buffer))))
              (if (string-match-p "\\`[0-9a-f]\\{40\\}\\'" (or (plist-get (cddr form) :pin) ""))
                  (cl-incf pinned)
                (cl-pushnew (cadr form) unpinned))))
        (end-of-file)))
    (should (> pinned 0))
    (should (equal (sort unpinned #'string<)
                   '(agent-panel agent-ui agent-workflow agent-workspace agent-workspace-remote
                     agent-workspace-telegram)))))

;; ====== SCRIPTS/UPGRADE.SH ======

(ert-deftest upgrade-script/tests-pass-commits-the-new-pins ()
  "Pins moved, synced, the tests passing: packages.el committed, alone (a
change elsewhere left as it was), its message naming the packages."
  (let ((dir (+test-upgrade-script--repo)))
    (+test-upgrade-script--write (expand-file-name "other.txt" dir) "not to commit\n")
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 0))
      (should (string-search "✔ a 1111111 → 2222222" output))
      (should (string-search "✔ b 1111111 → 2222222" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "run.sh all")))
      (should (equal (+test-upgrade-script--pins dir)
                     (list +test-upgrade-script--new +test-upgrade-script--new)))
      (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s")
                     "Packages: a and b at their latest commits, the tests passing"))
      (should (string-search "- a: 1111111 → 2222222"
                             (+test-upgrade-script--git dir "log" "-1" "--format=%b")))
      (should (equal (+test-upgrade-script--git dir "show" "--name-only" "--format=" "HEAD")
                     "packages.el"))
      (should (equal (+test-upgrade-script--git dir "status" "--porcelain") "?? other.txt"))
      (should (string-search "no restart needed" output)))))

(ert-deftest upgrade-script/tests-fail-puts-the-old-pins-back ()
  "A test failing: the old pins in packages.el again, `doom sync' checking
them out, nothing committed."
  (let ((dir (+test-upgrade-script--repo :tests 1)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 1))
      (should (string-search "the tests fail with the new pins: putting them back" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "run.sh all" "doom sync")))
      (should (equal (+test-upgrade-script--pins dir)
                     (list +test-upgrade-script--old +test-upgrade-script--old)))
      (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s") "Start"))
      (should (equal (+test-upgrade-script--git dir "status" "--porcelain") "")))))

(ert-deftest upgrade-script/keep-leaves-the-new-pins ()
  "--keep, a test failing: the new pins left in packages.el, uncommitted, no
sync back."
  (let ((dir (+test-upgrade-script--repo :tests 1)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir "--keep")))
      (should (= status 1))
      (should (string-search "kept in packages.el (uncommitted)" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "run.sh all")))
      (should (equal (+test-upgrade-script--pins dir)
                     (list +test-upgrade-script--new +test-upgrade-script--new)))
      (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s") "Start"))
      (should (equal (+test-upgrade-script--git dir "status" "--porcelain") "M packages.el")))))

(ert-deftest upgrade-script/one-pin-moved-named-alone ()
  "Only b's pin moved: the commit names b, a's pin as it was."
  (let ((dir (+test-upgrade-script--repo :moved '(b))))
    (pcase-let ((`(,status . ,_output) (+test-upgrade-script--run dir)))
      (should (= status 0))
      (should (equal (+test-upgrade-script--pins dir)
                     (list +test-upgrade-script--old +test-upgrade-script--new)))
      (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s")
                     "Packages: b at their latest commits, the tests passing")))))

(ert-deftest upgrade-script/nothing-moved-syncs-tests-commits-nothing ()
  "Each pin already the latest: `doom sync -u' and the tests still run (the
other packages updated), nothing to commit."
  (let ((dir (+test-upgrade-script--repo :moved nil)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 0))
      (should (string-search "each pin already its package's latest commit" output))
      (should (string-search "nothing to commit" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "run.sh all")))
      (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s") "Start")))))

(ert-deftest upgrade-script/nothing-moved-tests-fail ()
  "Nothing moved, a test failing: nothing to put back, said so, exit 1."
  (let ((dir (+test-upgrade-script--repo :moved nil :tests 1)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 1))
      (should (string-search "the tests fail with the pins as they were" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "run.sh all"))))))

(ert-deftest upgrade-script/sync-failing-puts-the-old-pins-back ()
  "`doom sync -u' failing: no tests, the old pins back and synced."
  (let ((dir (+test-upgrade-script--repo :sync 1)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 1))
      (should (string-search "doom sync -u failed" output))
      (should (equal (+test-upgrade-script--calls dir)
                     '("doomscript upgrade.el" "doom sync -u" "doom sync")))
      (should (equal (+test-upgrade-script--pins dir)
                     (list +test-upgrade-script--old +test-upgrade-script--old)))
      (should (equal (+test-upgrade-script--git dir "status" "--porcelain") "")))))

(ert-deftest upgrade-script/bump-failing-stops-first ()
  "The pins not moved (no network): its error shown, nothing else run,
packages.el as it was."
  (let ((dir (+test-upgrade-script--repo :bump 1)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 1))
      (should (string-search "the pins couldn't be moved" output))
      (should (string-search "no network" output))
      (should (equal (+test-upgrade-script--calls dir) '("doomscript upgrade.el")))
      (should (equal (+test-upgrade-script--git dir "status" "--porcelain") "")))))

(ert-deftest upgrade-script/refuses-uncommitted-packages ()
  "packages.el changed, uncommitted: refused (exit 2), nothing run."
  (let ((dir (+test-upgrade-script--repo)))
    (+test-upgrade-script--write (expand-file-name "packages.el" dir)
                                 (+test-upgrade-script--packages "3333333333333333333333333333333333333333"))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir)))
      (should (= status 2))
      (should (string-search "packages.el has uncommitted changes" output))
      (should-not (+test-upgrade-script--calls dir)))))

(ert-deftest upgrade-script/tests-kind-and-bad-options ()
  "TESTS names tests/run.sh's kind; an unknown option is refused (exit 2)."
  (let ((dir (+test-upgrade-script--repo :moved nil)))
    (let ((+test-upgrade-script--env '("TESTS=unit")))
      (should (= 0 (car (+test-upgrade-script--run dir)))))
    (should (member "run.sh unit" (+test-upgrade-script--calls dir)))
    (pcase-let ((`(,status . ,output) (+test-upgrade-script--run dir "--force")))
      (should (= status 2))
      (should (string-search "no option --force" output)))))

(ert-deftest upgrade-script/counts-the-commits-between ()
  "A moved pin's line in the commit counts the commits between, read in the
package's repository."
  (let* ((pkg (file-name-as-directory (make-temp-file (+test-tmp-file "upgrade-script/pkg-") t)))
         (default-directory pkg))
    (+test-bd--call "git" "init" "-q")
    (+test-git-user)
    (dolist (n '("1" "2" "3"))
      (+test-bd--call "git" "commit" "-q" "--allow-empty" "-m" n))
    (let* ((old (+test-upgrade-script--git pkg "rev-parse" "HEAD~2"))
           (new (+test-upgrade-script--git pkg "rev-parse" "HEAD"))
           (dir (+test-upgrade-script--repo :moved '(a))))
      ;; The fake doomscript's packages.el and report with these commits.
      (+test-upgrade-script--write (expand-file-name "new-packages.el" dir)
                                   (replace-regexp-in-string
                                    (regexp-quote +test-upgrade-script--old) new
                                    (+test-upgrade-script--read (expand-file-name "new-packages.el" dir))))
      (+test-upgrade-script--write (expand-file-name "packages.el" dir)
                                   (replace-regexp-in-string
                                    (regexp-quote +test-upgrade-script--old) old
                                    (+test-upgrade-script--read (expand-file-name "packages.el" dir))))
      (+test-bd--call "git" "-C" dir "commit" "-q" "-am" "Old pins")
      (+test-upgrade-script--write (expand-file-name "report" dir) (format "a %s %s %s\n" old new pkg))
      (pcase-let ((`(,status . ,_output) (+test-upgrade-script--run dir)))
        (should (= status 0))
        (should (string-search (format "- a: %s → %s (2 commits)" (substring old 0 7) (substring new 0 7))
                               (+test-upgrade-script--git dir "log" "-1" "--format=%b")))))))

;; ====== WHAT CHANGED, LOADED ======

(defconst +test-upgrade-script--committed "Packages: a and b at their latest commits, the tests passing")

(defun +test-upgrade-script--packages-say (dir &rest files)
  "What the stand-in packages-reload.sh writes: FILES, (NAME . TEXT) each."
  (pcase-dolist (`(,name . ,text) files)
    (+test-upgrade-script--write (expand-file-name (concat "packages/" name) dir) text)))

(ert-deftest upgrade-script/loads-what-changed-once-committed ()
  "Noted before `doom sync -u'; once the tests pass and the pins are committed,
the packages, the libraries built on them, the config's files for them. No
restart; the notes gone."
  (let ((dir (+test-upgrade-script--repo)))
    (make-directory (expand-file-name "home/dev/agent-ui" dir) t)
    (make-directory (expand-file-name "home/dev/agent-panel" dir) t)
    (+test-upgrade-script--packages-say dir '("libraries" . "agent-ui\n") '("config" . "config/a.el\n"))
    (let ((run (+test-upgrade-script--run dir)))
      (should (= (car run) 0))
      (should (equal (+test-upgrade-script--all-calls dir)
                     (list "doomscript upgrade.el" "packages-reload.sh --note at Start" "doom sync -u" "run.sh all"
                           (concat "packages-reload.sh --noted at " +test-upgrade-script--committed)
                           "lib-reload.sh agent-ui" "config-reload.sh config/a.el")))
      (should (equal (+test-upgrade-script--last run)
                     "  ✔ Doom's packages up to date, in your Emacs too: no restart needed")))
    (should-not (file-exists-p (expand-file-name "home/notes" dir)))))

(ert-deftest upgrade-script/loads-with-no-pin-moved ()
  "The unpinned packages updated: loaded too, nothing committed."
  (let* ((dir (+test-upgrade-script--repo :moved nil))
         (run (+test-upgrade-script--run dir)))
    (should (= (car run) 0))
    (should (equal (+test-upgrade-script--loads dir) '("packages-reload.sh --noted at Start")))
    (should (string-search "no restart needed" (+test-upgrade-script--last run)))))

(ert-deftest upgrade-script/ended-before-the-load ()
  "A test failing, --keep or not, or `doom sync -u', or the commit: 1, nothing
loaded, what Emacs doesn't run named, its notes kept for scripts/sync.sh."
  (pcase-dolist (`(,what ,repo . ,args) '(("tests" (:tests 1)) ("keep" (:tests 1) "--keep")
                                          ("sync" (:sync 1)) ("commit" nil)))
    (ert-info (what)
      (let ((dir (apply #'+test-upgrade-script--repo repo)))
        (when (equal what "commit")
          (+test-upgrade-script--write (expand-file-name ".git/hooks/pre-commit" dir) "#!/bin/sh\nexit 1\n" #o755))
        (+test-upgrade-script--packages-say dir '("changed" . "a\nc\n"))
        (let ((run (apply #'+test-upgrade-script--run dir args)))
          (should (= (car run) 1))
          (should-not (+test-upgrade-script--loads dir))
          (should (string-search "not loaded, your Emacs still runs the old version: a, c (" (cdr run)))
          (should (file-directory-p (expand-file-name "home/notes" dir))))))))

(ert-deftest upgrade-script/put-back-nothing-changed ()
  "The pins put back and no other package updated: nothing said of the load."
  (let ((dir (+test-upgrade-script--repo :tests 1)))
    (should-not (string-search "not loaded" (cdr (+test-upgrade-script--run dir))))))

(ert-deftest upgrade-script/held-back-asks-for-a-restart ()
  "A package held back: named last, with why; 0."
  (let ((dir (+test-upgrade-script--repo)))
    (+test-upgrade-script--packages-say dir '("reasons" . "a: slots changed (x: added y)\nb: built on a\n"))
    (let ((run (+test-upgrade-script--run dir)))
      (should (= (car run) 0))
      (should (string-suffix-p "restart Emacs (scripts/restart.sh): a: slots changed (x: added y); b: built on a"
                               (+test-upgrade-script--last run))))))

(ert-deftest upgrade-script/a-reload-failing-keeps-the-commit ()
  "A package's reload failing (5), the packages' stopped (1), or the config's
files': 5, named last, the commit kept."
  (pcase-dolist (`(,status ,code ,why) '(("packages.status" "5" "a: its reload failed")
                                         ("packages.status" "1" "the packages that changed: not loaded")
                                         ("config-reload.sh.status" "1" "the config's files for these packages: its reload failed")))
    (ert-info (why)
      (let ((dir (+test-upgrade-script--repo)))
        (+test-upgrade-script--write (expand-file-name status dir) code)
        (+test-upgrade-script--packages-say dir '("config" . "config/a.el\n"))
        (when (equal code "5") (+test-upgrade-script--packages-say dir '("reasons" . "a: its reload failed\n")))
        (let ((run (+test-upgrade-script--run dir)))
          (should (= (car run) 5))
          (should (string-search (concat "restart Emacs (scripts/restart.sh): " why) (+test-upgrade-script--last run)))
          (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s") +test-upgrade-script--committed)))))))

(ert-deftest upgrade-script/no-emacs-to-load-into ()
  "No Emacs: committed, the load skipped, said, 0."
  (let* ((dir (+test-upgrade-script--repo))
         (+test-upgrade-script--env '("NO_SERVER=1"))
         (run (+test-upgrade-script--run dir)))
    (should (= (car run) 0))
    (should-not (+test-upgrade-script--loads dir))
    (should (string-search "no Emacs to reach" (cdr run)))
    (should (string-search "no restart needed, the next Emacs started has them all" (+test-upgrade-script--last run)))
    (should (equal (+test-upgrade-script--git dir "log" "-1" "--format=%s") +test-upgrade-script--committed))))

;; ====== SCRIPTS/UPGRADE.EL ======

(load (expand-file-name "scripts/upgrade.el" +test-root) nil t)

(defun +test-upgrade-script--bump (file new-pins)
  "Run `+upgrade-bump' on FILE with Doom's bump stubbed: it sets each pin
NEW-PINS names ((PACKAGE . PIN)...); the report's lines."
  (let ((report (make-temp-file (+test-tmp-file "upgrade-script/report-"))))
    (cl-letf (((symbol-function 'doom/bump-packages-in-buffer)
               (lambda (&optional _)
                 (pcase-dolist (`(,package . ,pin) new-pins)
                   (goto-char (point-min))
                   (re-search-forward (format "^(package! %s\\b" package))
                   (re-search-forward ":pin \"\\([^\"]*\\)\"")
                   (replace-match pin t t nil 1))))
              ((symbol-function '+upgrade-repo) (lambda (package) (format "/repos/%s" package))))
      (+upgrade-bump file report))
    (split-string (+test-upgrade-script--read report) "\n" t)))

(ert-deftest upgrade-script/el-reads-the-pins ()
  "`+upgrade-pins': the pinned `package!' forms, a recipe before the pin too;
not an unpinned one, nor a commented-out one."
  (let ((file (make-temp-file (+test-tmp-file "upgrade-script/packages-") nil ".el"
                              (+test-upgrade-script--packages +test-upgrade-script--old
                                                              +test-upgrade-script--new))))
    (should (equal (+upgrade-pins file)
                   `((a . ,+test-upgrade-script--old) (b . ,+test-upgrade-script--new))))))

(ert-deftest upgrade-script/el-reports-the-moved-pins ()
  "`+upgrade-bump': a line per pin moved (PACKAGE OLD NEW REPO), none for one
left; the file rewritten."
  (let ((file (make-temp-file (+test-tmp-file "upgrade-script/packages-") nil ".el"
                              (+test-upgrade-script--packages +test-upgrade-script--old))))
    (should (equal (+test-upgrade-script--bump file `((b . ,+test-upgrade-script--new)))
                   (list (format "b %s %s /repos/b" +test-upgrade-script--old +test-upgrade-script--new))))
    (should (equal (+upgrade-pins file)
                   `((a . ,+test-upgrade-script--old) (b . ,+test-upgrade-script--new))))))

(ert-deftest upgrade-script/el-refuses-a-pin-not-a-commit ()
  "`git ls-remote' failing, its error taken for a pin: an error, the file as
it was."
  (let* ((text (+test-upgrade-script--packages +test-upgrade-script--old))
         (file (make-temp-file (+test-tmp-file "upgrade-script/packages-") nil ".el" text)))
    (should-error (+test-upgrade-script--bump file '((a . "fatal:"))))
    (should (equal (+test-upgrade-script--read file) text))))
