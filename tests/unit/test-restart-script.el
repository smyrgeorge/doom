;;; tests/unit/test-restart-script.el -*- lexical-binding: t; -*-
;; run.sh: slow
;; scripts/restart.sh: your Emacs restarted, what was open brought back. On
;; an Emacs of the test's own, never yours: a batch Emacs (its own init
;; folder, its own server socket, EMACS_SOCKET_NAME), loading
;; config/emacs/restart.el, bringing a session back as it starts, noting
;; each start and each run of `kill-emacs-hook'; EMACS_START starts it.
;; Restarted: it quits (the hook runs), starts again in its own process,
;; its files and windows back, what came back said. A buffer not saved: it
;; stops, nothing done. --check: said, nothing done. No Emacs: one
;; started, a session left brought back. An Emacs started before
;; restart.el came: loaded into it. One that doesn't quit, one that quits
;; without starting again, one back without restart.el: said. Which program
;; it starts, neomacs or Emacs: stand-ins for the apps, `open' and `uname'.

(require 'server)

;; ====== HELPERS ======

(defconst +test-rs--script (expand-file-name "scripts/restart.sh" +test-root))
(defconst +test-rs--emacs (expand-file-name invocation-name invocation-directory))
(defconst +test-rs--client (executable-find "emacsclient"))
(defvar +test-rs--count 0 "Emacsen this file started: each its own server.")

(defun +test-rs--setup (&optional mode)
  "An Emacs of the test's, not started: (:dir :socket :start). MODE: nil,
as this config has it; `old', without restart.el (an Emacs started
before it came); `no-quit', its quit doing nothing; `no-restart', it
quits without starting again."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "restart-script/emacs-") t)))
         (name (format "doom-test-restart-%d-%d" (emacs-pid) (setq +test-rs--count (1+ +test-rs--count))))
         (socket-dir (file-name-as-directory (or server-socket-dir (temporary-file-directory))))
         (init (expand-file-name "init.el" dir))
         (start (expand-file-name "start.sh" dir)))
    (make-directory (expand-file-name "files" dir) t)
    (with-temp-file init
      (prin1 `(progn
                (require 'server)
                (setq server-socket-dir ,socket-dir server-name ,name)
                (defvar +my/restart-file ,(expand-file-name "session.eld" dir))
                ,(unless (eq mode 'old)
                   `(load ,(expand-file-name "config/emacs/restart.el" +test-root) nil t))
                ,(pcase mode
                   ('no-quit '(setq +my/restart--quit-function #'ignore))
                   ('no-restart '(setq +my/restart--quit-function (lambda () (kill-emacs 0)))))
                (write-region "s" nil ,(expand-file-name "starts" dir) t 'silent)
                (add-hook 'kill-emacs-hook
                          (lambda () (write-region "quit\n" nil ,(expand-file-name "quits" dir) t 'silent)))
                (when (and (fboundp '+my/restart-restore) (file-exists-p +my/restart-file))
                  (+my/restart-restore))
                (server-start)
                (while t (sleep-for 0.05)))
             (current-buffer)))
    (with-temp-file start
      (insert (format "#!/bin/sh\nexec %s --batch -Q --init-directory=%s -l %s </dev/null >>%s 2>&1\n"
                      (shell-quote-argument +test-rs--emacs)
                      (shell-quote-argument (expand-file-name "home" dir))
                      (shell-quote-argument init)
                      (shell-quote-argument (expand-file-name "log" dir)))))
    (set-file-modes start #o755)
    (list :dir dir :socket (expand-file-name name socket-dir) :start start)))

(defun +test-rs--file (setup name)
  "File NAME in SETUP's folder."
  (expand-file-name name (plist-get setup :dir)))

(defun +test-rs--text (setup name)
  "What SETUP's file NAME holds (\"\" if it isn't there)."
  (let ((file (+test-rs--file setup name)))
    (if (file-exists-p file)
        (with-temp-buffer (insert-file-contents file) (buffer-string))
      "")))

(defun +test-rs--eval (setup form)
  "FORM's value in SETUP's Emacs (read back), or `:none' if it doesn't
answer."
  (with-temp-buffer
    (let ((process-environment (cons (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket)) process-environment)))
      (if (eql 0 (call-process +test-rs--client nil (list t nil) nil "--timeout=5" "--eval" (prin1-to-string form)))
          (condition-case nil (car (read-from-string (buffer-string))) (error :unreadable))
        :none))))

(defun +test-rs--up (setup)
  "SETUP's Emacs answering: its pid."
  (let (pid)
    (should (+test-wait-for (lambda () (integerp (setq pid (+test-rs--eval setup '(emacs-pid))))) 30))
    pid))

(defun +test-rs--start (setup)
  "SETUP's Emacs started (out of this one), and answering: its pid."
  (call-process "/bin/sh" nil 0 nil (plist-get setup :start))
  (+test-rs--up setup))

(defun +test-rs--stop (setup)
  "SETUP's Emacs gone, if it runs."
  (let ((pid (+test-rs--eval setup '(emacs-pid))))
    (when (integerp pid)
      (+test-rs--eval setup '(progn (run-at-time 0.05 nil (lambda () (kill-emacs 0))) t))
      (+test-wait-for (lambda () (not (process-attributes pid))) 10)
      (when (process-attributes pid)
        (signal-process pid 'KILL)))))

(defmacro +test-rs (spec &rest body)
  "BODY with SETUP bound to an Emacs of the test's (`+test-rs--setup''s,
of MODE), gone after. SPEC: (SETUP [MODE])."
  (declare (indent 1))
  `(progn
     (skip-unless +test-rs--client)
     (let ((,(car spec) (+test-rs--setup ,(cadr spec))))
       (unwind-protect (progn ,@body)
         (+test-rs--stop ,(car spec))))))

(defvar +test-rs--environment nil
  "Variables of `+test-rs--run''s script, before its own.")

(defun +test-rs--run (setup &rest args)
  "scripts/restart.sh run with ARGS on SETUP's Emacs: (STATUS . OUTPUT)."
  (with-temp-buffer
    (let ((process-environment
           (append +test-rs--environment
                   (list (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket))
                         (concat "EMACS_START=" (plist-get setup :start))
                         (concat "EMACS_PROGRAM_FILE=" (+test-rs--file setup "program"))
                         (concat "EMACSCLIENT=" +test-rs--client)
                         "NO_COLOR=1" "QUIT_TIMEOUT=10" "START_TIMEOUT=40")
                   (seq-remove (lambda (variable) (string-match-p "\\`\\(QUIT\\|START\\)_TIMEOUT=" variable))
                               process-environment))))
      (cons (apply #'call-process "bash" nil t nil +test-rs--script args)
            (buffer-string)))))

(defun +test-rs--open (setup)
  "In SETUP's Emacs: a.txt and b.txt in two panes, b's selected, a's point
on its second line. Their files."
  (let ((a (+test-rs--file setup "files/a.txt"))
        (b (+test-rs--file setup "files/b.txt")))
    (with-temp-file a (insert "alpha\nbeta\n"))
    (with-temp-file b (insert "bee\n"))
    (+test-rs--eval setup `(progn (find-file ,a)
                                  (goto-char 7)
                                  (select-window (split-window nil nil 'right))
                                  (find-file ,b)
                                  t))
    (list a b)))

(defun +test-rs--windows (setup)
  "SETUP's Emacs's windows: (BUFFER-NAME POINT) each, the selected first."
  (+test-rs--eval setup '(mapcar (lambda (window) (list (buffer-name (window-buffer window)) (window-point window)))
                                 (window-list nil 'nomini))))

;; ====== RESTARTED ======

(ert-deftest restart-script/restarted-what-was-open-back ()
  "Your Emacs restarted: what comes back said; it quits (`kill-emacs-hook'
runs), starts again in its own process, and its files and windows are
back as they were (each pane its file, the one selected, point); what
came back said."
  (+test-rs (setup)
    (let ((pid (+test-rs--start setup)))
      (+test-rs--open setup)
      (should (equal (+test-rs--windows setup) '(("b.txt" 1) ("a.txt" 7))))
      (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
        (should (= status 0))
        (should (string-match-p "✔ 1 frame\n  ✔ 2 files, each with its windows and tabs" output))
        (should (string-match-p "==> Restarting\n  ✔ quit\n  ✔ started again" output))
        (should (string-match-p "==> Back\n  ✔ 1 frame back\n  ✔ 2 files open again" output)))
      (should (equal (+test-rs--text setup "starts") "ss"))
      (should (equal (+test-rs--text setup "quits") "quit\n"))
      (should (equal (+test-rs--eval setup '(emacs-pid)) pid))
      (should (equal (+test-rs--windows setup) '(("b.txt" 1) ("a.txt" 7))))
      (should (equal (+test-rs--eval setup '(+my/restart-state)) 'restored))
      (should-not (file-exists-p (+test-rs--file setup "session.eld"))))))

(ert-deftest restart-script/a-buffer-not-saved-stops-it ()
  "A buffer it would lose: said by name, status 1; Emacs not restarted,
nothing written. Saved, it restarts."
  (+test-rs (setup)
    (+test-rs--start setup)
    (+test-rs--open setup)
    (+test-rs--eval setup '(with-current-buffer "b.txt" (insert "x") t))
    (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
      (should (= status 1))
      (should (string-match-p "✖ not saved: b\\.txt (" output))
      (should (string-match-p "not restarted: save (or close) the buffers above" output)))
    (should (equal (+test-rs--text setup "starts") "s"))
    (should (equal (+test-rs--text setup "quits") ""))
    (should-not (file-exists-p (+test-rs--file setup "session.eld")))
    (+test-rs--eval setup '(with-current-buffer "b.txt" (save-buffer) t))
    (should (= (car (+test-rs--run setup)) 0))
    (should (equal (+test-rs--text setup "starts") "ss"))))

(ert-deftest restart-script/check-does-nothing ()
  "--check: what would come back said, and what would stop it (status 1);
nothing written, Emacs not restarted."
  (+test-rs (setup)
    (+test-rs--start setup)
    (+test-rs--open setup)
    (pcase-let ((`(,status . ,output) (+test-rs--run setup "--check")))
      (should (= status 0))
      (should (string-match-p "==> A restart brings back\n  ✔ 1 frame\n  ✔ 2 files" output)))
    (+test-rs--eval setup '(with-current-buffer "b.txt" (insert "x") t))
    (pcase-let ((`(,status . ,output) (+test-rs--run setup "--check")))
      (should (= status 1))
      (should (string-match-p "✖ not saved: b\\.txt" output)))
    (should (equal (+test-rs--text setup "starts") "s"))
    (should-not (file-exists-p (+test-rs--file setup "session.eld")))))

;; ====== NO EMACS ======

(ert-deftest restart-script/no-emacs-starts-one ()
  "No Emacs running: said, one started (EMACS_START), status 0; a session
an earlier restart left brought back, said. --check: said, status 1,
nothing started."
  (+test-rs (setup)
    (pcase-let ((`(,status . ,output) (+test-rs--run setup "--check")))
      (should (= status 1))
      (should (string-match-p "no Emacs running" output)))
    (should (equal (+test-rs--text setup "starts") ""))
    (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
      (should (= status 0))
      (should (string-match-p "⚠ no Emacs running" output))
      (should (string-match-p "✔ started (pid [0-9]+)" output))
      (should-not (string-match-p "==> Back" output)))
    (should (equal (+test-rs--text setup "starts") "s"))
    ;; A session left (a restart that didn't come back), then no Emacs.
    (+test-rs--open setup)
    (+test-rs--eval setup '(progn (+my/restart--write (+my/restart--session "left") +my/restart-file) t))
    (+test-rs--stop setup)
    (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
      (should (= status 0))
      (should (string-match-p "==> Back\n  ✔ 1 frame back\n  ✔ 2 files open again" output)))
    (should (equal (+test-rs--windows setup) '(("b.txt" 1) ("a.txt" 7))))))

(ert-deftest restart-script/an-older-emacs-gets-its-lisp ()
  "An Emacs started before config/emacs/restart.el came: loaded into it,
said. Restarted, it's back without it (its config doesn't load it):
said, what was open kept for later, status 1."
  (+test-rs (setup 'old)
    (+test-rs--start setup)
    (should (eq (+test-rs--eval setup '(fboundp '+my/restart)) nil))
    (+test-rs--open setup)
    (pcase-let ((`(,status . ,output) (+test-rs--run setup "--check")))
      (should (= status 0))
      (should (string-match-p "• config/emacs/restart.el loaded (your Emacs was started before it came)" output)))
    (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
      (should (= status 1))
      (should (string-match-p "your Emacs is back, without config/emacs/restart.el" output)))
    (should (equal (+test-rs--text setup "starts") "ss"))
    (should (file-exists-p (+test-rs--file setup "session.eld")))))

;; ====== WHICH PROGRAM ======

(defun +test-rs--executable (file &rest lines)
  "FILE, a shell script of LINES. FILE."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert "#!/bin/sh\n" (string-join lines "\n") "\n"))
  (set-file-modes file #o755)
  file)

(defun +test-rs--program (setup name)
  "A stand-in for NAME's program in SETUP's folder, in its app, linked to
from bin/ as Homebrew does: run, it says so in `opened' and starts SETUP's
Emacs. Its path in the app."
  (let ((program (+test-rs--executable
                  (+test-rs--file setup (format "%s.app/Contents/MacOS/%s" name name))
                  (format "echo 'run %s' >>'%s'" name (+test-rs--file setup "opened"))
                  (format "exec '%s'" (plist-get setup :start)))))
    (make-directory (+test-rs--file setup "bin") t)
    (make-symbolic-link program (+test-rs--file setup (concat "bin/" name)) t)
    (file-truename program)))

(defmacro +test-rs--on (setup system &rest body)
  "BODY, `+test-rs--run' without EMACS_START and as on SYSTEM (uname's
name), no real app opened: `open' and `emacs' say what they're given in
SETUP's `opened', and start its Emacs."
  (declare (indent 2))
  `(let ((stubs (+test-rs--file ,setup "stubs/"))
         (opened (+test-rs--file ,setup "opened")))
     (+test-rs--executable (concat stubs "uname") (format "echo %s" ,system))
     (dolist (name '("open" "emacs"))
       (+test-rs--executable (concat stubs name)
                             (format "echo \"%s $*\" >>'%s'" name opened)
                             (format "nohup '%s' >/dev/null 2>&1 &" (plist-get ,setup :start))))
     (let ((+test-rs--environment (list "EMACS_START=" (format "PATH=%s:%s" stubs (getenv "PATH")))))
       ,@body)))

(defun +test-rs--as (setup name)
  "SETUP's Emacs, running, made to be NAME's program, started by its link."
  (+test-rs--eval setup `(progn (setq invocation-directory ,(+test-rs--file setup "bin/")
                                      invocation-name ,name)
                                t)))

(defun +test-rs--app (program)
  "PROGRAM's app."
  (string-remove-suffix (concat "/Contents/MacOS/" (file-name-nondirectory program)) program))

(ert-deftest restart-script/none-running-starts-the-one-used-last ()
  "neomacs noted its program as it started, then quit: its app opened.
Emacs after it: Emacs's. On Linux, the program itself run."
  (dolist (name '("neomacs" "Emacs"))
    (+test-rs (setup)
      (let ((program (+test-rs--program setup name)))
        (+test-rs--start setup)
        (+test-rs--as setup name)
        (+test-rs--eval setup `(let ((noninteractive nil)
                                     (+my/restart-program-file ,(+test-rs--file setup "program")))
                                 (+my/restart-note-program-h)
                                 t))
        (+test-rs--stop setup)
        (+test-rs--on setup "Darwin"
          (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
            (should (= status 0))
            (should (string-match-p (regexp-quote (concat "open -a " (+test-rs--app program))) output))))
        (should (equal (+test-rs--text setup "opened") (format "open -a %s\n" (+test-rs--app program))))
        (+test-rs--stop setup)
        (delete-file (+test-rs--file setup "opened"))
        (+test-rs--on setup "Linux"
          (should (= (car (+test-rs--run setup)) 0)))
        (should (equal (+test-rs--text setup "opened") (format "run %s\n" name)))))))

(ert-deftest restart-script/one-that-doesnt-start-again-is-started ()
  "neomacs running, quitting without starting again: neomacs started, not
the one noted (Emacs), what was open back."
  (+test-rs (setup 'no-restart)
    (let ((neomacs (+test-rs--program setup "neomacs"))
          (emacs (+test-rs--program setup "Emacs")))
      (write-region emacs nil (+test-rs--file setup "program") nil 'silent)
      (+test-rs--start setup)
      (+test-rs--as setup "neomacs")
      (+test-rs--open setup)
      (+test-rs--on setup "Darwin"
        (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
          (should (= status 0))
          (should (string-match-p "it quit without starting again: started here" output))
          (should (string-match-p "==> Back\n  ✔ 1 frame back\n  ✔ 2 files open again" output))))
      (should (equal (+test-rs--text setup "opened") (format "open -a %s\n" (+test-rs--app neomacs)))))))

(ert-deftest restart-script/no-program-known-starts-emacs ()
  "No note, its program gone, or on macOS one in no app (a terminal's):
open -a Emacs; on Linux, emacs."
  (pcase-dolist (`(,note ,system ,opened)
                 '((nil "Darwin" "open -a Emacs\n")
                   ("gone.app/Contents/MacOS/gone" "Darwin" "open -a Emacs\n")
                   ("stubs/emacs" "Darwin" "open -a Emacs\n")
                   ("gone" "Linux" "emacs \n")))
    (+test-rs (setup)
      (when note
        (write-region (+test-rs--file setup note) nil (+test-rs--file setup "program") nil 'silent))
      (+test-rs--on setup system
        (should (= (car (+test-rs--run setup)) 0)))
      (should (equal (+test-rs--text setup "opened") opened)))))

(ert-deftest restart-script/emacs-start-wins ()
  "EMACS_START set: it's run, whatever was running or noted."
  (+test-rs (setup 'no-restart)
    (write-region (+test-rs--program setup "Emacs") nil (+test-rs--file setup "program") nil 'silent)
    (+test-rs--program setup "neomacs")
    (+test-rs--on setup "Darwin"
      (push (concat "EMACS_START=" (plist-get setup :start)) +test-rs--environment)
      (should (= (car (+test-rs--run setup)) 0))
      (+test-rs--as setup "neomacs")
      (should (= (car (+test-rs--run setup)) 0)))
    (should (equal (+test-rs--text setup "starts") "ss"))
    (should (equal (+test-rs--text setup "opened") ""))))

;; ====== WHEN IT GOES WRONG ======

(ert-deftest restart-script/an-emacs-that-doesnt-quit ()
  "Emacs not quitting (something in it asking): said after QUIT_TIMEOUT,
status 1."
  (+test-rs (setup 'no-quit)
    (+test-rs--start setup)
    (with-temp-buffer
      (let ((process-environment (append (list (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket))
                                               (concat "EMACS_START=" (plist-get setup :start))
                                               (concat "EMACSCLIENT=" +test-rs--client)
                                               "NO_COLOR=1" "QUIT_TIMEOUT=2")
                                         process-environment)))
        (should (= (call-process "bash" nil t nil +test-rs--script) 1))
        (should (string-match-p "your Emacs hasn't quit after 2s" (buffer-string)))))
    (should (equal (+test-rs--text setup "starts") "s"))))

(ert-deftest restart-script/an-emacs-that-doesnt-start-again ()
  "Emacs quitting without starting again (its restart failed): started
here (EMACS_START), what was open back."
  (+test-rs (setup 'no-restart)
    (+test-rs--start setup)
    (+test-rs--open setup)
    (pcase-let ((`(,status . ,output) (+test-rs--run setup)))
      (should (= status 0))
      (should (string-match-p "⚠ it quit without starting again: started here" output))
      (should (string-match-p "==> Back\n  ✔ 1 frame back\n  ✔ 2 files open again" output)))
    (should (equal (+test-rs--text setup "quits") "quit\n"))
    (should (equal (+test-rs--windows setup) '(("b.txt" 1) ("a.txt" 7))))))

(ert-deftest restart-script/wrong-use ()
  "An option it doesn't have: said, status 2. --help: its usage."
  (with-temp-buffer
    (should (= (call-process "bash" nil t nil +test-rs--script "--frob") 2))
    (should (string-match-p "no option --frob (--check)" (buffer-string))))
  (with-temp-buffer
    (should (= (call-process "bash" nil t nil +test-rs--script "--help") 0))
    (should (string-match-p "scripts/restart.sh --check" (buffer-string)))))
