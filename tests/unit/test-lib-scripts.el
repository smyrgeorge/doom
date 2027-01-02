;;; tests/unit/test-lib-scripts.el -*- lexical-binding: t; -*-
;; run.sh: split 4
;; scripts/lib-check.sh, scripts/lib-push.sh and scripts/lib-reload.sh: the
;; agent libraries' checks before a push, the commit they passed on pushed,
;; and one brought into your running Emacs (skills/agent-libraries/). On a
;; stand-in library in a folder of the test's (AGENT_LIBS): its Makefile
;; noting what it's asked, a dependency cloned from a remote of the test's,
;; its GitHub and agent-ui's remotes of the test's too, what lib-check
;; passed on recorded there, a stand-in emacsclient answering for your
;; Emacs (noting what it's sent), a straight build folder of the test's.
;; Nothing of yours touched: no make of a real library, no push to GitHub,
;; no Emacs of yours reached.
;;
;; lib-check: deps (its clones at their latest, --no-update leaves them),
;; compile, each file alone (a function of another file undeclared fails
;; it; several at once, each one's output whole under its name), lint, test, melpazoid (a finding fails it, information doesn't), in
;; order, stopping at the first failure, but melpazoid beside the tests
;; (each said as it ends, both waited for: one failing while the other
;; passes, both failing; stopped with the run); --from (test: both,
;; melpazoid: alone); Agent UI's working copy for the others; wrong uses.
;; lib-reload: a file new in the working copy
;; linked (its folders' too), one gone unlinked (its .elc too), all
;; compiled, the form loading it sent; its form loads what's loaded in the
;; order its -parts.el gives, then what's loaded on first use (no part
;; requiring it), leaves the rest, empties its caches, sets a
;; variable whose default changed again (not one customized, set since, a
;; buffer's own), a face whose spec changed (not one customized, a theme's,
;; set since), says which, and when it couldn't tell (told by what was noted
;; before a doom sync compiled it: --note, --noted); a struct's slots changed
;; while your Emacs holds records of it: nothing loaded, a restart asked for; not built from the
;; working copy, a file that doesn't compile, a load failing, no Emacs:
;; said, nothing loaded. What lib-check passed on: each check on a commit,
;; nothing uncommitted, the commit once all did (not uncommitted changes,
;; nor changed while checked, nor --no-update's deps; a failure takes it
;; back, on its commit alone), each commit's kept beside the others' (a
;; commit's untouched for 30 days gone). lib-push: that commit pushed, its
;; commits said, reloaded (nothing
;; to push: reloaded; no Emacs: 3); refused, nothing pushed: a detached HEAD,
;; uncommitted changes, agent-ui's commits not on its GitHub, no check
;; passed on HEAD (an older commit's, a --from run's), its GitHub moved
;; (rebased; conflicts: left as it was); wrong uses. An agent's own worktree
;; of a library (doom-djc.75), in a folder of the test's
;; (AGENT_REPOSITORIES): found by its name, the working copy otherwise;
;; checked there, its .deps/ the working copy's linked, against its worktree
;; of agent-ui on the same branch (else the working copy's); that .deps/ set
;; up alone (--link-deps), and one that is itself a link replaced; pushed from
;; there, its branch rebased on its GitHub's main, the working copy's main
;; moved to it; refused, nothing pushed: uncommitted changes in it or in the
;; working copy, a commit of the working copy's main it hasn't, its
;; agent-ui's commits not on its GitHub. Two builders' worktrees of the
;; same library, each commit checked in turn: both pushed, no check again.
;; The working copy on another branch than main: the commit landed on that
;; branch and loaded, nothing pushed; refused as for main; merged into main
;; by the user, pushed.
;; Its tests' times: a file a library, the same from any checkout of it.
;; The checks that wait for the lock: in the order they arrived, one stopped
;; or killed losing its turn.
;; agent-workspace-telegram, built on agent-workspace: checked against its
;; working copy too (an agent's worktree of it on the same branch, else the
;; working copy's), pushed only once its commits are on its GitHub; its
;; GitHub empty (a new library's), its first push; melpazoid's license
;; finding (GitHub's API seeing none) taken as information until then.
;; agent-workspace-remote, built on it too, its repository with nothing in it
;; yet: said by each script; its first push, from an agent's worktree.
;; scripts/flow-publish.sh, a flow's step the coordinator runs, not an agent:
;; an issue's branch of each library pushed or landed, in order, from
;; worktrees of its own, removed after; checked again when rebased, its
;; branch moved with the worktree that has it; each exit status; run twice,
;; after one killed; two at once on different libraries, one after the
;; other on the same; stopped as it waits. Several issues at once (doom-7c46.3):
;; one check, one push and one load a library, each branch moved to its own
;; last commit once that's done, left as it was otherwise; in conflict, no
;; check; main or a branch moving meanwhile; killed after the push. scripts/lock.sh, its locks and
;; lib-reload's: one load at a time.
;; lib-check's --quick: the tests that cover a change chosen (its file's, those
;; a table names, a helper's, those named), what none covers said; compile,
;; alone, lint and those tests alone; its pass recorded apart, refused by
;; lib-push, checked in full by flow-publish; beside a full check, not waiting.
;; lib-check's tests on a remote machine, a stand-in agent-workspace-remote
;; running them here: when the project lists one labelled heavy, not with
;; --quick or LIB_CHECK_ON=local; a test failing there; the machine failing,
;; the list not known: 3, what passed kept, flow-publish asking; stopped with
;; the run.
;; Full checks at once (doom-7c46.4): two libraries' overlap when their tests
;; run on a machine, whoever tests here; each on a copy of its dependencies;
;; one waiting for deps, for melpazoid (its tests going on) or for its library
;; says so, --no-wait failing at once; killed, melpazoid's lock kept while it
;; goes on, its copy removed by the next.
;; lib-check's tests in Docker on a Mac, stand-ins of uname and of the
;; library's scripts/test-docker.sh: where they ran said, full or --quick, in
;; the working copy or a worktree; without Docker, their result counting.
;; compile and alone there too: the .elc made in the container put in the
;; checkout, what alone finds the same, a failure shown, stopped with the run.

(defconst +test-lib--check (expand-file-name "scripts/lib-check.sh" +test-root))
(defconst +test-lib--reload (expand-file-name "scripts/lib-reload.sh" +test-root))
(defconst +test-lib--push (expand-file-name "scripts/lib-push.sh" +test-root))
(defconst +test-lib--emacs (expand-file-name invocation-name invocation-directory))

(defun +test-lib--write (file text &optional mode)
  "FILE (its folders made) holding TEXT; MODE its permissions. FILE."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode))
  file)

(defun +test-lib--git (dir &rest args)
  "git ARGS in DIR, its output; the test fails if it does."
  (with-temp-buffer
    (let ((default-directory (file-name-as-directory dir)))
      (should (eql 0 (apply #'call-process "git" nil t nil
                            "-c" "user.name=t" "-c" "user.email=t@t" "-c" "init.defaultBranch=main" args)))
      (string-trim (buffer-string)))))

(defconst +test-lib--makefile "ELS = agent-workflow.el agent-workflow-extra.el
LOAD_PATH = -L .
ASKED = case \" $$FAIL_AT \" in *\" $@ \"*) exit 1 ;; esac; \\
  test \"$$TOUCH_AT\" != \"$@\" || echo touched >> touched.txt; \\
  test \"$$SLEEP_AT\" != \"$@\" || { echo $$$$ > $@.pid; sleep 60; }

deps compile lint:
\t@echo \"$@ AGENT_UI=$(AGENT_UI)\" >> calls.log
\t@echo \"$@ $$(ps -o nice= -p $$$$)\" >> nice.log
\t@$(ASKED)

test:
\t@echo \"$@ AGENT_UI=$(AGENT_UI)\" >> calls.log
\t@echo \"JOBS=$$JOBS $(TEST_FILES)\" >> tests.log
\t@echo \"$@ $$(ps -o nice= -p $$$$)\" >> nice.log
\t@test -z \"$$TEST_WAITS\" || { n=0; until [ -f \"$$TEST_WAITS\" ]; do \\
\t  sleep 0.1; n=$$((n + 1)); [ $$n -lt 100 ] || exit 1; done; }
\t@$(ASKED)

melpazoid:
\t@echo \"$@\" >> calls.log
\t@cat \"$$MELPAZOID_REPORT\"
\t@$(ASKED)
"
  "The stand-in library's Makefile: each target noted in calls.log (with
the Agent UI it's given; the test files and JOBS in tests.log, its
niceness in nice.log), failing when FAIL_AT names it (a target a word),
a file added to the working copy when TOUCH_AT does, sleeping a minute
when SLEEP_AT does (its shell's pid in TARGET.pid); melpazoid's report
MELPAZOID_REPORT's text. TEST_WAITS (a file): the tests wait for it, 10 s
at most, then fail.")

(defconst +test-lib--clean-report "<!-- Running tests... -->

━ `agent-workflow.el` forward declarations:
```
- agent-workflow.el:6:9: `defvar` on external private variable: compiler won't see breaking changes
```

━ Package and license:
```
- agent-workflow.el   GPL*, 10 loc
```
"
  "A melpazoid report with nothing but information.")

(defconst +test-lib--finding-report
  (concat "━ `agent-workflow-extra.el` with check-declare-file using Emacs 31.1:
```
agent-workflow-extra.el:3:Warning (check-declare): said `x' was defined in y.el: function not found
```

" +test-lib--clean-report)
  "A melpazoid report with a finding.")

(defun +test-lib--libs ()
  "A folder of working copies (AGENT_LIBS): agent-ui's main file, and a
stand-in agent-workflow (its Makefile, two files and a -parts.el, a .deps/
clone of a remote of the test's). The folder."
  (let* ((libs (file-name-as-directory (make-temp-file (+test-tmp-file "lib-scripts/libs-") t)))
         (dir (expand-file-name "agent-workflow/" libs))
         (origin (expand-file-name "origin.git" libs))
         (seed (expand-file-name "seed/" libs)))
    (+test-lib--write (expand-file-name "agent-ui/agent-ui.el" libs) "(provide 'agent-ui)\n")
    (+test-lib--write (expand-file-name "Makefile" dir) +test-lib--makefile)
    (+test-lib--write (expand-file-name "agent-workflow.el" dir)
                      ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-\n(defun agent-workflow--other () 1)\n(provide 'agent-workflow)\n")
    (+test-lib--write (expand-file-name "agent-workflow-extra.el" dir)
                      ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(require 'agent-workflow)\n(defun agent-workflow-extra () (agent-workflow--other))\n(provide 'agent-workflow-extra)\n")
    (+test-lib--write (expand-file-name "agent-workflow-parts.el" dir)
                      "(require 'agent-workflow)\n(require 'agent-workflow-extra)\n(provide 'agent-workflow-parts)\n")
    (+test-lib--write (expand-file-name "skills/agent-workflow/SKILL.md" dir) "---\nname: agent-workflow\n---\n")
    ;; Its dependency: a clone of the test's remote, a commit behind once
    ;; the remote has another.
    (+test-lib--git libs "init" "-q" "--bare" origin)
    (+test-lib--git libs "clone" "-q" origin seed)
    (+test-lib--write (expand-file-name "a.txt" seed) "a\n")
    (+test-lib--git seed "add" "a.txt")
    (+test-lib--git seed "commit" "-q" "-m" "first")
    (+test-lib--git seed "push" "-q" "origin" "HEAD:main")
    (+test-lib--git origin "symbolic-ref" "HEAD" "refs/heads/main")
    (+test-lib--git libs "clone" "-q" origin (expand-file-name ".deps/dep" dir))
    (+test-lib--write (expand-file-name "b.txt" seed) "b\n")
    (+test-lib--git seed "add" "b.txt")
    (+test-lib--git seed "commit" "-q" "-m" "second")
    (+test-lib--git seed "push" "-q" "origin" "HEAD:main")
    libs))

(defun +test-lib--split (args)
  "ARGS split: (ENV . ARGUMENTS), ENV those looking like VAR=value."
  (cons (seq-filter (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args)
        (seq-remove (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args)))

(defun +test-lib--environment (env)
  "ENV (VAR=value each) before the scripts' defaults: a `process-environment'.
A lock, stamps and times of its own unless ENV gives them: never the
user's."
  (append env
          (unless (seq-some (lambda (var) (string-prefix-p "LIB_CHECK_LOCK=" var)) env)
            (list (concat "LIB_CHECK_LOCK=" (make-temp-name (+test-tmp-file "lib-scripts/lock-")))))
          (unless (seq-some (lambda (var) (string-prefix-p "LIB_CHECK_STAMPS=" var)) env)
            (list (concat "LIB_CHECK_STAMPS=" (make-temp-name (+test-tmp-file "lib-scripts/stamps-")))))
          (unless (seq-some (lambda (var) (string-prefix-p "LIB_CHECK_TIMES=" var)) env)
            (list (concat "LIB_CHECK_TIMES=" (make-temp-name (+test-tmp-file "lib-scripts/times-")))))
          ;; Nor the lock of the user's loads.
          (unless (seq-some (lambda (var) (string-prefix-p "LOAD_LOCK=" var)) env)
            (list (concat "LOAD_LOCK=" (make-temp-name (+test-tmp-file "lib-scripts/load-")))))
          (list "NO_COLOR=1" (concat "EMACS=" +test-lib--emacs)
                ;; Who rebases, in lib-push.sh.
                "GIT_AUTHOR_NAME=t" "GIT_AUTHOR_EMAIL=t@t" "GIT_COMMITTER_NAME=t" "GIT_COMMITTER_EMAIL=t@t"
                ;; Not the shell's that runs the tests.
                "JOBS" "FAIL_AT" "TOUCH_AT" "SLEEP_AT" "TEST_WAITS" "LOG_DIR" "AGENT_LIBS" "EMACSCLIENT" "PACKAGES" "DOOM"
                "LIB_CHECK_POLL" "LIB_CHECK_ON" "TESTS_ON" "TESTS_IMAGE" "GIT_DIR" "GIT_WORK_TREE" "GIT_INDEX_FILE"
                ;; An agent's shell's: its worktrees of the libraries not
                ;; looked for unless a test gives them.
                "AGENT_WORKSPACE_AGENT" "AGENT_REPOSITORIES" "STRUCTS"
                ;; Nor a flow's step's.
                "AGENT_WORKSPACE_BRANCH" "AGENT_WORKSPACE_ISSUE" "AGENT_WORKSPACE_BATCH" "LIB_ISSUE_BRANCH" "LIB_ISSUE_WORKTREES"
                "LIB_CHECK_FAILED" "LIB_PUBLISH_DIR" "LOCK_POLL" "MELPAZOID_DOCKER"
                ;; No agent-workspace to ask for a place for a test suite:
                ;; the user's crew's never taken.
                "DOOM_EMACS_DIR=/no/such/doom")
          process-environment))

(defun +test-lib--run (script &rest args)
  "Run SCRIPT with ARGS, those looking like VAR=value its environment:
\(STATUS . OUTPUT, stderr too)."
  (pcase-let ((`(,env . ,arguments) (+test-lib--split args)))
    (with-temp-buffer
      (let* ((process-environment (+test-lib--environment env))
             (status (apply #'call-process "bash" nil t nil script arguments)))
        (cons status (buffer-string))))))

(defun +test-lib--calls (libs &optional dir)
  "The stand-in library's make targets run, as noted: in its working copy
in LIBS, or in the checkout DIR."
  (let ((log (expand-file-name "calls.log" (or dir (expand-file-name "agent-workflow" libs)))))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(defun +test-lib--report (libs text)
  "A melpazoid report holding TEXT, beside LIBS: its file."
  (+test-lib--write (expand-file-name "report.txt" libs) text))

(defun +test-lib--check-args (libs args)
  "lib-check.sh's arguments and environment on agent-workflow of LIBS, ARGS
added (a clean melpazoid report unless they give one), what it passed on
in LIBS's stamps/."
  (append (list "agent-workflow" (concat "AGENT_LIBS=" libs)
                (concat "LIB_CHECK_STAMPS=" libs "stamps")
                (concat "LOG_DIR=" (make-temp-file (+test-tmp-file "lib-scripts/logs-") t)))
          (unless (seq-some (lambda (arg) (string-prefix-p "MELPAZOID_REPORT=" arg)) args)
            (list (concat "MELPAZOID_REPORT=" (+test-lib--report libs +test-lib--clean-report))))
          args))

(defun +test-lib--check (libs &rest args)
  "lib-check.sh on agent-workflow of LIBS, ARGS added: (STATUS . OUTPUT)."
  (apply #'+test-lib--run +test-lib--check (+test-lib--check-args libs args)))

;; ====== LIB-CHECK ======

(defun +test-lib--targets (libs)
  "The stand-in library's make targets run, without what they were given:
those run at once (the last two, test and melpazoid) sorted."
  (let ((targets (mapcar (lambda (call) (car (split-string call))) (+test-lib--calls libs))))
    (if (member "melpazoid" targets)
        (append (butlast targets 2) (sort (last targets 2) #'string<))
      targets)))

(ert-deftest lib-scripts/every-check-in-order ()
  "Every check, in order (the tests and melpazoid at once), against Agent
UI's working copy: its dependency at the remote's latest commit; every
check passed."
  (let* ((libs (+test-lib--libs))
         (ui (concat "AGENT_UI=" libs "agent-ui"))
         (run (+test-lib--check libs)))
    (should (eql (car run) 0))
    (should (equal (seq-take (+test-lib--calls libs) 3)
                   (list (concat "deps " ui) (concat "compile " ui) (concat "lint " ui))))
    (should (equal (sort (nthcdr 3 (+test-lib--calls libs)) #'string<)
                   (list "melpazoid" (concat "test " ui))))
    (dolist (check '("deps" "compile" "alone" "lint" "test" "melpazoid"))
      (should (string-match-p (concat "^  ✔ " check " ([0-9]+ s)$") (cdr run))))
    (should (string-match-p "agent-workflow: every check passed" (cdr run)))
    (should (equal (+test-lib--git (expand-file-name "agent-workflow/.deps/dep" libs) "log" "-1" "--format=%s")
                   "second"))))

(ert-deftest lib-scripts/deps-linked-elsewhere-left-alone ()
  "A .deps/ link to a checkout that isn't a clone in a .deps/ (Agent UI's
working copy, straight's repository of a package Doom pins) left as it
is: not fetched shallow (its history cut there, grafted), not reset (its
work not committed or pushed lost, a pin left); a link to another's .deps/
clone brought to its latest, as a clone of its own is."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-workflow/" libs))
         (origin (expand-file-name "origin.git" libs))
         (mine (expand-file-name "mine/" libs))
         (shared (expand-file-name "other/.deps/shared/" libs)))
    (+test-lib--git libs "clone" "-q" origin mine)
    (+test-lib--git mine "reset" "-q" "--hard" "HEAD~1")
    (+test-lib--write (expand-file-name "work.txt" mine) "not committed\n")
    (+test-lib--git libs "clone" "-q" origin shared)
    (+test-lib--git shared "reset" "-q" "--hard" "HEAD~1")
    (make-symbolic-link (directory-file-name mine) (expand-file-name ".deps/mine" dir))
    (make-symbolic-link (directory-file-name shared) (expand-file-name ".deps/shared" dir))
    (let ((run (+test-lib--check libs)))
      (should (eql (car run) 0))
      (should (string-match "logs in \\(.*\\)$" (cdr run)))
      (should (string-match-p "\\.deps/mine: [0-9a-f]+ .* first (a link to .*mine: left as it is)"
                              (with-temp-buffer
                                (insert-file-contents (expand-file-name "deps.log" (match-string 1 (cdr run))))
                                (buffer-string))))
      (should (equal (+test-lib--git mine "log" "-1" "--format=%s") "first"))
      (should (equal (+test-lib--git mine "rev-parse" "--is-shallow-repository") "false"))
      (should (file-exists-p (expand-file-name "work.txt" mine)))
      (should (equal (+test-lib--git shared "log" "-1" "--format=%s") "second"))
      (should (equal (+test-lib--git (expand-file-name ".deps/dep" dir) "log" "-1" "--format=%s") "second")))))

(ert-deftest lib-scripts/stops-at-the-first-failure ()
  "A check failing: said, with its log; none after it runs."
  (let* ((libs (+test-lib--libs))
         (run (+test-lib--check libs "FAIL_AT=lint")))
    (should (eql (car run) 1))
    (should (equal (mapcar (lambda (call) (car (split-string call))) (+test-lib--calls libs))
                   '("deps" "compile" "lint")))
    (should (string-match-p "^  ✖ lint ([0-9]+ s): .*/lint\\.log$" (cdr run)))
    (should (string-match-p "lib-check.sh: agent-workflow: lint failed" (cdr run)))))

(ert-deftest lib-scripts/a-file-alone ()
  "A file calling another's function it doesn't require nor declare: it
compiles with the others, not alone (as melpazoid compiles it)."
  (let ((libs (+test-lib--libs)))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-extra.el" libs)
                      ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(defun agent-workflow-extra () (agent-workflow--other))\n(provide 'agent-workflow-extra)\n")
    (let ((run (+test-lib--check libs)))
      (should (eql (car run) 1))
      (should (string-match-p "^  ✖ alone " (cdr run)))
      (should (string-match-p "agent-workflow--other.*not known to be defined" (cdr run)))
      (should-not (seq-some (lambda (call) (string-prefix-p "lint" call)) (+test-lib--calls libs))))))

;; A form for a file of the stand-in library: compiled, it writes its name in
;; started/, then waits for WAITS files to have (10 s at most, then fails).
(defun +test-lib--meets (name started waits)
  "A file NAME of the library, compiled once WAITS files are in STARTED."
  (format ";;; %s.el --- x  -*- lexical-binding: t; -*-
(eval-when-compile
  (write-region \"\" nil %S)
  (let ((n 0))
    (while (< (length (directory-files %S nil \"^agent\")) %d)
      (when (> (setq n (1+ n)) 200) (error \"%s compiled by itself\"))
      (sleep-for 0.05))))
(provide '%s)\n" name (expand-file-name name started) started waits name name))

(ert-deftest lib-scripts/files-alone-at-once ()
  "Each file alone, JOBS at a time: two files that wait for each other pass
with 2, not with 1. No .elc is written in the checkout."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-workflow/" libs))
         (started (file-name-as-directory (expand-file-name "started" libs))))
    (dolist (name '("agent-workflow" "agent-workflow-extra"))
      (+test-lib--write (expand-file-name (concat name ".el") dir) (+test-lib--meets name started 2)))
    (make-directory started)
    (let ((run (+test-lib--check libs "JOBS=2")))
      (should (string-match-p "^  ✔ alone " (cdr run)))
      (should (eql (car run) 0)))
    (should-not (directory-files dir nil "\\.elc"))
    (delete-directory started t)
    (make-directory started)
    (let ((run (+test-lib--check libs "JOBS=1")))
      (should (eql (car run) 1))
      (should (string-match-p "agent-workflow compiled by itself" (cdr run))))))

(ert-deftest lib-scripts/files-alone-failing ()
  "A file failing alone: the others compiled all the same, its output whole
under its name, after theirs."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-workflow/" libs)))
    (+test-lib--write (expand-file-name "agent-workflow.el" dir)
                      ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-\n(defun agent-workflow--other () (test-lib-undefined))\n(provide 'agent-workflow)\n")
    (let ((run (+test-lib--check libs "JOBS=2")))
      (should (eql (car run) 1))
      (should (string-match-p "^  ✖ alone " (cdr run)))
      (should (string-match-p (concat "^    == agent-workflow-extra\\.el\n"
                                      "    == agent-workflow\\.el: failed\n"
                                      "\\(?:    .*\n\\)*.*test-lib-undefined.*not known to be defined")
                              (cdr run))))))

(ert-deftest lib-scripts/melpazoid-s-findings ()
  "A section \"with ...\" in melpazoid's report fails it, though melpazoid
exits 0: the finding shown. Information alone passes."
  (let* ((libs (+test-lib--libs))
         (run (+test-lib--check libs (concat "MELPAZOID_REPORT="
                                             (+test-lib--report libs +test-lib--finding-report)))))
    (should (eql (car run) 1))
    (should (string-match-p "^  ✖ melpazoid " (cdr run)))
    (should (string-match-p "^    ━ `agent-workflow-extra.el` with check-declare-file" (cdr run)))
    (should-not (string-match-p "forward declarations" (cdr run)))))

(ert-deftest lib-scripts/melpazoid-beside-the-tests ()
  "melpazoid runs beside the tests, started with them, each said as it
ends, with its time: the tests waiting for melpazoid to have passed (its
stamp, recorded once said) pass, said after it."
  (let ((libs (+test-lib--libs)))
    (+test-lib--github libs "agent-workflow")
    (let ((run (+test-lib--check libs (format "TEST_WAITS=%sstamps/agent-workflow/%s/melpazoid" libs
                                              (+test-lib--git (concat libs "agent-workflow") "rev-parse" "HEAD"))))
          melpazoid test)
      (should (eql (car run) 0))
      (should (string-match-p "^==> test and melpazoid, at once$" (cdr run)))
      (should (setq melpazoid (string-match "^  ✔ melpazoid ([0-9]+ s)$" (cdr run))))
      (should (setq test (string-match "^  ✔ test ([0-9]+ s)$" (cdr run))))
      (should (< melpazoid test)))))

(ert-deftest lib-scripts/one-failing-beside-the-other ()
  "The tests or melpazoid failing while the other passes, or both failing:
each waited for, each failure said with its log's end, the run failed
naming them; what passed recorded, what failed taken back."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-workflow/" libs)))
    (+test-lib--github libs "agent-workflow")
    (let ((commit (+test-lib--git dir "rev-parse" "HEAD")))
      ;; The tests failing, melpazoid passing.
      (let ((run (+test-lib--check libs "FAIL_AT=test")))
        (should (eql (car run) 1))
        (should (equal (+test-lib--targets libs) '("deps" "compile" "lint" "melpazoid" "test")))
        (should (string-match-p "^  ✖ test ([0-9]+ s): .*/test\\.log$" (cdr run)))
        (should (string-match-p "^  ✔ melpazoid ([0-9]+ s)$" (cdr run)))
        (should (string-match-p "lib-check.sh: agent-workflow: test failed$" (cdr run)))
        (should (+test-lib--stamp libs commit "melpazoid"))
        (should-not (+test-lib--stamp libs commit "test")))
      ;; melpazoid failing (a finding), the tests passing.
      (let ((run (+test-lib--check libs (concat "MELPAZOID_REPORT=" (+test-lib--report libs +test-lib--finding-report)))))
        (should (eql (car run) 1))
        (should (string-match-p "^  ✔ test ([0-9]+ s)$" (cdr run)))
        (should (string-match-p "^  ✖ melpazoid ([0-9]+ s): .*/melpazoid\\.log$" (cdr run)))
        (should (string-match-p "^    ━ `agent-workflow-extra.el` with check-declare-file" (cdr run)))
        (should (string-match-p "lib-check.sh: agent-workflow: melpazoid failed$" (cdr run)))
        (should (+test-lib--stamp libs commit "test"))
        (should-not (+test-lib--stamp libs commit "melpazoid")))
      ;; Both failing: both said, each with its log.
      (let ((run (+test-lib--check libs "FAIL_AT=test melpazoid")))
        (should (eql (car run) 1))
        (should (string-match-p "^  ✖ test ([0-9]+ s): .*/test\\.log$" (cdr run)))
        (should (string-match-p "^  ✖ melpazoid ([0-9]+ s): .*/melpazoid\\.log$" (cdr run)))
        (should (string-match-p "^    ━ Package and license:" (cdr run)))
        (should (string-match-p "lib-check.sh: agent-workflow: test and melpazoid failed$" (cdr run)))
        (should-not (+test-lib--stamp libs commit "test"))
        (should-not (+test-lib--stamp libs commit "melpazoid"))
        (should-not (+test-lib--stamp libs commit "passed"))
        (should (+test-lib--stamp libs commit "lint"))))))

(ert-deftest lib-scripts/stopped-with-the-run ()
  "The run stopped (TERM) while melpazoid runs beside the tests: melpazoid
stopped too, and the lock let go, before it ends."
  (pcase-let* ((libs (+test-lib--libs))
               (lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
               (pid-file (expand-file-name "agent-workflow/melpazoid.pid" libs))
               (`(,env . ,arguments) (+test-lib--split (+test-lib--check-args
                                                       libs (list (concat "LIB_CHECK_LOCK=" lock)
                                                                  "SLEEP_AT=melpazoid"))))
               (out (generate-new-buffer " *lib-check*"))
               (process (let ((process-environment (+test-lib--environment env)))
                          (make-process :name "lib-check" :buffer out :connection-type 'pipe
                                        :command (append (list "bash" +test-lib--check) arguments))))
               (pid nil))
    (unwind-protect
        (progn
          (should (+test-wait-for (lambda () (and (file-exists-p pid-file)
                                                  (> (file-attribute-size (file-attributes pid-file)) 0)))
                                  30))
          (setq pid (string-to-number (with-temp-buffer (insert-file-contents pid-file) (buffer-string))))
          (should (process-attributes pid))
          (should (file-exists-p lock))
          (signal-process process 'TERM)
          (should (+test-wait-for (lambda () (not (process-live-p process))) 10))
          (should (eql (process-exit-status process) 130))
          (should (+test-wait-for (lambda () (not (process-attributes pid))) 5))
          (should-not (file-exists-p lock)))
      (when (process-live-p process) (delete-process process))
      (when (and pid (process-attributes pid)) (signal-process pid 'KILL))
      (kill-buffer out))))

(ert-deftest lib-scripts/from-a-check-and-no-update ()
  "--from: the checks before it skipped, said (--from test: melpazoid
beside it; --from melpazoid: it alone); --no-update: its dependency left a
commit behind."
  (let* ((libs (+test-lib--libs))
         (run (+test-lib--check libs "--from" "test")))
    (should (eql (car run) 0))
    (should (equal (+test-lib--targets libs) '("melpazoid" "test")))
    (should (string-match-p "deps: skipped (--from test)" (cdr run)))
    (should (string-match-p "^==> test and melpazoid, at once$" (cdr run))))
  (let* ((libs (+test-lib--libs))
         (run (+test-lib--check libs "--from" "melpazoid")))
    (should (eql (car run) 0))
    (should (equal (+test-lib--targets libs) '("melpazoid")))
    (should (string-match-p "test: skipped (--from melpazoid)" (cdr run)))
    (should (string-match-p "^==> melpazoid$" (cdr run)))
    (should (string-match-p "the checks from melpazoid on passed" (cdr run))))
  (let* ((libs (+test-lib--libs))
         (run (+test-lib--check libs "--no-update")))
    (should (eql (car run) 0))
    (should (equal (+test-lib--git (expand-file-name "agent-workflow/.deps/dep" libs) "log" "-1" "--format=%s")
                   "first"))))

(ert-deftest lib-scripts/one-check-at-a-time ()
  "Another check holding the lock: --no-wait fails at once, saying which;
else it waits, saying so, and runs once it's let go. A lock left by a
check that died is taken over. A check lets go of it as it ends."
  (let* ((libs (+test-lib--libs))
         (lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
         (held (lambda (pid)
                 (make-directory lock t)
                 (+test-lib--write (expand-file-name "holder" lock) (format "%d agent-ui 10:00:00\n" pid)))))
    ;; Held by a check alive (this Emacs stands for it).
    (funcall held (emacs-pid))
    (let ((run (+test-lib--check libs (concat "LIB_CHECK_LOCK=" lock) "--no-wait")))
      (should (eql (car run) 1))
      (should (string-search (format "another check runs: agent-ui (pid %d, since 10:00:00) (--no-wait)" (emacs-pid))
                             (cdr run)))
      (should-not (+test-lib--calls libs)))
    ;; Waiting until it's let go, then running.
    (pcase-let* ((`(,env . ,arguments) (+test-lib--split (+test-lib--check-args
                                                           libs (list (concat "LIB_CHECK_LOCK=" lock)
                                                                      "LIB_CHECK_POLL=0.2"))))
                 (out (generate-new-buffer " *lib-check*"))
                 (process (let ((process-environment (+test-lib--environment env)))
                            (make-process :name "lib-check" :buffer out :connection-type 'pipe
                                          :command (append (list "bash" +test-lib--check) arguments)))))
      (unwind-protect
          (progn
            (should (+test-wait-for (lambda () (with-current-buffer out
                                                 (string-search "waiting for the tests on this machine: another check runs: agent-ui" (buffer-string))))
                                    10))
            (should-not (+test-lib--calls libs))
            (delete-directory lock t)
            (should (+test-wait-for (lambda () (not (process-live-p process))) 30))
            (should (eql (process-exit-status process) 0))
            (should (string-search "every check passed" (with-current-buffer out (buffer-string))))
            (should-not (file-exists-p lock)))
        (when (process-live-p process) (delete-process process))
        (kill-buffer out)))
    ;; Left by a check that died: taken over, let go after.
    (funcall held 999999)
    (let ((run (+test-lib--check libs (concat "LIB_CHECK_LOCK=" lock))))
      (should (eql (car run) 0))
      (should (string-search "a check that ended without letting go held the lock: agent-ui (pid 999999" (cdr run)))
      (should-not (file-exists-p lock)))))

;; Checks that wait: each on a library's stand-in of its own, so that its
;; calls say it ran; the lock held by this Emacs until the test lets it go.

(defun +test-lib--hold (lock)
  "LOCK held, by this Emacs."
  (+test-lib--write (expand-file-name "holder" lock) (format "%d agent-ui 10:00:00\n" (emacs-pid))))

(defun +test-lib--waiting (lock poll &rest args)
  "A check started, with ARGS, that waits for LOCK, held, looking every
POLL seconds: its process, once it said it waits."
  (pcase-let* ((`(,env . ,arguments)
                (+test-lib--split (+test-lib--check-args (+test-lib--libs)
                                                         (append (list (concat "LIB_CHECK_LOCK=" lock)
                                                                       (format "LIB_CHECK_POLL=%s" poll))
                                                                 args))))
               (process (let ((process-environment (+test-lib--environment env)))
                          (make-process :name "lib-check" :buffer (generate-new-buffer " *lib-check*")
                                        :command (append (list "bash" +test-lib--check) arguments)
                                        :connection-type 'pipe))))
    (should (+test-wait-for (lambda () (string-search "waiting for " (+test-lib--said process))) 10))
    process))

(defun +test-lib--said (process)
  "What the check PROCESS wrote."
  (with-current-buffer (process-buffer process) (buffer-string)))

(defun +test-lib--end (processes)
  "The checks PROCESSES stopped, their buffers killed."
  (dolist (process processes)
    (when (process-live-p process) (delete-process process))
    (kill-buffer (process-buffer process))))

(defun +test-lib--ended-in-order (processes)
  "Wait for the checks PROCESSES to pass: they, in the order they ended.
One runs at a time, so it's the order they ran in."
  (let (ended)
    (should (+test-wait-for (lambda ()
                              (dolist (process processes)
                                (unless (or (process-live-p process) (memq process ended))
                                  (push process ended)))
                              (length= ended (length processes)))
                            60))
    (dolist (process processes)
      (should (eql (process-exit-status process) 0)))
    (nreverse ended)))

(ert-deftest lib-scripts/waiting-checks-in-order ()
  "The checks that wait for the lock run in the order they arrived, the
first looking at it the least often (stopped, SIGSTOP, while the lock is
let go, so that the others have the time to overtake it); one that arrives as the lock is free,
others waiting, runs after them. --no-wait then fails at once, saying who
waits, leaving the lock and the turns as they are."
  (let* ((lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
         (queue (concat lock ".queue"))
         processes)
    (+test-lib--hold lock)
    (unwind-protect
        (progn
          (dolist (poll '(1 0.5 0.1))
            (setq processes (append processes (list (+test-lib--waiting lock poll "--from" "lint")))))
          (let ((turns (directory-files queue nil "\\`[0-9]")))
            (should (length= turns 3))
            ;; Each says who holds the lock, and who waits before it.
            (should (string-search (format "waiting for the tests on this machine: another check runs: agent-ui (pid %d, since 10:00:00); the first that waits: agent-workflow (pid %d)"
                                           (emacs-pid) (process-id (car processes)))
                                   (+test-lib--said (nth 2 processes))))
            (signal-process (car processes) 'STOP)
            (delete-directory lock t)
            (let ((run (+test-lib--check (+test-lib--libs) (concat "LIB_CHECK_LOCK=" lock) "--no-wait")))
              (should (eql (car run) 1))
              (should (string-search (format "another check waits for its turn: agent-workflow (pid %d) (--no-wait)"
                                             (process-id (car processes)))
                                     (cdr run))))
            (should-not (file-exists-p lock))
            (should (equal (directory-files queue nil "\\`[0-9]") turns)))
          ;; The lock free, and one more arriving.
          (setq processes (append processes (list (+test-lib--waiting lock 0.1 "--from" "lint"))))
          ;; Several looks of the others at it.
          (sleep-for 1)
          (should-not (file-exists-p lock))
          (signal-process (car processes) 'CONT)
          (should (equal (+test-lib--ended-in-order processes) processes))
          (should-not (file-exists-p lock))
          (should-not (directory-files queue nil "\\`[0-9]")))
      (+test-lib--end processes))))

(ert-deftest lib-scripts/a-waiting-check-stopped ()
  "A check that waits, stopped (TERM) or killed (KILL), loses its turn: the
next one runs, taking over the lock of a check that died. One stopped ends
at once, its turn given back. A turn whose pid another process has since
\(this Emacs) holds up none."
  (let* ((lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
         (queue (concat lock ".queue"))
         processes)
    (+test-lib--hold lock)
    (+test-lib--write (expand-file-name (format "00000001.%d.agent-ui" (emacs-pid)) queue) "")
    (unwind-protect
        (progn
          (dolist (poll '(60 60 0.2))
            (setq processes (append processes (list (+test-lib--waiting lock poll "--from" "lint")))))
          (pcase-let ((`(,stopped ,killed ,next) processes))
            (should-not (file-exists-p (expand-file-name (format "00000001.%d.agent-ui" (emacs-pid)) queue)))
            (signal-process stopped 'TERM)
            (should (+test-wait-for (lambda () (not (process-live-p stopped))) 10))
            (should (eql (process-exit-status stopped) 130))
            (should (length= (directory-files queue nil "\\`[0-9]") 2))
            ;; The lock isn't its: left to its holder.
            (should (file-exists-p lock))
            (signal-process killed 'KILL)
            (should (+test-wait-for (lambda () (not (process-live-p killed))) 10))
            (+test-lib--write (expand-file-name "holder" lock) "999999 agent-ui 10:00:00\n")
            (should (equal (+test-lib--ended-in-order (list next)) (list next)))
            (should (string-search "a check that ended without letting go held the lock: agent-ui (pid 999999"
                                   (+test-lib--said next))))
          (should-not (file-exists-p lock))
          (should-not (directory-files queue nil "\\`[0-9]")))
      (+test-lib--end processes))))

(defun +test-lib--suite-doom (libs script)
  "A folder Doom built agent-workspace in, beside LIBS, for DOOM_EMACS_DIR:
its bin/agent-workspace SCRIPT (sh), its arguments noted in LIBS's
suite.log, and whether lib-check's lock (LIB_CHECK_LOCK) was held."
  (let ((doom (expand-file-name "doom" libs)))
    (+test-lib--write (expand-file-name ".local/straight/build-1/agent-workspace/bin/agent-workspace" doom)
                      (format "#!/bin/sh\n{ echo \"$*\"; [ -d \"$LIB_CHECK_LOCK\" ] && echo locked; } >>%ssuite.log\n%s\n"
                              libs script)
                      #o755)
    (concat "DOOM_EMACS_DIR=" doom)))

(defun +test-lib--suite-log (libs)
  "What `+test-lib--suite-doom''s agent-workspace noted in LIBS: its lines."
  (let ((log (expand-file-name "suite.log" libs)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(ert-deftest lib-scripts/a-check-takes-a-crew-s-place ()
  "Run by an agent of a crew, a check asks agent-workspace for a place for a
test suite once it holds its lock, then runs; --no-wait, none free: it
fails, its lock let go. One that can't be asked for: said, the check run.
Run by the user: none asked for."
  (let* ((lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
         (env (list "AGENT_WORKSPACE_AGENT=ken" "AGENT_REPOSITORIES=/no/such/folder" (concat "LIB_CHECK_LOCK=" lock)))
         (asked (concat "suite --project " (directory-file-name (expand-file-name +test-root))
                        " --name lib-check.sh agent-workflow")))
    (let* ((libs (+test-lib--libs))
           (run (apply #'+test-lib--check libs (+test-lib--suite-doom libs "exit 0") env)))
      (should (eql (car run) 0))
      (should (equal (+test-lib--suite-log libs) (list asked "locked"))))
    (let* ((libs (+test-lib--libs))
           (run (apply #'+test-lib--check libs "--no-wait"
                       (+test-lib--suite-doom libs "echo 'No place: ken runs it' >&2; exit 1") env)))
      (should (eql (car run) 1))
      (should (string-search "No place: ken runs it" (cdr run)))
      (should (equal (+test-lib--suite-log libs) (list (concat asked " --no-wait") "locked")))
      (should-not (+test-lib--calls libs))
      (should-not (file-exists-p lock)))
    (let* ((libs (+test-lib--libs))
           (run (apply #'+test-lib--check libs (+test-lib--suite-doom libs "exit 2") env)))
      (should (eql (car run) 0))
      (should (string-search "no place asked for lib-check.sh agent-workflow" (cdr run))))
    (let* ((libs (+test-lib--libs))
           (run (+test-lib--check libs (+test-lib--suite-doom libs "exit 1"))))
      (should (eql (car run) 0))
      (should-not (+test-lib--suite-log libs)))))

(ert-deftest lib-scripts/check-wrong-uses ()
  "No library, one not of the six, two, a --from not a check, no
working copy: 2, said."
  (let ((libs (+test-lib--libs)))
    (dolist (case `((nil "a library: agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote, agent-panel")
                    (("magit") "a library: agent-ui")
                    (("agent-ui" "agent-workflow") "one library at a time")
                    (("agent-workflow" "--from" "push") "--from push: one of deps, compile")
                    (("agent-workflow" "--quick" "--from" "test") "--quick or --from, not both")
                    (("agent-workflow" "--no-update" "--quick") "--quick or --no-update, not both")
                    (("agent-workflow" "--link-deps" "--quick") "--quick or --link-deps, not both")
                    (("agent-workspace") "no working copy of agent-workspace")))
      (let ((run (apply #'+test-lib--run +test-lib--check (concat "AGENT_LIBS=" libs) (car case))))
        (should (eql (car run) 2))
        (should (string-match-p (regexp-quote (cadr case)) (cdr run)))))))

;; ====== LIB-CHECK'S TESTS ON A REMOTE MACHINE ======

(defconst +test-lib--heavy
  "{\"project\":\"/p\",\"machines\":[{\"name\":\"buildbox\",\"trusted\":true},{\"name\":\"farm\",\"trusted\":true}],\"problems\":[]}"
  "What agent-workspace-remote machines says of two machines.")

(defun +test-lib--remote (libs machines &optional before)
  "A folder Doom built a stand-in agent-workspace-remote in, beside LIBS, for
DOOM_EMACS_DIR. Its arguments noted in LIBS's remote.log. `machines' prints
MACHINES. `run' runs BEFORE (sh), then its command here, in the folder sent,
as another machine would: without the variables make gets here."
  (let ((doom (expand-file-name "remote-doom" libs)))
    (+test-lib--write
     (expand-file-name ".local/straight/build-1/agent-workspace-remote/bin/agent-workspace-remote" doom)
     (format "#!/bin/sh
echo \"$*\" >>%sremote.log
if [ \"$1\" = machines ]; then
  printf '%%s\\n' %s
  exit
fi
%s
while [ \"$1\" != -- ]; do
  [ \"$1\" != --folder ] || cd \"$2\" || exit 125
  shift
done
shift
unset TEST_TIMES JOBS
exec \"$@\"
" libs (shell-quote-argument machines) (or before ""))
     #o755)
    (concat "DOOM_EMACS_DIR=" doom)))

(defun +test-lib--remote-asked (libs)
  "What `+test-lib--remote''s command was asked, a line each; forgotten then."
  (let ((log (concat libs "remote.log")))
    (when (file-exists-p log)
      (prog1 (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t)
        (delete-file log)))))

(defun +test-lib--link-ui (libs)
  "LIBS's agent-workflow's .deps/agent-ui a link to Agent UI's working copy."
  (make-symbolic-link (concat libs "agent-ui") (concat libs "agent-workflow/.deps/agent-ui") t))

(ert-deftest lib-scripts/tests-on-a-remote-machine ()
  "A machine labelled heavy listed by this project: the tests alone run
there, .deps/ sent, make given no path of here; where, said by the run and
by its log; recorded as any pass. LIB_CHECK_ON=local: here, nothing asked."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow"))
         (root (directory-file-name (expand-file-name +test-root)))
         (remote (+test-lib--remote libs +test-lib--heavy)))
    (+test-lib--github libs "agent-workflow")
    (+test-lib--link-ui libs)
    (let ((run (+test-lib--check libs remote))
          (log (lambda (run)
                 (should (string-match "logs in \\(.*\\)$" (cdr run)))
                 (with-temp-buffer
                   (insert-file-contents (expand-file-name "test.log" (match-string 1 (cdr run))))
                   (buffer-string)))))
      (should (eql (car run) 0))
      (should (equal (seq-take (+test-lib--remote-asked libs) 2)
                     (list (format "machines --on heavy --project %s" root)
                           (format "run --on heavy --project %s --folder %s --send .deps/.check -- sh -c %s"
                                   root dir
                                   "echo \"test runs on $(uname -n) ($(uname -sm))\"; exec env TESTS_ON=local make test DEPS_DIR=\"$1\" sh .deps/.check"))))
      (should (member "test AGENT_UI=" (+test-lib--calls libs)))
      (should-not (file-symlink-p (concat dir "/.deps/.check")))
      (should (member (concat "lint AGENT_UI=" libs "agent-ui") (+test-lib--calls libs)))
      (should (string-search "test: on a remote machine labelled heavy (buildbox, farm), not here" (cdr run)))
      (should (string-match-p "✔ test ([0-9]+ s)\n  • test ran on [^ \n]+ (" (cdr run)))
      (should (string-match-p "\\`make test, on a remote machine labelled heavy (buildbox, farm)\ntest runs on "
                              (funcall log run)))
      (should (+test-lib--stamp libs (+test-lib--git dir "rev-parse" "HEAD") "passed"))
      (let ((run (+test-lib--check libs remote "LIB_CHECK_ON=local")))
        (should (eql (car run) 0))
        (should-not (+test-lib--remote-asked libs))
        (should (string-search "test: on this machine (LIB_CHECK_ON=local)" (cdr run)))
        (should (member (concat "test AGENT_UI=" libs "agent-ui") (+test-lib--calls libs)))
        (should (string-prefix-p "make test, on this machine\n" (funcall log run)))))
    (let ((run (+test-lib--check libs "LIB_CHECK_ON=buildbox")))
      (should (eql (car run) 2))
      (should (string-search "LIB_CHECK_ON=buildbox: local, or not set" (cdr run))))))

(ert-deftest lib-scripts/no-remote-machine ()
  "None labelled heavy, or agent-workspace-remote not installed: the tests run
here, given what they always were. What's wrong in the list: said."
  (let* ((libs (+test-lib--libs))
         (here (concat "test AGENT_UI=" libs "agent-ui")))
    (let ((run (+test-lib--check libs (+test-lib--remote libs "{\"machines\":[],\"problems\":[\"buildbox: no host\"]}"))))
      (should (eql (car run) 0))
      (should (equal (length (+test-lib--remote-asked libs)) 1))
      (should (string-search "⚠ buildbox: no host" (cdr run)))
      (should (string-search "test: on this machine (no machine labelled heavy" (cdr run)))
      (should (member here (+test-lib--calls libs))))
    (delete-file (concat libs "agent-workflow/calls.log"))
    (let ((run (+test-lib--check libs)))
      (should (eql (car run) 0))
      (should (string-search "test: on this machine (agent-workspace-remote isn't installed)" (cdr run)))
      (should (member here (+test-lib--calls libs))))))

(ert-deftest lib-scripts/a-test-failing-on-a-remote-machine ()
  "A test failing there: a check that failed, its output shown."
  (let ((libs (+test-lib--libs)))
    (+test-lib--link-ui libs)
    (let ((run (+test-lib--check libs "--from" "test" "FAIL_AT=test"
                                 (+test-lib--remote libs +test-lib--heavy "echo 'FAILED  a-test'"))))
      (should (eql (car run) 1))
      (should (string-match-p "✖ test ([0-9]+ s): .*/test\\.log\n  • test ran on " (cdr run)))
      (should (string-search "    FAILED  a-test\n" (cdr run)))
      (should (string-search "lib-check.sh: agent-workflow: test failed" (cdr run))))))

(ert-deftest lib-scripts/a-remote-machine-failing ()
  "The machine failing (124, 125, no make there), the list not known: 3,
said, nothing that passed on the commit taken back, nothing run here. melpazoid failing
beside it: 1, melpazoid named alone."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (failing (lambda (status) (+test-lib--remote libs +test-lib--heavy
                                                      (format "echo 'buildbox: it says why' >&2; exit %d" status)))))
    (+test-lib--github libs "agent-workflow")
    (+test-lib--link-ui libs)
    (let ((commit (+test-lib--git dir "rev-parse" "HEAD")))
      (should (eql (car (+test-lib--check libs)) 0))
      (delete-file (concat dir "calls.log"))
      (dolist (status '(124 125 127))
        (let ((run (+test-lib--check libs "--from" "test" (funcall failing status)
                                     (concat "LIB_CHECK_FAILED=" libs "failed"))))
          (should (eql (car run) 3))
          (should (string-search (format "it didn't run to its end on its machine (exit %d)" status) (cdr run)))
          (should (string-search "    buildbox: it says why\n" (cdr run)))
          (should (string-search "✔ melpazoid" (cdr run)))
          (should-not (string-search "for lib-push.sh" (cdr run)))
          (should-not (file-exists-p (concat libs "failed")))
          (dolist (check '("test" "melpazoid" "passed"))
            (should (+test-lib--stamp libs commit check)))))
      ;; Asked first: no check run.
      (delete-file (concat dir "calls.log"))
      (dolist (says '("exit 125" "echo nonsense; exit 0"))
        (let* ((remote (+test-lib--remote libs ""))
               (_ (+test-lib--write
                   (concat libs "remote-doom/.local/straight/build-1/agent-workspace-remote/bin/agent-workspace-remote")
                   (concat "#!/bin/sh\necho 'no Emacs server answered' >&2\n" says "\n") #o755))
               (run (+test-lib--check libs remote)))
          (should (eql (car run) 3))
          (should (string-search "    no Emacs server answered\n" (cdr run)))
          (should (string-search "which machines this project lists for test isn't known" (cdr run)))))
      (should-not (+test-lib--calls libs))
      (should (+test-lib--stamp libs commit "passed"))
      (let ((run (+test-lib--check libs "--from" "test" "FAIL_AT=melpazoid" (funcall failing 125))))
        (should (eql (car run) 1))
        (should (string-search "lib-check.sh: agent-workflow: melpazoid failed" (cdr run)))
        (should (+test-lib--stamp libs commit "test"))
        (should-not (+test-lib--stamp libs commit "passed"))))))

(ert-deftest lib-scripts/a-quick-check-never-on-a-remote-machine ()
  "--quick, and --from melpazoid, which runs no test: no machine asked for."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow"))
         (remote (+test-lib--remote libs +test-lib--heavy)))
    (+test-lib--write (concat dir "/tests/agent-workflow-extra-tests.el") "x\n")
    (+test-lib--github libs "agent-workflow")
    (should (eql (car (+test-lib--check libs "--quick" "extra" remote)) 0))
    (should (member (concat "test AGENT_UI=" libs "agent-ui") (+test-lib--calls libs)))
    (should (eql (car (+test-lib--check libs "--from" "melpazoid" remote)) 0))
    (should-not (+test-lib--remote-asked libs))))

(ert-deftest lib-scripts/a-remote-test-stopped-with-the-run ()
  "The run stopped (TERM) while its tests run on a machine:
agent-workspace-remote is told once, and stops them there. A second signal
would have it leave without."
  (pcase-let* ((libs (+test-lib--libs))
               (told (concat libs "told"))
               (remote (+test-lib--remote
                        libs +test-lib--heavy
                        (format "trap 'echo TERM >>%s; sleep 1; echo stopped >>%s; exit 130' TERM
echo started >%s; while :; do sleep 0.1; done" told told told)))
               (says (lambda () (and (file-exists-p told)
                                     (with-temp-buffer (insert-file-contents told) (buffer-string)))))
               (`(,env . ,arguments) (+test-lib--split
                                      (+test-lib--check-args libs (list "--from" "test" remote))))
               (process nil))
    (+test-lib--link-ui libs)
    (setq process (let ((process-environment (+test-lib--environment env)))
                    (make-process :name "lib-check" :noquery t :connection-type 'pipe
                                  :command (append (list "bash" +test-lib--check) arguments))))
    (unwind-protect
        (progn
          (should (+test-wait-for (lambda () (equal (funcall says) "started\n")) 30))
          (signal-process process 'TERM)
          (should (+test-wait-for (lambda () (not (process-live-p process))) 10))
          (should (eql (process-exit-status process) 130))
          (should (+test-wait-for (lambda () (string-suffix-p "stopped\n" (funcall says))) 10))
          (should (equal (funcall says) "started\nTERM\nstopped\n")))
      (when (process-live-p process) (delete-process process)))))

;; ====== FULL CHECKS AT ONCE ======

(defun +test-lib--panel (libs)
  "A stand-in agent-panel in LIBS, with a dependency of its own that leads
into agent-workflow's .deps/. Its folder."
  (let ((dir (expand-file-name "agent-panel/" libs)))
    (+test-lib--write (expand-file-name "Makefile" dir)
                      (string-replace "agent-workflow.el agent-workflow-extra.el" "agent-panel.el" +test-lib--makefile))
    (+test-lib--write (expand-file-name "agent-panel.el" dir)
                      ";;; agent-panel.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-panel)\n")
    (make-directory (expand-file-name ".deps" dir))
    (make-symbolic-link (concat libs "agent-workflow/.deps/dep") (expand-file-name ".deps/dep" dir))
    dir))

(defun +test-lib--start (libs name lock &rest args)
  "lib-check.sh started on NAME of LIBS, with LOCK and ARGS: its process."
  (pcase-let* ((`(,env . ,arguments)
                (+test-lib--split (cons name (cdr (+test-lib--check-args
                                                   libs (append (list (concat "LIB_CHECK_LOCK=" lock) "LIB_CHECK_POLL=0.1")
                                                                args))))))
               (process-environment (+test-lib--environment env)))
    (make-process :name name :noquery t :connection-type 'pipe :buffer (generate-new-buffer " *lib-check*")
                  :command (append (list "bash" +test-lib--check) arguments))))

(defun +test-lib--passes (process)
  "Wait for the check PROCESS to end, passed."
  (should (+test-wait-for (lambda () (not (process-live-p process))) 40))
  (unless (eql (process-exit-status process) 0)
    (ert-fail (list "It didn't pass" (+test-lib--said process)))))

(defun +test-lib--lock ()
  "The name of a lock that nobody has."
  (make-temp-name (+test-tmp-file "lib-scripts/lock-")))

(defun +test-lib--left (lock)
  "What checks left beside LOCK: locks, turns and copies."
  (append (seq-filter #'file-exists-p
                      (mapcar (lambda (end) (concat lock end)) '("" ".deps" ".melpazoid" ".agent-workflow" ".agent-panel")))
          (seq-mapcat (lambda (end)
                        (let ((dir (concat lock end)))
                          (and (file-directory-p dir) (directory-files dir t "\\`[0-9]"))))
                      '(".queue" ".deps.queue" ".melpazoid.queue" ".agent-workflow.queue" ".copies"))))

(ert-deftest lib-scripts/remote-tests-overlap ()
  "Two libraries' full checks, their tests on a machine: at once, each one's
tests waiting for the other's to have started, while another check has the
tests' turn here. That one is waited for with LIB_CHECK_ON=local."
  (let* ((libs (+test-lib--libs))
         (lock (+test-lib--lock))
         (remote (+test-lib--remote
                  libs +test-lib--heavy
                  (format "mkdir -p %smet; : >%smet/$$; n=0
until [ \"$(ls %smet | wc -l)\" -ge 2 ]; do sleep 0.1; n=$((n + 1)); [ $n -lt 200 ] || exit 1; done" libs libs libs)))
         processes)
    (+test-lib--panel libs)
    (+test-lib--hold lock)
    (unwind-protect
        (progn
          (setq processes (mapcar (lambda (name) (+test-lib--start libs name lock remote))
                                  '("agent-workflow" "agent-panel")))
          (mapc #'+test-lib--passes processes)
          (should (equal (+test-lib--left lock) (list lock)))
          (let ((run (+test-lib--check libs remote "LIB_CHECK_ON=local" "--no-wait" (concat "LIB_CHECK_LOCK=" lock))))
            (should (eql (car run) 1))
            (should (string-search "no turn for the tests on this machine: another check runs: agent-ui" (cdr run)))))
      (+test-lib--end processes))))

(ert-deftest lib-scripts/a-full-machine-said ()
  "The machine full: what agent-workspace-remote says of its wait, said by
the run, once."
  (let* ((libs (+test-lib--libs))
         (says "buildbox: waiting for a place (max_jobs 1): make test")
         (run (+test-lib--check libs "--from" "test"
                                (+test-lib--remote libs +test-lib--heavy
                                                   (format "echo 'agent-workspace-remote: %s' >&2; sleep 2" says)))))
    (should (eql (car run) 0))
    (should (equal (length (split-string (cdr run) (regexp-quote (concat "  • test: " says "\n")))) 2))))

(ert-deftest lib-scripts/dependencies-of-its-own ()
  "make deps is given .deps/, for the next check to find what it cloned.
A check reads a copy of its dependencies, which another's deps doesn't
change, here and on a machine: the shared clone, brought to its latest, is
put back a commit while the check runs. agent-ui in it is the one it's
checked against, whatever .deps/ has. A link to a checkout elsewhere is
copied too (Docker mounts no link's folder), without its .deps/ nor its git
folder. The copy is gone after."
  (dolist (remote '(nil t))
    (let* ((libs (+test-lib--libs))
           (dir (expand-file-name "agent-workflow/" libs))
           (dep (expand-file-name ".deps/dep" dir))
           (lock (+test-lib--lock)))
      ;; lint puts the shared one back; the tests look at theirs.
      (+test-lib--write (expand-file-name "Makefile" dir)
                        (concat (string-replace "\ntest:\n" "
test:
\t@ls $(DEPS_DIR)/dep >read.log; cat $(DEPS_DIR)/agent-ui/agent-ui.el >>read.log
\t@test -L $(DEPS_DIR)/elsewhere || ls -A $(DEPS_DIR)/elsewhere >>read.log
" (string-replace "deps compile lint:\n" "lint: back\ndeps compile lint:\n" +test-lib--makefile))
                                "\ndeps: given\ngiven:\n\t@echo $(DEPS_DIR) >given.log\n"
                                "\nback:\n\t@git -C .deps/dep reset -q --hard HEAD~1 2>/dev/null || rm -f .deps/dep/b.txt\n"))
      (make-directory (expand-file-name ".deps/agent-ui" dir))
      (dolist (file '("elsewhere.el" ".deps/x" ".git/x"))
        (+test-lib--write (concat libs "elsewhere/" file) "x\n"))
      (make-symbolic-link (concat libs "elsewhere") (expand-file-name ".deps/elsewhere" dir))
      (let ((run (apply #'+test-lib--check libs (concat "LIB_CHECK_LOCK=" lock)
                        (and remote (list (+test-lib--remote libs +test-lib--heavy))))))
        (should (eql (car run) 0))
        (should-not (file-exists-p (expand-file-name "b.txt" dep)))
        (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "read.log" dir)) (buffer-string))
                       "a.txt\nb.txt\n(provide 'agent-ui)\nelsewhere.el\n"))
        (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "given.log" dir)) (buffer-string))
                       ".deps\n"))
        (should-not (+test-lib--left lock))
        (should-not (file-symlink-p (expand-file-name ".deps/.check" dir)))))))

(ert-deftest lib-scripts/dependencies-of-its-own-in-docker ()
  "In Docker, compile and alone are given the folder of the check's own
dependencies to mount, the tests' among them; a quick check has none."
  (let* ((libs (+test-lib--libs))
         (mac (+test-lib--system libs "Darwin"))
         (lock (+test-lib--lock))
         (log (concat libs "agent-workflow/containers.log")))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (pcase-dolist (`(,args . ,count) '((nil . 2) (("--quick" "extra") . 0)))
      (should (eql (car (apply #'+test-lib--check libs mac +test-lib--in-docker (concat "LIB_CHECK_LOCK=" lock) args)) 0))
      (should (equal (with-temp-buffer
                       (insert-file-contents log)
                       (how-many (concat " -L " (regexp-quote lock) "\\.copies/[0-9]+ ") (point-min)))
                     count))
      (delete-file log))))

(ert-deftest lib-scripts/waiting-for-deps-or-its-library ()
  "Another check bringing the dependencies up to date, or one of the same
library running: it waits, saying for which, then runs. --no-wait: it fails
at once, saying which too."
  (pcase-dolist (`(,end . ,what) '((".deps" . "deps") (".agent-workflow" . "agent-workflow")))
    (let* ((libs (+test-lib--libs))
           (lock (+test-lib--lock))
           (held (concat lock end))
           (process nil))
      (+test-lib--hold held)
      (let ((run (+test-lib--check libs "--no-wait" (concat "LIB_CHECK_LOCK=" lock))))
        (should (eql (car run) 1))
        (should (string-search (format "no turn for %s: another check runs: agent-ui (pid " what) (cdr run)))
        (should-not (+test-lib--calls libs)))
      (should (equal (+test-lib--left lock) (list held)))
      (unwind-protect
          (progn
            (setq process (+test-lib--start libs "agent-workflow" lock))
            (+test-lib--says process (format "waiting for %s: another check runs: agent-ui" what))
            (should-not (+test-lib--calls libs))
            (delete-directory held t)
            (+test-lib--passes process)
            (should-not (+test-lib--left lock)))
        (+test-lib--end (list process))))))

(ert-deftest lib-scripts/melpazoid-takes-turns ()
  "Another check's melpazoid running: this one's waits, said, the tests
beside it going on; then it runs. --no-wait: it fails before any check."
  (let* ((libs (+test-lib--libs))
         (lock (+test-lib--lock))
         (held (concat lock ".melpazoid"))
         (process nil))
    (+test-lib--hold held)
    (let ((run (+test-lib--check libs "--no-wait" (concat "LIB_CHECK_LOCK=" lock))))
      (should (eql (car run) 1))
      (should (string-search "no turn for melpazoid: another check runs: agent-ui (pid " (cdr run)))
      (should-not (+test-lib--calls libs)))
    (unwind-protect
        (progn
          (setq process (+test-lib--start libs "agent-workflow" lock))
          (+test-lib--says process "waiting for melpazoid: another check runs: agent-ui")
          (+test-lib--says process "✔ test (")
          (should-not (member "melpazoid" (+test-lib--calls libs)))
          (delete-directory held t)
          (+test-lib--passes process)
          (should (member "melpazoid" (+test-lib--calls libs)))
          (should-not (+test-lib--left lock)))
      (+test-lib--end (list process)))))

(ert-deftest lib-scripts/a-check-killed-as-melpazoid-runs ()
  "A check killed (KILL) while its melpazoid runs: the next one's waits till
that has ended, then takes the lock over; the copy it left is removed."
  (let* ((libs (+test-lib--libs))
         (lock (+test-lib--lock))
         (pid-file (concat libs "agent-workflow/melpazoid.pid"))
         (pid nil) first next)
    (+test-lib--panel libs)
    (unwind-protect
        (progn
          (setq first (+test-lib--start libs "agent-workflow" lock "SLEEP_AT=melpazoid"))
          (+test-lib--says first "✔ test (")
          (should (+test-wait-for (lambda () (and (file-exists-p pid-file)
                                                  (> (file-attribute-size (file-attributes pid-file)) 0)))
                                  10))
          (setq pid (string-to-number (with-temp-buffer (insert-file-contents pid-file) (buffer-string))))
          (signal-process first 'KILL)
          (should (+test-wait-for (lambda () (not (process-live-p first))) 10))
          (setq next (+test-lib--start libs "agent-panel" lock))
          (+test-lib--says next "waiting for melpazoid: another check runs: agent-workflow")
          (should-not (file-exists-p (format "%s.copies/%d" lock (process-id first))))
          (signal-process pid 'KILL)
          (+test-lib--passes next)
          (should (string-search "a check that ended without letting go held the lock: agent-workflow" (+test-lib--said next)))
          ;; Its library's lock: for that library's next check.
          (should (equal (+test-lib--left lock) (list (concat lock ".agent-workflow")))))
      (when (and pid (process-attributes pid)) (signal-process pid 'KILL))
      (+test-lib--end (delq nil (list first next))))))

;; ====== LIB-CHECK'S TESTS IN DOCKER ======

(defun +test-lib--dockered (libs)
  "LIBS's agent-workflow's `make test' run through a stand-in
scripts/test-docker.sh, which says DOCKER_SAYS, as the libraries' own does,
and notes its variables in docker.log. compile and alone run through it on a
copy of the checkout when it says it's in Docker, else in the checkout; noted
in containers.log. compile compiles its files and its tests' (*.el)."
  (let ((dir (concat libs "agent-workflow/")))
    (+test-lib--write (concat dir "scripts/test-docker.sh")
                      "#!/bin/sh
case $1 in
  */lib-compile.sh)
    echo \"test-docker.sh: $DOCKER_SAYS\" >&2
    echo \"$*\" >>containers.log
    if [ -n \"$DOCKER_SLEEPS\" ]; then
      trap 'echo removed >>containers.log; exit 130' TERM
      sleep 60 & wait
    fi
    case $DOCKER_SAYS in
      'in Docker'*)
        copy=$(mktemp -d)
        cp -Rp . \"$copy\" && cd \"$copy\" || exit 125
        TESTS_OUT=$copy \"$@\"
        status=$?
        rm -rf \"$copy\"
        exit $status ;;
    esac
    exec \"$@\" ;;
esac
echo \"TESTS_ON=$TESTS_ON TEST_TIMES=$TEST_TIMES EMACS=$1\" >>docker.log
[ -z \"$DOCKER_SAYS\" ] || echo \"test-docker.sh: $DOCKER_SAYS\" >&2
echo 'test-docker.sh: in Docker (a-test-s-own; x)'
" #o755)
    (+test-lib--write (concat dir "Makefile")
                      (thread-last
                        +test-lib--makefile
                        (string-replace "\ntest:\n" "\ntest:\n\t@scripts/test-docker.sh $(EMACS)\n")
                        (string-replace "deps compile lint:\n" "compile:
\t@$(ASKED)
\t@$(EMACS) -Q --batch --eval '(setq load-prefer-newer t)' $(LOAD_PATH) \\
\t  --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile $(ELS) $(wildcard tests/*.el)

deps lint:\n")))
    (+test-lib--write (concat dir "tests/agent-workflow-extra-tests.el")
                      ";;; agent-workflow-extra-tests.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-extra-tests)\n")))

(defun +test-lib--system (libs name)
  "PATH with a `uname' before the others that says NAME for -s."
  (let ((bin (concat libs "bin-" name)))
    (+test-lib--write (concat bin "/uname")
                      (format "#!/bin/sh\n[ \"$*\" = -s ] && echo %s || exec /usr/bin/env -i PATH=/usr/bin:/bin uname \"$@\"\n" name)
                      #o755)
    (concat "PATH=" bin path-separator (getenv "PATH"))))

(defconst +test-lib--in-docker "DOCKER_SAYS=in Docker (an-image:1; TESTS_ON=local: on the Mac)")

(ert-deftest lib-scripts/tests-in-docker ()
  "On a Mac, the tests in Docker, a full check's and a quick one's, of the
working copy and of an agent's worktree: where, said as the check starts and
once they ended, whatever a test prints; given the file of their times.
LIB_CHECK_ON=local: in Docker too. A test failing there: a check that failed."
  (let* ((libs (+test-lib--libs))
         (mac (+test-lib--system libs "Darwin"))
         (ran "\n  • test ran in Docker, on this machine (an-image:1)\n"))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (let ((mine (+test-lib--worktree libs "agent-workflow"))
          (times (concat libs "times")))
      (dolist (who (list nil (+test-lib--agent libs)))
        (dolist (how '(nil ("LIB_CHECK_ON=local") ("--quick" "extra")))
          (let ((run (apply #'+test-lib--check libs mac +test-lib--in-docker (concat "LIB_CHECK_TIMES=" times)
                            (append how who))))
            (should (eql (car run) 0))
            (should (string-search ran (cdr run)))
            (unless (member "--quick" how)
              (should (string-search "test: on this machine, in Docker if it's running (" (cdr run))))
            (let ((log (expand-file-name "docker.log" (if who mine (concat libs "agent-workflow")))))
              (should (equal (with-temp-buffer (insert-file-contents log) (buffer-string))
                             (format "TESTS_ON= TEST_TIMES=%s/agent-workflow EMACS=%s\n" times +test-lib--emacs)))
              (delete-file log))))))
    (let ((run (+test-lib--check libs mac +test-lib--in-docker "--from" "test" "FAIL_AT=test")))
      (should (eql (car run) 1))
      (should (string-match-p "✖ test (.*\n  • test ran in Docker, on this machine (an-image:1)\n" (cdr run)))
      (should (string-search "lib-check.sh: agent-workflow: test failed" (cdr run))))))

(ert-deftest lib-scripts/tests-on-the-mac-itself ()
  "Docker not running: said, the tests' result counting as usual, a pass
recorded, a failure a check that failed. TESTS_ON=local, a library without
scripts/test-docker.sh, Linux: on this machine, Docker not spoken of."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow"))
         (mac (+test-lib--system libs "Darwin"))
         (off "DOCKER_SAYS=Docker isn't running: the tests run on the Mac")
         (said "\n  ⚠ test ran on the Mac itself, not in Docker: Docker isn't running\n"))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (let ((commit (+test-lib--git dir "rev-parse" "HEAD")))
      (let ((run (+test-lib--check libs mac off)))
        (should (eql (car run) 0))
        (should (string-search said (cdr run)))
        (should (+test-lib--stamp libs commit "passed")))
      (let ((run (+test-lib--check libs mac off "--quick" "extra")))
        (should (eql (car run) 0))
        (should (string-search said (cdr run))))
      (let ((run (+test-lib--check libs mac off "--from" "test" "FAIL_AT=test")))
        (should (eql (car run) 1))
        (should (string-search said (cdr run)))
        (should-not (+test-lib--stamp libs commit "passed"))))
    (pcase-dolist (`(,args . ,ran) `(((,mac "TESTS_ON=local") . "test ran on this machine (TESTS_ON=local)\n")
                                     ((,(+test-lib--system libs "Linux")) . "test ran on this machine\n")))
      (let ((run (apply #'+test-lib--check libs "--from" "test" args)))
        (should (eql (car run) 0))
        (should (string-search "test: on this machine (" (cdr run)))
        (should (string-search ran (cdr run)))
        (should-not (string-search "in Docker" (cdr run)))))
    (delete-file (concat dir "/scripts/test-docker.sh"))
    (+test-lib--write (concat dir "/Makefile") +test-lib--makefile)
    (let ((run (+test-lib--check libs mac "--from" "test")))
      (should (eql (car run) 0))
      (should (string-search "test ran on this machine\n" (cdr run)))
      (should-not (string-search "in Docker" (cdr run))))))

(ert-deftest lib-scripts/a-remote-machine-before-docker ()
  "A machine labelled heavy listed, on a Mac with Docker: the tests run
there, directly."
  (let ((libs (+test-lib--libs)))
    (+test-lib--dockered libs)
    (+test-lib--link-ui libs)
    (let ((run (+test-lib--check libs "--from" "test" (+test-lib--system libs "Darwin")
                                 (+test-lib--remote libs +test-lib--heavy))))
      (should (eql (car run) 0))
      (should (string-search "test: on a remote machine labelled heavy" (cdr run)))
      (should (string-match-p "\n  • test ran on [^ \n]+ (" (cdr run)))
      (should-not (string-search "in Docker" (cdr run)))
      (should (string-prefix-p "TESTS_ON=local "
                               (with-temp-buffer
                                 (insert-file-contents (concat libs "agent-workflow/docker.log"))
                                 (buffer-string)))))))

;; compile and alone, there too.

(defun +test-lib--containers (libs)
  "What the stand-in test-docker.sh ran compile and alone with, in order,
what follows the -- alone; forgotten then."
  (let ((log (concat libs "agent-workflow/containers.log")))
    (when (file-exists-p log)
      (prog1 (mapcar (lambda (line) (cadr (split-string line " -- ")))
                     (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))
        (delete-file log)))))

(defun +test-lib--elc (libs)
  "The .elc in agent-workflow of LIBS, its tests' too, sorted."
  (let ((default-directory (concat libs "agent-workflow/")))
    (append (file-expand-wildcards "*.elc") (file-expand-wildcards "tests/*.elc"))))

(defconst +test-lib--all-elc
  '("agent-workflow-extra.elc" "agent-workflow.elc" "tests/agent-workflow-extra-tests.elc"))

(ert-deftest lib-scripts/compiled-in-docker ()
  "On a Mac, compile and alone in Docker, a full check's and a quick one's:
where, said once each ended. The .elc made there are in the checkout after,
older than a file saved meanwhile; another file's left. A quick one's at a low
priority there too, and this shell's TESTS_OUT not taken for the container's."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (mac (+test-lib--system libs "Darwin")))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (+test-lib--write (concat dir "agent-workflow-autoloads.elc") "mine\n")
    (dolist (how '(nil ("--quick" "extra")))
      (mapc (lambda (file) (delete-file (concat dir file))) +test-lib--all-elc)
      (let* ((began (current-time))
             (run (apply #'+test-lib--check libs mac +test-lib--in-docker how)))
        (should (eql (car run) 0))
        (dolist (check '("compile" "alone"))
          (should (string-match-p (format "✔ %s ([0-9]+ s)\n  • %s ran in Docker, on this machine (an-image:1)\n" check check)
                                  (cdr run))))
        (should-not (string-search "lint ran" (cdr run)))
        (should (equal (+test-lib--elc libs) (cons "agent-workflow-autoloads.elc" +test-lib--all-elc)))
        (should (equal (with-temp-buffer (insert-file-contents (concat dir "agent-workflow-autoloads.elc")) (buffer-string))
                       "mine\n"))
        (dolist (file +test-lib--all-elc)
          (should (file-newer-than-file-p (concat dir file) (concat dir (string-remove-suffix "c" file))))
          (should (time-less-p (time-subtract began 2)
                               (file-attribute-modification-time (file-attributes (concat dir file))))))
        (pcase-let ((`(,compile ,alone . ,more) (+test-lib--containers libs))
                    (nice (if how "--nice 10 " "")))
          (should (string-prefix-p (concat nice "compile EMACS=") compile))
          (should (equal alone (concat nice "alone agent-workflow.el agent-workflow-extra.el")))
          (should-not more))))
    (let ((run (+test-lib--check libs mac "TESTS_OUT=/tmp" "--from" "compile"
                                 "DOCKER_SAYS=Docker isn't running: the tests run on the Mac")))
      (should (eql (car run) 0))
      (should (file-exists-p (concat dir "agent-workflow-autoloads.elc"))))))

(ert-deftest lib-scripts/compiled-on-the-mac-itself ()
  "Docker not running, TESTS_ON=local, a library without
scripts/test-docker.sh: compile and alone on the Mac, said and why, the check
counting. On Linux: here, nothing said."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (mac (+test-lib--system libs "Darwin"))
         (check (lambda (said &rest args)
                  (mapc (lambda (file) (delete-file (concat dir file))) +test-lib--all-elc)
                  (let ((run (apply #'+test-lib--check libs args)))
                    (should (eql (car run) 0))
                    (should (equal (+test-lib--elc libs) +test-lib--all-elc))
                    (dolist (check '("compile" "alone"))
                      (if said
                          (should (string-search (format "\n  %s\n" (format said check)) (cdr run)))
                        (should-not (string-search (concat check " ran") (cdr run)))))))))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (funcall check "⚠ %s ran on the Mac itself, not in Docker: Docker isn't running" mac
             "DOCKER_SAYS=Docker isn't running: the tests run on the Mac")
    (should (+test-lib--stamp libs (+test-lib--git dir "rev-parse" "HEAD") "passed"))
    (should (length= (+test-lib--containers libs) 2))
    (funcall check "• %s ran on the Mac itself (TESTS_ON=local)" mac "TESTS_ON=local" "--quick" "extra")
    (funcall check nil (+test-lib--system libs "Linux"))
    (+test-lib--write (concat dir "Makefile")
                      (string-replace "\t@scripts/test-docker.sh $(EMACS)\n" ""
                                      (with-temp-buffer (insert-file-contents (concat dir "Makefile")) (buffer-string))))
    (delete-file (concat dir "scripts/test-docker.sh"))
    (funcall check "• %s ran on the Mac itself (agent-workflow has no scripts/test-docker.sh)" mac)
    (should-not (+test-lib--containers libs))))

(ert-deftest lib-scripts/failing-in-docker ()
  "In the container as on the Mac: a warning in a file of the package or of
the tests fails compile, its message shown, no .elc of it left, the others'
there. A function whose declare-function is missing fails alone, though the
source of a file it requires loads the function's, only to compile."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (mac (+test-lib--system libs "Darwin")))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (dolist (file '("agent-workflow-extra.el" "tests/agent-workflow-extra-tests.el"))
      (let ((text (with-temp-buffer (insert-file-contents (concat dir file)) (buffer-string))))
        (should (eql (car (+test-lib--check libs mac +test-lib--in-docker "--quick")) 0))
        (+test-lib--write (concat dir file) (concat text "(defun agent-workflow-bad () (test-lib-undefined))\n"))
        (dolist (how '(nil ("--quick")))
          (let ((run (apply #'+test-lib--check libs mac +test-lib--in-docker how)))
            (should (eql (car run) 1))
            (should (string-match-p "✖ compile .*\n  • compile ran in Docker" (cdr run)))
            (should (string-match-p "^    .*test-lib-undefined.*not known to be defined" (cdr run)))
            (should (equal (+test-lib--elc libs) (remove (concat file "c") +test-lib--all-elc)))))
        (+test-lib--write (concat dir file) text)))
    ;; agent-workflow requires, to compile alone, the file with the function.
    (+test-lib--write (concat dir "agent-workflow-extra.el")
                      ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(require 'agent-workflow)\n(defun agent-workflow-extra () (agent-workflow-last))\n(provide 'agent-workflow-extra)\n")
    (+test-lib--write (concat dir "agent-workflow-last.el")
                      ";;; agent-workflow-last.el --- x  -*- lexical-binding: t; -*-\n(defun agent-workflow-last () 1)\n(provide 'agent-workflow-last)\n")
    (+test-lib--write (concat dir "agent-workflow.el")
                      ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-\n(eval-when-compile (require 'agent-workflow-last))\n(provide 'agent-workflow)\n")
    (dolist (where (list +test-lib--in-docker "TESTS_ON=local"))
      (mapc #'delete-file (file-expand-wildcards (concat dir "*.elc")))
      ;; Not a warning when compiled with the others, the source loaded.
      (let ((run (+test-lib--check libs mac where)))
        (should (eql (car run) 1))
        (should (string-match-p "✔ compile " (cdr run)))
        (should (string-match-p "✖ alone " (cdr run)))
        (should (string-match-p "^    .*agent-workflow-last.*not known to be defined" (cdr run)))))))

;; Docker asked for: --docker, TESTS_ON=docker.

(defun +test-lib--asking (libs system &optional docker)
  "The environment of a check of LIBS on SYSTEM that may ask for Docker: a
plain `emacs', as the container's is, and a docker that answers by DOCKER (sh;
default: it's running)."
  (let ((path (+test-lib--system libs system)))
    (+test-lib--write (concat libs "bin-" system "/docker") (concat "#!/bin/sh\n" (or docker "exit 0") "\n") #o755)
    (+test-lib--write (concat libs "bin-" system "/emacs")
                      (format "#!/bin/sh\nexec %s \"$@\"\n" (shell-quote-argument +test-lib--emacs)) #o755)
    (list path "EMACS=emacs")))

(ert-deftest lib-scripts/docker-asked-for ()
  "--docker, and TESTS_ON=docker: compile, alone and test in Docker, on a Mac
and on Linux, a full check's and a quick one's, said; lint isn't. Without
either, Linux's are as they were: here."
  (let* ((libs (+test-lib--libs))
         (says "DOCKER_SAYS=in Docker (an-image:1)")
         (log (concat libs "agent-workflow/docker.log")))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (pcase-dolist (`(,system . ,how) '(("Linux" "--docker") ("Linux" "TESTS_ON=docker") ("Linux" "--docker" "TESTS_ON=docker")
                                       ("Linux" "--docker" "--quick" "extra") ("Darwin" "--docker")
                                       ("Darwin" "--quick" "extra" "TESTS_ON=docker")))
      (ert-info ((format "%s %s" system how))
        (let ((run (apply #'+test-lib--check libs says (append how (+test-lib--asking libs system)))))
          (should (equal (cons 0 (cdr run)) run))
          (dolist (check '("compile" "alone" "test"))
            (should (string-search (format "\n  • %s ran in Docker, on this machine (an-image:1)\n" check) (cdr run))))
          (should-not (string-search "lint ran" (cdr run)))
          (unless (member "--quick" how)
            (should (string-search "test: on this machine, in Docker (" (cdr run))))
          (should (length= (+test-lib--containers libs) 2))
          (should (string-prefix-p "TESTS_ON=docker "
                                   (with-temp-buffer (insert-file-contents log) (buffer-string))))
          (delete-file log))))
    (let ((run (apply #'+test-lib--check libs "--quick" "extra" (+test-lib--asking libs "Linux"))))
      (should (eql (car run) 0))
      (should-not (string-search "in Docker" (cdr run)))
      (should-not (+test-lib--containers libs)))))

(ert-deftest lib-scripts/docker-asked-for-refused ()
  "Docker asked for where no test could run in it: 2, said why, before the
first check, what passed on the commit kept. Docker not running or not
installed, a library without scripts/test-docker.sh, an EMACS of your own,
TESTS_ON=local beside it. Another TESTS_ON: refused too."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (refused (lambda (why &rest args)
                    (ert-info (why)
                      (let ((run (apply #'+test-lib--check libs args)))
                        (should (eql (car run) 2))
                        (should (string-search why (cdr run)))
                        (should-not (+test-lib--calls libs)))))))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (let ((commit (+test-lib--git dir "rev-parse" "HEAD")))
      (should (eql (car (apply #'+test-lib--check libs "DOCKER_SAYS=in Docker (an-image:1)" "--docker"
                               (+test-lib--asking libs "Linux")))
                   0))
      (delete-file (concat dir "calls.log"))
      (dolist (how '(("--docker") ("TESTS_ON=docker") ("--docker" "--quick" "extra")))
        (apply refused "Docker asked for (--docker, TESTS_ON=docker), but Docker isn't running: no check is run"
               (append how (+test-lib--asking libs "Linux" "exit 1"))))
      (should (+test-lib--stamp libs commit "passed")))
    (pcase-let ((`(,_ . ,env) (+test-lib--asking libs "Darwin"))
                (bin (concat libs "bin-Darwin/")))
      ;; A PATH with no docker, wherever this machine has its own.
      (delete-file (concat bin "docker"))
      (dolist (program '("bash" "git" "make" "sed" "dirname" "basename" "mkdir" "cat" "rm" "env"))
        (make-symbolic-link (executable-find program) (concat bin program) t))
      (apply refused "but Docker isn't installed: no check is run" "--docker" (concat "PATH=" bin) env))
    (let ((env (+test-lib--asking libs "Darwin")))
      (apply refused "but EMACS=/opt/emacs, and the container has its own Emacs" "--docker" "EMACS=/opt/emacs" env)
      (apply refused "--docker with TESTS_ON=local: one or the other" "--docker" "TESTS_ON=local" env)
      (apply refused "TESTS_ON=mars: local, docker, or not set" "TESTS_ON=mars" env)
      (delete-file (concat dir "scripts/test-docker.sh"))
      (apply refused "but agent-workflow has no scripts/test-docker.sh" "--docker" env)
      ;; Nothing is checked: its dependencies are linked all the same.
      (should (eql (car (apply #'+test-lib--check libs "--docker" "--link-deps" env)) 0)))))

(ert-deftest lib-scripts/docker-asked-for-on-a-remote-machine ()
  "A machine labelled heavy, Docker asked for: test in Docker there, said;
compile and alone in Docker here. A test failing there: a check that failed.
No Docker there: the machine's failure, 3, what passed on the commit kept."
  (let* ((libs (+test-lib--libs))
         (dir (concat libs "agent-workflow/"))
         (env (cons (+test-lib--remote libs +test-lib--heavy) (+test-lib--asking libs "Darwin")))
         (in-docker "DOCKER_SAYS=in Docker (an-image:1)"))
    (+test-lib--dockered libs)
    (+test-lib--github libs "agent-workflow")
    (+test-lib--link-ui libs)
    (let ((run (apply #'+test-lib--check libs "--docker" in-docker env))
          (commit (+test-lib--git dir "rev-parse" "HEAD")))
      (should (equal (cons 0 (cdr run)) run))
      (should (string-search "test: on a remote machine labelled heavy (buildbox, farm), in its Docker, not here" (cdr run)))
      (should (string-match-p "\n  • test ran on [^ \n]+ (.*), in Docker (an-image:1)\n" (cdr run)))
      (should (string-search "\n  • compile ran in Docker, on this machine (an-image:1)\n" (cdr run)))
      (should (string-prefix-p "TESTS_ON=docker "
                               (with-temp-buffer (insert-file-contents (concat dir "docker.log")) (buffer-string))))
      (let ((run (apply #'+test-lib--check libs "--docker" "--from" "test" "FAIL_AT=test"
                        "DOCKER_SAYS=Docker isn't running, and TESTS_ON=docker asks for it: no test is run" env)))
        (should (eql (car run) 3))
        (should (string-search "Docker isn't running, and TESTS_ON=docker asks for it" (cdr run)))
        (should (+test-lib--stamp libs commit "passed")))
      (let ((run (apply #'+test-lib--check libs "--docker" "--from" "test" "FAIL_AT=test" in-docker env)))
        (should (eql (car run) 1))
        (should (string-match-p "✖ test (.*\n  • test ran on .*, in Docker (an-image:1)\n" (cdr run)))
        (should-not (+test-lib--stamp libs commit "passed"))))))

(ert-deftest lib-scripts/a-container-stopped-with-the-run ()
  "The run stopped (TERM) while compile runs in its container: its
test-docker.sh is told at once, which removes it, and the lock let go."
  (pcase-let* ((libs (+test-lib--libs))
               (lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
               (log (concat libs "agent-workflow/containers.log"))
               (says (lambda () (if (file-exists-p log)
                                    (with-temp-buffer (insert-file-contents log) (buffer-string))
                                  "")))
               (`(,env . ,arguments) (+test-lib--split (+test-lib--check-args
                                                       libs (list (concat "LIB_CHECK_LOCK=" lock) "--from" "compile"
                                                                  (+test-lib--system libs "Darwin")
                                                                  +test-lib--in-docker "DOCKER_SLEEPS=1"))))
               (process nil))
    (+test-lib--dockered libs)
    (setq process (let ((process-environment (+test-lib--environment env)))
                    (make-process :name "lib-check" :connection-type 'pipe
                                  :command (append (list "bash" +test-lib--check) arguments))))
    (unwind-protect
        (progn
          (should (+test-wait-for (lambda () (string-search "compile EMACS=" (funcall says))) 30))
          (signal-process process 'TERM)
          (should (+test-wait-for (lambda () (not (process-live-p process))) 10))
          (should (eql (process-exit-status process) 130))
          (should (+test-wait-for (lambda () (string-suffix-p "removed\n" (funcall says))) 5))
          (should-not (file-exists-p lock)))
      (when (process-live-p process) (delete-process process)))))

;; ====== LIB-RELOAD ======

(defun +test-lib--build (libs)
  "A straight build folder of agent-workflow in LIBS, as straight made it
from its working copy: its files linked; and a link to a file gone, its
.elc beside it. The folder."
  (let ((build (expand-file-name "straight/build-31.1/agent-workflow/" libs))
        (dir (expand-file-name "agent-workflow/" libs)))
    (make-directory build t)
    (dolist (file '("agent-workflow.el" "agent-workflow-extra.el" "agent-workflow-parts.el"))
      (make-symbolic-link (expand-file-name file dir) (expand-file-name file build)))
    (make-symbolic-link (expand-file-name "agent-workflow-gone.el" dir) (expand-file-name "agent-workflow-gone.el" build))
    (+test-lib--write (expand-file-name "agent-workflow-gone.elc" build) "")
    (+test-lib--write (expand-file-name "packages.el" libs)
                      "(package! agent-workflow\n  :recipe (:local-repo \"~/dev/agent-workflow\" :files (:defaults \"bin\" \"skills\")))\n")
    build))

(defun +test-lib--client (libs build &optional reply emacs)
  "A stand-in emacsclient in LIBS: each form it's sent noted in forms.log;
its structs compared, not noted (STRUCTS those changed, default none);
where your Emacs has the library, BUILD's agent-workflow.elc and EMACS
\(default: this Emacs's program); a load's reply, REPLY (default: loaded).
No server with NO_SERVER set. Its file."
  (+test-lib--write (expand-file-name "emacsclient" libs)
                    (format "#!/bin/sh
[ -n \"$NO_SERVER\" ] && exit 1
case \"$2\" in *structs-changed*) printf '\"%%s\"\\n' \"$STRUCTS\"; exit ;; esac
printf '%%s\\n\\f\\n' \"$2\" >> %s
case \"$2\" in
  *locate-library*) printf '\"%%s|%%s\"\\n' %s %s ;;
  *) printf '\"%%s\"\\n' %s ;;
esac
"
                            (shell-quote-argument (expand-file-name "forms.log" libs))
                            (shell-quote-argument (expand-file-name "agent-workflow.elc" build))
                            (shell-quote-argument (or emacs +test-lib--emacs))
                            (shell-quote-argument (or reply "3 of its files in 0.01 s")))
                    #o755))

(defun +test-lib--forms (libs)
  "The forms the stand-in emacsclient was sent, in order."
  (let ((log (expand-file-name "forms.log" libs)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n\f\n" t))))

(defun +test-lib--reload (libs build &rest args)
  "lib-reload.sh on agent-workflow of LIBS, its Emacs the stand-in's
\(BUILD its build folder), ARGS added."
  (apply #'+test-lib--run +test-lib--reload "agent-workflow"
         (concat "AGENT_LIBS=" libs)
         (concat "PACKAGES=" libs "packages.el")
         (concat "EMACSCLIENT=" (or (seq-some (lambda (arg) (and (string-prefix-p "EMACSCLIENT=" arg) (substring arg 12)))
                                              args)
                                    (+test-lib--client libs build)))
         (seq-remove (lambda (arg) (string-prefix-p "EMACSCLIENT=" arg)) args)))

(ert-deftest lib-scripts/linked-compiled-loaded ()
  "A file new in the working copy linked, its skills/ too; a link to one
gone removed with its .elc; each file compiled there; the form loading it
sent: its name and build folder."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs)))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-new.el" libs)
                      ";;; agent-workflow-new.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-new)\n")
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-tests.el" libs) "(error \"a test file\")\n")
    (let ((run (+test-lib--reload libs build)))
      (should (eql (car run) 0))
      (should (equal (file-symlink-p (expand-file-name "agent-workflow-new.el" build))
                     (expand-file-name "agent-workflow/agent-workflow-new.el" libs)))
      (should (equal (file-symlink-p (expand-file-name "skills/agent-workflow/SKILL.md" build))
                     (expand-file-name "agent-workflow/skills/agent-workflow/SKILL.md" libs)))
      (should-not (file-exists-p (expand-file-name "agent-workflow-tests.el" build)))
      (should-not (file-symlink-p (expand-file-name "agent-workflow-gone.el" build)))
      (should-not (file-exists-p (expand-file-name "agent-workflow-gone.elc" build)))
      (dolist (file '("agent-workflow" "agent-workflow-extra" "agent-workflow-parts" "agent-workflow-new"))
        (should (file-exists-p (expand-file-name (concat file ".elc") build))))
      (should (string-match-p "linked agent-workflow-new\\.el" (cdr run)))
      (should (string-match-p "removed agent-workflow-gone\\.el" (cdr run)))
      (should (string-match-p "✔ 3 of its files in 0\\.01 s" (cdr run)))
      (let ((load (cadr (+test-lib--forms libs))))
        (should (string-search "(name \"agent-workflow\")" load))
        (should (string-search (format "(build \"%s\")" (directory-file-name (file-truename build))) load))))))

(ert-deftest lib-scripts/its-load-form ()
  "The form sent: the library's files loaded, those loaded only, in its
-parts.el's order (a new one with the file requiring it); its caches
emptied; what it said."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (dir (expand-file-name "agent-workflow/" libs)))
    (+test-lib--write (expand-file-name "agent-workflow-extra.el" dir)
                      "(defvar +test-lib--order nil)\n(push 'extra +test-lib--order)\n(defun agent-workflow-extra () 'new)\n(provide 'agent-workflow-extra)\n")
    (+test-lib--write (expand-file-name "agent-workflow.el" dir)
                      "(defvar +test-lib--order nil)\n(push 'main +test-lib--order)\n(provide 'agent-workflow)\n")
    (should (eql (car (+test-lib--reload libs build)) 0))
    (let ((form (car (read-from-string (cadr (+test-lib--forms libs)))))
          (cache (make-hash-table :test #'equal)))
      (defvar +test-lib--order nil)
      (setq +test-lib--order nil)
      (puthash "x" 1 cache)
      (set 'agent-workflow--test-cache cache)
      (unwind-protect
          (progn
            ;; Loaded here: the main file and extra; parts not.
            (provide 'agent-workflow)
            (provide 'agent-workflow-extra)
            (should (string-match-p "\\`2 of its files in [0-9.]+ s||||\\'" (eval form t)))
            (should (equal +test-lib--order '(extra main)))
            (should (eq (agent-workflow-extra) 'new))
            (should-not (featurep 'agent-workflow-parts))
            (should (zerop (hash-table-count cache))))
        (setq features (seq-remove (lambda (feature) (string-prefix-p "agent-workflow" (symbol-name feature)))
                                   features))
        (makunbound 'agent-workflow--test-cache)))))

(ert-deftest lib-scripts/files-loaded-on-use ()
  "A file of the library its -parts.el doesn't require, loaded on first
use (agent-ui's types): reloaded once your Emacs has it, after the parts'
files, counted, a variable of it whose default changed set again. One not
used yet, and its autoloads (straight's, in the build folder): left
unloaded."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (main ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-
\(defvar +test-lib--order nil)
\(push 'main +test-lib--order)
\(provide 'agent-workflow)
")
         (type (lambda (version)
                 (format ";;; agent-workflow-type.el --- x  -*- lexical-binding: t; -*-
\(defvar +test-lib--order nil)
\(push 'type +test-lib--order)
\(defvar agent-workflow-type-table '(%s))
\(defun agent-workflow-type () '%s)
\(provide 'agent-workflow-type)
" version version))))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-unused.el" libs)
                      ";;; agent-workflow-unused.el --- x  -*- lexical-binding: t; -*-
\(defvar +test-lib--order nil)
\(push 'unused +test-lib--order)
\(provide 'agent-workflow-unused)
")
    (+test-lib--write (expand-file-name "agent-workflow-autoloads.el" build)
                      "(defvar +test-lib--order nil)\n(push 'autoloads +test-lib--order)\n(provide 'agent-workflow-autoloads)\n")
    (defvar +test-lib--order nil)
    (unwind-protect
        (progn
          (+test-lib--as-loaded libs build `(("agent-workflow.el" . ,main)
                                             ("agent-workflow-type.el" . ,(funcall type 'old))))
          (should (eq (agent-workflow-type) 'old))
          (provide 'agent-workflow-autoloads)
          (setq +test-lib--order nil)
          (should (string-match-p
                   "\\`2 of its files in [0-9.]+ s|agent-workflow-type-table|||\\'"
                   (+test-lib--reloaded libs build `(("agent-workflow-type.el" . ,(funcall type 'new))))))
          (should (equal +test-lib--order '(type main)))
          (should (eq (agent-workflow-type) 'new))
          (should (equal agent-workflow-type-table '(new)))
          (should-not (featurep 'agent-workflow-unused)))
      (fmakunbound 'agent-workflow-type)
      (makunbound 'agent-workflow-type-table)
      (setplist 'agent-workflow-type-table nil)
      (+test-lib--forget))))

(defconst +test-lib--variables
  '(agent-workflow-test-table agent-workflow-test-option agent-workflow-test-mine
    agent-workflow-test-set agent-workflow--test-runs agent-workflow--test-crews
    agent-workflow-test-local agent-workflow-test-same)
  "The stand-in library's variables, in `lib-scripts/changed-defaults'.")

(defun +test-lib--main (table option mine set runs local)
  "The stand-in agent-workflow.el, its variables' defaults these: a
table, an option, an option you customize, one this config sets, its
runs; a buffer-local one; its crews (a hash table), and one unchanged."
  (format ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-
\(defvar agent-workflow-test-table '%S)
\(defcustom agent-workflow-test-option '%S \"x\" :type 'sexp :group 'agent-workflow-test)
\(defcustom agent-workflow-test-mine '%S \"x\" :type 'sexp :group 'agent-workflow-test)
\(defvar agent-workflow-test-set '%S)
\(defvar agent-workflow--test-runs '%S)
\(defvar agent-workflow--test-crews (make-hash-table :test #'equal))
\(defvar-local agent-workflow-test-local '%S)
\(defvar agent-workflow-test-same 'same)
\(defun agent-workflow--other () 1)
\(provide 'agent-workflow)
" table option mine set runs local))

(defun +test-lib--as-loaded (libs build files)
  "FILES ((NAME . TEXT) each, NAME in agent-workflow/ of LIBS) written,
reloaded (BUILD its build folder, compiled there), then loaded here as
your Emacs loaded them, in their order."
  (pcase-dolist (`(,file . ,text) files)
    (+test-lib--write (expand-file-name (concat "agent-workflow/" file) libs) text))
  (should (eql (car (+test-lib--reload libs build)) 0))
  (pcase-dolist (`(,file . ,_) files)
    (load (expand-file-name (file-name-sans-extension file) build) nil t)))

(defun +test-lib--reloaded (libs build files)
  "FILES ((NAME . TEXT) each) written as `+test-lib--as-loaded', then
reloaded: the form sent evaluated here, what it said."
  (pcase-dolist (`(,file . ,text) files)
    (+test-lib--write (expand-file-name (concat "agent-workflow/" file) libs) text))
  (delete-file (expand-file-name "forms.log" libs))
  (let ((run (+test-lib--reload libs build)))
    (should (eql (car run) 0))
    (should-not (string-match-p "not compared" (cdr run)))
    (eval (car (read-from-string (cadr (+test-lib--forms libs)))) t)))

(defconst +test-lib--faces
  '(agent-workflow-test-face agent-workflow-test-custom-face agent-workflow-test-themed-face
    agent-workflow-test-attr-face agent-workflow-test-same-face agent-workflow-extra-face)
  "The stand-in library's faces, in `lib-scripts/changed-faces' and
`lib-scripts/changed-defaults-as-each-file-loads'.")

(defun +test-lib--forget ()
  "The stand-in library gone from here: its features, its variables, its
faces' specs (a face stays defined)."
  (setq features (seq-remove (lambda (feature) (string-prefix-p "agent-workflow" (symbol-name feature)))
                             features))
  (dolist (variable (append +test-lib--variables '(agent-workflow-extra-table agent-workflow--seen)))
    (makunbound variable)
    (setplist variable nil))
  (put 'user 'theme-settings (seq-remove (lambda (setting) (memq (nth 1 setting) +test-lib--faces))
                                         (get 'user 'theme-settings)))
  (dolist (face +test-lib--faces)
    (dolist (prop '(face-defface-spec theme-face saved-face customized-face face-override-spec face-modified))
      (put face prop nil))))

(ert-deftest lib-scripts/changed-defaults ()
  "Its variables whose default changed, their values still those their
load gave them: set again to their new ones (a buffer-local one's default
only), named in what it says. One customized (to its old default even),
one set since it was loaded (this config's, the library's runs), its
crews (a hash table), one unchanged: left as they are, the first ones
named kept."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (buffer (generate-new-buffer " *lib-scripts*"))
         crews)
    (unwind-protect
        (progn
          (+test-lib--as-loaded libs build `(("agent-workflow.el" . ,(+test-lib--main '((a . 1)) 'old 'old 'old nil 'old))))
          (should (equal agent-workflow-test-table '((a . 1))))
          (customize-set-variable 'agent-workflow-test-mine 'old)
          (setq agent-workflow-test-set 'mine
                agent-workflow--test-runs '(run-1)
                crews agent-workflow--test-crews)
          (puthash "crew" 'running crews)
          (with-current-buffer buffer
            (setq agent-workflow-test-local 'buffer-s))
          (should (string-match-p
                   "\\`1 of its files in [0-9.]+ s|agent-workflow-test-local agent-workflow-test-option agent-workflow-test-table|agent-workflow--test-runs agent-workflow-test-mine agent-workflow-test-set||\\'"
                   (+test-lib--reloaded libs build `(("agent-workflow.el" . ,(+test-lib--main '((a . 1) (b . 2)) 'new 'new 'new '(none) 'new))))))
          (should (equal agent-workflow-test-table '((a . 1) (b . 2))))
          (should (eq agent-workflow-test-option 'new))
          (should (eq agent-workflow-test-mine 'old))
          (should (eq agent-workflow-test-set 'mine))
          (should (equal agent-workflow--test-runs '(run-1)))
          (should (eq agent-workflow--test-crews crews))
          (should (eq (gethash "crew" crews) 'running))
          (should (eq (default-value 'agent-workflow-test-local) 'new))
          (should (eq (buffer-local-value 'agent-workflow-test-local buffer) 'buffer-s))
          (should (eq agent-workflow-test-same 'same)))
      (kill-buffer buffer)
      (+test-lib--forget))))

(ert-deftest lib-scripts/changed-defaults-noted-before ()
  "--note FILE: what its compiled files give written there, nothing linked,
compiled nor loaded. Its files compiled since (doom sync), --noted FILE
tells by it which default changed; without it, or with FILE empty, it isn't
told (the last: said)."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (noted (expand-file-name "noted" libs))
         (main (lambda (table) (+test-lib--main table 'old 'old 'old nil 'old)))
         (sent (lambda (&rest args)
                 (delete-file (expand-file-name "forms.log" libs))
                 (let ((run (apply #'+test-lib--reload libs build args)))
                   (should (eql (car run) 0))
                   (cons (cdr run) (cadr (+test-lib--forms libs)))))))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow.el" libs) (funcall main '(a)))
    (funcall sent)
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow.el" libs) (funcall main '(a b)))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-new.el" libs) "(provide 'agent-workflow-new)\n")
    (should-not (cdr (funcall sent "--note" noted)))
    (should-not (file-symlink-p (expand-file-name "agent-workflow-new.el" build)))
    ;; What doom sync does.
    (should (eql 0 (call-process +test-lib--emacs nil nil nil "-Q" "--batch" "-L" build "-f" "batch-byte-compile"
                                 (expand-file-name "agent-workflow.el" build))))
    (let ((changed "(agent-workflow-test-table agent-workflow (a) (a b))"))
      (should (string-search changed (cdr (funcall sent "--noted" noted))))
      (should-not (string-search changed (cdr (funcall sent)))))
    (+test-lib--write noted "")
    (should (string-search "not compared, none set again" (car (funcall sent "--noted" noted))))
    (let ((run (+test-lib--reload libs build "--note")))
      (should (eql (car run) 2)))))

(ert-deftest lib-scripts/changed-defaults-as-each-file-loads ()
  "A variable whose default changed is emptied as its own file loads: a
file loaded before it still reads it. Its file's load failing first: the
variable as it was, a face of it whose spec changed too."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         ;; The main file reads extra's table as it loads.
         (main ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-
\(require 'agent-workflow-extra)
\(defvar agent-workflow--seen nil)
\(setq agent-workflow--seen (length agent-workflow-extra-table))
\(provide 'agent-workflow)
")
         (extra (lambda (table color &optional fail)
                  (format ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-
%s(defvar agent-workflow-extra-table '%S)
\(defface agent-workflow-extra-face '((t :foreground %S)) \"x\")
\(provide 'agent-workflow-extra)
" (if fail "(when (boundp '+test-lib--fail) (error \"boom\"))\n" "") table color))))
    (unwind-protect
        (progn
          (+test-lib--as-loaded libs build `(("agent-workflow-extra.el" . ,(funcall extra '(a) "red"))
                                             ("agent-workflow.el" . ,main)))
          (should (eql agent-workflow--seen 1))
          ;; Reloaded in its parts' order: the main file, then extra.
          (should (string-match-p
                   "\\`2 of its files in [0-9.]+ s|agent-workflow-extra-table||agent-workflow-extra-face|\\'"
                   (+test-lib--reloaded libs build `(("agent-workflow-extra.el" . ,(funcall extra '(a b) "blue"))))))
          (should (eql agent-workflow--seen 1))
          (should (equal agent-workflow-extra-table '(a b)))
          (should (equal (face-attribute 'agent-workflow-extra-face :foreground) "blue"))
          ;; A load failing (here, not in a fresh Emacs) after they were emptied.
          (defvar +test-lib--fail t)
          (should (equal (+test-lib--reloaded libs build `(("agent-workflow-extra.el" . ,(funcall extra '(a b c) "green" t))))
                         "error: boom"))
          (should (equal agent-workflow-extra-table '(a b)))
          (should (equal (get 'agent-workflow-extra-face 'face-defface-spec) '((t :foreground "blue"))))
          (should (equal (face-attribute 'agent-workflow-extra-face :foreground) "blue")))
      (makunbound '+test-lib--fail)
      (+test-lib--forget))))

(defun +test-lib--with-faces (color)
  "The stand-in agent-workflow.el, its faces' foreground COLOR: one left
as it is, one you customize, one a theme sets, one set with
`set-face-attribute'; and one unchanged."
  (format ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-
\(defface agent-workflow-test-face '((t :foreground %S)) \"x\" :group 'agent-workflow-test)
\(defface agent-workflow-test-custom-face '((t :foreground %S)) \"x\")
\(defface agent-workflow-test-themed-face '((t :foreground %S)) \"x\")
\(defface agent-workflow-test-attr-face '((t :foreground %S)) \"x\")
\(defface agent-workflow-test-same-face '((t :foreground \"red\")) \"x\")
\(provide 'agent-workflow)
" color color color color))

(ert-deftest lib-scripts/changed-faces ()
  "Its faces whose defface's spec changed: set again to their new spec, as
eval-defun does, named. One customized (this config's custom-set-faces!),
one a theme sets, one set with `set-face-attribute': kept as they are,
named kept. One unchanged: left as it is."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs)))
    (unwind-protect
        (progn
          (+test-lib--as-loaded libs build `(("agent-workflow.el" . ,(+test-lib--with-faces "red"))))
          (should (equal (face-attribute 'agent-workflow-test-face :foreground) "red"))
          ;; What custom-set-faces! does: a face of the user theme.
          (custom-theme-set-faces 'user '(agent-workflow-test-custom-face ((t :foreground "white"))))
          (custom-declare-theme 'lib-scripts-test nil)
          (custom-theme-set-faces 'lib-scripts-test '(agent-workflow-test-themed-face ((t :foreground "green"))))
          (enable-theme 'lib-scripts-test)
          (set-face-attribute 'agent-workflow-test-attr-face nil :foreground "yellow")
          (should (string-match-p
                   "\\`1 of its files in [0-9.]+ s|||agent-workflow-test-face|agent-workflow-test-attr-face agent-workflow-test-custom-face agent-workflow-test-themed-face\\'"
                   (+test-lib--reloaded libs build `(("agent-workflow.el" . ,(+test-lib--with-faces "blue"))))))
          (should (equal (get 'agent-workflow-test-face 'face-defface-spec) '((t :foreground "blue"))))
          (should (equal (face-attribute 'agent-workflow-test-face :foreground) "blue"))
          (should-not (get 'agent-workflow-test-face 'face-modified))
          (should (equal (face-attribute 'agent-workflow-test-custom-face :foreground) "white"))
          (should (equal (face-attribute 'agent-workflow-test-themed-face :foreground) "green"))
          (should (equal (face-attribute 'agent-workflow-test-attr-face :foreground) "yellow"))
          (dolist (face '(agent-workflow-test-custom-face agent-workflow-test-themed-face agent-workflow-test-attr-face))
            (should (equal (get face 'face-defface-spec) '((t :foreground "red")))))
          (should (equal (face-attribute 'agent-workflow-test-same-face :foreground) "red")))
      (when (custom-theme-enabled-p 'lib-scripts-test)
        (disable-theme 'lib-scripts-test))
      (setq custom-known-themes (delq 'lib-scripts-test custom-known-themes))
      (setplist 'lib-scripts-test nil)
      (+test-lib--forget))))

(ert-deftest lib-scripts/changed-defaults-not-compared ()
  "A fresh Emacs failing to tell its variables' defaults and faces: none
set again, said, its files loaded all the same."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         ;; Its Emacs's program, but for the comparison.
         (emacs (+test-lib--write (expand-file-name "emacs" libs)
                                  (format "#!/bin/sh\ncase \"$*\" in *package-defaults*) exit 1 ;; esac\nexec %s \"$@\"\n"
                                          (shell-quote-argument +test-lib--emacs))
                                  #o755))
         (run (+test-lib--reload libs build (concat "EMACSCLIENT=" (+test-lib--client libs build nil emacs)))))
    (should (eql (car run) 0))
    (should (string-match-p "its variables' defaults and faces not compared, none set again: " (cdr run)))
    (should (string-match-p "✔ 3 of its files in 0\\.01 s" (cdr run)))
    (let ((load (cadr (+test-lib--forms libs))))
      (should (string-search "(changed 'nil)" load))
      (should (string-search "(faces 'nil)" load))
      (should-not (string-match-p "@[A-Z]+@" load)))))

(ert-deftest lib-scripts/reload-says-what-it-set ()
  "What your Emacs says it set again, and kept, variables and faces:
named, after its files."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (run (+test-lib--reload libs build
                                 (concat "EMACSCLIENT="
                                         (+test-lib--client libs build "2 of its files in 0.05 s|agent-workflow-a agent-workflow-b|agent-workflow-c|agent-workflow-face agent-workflow-title|agent-workflow-mine")))))
    (should (eql (car run) 0))
    (should (string-match-p "✔ 2 of its files in 0\\.05 s\n  • set again to its new default: agent-workflow-a, agent-workflow-b\n  • its default changed, kept as it is (customized, or set since loaded): agent-workflow-c\n  • face set again to its new spec: agent-workflow-face, agent-workflow-title\n  • its face spec changed, kept as it is (customized, a theme's, or set since loaded): agent-workflow-mine\n"
                            (cdr run)))
    (should-not (string-match-p "not compared" (cdr run)))))

(ert-deftest lib-scripts/reload-refused ()
  "Not built from the working copy, a file that doesn't compile, a load
failing: 1, said, nothing loaded (or said half loaded). No Emacs: 3."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs)))
    ;; Built from elsewhere: its main file not a link to the working copy.
    (delete-file (expand-file-name "agent-workflow.el" build))
    (+test-lib--write (expand-file-name "agent-workflow.el" build) "(provide 'agent-workflow)\n")
    (let ((run (+test-lib--reload libs build)))
      (should (eql (car run) 1))
      (should (string-match-p "isn't built from .*agent-workflow: packages.el's recipe" (cdr run)))
      (should (= (length (+test-lib--forms libs)) 1)))
    (delete-file (expand-file-name "agent-workflow.el" build))
    (make-symbolic-link (expand-file-name "agent-workflow/agent-workflow.el" libs) (expand-file-name "agent-workflow.el" build))
    ;; A file that doesn't compile: your Emacs left as it was.
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-extra.el" libs) "(defun broken (\n")
    (delete-file (expand-file-name "forms.log" libs))
    (let ((run (+test-lib--reload libs build)))
      (should (eql (car run) 1))
      (should (string-match-p "it didn't compile" (cdr run)))
      (should (string-match-p "not loaded: your Emacs runs it as it was" (cdr run)))
      (should (= (length (+test-lib--forms libs)) 1)))
    (+test-lib--write (expand-file-name "agent-workflow/agent-workflow-extra.el" libs) "(provide 'agent-workflow-extra)\n")
    ;; Its load failing.
    (let ((run (+test-lib--reload libs build (concat "EMACSCLIENT=" (+test-lib--client libs build "error: boom")))))
      (should (eql (car run) 1))
      (should (string-match-p "✖ error: boom" (cdr run)))
      (should (string-match-p "half loaded" (cdr run))))
    ;; No Emacs.
    (let ((run (+test-lib--reload libs build "NO_SERVER=1")))
      (should (eql (car run) 3))
      (should (string-match-p "no Emacs to reach" (cdr run))))))

(defun +test-lib--holding (libs build holds)
  "A stand-in emacsclient as `+test-lib--client', its structs compared by an
Emacs that loaded agent-workflow.el as it is now in BUILD, and, HOLDS, has a
record of its struct agent-workflow-run."
  (let ((holder (expand-file-name "holder.el" libs))
        (main (expand-file-name "agent-workflow.el" build))
        (client (+test-lib--client libs build)))
    (rename-file client (concat client "-else") t)
    (+test-lib--write client
                      (format "#!/bin/sh
case \"$2\" in
  *structs-changed*) exec %s -Q --batch -l %s --eval \"(prin1 $2)\" 2>/dev/null ;;
  *) exec %s \"$@\" ;;
esac
"
                              (shell-quote-argument +test-lib--emacs)
                              (shell-quote-argument (concat holder "c"))
                              (shell-quote-argument (concat client "-else")))
                      #o755)
    ;; Compiled: the file it loads changes after.
    (+test-lib--write holder
                      (with-temp-buffer
                        (insert-file-contents main)
                        (goto-char (point-max))
                        (insert (format "\n%S\n" `(defvar agent-workflow--runs
                                                   ,(and holds '(list (agent-workflow-run--make :name "a" :state 'on))))))
                        (buffer-string)))
    (let ((byte-compile-warnings nil)) (should (byte-compile-file holder)))
    client))

(defun +test-lib--struct (slots)
  "The stand-in agent-workflow.el, its struct's slots SLOTS."
  (format ";;; agent-workflow.el --- x  -*- lexical-binding: t; -*-
\(require 'cl-lib)
\(cl-defstruct (agent-workflow-run (:constructor agent-workflow-run--make))
  \"A run.\"
  %s)
\(defun agent-workflow--other () 1)
\(provide 'agent-workflow)
" slots))

(ert-deftest lib-scripts/reload-a-changed-struct ()
  "A struct's slot added, your Emacs holding a record of it: nothing loaded,
the struct and its slot named, a restart asked for, 4; compiled all the same,
for that restart, and a library built on it too. No record of it, or no struct
changed: loaded."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (main (expand-file-name "agent-workflow/agent-workflow.el" libs))
         (on-it (expand-file-name "straight/build-31.1/agent-workspace/agent-workspace.el" libs))
         (reload (lambda (client)
                   (let ((log (expand-file-name "forms.log" libs)))
                     (when (file-exists-p log) (delete-file log)))
                   (+test-lib--reload libs build (concat "EMACSCLIENT=" client)))))
    (+test-lib--write main (+test-lib--struct "name state"))
    (+test-lib--write on-it ";;; -*- lexical-binding: t; -*-\n(require 'agent-workflow)\n(provide 'agent-workspace)\n")
    (let ((holding (+test-lib--holding libs build t)))
      (should (eql (car (funcall reload holding)) 0))
      (should (= (length (+test-lib--forms libs)) 2))
      (should-not (file-exists-p (concat on-it "c")))
      (delete-file (expand-file-name "agent-workflow.elc" build))
      (+test-lib--write main (+test-lib--struct "name (effort 'high) state"))
      (let ((run (funcall reload holding)))
        (should (eql (car run) 4))
        (should (string-search "✖ agent-workflow-run: added effort\n" (cdr run)))
        (should (string-search "holds records made before. Restart Emacs" (cdr run)))
        (should (string-search "agent-workflow not loaded: the slots above changed" (cdr run)))
        (should (string-search "agent-workspace, built on it, compiled again" (cdr run))))
      (should (= (length (+test-lib--forms libs)) 1))
      (should (file-exists-p (expand-file-name "agent-workflow.elc" build)))
      (should (file-exists-p (concat on-it "c"))))
    (+test-lib--write main (+test-lib--struct "name state"))
    (let ((holding (+test-lib--holding libs build nil)))
      (+test-lib--write main (+test-lib--struct "name effort state"))
      (should (eql (car (funcall reload holding)) 0))
      (should (= (length (+test-lib--forms libs)) 2)))))

(ert-deftest lib-scripts/reload-wrong-uses ()
  "No library, one not of the six, an unknown option: 2, said."
  (dolist (case '((nil "a library: agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote, agent-panel")
                  (("magit") "a library")
                  (("agent-workflow" "--now") "no option --now")))
    (let ((run (apply #'+test-lib--run +test-lib--reload (car case))))
      (should (eql (car run) 2))
      (should (string-match-p (regexp-quote (cadr case)) (cdr run))))))

;; ====== LIB-PUSH ======

(defun +test-lib--github (libs name)
  "NAME's working copy in LIBS made a repository on main, its files
committed (git ignoring what the libraries' .gitignore does) and pushed to
its GitHub, a remote of the test's (github/NAME.git in LIBS)."
  (let ((dir (expand-file-name name libs))
        (remote (expand-file-name (concat "github/" name ".git") libs)))
    (make-directory remote t)
    (+test-lib--git remote "init" "-q" "--bare")
    (+test-lib--write (expand-file-name ".gitignore" dir) "*.elc\n*.log\n/.deps/\n")
    (+test-lib--git dir "init" "-q")
    (+test-lib--git dir "remote" "add" "origin" remote)
    (+test-lib--git dir "add" "-A")
    (+test-lib--git dir "commit" "-q" "-m" "First")
    (+test-lib--git dir "push" "-q" "origin" "main")))

(defun +test-lib--commit (libs name file text)
  "FILE of NAME's working copy in LIBS holding TEXT, committed: its hash."
  (let ((dir (expand-file-name name libs)))
    (+test-lib--write (expand-file-name file dir) text)
    (+test-lib--git dir "add" file)
    (+test-lib--git dir "commit" "-q" "-m" (concat "Change " file))
    (+test-lib--git dir "rev-parse" "HEAD")))

(defun +test-lib--on-github (libs name)
  "The commit NAME's GitHub (of LIBS) has on main."
  (+test-lib--git (expand-file-name (concat "github/" name ".git") libs) "rev-parse" "main"))

(defun +test-lib--stamp (libs commit check)
  "Whether lib-check.sh recorded CHECK (or passed) of agent-workflow
passing on COMMIT, in LIBS."
  (file-exists-p (expand-file-name (format "stamps/agent-workflow/%s/%s" commit check) libs)))

(defun +test-lib--stamped (libs check)
  "The commits lib-check.sh recorded CHECK (or passed) of agent-workflow
passing on, in LIBS, sorted: nil if none."
  (let ((dir (expand-file-name "stamps/agent-workflow/" libs)))
    (and (file-directory-p dir)
         (sort (seq-filter (lambda (commit) (+test-lib--stamp libs commit check))
                           (directory-files dir nil "\\`[^.]"))
               #'string<))))

(defun +test-lib--push (libs build &rest args)
  "lib-push.sh on agent-workflow of LIBS, ARGS added (VAR=value first, over
these): what lib-check.sh passed on in LIBS's stamps/, its reload's Emacs
the stand-in's (BUILD its build folder)."
  (apply #'+test-lib--run +test-lib--push "agent-workflow"
         (append args
                 (list (concat "AGENT_LIBS=" libs)
                       (concat "LIB_CHECK_STAMPS=" libs "stamps")
                       (concat "PACKAGES=" libs "packages.el")
                       (concat "EMACSCLIENT=" (+test-lib--client libs build))))))

(ert-deftest lib-scripts/what-a-check-passed-on ()
  "Each check passing on a commit, nothing uncommitted, recorded; the
commit passed once all of them did on it, and only then. Not recorded:
uncommitted changes, a working copy changed while checked, --no-update's
deps. A commit checked after another: both passed. A check failing takes
back what passed on its commit, on no other."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-workflow/" libs)))
    (+test-lib--github libs "agent-workflow")
    (let ((first (+test-lib--git dir "rev-parse" "HEAD")))
      ;; A check failing: those before it recorded, no pass.
      (should (eql (car (+test-lib--check libs "FAIL_AT=lint")) 1))
      (dolist (check '("deps" "compile" "alone"))
        (should (equal (+test-lib--stamped libs check) (list first))))
      (should-not (+test-lib--stamped libs "lint"))
      (should-not (+test-lib--stamped libs "passed"))
      ;; Every check: passed.
      (let ((run (+test-lib--check libs)))
        (should (eql (car run) 0))
        (should (equal (+test-lib--stamped libs "passed") (list first)))
        (should (string-search (format "for lib-push.sh: every check passed on %s First" (substring first 0 7))
                               (cdr run))))
      (let ((second (+test-lib--commit libs "agent-workflow" "agent-workflow-extra.el"
                                       ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(require 'agent-workflow)\n(defun agent-workflow-extra () 2)\n(provide 'agent-workflow-extra)\n")))
        ;; Uncommitted changes: checked, not recorded.
        (+test-lib--write (expand-file-name "notes.txt" dir) "x\n")
        (let ((run (+test-lib--check libs)))
          (should (eql (car run) 0))
          (should (string-match-p "every check passed" (cdr run)))
          (should (string-search "not for lib-push.sh: uncommitted changes" (cdr run))))
        (should (equal (+test-lib--stamped libs "deps") (list first)))
        (should (equal (+test-lib--stamped libs "passed") (list first)))
        (delete-file (expand-file-name "notes.txt" dir))
        ;; --no-update: its deps not CI's, not recorded.
        (let ((run (+test-lib--check libs "--no-update")))
          (should (eql (car run) 0))
          (should (string-search (format "not for lib-push.sh: deps not passed on %s" (substring second 0 7))
                                 (cdr run))))
        (should-not (+test-lib--stamp libs second "deps"))
        (should (+test-lib--stamp libs second "melpazoid"))
        (should (equal (+test-lib--stamped libs "passed") (list first)))
        ;; Changed while checked (a file added): not recorded, from then on.
        (let ((run (+test-lib--check libs "TOUCH_AT=deps")))
          (should (eql (car run) 0))
          (should (string-search "not for lib-push.sh: the working copy changed while deps checked it" (cdr run))))
        (should-not (+test-lib--stamp libs second "deps"))
        (should (equal (+test-lib--stamped libs "passed") (list first)))
        (delete-file (expand-file-name "touched.txt" dir))
        ;; Every check on it: passed, the first commit's pass kept.
        (should (eql (car (+test-lib--check libs)) 0))
        (should (equal (+test-lib--stamped libs "passed") (sort (list first second) #'string<)))
        ;; A check failing on it: taken back on it, the first's kept.
        (should (eql (car (+test-lib--check libs "FAIL_AT=test")) 1))
        (should-not (+test-lib--stamp libs second "test"))
        (should-not (+test-lib--stamp libs second "passed"))
        (should (+test-lib--stamp libs second "lint"))
        (should (+test-lib--stamp libs first "test"))
        (should (equal (+test-lib--stamped libs "passed") (list first)))))))

(ert-deftest lib-scripts/old-records-go ()
  "As a check starts, a commit's folder untouched for 30 days removed,
a newer one kept; a file of the library's folder itself (one commit a
library, as checks recorded it before) removed. A check passing again on
a commit touches its folder: it goes 30 days after that one."
  (let* ((libs (+test-lib--libs))
         (stamps (expand-file-name "stamps/agent-workflow/" libs))
         (old (expand-file-name "0123456789abcdef0123456789abcdef01234567/" stamps))
         (new (expand-file-name "76543210fedcba9876543210fedcba9876543210/" stamps))
         (head (progn (+test-lib--github libs "agent-workflow")
                      (expand-file-name (+test-lib--git (concat libs "agent-workflow") "rev-parse" "HEAD") stamps)))
         (days (lambda (dir) (/ (float-time (time-subtract nil (file-attribute-modification-time (file-attributes dir))))
                                86400))))
    (+test-lib--write (expand-file-name "passed" old) "")
    (+test-lib--write (expand-file-name "passed" new) "")
    (+test-lib--write (expand-file-name "melpazoid" head) "")
    (+test-lib--write (expand-file-name "passed" stamps) "0123456789abcdef0123456789abcdef01234567\n")
    (set-file-times old (time-subtract nil (days-to-time 31)))
    (set-file-times new (time-subtract nil (days-to-time 29)))
    (set-file-times head (time-subtract nil (days-to-time 29)))
    (should (eql (car (+test-lib--check libs "--from" "melpazoid")) 0))
    (should-not (file-exists-p old))
    (should (file-exists-p (expand-file-name "passed" new)))
    (should-not (file-exists-p (expand-file-name "passed" stamps)))
    (should (file-exists-p (expand-file-name "melpazoid" head)))
    (should (< (funcall days head) 1))
    (should (> (funcall days new) 28))))

(ert-deftest lib-scripts/a-push-that-goes ()
  "Its HEAD on main, nothing uncommitted, every check passed on it,
agent-ui's commits all on its GitHub: that commit pushed, its commits said,
then reloaded. Again: nothing to push, reloaded. No Emacs: 3, pushed all
the same. A struct your Emacs holds changed: 4, the same."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs)))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let ((first (+test-lib--on-github libs "agent-workflow"))
          (head (+test-lib--commit libs "agent-workflow" "agent-workflow-new.el"
                                   ";;; agent-workflow-new.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-new)\n")))
      (should (eql (car (+test-lib--check libs)) 0))
      (let ((run (+test-lib--push libs build)))
        (should (eql (car run) 0))
        (should (equal (+test-lib--on-github libs "agent-workflow") head))
        (should (string-search "agent-ui's commits all on its GitHub" (cdr run)))
        (should (string-search (format "its GitHub's main at %s First: 1 commit(s) to push" (substring first 0 7))
                               (cdr run)))
        (should (string-search "every check passed on it" (cdr run)))
        (should (string-search (format "==> Pushed\n  ✔ %s Change agent-workflow-new.el\n" (substring head 0 7))
                               (cdr run)))
        ;; Then reloaded: linked, compiled, loaded.
        (should (string-match-p "linked agent-workflow-new\\.el" (cdr run)))
        (should (string-match-p "✔ 3 of its files in 0\\.01 s" (cdr run)))
        (should (string-search "(name \"agent-workflow\")" (cadr (+test-lib--forms libs)))))
      (delete-file (expand-file-name "forms.log" libs))
      (let ((run (+test-lib--push libs build)))
        (should (eql (car run) 0))
        (should (string-search (format "nothing to push: its GitHub's main is %s" (substring head 0 7)) (cdr run)))
        (should-not (string-search "==> Pushed" (cdr run)))
        (should (= (length (+test-lib--forms libs)) 2)))
      ;; Pushed, no Emacs to load it into.
      (let ((next (+test-lib--commit libs "agent-workflow" "agent-workflow-new.el"
                                     ";;; agent-workflow-new.el --- x  -*- lexical-binding: t; -*-\n(defvar agent-workflow-new 1)\n(provide 'agent-workflow-new)\n")))
        (should (eql (car (+test-lib--check libs)) 0))
        (let ((run (+test-lib--push libs build "NO_SERVER=1")))
          (should (eql (car run) 3))
          (should (equal (+test-lib--on-github libs "agent-workflow") next))
          (should (string-search "agent-workflow pushed, not loaded: no Emacs to reach" (cdr run))))
        ;; A struct of it changed that Emacs holds.
        (delete-file (expand-file-name "forms.log" libs))
        (let ((run (+test-lib--push libs build "STRUCTS=agent-workflow-run: added effort")))
          (should (eql (car run) 4))
          (should (string-search "✖ agent-workflow-run: added effort\n" (cdr run)))
          (should (string-search "agent-workflow on its GitHub, not loaded: the slots of a struct your Emacs holds changed, above. Nothing to fix: restart Emacs"
                                 (cdr run)))
          (should (= (length (+test-lib--forms libs)) 1)))))))

(ert-deftest lib-scripts/a-push-refused ()
  "Refused, saying why, nothing pushed nor reloaded: on a detached HEAD,
uncommitted changes, agent-ui's commits not on its GitHub, no passing
check of HEAD (one of an older commit; a --from run whose skipped checks
passed on another), its GitHub's main moved (rebased on it, to check
again; conflicts: left as it was)."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (dir (expand-file-name "agent-workflow/" libs))
         (refused (lambda (says &rest args)
                    (let ((run (apply #'+test-lib--push libs build args)))
                      (should (eql (car run) 1))
                      (should (string-search says (cdr run)))
                      (should (string-search "lib-push.sh: agent-workflow not pushed: " (cdr run)))
                      (should-not (+test-lib--forms libs))
                      (cdr run)))))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let ((first (+test-lib--on-github libs "agent-workflow"))
          (checked (+test-lib--commit libs "agent-workflow" "a.txt" "a\n")))
      (should (eql (car (+test-lib--check libs)) 0))
      ;; Not on a branch.
      (+test-lib--git dir "checkout" "-q" "--detach")
      (funcall refused "on a detached HEAD, not a branch")
      (+test-lib--git dir "checkout" "-q" "main")
      ;; Uncommitted changes, a file untracked too.
      (+test-lib--write (expand-file-name "a.txt" dir) "changed\n")
      (+test-lib--write (expand-file-name "notes.txt" dir) "x\n")
      (let ((said (funcall refused "uncommitted changes: commit them, then lib-check.sh agent-workflow")))
        (should (string-search "     M a.txt\n    ?? notes.txt\n" said)))
      (+test-lib--git dir "checkout" "-q" "a.txt")
      (delete-file (expand-file-name "notes.txt" dir))
      ;; agent-ui's commits first.
      (+test-lib--commit libs "agent-ui" "agent-ui.el" "(provide 'agent-ui) ;; new\n")
      (funcall refused "agent-ui has 1 commit(s) not on its GitHub, and agent-workflow was checked against them: lib-push.sh agent-ui first")
      (+test-lib--git (expand-file-name "agent-ui" libs) "push" "-q" "origin" "main")
      (should (equal (+test-lib--on-github libs "agent-workflow") first))
      ;; A commit since the check.
      (let ((head (+test-lib--commit libs "agent-workflow" "b.txt" "b\n")))
        (let ((said (funcall refused (format "lib-check.sh hasn't passed on %s Change b.txt" (substring head 0 7)))))
          (should (string-search (format "it passed last on %s Change a.txt" (substring checked 0 7)) said)))
        ;; A --from run on it: its skipped checks passed on another.
        (let ((run (+test-lib--check libs "--from" "test")))
          (should (eql (car run) 0))
          (should (string-search "the checks from test on passed" (cdr run)))
          (should (string-search "not for lib-push.sh: deps, compile, alone, lint not passed on" (cdr run))))
        (should (+test-lib--stamp libs head "test"))
        (funcall refused "lib-check.sh hasn't passed on")
        (should (eql (car (+test-lib--check libs)) 0))
        ;; Its GitHub moved meanwhile: rebased on it, refused.
        (let ((other (expand-file-name "other/" libs)))
          (+test-lib--git libs "clone" "-q" (expand-file-name "github/agent-workflow.git" libs) other)
          (+test-lib--write (expand-file-name "c.txt" other) "c\n")
          (+test-lib--git other "add" "c.txt")
          (+test-lib--git other "commit" "-q" "-m" "Theirs")
          (+test-lib--git other "push" "-q" "origin" "main")
          (let ((theirs (+test-lib--on-github libs "agent-workflow")))
            (funcall refused "its GitHub's main moved (1 new commits): rebased on it, now at ")
            (should (equal (+test-lib--on-github libs "agent-workflow") theirs))
            (should (equal (+test-lib--git dir "log" "--format=%s" "-3") "Change b.txt\nChange a.txt\nTheirs"))
            ;; Checked again: it goes.
            (should (eql (car (+test-lib--check libs)) 0))
            (should (eql (car (+test-lib--push libs build)) 0))
            (should (equal (+test-lib--on-github libs "agent-workflow") (+test-lib--git dir "rev-parse" "HEAD")))
            (delete-file (expand-file-name "forms.log" libs))
            ;; Moved, its commits conflicting with theirs: left as they were.
            (+test-lib--git other "pull" "-q" "--rebase" "origin" "main")
            (+test-lib--write (expand-file-name "c.txt" other) "theirs\n")
            (+test-lib--git other "commit" "-q" "-am" "Theirs again")
            (+test-lib--git other "push" "-q" "origin" "main")
            (let ((mine (+test-lib--commit libs "agent-workflow" "c.txt" "mine\n")))
              (funcall refused "its commits don't rebase on it without conflicts: left as they were")
              (should (equal (+test-lib--git dir "rev-parse" "HEAD") mine))
              (should (equal (+test-lib--git dir "status" "--porcelain") "")))))))))

(ert-deftest lib-scripts/push-wrong-uses ()
  "No library, one not of the six, two, an unknown option, no working
copy: 2, said."
  (let ((libs (+test-lib--libs)))
    (dolist (case `((nil "a library: agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote, agent-panel")
                    (("magit") "a library")
                    (("agent-ui" "agent-workflow") "one library at a time")
                    (("agent-workflow" "--now") "no option --now")
                    (("agent-workspace") "no working copy of agent-workspace")))
      (let ((run (apply #'+test-lib--run +test-lib--push (concat "AGENT_LIBS=" libs) (car case))))
        (should (eql (car run) 2))
        (should (string-match-p (regexp-quote (cadr case)) (cdr run)))))))

;; ====== AN AGENT'S OWN WORKTREE ======

(defconst +test-lib--where (expand-file-name "scripts/lib-where.sh" +test-root))

(defun +test-lib--worktree (libs name &optional agent branch from)
  "AGENT's (default linus) worktree of NAME's working copy in LIBS (a
repository: `+test-lib--github'), as agent-workspace makes it: in LIBS's
repos/AGENT/NAME, on BRANCH (default feat/doom-x-y)
from its main (or FROM, a branch). Its folder."
  (let ((dir (expand-file-name (format "repos/%s/%s" (or agent "linus") name) libs)))
    (+test-lib--git (expand-file-name name libs) "worktree" "add" "-q" "-b" (or branch "feat/doom-x-y") dir
                    (or from "main"))
    dir))

(defun +test-lib--agent (libs &optional agent)
  "AGENT's (default linus) shell's environment, its worktrees in LIBS's
repos/."
  (list (concat "AGENT_WORKSPACE_AGENT=" (or agent "linus")) (concat "AGENT_REPOSITORIES=" libs "repos")))

(defun +test-lib--where-run (root &rest env)
  "lib-where.sh's lib_where on agent-workflow, sourced as the scripts do
\(ROOT their repository), ENV its environment: (STATUS . OUTPUT), OUTPUT
its LIB_COPY, LIB_DIR, LIB_WORKTREE and LIB_AGENT_UI, a line each."
  (with-temp-buffer
    (let* ((process-environment (+test-lib--environment env))
           (status (call-process
                    "bash" nil t nil "-c"
                    (format "set -eu; ROOT=%s; . %s; . %s; lib_where agent-workflow test; printf '%%s\\n' \"$LIB_COPY\" \"$LIB_DIR\" \"$LIB_WORKTREE\" \"$LIB_AGENT_UI\""
                            (shell-quote-argument root)
                            (shell-quote-argument (expand-file-name "scripts/ui.sh" +test-root))
                            (shell-quote-argument +test-lib--where)))))
      (cons status (buffer-string)))))

(ert-deftest lib-scripts/where-a-library-is-worked-on ()
  "The working copy, unless an agent (AGENT_WORKSPACE_AGENT) with a
worktree of the library runs it: that worktree, its agent-ui the agent's
worktree of it on the same branch, else the working copy's. Another
agent's worktree its own, one whose name ends as its does too. Their
folder by default: the main checkout's
.agent-shell/repositories, the scripts in a worktree of it."
  (let* ((libs (+test-lib--libs))
         (copy (concat libs "agent-workflow"))
         (ui (concat libs "agent-ui"))
         (where (lambda (&rest env)
                  (let ((run (apply #'+test-lib--where-run +test-root (concat "AGENT_LIBS=" libs) env)))
                    (should (eql (car run) 0))
                    (split-string (cdr run) "\n" t)))))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    ;; You, or an agent without a worktree of it: the working copy.
    (should (equal (funcall where) (list copy copy "0" ui)))
    (should (equal (apply where (+test-lib--agent libs)) (list copy copy "0" ui)))
    (let ((mine (+test-lib--worktree libs "agent-workflow"))
          (theirs (+test-lib--worktree libs "agent-workflow" "ken" "feat/doom-z-w")))
      ;; Its worktree, Agent UI's working copy.
      (should (equal (apply where (+test-lib--agent libs)) (list copy mine "1" ui)))
      (should (equal (apply where (+test-lib--agent libs "ken")) (list copy theirs "1" ui)))
      ;; Its worktree of agent-ui on the same branch: that one; on another,
      ;; Agent UI's working copy.
      (let ((its-ui (+test-lib--worktree libs "agent-ui")))
        (should (equal (apply where (+test-lib--agent libs)) (list copy mine "1" its-ui)))
        (+test-lib--git its-ui "checkout" "-q" "-b" "feat/doom-q-r")
        (should (equal (apply where (+test-lib--agent libs)) (list copy mine "1" ui))))
      ;; big-ken's isn't ken's.
      (+test-lib--worktree libs "agent-workflow" "big-ken" "feat/doom-b-c")
      (should (equal (apply where (+test-lib--agent libs "ken")) (list copy theirs "1" ui)))
      (+test-lib--git copy "worktree" "remove" theirs)
      (should (equal (apply where (+test-lib--agent libs "ken")) (list copy copy "0" ui))))
    ;; By default, in the main checkout of the scripts' repository.
    (let ((main (concat libs "main/"))
          (root (concat libs "root")))
      (make-directory main)
      (+test-lib--git main "init" "-q")
      (+test-lib--git main "commit" "-q" "--allow-empty" "-m" "First")
      (+test-lib--git main "worktree" "add" "-q" "-b" "x" root)
      (let ((dir (expand-file-name ".agent-shell/repositories/linus/agent-workflow" main)))
        (+test-lib--git copy "worktree" "add" "-q" "-b" "feat/doom-d-e" dir "main")
        (let ((run (+test-lib--where-run root (concat "AGENT_LIBS=" libs) "AGENT_WORKSPACE_AGENT=linus")))
          (should (eql (car run) 0))
          (should (equal (file-truename (nth 1 (split-string (cdr run) "\n" t))) (file-truename dir))))))))

(ert-deftest lib-scripts/an-agent-s-worktree-checked ()
  "An agent's worktree of the library checked, not the working copy: its
commit recorded. Its .deps/ (none in a new worktree) the working copy's
linked, brought to their latest as the working copy's are; checked
against Agent UI's working copy, or the agent's worktree of it on the same
branch, .deps/agent-ui linked to it."
  (let* ((libs (+test-lib--libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (ui (concat libs "agent-ui")))
    (+test-lib--github libs "agent-workflow")
    (let* ((dir (+test-lib--worktree libs "agent-workflow"))
           (head (+test-lib--commit libs dir "agent-workflow-extra.el"
                                    ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(require 'agent-workflow)\n(defun agent-workflow-extra () 2)\n(provide 'agent-workflow-extra)\n")))
      (should-not (file-exists-p (expand-file-name ".deps" dir)))
      (let ((run (apply #'+test-lib--check libs (+test-lib--agent libs))))
        (should (eql (car run) 0))
        (should (string-search (format "agent-workflow: %s (feat/doom-x-y %s, 0 files changed)" dir (substring head 0 7))
                               (cdr run)))
        (should (equal (+test-lib--stamped libs "passed") (list head)))
        ;; Run there, not in the working copy.
        (should-not (+test-lib--calls libs))
        (should (equal (car (+test-lib--calls libs dir)) (concat "deps AGENT_UI=" ui)))
        ;; The working copy's clone linked, at its latest; agent-ui the
        ;; working copy's.
        (should (equal (file-symlink-p (expand-file-name ".deps/dep" dir))
                       (file-truename (expand-file-name ".deps/dep" copy))))
        (should (equal (+test-lib--git (expand-file-name ".deps/dep" copy) "log" "-1" "--format=%s") "second"))
        (should (equal (file-symlink-p (expand-file-name ".deps/agent-ui" dir)) ui)))
      ;; Its worktree of agent-ui on the same branch: checked against it.
      (+test-lib--github libs "agent-ui")
      (let ((its-ui (+test-lib--worktree libs "agent-ui")))
        (delete-file (expand-file-name "calls.log" dir))
        (should (eql (car (apply #'+test-lib--check libs (+test-lib--agent libs))) 0))
        (should (equal (car (+test-lib--calls libs dir)) (concat "deps AGENT_UI=" its-ui)))
        (should (equal (file-symlink-p (expand-file-name ".deps/agent-ui" dir)) its-ui)))
      ;; You: the working copy, at its own commit.
      (let ((run (+test-lib--check libs)))
        (should (eql (car run) 0))
        (should (equal (car (+test-lib--calls libs)) (concat "deps AGENT_UI=" ui)))
        (should (+test-lib--stamp libs (+test-lib--git copy "rev-parse" "HEAD") "passed"))
        (should (+test-lib--stamp libs head "passed"))))))

(ert-deftest lib-scripts/its-tests-times-shared ()
  "The tests given the file of their library's times (TEST_TIMES), the
same from the working copy and an agent's new worktree of it, a quick
check's too: what one run keeps there, the next reads."
  (let* ((libs (+test-lib--libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (times (concat "LIB_CHECK_TIMES=" libs "times"))
         (file (concat libs "times/agent-workflow"))
         (text (lambda (file) (with-temp-buffer (insert-file-contents file) (buffer-string)))))
    ;; Its tests: the times there copied to read.log, then this run's added.
    (+test-lib--write (expand-file-name "Makefile" copy)
                      (string-replace "\ntest:\n" "
test:
\t@mkdir -p \"$$(dirname \"$$TEST_TIMES\")\"; touch \"$$TEST_TIMES\"
\t@cat \"$$TEST_TIMES\" > read.log; pwd >> \"$$TEST_TIMES\"
" +test-lib--makefile))
    (+test-lib--write (expand-file-name "tests/agent-workflow-runs-tests.el" copy) "x\n")
    (+test-lib--github libs "agent-workflow")
    (should (eql (car (+test-lib--check libs times)) 0))
    (let ((dir (+test-lib--worktree libs "agent-workflow"))
          (kept (funcall text file)))
      (should (string-search "agent-workflow" kept))
      (should (eql (car (apply #'+test-lib--check libs times (+test-lib--agent libs))) 0))
      (should (equal (funcall text (expand-file-name "read.log" dir)) kept))
      (should (string-prefix-p kept (funcall text file)))
      (should-not (equal (funcall text file) kept))
      (setq kept (funcall text file))
      (should (eql (car (apply #'+test-lib--check libs "--quick" "runs" times (+test-lib--agent libs))) 0))
      (should (equal (funcall text (expand-file-name "read.log" dir)) kept))
      (should (string-prefix-p kept (funcall text file)))
      (should-not (equal (funcall text file) kept)))))

;; A worktree's .deps/, set up without a check, and repaired.

(defun +test-lib--tree (dir)
  "What's in DIR, in its folders too (links not followed): each file's name,
with its link's target or its contents' hash, sorted."
  (mapcar (lambda (file)
            (cons (file-relative-name file dir)
                  (or (file-symlink-p file)
                      (and (file-regular-p file)
                           (with-temp-buffer (insert-file-contents-literally file) (md5 (current-buffer)))))))
          (directory-files-recursively dir "" t)))

(defun +test-lib--linked-deps-p (libs dir)
  "Whether DIR's .deps is a folder of its own, its dep the working copy's
\(of LIBS) linked, its agent-ui Agent UI's working copy."
  (let ((deps (expand-file-name ".deps" dir)))
    (and (file-directory-p deps)
         (not (file-symlink-p deps))
         (equal (file-symlink-p (expand-file-name "dep" deps))
                (file-truename (expand-file-name "agent-workflow/.deps/dep" libs)))
         (equal (file-symlink-p (expand-file-name "agent-ui" deps)) (concat libs "agent-ui")))))

(ert-deftest lib-scripts/link-deps-sets-up-a-worktree ()
  "--link-deps: a new worktree's .deps/ a folder, the working copy's
dependencies linked in it, nothing fetched; no check run, nothing recorded,
no place asked for, another check holding the lock not waited for. Again:
the same. The tests then run there."
  (let* ((libs (+test-lib--libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (lock (make-temp-name (+test-tmp-file "lib-scripts/lock-"))))
    (+test-lib--github libs "agent-workflow")
    ;; Held by a process that lives: this one.
    (+test-lib--write (expand-file-name "holder" lock) (format "%s agent-ui 10:00:00\n" (emacs-pid)))
    (let ((dir (+test-lib--worktree libs "agent-workflow")))
      (dotimes (_ 2)
        ;; --no-wait: should it look at the lock, it fails, not hangs.
        (let ((run (apply #'+test-lib--check libs "--link-deps" "--no-wait" (concat "LIB_CHECK_LOCK=" lock)
                          (+test-lib--suite-doom libs "exit 0") (+test-lib--agent libs))))
          (should (eql (car run) 0))
          (should (string-search (format "%s/.deps set up (no check run)" dir) (cdr run)))
          (should (+test-lib--linked-deps-p libs dir))))
      (should (file-exists-p (expand-file-name "holder" lock)))
      (should-not (+test-lib--calls libs dir))
      (should-not (+test-lib--suite-log libs))
      (should-not (file-exists-p (concat libs "stamps")))
      (should (equal (+test-lib--git (expand-file-name ".deps/dep" copy) "log" "-1" "--format=%s") "first"))
      (should (equal (+test-lib--git dir "status" "--porcelain") "")))))

(ert-deftest lib-scripts/a-worktree-s-deps-that-is-a-link-replaced ()
  "An agent's worktree's .deps a link to the working copy's: --link-deps and
a check (one from a later check on too) each put a folder in its place,
and say so; what it pointed to left as it was. The check then recorded, its
commit clean. A link leading nowhere: likewise."
  (let* ((libs (+test-lib--libs))
         (theirs (expand-file-name "agent-workflow/.deps" libs)))
    (+test-lib--github libs "agent-workflow")
    (let* ((dir (+test-lib--worktree libs "agent-workflow"))
           (deps (expand-file-name ".deps" dir))
           (head (+test-lib--git dir "rev-parse" "HEAD"))
           (before (+test-lib--tree theirs))
           (replaced (lambda (target &rest args)
                       (when (file-directory-p deps) (delete-directory deps t))
                       (make-symbolic-link target deps)
                       (should (equal (+test-lib--git dir "status" "--porcelain") "?? .deps"))
                       (let ((run (apply #'+test-lib--check libs (append args (+test-lib--agent libs)))))
                         (should (eql (car run) 0))
                         (should (string-search (format ".deps was a link to %s: the link removed" target) (cdr run)))
                         (should (+test-lib--linked-deps-p libs dir))
                         (cdr run)))))
      (should before)
      (funcall replaced theirs "--link-deps")
      (should (equal (+test-lib--tree theirs) before))
      (funcall replaced (concat libs "gone") "--link-deps")
      ;; The dependencies as they are: what changes there is the repair's.
      (funcall replaced theirs "--no-update")
      (should (equal (+test-lib--tree theirs) before))
      (funcall replaced theirs "--from" "test")
      (should (equal (+test-lib--tree theirs) before))
      (delete-directory (concat libs "stamps") t)
      (should (string-search "for lib-push.sh: every check passed on" (funcall replaced theirs)))
      (should (equal (+test-lib--stamped libs "passed") (list head))))))

(ert-deftest lib-scripts/the-working-copy-s-deps-link-left ()
  "The working copy's .deps a link of the user's: left as it is, by
--link-deps (which says so) and by a check."
  (let* ((libs (+test-lib--libs))
         (deps (expand-file-name "agent-workflow/.deps" libs))
         (elsewhere (concat libs "elsewhere")))
    (rename-file deps elsewhere)
    (make-symbolic-link elsewhere deps)
    (let* ((before (+test-lib--tree elsewhere))
           (run (+test-lib--check libs "--link-deps")))
      (should (eql (car run) 0))
      (should (string-search "its .deps left as it is" (cdr run)))
      (should (equal (file-symlink-p deps) elsewhere))
      (should-not (+test-lib--calls libs))
      (should (eql (car (+test-lib--check libs "--no-update")) 0))
      (should (equal (file-symlink-p deps) elsewhere))
      (should (equal (+test-lib--tree elsewhere) before)))))

(ert-deftest lib-scripts/a-push-from-an-agent-s-worktree ()
  "From an agent's worktree: its branch's commit, every check passed on
it, pushed; the working copy's main moved to it (the branch then in main,
for agent-workspace to remove the worktree), then reloaded from the
working copy, the new file linked."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (copy (expand-file-name "agent-workflow/" libs)))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let* ((dir (+test-lib--worktree libs "agent-workflow"))
           (first (+test-lib--on-github libs "agent-workflow"))
           (head (+test-lib--commit libs dir "agent-workflow-new.el"
                                    ";;; agent-workflow-new.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-new)\n")))
      (should (eql (car (apply #'+test-lib--check libs (+test-lib--agent libs))) 0))
      (let ((run (apply #'+test-lib--push libs build (+test-lib--agent libs))))
        (should (eql (car run) 0))
        (should (string-search (format "your worktree, %s\n  ✔ on feat/doom-x-y, nothing uncommitted: %s Change agent-workflow-new.el"
                                       dir (substring head 0 7))
                               (cdr run)))
        (should (string-search (format "its GitHub's main at %s First: 1 commit(s) to push" (substring first 0 7))
                               (cdr run)))
        (should (equal (+test-lib--on-github libs "agent-workflow") head))
        ;; The working copy's main moved to it, its branch in it.
        (should (equal (+test-lib--git copy "rev-parse" "main") head))
        (should (equal (+test-lib--git copy "status" "--porcelain") ""))
        (should (file-exists-p (expand-file-name "agent-workflow-new.el" copy)))
        (should (equal (+test-lib--git copy "branch" "--merged" "main" "--format=%(refname:short)" "feat/doom-x-y")
                       "feat/doom-x-y"))
        (should (string-search (format "moved to %s Change agent-workflow-new.el" (substring head 0 7)) (cdr run)))
        (should (string-search "your branch is in its main: your worktree goes once the issue is closed" (cdr run)))
        ;; Reloaded from the working copy.
        (should (string-match-p "linked agent-workflow-new\\.el" (cdr run)))
        (should (string-search "(name \"agent-workflow\")" (cadr (+test-lib--forms libs))))))))

(ert-deftest lib-scripts/two-builders-checks ()
  "Two builders' worktrees of the same library, one's commit checked,
then the other's: both pushed, without another check run (the second's
branch on the first's, its GitHub's main not moved under it). A commit
since the check, refused: the last pass of its history said, not the
other builder's, checked after it."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (linus (+test-lib--agent libs))
         (ken (+test-lib--agent libs "ken")))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let* ((mine (+test-lib--worktree libs "agent-workflow"))
           (first (+test-lib--commit libs mine "a.txt" "a\n"))
           (theirs (+test-lib--worktree libs "agent-workflow" "ken" "feat/doom-z-w" "feat/doom-x-y"))
           (second (+test-lib--commit libs theirs "b.txt" "b\n")))
      (should (eql (car (apply #'+test-lib--check libs linus)) 0))
      (should (eql (car (apply #'+test-lib--check libs ken)) 0))
      (should (equal (+test-lib--stamped libs "passed") (sort (list first second) #'string<)))
      ;; A commit of linus's since: refused, its last pass linus's, not ken's.
      (let* ((since (+test-lib--commit libs mine "c.txt" "c\n"))
             (run (apply #'+test-lib--push libs build linus)))
        (should (eql (car run) 1))
        (should (string-search (format "lib-check.sh hasn't passed on %s Change c.txt" (substring since 0 7)) (cdr run)))
        (should (string-search (format "it passed last on %s Change a.txt" (substring first 0 7)) (cdr run)))
        (+test-lib--git mine "reset" "-q" "--hard" first))
      ;; linus's, checked before ken's: pushed.
      (let ((run (apply #'+test-lib--push libs build linus)))
        (should (eql (car run) 0))
        (should (string-search "every check passed on it" (cdr run)))
        (should (equal (+test-lib--on-github libs "agent-workflow") first)))
      ;; Then ken's, on it: pushed too.
      (let ((run (apply #'+test-lib--push libs build ken)))
        (should (eql (car run) 0))
        (should (string-search "every check passed on it" (cdr run)))
        (should (equal (+test-lib--on-github libs "agent-workflow") second))
        (should (equal (+test-lib--git copy "rev-parse" "main") second))))))

(ert-deftest lib-scripts/a-push-from-an-agent-s-worktree-refused ()
  "From an agent's worktree, refused, saying why, nothing pushed nor
reloaded, the working copy's main where it was: uncommitted changes in the
worktree, or in the working copy (the user's); the working copy on a
detached HEAD, or its main with a commit the branch hasn't; the agent's agent-ui
worktree's commits not on its GitHub. Its GitHub moved: the branch
rebased, checked again, then pushed; its commits conflicting: left as they
were."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (agent (+test-lib--agent libs))
         (refused (lambda (says)
                    (let ((main (+test-lib--git copy "rev-parse" "main"))
                          (run (apply #'+test-lib--push libs build agent)))
                      (should (eql (car run) 1))
                      (should (string-search says (cdr run)))
                      (should (string-search "lib-push.sh: agent-workflow not pushed: " (cdr run)))
                      (should (equal (+test-lib--git copy "rev-parse" "main") main))
                      (should-not (+test-lib--forms libs))
                      (cdr run)))))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let* ((first (+test-lib--on-github libs "agent-workflow"))
           (dir (+test-lib--worktree libs "agent-workflow")))
      (+test-lib--commit libs dir "a.txt" "a\n")
      (should (eql (car (apply #'+test-lib--check libs agent)) 0))
      ;; Uncommitted changes in the worktree.
      (+test-lib--write (expand-file-name "notes.txt" dir) "x\n")
      (funcall refused "uncommitted changes in your worktree: commit them, then lib-check.sh agent-workflow")
      (delete-file (expand-file-name "notes.txt" dir))
      ;; In the working copy: the user's.
      (+test-lib--write (expand-file-name "notes.txt" copy) "x\n")
      (funcall refused (format "uncommitted changes in %s, whose main it moves: the user's"
                               (directory-file-name copy)))
      (delete-file (expand-file-name "notes.txt" copy))
      ;; The working copy on a detached HEAD.
      (+test-lib--git copy "checkout" "-q" "--detach")
      (funcall refused "is on a detached HEAD, not a branch")
      (+test-lib--git copy "checkout" "-q" "main")
      ;; A commit of the working copy's main the branch hasn't.
      (let ((own (+test-lib--commit libs "agent-workflow" "own.txt" "own\n")))
        (should (string-search (format "    %s Change own.txt\n" (substring own 0 7))
                               (funcall refused "main has 1 commit(s) ")))
        (+test-lib--git copy "reset" "-q" "--hard" "HEAD~1"))
      ;; Its worktree of agent-ui, on its branch, with a commit not on its
      ;; GitHub.
      (let ((its-ui (+test-lib--worktree libs "agent-ui")))
        (+test-lib--commit libs its-ui "agent-ui.el" "(provide 'agent-ui) ;; new\n")
        (funcall refused "agent-ui has 1 commit(s) not on its GitHub, and agent-workflow was checked against them: lib-push.sh agent-ui first")
        (+test-lib--git its-ui "checkout" "-q" "-b" "feat/doom-q-r"))
      (should (equal (+test-lib--on-github libs "agent-workflow") first))
      ;; Its GitHub moved: the branch rebased on it, refused; checked
      ;; again, pushed, the working copy's main moved.
      (let ((other (expand-file-name "other/" libs)))
        (+test-lib--git libs "clone" "-q" (expand-file-name "github/agent-workflow.git" libs) other)
        (+test-lib--write (expand-file-name "c.txt" other) "c\n")
        (+test-lib--git other "add" "c.txt")
        (+test-lib--git other "commit" "-q" "-m" "Theirs")
        (+test-lib--git other "push" "-q" "origin" "main")
        (funcall refused "its GitHub's main moved (1 new commits): rebased on it, now at ")
        (should (equal (+test-lib--git dir "log" "--format=%s" "-3") "Change a.txt\nTheirs\nFirst"))
        (should (eql (car (apply #'+test-lib--check libs agent)) 0))
        (should (eql (car (apply #'+test-lib--push libs build agent)) 0))
        (should (equal (+test-lib--on-github libs "agent-workflow") (+test-lib--git dir "rev-parse" "HEAD")))
        (should (equal (+test-lib--git copy "rev-parse" "main") (+test-lib--git dir "rev-parse" "HEAD")))
        (delete-file (expand-file-name "forms.log" libs))
        ;; Moved, its commits conflicting with theirs: left as they were.
        (+test-lib--git other "pull" "-q" "--rebase" "origin" "main")
        (+test-lib--write (expand-file-name "c.txt" other) "theirs\n")
        (+test-lib--git other "commit" "-q" "-am" "Theirs again")
        (+test-lib--git other "push" "-q" "origin" "main")
        (let ((mine (+test-lib--commit libs dir "c.txt" "mine\n")))
          (funcall refused (format "left as they were. Rebase them (git -C %s rebase origin/main), then lib-check.sh agent-workflow"
                                   dir))
          (should (equal (+test-lib--git dir "rev-parse" "HEAD") mine))
          (should (equal (+test-lib--git dir "status" "--porcelain") "")))))))

;; ====== THE WORKING COPY ON ANOTHER BRANCH ======

(defun +test-lib--refs (libs)
  "Every ref of agent-workflow's GitHub (of LIBS), with its commit."
  (+test-lib--git (expand-file-name "github/agent-workflow.git" libs) "for-each-ref"))

(ert-deftest lib-scripts/landed-on-the-working-copy-s-branch ()
  "The working copy on another branch than main: an agent's commit every
check passed on lands on that branch and is loaded; nothing is pushed, its
GitHub not even reached, agent-ui's commits not on theirs no matter. Again:
nothing to land, loaded. No Emacs: 3, landed all the same. The user merges
the branch into main: pushed from there, as any commit of main."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (remote (expand-file-name "github/agent-workflow.git" libs))
         (agent (+test-lib--agent libs)))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (+test-lib--commit libs "agent-ui" "agent-ui.el" "(provide 'agent-ui) ;; new\n")
    (+test-lib--git copy "checkout" "-q" "-b" "feat/big")
    (let* ((refs (+test-lib--refs libs))
           (first (+test-lib--git copy "rev-parse" "main"))
           (started (+test-lib--commit libs "agent-workflow" "started.txt" "x\n"))
           (dir (+test-lib--worktree libs "agent-workflow" nil nil "feat/big"))
           (head (+test-lib--commit libs dir "agent-workflow-new.el"
                                    ";;; agent-workflow-new.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-new)\n")))
      (should (eql (car (apply #'+test-lib--check libs agent)) 0))
      ;; Its GitHub out of reach: not asked.
      (rename-file remote (concat remote ".away"))
      (let ((run (apply #'+test-lib--push libs build agent)))
        (should (eql (car run) 0))
        (should (string-search (format "on feat/big, nothing uncommitted: %s Change started.txt" (substring started 0 7))
                               (cdr run)))
        (should (string-search (format "    %s Change agent-workflow-new.el\n  ✔ 1 commit(s) to land" (substring head 0 7))
                               (cdr run)))
        (should (string-search "nothing pushed to its GitHub: feat/big is the user's to merge into main and push" (cdr run)))
        (should (string-search (format "feat/big\n  ✔ moved to %s Change agent-workflow-new.el" (substring head 0 7))
                               (cdr run)))
        (should (string-search "your branch is in its feat/big: your worktree goes once the issue is closed" (cdr run)))
        (should-not (string-search "==> Pushed" (cdr run)))
        (should (string-match-p "linked agent-workflow-new\\.el" (cdr run)))
        (should (string-search "(name \"agent-workflow\")" (cadr (+test-lib--forms libs)))))
      (should (equal (+test-lib--git copy "symbolic-ref" "--short" "HEAD") "feat/big"))
      (should (equal (+test-lib--git copy "rev-parse" "feat/big") head))
      (should (equal (+test-lib--git copy "rev-parse" "main") first))
      (should (equal (+test-lib--git copy "status" "--porcelain") ""))
      ;; Again, from the worktree and from the working copy itself.
      (dolist (env (list agent nil))
        (delete-file (expand-file-name "forms.log" libs))
        (let ((run (apply #'+test-lib--push libs build env)))
          (should (eql (car run) 0))
          (should (string-search (format "nothing to land: it's at %s" (substring head 0 7)) (cdr run)))
          (should (= (length (+test-lib--forms libs)) 2))))
      ;; Another, no Emacs to load it into.
      (let ((next (+test-lib--commit libs dir "b.txt" "b\n")))
        (should (eql (car (apply #'+test-lib--check libs agent)) 0))
        (let ((run (apply #'+test-lib--push libs build "NO_SERVER=1" agent)))
          (should (eql (car run) 3))
          (should (string-search "'s feat/big, not loaded: no Emacs to reach" (cdr run)))
          (should (equal (+test-lib--git copy "rev-parse" "feat/big") next))))
      (rename-file (concat remote ".away") remote)
      (should (equal (+test-lib--refs libs) refs))
      ;; The user merges it into main: checked and pushed as today, main alone.
      (+test-lib--git (expand-file-name "agent-ui" libs) "push" "-q" "origin" "main")
      (+test-lib--git copy "checkout" "-q" "main")
      (+test-lib--git copy "merge" "-q" "--no-ff" "-m" "The big change" "feat/big")
      (let ((merge (+test-lib--git copy "rev-parse" "HEAD")))
        (let ((run (+test-lib--push libs build)))
          (should (eql (car run) 1))
          (should (string-search (format "lib-check.sh hasn't passed on %s The big change" (substring merge 0 7)) (cdr run))))
        (should (equal (+test-lib--refs libs) refs))
        (should (eql (car (+test-lib--check libs)) 0))
        (let ((run (+test-lib--push libs build)))
          (should (eql (car run) 0))
          (should (string-search "4 commit(s) to push" (cdr run)))
          (should (string-search (format "==> Pushed\n  ✔ %s The big change\n" (substring merge 0 7)) (cdr run))))
        (should (equal (+test-lib--git remote "for-each-ref" "--format=%(objectname) %(refname)")
                       (concat merge " refs/heads/main")))))))

(ert-deftest lib-scripts/landing-refused ()
  "The working copy on another branch, refused, saying why, nothing landed,
pushed nor loaded: uncommitted changes in the worktree or in the working
copy, no recorded pass (from the worktree, or from the working copy
itself), a detached HEAD; the branch moved: the agent's rebased on it, its
commits kept, checked again, then landed; its commits conflicting: left as
they were."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (copy (expand-file-name "agent-workflow/" libs))
         (agent (+test-lib--agent libs))
         (refused (lambda (says &optional env)
                    (let ((branches (+test-lib--git copy "for-each-ref" "refs/heads/main" "refs/heads/feat/big"))
                          (refs (+test-lib--refs libs))
                          (run (apply #'+test-lib--push libs build env)))
                      (should (eql (car run) 1))
                      (should (string-search says (cdr run)))
                      (should (string-match-p "lib-push\\.sh: agent-workflow not \\(landed\\|pushed\\): " (cdr run)))
                      (should (equal (+test-lib--git copy "for-each-ref" "refs/heads/main" "refs/heads/feat/big") branches))
                      (should (equal (+test-lib--refs libs) refs))
                      (should-not (+test-lib--forms libs))
                      (cdr run)))))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (+test-lib--git copy "checkout" "-q" "-b" "feat/big")
    (let* ((dir (+test-lib--worktree libs "agent-workflow" nil nil "feat/big"))
           (head (+test-lib--commit libs dir "a.txt" "a\n")))
      ;; No recorded pass.
      (funcall refused (format "not landed: lib-check.sh hasn't passed on %s Change a.txt" (substring head 0 7)) agent)
      (should (eql (car (apply #'+test-lib--check libs agent)) 0))
      ;; Uncommitted changes, in the worktree, then in the working copy.
      (+test-lib--write (expand-file-name "notes.txt" dir) "x\n")
      (funcall refused "uncommitted changes in your worktree" agent)
      (delete-file (expand-file-name "notes.txt" dir))
      (+test-lib--write (expand-file-name "notes.txt" copy) "x\n")
      (funcall refused (format "uncommitted changes in %s, whose feat/big it moves: the user's" (directory-file-name copy))
               agent)
      (delete-file (expand-file-name "notes.txt" copy))
      ;; A detached HEAD.
      (+test-lib--git copy "checkout" "-q" "--detach")
      (funcall refused "is on a detached HEAD, not a branch" agent)
      (+test-lib--git copy "checkout" "-q" "feat/big")
      ;; The branch moved: rebased on it, then checked, then landed.
      (let ((theirs (+test-lib--commit libs "agent-workflow" "c.txt" "c\n")))
        (funcall refused "not landed: lib-check.sh hasn't passed on")
        (let ((said (funcall refused "'s feat/big moved (1 new commits): rebased on it, now at " agent)))
          (should (string-search "lib-check.sh agent-workflow on it, then lib-push.sh agent-workflow" said)))
        (should (equal (+test-lib--git dir "log" "--format=%s" "-3") "Change a.txt\nChange c.txt\nFirst"))
        (funcall refused "lib-check.sh hasn't passed on" agent)
        (should (eql (car (apply #'+test-lib--check libs agent)) 0))
        (should (eql (car (apply #'+test-lib--push libs build agent)) 0))
        (should (equal (+test-lib--git copy "rev-parse" "feat/big") (+test-lib--git dir "rev-parse" "HEAD")))
        (should (equal (+test-lib--git copy "rev-parse" "feat/big~1") theirs))
        (delete-file (expand-file-name "forms.log" libs)))
      ;; Moved, its commits conflicting: left as they were.
      (+test-lib--commit libs "agent-workflow" "c.txt" "theirs\n")
      (let ((mine (+test-lib--commit libs dir "c.txt" "mine\n")))
        (funcall refused (format "left as they were. Rebase them (git -C %s rebase feat/big), then lib-check.sh agent-workflow"
                                 dir)
                 agent)
        (should (equal (+test-lib--git dir "rev-parse" "HEAD") mine))
        (should (equal (+test-lib--git dir "status" "--porcelain") ""))))))

(ert-deftest lib-scripts/pushed-first-on-another-branch ()
  "A library on main, checked against agent-ui's commits not on its GitHub,
agent-ui's working copy on another branch: refused, saying they're the
user's to merge and push, not to run lib-push.sh, which wouldn't push them."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs)))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (+test-lib--git (expand-file-name "agent-ui" libs) "checkout" "-q" "-b" "feat/big")
    (+test-lib--commit libs "agent-ui" "agent-ui.el" "(provide 'agent-ui) ;; new\n")
    (let ((run (+test-lib--push libs build)))
      (should (eql (car run) 1))
      (should (string-search "its working copy is on feat/big, the user's to merge into main and push first" (cdr run)))
      (should-not (string-search "lib-push.sh agent-ui first" (cdr run)))
      (should-not (+test-lib--forms libs)))))

;; ====== A LIBRARY BUILT ON AGENT-WORKSPACE ======

(defun +test-lib--telegram (libs &optional name)
  "A stand-in agent-workspace-telegram (or NAME) in LIBS, built on
agent-workspace (its main file there): its Makefile noting each target with
the Agent UI and Agent workspace it's given, its main file. Its folder."
  (let* ((name (or name "agent-workspace-telegram"))
         (dir (expand-file-name (concat name "/") libs)))
    (+test-lib--write (expand-file-name "agent-workspace/agent-workspace.el" libs) "(provide 'agent-workspace)\n")
    (+test-lib--write (expand-file-name "Makefile" dir)
                      (string-replace "agent-workflow.el agent-workflow-extra.el" (concat name ".el")
                                      (string-replace "AGENT_UI=$(AGENT_UI)\""
                                                      "AGENT_UI=$(AGENT_UI) AGENT_WORKSPACE=$(AGENT_WORKSPACE)\""
                                                      +test-lib--makefile)))
    (+test-lib--write (expand-file-name (concat name ".el") dir)
                      (format ";;; %s.el --- x  -*- lexical-binding: t; -*-\n(provide '%s)\n" name name))
    dir))

(defun +test-lib--check-telegram (libs &rest args)
  "lib-check.sh on agent-workspace-telegram of LIBS, ARGS added, as
`+test-lib--check' runs it on agent-workflow: (STATUS . OUTPUT)."
  (apply #'+test-lib--run +test-lib--check
         (cons "agent-workspace-telegram" (cdr (+test-lib--check-args libs args)))))

(ert-deftest lib-scripts/agent-workspace-telegram-checked-on-agent-workspace ()
  "agent-workspace-telegram checked against Agent workspace's working copy
\(AGENT_WORKSPACE) as well as Agent UI's; from an agent's worktree, against
its worktree of agent-workspace on the same branch, .deps/agent-workspace
linked to it; on another branch, against the working copy's."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--telegram libs))
         (given (lambda (ui workspace) (format "deps AGENT_UI=%s AGENT_WORKSPACE=%s" ui workspace)))
         (ui (concat libs "agent-ui"))
         (workspace (concat libs "agent-workspace")))
    (+test-lib--github libs "agent-workspace")
    (+test-lib--github libs "agent-workspace-telegram")
    (let ((run (+test-lib--check-telegram libs)))
      (should (eql (car run) 0))
      (should (string-search "agent-workspace-telegram: every check passed" (cdr run))))
    (should (equal (car (+test-lib--calls libs dir)) (funcall given ui workspace)))
    (let ((mine (+test-lib--worktree libs "agent-workspace-telegram"))
          (its-workspace (+test-lib--worktree libs "agent-workspace")))
      (+test-lib--commit libs mine "a.txt" "a\n")
      (should (eql (car (apply #'+test-lib--check-telegram libs (+test-lib--agent libs))) 0))
      (should (equal (car (+test-lib--calls libs mine)) (funcall given ui its-workspace)))
      (should (equal (file-symlink-p (expand-file-name ".deps/agent-workspace" mine)) its-workspace))
      ;; Its worktree of agent-workspace on another branch: the working copy's.
      (+test-lib--git its-workspace "checkout" "-q" "-b" "feat/doom-q-r")
      (delete-file (expand-file-name "calls.log" mine))
      (should (eql (car (apply #'+test-lib--check-telegram libs (+test-lib--agent libs))) 0))
      (should (equal (car (+test-lib--calls libs mine)) (funcall given ui workspace)))
      (should (equal (file-symlink-p (expand-file-name ".deps/agent-workspace" mine)) workspace)))))

(ert-deftest lib-scripts/a-new-library-s-first-push ()
  "A new library's GitHub, empty (no branch yet): its first push, every
commit of its main, once every check passed on it, and agent-workspace's
commits it was checked against are on their GitHub (agent-ui's too). Its
GitHub with branches but no main: refused."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--telegram libs))
         (remote (expand-file-name "github/agent-workspace-telegram.git" libs))
         (push (lambda ()
                 (+test-lib--run +test-lib--push "agent-workspace-telegram" "NO_SERVER=1"
                                 (concat "AGENT_LIBS=" libs) (concat "LIB_CHECK_STAMPS=" libs "stamps")
                                 (concat "EMACSCLIENT=" (+test-lib--client libs libs)))))
         (refused (lambda (says)
                    (let ((run (funcall push)))
                      (should (eql (car run) 1))
                      (should (string-search says (cdr run)))
                      (should (string-search "lib-push.sh: agent-workspace-telegram not pushed: " (cdr run)))
                      (should (equal (+test-lib--git remote "for-each-ref") ""))
                      (cdr run)))))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workspace")
    ;; Its working copy: a commit on main, its GitHub empty.
    (make-directory remote t)
    (+test-lib--git remote "init" "-q" "--bare")
    (+test-lib--write (expand-file-name ".gitignore" dir) "*.elc\n*.log\n/.deps/\n")
    (+test-lib--git dir "init" "-q")
    (+test-lib--git dir "remote" "add" "origin" remote)
    (+test-lib--git dir "add" "-A")
    (+test-lib--git dir "commit" "-q" "-m" "First")
    (let ((head (+test-lib--git dir "rev-parse" "HEAD")))
      ;; Not checked yet.
      (should (string-search "its GitHub is empty: its first push"
                             (funcall refused (format "lib-check.sh hasn't passed on %s First" (substring head 0 7)))))
      (should (eql (car (+test-lib--check-telegram libs)) 0))
      ;; agent-workspace's commits, checked against, first.
      (+test-lib--commit libs "agent-workspace" "agent-workspace.el" "(provide 'agent-workspace) ;; new\n")
      (funcall refused "agent-workspace has 1 commit(s) not on its GitHub, and agent-workspace-telegram was checked against them: lib-push.sh agent-workspace first")
      (+test-lib--git (expand-file-name "agent-workspace" libs) "push" "-q" "origin" "main")
      ;; Its GitHub with a branch, but no main.
      (+test-lib--git dir "push" "-q" "origin" "HEAD:refs/heads/other")
      (let ((run (funcall push)))
        (should (eql (car run) 1))
        (should (string-search "lib-push.sh: agent-workspace-telegram not pushed: its GitHub has no main" (cdr run))))
      (+test-lib--git dir "push" "-q" "origin" ":refs/heads/other")
      ;; Pushed, its first: no Emacs to load it into, 3.
      (let ((run (funcall push)))
        (should (eql (car run) 3))
        (should (string-search "agent-ui's commits all on its GitHub" (cdr run)))
        (should (string-search "agent-workspace's commits all on its GitHub" (cdr run)))
        (should (string-search "its GitHub is empty: its first push" (cdr run)))
        (should (string-search "1 commit(s) to push, its first" (cdr run)))
        (should (string-search (format "==> Pushed\n  ✔ %s First\n" (substring head 0 7)) (cdr run)))
        (should (equal (+test-lib--on-github libs "agent-workspace-telegram") head))
        (should (string-search "agent-workspace-telegram pushed, not loaded: no Emacs to reach" (cdr run)))))))

;; ====== A NEW LIBRARY, NOTHING IN IT YET ======

(defun +test-lib--remote-empty (libs &optional commit)
  "A working copy of agent-workspace-remote in LIBS with nothing in it, as
its repository begins, its GitHub (the test's) empty; COMMIT: an empty
commit on its main. Its folder."
  (let ((dir (expand-file-name "agent-workspace-remote/" libs))
        (remote (expand-file-name "github/agent-workspace-remote.git" libs)))
    (make-directory dir t)
    (make-directory remote t)
    (+test-lib--git remote "init" "-q" "--bare")
    (+test-lib--git dir "init" "-q")
    (+test-lib--git dir "remote" "add" "origin" remote)
    (when commit (+test-lib--git dir "commit" "-q" "--allow-empty" "-m" "Begun"))
    dir))

(ert-deftest lib-scripts/a-new-library-s-empty-repository ()
  "agent-workspace-remote's repository with nothing in it, no commit or an
empty one: lib-check.sh says it has no Makefile, lib-push.sh and
lib-reload.sh no main file, 2 each; flow-publish.sh has nothing to do."
  (dolist (commit '(nil t))
    (ert-info ((format "commit: %s" commit))
      (let* ((libs (+test-lib--libs))
             (dir (directory-file-name (+test-lib--remote-empty libs commit))))
        (dolist (case `((,+test-lib--check . "lib-check.sh: no Makefile in ")
                        (,+test-lib--push . "lib-push.sh: no agent-workspace-remote.el in ")
                        (,+test-lib--reload . "lib-reload.sh: no agent-workspace-remote.el in ")))
          (let ((run (+test-lib--run (car case) (concat "AGENT_LIBS=" libs) "agent-workspace-remote")))
            (should (eql (car run) 2))
            (should (string-search (concat (cdr case) dir) (cdr run)))))
        (let ((run (+test-lib--run (expand-file-name "scripts/flow-publish.sh" +test-root)
                                   (concat "AGENT_LIBS=" libs) (concat "LIB_PUBLISH_DIR=" libs "publish")
                                   "AGENT_WORKSPACE_BRANCH=feat/x-y")))
          (should (eql (car run) 0))
          (should (string-search "nothing to publish" (cdr run))))))))

(ert-deftest lib-scripts/a-new-library-s-first-push-from-a-worktree ()
  "agent-workspace-remote's first push, from an agent's worktree, its working
copy with an empty commit alone: checked against Agent UI's and Agent
workspace's working copies; refused while agent-workspace's commits aren't
on their GitHub; then both commits pushed, the working copy's main moved."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--remote-empty libs t))
         (push (lambda ()
                 (apply #'+test-lib--run +test-lib--push "agent-workspace-remote" "NO_SERVER=1"
                        (concat "AGENT_LIBS=" libs) (concat "LIB_CHECK_STAMPS=" libs "stamps")
                        (concat "EMACSCLIENT=" (+test-lib--client libs libs))
                        (+test-lib--agent libs)))))
    (+test-lib--write (expand-file-name "agent-workspace/agent-workspace.el" libs) "(provide 'agent-workspace)\n")
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workspace")
    (let ((mine (+test-lib--worktree libs "agent-workspace-remote")))
      (+test-lib--write (expand-file-name ".gitignore" mine) "*.elc\n*.log\n/.deps/\n")
      (+test-lib--write (expand-file-name "Makefile" mine)
                        (string-replace "agent-workflow.el agent-workflow-extra.el" "agent-workspace-remote.el"
                                        (string-replace "AGENT_UI=$(AGENT_UI)\""
                                                        "AGENT_UI=$(AGENT_UI) AGENT_WORKSPACE=$(AGENT_WORKSPACE)\""
                                                        +test-lib--makefile)))
      (+test-lib--write (expand-file-name "agent-workspace-remote.el" mine)
                        ";;; agent-workspace-remote.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workspace-remote)\n")
      (+test-lib--git mine "add" "-A")
      (+test-lib--git mine "commit" "-q" "-m" "The package")
      (let ((run (apply #'+test-lib--run +test-lib--check
                        (cons "agent-workspace-remote"
                              (cdr (+test-lib--check-args libs (+test-lib--agent libs)))))))
        (should (eql (car run) 0)))
      (should (equal (car (+test-lib--calls libs mine))
                     (format "deps AGENT_UI=%sagent-ui AGENT_WORKSPACE=%sagent-workspace" libs libs)))
      (+test-lib--commit libs "agent-workspace" "agent-workspace.el" "(provide 'agent-workspace) ;; new\n")
      (let ((run (funcall push)))
        (should (eql (car run) 1))
        (should (string-search "agent-workspace has 1 commit(s) not on its GitHub, and agent-workspace-remote was checked against them" (cdr run))))
      (+test-lib--git (expand-file-name "agent-workspace" libs) "push" "-q" "origin" "main")
      (let ((run (funcall push))
            (head (+test-lib--git mine "rev-parse" "HEAD")))
        ;; Pushed; no Emacs to load it into.
        (should (eql (car run) 3))
        (should (string-search "2 commit(s) to push, its first" (cdr run)))
        (should (equal (+test-lib--on-github libs "agent-workspace-remote") head))
        (should (equal (+test-lib--git dir "rev-parse" "main") head))
        (should (file-exists-p (expand-file-name "agent-workspace-remote.el" dir)))))))

;; ====== A LIBRARY BUILT ON AGENT-SHELL ALONE ======

(ert-deftest lib-scripts/agent-panel-stands-alone ()
  "agent-panel, built on agent-shell alone: checked without Agent UI (no
AGENT_UI given), and pushed while agent-ui has commits not on its GitHub,
nothing of agent-ui's asked."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-panel/" libs)))
    (+test-lib--write (expand-file-name "Makefile" dir)
                      (string-replace "agent-workflow.el agent-workflow-extra.el" "agent-panel.el"
                                      +test-lib--makefile))
    (+test-lib--write (expand-file-name "agent-panel.el" dir)
                      ";;; agent-panel.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-panel)\n")
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-panel")
    ;; agent-ui ahead of its GitHub: no matter to agent-panel.
    (+test-lib--commit libs "agent-ui" "agent-ui.el" "(provide 'agent-ui) ;; new\n")
    (+test-lib--commit libs "agent-panel" "agent-panel.el"
                       ";;; agent-panel.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-panel) ;; new\n")
    (let ((run (apply #'+test-lib--run +test-lib--check
                      (cons "agent-panel" (cdr (+test-lib--check-args libs nil))))))
      (should (eql (car run) 0))
      (should (string-search "agent-panel: every check passed" (cdr run))))
    (should (equal (car (+test-lib--calls libs dir)) "deps AGENT_UI="))
    (let ((run (+test-lib--run +test-lib--push "agent-panel" "NO_SERVER=1"
                               (concat "AGENT_LIBS=" libs) (concat "LIB_CHECK_STAMPS=" libs "stamps")
                               (concat "EMACSCLIENT=" (+test-lib--client libs libs)))))
      (should (eql (car run) 3))
      (should-not (string-search "agent-ui" (cdr run)))
      (should (equal (+test-lib--on-github libs "agent-panel")
                     (+test-lib--git dir "rev-parse" "HEAD"))))))

(ert-deftest lib-scripts/a-license-before-the-first-push ()
  "melpazoid's \"Add a LICENSE file\" (GitHub's API, seeing no license in an
empty repository) taken as information, said, the check passed: only while
the library's GitHub is empty, its LICENSE committed, and it's melpazoid's
one error or warning (as melpazoid marks them, in colour)."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--telegram libs))
         (remote (expand-file-name "github/agent-workspace-telegram.git" libs))
         (license "\n━ Package and license:\n- \e[31mError\e[0m: Add a LICENSE file to the repository.  (See https://github.com/licensee/licensee)\n- agent-workspace-telegram.el   GPL*, 45 loc\n")
         (check (lambda (text)
                  (+test-lib--check-telegram libs "FAIL_AT=melpazoid" "--from" "melpazoid"
                                             (concat "MELPAZOID_REPORT=" (+test-lib--report libs text)))))
         (failed (lambda (text)
                   (let ((run (funcall check text)))
                     (should (eql (car run) 1))
                     (should (string-search "melpazoid failed" (cdr run)))
                     (should-not (string-search "taken as information" (cdr run)))))))
    (make-directory remote t)
    (+test-lib--git remote "init" "-q" "--bare")
    (+test-lib--write (expand-file-name ".gitignore" dir) "*.elc\n*.log\n/.deps/\n")
    (+test-lib--git dir "init" "-q")
    (+test-lib--git dir "remote" "add" "origin" remote)
    (+test-lib--git dir "add" "-A")
    (+test-lib--git dir "commit" "-q" "-m" "First")
    ;; No LICENSE committed.
    (funcall failed (concat +test-lib--clean-report license))
    (+test-lib--commit libs "agent-workspace-telegram" "LICENSE" "GNU GENERAL PUBLIC LICENSE\n")
    ;; Its one error, the GitHub empty: information, said.
    (let ((run (funcall check (concat +test-lib--clean-report license))))
      (should (eql (car run) 0))
      (should (string-search "melpazoid: its GitHub empty, its LICENSE committed: melpazoid's \"Add a LICENSE file\" taken as information"
                             (cdr run))))
    ;; Another error or warning beside it.
    (funcall failed (concat +test-lib--clean-report license "- \e[33mWarning\e[0m: agent-workspace-telegram.el:3: x\n"))
    ;; Its GitHub not empty.
    (+test-lib--git dir "push" "-q" "origin" "main")
    (funcall failed (concat +test-lib--clean-report license))))

;; ====== FLOW-PUBLISH ======

(defconst +test-lib--publish (expand-file-name "scripts/flow-publish.sh" +test-root))

(defun +test-lib--publish-client (libs)
  "A stand-in emacsclient in LIBS for every library there: each has a
build folder (builds/NAME), its main file linked. Each load noted in
loads.log, its library named; failing with LOAD_FAILS set, a struct changed with STRUCTS, no server with
NO_SERVER. Its file."
  (dolist (file (file-expand-wildcards (concat libs "agent-*/agent-*.el")))
    (let ((name (file-name-base file)))
      (when (equal name (file-name-nondirectory (directory-file-name (file-name-directory file))))
        (make-directory (concat libs "builds/" name) t)
        (make-symbolic-link file (format "%sbuilds/%s/%s.el" libs name name) t))))
  (+test-lib--write (concat libs "packages.el")
                    (mapconcat (lambda (name) (format "(package! %s :recipe (:local-repo \"~/dev/%s\"))\n" name name))
                               '("agent-ui" "agent-workflow" "agent-workspace" "agent-workspace-telegram"
                                 "agent-workspace-remote")
                               ""))
  (+test-lib--write (concat libs "publish-client")
                    (format "#!/bin/sh
[ -n \"$NO_SERVER\" ] && exit 1
libs=%s
case \"$2\" in
  *structs-changed*) printf '\"%%s\"\\n' \"$STRUCTS\" ;;
  *locate-library*)
    name=$(printf '%%s' \"$2\" | sed 's/.*locate-library \"\\([^\"]*\\)\".*/\\1/')
    printf '\"%%s|%%s\"\\n' \"${libs}builds/$name/$name.elc\" %s ;;
  *)
    printf '%%s' \"$2\" | sed -n 's/.*(name \"\\([^\"]*\\)\").*/\\1/p' >> \"${libs}loads.log\"
    if [ -n \"$LOAD_FAILS\" ]; then echo '\"error: broken\"'; else echo '\"1 of its files\"'; fi ;;
esac
"
                            (shell-quote-argument libs) (shell-quote-argument +test-lib--emacs))
                    #o755))

(defun +test-lib--runs (libs)
  "What flow-publish.sh's runs have in LIBS now: their folders and locks."
  (and (file-exists-p (concat libs "publish"))
       (directory-files (concat libs "publish") nil "\\`[^.]")))

(defun +test-lib--publish (libs &rest env)
  "flow-publish.sh on LIBS for the branch feat/doom-x-y, ENV (VAR=value
each) over its environment: (STATUS . OUTPUT). Its worktrees are gone
after, whatever its status."
  (let ((run (apply #'+test-lib--run-publish libs env)))
    (should-not (+test-lib--runs libs))
    (should-not (string-search "/publish/" (+test-lib--git (concat libs "agent-workflow") "worktree" "list")))
    run))

(defun +test-lib--run-publish (libs &rest env)
  "As `+test-lib--publish', whatever is there after."
  (apply #'+test-lib--run +test-lib--publish
           (append env
                   (list "AGENT_WORKSPACE_BRANCH=feat/doom-x-y" "AGENT_WORKSPACE_ISSUE=doom-x"
                         (concat "AGENT_LIBS=" libs)
                         (concat "LIB_CHECK_STAMPS=" libs "stamps")
                         (concat "LIB_PUBLISH_DIR=" libs "publish")
                         "LOCK_POLL=0.1"
                         (concat "LOG_DIR=" libs "logs")
                         (concat "MELPAZOID_REPORT=" (+test-lib--report libs +test-lib--clean-report))
                         (concat "PACKAGES=" libs "packages.el")
                         (concat "EMACSCLIENT=" (+test-lib--publish-client libs))))))

(defun +test-lib--loads (libs)
  "The libraries loaded into the stand-in Emacs, in order; forgotten then."
  (let ((log (concat libs "loads.log")))
    (when (file-exists-p log)
      (prog1 (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t)
        (delete-file log)))))

(defun +test-lib--pass (libs name commit)
  "Every check of NAME recorded as passed on COMMIT, in LIBS."
  (+test-lib--write (format "%sstamps/%s/%s/passed" libs name commit) ""))

(defun +test-lib--theirs (libs file text)
  "FILE holding TEXT pushed to agent-workflow's GitHub (of LIBS) by another."
  (let ((other (concat libs "other/")))
    (unless (file-exists-p other)
      (+test-lib--git libs "clone" "-q" (concat libs "github/agent-workflow.git") other))
    (+test-lib--git other "pull" "-q" "--rebase" "origin" "main")
    (+test-lib--commit libs other file text)
    (+test-lib--git other "push" "-q" "origin" "main")))

(defun +test-lib--issue (libs &optional from)
  "agent-ui and agent-workflow of LIBS on their GitHubs, and a commit on
agent-workflow's branch feat/doom-x-y (from main, or FROM) in linus's
worktree: that worktree."
  (+test-lib--github libs "agent-ui")
  (+test-lib--github libs "agent-workflow")
  (when from
    (+test-lib--git (concat libs "agent-workflow") "checkout" "-q" "-b" from))
  (let ((dir (+test-lib--worktree libs "agent-workflow" nil nil from)))
    (+test-lib--commit libs dir "a.txt" "a\n")
    dir))

(ert-deftest lib-scripts/publish-in-order ()
  "Each library with the issue's branch pushed, then loaded: agent-ui
first, agent-workspace before agent-workspace-telegram, which is checked
against them; a library without it left. Again: nothing pushed, 0."
  (let ((libs (+test-lib--libs))
        (names '("agent-ui" "agent-workspace" "agent-workspace-telegram")))
    (+test-lib--telegram libs)
    (dolist (name (cons "agent-workflow" names)) (+test-lib--github libs name))
    (let ((left (+test-lib--on-github libs "agent-workflow"))
          (heads (mapcar (lambda (name)
                           (let ((head (+test-lib--commit libs (+test-lib--worktree libs name) "a.txt" "a\n")))
                             (+test-lib--pass libs name head)
                             head))
                         names)))
      (let ((run (+test-lib--publish libs)))
        (should (eql (car run) 0))
        (should (equal (+test-lib--loads libs) names))
        (should (string-search "==> Published, and in your Emacs\n  ✔ agent-ui, on its GitHub's main: " (cdr run))))
      (should (equal (mapcar (lambda (name) (+test-lib--on-github libs name)) names) heads))
      (should (equal (+test-lib--on-github libs "agent-workflow") left))
      (let ((run (+test-lib--publish libs)))
        (should (eql (car run) 0))
        (should-not (string-search "==> Pushed" (cdr run)))
        (should (equal (+test-lib--loads libs) names))))))

(ert-deftest lib-scripts/publish-nothing ()
  "No library with the branch, or an issue with none: 0, nothing made. No
AGENT_WORKSPACE_BRANCH, main, not a branch's name, an argument: 2. A
branch's name is data: no command of it runs."
  (let ((libs (+test-lib--libs)))
    (+test-lib--issue libs)
    (dolist (case '((0 "no library has a branch feat/other" "AGENT_WORKSPACE_BRANCH=feat/other")
                    (0 "doom-x has no branch" "AGENT_WORKSPACE_BRANCH=")
                    (2 "no AGENT_WORKSPACE_BRANCH" "AGENT_WORKSPACE_BRANCH")
                    (2 "not an issue's branch: main" "AGENT_WORKSPACE_BRANCH=main")
                    (2 "not an issue's branch: a..b" "AGENT_WORKSPACE_BRANCH=a..b")
                    (2 "it takes no argument" "agent-ui")))
      (let ((run (if (equal (nth 2 case) "AGENT_WORKSPACE_BRANCH")
                     (+test-lib--run +test-lib--publish (concat "AGENT_LIBS=" libs))
                   (+test-lib--publish libs (nth 2 case)))))
        (should (eql (car run) (car case)))
        (should (string-search (nth 1 case) (cdr run)))))
    (let ((name "feat/$(touch${IFS}ran)`touch${IFS}ran`;touch${IFS}ran"))
      (+test-lib--git (concat libs "agent-workflow") "branch" name "feat/doom-x-y")
      (let ((default-directory libs))
        (should (eql (car (+test-lib--publish libs (concat "AGENT_WORKSPACE_BRANCH=" name))) 2)))
      (should-not (file-exists-p (concat libs "ran"))))
    (should-not (+test-lib--loads libs))))

(ert-deftest lib-scripts/publish-checks-what-it-rebased ()
  "GitHub's main moved: the branch rebased on it, checked, then pushed. The
branch moved to it with the worktree that has it, nothing uncommitted
there, so that it's in main; without such a worktree too. No pass
recorded: checked first."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (copy (concat libs "agent-workflow")))
    (+test-lib--theirs libs "c.txt" "c\n")
    (+test-lib--pass libs "agent-workflow" (+test-lib--git dir "rev-parse" "HEAD"))
    (let ((run (+test-lib--publish libs)))
      (should (eql (car run) 0))
      (should (string-search "rebased on it, now at" (cdr run)))
      (should (string-search "for lib-push.sh: every check passed on" (cdr run))))
    (let ((head (+test-lib--on-github libs "agent-workflow")))
      (should (equal (+test-lib--git dir "log" "--format=%s" "-3") "Change a.txt\nChange c.txt\nFirst"))
      (dolist (at (list (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--git copy "rev-parse" "main")))
        (should (equal at head))))
    (should (equal (+test-lib--git dir "status" "--porcelain") ""))
    (should (equal (+test-lib--git dir "symbolic-ref" "--short" "HEAD") "feat/doom-x-y"))
    ;; No worktree has it.
    (+test-lib--commit libs dir "b.txt" "b\n")
    (+test-lib--git dir "checkout" "-q" "--detach")
    (+test-lib--theirs libs "d.txt" "d\n")
    (should (eql (car (+test-lib--publish libs)) 0))
    (should (equal (+test-lib--git copy "rev-parse" "feat/doom-x-y") (+test-lib--on-github libs "agent-workflow")))))

(ert-deftest lib-scripts/publish-lands ()
  "The working copy on another branch: landed there and loaded, that branch
moved meanwhile or not, nothing pushed, GitHub not reached. Again: 0."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs "feat/coordinator"))
         (copy (concat libs "agent-workflow"))
         (remote (concat libs "github/agent-workflow.git"))
         (refs (+test-lib--refs libs))
         (main (+test-lib--git copy "rev-parse" "main")))
    (+test-lib--commit libs "agent-workflow" "c.txt" "c\n")
    (rename-file remote (concat remote ".away"))
    (dotimes (_ 2)
      (let ((run (+test-lib--publish libs)))
        (should (eql (car run) 0))
        (should (string-search "agent-workflow, on feat/coordinator, nothing pushed: " (cdr run)))
        (should (equal (+test-lib--loads libs) '("agent-workflow")))))
    (rename-file (concat remote ".away") remote)
    (should (equal (+test-lib--refs libs) refs))
    (should (equal (+test-lib--git copy "rev-parse" "main") main))
    (should (equal (+test-lib--git copy "log" "--format=%s" "-3" "feat/coordinator")
                   "Change a.txt\nChange c.txt\nFirst"))
    (should (equal (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--git copy "rev-parse" "feat/coordinator")))))

(ert-deftest lib-scripts/publish-the-change-s-fault ()
  "1, saying why: a check fails (what was published before it said), it
doesn't load in Emacs, its commits conflict with GitHub's, the branch left
as it was."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (first (+test-lib--on-github libs "agent-workflow")))
    (+test-lib--pass libs "agent-ui" (+test-lib--commit libs (+test-lib--worktree libs "agent-ui") "a.txt" "a\n"))
    (let ((run (+test-lib--publish libs "FAIL_AT=lint")))
      (should (eql (car run) 1))
      (should (string-match-p "flow-publish.sh: agent-workflow: lint failed on [0-9a-f]+ Change a.txt" (cdr run)))
      (should (string-search "published already: agent-ui, on its GitHub's main: " (cdr run))))
    (should (eql (car (+test-lib--publish libs "FAIL_AT=melpazoid" "MELPAZOID_DOCKER=true")) 1))
    (should (equal (+test-lib--on-github libs "agent-workflow") first))
    (let ((run (+test-lib--publish libs "LOAD_FAILS=1")))
      (should (eql (car run) 1))
      (should (string-match-p "agent-ui: published at .*, but it doesn't compile or load in your Emacs" (cdr run))))
    (+test-lib--theirs libs "c.txt" "theirs\n")
    (let* ((mine (+test-lib--commit libs dir "c.txt" "mine\n"))
           (run (+test-lib--publish libs)))
      (should (eql (car run) 1))
      (should (string-search "agent-workflow: its commits conflict with main's" (cdr run)))
      (should (equal (+test-lib--git dir "rev-parse" "HEAD") mine)))))

(ert-deftest lib-scripts/publish-asks-the-user ()
  "Neither 0 nor 1, nothing pushed: something uncommitted in the working
copy, its dependencies or GitHub not reached, melpazoid without Docker, the
issue's branch in the working copy itself, another branch's commits in
it. No Emacs: 3, pushed; Emacs to restart, a struct changed: 4; run again,
loaded."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (copy (concat libs "agent-workflow/"))
         (remote (concat libs "github/agent-workflow.git"))
         (first (+test-lib--on-github libs "agent-workflow"))
         (asks (lambda (says &rest env)
                 (let ((run (apply #'+test-lib--publish libs env)))
                   (should (eql (car run) 2))
                   (should (string-search says (cdr run)))
                   (should-not (+test-lib--loads libs))))))
    (+test-lib--write (concat copy "notes.txt") "x\n")
    (funcall asks "uncommitted changes in ")
    (delete-file (concat copy "notes.txt"))
    (funcall asks "its dependencies not brought up to date" "FAIL_AT=deps")
    (funcall asks "Docker, which it runs in, doesn't answer" "FAIL_AT=melpazoid" "MELPAZOID_DOCKER=false")
    (rename-file remote (concat remote ".away"))
    (funcall asks "its GitHub not reached")
    (rename-file (concat remote ".away") remote)
    ;; Made from a big change's branch, the working copy back on main.
    (+test-lib--git copy "branch" "feat/coordinator" "feat/doom-x-y")
    (funcall asks "feat/doom-x-y has commits of feat/coordinator that main hasn't")
    (+test-lib--git copy "branch" "-D" "feat/coordinator")
    (+test-lib--git dir "checkout" "-q" "--detach")
    (+test-lib--git copy "checkout" "-q" "feat/doom-x-y")
    (funcall asks "is on feat/doom-x-y itself")
    (+test-lib--git copy "checkout" "-q" "main")
    (should (equal (+test-lib--on-github libs "agent-workflow") first))
    (let ((run (+test-lib--publish libs "NO_SERVER=1")))
      (should (eql (car run) 3))
      (should (string-search "no Emacs to load it into" (cdr run))))
    (let ((run (+test-lib--publish libs "STRUCTS=agent-workflow-run: added effort")))
      (should (eql (car run) 4))
      (should (string-match-p "agent-workflow: published at .*, not loaded: .*restart Emacs (the user's to do), then run this step again" (cdr run)))
      (should-not (+test-lib--loads libs)))
    (should (equal (+test-lib--on-github libs "agent-workflow") (+test-lib--git dir "rev-parse" "HEAD")))
    (should (eql (car (+test-lib--publish libs)) 0))
    (should (equal (+test-lib--loads libs) '("agent-workflow")))))

(ert-deftest lib-scripts/publish-asks-when-the-tests-machine-fails ()
  "The tests' remote machine failing: 2, for the user, nothing pushed; the
machine back, published. A test failing there: 1, its builder's."
  (let* ((libs (+test-lib--libs))
         (_ (+test-lib--issue libs))
         (first (+test-lib--on-github libs "agent-workflow")))
    (let ((run (+test-lib--publish libs (+test-lib--remote libs +test-lib--heavy "exit 125"))))
      (should (eql (car run) 2))
      (should (string-search "agent-workflow: its tests didn't run to their end on their remote machine" (cdr run))))
    (let ((run (+test-lib--publish libs (+test-lib--remote libs +test-lib--heavy) "FAIL_AT=test")))
      (should (eql (car run) 1))
      (should (string-search "agent-workflow: test failed on " (cdr run))))
    (should (equal (+test-lib--on-github libs "agent-workflow") first))
    (should (eql (car (+test-lib--publish libs (+test-lib--remote libs +test-lib--heavy))) 0))
    (should-not (equal (+test-lib--on-github libs "agent-workflow") first))))

(defun +test-lib--gone ()
  "The pid of a process that ended."
  (let ((process (start-process "gone" nil "true")))
    (while (process-live-p process) (accept-process-output process 0.1))
    (process-id process)))

(defun +test-lib--stand-in (script)
  "A process that runs as SCRIPT would, by its name, for a minute."
  (start-process script nil "sh" "-c" "sleep 60; :" script))

(defun +test-lib--publishing (libs branch issue &rest env)
  "flow-publish.sh started on LIBS for BRANCH of ISSUE, ENV over its
environment: its process, its output in its buffer."
  (let ((process-environment
         (+test-lib--environment
          (append env
                  (list (concat "AGENT_WORKSPACE_BRANCH=" branch) (concat "AGENT_WORKSPACE_ISSUE=" issue)
                        (concat "AGENT_LIBS=" libs) (concat "LIB_CHECK_STAMPS=" libs "stamps")
                        (concat "LIB_PUBLISH_DIR=" libs "publish") "LOCK_POLL=0.1"
                        (concat "LIB_CHECK_LOCK=" libs "check.lock") "LIB_CHECK_POLL=0.1"
                        (concat "LOAD_LOCK=" libs "load.lock") (concat "LOG_DIR=" libs "logs-" issue)
                        (concat "MELPAZOID_REPORT=" (+test-lib--report libs +test-lib--clean-report))
                        (concat "PACKAGES=" libs "packages.el")
                        (concat "EMACSCLIENT=" (+test-lib--publish-client libs)))))))
    (make-process :name issue :noquery t :connection-type 'pipe :buffer (generate-new-buffer " *flow-publish*")
                  :command (list "bash" +test-lib--publish))))

(defun +test-lib--says (process text)
  "Wait for PROCESS to have written TEXT."
  (unless (+test-wait-for (lambda () (string-search text (+test-lib--said process))) 30)
    (ert-fail (list "It didn't say" text (+test-lib--said process)))))

(ert-deftest lib-scripts/publish-after-one-killed ()
  "What a killed run left (its lock, its folder, a worktree in it) removed,
its pid another program's since or nobody's; what a run that goes on has
is left alone."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (work (concat libs "publish/"))
         (copy (concat libs "agent-workflow"))
         (other (+test-lib--stand-in "flow-publish.sh"))
         (theirs (format "run.%d" (process-id other))))
    (+test-lib--pass libs "agent-workflow" (+test-lib--git dir "rev-parse" "HEAD"))
    (make-directory work t)
    (unwind-protect
        (progn
          ;; One that goes on, on agent-ui.
          (make-symbolic-link (format "%d flow-publish.sh 10:00:00 doom-z publishes it" (process-id other))
                              (concat work "agent-ui.lock"))
          (+test-lib--git (concat libs "agent-ui") "worktree" "add" "-q" "--detach" (concat work theirs "/agent-ui"))
          ;; This Emacs's pid: alive, and no flow-publish.sh.
          (dolist (pid (list (+test-lib--gone) (emacs-pid)))
            (make-symbolic-link (format "%d flow-publish.sh 10:00:00 doom-y publishes it" pid)
                                (concat work "agent-workflow.lock"))
            (+test-lib--git copy "worktree" "add" "-q" "--detach" (format "%srun.%d/agent-workflow" work pid))
            (let ((run (+test-lib--run-publish libs)))
              (should (eql (car run) 0))
              (should (string-search (format "one that ended without letting go (pid %d): its lock taken over" pid) (cdr run)))
              (should (string-search (format "one that ended without cleaning up (pid %d)" pid) (cdr run))))
            (should (equal (+test-lib--runs libs) (list "agent-ui.lock" theirs)))
            (should-not (string-search "/publish/" (+test-lib--git copy "worktree" "list"))))
          (should (file-exists-p (concat work theirs "/agent-ui/.git")))
          (should (string-search theirs (+test-lib--git (concat libs "agent-ui") "worktree" "list"))))
      (delete-process other))))

(ert-deftest lib-scripts/publish-two-libraries-at-once ()
  "Two on different libraries go at once, each in its folder: one's check
going, the other publishes its own, checked already. A third, on the
first's library, waits, saying for which; stopped as it waits, it ends at
once, the first left alone; the first goes on to publish."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (head (+test-lib--git dir "rev-parse" "HEAD"))
         (ui (+test-lib--worktree libs "agent-ui" "ken" "feat/doom-y-z"))
         (ui-head (+test-lib--commit libs ui "a.txt" "a\n"))
         processes)
    (+test-lib--pass libs "agent-ui" ui-head)
    (+test-lib--git (concat libs "agent-workflow") "branch" "feat/doom-w-w" "main")
    ;; The full checks' turn, held till the test lets it go.
    (+test-lib--hold (concat libs "check.lock"))
    (unwind-protect
        (let ((first (+test-lib--publishing libs "feat/doom-x-y" "doom-x")))
          (push first processes)
          (+test-lib--says first "waiting for the tests on this machine: another check runs")
          (should (equal (+test-lib--runs libs) (list "agent-workflow.lock" (format "run.%d" (process-id first)))))
          ;; Another library's: published meanwhile.
          (let ((second (+test-lib--publishing libs "feat/doom-y-z" "doom-y")))
            (push second processes)
            (should (+test-wait-for (lambda () (not (process-live-p second))) 30))
            (should (eql (process-exit-status second) 0))
            (should (equal (+test-lib--on-github libs "agent-ui") ui-head)))
          (should (process-live-p first))
          (should (file-exists-p (format "%spublish/run.%d/agent-workflow/.git" libs (process-id first))))
          ;; The same library's.
          (let ((third (+test-lib--publishing libs "feat/doom-w-w" "doom-w" "LOCK_POLL=60")))
            (push third processes)
            (+test-lib--says third (format "waiting to publish agent-workflow: doom-x (feat/doom-x-y) publishes it (pid %d, since "
                                           (process-id first)))
            (signal-process third 'TERM)
            (should (+test-wait-for (lambda () (not (process-live-p third))) 5))
            (should (eql (process-exit-status third) 130)))
          (should (equal (+test-lib--runs libs) (list "agent-workflow.lock" (format "run.%d" (process-id first)))))
          (delete-directory (concat libs "check.lock") t)
          (should (+test-wait-for (lambda () (not (process-live-p first))) 60))
          (should (eql (process-exit-status first) 0))
          (should (equal (+test-lib--on-github libs "agent-workflow") head))
          (should-not (+test-lib--runs libs)))
      (+test-lib--end processes))))

(ert-deftest lib-scripts/one-load-at-a-time ()
  "Another load into Emacs going: lib-reload.sh waits, saying which, its
Emacs sent nothing and its build folder left meanwhile, then loads; the
lock let go. Stopped as it waits: it ends at once, the other's lock kept.
One left by a load that was killed: taken over."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (lock (concat libs "load.lock"))
         (other (+test-lib--stand-in "config-reload.sh"))
         (holds (lambda (pid) (make-symbolic-link (format "%d config-reload.sh 10:00:00 config-reload.sh 1a2b Bell" pid) lock)))
         (start (lambda (poll)
                  (let ((process-environment
                         (+test-lib--environment
                          (list (concat "AGENT_LIBS=" libs) (concat "PACKAGES=" libs "packages.el") (concat "LOAD_LOCK=" lock)
                                (concat "LOCK_POLL=" poll) (concat "EMACSCLIENT=" (+test-lib--client libs build))))))
                    (make-process :name "lib-reload" :noquery t :connection-type 'pipe
                                  :buffer (generate-new-buffer " *lib-reload*")
                                  :command (list "bash" +test-lib--reload "agent-workflow")))))
         (waits (format "waiting to load into your Emacs: config-reload.sh 1a2b Bell (pid %d, since 10:00:00)"
                        (process-id other)))
         processes)
    (unwind-protect
        (progn
          (funcall holds (process-id other))
          (let ((stopped (funcall start "60")))
            (push stopped processes)
            (+test-lib--says stopped waits)
            (signal-process stopped 'TERM)
            (should (+test-wait-for (lambda () (not (process-live-p stopped))) 5))
            (should (file-symlink-p lock)))
          (let ((process (funcall start "0.1")))
            (push process processes)
            (+test-lib--says process waits)
            (should-not (+test-lib--forms libs))
            (should (file-symlink-p (expand-file-name "agent-workflow-gone.el" build)))
            (delete-file lock)
            (should (+test-wait-for (lambda () (not (process-live-p process))) 60))
            (should (eql (process-exit-status process) 0))
            (should (length= (+test-lib--forms libs) 2))
            (should-not (file-symlink-p lock)))
          (funcall holds (+test-lib--gone))
          (let ((run (+test-lib--reload libs build (concat "LOAD_LOCK=" lock))))
            (should (eql (car run) 0))
            (should (string-search "its lock taken over" (cdr run)))
            (should-not (file-symlink-p lock)))
          ;; No lock can be made there.
          (let ((run (+test-lib--reload libs build (concat "LOAD_LOCK=" libs "packages.el/load.lock"))))
            (should (eql (car run) 1))
            (should (string-search "lib-reload.sh: its lock can't be made" (cdr run)))))
      (+test-lib--end processes)
      (delete-process other))))

(ert-deftest lib-scripts/a-dead-lock-taken-by-one ()
  "Several that find one left by a killed script: one takes it at a time,
none beside another."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "lib-scripts/lock-") t)))
         (lock (concat dir "a.lock"))
         (script (+test-lib--write (concat dir "taker.sh")
                                   (format "ROOT=%s; . \"$ROOT/scripts/ui.sh\"; . \"$ROOT/scripts/lock.sh\"
trap lock_free EXIT
for _ in 1 2 3; do
  lock_take '%s' x y || exit 1
  mkdir '%sin' || exit 9
  sleep 0.02
  rmdir '%sin'
  lock_free
done
" (shell-quote-argument (directory-file-name +test-root)) lock dir dir)))
         (process-environment (append '("LOCK_POLL=0.01" "NO_COLOR=1") process-environment)))
    (make-symbolic-link (format "%d taker.sh 10:00:00 x" (+test-lib--gone)) lock)
    (let ((processes (mapcar (lambda (n) (make-process :name (format "taker-%d" n) :noquery t :connection-type 'pipe
                                                       :buffer (generate-new-buffer " *taker*")
                                                       :command (list "bash" script)))
                             (number-sequence 1 8))))
      (unwind-protect
          (progn
            (should (+test-wait-for (lambda () (not (seq-some #'process-live-p processes))) 60))
            (dolist (process processes)
              (should (eql (process-exit-status process) 0)))
            (should-not (file-symlink-p lock)))
        (+test-lib--end processes)))))

(ert-deftest lib-scripts/publish-stopped ()
  "Stopped (TERM) while a check compiles: it ends at once, what it ran
stopped, its worktrees gone, nothing pushed."
  (let* ((libs (+test-lib--libs))
         (_ (+test-lib--issue libs))
         (first (+test-lib--on-github libs "agent-workflow"))
         (process-environment
          (+test-lib--environment
           (list "AGENT_WORKSPACE_BRANCH=feat/doom-x-y" (concat "AGENT_LIBS=" libs)
                 (concat "LIB_CHECK_STAMPS=" libs "stamps") (concat "LIB_PUBLISH_DIR=" libs "publish")
                 (concat "LOG_DIR=" libs "logs") "SLEEP_AT=compile")))
         (process (make-process :name "publish" :noquery t :connection-type 'pipe
                                :command (list "bash" +test-lib--publish)))
         (pid-file (format "%spublish/run.%d/agent-workflow/compile.pid" libs (process-id process)))
         pid)
    (should (+test-wait-for (lambda ()
                              (and (file-exists-p pid-file)
                                   (> (setq pid (with-temp-buffer (insert-file-contents pid-file)
                                                                  (string-to-number (buffer-string))))
                                      0)))
                            30))
    (signal-process process 'TERM)
    (should (+test-wait-for (lambda () (not (process-live-p process))) 20))
    (should (eql (process-exit-status process) 130))
    (should (+test-wait-for (lambda () (not (process-attributes pid))) 5))
    (should-not (+test-lib--runs libs))
    (should (equal (+test-lib--on-github libs "agent-workflow") first))))

;; ====== FLOW-PUBLISH, SEVERAL ISSUES ======

(defconst +test-lib--several "AGENT_WORKSPACE_BATCH=doom-x feat/doom-x-y\ndoom-z feat/doom-z-w"
  "What flow-publish.sh is told of two issues.")

(defun +test-lib--second (libs file text)
  "FILE holding TEXT committed on agent-workflow's branch feat/doom-z-w of
LIBS, from main, in ken's worktree: that worktree."
  (let ((dir (+test-lib--worktree libs "agent-workflow" "ken" "feat/doom-z-w")))
    (+test-lib--commit libs dir file text)
    dir))

(defun +test-lib--subjects (dir ref)
  "The subjects of REF's commits in DIR, the last first."
  (split-string (+test-lib--git dir "log" "--format=%s" ref) "\n"))

(defun +test-lib--times (text output)
  "How many times OUTPUT has TEXT."
  (1- (length (split-string output (regexp-quote text)))))

(ert-deftest lib-scripts/publish-several ()
  "Two issues of a library, GitHub's main moved: one check, one push, one
load; each branch at its own last commit there, with its worktree, nothing
uncommitted there lost; each issue named, one without a branch too. Again:
nothing pushed, no branch moved."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (other (+test-lib--second libs "b.txt" "b\n"))
         (copy (concat libs "agent-workflow"))
         (batch (concat +test-lib--several "\ndoom-n ")))
    (+test-lib--theirs libs "c.txt" "c\n")
    (+test-lib--write (concat dir "/notes.txt") "mine\n")
    (+test-lib--write (concat dir "/agent-workflow-extra.el") "edited\n")
    (let ((run (+test-lib--publish libs batch)))
      (should (eql (car run) 0))
      (should (equal (+test-lib--times "for lib-push.sh: every check passed on" (cdr run)) 1))
      (should (equal (+test-lib--times "==> Pushed" (cdr run)) 1))
      (should (equal (+test-lib--loads libs) '("agent-workflow")))
      (should (string-match-p "✔ doom-x: agent-workflow, on its GitHub's main: [0-9a-f]+ Change a.txt" (cdr run)))
      (should (string-match-p "✔ doom-z: agent-workflow, on its GitHub's main: [0-9a-f]+ Change b.txt" (cdr run)))
      (should (string-search "doom-n: no library has its branch" (cdr run))))
    (let ((head (+test-lib--on-github libs "agent-workflow")))
      (should (equal (+test-lib--subjects copy "main") '("Change b.txt" "Change a.txt" "Change c.txt" "First")))
      (dotimes (_ 2)
        (should (equal (+test-lib--git copy "rev-parse" "main") head))
        (should (equal (+test-lib--git other "rev-parse" "HEAD") head))
        (should (equal (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--git copy "rev-parse" "main~1")))
        (should (equal (+test-lib--git dir "symbolic-ref" "--short" "HEAD") "feat/doom-x-y"))
        (should (equal (+test-lib--git dir "status" "--porcelain") "M agent-workflow-extra.el\n?? notes.txt"))
        (let ((run (+test-lib--publish libs batch)))
          (should (eql (car run) 0))
          (should-not (string-search "==> Pushed" (cdr run))))
        (should (equal (+test-lib--on-github libs "agent-workflow") head))))))

(ert-deftest lib-scripts/publish-several-that-fail ()
  "A check failing: 1, nothing pushed, each branch as it was, though GitHub's
main moved. In conflict with each other, or with main: 1, no check run and
no other library pushed. One line alone: as one issue, its branch rebased
even so."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (other (+test-lib--second libs "b.txt" "b\n"))
         (ui (+test-lib--worktree libs "agent-ui"))
         (heads (lambda () (mapcar (lambda (dir) (+test-lib--git dir "rev-parse" "HEAD")) (list dir other ui))))
         (fails (lambda (says &rest env)
                  (let ((before (funcall heads))
                        (github (mapcar (lambda (name) (+test-lib--on-github libs name)) '("agent-ui" "agent-workflow")))
                        (run (apply #'+test-lib--publish libs +test-lib--several env)))
                    (should (eql (car run) 1))
                    (should (string-search says (cdr run)))
                    (should (equal (funcall heads) before))
                    (should (equal (mapcar (lambda (name) (+test-lib--on-github libs name)) '("agent-ui" "agent-workflow"))
                                   github))
                    (cdr run)))))
    (+test-lib--theirs libs "c.txt" "c\n")
    ;; agent-ui's branch has nothing of its own yet.
    (funcall fails "agent-workflow: lint failed on " "FAIL_AT=lint")
    (+test-lib--loads libs)
    (+test-lib--pass libs "agent-ui" (+test-lib--commit libs ui "a.txt" "a\n"))
    (let ((before (+test-lib--git dir "rev-parse" "HEAD")))
      (+test-lib--commit libs other "a.txt" "another\n")
      (should-not (string-search "lib-check.sh:" (funcall fails "the branches of doom-x, doom-z conflict")))
      (+test-lib--git other "reset" "-q" "--hard" "HEAD~1")
      (+test-lib--theirs libs "b.txt" "theirs\n")
      (funcall fails "or with main's commits")
      (should-not (+test-lib--loads libs))
      (should (eql (car (+test-lib--publish libs "AGENT_WORKSPACE_BATCH=doom-x feat/doom-x-y" "FAIL_AT=lint")) 1))
      (should-not (equal (+test-lib--git dir "rev-parse" "HEAD") before))
      (should (equal (+test-lib--subjects dir "HEAD") '("Change a.txt" "Change b.txt" "Change c.txt" "First"))))))

(ert-deftest lib-scripts/publish-several-libraries ()
  "One issue changes agent-workspace, another that and agent-workspace-remote:
both libraries published, agent-workspace first."
  (let* ((libs (+test-lib--libs))
         (names '("agent-workspace" "agent-workspace-remote")))
    (+test-lib--telegram libs "agent-workspace-remote")
    ;; Its checks: the remote's stand-ins.
    (+test-lib--write (concat libs "agent-workspace/Makefile")
                      (with-temp-buffer
                        (insert-file-contents (concat libs "agent-workspace-remote/Makefile"))
                        (string-replace "agent-workspace-remote.el" "agent-workspace.el" (buffer-string))))
    (+test-lib--write (concat libs "agent-workspace/agent-workspace.el")
                      ";;; agent-workspace.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workspace)\n")
    (dolist (name (append '("agent-ui" "agent-workflow") names)) (+test-lib--github libs name))
    (let ((first (+test-lib--worktree libs "agent-workspace"))
          (second (+test-lib--worktree libs "agent-workspace" "ken" "feat/doom-z-w"))
          (remote (+test-lib--worktree libs "agent-workspace-remote" "ken" "feat/doom-z-w")))
      (+test-lib--commit libs first "a.txt" "a\n")
      (+test-lib--commit libs second "b.txt" "b\n")
      (+test-lib--commit libs remote "b.txt" "b\n")
      (let ((run (+test-lib--publish libs +test-lib--several)))
        (should (eql (car run) 0))
        (should (equal (+test-lib--loads libs) names))
        (should (equal (+test-lib--times "for lib-push.sh: every check passed on" (cdr run)) 2)))
      (should (equal (+test-lib--subjects second "HEAD") '("Change b.txt" "Change a.txt" "First")))
      (should (equal (+test-lib--on-github libs "agent-workspace") (+test-lib--git second "rev-parse" "HEAD")))
      (should (equal (+test-lib--git first "rev-parse" "HEAD") (+test-lib--git second "rev-parse" "HEAD~1")))
      (should (equal (+test-lib--on-github libs "agent-workspace-remote") (+test-lib--git remote "rev-parse" "HEAD"))))))

(ert-deftest lib-scripts/publish-several-land ()
  "The working copy on another branch, one issue's branch made on the other's:
landed there, nothing pushed, each at its own last commit."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs "feat/coordinator"))
         (other (+test-lib--worktree libs "agent-workflow" "ken" "feat/doom-z-w" "feat/doom-x-y"))
         (copy (concat libs "agent-workflow"))
         (refs (+test-lib--refs libs)))
    (+test-lib--commit libs other "b.txt" "b\n")
    (+test-lib--commit libs "agent-workflow" "c.txt" "c\n")
    (let ((run (+test-lib--publish libs +test-lib--several)))
      (should (eql (car run) 0))
      (should (string-search "doom-x: agent-workflow, on feat/coordinator, nothing pushed: " (cdr run))))
    (should (equal (+test-lib--refs libs) refs))
    (should (equal (+test-lib--subjects copy "feat/coordinator") '("Change b.txt" "Change a.txt" "Change c.txt" "First")))
    (should (equal (+test-lib--git other "rev-parse" "HEAD") (+test-lib--git copy "rev-parse" "feat/coordinator")))
    (should (equal (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--git copy "rev-parse" "feat/coordinator~1")))))

(ert-deftest lib-scripts/publish-several-as-things-move ()
  "GitHub's main moving during the check: put together again on it, checked
again, then pushed. A commit made on a branch meanwhile: the rest published,
that branch left with it, 2; again: published too."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (other (+test-lib--second libs "b.txt" "b\n"))
         (go (concat libs "go"))
         (process (+test-lib--publishing libs "" "several" +test-lib--several (concat "TEST_WAITS=" go)))
         mine)
    (unwind-protect
        (progn
          (+test-lib--says process "test and melpazoid, at once")
          (+test-lib--theirs libs "c.txt" "c\n")
          (setq mine (+test-lib--commit libs dir "more.txt" "more\n"))
          (+test-lib--write go "")
          (should (+test-wait-for (lambda () (not (process-live-p process))) 60))
          (should (eql (process-exit-status process) 2))
          (let ((said (+test-lib--said process)))
            (should (equal (+test-lib--times "for lib-push.sh: every check passed on" said) 2))
            (should (string-search "published, but feat/doom-x-y changed meanwhile" said))))
      (+test-lib--end (list process)))
    (should-not (+test-lib--runs libs))
    (should (equal (+test-lib--git dir "rev-parse" "HEAD") mine))
    (should (equal (+test-lib--git other "rev-parse" "HEAD") (+test-lib--on-github libs "agent-workflow")))
    (should (equal (+test-lib--subjects other "HEAD") '("Change b.txt" "Change a.txt" "Change c.txt" "First")))
    (should (eql (car (+test-lib--publish libs +test-lib--several)) 0))
    (should (equal (+test-lib--subjects dir "HEAD")
                   '("Change more.txt" "Change b.txt" "Change a.txt" "Change c.txt" "First")))
    (should (equal (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--on-github libs "agent-workflow")))))

(ert-deftest lib-scripts/publish-several-after-one-killed ()
  "Killed as its push reached GitHub: no branch moved yet. Run again, for one
of the issues alone: each moved to its own last commit there, nothing pushed
again."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (other (+test-lib--second libs "b.txt" "b\n"))
         (before (+test-lib--git other "rev-parse" "HEAD")))
    (+test-lib--theirs libs "c.txt" "c\n")
    (+test-lib--write (concat libs "github/agent-workflow.git/hooks/post-receive")
                      (format "#!/bin/sh
read -r pid _ <<EOF
$(readlink %s)
EOF
kill -9 \"$pid\" $(pgrep -P \"$pid\")
" (shell-quote-argument (concat libs "publish/agent-workflow.lock")))
                      #o755)
    (let ((process (+test-lib--publishing libs "" "several" +test-lib--several)))
      (unwind-protect
          (progn
            (should (+test-wait-for (lambda () (not (process-live-p process))) 60))
            (should (eql (process-exit-status process) 9)))
        (+test-lib--end (list process))))
    (delete-file (concat libs "github/agent-workflow.git/hooks/post-receive"))
    (let ((head (+test-lib--on-github libs "agent-workflow")))
      (should (equal (+test-lib--git other "rev-parse" "HEAD") before))
      (let ((run (+test-lib--publish libs "AGENT_WORKSPACE_BATCH=doom-z feat/doom-z-w")))
        (should (eql (car run) 0))
        (should-not (string-search "==> Pushed" (cdr run))))
      (should (equal (+test-lib--on-github libs "agent-workflow") head))
      (should (equal (+test-lib--git (concat libs "agent-workflow") "rev-parse" "main") head))
      (should (equal (+test-lib--git other "rev-parse" "HEAD") head))
      (should (equal (+test-lib--git dir "rev-parse" "HEAD") (+test-lib--git other "rev-parse" "HEAD~1"))))))

;; ====== LIB-CHECK --QUICK ======

(defun +test-lib--covering (name files &rest args)
  "What lib-tests.sh chooses in a repository of library NAME: FILES (PATH, or
\(PATH . TEXT)) committed on main; then the functions and names of ARGS, in
order, on a branch from it: a function is called with the folder, a string
names a test. (TESTS UNCOVERED), a list each, or the error it says."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "lib-scripts/covering-") t))))
    (dolist (file files)
      (+test-lib--write (expand-file-name (if (consp file) (car file) file) dir)
                        (if (consp file) (cdr file) "x\n")))
    (+test-lib--git dir "init" "-q")
    (+test-lib--git dir "add" "-A")
    (+test-lib--git dir "commit" "-q" "-m" "First")
    (+test-lib--git dir "checkout" "-q" "-b" "feat/doom-x-y")
    (dolist (change (seq-filter #'functionp args)) (funcall change dir))
    (with-temp-buffer
      (let* ((process-environment (+test-lib--environment nil))
             (status (apply #'call-process "bash" nil t nil "-c"
                            (format "set -euo pipefail; . %s; . %s
lib_tests %s %s main \"$@\" || { echo \"$LIB_TESTS_ERROR\"; exit 2; }
printf '%%s\\n--\\n%%s\\n' \"$LIB_TESTS\" \"$LIB_UNCOVERED\""
                                    (shell-quote-argument +test-lib--where)
                                    (shell-quote-argument (expand-file-name "scripts/lib-tests.sh" +test-root))
                                    (shell-quote-argument (directory-file-name dir)) name)
                            "bash" (seq-remove #'functionp args))))
        (if (eql status 0)
            (mapcar (lambda (part) (split-string part "\n" t)) (split-string (buffer-string) "^--$"))
          (string-trim (buffer-string)))))))

(defun +test-lib--changing (&rest files)
  "A function changing FILES in the folder it's given, and committing them."
  (lambda (dir)
    (dolist (file files) (+test-lib--write (expand-file-name file dir) "changed\n"))
    (+test-lib--git dir "add" "-A")
    (+test-lib--git dir "commit" "-q" "-m" "Change")))

(ert-deftest lib-scripts/the-tests-that-cover-a-change ()
  "A file's own tests, and no other's of a like name; a test file itself; a
file with none of its own, those the table names; one that none covers, or
deleted, said; committed or not, and new; the tests named, however they are,
added; one that isn't there, refused."
  (let ((files (mapcar (lambda (name) (format "%s.el" name))
                       '("agent-workspace-minimap" "agent-workspace-minimap-activity" "agent-workspace-issues"
                         "agent-workspace-lonely" "tests/agent-workspace-test-helper" "tests/agent-workspace-app-tests"
                         "tests/agent-workspace-minimap-tests" "tests/agent-workspace-minimap-activity-tests"
                         "tests/agent-workspace-issues-watch-tests" "tests/agent-workspace-room-tests")))
        (minimap "tests/agent-workspace-minimap-tests.el")
        (room "tests/agent-workspace-room-tests.el"))
    (dolist (case `((((,minimap) nil) ,(+test-lib--changing "agent-workspace-minimap.el"))
                    (((,room) nil) ,(+test-lib--changing room))
                    ;; The table's, those of them that are there.
                    ((("tests/agent-workspace-app-tests.el" "tests/agent-workspace-issues-watch-tests.el") nil)
                     ,(+test-lib--changing "agent-workspace-issues.el"))
                    ((nil ("agent-workspace-lonely.el" "docs/a.md"))
                     ,(+test-lib--changing "agent-workspace-lonely.el" "docs/a.md"))
                    ((nil ("agent-workspace-lonely.el (deleted)"))
                     ,(lambda (dir)
                        (+test-lib--git dir "rm" "-q" "agent-workspace-lonely.el")
                        (+test-lib--git dir "commit" "-q" "-m" "Gone")))
                    ;; Not committed, and a new file.
                    (((,minimap) ("agent-workspace-new-one.el"))
                     ,(lambda (dir)
                        (+test-lib--write (concat dir "agent-workspace-minimap.el") "changed\n")
                        (+test-lib--write (concat dir "agent-workspace-new-one.el") "new\n")))
                    ;; What main got since isn't the change's.
                    (((,minimap) nil)
                     ,(+test-lib--changing "agent-workspace-minimap.el")
                     ,(lambda (dir)
                        (+test-lib--git dir "checkout" "-q" "main")
                        (funcall (+test-lib--changing "agent-workspace-lonely.el") dir)
                        (+test-lib--git dir "checkout" "-q" "feat/doom-x-y")))
                    ((nil nil))
                    (((,minimap ,room) nil) ,(+test-lib--changing "agent-workspace-minimap.el") "room")
                    (((,room) nil) "agent-workspace-room-tests")
                    (((,room) nil) ,room "room")))
      (ert-info ((format "%S" (car case)))
        (should (equal (apply #'+test-lib--covering "agent-workspace" files (cdr case)) (car case)))))
    (should (string-match-p "\\`no test file rooom in "
                            (+test-lib--covering "agent-workspace" files "rooom")))))

(ert-deftest lib-scripts/the-tests-of-a-helper ()
  "A test helper changed: each test file that requires it, or a helper that
does, no other."
  (let ((files '(("tests/agent-ui-test-helper.el" . "(provide 'agent-ui-test-helper)\n")
                 ("tests/agent-ui-components-test-helper.el" . "(require 'agent-ui-test-helper)\n")
                 ("tests/agent-ui-core-tests.el" . "(require 'agent-ui-test-helper)\n")
                 ("tests/agent-ui-table-tests.el" . "(require 'agent-ui-components-test-helper)\n")
                 ("tests/agent-ui-pane-tests.el" . ";; agent-ui-test-helper\n"))))
    (should (equal (+test-lib--covering "agent-ui" files (+test-lib--changing "tests/agent-ui-components-test-helper.el"))
                   '(("tests/agent-ui-table-tests.el") nil)))
    (should (equal (+test-lib--covering "agent-ui" files (+test-lib--changing "tests/agent-ui-test-helper.el"))
                   '(("tests/agent-ui-core-tests.el" "tests/agent-ui-table-tests.el") nil)))))

(ert-deftest lib-scripts/the-tests-the-table-names ()
  "In each of the libraries whose files need it, a file with no test file of its own runs
those the table names."
  (dolist (case '(("agent-ui" "agent-ui-review.el" "tests/agent-ui-staging-tests.el")
                  ("agent-ui" "skills/agent-ui/references/a.md" "tests/agent-ui-agent-tests.el")
                  ("agent-workflow" "agent-workflow-queue.el" "tests/agent-workflow-pick-tests.el")
                  ("agent-workspace" "agent-workspace-app-stage.el" "tests/agent-workspace-hands-tests.el")
                  ("agent-workspace" "agent-workspace-app-look.el" "tests/agent-workspace-pulse-tests.el")
                  ("agent-workspace-telegram" "agent-workspace-telegram-bot-http.el"
                   "tests/agent-workspace-telegram-bot-tests.el")
                  ("agent-workspace" "scripts/compile.sh" "tests/agent-workspace-compile-tests.el")
                  ("agent-workspace-telegram" "scripts/compile.sh" "tests/agent-workspace-telegram-compile-tests.el")
                  ("agent-workspace" "scripts/test.sh" "tests/agent-workspace-test-script-tests.el")
                  ("agent-workspace-telegram" "scripts/test.sh" "tests/agent-workspace-telegram-test-script-tests.el")
                  ("agent-ui" "scripts/test-docker.sh" "tests/agent-ui-test-docker-tests.el")
                  ("agent-workflow" "scripts/test.Dockerfile" "tests/agent-workflow-test-docker-tests.el")
                  ("agent-workspace" "scripts/test-docker.sh" "tests/agent-workspace-test-docker-tests.el")
                  ("agent-workspace-telegram" "scripts/test.Dockerfile" "tests/agent-workspace-telegram-test-docker-tests.el")
                  ("agent-panel" "agent-panel.el" "tests/agent-panel-tests.el")
                  ("agent-panel" "agent-panel-claude.el" "tests/agent-panel-tests.el")
                  ("agent-panel" "agent-panel-codex.el" "tests/agent-panel-tests.el")
                  ("agent-panel" "agent-panel-follow.el" "tests/agent-panel-tests.el")
                  ("agent-panel" "agent-panel-track.el" "tests/agent-panel-tests.el")
                  ("agent-panel" "tests/fixtures/claude.eld" "tests/agent-panel-tests.el")))
    (pcase-let ((`(,name ,file ,test) case))
      (ert-info (file)
        (should (equal (+test-lib--covering name (list file test) (+test-lib--changing file))
                       (list (list test) nil)))))))

(defun +test-lib--tests-run (dir)
  "What the stand-in library's tests were asked in DIR: JOBS and the test
files, a line a run; forgotten then."
  (let ((log (expand-file-name "tests.log" dir)))
    (when (file-exists-p log)
      (prog1 (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t)
        (delete-file log)))))

(defun +test-lib--quick-stamp (libs commit)
  "What a quick check recorded on COMMIT of agent-workflow in LIBS, its lines."
  (split-string (with-temp-buffer
                  (insert-file-contents (format "%sstamps/agent-workflow/%s/quick" libs commit))
                  (buffer-string))
                "\n" t))

(ert-deftest lib-scripts/a-quick-check ()
  "--quick: compile and lint, alone, then the tests that cover the change,
said; nothing fetched, no melpazoid; recorded apart, with its tests and what
none covers, none of its checks as a full one's; lib-push.sh refuses the
commit. The tests failing: said, its pass taken back. Uncommitted changes:
checked, not recorded. No test covering it: said, none run, a pass."
  (let* ((libs (+test-lib--libs))
         (build (+test-lib--build libs))
         (agent (+test-lib--agent libs))
         (quick (lambda (&rest args) (apply #'+test-lib--check libs "--quick" (append args agent))))
         (runs "tests/agent-workflow-runs-tests.el")
         (extra "tests/agent-workflow-extra-tests.el"))
    (dolist (test (list runs extra "tests/agent-workflow-test-helper.el"))
      (+test-lib--write (concat libs "agent-workflow/" test) "x\n"))
    (+test-lib--github libs "agent-ui")
    (+test-lib--github libs "agent-workflow")
    (let* ((dir (+test-lib--worktree libs "agent-workflow"))
           (head (progn
                   (+test-lib--commit libs dir "docs/a.md" "a\n")
                   (+test-lib--commit libs dir "agent-workflow-extra.el"
                                      ";;; agent-workflow-extra.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-workflow-extra)\n")))
           (run (funcall quick)))
      (should (eql (car run) 0))
      (should (equal (sort (mapcar (lambda (call) (car (split-string call))) (+test-lib--calls libs dir)) #'string<)
                     '("compile" "lint" "test")))
      (should (string-match-p "^==> compile and lint, at once$" (cdr run)))
      ;; Not beside compile, which takes the .elc it loads away meanwhile.
      (should (string-match-p "✔ compile \\(?:.\\|\n\\)*\n==> alone\n  ✔ alone ([0-9]+ s)\n\\(?:  • alone ran .*\n\\)?==> test$" (cdr run)))
      (should (equal (+test-lib--tests-run dir)
                     (list (concat "JOBS=4 tests/agent-workflow-test-helper.el " extra))))
      (should (string-match-p (concat "the quick check passed ([0-9]+ s), its tests: " extra "$") (cdr run)))
      (should (string-search "no test covers docs/a.md" (cdr run)))
      ;; What isn't timed, below a full check's beside it; its tests not.
      (let ((nice (with-temp-buffer
                    (insert-file-contents (concat dir "/nice.log"))
                    (mapcar (lambda (line) (let ((words (split-string line)))
                                             (cons (car words) (string-to-number (cadr words)))))
                            (split-string (buffer-string) "\n" t)))))
        (should (> (cdr (assoc "compile" nice)) (cdr (assoc "test" nice))))
        (should (> (cdr (assoc "lint" nice)) (cdr (assoc "test" nice)))))
      ;; Its dependencies linked, left where they were.
      (should (+test-lib--linked-deps-p libs dir))
      (should (equal (+test-lib--git (concat libs "agent-workflow/.deps/dep") "log" "-1" "--format=%s") "first"))
      (should (equal (+test-lib--quick-stamp libs head) (list extra "not covered: docs/a.md")))
      (dolist (check '("compile" "alone" "lint" "test" "passed"))
        (should-not (+test-lib--stamp libs head check)))
      (let ((push (apply #'+test-lib--push libs build agent)))
        (should (eql (car push) 1))
        (should (string-search "only a quick check passed on it" (cdr push)))
        (should (string-search "lib-check.sh hasn't passed on" (cdr push)))
        (should-not (equal (+test-lib--on-github libs "agent-workflow") head)))
      ;; A test named, and JOBS given.
      (should (eql (car (funcall quick "runs" "JOBS=2")) 0))
      (should (equal (+test-lib--tests-run dir)
                     (list (format "JOBS=2 tests/agent-workflow-test-helper.el %s %s" extra runs))))
      (should (equal (+test-lib--quick-stamp libs head) (list extra runs "not covered: docs/a.md")))
      (let ((run (funcall quick "nope")))
        (should (eql (car run) 2))
        (should (string-search "lib-check.sh: no test file nope in " (cdr run))))
      ;; Not committed.
      (+test-lib--write (concat dir "/notes.txt") "x\n")
      (let ((run (funcall quick)))
        (should (eql (car run) 0))
        (should (string-search "not recorded: uncommitted changes" (cdr run))))
      (delete-file (concat dir "/notes.txt"))
      ;; Failing.
      (let ((run (funcall quick "FAIL_AT=test")))
        (should (eql (car run) 1))
        (should (string-search "lib-check.sh: agent-workflow: test failed" (cdr run))))
      (should-not (+test-lib--stamp libs head "quick"))
      (+test-lib--tests-run dir)
      ;; Nothing that a test covers.
      (+test-lib--git dir "reset" "-q" "--hard" "HEAD~1")
      (let ((run (funcall quick)))
        (should (eql (car run) 0))
        (should (string-search "no test covers the change, and none is named" (cdr run))))
      (should-not (+test-lib--tests-run dir))
      (should (equal (+test-lib--quick-stamp libs (+test-lib--git dir "rev-parse" "HEAD"))
                     '("not covered: docs/a.md"))))))

(ert-deftest lib-scripts/a-quick-check-without-a-test-helper ()
  "A library with no test helper (agent-panel): its quick check passes, its
tests given only the test files, never a helper that isn't there."
  (let* ((libs (+test-lib--libs))
         (dir (expand-file-name "agent-panel/" libs))
         (test "tests/agent-panel-tests.el"))
    (+test-lib--write (expand-file-name "Makefile" dir)
                      (string-replace "agent-workflow.el agent-workflow-extra.el" "agent-panel-track.el"
                                      +test-lib--makefile))
    (+test-lib--write (expand-file-name test dir) "x\n")
    (+test-lib--github libs "agent-panel")
    (let ((mine (+test-lib--worktree libs "agent-panel")))
      (+test-lib--commit libs mine "agent-panel-track.el"
                         ";;; agent-panel-track.el --- x  -*- lexical-binding: t; -*-\n(provide 'agent-panel-track)\n")
      (let ((run (apply #'+test-lib--run +test-lib--check "agent-panel" "--quick"
                        (append (cdr (+test-lib--check-args libs nil)) (+test-lib--agent libs)))))
        (should (eql (car run) 0))
        (should (string-match-p (concat "the quick check passed ([0-9]+ s), its tests: " test "$") (cdr run))))
      (should (equal (+test-lib--tests-run mine) (list (concat "JOBS=4 " test)))))))

(ert-deftest lib-scripts/a-quick-check-beside-a-full-one ()
  "A full check running (its lock held): a quick one of an agent's worktree
doesn't wait for it, nor asks the crew for a place; another in the same
worktree waits for that one, and one in the working copy for the full one."
  (let* ((libs (+test-lib--libs))
         (lock (make-temp-name (+test-tmp-file "lib-scripts/lock-")))
         (held (lambda (lock)
                 (+test-lib--write (expand-file-name "holder" lock) (format "%d agent-ui 10:00:00\n" (emacs-pid)))))
         (quick (lambda (&rest args)
                  (apply #'+test-lib--check libs "--quick" "--no-wait" (concat "LIB_CHECK_LOCK=" lock) args)))
         (agent (cons (+test-lib--suite-doom libs "exit 1") (+test-lib--agent libs))))
    (+test-lib--github libs "agent-workflow")
    (+test-lib--worktree libs "agent-workflow")
    (funcall held lock)
    (should (eql (car (apply quick agent)) 0))
    (should-not (+test-lib--suite-log libs))
    (should-not (file-exists-p (concat lock ".linus-agent-workflow")))
    (let ((run (funcall quick)))
      (should (eql (car run) 1))
      (should (string-search "another check runs: agent-ui (pid " (cdr run))))
    (delete-directory lock t)
    (funcall held (concat lock ".linus-agent-workflow"))
    (let ((run (apply quick agent)))
      (should (eql (car run) 1))
      (should (string-search "another check runs: agent-ui (pid " (cdr run))))))

(ert-deftest lib-scripts/publish-checks-a-quick-pass-in-full ()
  "A commit with only a quick pass: flow-publish.sh runs the full check on it,
then pushes it. The full check failing: the builder's, nothing pushed, the
quick pass taken back."
  (let* ((libs (+test-lib--libs))
         (dir (+test-lib--issue libs))
         (head (+test-lib--git dir "rev-parse" "HEAD"))
         (first (+test-lib--on-github libs "agent-workflow")))
    (should (eql (car (apply #'+test-lib--check libs "--quick" (+test-lib--agent libs))) 0))
    (should (+test-lib--stamp libs head "quick"))
    (let ((run (+test-lib--publish libs "FAIL_AT=test")))
      (should (eql (car run) 1))
      (should (equal (+test-lib--on-github libs "agent-workflow") first))
      (should-not (+test-lib--stamp libs head "quick")))
    (should (eql (car (apply #'+test-lib--check libs "--quick" (+test-lib--agent libs))) 0))
    (let ((run (+test-lib--publish libs)))
      (should (eql (car run) 0))
      (should (string-search "test and melpazoid, at once" (cdr run)))
      (should (+test-lib--stamp libs head "passed"))
      (should (equal (+test-lib--on-github libs "agent-workflow") head)))))
