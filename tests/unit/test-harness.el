;;; tests/unit/test-harness.el -*- lexical-binding: t; -*-
;; The unit test harness itself (tests/helper.el): a failed test's report,
;; its backtrace unprintable (a file it reads not read), still says its
;; condition, and the run goes on to the tests after it; no test sees the
;; shell's Beads settings; tests/run.sh keeps a failed file's log in
;; TEST_LOGS; a page's question unanswered in a wait is asked again; a wait
;; on a hidden page skips its test while the screen is locked (a stand-in
;; ioreg), and waits while it isn't, its frame brought to the Space shown
;; once its page was hidden 5 s in a row; a crashed end-to-end Emacs named
;; from macOS's crash report, run again only for WebKit's display link's
;; crash; an end-to-end Emacs started so macOS doesn't ask it to reopen its
;; windows after a crash; a test Emacs's servers' sockets in a folder of its
;; own, and run.sh failing if your Emacs's changed; on a Mac, its unit tests
;; in Docker (a stand-in docker).
;; run.sh: mac (the RAM disk's tests)

;; The screen's lock as presence asks it: its variables special here.
(+test-load "config/presence/lock")

(defun +test-harness--ioreg (locked &optional first)
  "A stand-in ioreg saying the screen is LOCKED (Yes or No), after running
FIRST (sh), if given: its file."
  (let ((file (expand-file-name "ioreg" (make-temp-file (+test-tmp-file "ioreg-") t))))
    (with-temp-file file
      (insert (format "#!/bin/sh\n%s\necho '    | |   \"IOConsoleUsers\" = ({\"IOConsoleLocked\" = %s})'\n"
                      (or first "") locked)))
    (set-file-modes file #o755)
    file))

(defmacro +test-harness--hidden-page (locked shown-at &rest body)
  "BODY with a wait's page hidden until SHOWN-AT (a time, nil: never), the
screen LOCKED (Yes or No) as a stand-in ioreg says, on macOS."
  (declare (indent 2))
  `(+test-on-macos
     (let ((+my/presence-ioreg-program (+test-harness--ioreg ,locked))
           (+test-hidden-total 0.0)
           (process-environment (cons "E2E_HIDDEN" process-environment)))
       (cl-letf (((symbol-function '+test--pump) (lambda (seconds) (accept-process-output nil seconds)))
                 ((symbol-function '+test--watch-pages-p) (lambda () t))
                 ((symbol-function '+test--visibility-ask)
                  (lambda ()
                    (setq +test--visibility (if (or (not ,shown-at) (< (float-time) ,shown-at))
                                                "hidden"
                                              "visible")))))
         ,@body))))

(defun +test-harness--unreadable (&rest _)
  "What reading a file signals when it can't be (as once in a full run)."
  (signal 'file-error (list "Opening input file" "Operation not permitted" "/emacs/etc/DOC")))

(ert-deftest harness/an-unprintable-backtrace-printed-plainly ()
  "Each frame's function and arguments, saying why; no file read."
  (cl-letf (((symbol-function 'find-lisp-object-file-name) #'+test-harness--unreadable))
    (let* ((frames (list (backtrace-make-frame :evald t :fun '= :args '("Interrupt" 0))
                         (backtrace-make-frame :evald t :fun 'apply :args '(= ("Interrupt" 0)))
                         (backtrace-make-frame :evald t :fun 'command-line :args nil)))
           (text (backtrace-to-string frames)))
      (should (equal text (concat "  (printed plainly: Opening input file: Operation not permitted, /emacs/etc/DOC)\n"
                                  "  =(\"Interrupt\" 0)\n"
                                  "  apply(= (\"Interrupt\" 0))\n"
                                  "  command-line()\n")))
      ;; The current one too.
      (should (string-search "harness/an-unprintable-backtrace-printed-plainly" (backtrace-to-string)))))
  ;; Printable: as ever.
  (let ((frames (list (backtrace-make-frame :evald t :fun 'car :args '((1 2))))))
    (should (equal (backtrace-to-string frames) "  car((1 2))\n"))))

(ert-deftest harness/a-page-s-question-unanswered-in-a-wait-asked-again ()
  "`+test-js' in a wait's predicate, WebKit not answering in its time (a
loaded machine, its page hidden: doom-5kt): the wait asks again, under its
own clock, not ended by an error; outside a wait, an error."
  (let ((asked 0))
    (cl-letf (((symbol-function '+test--pump) (lambda (seconds) (accept-process-output nil seconds)))
              ((symbol-function 'xwidget-webkit-execute-script)
               (lambda (_xwidget _script callback)
                 (when (= (cl-incf asked) 3)
                   (run-at-time 0 nil callback "true")))))
      (should (equal (+test-wait-for (lambda () (+test-js 'page "String(true)" 0.2)) 5) "true"))
      (should (= asked 3))
      (should (equal (should-error (+test-js 'page "String(1)" 0.2) :type '+test-js-no-answer)
                     '(+test-js-no-answer "String(1)"))))))

(ert-deftest harness/a-wait-s-hidden-seconds-told-to-run-sh ()
  "The seconds a wait's page was hidden, not counted by it, added up for
its Emacs and written to E2E_HIDDEN in whole seconds as they pass (not once
the wait is over: run.sh's cap may end before it), for run.sh's cap not to
count them either (doom-xgpj); its page shown, nothing added. The screen
not locked (a stand-in ioreg: the real one's answer not this test's)."
  (let* ((file (make-temp-file (+test-tmp-file "hidden-")))
         (system-type 'darwin)
         (+my/presence-ioreg-program (+test-harness--ioreg "No"))
         (process-environment (cons (concat "E2E_HIDDEN=" file) process-environment))
         (+test-hidden-total 0.0)
         (shown-at (+ (float-time) 2))
         (said nil)
         (written (lambda () (with-temp-buffer (insert-file-contents file) (buffer-string)))))
    (delete-file file)
    (cl-letf (((symbol-function '+test--pump) (lambda (seconds) (accept-process-output nil seconds)))
              ((symbol-function '+test--watch-pages-p) (lambda () t))
              ((symbol-function '+test--visibility-ask)
               (lambda () (setq +test--visibility (if (< (float-time) shown-at) "hidden" "visible")))))
      (should (+test-wait-for (lambda ()
                                (when (and (not said) (>= +test-hidden-total 1))
                                  (setq said (cons +test-hidden-total (funcall written))))
                                (>= (float-time) shown-at))
                              1))
      ;; A second hidden, written while the wait went on.
      (should said)
      (should (equal (cdr said) (format "%d\n" (floor (car said)))))
      (should (> +test-hidden-total 1.5))
      (should (equal (funcall written) (format "%d\n" (floor +test-hidden-total))))
      ;; Shown: nothing added.
      (let ((total +test-hidden-total))
        (should-not (+test-wait-for #'ignore 0.5))
        (should (= +test-hidden-total total))))))

(ert-deftest harness/a-wait-on-a-hidden-page-skipped-the-screen-locked ()
  "The screen locked (doom-5m5o): a wait whose page is hidden skips its test
at once, saying why (on stderr too), not after 2 minutes; outside a test, it
waits as ever; a page drawn all the same, no skip."
  (let ((began (float-time))
        said)
    (+test-harness--hidden-page "Yes" nil
      (cl-letf (((symbol-function '+test--stderr) (lambda (text) (push text said))))
        (should (equal (should-error (+test-wait-for #'ignore 10) :type 'ert-test-skipped)
                       '(ert-test-skipped "The screen is locked: WebKit draws no page")))
        (should (< (- (float-time) began) 5))
        (should (equal said '("Skipped: The screen is locked: WebKit draws no page\n")))
        ;; What it waits for there, all the same: no skip.
        (should (eq (+test-wait-for (lambda () t) 10) t))
        ;; Outside a test: it waits, its clock stopped.
        (cl-letf (((symbol-function 'ert-running-test) #'ignore))
          (let ((end (+ (float-time) 1.5)))
            (should (+test-wait-for (lambda () (>= (float-time) end)) 0.5))
            (should (> +test-hidden 1))))))))

(ert-deftest harness/a-wait-on-a-hidden-page-waits-the-screen-unlocked ()
  "The screen not locked: a wait whose page is hidden (a window over it)
waits, its clock stopped, as ever; no skip."
  (let ((shown-at (+ (float-time) 1.5)))
    (+test-harness--hidden-page "No" shown-at
      (should (+test-wait-for (lambda () (>= (float-time) shown-at)) 0.5))
      (should (> +test-hidden 1)))))

(ert-deftest harness/a-hidden-wait-s-seconds-count-asking-of-the-lock ()
  "The time asking whether the screen is locked takes (ioreg slow to start
on a loaded machine; 0.3 s here) is the page's hidden time too, in the
wait's and in what run.sh's cap doesn't count (doom-n4em)."
  (let ((shown-at (+ (float-time) 3)))
    (+test-harness--hidden-page "No" shown-at
      (let ((+my/presence-ioreg-program (+test-harness--ioreg "No" "sleep 0.3")))
        (should (+test-wait-for (lambda () (>= (float-time) shown-at)) 0.5))
        (should (> +test-hidden 2.5))
        (should (= +test-hidden +test-hidden-total))))))

(ert-deftest harness/a-page-hidden-in-a-row-its-frame-brought-back-once ()
  "A wait whose page is hidden `+test-hidden-bring-back' seconds in a row
(5; 1.2 here), the screen not locked, brings its frame to the Space shown
(its frame left on one not shown: doom-1tse), once, and goes on waiting:
hidden all the same (a window over it), not again. Hidden as long in
shorter spells, or the screen locked, not at all. Not the end-to-end run's
frame (a test's own), nothing done."
  (let ((brought 0)
        (+test-hidden-bring-back 1.2))
    (cl-letf (((symbol-function '+test--frame-bring-back) (lambda () (cl-incf brought))))
      ;; Hidden 3 s: brought back at 1.2 s, once, the wait going on.
      (let ((shown-at (+ (float-time) 3)))
        (+test-harness--hidden-page "No" shown-at
          (should (+test-wait-for (lambda () (>= (float-time) shown-at)) 0.5))
          (should (> +test-hidden 2.5))
          (should (= brought 1))))
      ;; Hidden half a second at a time, shown between: 1.5 s hidden in all,
      ;; not brought back.
      (+test-harness--hidden-page "No" nil
        (let ((asked 0))
          (cl-letf (((symbol-function '+test--visibility-ask)
                     (lambda () (setq +test--visibility (if (cl-oddp (cl-incf asked)) "hidden" "visible")))))
            (should-not (+test-wait-for #'ignore 2))
            (should (> +test-hidden 1.2))
            (should (= brought 1)))))
      ;; The screen locked, outside a test (in one, it's skipped): hidden 2 s,
      ;; not brought back.
      (let ((shown-at (+ (float-time) 2)))
        (+test-harness--hidden-page "Yes" shown-at
          (cl-letf (((symbol-function 'ert-running-test) #'ignore))
            (should (+test-wait-for (lambda () (>= (float-time) shown-at)) 0.5))
            (should (> +test-hidden 1.5))
            (should (= brought 1)))))))
  ;; Not the end-to-end run's frame: nothing done.
  (let ((+test-e2e-frame nil))
    (should-not (+test--frame-bring-back))))

(ert-deftest harness/the-screen-locked-asked-as-presence-asks ()
  "ioreg's answer read as presence reads it, all of it (its last line read
after it exited); no command, one failing or not answering in 2 s (logind
over D-Bus can take 25 s): not locked, the one not answering stopped."
  (+test-on-macos
    (let ((+my/presence-ioreg-program (+test-harness--ioreg "Yes")))
      (should (+test-screen-locked-p)))
    (let ((+my/presence-ioreg-program (+test-harness--ioreg "No")))
      (should-not (+test-screen-locked-p)))
    (let ((+my/presence-ioreg-program "/nonexistent/ioreg"))
      (should-not (+test-screen-locked-p)))
    (let ((+my/presence-ioreg-program (+test-harness--ioreg "Yes" "exit 1")))
      (should-not (+test-screen-locked-p)))
    (let ((+my/presence-ioreg-program (+test-harness--ioreg "Yes" "sleep 10"))
          (began (float-time)))
      (should-not (+test-screen-locked-p))
      (should (< (- (float-time) began) 4))
      (should-not (seq-find (lambda (p) (string-prefix-p "test-lock" (process-name p))) (process-list))))))

(ert-deftest harness/a-failure-reported-the-run-goes-on ()
  "A batch run (as tests/run.sh runs a file) whose failing test's backtrace
can't be printed: the failure's condition said, the test after it run, the
run not aborted (exit status 1, not 2)."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "harness-") t)))
         (file (expand-file-name "test-run.el" dir)))
    (with-temp-file file
      (insert ";;; -*- lexical-binding: t; -*-\n"
              (prin1-to-string
               '(advice-add 'find-lisp-object-file-name :override
                            (lambda (&rest _)
                              (signal 'file-error '("Opening input file" "Operation not permitted" "DOC")))))
              "\n(ert-deftest run/a-first () (should t))\n"
              "(ert-deftest run/b-fails () (should (= (length \"three\") 0)))\n"
              "(ert-deftest run/c-after () (should t))\n"))
    (with-temp-buffer
      (let* ((process-environment (cons (concat "TEST_TMP=" dir) process-environment))
             (status (call-process (expand-file-name invocation-name invocation-directory) nil t nil
                                   "--batch" "-Q" (concat "--init-directory=" dir "home")
                                   "-l" (expand-file-name "helper.el" +test-dir)
                                   "-l" file "-f" "ert-run-tests-batch-and-exit"))
             (output (buffer-string)))
        (should (equal (list status (string-search "Aborted" output)) (list 1 nil)))
        (should (string-search "(printed plainly: Opening input file: Operation not permitted, DOC)"
                               output))
        (should (string-search "  ert-run-tests-batch-and-exit()" output))
        (should (string-search "Test run/b-fails condition:" output))
        (should (string-search "(= (length \"three\") 0)" output))
        (should (string-match-p "passed +3/3 +run/c-after" output))
        (should (string-search "Ran 3 tests, 2 results as expected, 1 unexpected" output))))))

(ert-deftest harness/no-test-sees-the-shells-beads-settings ()
  "A batch run (as tests/run.sh runs a file) from a crew's agent's shell,
BEADS_DIR, BEADS_ACTOR, AGENT_WORKSPACE_AGENT... set: neither its tests nor
what they run see them (bd would use the project's issues); the other
variables are kept. Nor does this Emacs. bd's usage metrics are off for
them (DO_NOT_TRACK)."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "harness-") t)))
         (file (expand-file-name "test-run.el" dir))
         (crew '("BEADS_DIR" "BEADS_DB" "BEADS_ACTOR" "BD_ACTOR" "AGENT_WORKSPACE_AGENT")))
    (should-not (seq-some #'getenv crew))
    (should (equal (getenv "DO_NOT_TRACK") "1"))
    (with-temp-file file
      (insert ";;; -*- lexical-binding: t; -*-\n"
              (prin1-to-string
               `(ert-deftest run/env ()
                  (should-not (seq-some #'getenv ',crew))
                  (message "ENV<<%s>>ENV" (with-temp-buffer (call-process "env" nil t nil) (buffer-string)))))))
    (with-temp-buffer
      (let* ((process-environment
              (append (list (concat "TEST_TMP=" dir) (concat "BEADS_DIR=" dir ".beads")
                            (concat "BEADS_DB=" dir ".beads/beads.db")
                            "BEADS_ACTOR=tester" "BD_ACTOR=tester" "AGENT_WORKSPACE_AGENT=tester")
                      process-environment))
             (status (call-process (expand-file-name invocation-name invocation-directory) nil t nil
                                   "--batch" "-Q" (concat "--init-directory=" dir "home")
                                   "-l" (expand-file-name "helper.el" +test-dir)
                                   "-l" file "-f" "ert-run-tests-batch-and-exit"))
             (output (buffer-string))
             (env (and (string-match "ENV<<\\(\\(?:.\\|\n\\)*?\\)>>ENV" output) (match-string 1 output))))
        (should (equal status 0))
        (should (string-match-p "passed +1/1 +run/env" output))
        (should (string-match-p (concat "^TEST_TMP=" (regexp-quote dir) "$") env))
        (should (string-match-p "^DO_NOT_TRACK=1$" env))
        (dolist (name crew)
          (should-not (string-match-p (concat "^" name "=") env)))))))

;; A FILE STUCK (tests/helper.el's)
(defun +test-harness--stuck (tests)
  "TESTS (forms, `ert-deftest's) run by an Emacs set up by `+test-e2e-run'
\(its frame left out: batch), sent SIGUSR2 (run.sh's, at its time limit)
once one of them calls (stuck): (STATUS OUTPUT), it given 5 s to end."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "harness-") t)))
         (file (expand-file-name "test-run.el" dir))
         (stuck (expand-file-name "stuck" dir)))
    (with-temp-file file
      (insert ";;; -*- lexical-binding: t; -*-\n"
              (prin1-to-string `(defun stuck () (write-region "" nil ,stuck))) "\n"
              (mapconcat #'prin1-to-string tests "\n")))
    (with-temp-buffer
      (let* ((process-environment (cons (concat "TEST_TMP=" dir) process-environment))
             (process (make-process
                       :name "stuck-emacs" :buffer (current-buffer) :noquery t :connection-type 'pipe
                       :command (list (expand-file-name invocation-name invocation-directory)
                                      "--batch" "-Q" (concat "--init-directory=" dir "home")
                                      "-l" (expand-file-name "helper.el" +test-dir) "-l" file
                                      "--eval" "(cl-letf (((symbol-function 'run-with-idle-timer) #'ignore)) (+test-e2e-run))"
                                      "-f" "ert-run-tests-batch-and-exit"))))
        (unwind-protect
            (progn
              (should (+test-wait-for (lambda () (file-exists-p stuck)) 30))
              (+test-sleep 0.3)
              (signal-process process 'sigusr2)
              (should (+test-wait-for (lambda () (not (process-live-p process))) 5))
              (list (process-exit-status process) (buffer-string)))
          (when (process-live-p process) (delete-process process)))))))

(ert-deftest harness/a-stuck-test-says-where-on-sigusr2 ()
  "Stuck in a test waiting for a process that never ends, SIGUSR2 (run.sh's,
at its time limit) has the backtrace written, the wait and the test named,
and Emacs exit with 124 at once. Killed at once, its log said nothing of
where it was stuck (doom-u8b6). The tests before it, one failing and one in
error, report as before. Stuck in a Lisp loop, its backtrace names the loop:
written by the debugger, or by ERT, which took the test as a quit."
  (pcase-let ((`(,status ,output)
               (+test-harness--stuck
                '((ert-deftest run/a-fails () (should (= (length "three") 0)))
                  (ert-deftest run/b-errors () (car 1))
                  (ert-deftest run/c-stuck ()
                    (stuck)
                    (let ((process (make-process :name "never-ends" :command '("sleep" "60")
                                                 :noquery t :connection-type 'pipe)))
                      (while (accept-process-output process))))))))
    (should (= status 124))
    (should (string-search "Test run/a-fails condition:" output))
    (should (string-match-p "FAILED +1/3 +run/a-fails" output))
    (should (string-search "(wrong-type-argument listp 1)" output))
    (should (string-match-p "FAILED +2/3 +run/b-errors" output))
    (should (string-match-p "^Backtrace (the debugger entered, .*: run.sh's SIGUSR2 at its time limit):$"
                            output))
    (should (string-search "  accept-process-output(#<process never-ends>)" output))
    (should (string-search "ert-run-test(#s(ert-test :name run/c-stuck " output))
    (should-not (string-search "Ran 3 tests" output)))
  (pcase-let ((`(,_ ,output)
               (+test-harness--stuck
                '((defun walk-up (path)
                    (while (not (equal path "/never"))
                      (setq path (directory-file-name (file-name-directory path)))))
                  (byte-compile 'walk-up)
                  (ert-deftest run/loops () (stuck) (walk-up "/private/tmp/a/b"))))))
    (should (string-match-p "^\\(?:Backtrace (the debugger entered\\|Test run/loops backtrace:\\)" output))
    (should (string-match-p "^[ *] walk-up(\"/" output))))

;; ====== TESTS/RUN.SH ======

(defvar +test-harness--stdin-open nil
  "Non-nil: `+test-harness--run-sh''s run.sh reads from a pipe left open
\(20 s), as from a terminal, not from /dev/null.")

(defvar +test-harness--kind "unit"
  "The kind of tests `+test-harness--run-sh''s run.sh runs (\"unit\", \"e2e\").")

(defvar +test-harness--durations nil
  "The tests/.durations of `+test-harness--run-sh''s copy of run.sh: its
text before the run (nil: none), set to its text after (nil: none).")

(defun +test-harness--run-sh-copy (files)
  "A copy of tests/run.sh (its crash-report.el too) in a temp folder of its
own (its tests/), FILES its unit tests ((NAME . CONTENT) each; NAME
\"e2e/test-x.el\": an end-to-end one), its helper.el loading this one,
`+test-harness--durations' its tests/.durations: the folder."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-") t)))
         (tests (expand-file-name "tests/" dir)))
    (make-directory (expand-file-name "unit/" tests) t)
    (make-directory (expand-file-name "e2e/" tests) t)
    (make-directory (expand-file-name "scripts/" dir) t)
    (copy-file (expand-file-name "run.sh" +test-dir) (expand-file-name "run.sh" tests))
    (copy-file (expand-file-name "crash-report.el" +test-dir) (expand-file-name "crash-report.el" tests))
    (dolist (script '("scripts/ui.sh" "scripts/suite-place.sh"))
      (copy-file (expand-file-name script +test-root) (expand-file-name script dir)))
    ;; Asked for a place for the whole suite: its arguments noted, never the
    ;; user's crew's agent-workspace.
    (make-directory (expand-file-name "cmd/" dir) t)
    (with-temp-file (expand-file-name "cmd/agent-workspace" dir)
      (insert "#!/bin/sh\necho \"asked: $*\" >&2\n"))
    (set-file-modes (expand-file-name "cmd/agent-workspace" dir) #o755)
    (with-temp-file (expand-file-name "helper.el" tests)
      (prin1 `(load ,(expand-file-name "helper.el" +test-dir) nil t) (current-buffer)))
    (pcase-dolist (`(,name . ,content) files)
      (with-temp-file (expand-file-name (if (string-prefix-p "e2e/" name) name (concat "unit/" name)) tests)
        (insert ";;; -*- lexical-binding: t; -*-\n" content)))
    (when +test-harness--durations
      (write-region +test-harness--durations nil (expand-file-name ".durations" tests)))
    dir))

(defun +test-harness--run-sh-env (dir env)
  "The environment of the copy of run.sh in DIR: ENV (\"VAR=value\" each),
this Emacs its EMACS, its runs' folders in DIR (TMPDIR), 2 at once.
E2E_TESTS=1 if the kind run is \"e2e\", else not set, unless ENV says."
  (append env
          (list (if (equal +test-harness--kind "e2e") "E2E_TESTS=1" "E2E_TESTS")
                (concat "EMACS=" (expand-file-name invocation-name invocation-directory))
                (concat "TMPDIR=" dir) "JOBS=2")
          process-environment))

(defun +test-harness--run-sh (files env &rest names)
  "A copy of tests/run.sh run on FILES, tests of the kind
`+test-harness--kind' ((NAME . CONTENT) each, see `+test-harness--run-sh-copy'),
ENV added to its environment (\"VAR=value\" each), NAMES the files to run
(none: all): (STATUS OUTPUT). Its runs' folders in a temp folder of their
own (TMPDIR); its helper.el loads this one. Its tests/.durations
`+test-harness--durations', before and after."
  (let* ((dir (+test-harness--run-sh-copy files))
         (run-sh (expand-file-name "tests/run.sh" dir))
         (durations (expand-file-name "tests/.durations" dir)))
    (prog1 (let ((process-environment (+test-harness--run-sh-env dir env)))
             (with-temp-buffer
               (list (if +test-harness--stdin-open
                         (apply #'call-process "bash" nil t nil "-c"
                                (concat "bash \"$0\" " +test-harness--kind " \"$@\" < <(exec sleep 20 2>/dev/null)")
                                run-sh names)
                       (apply #'call-process "bash" nil t nil run-sh +test-harness--kind names))
                     (buffer-string))))
      (setq +test-harness--durations
            (and (file-exists-p durations)
                 (with-temp-buffer (insert-file-contents durations) (buffer-string)))))))

(defun +test-harness--mounted-p (dir)
  "Non-nil if a file system is mounted at DIR."
  (string-search (concat " on " (directory-file-name (file-truename dir)) " (")
                 (with-temp-buffer (call-process "mount" nil t) (buffer-string))))

(defun +test-harness--ram-disk (dir)
  "A RAM disk of 16 MB mounted at DIR/ram, as run.sh mounts its own: its
device read from hdiutil's stdout alone (macOS 27 warns on its stderr that
attach is deprecated: read with it, the warning's first word was taken for
the device and every disk made was left attached); one not made ready,
detached."
  (let ((dev (with-temp-buffer
               (call-process "hdiutil" nil '(t nil) nil "attach" "-nomount" "ram://32768")
               (goto-char (point-min))
               (and (re-search-forward "^/dev/disk[0-9]+" nil t) (match-string 0))))
        (ready nil))
    (should dev)
    (unwind-protect
        (progn
          (make-directory (expand-file-name "ram" dir) t)
          (should (eql 0 (call-process "newfs_hfs" nil nil nil "-v" "doom-tests" dev)))
          (should (eql 0 (call-process "diskutil" nil nil nil "mount" "nobrowse" "-mountPoint"
                                       (expand-file-name "ram" dir) dev)))
          (should (+test-harness--mounted-p (expand-file-name "ram" dir)))
          (setq ready t))
      (unless ready
        (call-process "hdiutil" nil nil nil "detach" dev "-force" "-quiet")))))

(defun +test-harness--detach (dir)
  "DIR/ram detached, if it's mounted."
  (when (+test-harness--mounted-p (expand-file-name "ram" dir))
    (call-process "hdiutil" nil nil nil "detach" (expand-file-name "ram" dir) "-force" "-quiet")))

(defun +test-harness--log-folder (output name)
  "The run folder of the file NAME (test-NAME.el) whose full log OUTPUT
shows."
  (and (string-match (concat "full log: \\(.*/unit-test-" name "\\)/log\\.txt") output)
       (file-name-as-directory (match-string 1 output))))

(defun +test-harness--shown-in-order (output names)
  "Non-nil if OUTPUT shows the results of the files NAMES (test-a...) in
that order."
  (let ((at (mapcar (lambda (name) (string-match (concat "unit +" name " ") output)) names)))
    (and (not (memq nil at)) (equal at (sort (copy-sequence at) #'<)))))

(ert-deftest harness/run-sh-longest-first-each-result-as-it-ends ()
  "tests/run.sh starts the longest files first, as long as each took in its
last run (tests/.durations), a file marked slow first when no run timed it;
each result shows as its file ends, not in file order (the first one was
shown after 200 s: test-actions.el started after every slow one). Each
file's time written back for the next run, the other files' and kinds'
kept. One at a time (JOBS=1): the order they end in, they start in."
  (let ((files '(("test-a.el" . "(ert-deftest run/a () (should t))\n")
                 ("test-b.el" . "(ert-deftest run/b () (should t))\n")
                 ("test-c.el" . ";; run.sh: slow (marked).\n(ert-deftest run/c () (should t))\n"))))
    (let ((+test-harness--durations nil))
      (pcase-let ((`(,status ,output) (+test-harness--run-sh files '("RAM_DISK=0" "JOBS=1"))))
        (should (= status 0))
        (should (+test-harness--shown-in-order output '("test-c" "test-a" "test-b")))
        (dolist (name '("a" "b" "c"))
          (should (string-match-p (format "^unit test-%s 1 [0-9]+$" name) +test-harness--durations)))))
    (let ((+test-harness--durations
           "unit test-a 1 3\nunit test-b 1 40\nunit test-c 1 1\nunit test-gone 1 7\ne2e test-a 1 99\n"))
      (pcase-let ((`(,status ,output) (+test-harness--run-sh files '("RAM_DISK=0" "JOBS=1"))))
        (should (= status 0))
        (should (+test-harness--shown-in-order output '("test-b" "test-a" "test-c")))
        (should (string-match-p "^unit test-gone 1 7$" +test-harness--durations))
        (should (string-match-p "^e2e test-a 1 99$" +test-harness--durations))
        (should-not (string-match-p "^unit test-b 1 40$" +test-harness--durations))
        (should (= (length (split-string +test-harness--durations "\n" t)) 5))))
    ;; Only some run: the others' times kept.
    (let ((+test-harness--durations "unit test-a 1 3\nunit test-b 1 40\n"))
      (+test-harness--run-sh files '("RAM_DISK=0" "JOBS=1") "a")
      (should (string-match-p "^unit test-b 1 40$" +test-harness--durations))
      (should (string-match-p "^unit test-a 1 [0-9]+$" +test-harness--durations)))))

(ert-deftest harness/run-sh-all-takes-a-crew-s-place ()
  "Run by an agent of a crew, `run.sh all' asks for a place for a test suite
before its first test; with a file named, or `unit', it doesn't, nor does
the user's `run.sh all'."
  (let ((files '(("test-a.el" . "(ert-deftest run/a () (should t))\n")))
        (agent '("AGENT_WORKSPACE_AGENT=ken")))
    (let ((+test-harness--kind "all"))
      (pcase-let ((`(,status ,output) (+test-harness--run-sh files agent)))
        (should (eql status 0))
        (should (string-match "\\`asked: suite --project .* --name tests/run\\.sh all\n" output))
        (should (string-match-p "All 1 test files passed" output)))
      (should-not (string-search "asked:" (cadr (+test-harness--run-sh files agent "a"))))
      (should-not (string-search "asked:" (cadr (+test-harness--run-sh files '("AGENT_WORKSPACE_AGENT"))))))
    (should-not (string-search "asked:" (cadr (+test-harness--run-sh files agent))))))

;; The end-to-end tests disabled, unless E2E_TESTS=1. Their Emacs, run or
;; not, is a stand-in that notes the files it's given.

(defun +test-harness--e2e-emacs ()
  "A stand-in for EMACS_GUI, its test passing: its path. It notes its
arguments, a line a run, in the file of that path and \".ran\"."
  (let ((emacs (expand-file-name "emacs" (make-temp-file (+test-tmp-file "fake-emacs-") t))))
    (with-temp-file emacs
      (insert "#!/bin/bash\necho \"$*\" >>\"$0.ran\"\n"
              "echo 'Ran 1 tests, 1 results as expected, 0 unexpected (2026-12-30 18:00:00+0200, 0.1 sec)'\n"))
    (set-file-modes emacs #o755)
    emacs))

(defconst +test-harness--e2e-files
  '(("test-tabs.el" . "(ert-deftest run/tabs () (should t))\n")
    ("test-fails.el" . "(ert-deftest run/fails () (should nil))\n")
    ("e2e/test-tabs.el" . "") ("e2e/test-merge.el" . ""))
  "Unit and end-to-end test files, for `+test-harness--run-sh'.")

(ert-deftest harness/run-sh-end-to-end-tests-disabled ()
  "`run.sh all' and `run.sh NAME' run the unit tests only, saying in a line
that the end-to-end tests are disabled; a unit test failing still fails
them. `run.sh e2e' runs nothing, says how to run them by hand, and exits 2.
`run.sh unit' says nothing of them. Any E2E_TESTS but 1: disabled too."
  (let* ((emacs (+test-harness--e2e-emacs))
         (said "The end-to-end tests are disabled: the unit tests only (E2E_TESTS=1 runs both)")
         (run (lambda (kind env &rest names)
                (let ((+test-harness--kind kind)
                      (+test-harness--durations nil))
                  (apply #'+test-harness--run-sh +test-harness--e2e-files
                         (append env (list (concat "EMACS_GUI=" emacs) "RAM_DISK=0" "AGENT_WORKSPACE_AGENT"))
                         names)))))
    (pcase-let ((`(,status ,output) (funcall run "all" nil)))
      (should (= status 1))
      (should (= (length (split-string output (regexp-quote said))) 2))
      (should (string-search "1 failed: unit/test-fails; 1 passed" output)))
    (pcase-let ((`(,status ,output) (funcall run "tabs" '("E2E_TESTS=0"))))
      (should (= status 0))
      (should (string-search said output))
      (should (string-search "All 1 test files passed" output)))
    (pcase-let ((`(,status ,output) (funcall run "e2e" '("E2E_TESTS"))))
      (should (= status 2))
      (should (equal output "✖ run.sh: the end-to-end tests are disabled, none run. By hand: E2E_TESTS=1 tests/run.sh e2e\n")))
    (pcase-let ((`(,status ,output) (funcall run "e2e" '("E2E_TESTS") "tabs")))
      (should (= status 2))
      (should (string-suffix-p "E2E_TESTS=1 tests/run.sh e2e tabs\n" output)))
    (should-not (string-search "end-to-end" (cadr (funcall run "unit" nil "tabs"))))
    (should-not (file-exists-p (concat emacs ".ran")))))

(ert-deftest harness/run-sh-end-to-end-tests-by-hand ()
  "With E2E_TESTS=1, `run.sh e2e tabs' runs tests/e2e/test-tabs.el alone, and
`run.sh tabs' the unit file of that name too, nothing said of disabled."
  (dolist (case '(("e2e" ("tabs") "All 1 test files passed")
                  ("tabs" () "All 2 test files passed")))
    (pcase-let* ((`(,kind ,names ,passed) case)
                 (emacs (+test-harness--e2e-emacs))
                 (+test-harness--kind kind)
                 (+test-harness--durations nil)
                 (`(,status ,output)
                  (apply #'+test-harness--run-sh +test-harness--e2e-files
                         (list "E2E_TESTS=1" (concat "EMACS_GUI=" emacs) "RAM_DISK=0") names))
                 (ran (with-temp-buffer (insert-file-contents (concat emacs ".ran"))
                                        (split-string (buffer-string) "\n" t))))
      (should (equal (list status output) (list 0 output)))
      (should (string-match-p "e2e +test-tabs +1 tests" output))
      (should (string-search passed output))
      (should-not (string-search "disabled" output))
      (should (= (length ran) 1))
      (should (string-search "/tests/e2e/test-tabs.el " (car ran))))))

(ert-deftest harness/github-runs-no-end-to-end-test ()
  "GitHub's workflow runs the unit tests in each job, and never enables or
runs the end-to-end ones."
  (with-temp-buffer
    (insert-file-contents (expand-file-name ".github/workflows/tests.yml" +test-root))
    (let (runs)
      (while (re-search-forward "run: .*?\\(tests/\\(?:linux/\\)?run\\.sh.*\\)" nil t) (push (match-string 1) runs))
      (should (equal (nreverse runs) '("tests/linux/run.sh unit" "tests/run.sh unit"))))
    (goto-char (point-min))
    (should-not (re-search-forward "E2E_\\|run\\.sh \\(?:e2e\\|all\\)" nil t))))

(ert-deftest harness/no-git-maintenance-beside-a-bd-template ()
  "Making a bd project starts no git maintenance: it went on in the
background, and its lock file, gone while cp copied the template, failed
the copy."
  (skip-unless (executable-find "bd"))
  (let* ((dir (make-temp-file (+test-tmp-file "bd-maintenance-") t))
         (trace (+test-tmp-file "bd-maintenance.trace"))
         (process-environment (cons (concat "GIT_TRACE=" trace) process-environment))
         (default-directory (file-name-as-directory dir))
         (+test-bd--templates nil))
    (+test-bd-init "--quiet" "--prefix" "m")
    (with-temp-buffer
      (insert-file-contents trace)
      (should (string-search "git commit" (buffer-string)))
      (goto-char (point-min))
      (should-not (re-search-forward "run_command:.*git maintenance run" nil t)))))

(ert-deftest harness/run-sh-tests-read-nothing ()
  "A test asking (y-or-n-p) gets no answer: its Emacs's stdin /dev/null,
whatever run.sh's is (a terminal, a pipe left open), the question an error
at once. Bash 3.2 gave it run.sh's stdin once a loop had read from <<<:
the question waited on the terminal, the file never ended."
  (let ((+test-harness--stdin-open t)
        (start (float-time)))
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh '(("test-asks.el" . "(ert-deftest run/asks () (should-error (y-or-n-p \"Go? \")))\n"))
                                        '("RAM_DISK=0"))))
      (should (= status 0))
      (should (string-match-p "unit +test-asks +1 tests" output))
      (should (< (- (float-time) start) 15)))))

(ert-deftest harness/run-sh-an-e2e-file-s-hidden-seconds-not-counted ()
  "An end-to-end file's cap (E2E_TIMEOUT) doesn't count the seconds its
waits spent with their page hidden, as its Emacs says them (E2E_HIDDEN,
tests/helper.el's A PAGE HIDDEN): test-pdf, hidden in a full run, was
killed after 180 s, its waits forgiving it (doom-xgpj). The cap 3 s: a file
that takes 4 s, 6 of its seconds hidden, passes; one stuck, 1 s hidden,
killed after 4 s, saying so. Their Emacs a stand-in: the screen isn't the
test's."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "fake-emacs-") t)))
         (emacs (expand-file-name "emacs" dir))
         (+test-harness--kind "e2e")
         (+test-harness--durations nil)
         (start (float-time)))
    (with-temp-file emacs
      (insert "#!/bin/bash\n"
              "case \"$*\" in\n"
              "  *test-hidden.el*) echo 6 >\"$E2E_HIDDEN\"; sleep 4\n"
              "    echo 'Ran 1 tests, 1 results as expected, 0 unexpected (2026-12-14 18:00:00+0200, 4.0 sec)' ;;\n"
              "  *test-stuck.el*) echo 1 >\"$E2E_HIDDEN\"; exec sleep 120 ;;\n"
              "esac\n"))
    (set-file-modes emacs #o755)
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh '(("e2e/test-hidden.el" . "") ("e2e/test-stuck.el" . ""))
                                        (list (concat "EMACS_GUI=" emacs) "E2E_TIMEOUT=3"))))
      (should (= status 1))
      (should (string-match-p "e2e +test-hidden +1 tests" output))
      (should (string-match-p "e2e +test-stuck +FAIL" output))
      (should (string-match-p "TIMED OUT after 3s, besides 1s its page was hidden" output))
      ;; Not left to sleep its 120 s, with room for a full run's load
      ;; (as in the test below).
      (should (< (- (float-time) start) 90)))))

(ert-deftest harness/run-sh-a-stuck-file-s-backtrace ()
  "An end-to-end file still running at its cap (E2E_TIMEOUT) is sent SIGUSR2
first (tests/helper.el's A FILE STUCK): one that writes its backtrace and
exits, the report shows where it was stuck, its log says so before TIMED
OUT, and it isn't kept 5 s more; one whose stuck test ERT took as a quit,
the report shows that test's backtrace (not a failure's), and its QUIT;
one that doesn't answer, killed after 5 s, TIMED OUT all the same. Their
Emacs a stand-in: the screen isn't the test's."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "fake-emacs-") t)))
         (emacs (expand-file-name "emacs" dir))
         (+test-harness--kind "e2e")
         (+test-harness--durations nil)
         (quits (expand-file-name "quits.txt" dir))
         (start (float-time)))
    (with-temp-file quits
      (insert "Test run/a-fails backtrace:\n"
              "  ert-fail(((should (= 1 2)) :form (= 1 2) :value nil))\n"
              "Test run/a-fails condition:\n"
              "    (ert-test-failed ((should (= 1 2)) :form (= 1 2) :value nil))\n"
              "   FAILED  1/2  run/a-fails (0.000107 sec)\n"
              "Test run/b-loops backtrace:\n"
              "* file-name-directory(\"/\")\n"
              "  walk-up(\"/private/tmp/a/b\")\n"
              "Test run/b-loops condition:\n"
              "    (quit)\n"
              "     QUIT  2/2  run/b-loops (3.135832 sec)\n\n"
              "Ran 2 tests, 0 results as expected, 1 unexpected (2026-12-19 19:10:18+0200, 3.479282 sec)\n\n"
              "1 unexpected results:\n"
              "   FAILED  run/a-fails\n"
              "     QUIT  run/b-loops\n\n"))
    (with-temp-file emacs
      (insert "#!/bin/bash\n"
              "case \"$*\" in\n"
              "  *test-quits.el*) trap 'cat " (shell-quote-argument quits) "; exit 0' USR2\n"
              "    while :; do sleep 0.1; done ;;\n"
              "  *test-answers.el*)\n"
              "    trap 'echo \"Backtrace (the debugger entered, (lambda): run.sh'\\''s SIGUSR2 at its time limit):\"\n"
              "          echo \"  accept-process-output(#<process Process Future>)\"; exit 124' USR2\n"
              "    while :; do sleep 0.1; done ;;\n"
              "  *test-deaf.el*) trap '' USR2; exec sleep 120 ;;\n"
              "esac\n"))
    (set-file-modes emacs #o755)
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh '(("e2e/test-answers.el" . "") ("e2e/test-deaf.el" . "")
                                          ("e2e/test-quits.el" . ""))
                                        (list (concat "EMACS_GUI=" emacs) "E2E_TIMEOUT=2" "JOBS=3"))))
      (should (= status 1))
      (should (string-match-p "e2e +test-answers +FAIL" output))
      (should (string-match-p "e2e +test-quits +FAIL 2 tests, 1 failed" output))
      (should (string-match-p (concat "^ +Test run/a-fails condition:\n.*\n +FAILED  1/2  run/a-fails .*\n"
                                      " +Test run/b-loops backtrace:\n"
                                      " +\\* file-name-directory(\"/\")\n"
                                      " +  walk-up(\"/private/tmp/a/b\")\n"
                                      " +Test run/b-loops condition:\n +(quit)\n +QUIT  2/2  run/b-loops .*\n"
                                      " +FAILED  run/a-fails\n +QUIT  run/b-loops\n"
                                      " +TIMED OUT after 2s\n")
                              output))
      (should-not (string-search "Test run/a-fails backtrace:" output))
      (should (string-match-p "e2e +test-deaf +FAIL" output))
      (should (string-match-p (concat "^ +Backtrace (the debugger entered, (lambda): run.sh's SIGUSR2 at its time limit):\n"
                                      " +  accept-process-output(#<process Process Future>)\n"
                                      " +TIMED OUT after 2s\n")
                              output))
      (cl-flet ((read-file (name file)
                  (should (string-match (format "full log: \\(.*/e2e-test-%s\\)/log\\.txt" name) output))
                  (with-temp-buffer
                    (insert-file-contents (expand-file-name file (match-string 1 output)))
                    (buffer-string))))
        (should (string-match-p "\\`Backtrace (the debugger entered.*\n.*accept-process-output.*\nTIMED OUT after 2s\n\\'"
                                (read-file "answers" "log.txt")))
        (should (equal (read-file "deaf" "log.txt") "TIMED OUT after 2s\n"))
        ;; Begun together, the same cap: the deaf one kept 5 s more, the
        ;; other not.
        (let ((answers (string-to-number (read-file "answers" "seconds")))
              (deaf (string-to-number (read-file "deaf" "seconds"))))
          (should (>= deaf 6))
          (should (>= (- deaf answers) 3))))
      ;; Not left to sleep its 120 s, with room for a full run's load
      ;; (run.sh's start and end fork a lot: 8 s once, in a load spike).
      (should (< (- (float-time) start) 90)))))

(ert-deftest harness/run-sh-an-e2e-file-s-cap-by-the-clock ()
  "An end-to-end file's cap (E2E_TIMEOUT) and its 5 s grace after SIGUSR2
are counted by the clock, not in run.sh's rounds of `sleep 0.1': a round is
a fork and an exec too, 0.35 s under a full run's load, and a cap of 4 s
took 15, the real 180 s 243 (doom-8obd). The load stood in for by a sleep
that takes 0.5 s for 0.1, the file deaf to SIGUSR2: kept its cap and its
grace (more than 7 s), not their rounds (35 s at least). Its Emacs a
stand-in: the screen isn't the test's."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "fake-emacs-") t)))
         (emacs (expand-file-name "emacs" dir))
         (sleep (expand-file-name "sleep" dir))
         (+test-harness--kind "e2e")
         (+test-harness--durations nil))
    (with-temp-file sleep
      (insert "#!/bin/bash\n"
              "case \"$*\" in 0.1) exec /bin/sleep 0.5 ;; *) exec /bin/sleep \"$@\" ;; esac\n"))
    (with-temp-file emacs
      (insert "#!/bin/bash\n"
              "trap '' USR2; exec sleep 120\n"))
    (set-file-modes sleep #o755)
    (set-file-modes emacs #o755)
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh '(("e2e/test-deaf.el" . ""))
                                        (list (concat "PATH=" dir ":" (getenv "PATH"))
                                              (concat "EMACS_GUI=" emacs) "E2E_TIMEOUT=2"))))
      (should (= status 1))
      (should (string-match-p "e2e +test-deaf +FAIL" output))
      (should (string-match "full log: \\(.*/e2e-test-deaf\\)/log\\.txt" output))
      (let ((seconds (with-temp-buffer
                       (insert-file-contents (expand-file-name "seconds" (match-string 1 output)))
                       (string-to-number (buffer-string)))))
        (should (>= seconds 7))
        (should (< seconds 20))))))

(ert-deftest harness/run-sh-a-lane-for-the-shortest ()
  "With 4 slots or more, one takes the shortest file first, the others the
longest (results show from the start); a file running alone first, by
itself, then both lanes (it isn't starved by the short ones). Each file
notes when run.sh started it (its Emacs process's start), then takes 2 s.
Noting when its test ran instead counted its Emacs's loading too: under
CI's load, one of the first wave was over 1.5 s late (Linux)."
  (let* ((when (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-when-") t)))
         (file (lambda (name &optional mark)
                 (cons (format "test-%s.el" name)
                       (format "%s(ert-deftest run/%s () (write-region (format \"%%f\" (float-time (alist-get 'start (process-attributes (emacs-pid))))) nil %S) (sleep-for 2))\n"
                               (if mark (concat mark "\n") "") name (expand-file-name name when)))))
         (files (list (funcall file "a") (funcall file "b") (funcall file "c") (funcall file "d")
                      (funcall file "e") (funcall file "f") (funcall file "g" ";; run.sh: alone (by the clock)")))
         (+test-harness--durations
          "unit test-a 1 50\nunit test-b 1 40\nunit test-c 1 30\nunit test-d 1 20\nunit test-e 1 1\nunit test-f 1 2\nunit test-g 1 3\n"))
    (pcase-let ((`(,status ,_) (+test-harness--run-sh files '("RAM_DISK=0" "JOBS=4"))))
      (should (= status 0))
      (let* ((started (mapcar (lambda (name)
                                (cons name (with-temp-buffer
                                             (insert-file-contents (expand-file-name name when))
                                             (string-to-number (buffer-string)))))
                              '("a" "b" "c" "d" "e" "f" "g")))
             (g (alist-get "g" started nil nil #'equal))
             (others (cl-remove "g" started :key #'car :test #'equal))
             (first (apply #'min (mapcar #'cdr others))))
        ;; g alone, before them.
        (should (>= first (+ g 1.5)))
        ;; The first wave (within 1.5 s of the first): the 3 longest, and the shortest.
        (should (equal (sort (mapcar #'car (seq-filter (lambda (s) (< (cdr s) (+ first 1.5))) others)) #'string<)
                       '("a" "b" "c" "e")))))))

(ert-deftest harness/run-sh-keeps-a-failed-file-s-log ()
  "tests/run.sh with TEST_LOGS: a failed file's log copied there too, as
KIND-NAME.txt, a passing one's not; nothing failed, no folder. CI keeps it
with the run (doom-4q6)."
  (let ((logs (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-logs-") t)))
        (files '(("test-passes.el" . "(ert-deftest run/passes () (should t))\n")
                 ("test-fails.el" . "(ert-deftest run/fails () (message \"What it saw\") (should (= 1 2)))\n"))))
    (delete-directory logs)
    (cl-flet ((run (&rest names)
                (car (apply #'+test-harness--run-sh files (list (concat "TEST_LOGS=" logs) "RAM_DISK=0") names))))
      (should (= (run "passes") 0))
      (should-not (file-exists-p logs))
      (should (= (run) 1))
      (should (equal (directory-files logs nil "\\`[^.]") '("unit-test-fails.txt")))
      (with-temp-buffer
        (insert-file-contents (expand-file-name "unit-test-fails.txt" logs))
        (should (string-search "What it saw" (buffer-string)))
        (should (string-search "Test run/fails condition:" (buffer-string)))))))

(ert-deftest harness/run-sh-tests-skipped-the-screen-locked ()
  "A file whose test waited on a hidden page, the screen locked (a stand-in
ioreg): skipped, the file passing, its line saying why (doom-5m5o)."
  (let ((ioreg (+test-harness--ioreg "Yes")))
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh
                  `(("test-locked.el"
                     . ,(format "(+test-load \"config/presence/lock\")
(ert-deftest run/a-page ()
  (let ((system-type 'darwin) (+my/presence-ioreg-program %S))
    (cl-letf (((symbol-function '+test--watch-pages-p) (lambda () t))
              ((symbol-function '+test--pump) (lambda (seconds) (sleep-for seconds)))
              ((symbol-function '+test--visibility-ask) (lambda () (setq +test--visibility \"hidden\"))))
      (should (+test-wait-for #'ignore 10)))))
(ert-deftest run/no-page () (should t))\n" ioreg)))
                  '("RAM_DISK=0"))))
      (should (= status 0))
      (should (string-match-p "test-locked +2 tests, 1 skipped (the screen locked)" output)))))

(ert-deftest harness/run-sh-runs-a-split-file-in-parts ()
  "A file with \";; run.sh: split 2\": its tests in two Emacsen, each test
once; the parts' results one line, their tests added up; a failure in one
part reported, its log in TEST_LOGS. The selector of a part: every PARTS-th
test by name."
  (let* ((logs (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-logs-") t)))
         (ran (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-ran-") t)))
         ;; Each test a file of its own there (two Emacsen writing one: a lock
         ;; conflict).
         (test (lambda (name ok)
                 (format "(ert-deftest run/%s () (write-region \"\" nil %S) (should %s))\n"
                         name (expand-file-name name ran) ok))))
    (pcase-let ((`(,status ,output)
                 (+test-harness--run-sh
                  `(("test-parts.el" . ,(concat ";; run.sh: split 2 (two at once).\n"
                                                (funcall test "a" "t") (funcall test "b" "t")
                                                (funcall test "c-fails" "(= 1 2)"))))
                  (list (concat "TEST_LOGS=" logs) "RAM_DISK=0"))))
      (should (= status 1))
      (should (string-match-p "test-parts +FAIL 3 tests, 1 failed · [0-9.]+ s, in 2 parts" output))
      (should (string-search "Test run/c-fails condition:" output))
      (should (string-match-p "full log: .*/unit-test-parts\\.1/log\\.txt" output))
      (should-not (string-search "unit-test-parts.2/log.txt" output))
      ;; Each test once, the first part's a and c-fails, the second's b.
      (should (equal (directory-files ran nil "\\`[^.]") '("a" "b" "c-fails")))
      (with-temp-buffer
        (insert-file-contents (expand-file-name "unit-test-parts.txt" logs))
        (should (string-search "Test run/c-fails condition:" (buffer-string))))))
  ;; This Emacs's tests (this file's): the first part every other one by
  ;; name, from the first; a part beyond them, none.
  (let* ((names (sort (mapcar #'ert-test-name (ert-select-tests t t)) #'string<))
         (one (cdr (+test-part-selector 1 2)))
         (two (cdr (+test-part-selector 2 2))))
    (should (> (length names) 2))
    (should (equal (cdr (+test-part-selector 1 1)) names))
    (should (equal one (cl-loop for name in names for i from 0 when (cl-evenp i) collect name)))
    (should (equal (sort (append one two) #'string<) names))
    (should (equal (+test-part-selector (1+ (length names)) (1+ (length names))) '(member)))))

(ert-deftest harness/run-sh-ram-disk-detached-however-it-ends ()
  "Killed with kill -9 (no trap runs), its RAM disk detached all the same
and its test still running stopped: a watcher of its own sees it gone. A
run so killed left its disk mounted, its memory taken (doom-694)."
  :tags '(mac)
  (skip-unless (and (eq system-type 'darwin) (executable-find "hdiutil")))
  (let* ((dir (+test-harness--run-sh-copy
               '(("test-long.el" . "(ert-deftest run/long ()
  (write-region \"\" nil (expand-file-name \"started\" (getenv \"TEST_TMP\")))
  (sleep-for 60))\n"))))
         (process (let ((process-environment (+test-harness--run-sh-env dir '("RAM_DISK=16"))))
                    (make-process :name "run-sh" :noquery t :buffer nil :connection-type 'pipe
                                  :command (list "bash" (expand-file-name "tests/run.sh" dir) "unit"))))
         (started nil))
    (unwind-protect
        (progn
          (setq started (+test-wait-for
                         (lambda () (car (file-expand-wildcards
                                          (expand-file-name "doom-tests.*/ram/unit-test-long/started" dir))))
                         30))
          (should started)
          (let* ((run (file-name-as-directory (expand-file-name "../../.." started)))
                 (emacs (string-to-number (with-temp-buffer
                                            (insert-file-contents (expand-file-name "unit-test-long/pid" run))
                                            (buffer-string)))))
            (should (+test-harness--mounted-p (expand-file-name "ram" run)))
            (should (process-attributes emacs))
            (signal-process process 'SIGKILL)
            (should (+test-wait-for (lambda () (not (+test-harness--mounted-p (expand-file-name "ram" run)))) 15))
            (should (+test-wait-for (lambda () (not (process-attributes emacs))) 5))))
      (when (process-live-p process) (delete-process process))
      (dolist (run (file-expand-wildcards (expand-file-name "doom-tests.*" dir)))
        (+test-harness--detach run)))))

(ert-deftest harness/run-sh-detaches-disks-left ()
  "As a run starts, the RAM disks other runs left are detached: one whose
run.pid isn't a run.sh running, and one without (made before it) untouched
for 6 hours. Kept: a run's going on (its run.pid a run.sh running), and one
without a run.pid changed lately (an older run.sh's, running)."
  :tags '(mac)
  (skip-unless (and (eq system-type 'darwin) (executable-find "hdiutil")))
  (let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "run-sh-left-") t)))
         (runs (mapcar (lambda (name)
                         (let ((run (file-name-as-directory (expand-file-name (concat "doom-tests." name) root))))
                           (make-directory run t)
                           (cons name run)))
                       '("dead" "old" "running" "recent")))
         (running (start-process "run.sh stand-in" nil "bash" "-c" "sleep 60; :" "run.sh")))
    (unwind-protect
        (progn
          (pcase-dolist (`(,_ . ,run) runs) (+test-harness--ram-disk run))
          (write-region "999999\n" nil (expand-file-name "run.pid" (alist-get "dead" runs nil nil #'equal)))
          (write-region (format "%d\n" (process-id running)) nil
                        (expand-file-name "run.pid" (alist-get "running" runs nil nil #'equal)))
          (set-file-times (alist-get "old" runs nil nil #'equal) (time-subtract nil (* 7 3600)))
          (pcase-let ((`(,status ,_) (+test-harness--run-sh '(("test-a.el" . "(ert-deftest run/a () (should t))\n"))
                                                            '("RAM_DISK=0"))))
            (should (= status 0)))
          (should-not (+test-harness--mounted-p (expand-file-name "ram" (alist-get "dead" runs nil nil #'equal))))
          (should-not (+test-harness--mounted-p (expand-file-name "ram" (alist-get "old" runs nil nil #'equal))))
          (should (+test-harness--mounted-p (expand-file-name "ram" (alist-get "running" runs nil nil #'equal))))
          (should (+test-harness--mounted-p (expand-file-name "ram" (alist-get "recent" runs nil nil #'equal)))))
      (delete-process running)
      (pcase-dolist (`(,_ . ,run) runs) (+test-harness--detach run)))))

(ert-deftest harness/run-sh-on-a-ram-disk ()
  "On macOS, the files' folders (TEST_TMP) on a RAM disk of the run's own,
hidden from the Finder; a failed file's folder copied beside its log; the
disk gone once the run ends. RAM_DISK=0: on the disk, beside the log."
  :tags '(mac)
  (skip-unless (and (eq system-type 'darwin) (executable-find "hdiutil")))
  (let ((files '(("test-disk.el" . "(ert-deftest run/disk ()
  (write-region (getenv \"TEST_TMP\") nil (expand-file-name \"where\" (getenv \"TEST_TMP\")))
  (message \"MOUNTS<<%s>>\" (with-temp-buffer (call-process \"mount\" nil t) (buffer-string)))
  (should nil))\n"))))
    (pcase-let* ((`(,status ,output) (+test-harness--run-sh files '("RAM_DISK=64")))
                 (folder (+test-harness--log-folder output "disk"))
                 (run (file-name-directory (directory-file-name folder)))
                 (ram (concat run "ram")))
      (should (= status 1))
      (should (equal (with-temp-buffer (insert-file-contents (concat folder "where")) (buffer-string))
                     (concat ram "/unit-test-disk")))
      (with-temp-buffer
        (insert-file-contents (concat folder "log.txt"))
        (should (string-match-p (concat " on " (regexp-quote ram) " (hfs, .*nobrowse") (buffer-string))))
      (should-not (string-search ram (with-temp-buffer (call-process "mount" nil t) (buffer-string)))))
    (pcase-let* ((`(,status ,output) (+test-harness--run-sh files '("RAM_DISK=0")))
                 (folder (+test-harness--log-folder output "disk")))
      (should (= status 1))
      (should (equal (with-temp-buffer (insert-file-contents (concat folder "where")) (buffer-string))
                     (directory-file-name folder))))))

;; ====== ON A MAC, IN DOCKER ======

(defun +test-harness--docker (files)
  "A copy of tests/run.sh on FILES (`+test-harness--run-sh-copy'), with what
runs its unit tests in Docker, and a bin/ of stand-ins: a uname saying what
bin/system does (Darwin), this Emacs, and a docker, its calls noted in
bin/calls. That one runs the container's command here, IN_CONTAINER=1 in
its environment (`+test-harness--docker-run'). bin/stopped: it isn't
running; bin/dies: its container ends at once; bin/hangs: never. The folder."
  (let* ((dir (+test-harness--run-sh-copy files))
         (bin (expand-file-name "bin/" dir))
         (script (lambda (name &rest lines)
                   (let ((file (expand-file-name name bin)))
                     (with-temp-file file
                       (insert "#!/bin/bash\nbin=" (shell-quote-argument (directory-file-name bin)) "\n"
                               (string-join lines "\n") "\n"))
                     (set-file-modes file #o755)))))
    (make-directory bin)
    (make-directory (expand-file-name "tests/linux/" dir))
    (dolist (file (append '("tests/linux/run.sh" "tests/linux/image.sh" "tests/linux/Dockerfile"
                            "tests/linux/Dockerfile.dockerignore")
                          (with-temp-buffer
                            (insert-file-contents (expand-file-name "linux/Dockerfile.dockerignore" +test-dir))
                            (let (copied)
                              (while (re-search-forward "^!\\(.*\\)" nil t) (push (match-string 1) copied))
                              copied))))
      (copy-file (expand-file-name file +test-root) (expand-file-name file dir) t))
    (write-region "Darwin\n" nil (expand-file-name "system" bin))
    (funcall script "uname" "cat \"$bin/system\"")
    (funcall script "emacs" (concat "exec " (shell-quote-argument (expand-file-name invocation-name invocation-directory))
                                    " \"$@\""))
    (funcall script "docker"
             "echo \"$*\" >>\"$bin/calls\""
             "case \"$1 $2\" in"
             "  version*) [ ! -e \"$bin/stopped\" ]; exit ;;"
             "  'image inspect') grep -qxF \"$3\" \"$bin/images\" 2>/dev/null; exit ;;"
             "  build*) while [ \"$1\" != -t ]; do shift; done; echo \"$2\" >>\"$bin/images\"; exit ;;"
             "  run*) shift ;;"
             "  *) exit ;;"
             "esac"
             "[ -e \"$bin/dies\" ] && exit 137"
             "[ -e \"$bin/hangs\" ] && exec sleep 60"
             "while :; do"
             "  case \"$1\" in"
             "    -e) export \"${2?}\"; shift 2 ;;"
             "    -v|--tmpfs|--cap-drop|--name) shift 2 ;;"
             "    -*) shift ;;"
             "    *) break ;;"
             "  esac"
             "done"
             "shift; cd \"$bin/..\"; IN_CONTAINER=1 exec \"$@\"")
    dir))

(defun +test-harness--docker-env (dir env)
  "The environment of the run.sh in DIR (`+test-harness--docker'), ENV first:
no EMACS nor JOBS of its own, no other docker found."
  (append env
          (list (concat "PATH=" (expand-file-name "bin" dir) ":/usr/bin:/bin:/usr/sbin:/sbin")
                "EMACS" "JOBS" "TESTS_ON" "TEST_LOGS" "TESTS_RUN" "E2E_TESTS" (concat "TMPDIR=" dir) "RAM_DISK=0")
          process-environment))

(defun +test-harness--docker-run (dir env &rest args)
  "The run.sh in DIR (`+test-harness--docker') run with ARGS, ENV added to
its environment: (STATUS OUTPUT CALLS), docker's calls since the last run."
  (let ((calls (expand-file-name "bin/calls" dir))
        (process-environment (+test-harness--docker-env dir env)))
    (when (file-exists-p calls) (delete-file calls))
    (with-temp-buffer
      (let ((status (apply #'call-process "bash" nil t nil (expand-file-name "tests/run.sh" dir) args)))
        (list status (buffer-string) (+test-harness--docker-calls dir))))))

(defun +test-harness--docker-calls (dir)
  "The calls of DIR's stand-in docker."
  (let ((calls (expand-file-name "bin/calls" dir)))
    (if (file-exists-p calls)
        (with-temp-buffer (insert-file-contents calls) (split-string (buffer-string) "\n" t))
      nil)))

(defun +test-harness--docker-called (word calls)
  "Those of CALLS whose first word is WORD."
  (seq-filter (lambda (call) (string-prefix-p (concat word " ") call)) calls))

(defun +test-harness--docker-files (ran)
  "Unit test files whose tests say in the folder RAN where they ran."
  (cl-flet ((test (name &optional tags)
              (format "(ert-deftest run/%s () %s (write-region (or (getenv \"IN_CONTAINER\") \"mac\") nil %S))\n"
                      name (if tags (format ":tags '%S" tags) "") (expand-file-name name ran))))
    `(("test-both.el" . ,(concat ";; run.sh: mac (one of them)\n" (test "anywhere") (test "mac-only" '(mac))))
      ("test-plain.el" . ,(concat (test "plain")
                                  ;; Its pid, where the Mac's run.sh kills none.
                                  (format "(ert-deftest run/pid () (write-region (string-join (directory-files (car (file-expand-wildcards %S)) nil \"pid\") \" \") nil %S))\n"
                                          (expand-file-name "../run-sh-*/doom-tests.*/unit-test-plain" ran) (expand-file-name "pid" ran))))
      ("test-fails.el" . "(ert-deftest run/fails () (message \"What it saw\") (should (= 1 2)))\n"))))

(ert-deftest harness/run-sh-in-docker-on-a-mac ()
  "On a Mac with Docker, the unit tests run in a container, those tagged mac
on the Mac, in the same command. The image is built once, not again until
what it's made from changes. A failure there is the run's, its log at the
path shown and in TEST_LOGS, and isn't run again; the times come back."
  (let* ((ran (file-name-as-directory (make-temp-file (+test-tmp-file "docker-ran-") t)))
         (logs (expand-file-name "logs" ran))
         (dir (+test-harness--docker (+test-harness--docker-files ran)))
         (where (lambda (name) (with-temp-buffer (insert-file-contents (expand-file-name name ran)) (buffer-string)))))
    (pcase-let ((`(,status ,output ,calls)
                 (+test-harness--docker-run dir '("JOBS=3") "unit" "both" "plain")))
      (should (equal (list status output) (list 0 output)))
      (should (= (length (+test-harness--docker-called "build" calls)) 1))
      (let ((run (car (+test-harness--docker-called "run" calls))))
        (should (string-search " -e JOBS=3 " run))
        (should (string-match-p " doom-config-tests:[0-9a-f]\\{12\\} tests/run\\.sh unit test-both test-plain\\'" run)))
      (should (string-match-p "unit +test-both +1 tests ·" output))
      (should (string-match-p "mac +test-both +1 tests ·" output))
      (should (string-search "All 3 test files passed" output))
      (should (equal (mapcar where '("anywhere" "plain" "mac-only")) '("1" "1" "mac")))
      ;; A container's pid is another process's on the Mac: `stop' there
      ;; kills those in the files named pid.
      (should (equal (funcall where "pid") "container-pid")))
    (should (string-match-p "^unit test-plain 1 [0-9]+$"
                            (with-temp-buffer (insert-file-contents (expand-file-name "tests/.durations" dir))
                                              (buffer-string))))
    ;; `all' too; failing there, not run again here.
    (pcase-let ((`(,status ,output ,calls)
                 (+test-harness--docker-run dir (list (concat "TEST_LOGS=" logs) "AGENT_WORKSPACE_AGENT") "all")))
      (should (= status 1))
      (should-not (+test-harness--docker-called "build" calls))
      (should-not (string-search "JOBS=" (car (+test-harness--docker-called "run" calls))))
      (should (string-search "1 failed: unit/test-fails; 3 passed" output))
      (should (= (length (split-string output "test-fails +FAIL")) 2))
      (should (string-match "full log: \\(.*\\)" output))
      (should (file-exists-p (match-string 1 output)))
      (should (equal (directory-files logs nil "\\`[^.]") '("unit-test-fails.txt"))))
    ;; What the image is made from changed: built again.
    (write-region "\n" nil (expand-file-name "scripts/tools.sh" dir) t)
    (should (+test-harness--docker-called "build" (nth 2 (+test-harness--docker-run dir nil "unit" "plain"))))
    ;; A container that ends before its tests: a failure.
    (write-region "" nil (expand-file-name "bin/dies" dir))
    (pcase-let ((`(,status ,output ,_) (+test-harness--docker-run dir nil "unit" "plain")))
      (should (= status 1))
      (should (string-search "The container ended before its tests did (exit 137)" output)))))

(ert-deftest harness/linux-run-sh-end-to-end-tests-disabled ()
  "`tests/linux/run.sh all' runs the unit tests in its container, saying the
end-to-end ones are disabled; `e2e' runs nothing, builds no image, says how
to run them by hand, and exits 2. With E2E_TESTS=1, the container's run.sh
gets it, and runs the kind asked for."
  (let* ((dir (+test-harness--docker '(("test-a.el" . "(ert-deftest run/a () (should t))\n"))))
         (run (lambda (env &rest args)
                (let ((process-environment (+test-harness--docker-env dir env))
                      (calls (expand-file-name "bin/calls" dir)))
                  (when (file-exists-p calls) (delete-file calls))
                  (with-temp-buffer
                    (let ((status (apply #'call-process "bash" nil t nil
                                         (expand-file-name "tests/linux/run.sh" dir) args)))
                      (list status (buffer-string) (+test-harness--docker-calls dir))))))))
    (pcase-let ((`(,status ,output ,calls) (funcall run nil "e2e" "tabs")))
      (should (= status 2))
      (should (equal output "✖ linux/run.sh: the end-to-end tests are disabled, none run. By hand: E2E_TESTS=1 tests/linux/run.sh e2e tabs\n"))
      (should-not calls))
    (write-region "" nil (expand-file-name "bin/dies" dir))
    (pcase-let ((`(,_ ,output ,calls) (funcall run nil "all")))
      (should (string-search "The end-to-end tests are disabled: the unit tests only" output))
      (should (string-suffix-p " tests/run.sh unit" (car (+test-harness--docker-called "run" calls)))))
    (pcase-let ((`(,_ ,output ,calls) (funcall run '("E2E_TESTS=1") "e2e" "tabs")))
      (should-not (string-search "disabled" output))
      (let ((call (car (+test-harness--docker-called "run" calls))))
        (should (string-search " -e E2E_TESTS=1 " call))
        (should (string-suffix-p " tests/run.sh e2e tabs" call))))))

(ert-deftest harness/run-sh-without-docker-on-the-mac ()
  "The unit tests run on the Mac, all of them, when Docker isn't running or
isn't installed, saying so in a line; with TESTS_ON=local, and with an EMACS
of its own. On Linux, here, Docker not looked for."
  (let* ((ran (file-name-as-directory (make-temp-file (+test-tmp-file "docker-ran-") t)))
         (dir (+test-harness--docker (+test-harness--docker-files ran)))
         (bin (expand-file-name "bin/" dir)))
    (cl-flet ((check (said env)
                (dolist (name '("anywhere" "mac-only")) (delete-file (expand-file-name name ran)))
                (pcase-let ((`(,status ,output ,calls) (+test-harness--docker-run dir env "unit" "both")))
                  (should (equal (list status output) (list 0 output)))
                  (should-not (+test-harness--docker-called "run" calls))
                  (should (string-match-p "unit +test-both +2 tests ·" output))
                  (dolist (name '("anywhere" "mac-only"))
                    (should (equal (with-temp-buffer (insert-file-contents (expand-file-name name ran)) (buffer-string))
                                   "mac")))
                  (if said (should (string-search said output))
                    (should-not (string-search "on the Mac" output))
                    (should-not calls)))))
      (check nil '("TESTS_ON=local"))
      (check "The unit tests run on the Mac, with EMACS="
             (list (concat "EMACS=" (expand-file-name "emacs" bin))))
      (write-region "" nil (expand-file-name "stopped" bin))
      (check "Docker isn't running: the unit tests run on the Mac" nil)
      (write-region "Linux\n" nil (expand-file-name "system" bin))
      (check nil nil)
      (write-region "Darwin\n" nil (expand-file-name "system" bin))
      (delete-file (expand-file-name "docker" bin))
      (check "Docker isn't installed: the unit tests run on the Mac" nil))
    (should (= (car (+test-harness--docker-run dir '("TESTS_ON=mars") "unit")) 2))))

(ert-deftest harness/run-sh-docker-asked-for ()
  "--docker, or TESTS_ON=docker: the unit tests in a container, on Linux too,
where those tagged mac run in it with the others; on a Mac, these on the Mac.
The tests don't see the setting. Docker not running or not installed, an
EMACS of one's own, TESTS_ON=local beside it: refused, said, no test run."
  (let* ((ran (file-name-as-directory (make-temp-file (+test-tmp-file "docker-ran-") t)))
         (dir (+test-harness--docker
               (cons `("test-setting.el" . ,(format "(ert-deftest run/setting () (write-region (or (getenv \"TESTS_ON\") \"none\") nil %S))\n"
                                                    (expand-file-name "setting" ran)))
                     (+test-harness--docker-files ran))))
         (bin (expand-file-name "bin/" dir))
         (where (lambda (name)
                  (let ((file (expand-file-name name ran)))
                    (when (file-exists-p file)
                      (prog1 (with-temp-buffer (insert-file-contents file) (buffer-string))
                        (delete-file file)))))))
    (cl-flet ((system (name) (write-region (concat name "\n") nil (expand-file-name "system" bin)))
              (refused (status why env &rest args)
                (ert-info (why)
                  (pcase-let ((`(,got ,output ,calls) (apply #'+test-harness--docker-run dir env args)))
                    (should (equal (list got output) (list status output)))
                    (should (string-search why output))
                    (should-not (+test-harness--docker-called "run" calls))
                    (should-not (funcall where "anywhere"))
                    (should-not (funcall where "mac-only"))))))
      (pcase-dolist (`(,system ,env . ,args)
                     '(("Linux" nil "--docker" "unit" "both" "setting") ("Linux" nil "unit" "both" "--docker" "setting")
                       ("Linux" ("TESTS_ON=docker") "both" "setting") ("Darwin" ("EMACS=emacs") "--docker" "both" "setting")))
        (ert-info ((format "%s %s %s" system env args))
          (system system)
          (pcase-let ((`(,status ,output ,calls) (apply #'+test-harness--docker-run dir env args)))
            (should (equal (list status output) (list 0 output)))
            (should (string-suffix-p " tests/run.sh unit test-both test-setting"
                                     (car (+test-harness--docker-called "run" calls))))
            (should (equal (funcall where "anywhere") "1"))
            (should (equal (funcall where "mac-only") (if (equal system "Darwin") "mac" "1")))
            (should (equal (funcall where "setting") "none")))))
      (refused 2 "run.sh: --docker with TESTS_ON=local: one or the other" '("TESTS_ON=local") "--docker" "both")
      (refused 2 "one or the other, the container has its own Emacs" '("EMACS=/opt/emacs") "--docker" "both")
      (write-region "" nil (expand-file-name "stopped" bin))
      (dolist (name '("Darwin" "Linux"))
        (system name)
        (refused 1 "run.sh: Docker isn't running, and the unit tests were asked for in Docker" '("TESTS_ON=docker") "both"))
      (delete-file (expand-file-name "docker" bin))
      (unless (seq-some (lambda (folder) (file-exists-p (expand-file-name "docker" folder)))
                        '("/usr/bin" "/bin" "/usr/sbin" "/sbin"))
        (refused 1 "run.sh: Docker isn't installed, and" nil "--docker" "both")))))

(ert-deftest harness/run-sh-stopped-its-container-removed ()
  "A run stopped (SIGTERM) or killed (SIGKILL: no trap runs) leaves no
container: removed by its name."
  (dolist (signal '(SIGTERM SIGKILL))
    (let* ((dir (+test-harness--docker '(("test-a.el" . "(ert-deftest run/a () (should t))\n"))))
           (called (lambda (word) (car (+test-harness--docker-called word (+test-harness--docker-calls dir)))))
           (process (progn
                      (write-region "" nil (expand-file-name "bin/hangs" dir))
                      (let ((process-environment (+test-harness--docker-env dir nil)))
                        (make-process :name "run-sh" :noquery t :buffer nil :connection-type 'pipe
                                      :command (list "bash" (expand-file-name "tests/run.sh" dir) "unit"))))))
      (unwind-protect
          (progn
            (should (+test-wait-for (lambda () (funcall called "run")) 30))
            (signal-process process signal)
            (should (+test-wait-for (lambda () (funcall called "rm")) 15))
            (let ((run (funcall called "run"))
                  (rm (funcall called "rm")))
              (should (string-match " --name \\(doom-tests-[^ ]+\\) " run))
              (should (equal rm (concat "rm -f " (match-string 1 run))))))
        (when (process-live-p process) (delete-process process))))))

(ert-deftest harness/run-sh-in-docker-your-emacs-s-socket-changed ()
  "Its unit tests run in a container, run.sh still checks your Emacs's
server sockets on the Mac: one deleted or made again while the container
runs fails the run. The container's run.sh, its folder for the run the
Mac's, emptied the Mac's list."
  ;; In /tmp: a socket's path is short.
  (let* ((tmp (file-name-as-directory (make-temp-file "/tmp/doom-h." t)))
         (yours (expand-file-name (format "emacs%d/" (user-uid)) tmp))
         (server (expand-file-name "server" yours))
         (other (expand-file-name "other" yours))
         (serve (lambda (socket)
                  (make-network-process :name "your-server" :family 'local :server t :noquery t
                                        :service socket)))
         servers)
    (unwind-protect
        (cl-flet ((run (body)
                    (+test-harness--docker-run
                     (+test-harness--docker `(("test-sockets.el" . ,(format "(ert-deftest run/sockets () %s)\n" body))))
                     (list (concat "TMPDIR=" tmp)) "unit")))
          (make-directory yours)
          (set-file-modes yours #o700)
          (setq servers (list (funcall serve server) (funcall serve other)))
          (pcase-let ((`(,status ,output ,calls) (run "(should t)")))
            (should (equal (list status output) (list 0 output)))
            (should (+test-harness--docker-called "run" calls)))
          (pcase-let ((`(,status ,output ,calls)
                       (run (format "(delete-file %S) (delete-file %S) (make-network-process :name \"o\" :family 'local :server t :service %S)"
                                    server other other))))
            (should (+test-harness--docker-called "run" calls))
            (should (string-search "All 1 test files passed" output))
            (should (= status 1))
            (should (string-search (concat server " deleted, its Emacs still serving it") output))
            (should (string-search (concat other " made again") output))))
      (mapc #'delete-process servers)
      (delete-directory tmp t))))

;; ====== A TEST EMACS CRASHED ======

(load (expand-file-name "crash-report.el" +test-dir) nil t)

(defconst +test-harness--display-link
  '(("com.apple.main-thread" t "libsystem_kernel.dylib __pthread_kill" "Emacs emacs_abort"
     "Emacs ns_term_shutdown" "Emacs deliver_fatal_signal" "libsystem_platform.dylib _sigtramp"
     "libsystem_kernel.dylib mach_msg2_trap" "Emacs -[EmacsApp run]")
    (nil nil "libsystem_kernel.dylib __workq_kernreturn")
    ("CVDisplayLink" nil "libsystem_kernel.dylib __sigsuspend" "Emacs deliver_fatal_thread_signal"
     "Emacs handle_sigsegv" "libsystem_platform.dylib _sigtramp" "CoreVideo CVHWTime::reset()"
     "CoreVideo CVXTime::reset()" "CoreVideo CVDisplayLink::runIOThread()"
     "libsystem_pthread.dylib _pthread_start"))
  "The threads of a crash in WebKit's display link (doom-yg4p), as
`+test-harness--ips' takes them: a SIGSEGV in CoreVideo's IO thread,
handled there, the main thread aborting.")

(defconst +test-harness--main-thread
  '(("com.apple.main-thread" t "libsystem_kernel.dylib __pthread_kill" "Emacs emacs_abort"
     "Emacs deliver_fatal_thread_signal" "Emacs handle_sigsegv" "libsystem_platform.dylib _sigtramp"
     "Emacs ns_judge_scroll_bars" "Emacs redisplay_internal"))
  "The threads of a crash on the main thread: a SIGSEGV in redisplay.")

(defun +test-harness--ips (pid threads)
  "A crash report as macOS writes it (.ips: a line of JSON, then the
report's, its pid on a line of its own), of the Emacs PID (a string), its
exception a SIGABRT. THREADS: (NAME TRIGGERED FRAME...) each, a FRAME
\"IMAGE SYMBOL\" (or \"IMAGE\": no symbol), innermost first."
  (let* ((images nil)
         (threads
          (mapcar
           (pcase-lambda (`(,name ,triggered . ,frames))
             `(,@(and triggered '((triggered . t)))
               ,@(and name `((name . ,name)))
               (frames
                . ,(vconcat
                    (seq-map-indexed
                     (lambda (frame i)
                       (pcase-let ((`(,image ,symbol) (split-string frame " ")))
                         (unless (member image images)
                           (setq images (append images (list image))))
                         `((imageOffset . ,(* 16 (1+ i))) (imageIndex . ,(seq-position images image))
                           ,@(and symbol `((symbol . ,symbol) (symbolLocation . ,(* 4 i)))))))
                     frames)))))
           threads))
         (rest `((exception (type . "EXC_CRASH") (signal . "SIGABRT"))
                 (threads . ,(vconcat threads))
                 (usedImages . ,(vconcat (mapcar (lambda (image) `((name . ,image))) images))))))
    (concat "{\"app_name\":\"Emacs\",\"name\":\"Emacs\",\"bug_type\":\"309\"}\n"
            "{\n  \"pid\" : " pid ",\n  " (substring (json-serialize rest) 1) "\n")))

(defun +test-harness--crash-report (threads)
  "`+test-crash-report' of a crash report of THREADS (`+test-harness--ips')."
  (let ((file (make-temp-file (+test-tmp-file "crash-") nil ".ips" (+test-harness--ips "7358" threads))))
    (+test-crash-report file)))

(ert-deftest harness/a-crash-report-names-the-thread-that-crashed ()
  "A crash report (macOS's .ips) read as run.sh shows it: the thread where
Emacs's handler ran (deliver_fatal_thread_signal), not the main one it
passed the signal on to (the report's triggered thread, idle: doom-yg4p's
description looked there), and its frames below the handler; on the main
thread, the same."
  (should (equal (+test-harness--crash-report +test-harness--display-link)
                 (concat "crashed: SIGSEGV on thread 2 (CVDisplayLink)\n"
                         "  CoreVideo  CVHWTime::reset() + 16\n"
                         "  CoreVideo  CVXTime::reset() + 20\n"
                         "  CoreVideo  CVDisplayLink::runIOThread() + 24\n"
                         "  libsystem_pthread.dylib  _pthread_start + 28")))
  (should (equal (+test-harness--crash-report +test-harness--main-thread)
                 (concat "crashed: SIGSEGV on thread 0 (com.apple.main-thread)\n"
                         "  Emacs  ns_judge_scroll_bars + 20\n"
                         "  Emacs  redisplay_internal + 24"))))

(ert-deftest harness/a-crash-report-without-emacs-s-handler ()
  "A crash Emacs's handler didn't see: the triggered thread (here the
second), the report's exception, the top frames (8 at most), a frame without
a symbol by its offset in its image. One not whole yet (ReportCrash still
writing it): an error, and run.sh's reading of it exits 1."
  (let ((threads `((nil nil "libsystem_kernel.dylib __workq_kernreturn")
                   ("com.apple.main-thread" t "libsystem_platform.dylib _os_unfair_lock_recursive_abort" "Emacs"
                    ,@(mapcar (lambda (i) (format "Emacs frame_%d" i)) (number-sequence 1 10))))))
    (should (equal (+test-harness--crash-report threads)
                   (concat "crashed: EXC_CRASH (SIGABRT) on thread 1 (com.apple.main-thread)\n"
                           "  libsystem_platform.dylib  _os_unfair_lock_recursive_abort + 0\n"
                           "  Emacs  0x20\n"
                           (mapconcat (lambda (i) (format "  Emacs  frame_%d + %d" i (* 4 (+ i 1))))
                                      (number-sequence 1 6) "\n")))))
  (let* ((whole (+test-harness--ips "7358" +test-harness--display-link))
         (file (make-temp-file (+test-tmp-file "crash-") nil ".ips" (substring whole 0 (/ (length whole) 2)))))
    (should-error (+test-crash-report file))
    (should (= (call-process (expand-file-name invocation-name invocation-directory) nil nil nil
                             "--batch" "-Q" (concat "--init-directory=" (file-name-directory file))
                             "-l" (expand-file-name "crash-report.el" +test-dir)
                             "-f" "+test-crash-report-batch" file)
               1))))

(ert-deftest harness/run-sh-a-crashed-e2e-file ()
  "An end-to-end file whose Emacs crashed (ended by a signal): what crashed
under its result, from macOS's crash report of its pid (CRASH_REPORTS),
waited for as ReportCrash writes it seconds later (over one here: run.sh
takes those written since its Emacs started, by their times, whole seconds
on the RAM disk's HFS+). Crashed in WebKit's display link (CoreVideo's
race, doom-yg4p): run once more, saying so, its second result the file's;
a second such crash fails it. Any other crash fails it at once, not run
again. No crash reports' folder (Linux): it fails as before, not waiting
for one. Their Emacs a stand-in, killed (SIGKILL: no real crash report of
it)."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "fake-emacs-") t)))
         (emacs (expand-file-name "emacs" dir))
         (reports (expand-file-name "reports/" dir))
         (+test-harness--kind "e2e")
         (+test-harness--durations nil)
         (files '(("e2e/test-display-link.el" . "") ("e2e/test-twice.el" . "") ("e2e/test-main-thread.el" . ""))))
    (make-directory reports)
    (write-region (+test-harness--ips "PID" +test-harness--display-link) nil (expand-file-name "display-link.ips" dir))
    (write-region (+test-harness--ips "PID" +test-harness--main-thread) nil (expand-file-name "main-thread.ips" dir))
    (with-temp-file emacs
      (insert "#!/bin/bash\n"
              "dir=" (shell-quote-argument dir) "\n"
              "crash() {  # crash KIND SECONDS: killed, its report written SECONDS later\n"
              "  (sleep $2; sed \"s/PID/$$/\" \"$dir/$1.ips\" >\"$CRASH_REPORTS/Emacs-$$.ips\") &\n"
              "  kill -KILL $$\n"
              "}\n"
              "case \"$*\" in\n"
              "  *test-display-link.el*) echo run >>\"$dir/display-link.runs\"\n"
              "    [ -e \"$dir/display-link.crashed\" ] || { touch \"$dir/display-link.crashed\"; echo 'Running 3 tests'; crash display-link 3; } ;;\n"
              "  *test-twice.el*) echo run >>\"$dir/twice.runs\"; echo 'Running 2 tests'; crash display-link 1.2 ;;\n"
              "  *test-main-thread.el*) echo run >>\"$dir/main-thread.runs\"; crash main-thread 1.2 ;;\n"
              "esac\n"
              "echo 'Ran 1 tests, 1 results as expected, 0 unexpected (2026-12-19 18:00:00+0200, 1.0 sec)'\n"))
    (set-file-modes emacs #o755)
    (cl-flet ((runs (name) (with-temp-buffer
                             (insert-file-contents (expand-file-name (concat name ".runs") dir))
                             (count-lines (point-min) (point-max)))))
      (pcase-let ((`(,status ,output)
                   (+test-harness--run-sh files (list (concat "EMACS_GUI=" emacs) (concat "CRASH_REPORTS=" reports)
                                                      "JOBS=3"))))
        (should (= status 1))
        ;; No notice of bash's of a job a signal ended (run.sh: line 238:
        ;; 24653 Killed: 9, its command line): printed as the loop's sleep
        ;; returned, anywhere among the results, it split one under load.
        (should-not (string-match-p "run\\.sh: line [0-9]+: " output))
        (let ((report (concat (regexp-quote reports) "Emacs-[0-9]+\\.ips")))
          ;; Crashed in the display link, then passed.
          (should (string-match-p (concat "e2e +test-display-link +1 tests · 1\\.0 s\n"
                                          " +run again: WebKit's display link crashed Emacs (CoreVideo), see "
                                          report "\n")
                                  output))
          (should (= (runs "display-link") 2))
          (should (string-match "full log: \\(.*/e2e-test-twice\\)/log\\.txt" output))
          (with-temp-buffer
            (insert-file-contents (expand-file-name "log.1.txt" (match-string 1 output)))
            (should (equal (buffer-string) "Running 2 tests\n")))
          ;; Crashed there twice: failed, run once more only.
          (should (string-match-p (concat "e2e +test-twice +FAIL (exit 137)\n"
                                          " +run again: WebKit's display link crashed Emacs (CoreVideo), see "
                                          report "\n"
                                          " +Running 2 tests\n"
                                          " +crashed: SIGSEGV on thread 2 (CVDisplayLink)\n"
                                          " +CoreVideo  CVHWTime::reset() \\+ 16\n"
                                          "\\(?: +.*\n\\)\\{3\\}"
                                          " +crash report: " report "\n"
                                          " +full log: ")
                                  output))
          (should (= (runs "twice") 2))
          ;; Crashed elsewhere: failed, not run again.
          (should (string-match-p (concat "e2e +test-main-thread +FAIL (exit 137)\n"
                                          " +crashed: SIGSEGV on thread 0 (com.apple.main-thread)\n"
                                          " +Emacs  ns_judge_scroll_bars \\+ 20\n"
                                          " +Emacs  redisplay_internal \\+ 24\n"
                                          " +crash report: " report "\n"
                                          " +full log: ")
                                  output))
          (should (= (runs "main-thread") 1))))
      ;; No crash reports' folder: failed at once, as before.
      (delete-file (expand-file-name "display-link.crashed" dir))
      (let ((start (float-time)))
        (pcase-let ((`(,status ,output)
                     (+test-harness--run-sh files (list (concat "EMACS_GUI=" emacs)
                                                        (concat "CRASH_REPORTS=" dir "none/"))
                                            "display-link")))
          (should (= status 1))
          (should (string-match-p "e2e +test-display-link +FAIL (exit 137)\n +Running 3 tests\n +full log: " output))
          (should-not (string-match-p "crashed:\\|crash report:\\|run again:" output))
          (should (= (runs "display-link") 3))
          (should (< (- (float-time) start) 10)))))))

;; NO REOPEN-WINDOWS ALERT (tests/helper.el's)
(ert-deftest harness/run-sh-e2e-emacs-asks-nothing-after-a-crash ()
  "An end-to-end file's Emacs starts with -ApplePersistenceIgnoreState YES,
right after -l helper.el: macOS's alert asking whether to reopen its
windows, after an Emacs.app crashed, isn't shown (a test Emacs waited on
it, every later file timing out at its cap, doom-0ke2). Its Emacs a
stand-in, writing its arguments. An Emacs given them as run.sh gives them
takes them: helper.el skips the flag and its value, no \"Unknown option\",
the arguments after them run."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "fake-emacs-") t)))
         (emacs (expand-file-name "emacs" dir))
         (args (expand-file-name "args" dir))
         (+test-harness--kind "e2e")
         (+test-harness--durations nil))
    (with-temp-file emacs
      (insert "#!/bin/bash\n"
              "printf '%s\\n' \"$@\" >" (shell-quote-argument args) "\n"
              "echo 'Ran 1 tests, 1 results as expected, 0 unexpected (2026-12-20 01:00:00+0200, 1.0 sec)'\n"))
    (set-file-modes emacs #o755)
    (pcase-let ((`(,status ,_) (+test-harness--run-sh '(("e2e/test-a.el" . "")) (list (concat "EMACS_GUI=" emacs)))))
      (should (= status 0))
      (let* ((given (split-string (with-temp-buffer (insert-file-contents args) (buffer-string)) "\n" t))
             (at (seq-position given "-ApplePersistenceIgnoreState")))
        (should at)
        (should (equal (nth (1+ at) given) "YES"))
        (should (equal (nth (- at 2) given) "-l"))
        (should (string-suffix-p "/tests/helper.el" (nth (1- at) given)))))
    (with-temp-buffer
      (let ((process-environment (cons (concat "TEST_TMP=" dir) process-environment)))
        (should (= (call-process (expand-file-name invocation-name invocation-directory) nil t nil
                                 "--batch" "-Q" (concat "--init-directory=" dir "home")
                                 "-l" (expand-file-name "helper.el" +test-dir)
                                 "-ApplePersistenceIgnoreState" "YES" "--eval" "(kill-emacs 7)")
                   7))
        (should-not (string-search "Unknown option" (buffer-string)))))))

;; ====== YOUR EMACS'S SERVER ======

(ert-deftest harness/a-test-emacs-s-sockets-in-a-folder-of-its-own ()
  "This Emacs, as tests/run.sh runs each test Emacs: its servers' sockets in
a folder of its own (XDG_RUNTIME_DIR's), in none of yours
(TEST_USER_SOCKET_DIRS, from run.sh), with no EMACS_SOCKET_NAME of yours;
a child Emacs (a test's daemon, a script's) the same. A test Emacs that ran
a server deleted your Emacs's socket as it exited (doom-30bw)."
  (require 'server)
  (let ((own (getenv "XDG_RUNTIME_DIR"))
        (yours (split-string (or (getenv "TEST_USER_SOCKET_DIRS") "") ":" t)))
    (should own)
    (should yours)
    (should-not (getenv "EMACS_SOCKET_NAME"))
    (should (equal server-socket-dir (expand-file-name "emacs" own)))
    (dolist (dir yours)
      (should-not (file-in-directory-p server-socket-dir dir))
      (should-not (file-in-directory-p dir server-socket-dir)))
    (should (equal (with-temp-buffer
                     (call-process (expand-file-name invocation-name invocation-directory) nil t nil
                                   "--batch" "-Q" "--eval" "(progn (require 'server) (princ server-socket-dir))")
                     (buffer-string))
                   server-socket-dir))))

(ert-deftest harness/a-test-s-server-leaves-nothing ()
  "`+test-with-server': this Emacs serving at SOCKET, in a folder of its
own, not the global one; after, the server stopped, its folder gone, and
`server-force-stop' off `kill-emacs-hook': at exit, it would probe the
global server's socket (\"server\", in your folder outside run.sh) and
delete it if refused (doom-30bw)."
  (require 'server)
  (let ((global server-socket-dir)
        dir)
    (+test-with-server socket
      (setq dir (file-name-directory socket))
      (should-not (equal (directory-file-name dir) (directory-file-name global)))
      (should (file-exists-p socket))
      (should (process-live-p server-process))
      (should (eq (server-running-p) t)))
    (should-not server-process)
    (should-not (file-exists-p dir))
    (should (equal server-name "server"))
    (should-not (memq #'server-force-stop kill-emacs-hook))))

(ert-deftest harness/run-sh-removes-sockets-folders-left ()
  "A run's folder of test Emacsen's sockets (/tmp/doom-t.*) left behind,
its run.pid no run.sh running (a run killed with kill -9 runs no trap):
removed as the next run starts. A run going on keeps its own: this one's,
XDG_RUNTIME_DIR's parent."
  (let ((left (make-temp-file "/tmp/doom-t." t))
        (ours (file-name-directory (directory-file-name (getenv "XDG_RUNTIME_DIR"))))
        (gone (make-process :name "gone" :command '("true") :noquery t)))
    (unwind-protect
        (progn
          (while (process-live-p gone) (accept-process-output gone 0.05))
          (make-directory (expand-file-name "XYZ123/emacs" left) t)
          (write-region (format "%d\n" (process-id gone)) nil (expand-file-name "run.pid" left))
          (pcase-let ((`(,status ,_) (+test-harness--run-sh '(("test-a.el" . "(ert-deftest run/a () (should t))\n"))
                                                            '("RAM_DISK=0"))))
            (should (= status 0)))
          (should-not (file-exists-p left))
          (should (file-exists-p (expand-file-name "run.pid" ours))))
      (when (file-exists-p left)
        (delete-directory left t)))))

(ert-deftest harness/run-sh-fails-if-your-emacs-s-socket-changed ()
  "tests/run.sh lists your Emacs's server sockets (TMPDIR's emacsUID)
before its tests and checks them after: one deleted while a process still
serves it, or made again, fails the run, each said, its tests passing or
not; one gone with its server (its Emacs ended), not, if lsof can tell
(without it, any gone counts). A test Emacs deleted your Emacs's
\(doom-30bw)."
  ;; In /tmp: a socket's path is short.
  (let* ((tmp (file-name-as-directory (make-temp-file "/tmp/doom-h." t)))
         (yours (expand-file-name (format "emacs%d/" (user-uid)) tmp))
         (server (expand-file-name "server" yours))
         (other (expand-file-name "other" yours))
         (ended (expand-file-name "ended" yours))
         (serve (lambda (socket)
                  (make-network-process :name "your-server" :family 'local :server t :noquery t
                                        :service socket)))
         servers)
    (unwind-protect
        (cl-flet ((run (body)
                    (+test-harness--run-sh `(("test-sockets.el" . ,(format "(ert-deftest run/sockets () %s)\n" body)))
                                           (list (concat "TMPDIR=" tmp) "RAM_DISK=0"))))
          (make-directory yours)
          (set-file-modes yours #o700)
          (setq servers (list (funcall serve server) (funcall serve other)))
          ;; Its server ended: its socket left (Emacs deletes none itself).
          (delete-process (funcall serve ended))
          (pcase-let ((`(,status ,output) (run (format "(delete-file %S)" ended))))
            (if (executable-find "lsof")
                (progn (should (= status 0))
                       (should-not (string-search "sockets changed" output)))
              (should (= status 1))
              (should (string-search (concat ended " deleted") output))))
          (pcase-let ((`(,status ,output)
                       (run (format "(delete-file %S) (delete-file %S) (make-network-process :name \"o\" :family 'local :server t :service %S)"
                                    server other other))))
            (should (= status 1))
            (should (string-search "All 1 test files passed" output))
            (should (string-search "your Emacs's server sockets changed while the tests ran" output))
            (should (string-search (concat server " deleted, its Emacs still serving it") output))
            (should (string-search (concat other " made again") output))))
      (mapc #'delete-process servers)
      (delete-directory tmp t))))
