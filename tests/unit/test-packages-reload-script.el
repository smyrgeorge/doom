;;; tests/unit/test-packages-reload-script.el -*- lexical-binding: t; -*-
;; run.sh: slow
;; run.sh: split 3
;; scripts/packages-reload.sh: the packages a doom sync updated loaded into
;; your running Emacs. On packages of the test's (git repositories, built as
;; straight builds them, its build cache) and an Emacs of the test's, never
;; yours: a batch Emacs, its own server socket (EMACS_SOCKET_NAME). `base'
;; has a macro and a variable, `mid' is built on it, `top' on `mid', `idle' is
;; never loaded, `evil' never loaded again.
;; A package changed: loaded again, with what is built on it, compiled again,
;; in order, in a new version's macro; a default set again, or kept; one not
;; loaded left; nothing changed: nothing. Held back, with what is built on it:
;; evil, a struct's or a class's slots changed with a record held, a native
;; module; said again by the next run. One failing: named, the others loaded,
;; 5. Stopped before it loaded: 1, and the next run loads it. One hanging as its
;; defaults are compared: stopped, loaded all the same. Agent sessions open counted. An agent library and the config's files:
;; named, not loaded; telega's TDLib too. A new package found, one removed said. Noted once until
;; loaded. No Emacs: 3.

(require 'server)

(defconst +test-pr--emacs (expand-file-name invocation-name invocation-directory))
(defconst +test-pr--client (executable-find "emacsclient"))
(defvar +test-pr--count 0)

(defun +test-pr--write (file text)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text)))

(defun +test-pr--git (dir &rest args)
  (let ((default-directory (file-name-as-directory dir)))
    (should (eql 0 (apply #'call-process "git" nil nil nil
                          "-c" "user.name=t" "-c" "user.email=t@t" "-c" "init.defaultBranch=main"
                          "-c" "commit.gpgsign=false" args)))))

(defconst +test-pr--packages
  '(("base" nil "(defvar base-table '(old))
(defvar base-mine 'old)
(defmacro base-m () ''old)
(defun base-f () 'old)")
    ("mid" ("base") "(require 'base)\n(defun mid-f () (list 'mid (base-m)))\n(push 'mid order)")
    ("top" nil "(require 'mid)\n(defun top-f () (mid-f))\n(push 'top order)")
    ("idle" nil "(defun idle-f () 'old)")
    ("evil" nil "(defun evil-f () 'old)")
    ("evil-more" ("evil") "(require 'evil)\n(defun evil-more-f () 'old)")
    ("agent-shell" nil "(defun agent-shell-f () 'old)"))
  "(NAME DECLARED TEXT) each.")

(defun +test-pr--text (name text)
  (format ";;; %s.el --- x  -*- lexical-binding: t; -*-\n(require 'cl-lib)\n(defvar order nil)\n%s\n(provide '%s)\n" name text name))

(defun +test-pr--cache (root packages)
  "straight's build cache for PACKAGES, written."
  (let ((table (make-hash-table :test #'equal)))
    (pcase-dolist (`(,name ,declared . ,_) packages)
      (puthash name (list "2026-01-01 00:00:00" (cons "emacs" declared)
                          (list :package name :type 'git
                                :local-repo (if (equal name "agent-ui") "/dev/agent-ui" name)))
               table))
    (+test-pr--write (format "%sstraight/build-%s-cache.el" root emacs-version)
                     (format ":tanat\n%S\n%S\n" emacs-version table))))

(defun +test-pr--dir (root name)
  (format "%sstraight/build-%s/%s/" root emacs-version name))

(defun +test-pr--build (root name)
  "NAME built: its file linked and compiled, as doom sync does."
  (let ((dir (+test-pr--dir root name)))
    (make-directory dir t)
    (make-symbolic-link (format "%sstraight/repos/%s/%s.el" root name name) (concat dir name ".el") t)
    (should (eql 0 (apply #'call-process +test-pr--emacs nil nil nil "-Q" "--batch"
                          (append (mapcan (lambda (other) (list "-L" other))
                                          (directory-files (file-name-directory (directory-file-name dir)) t "\\`[^.]"))
                                  (list "-f" "batch-byte-compile" (concat dir name ".el"))))))))

(defun +test-pr--change (root name text &optional unbuilt)
  "NAME's repository a commit further, TEXT its file's; built unless UNBUILT."
  (let ((repo (format "%sstraight/repos/%s/" root name)))
    (+test-pr--write (concat repo name ".el") (+test-pr--text name text))
    (unless (file-exists-p (concat repo ".git")) (+test-pr--git repo "init" "-q"))
    (+test-pr--git repo "add" "-A")
    (+test-pr--git repo "commit" "-q" "--allow-empty" "-m" "x")
    (unless unbuilt (+test-pr--build root name))))

(defun +test-pr--eval (setup form)
  (with-temp-buffer
    (let ((process-environment (cons (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket)) process-environment)))
      (if (eql 0 (call-process +test-pr--client nil (list t nil) nil "--timeout=10" "--eval" (prin1-to-string form)))
          (condition-case nil (car (read-from-string (buffer-string))) (error :unreadable))
        :none))))

(defun +test-pr--start (packages loaded)
  "PACKAGES built and an Emacs of the test's with LOADED of them, each
required, and a config: a plist (:root :socket)."
  (let* ((root (file-name-as-directory (file-truename (make-temp-file (+test-tmp-file "packages-reload/") t))))
         (name (format "doom-test-packages-%d-%d" (emacs-pid) (cl-incf +test-pr--count)))
         (sockets (file-name-as-directory (or server-socket-dir (temporary-file-directory))))
         (init (concat root "init.el"))
         (setup (list :root root :socket (concat sockets name))))
    (+test-pr--cache root packages)
    (pcase-dolist (`(,package ,_ ,text) packages) (+test-pr--change root package text))
    ;; As compiled before any sync: older than what's noted.
    (+test-pr--write (concat root "config/config/base.el")
                     "(after! base (setq base-set 1))\n(advice-add 'base-f :around #'my-base)\n(defun my-base (fn) (list 'mine (funcall fn)))\n")
    (+test-pr--write (concat root "config/config/other.el") "(defun my-other () (base-f))\n(setq my-var 1)\n")
    (+test-pr--write
     init
     (prin1-to-string
      `(progn
         (require 'server)
         (require 'cl-lib)
         (setq server-socket-dir ,sockets server-name ,name)
         (defvar order nil)
         (defvar doom-local-dir ,root)
         (defvar doom-user-dir ,(concat root "config/"))
         (defmacro after! (feature &rest body) `(with-eval-after-load ',feature ,@body))
         (dolist (dir ',(mapcar (lambda (package) (directory-file-name (+test-pr--dir root (car package)))) packages))
           (push dir load-path))
         (mapc #'require ',loaded)
         (load ,(concat root "config/config/base.el"))
         (load ,(concat root "config/config/other.el"))
         (setq order nil)
         (server-start)
         (while t (sleep-for 0.05)))))
    (call-process "/bin/sh" nil 0 nil "-c"
                  (format "exec %s --batch -Q --init-directory=%shome -l %s </dev/null >%slog 2>&1"
                          (shell-quote-argument +test-pr--emacs) root init root))
    (should (+test-wait-for (lambda () (integerp (+test-pr--eval setup '(emacs-pid)))) 30))
    setup))

(defun +test-pr--stop (setup)
  (let ((pid (+test-pr--eval setup '(emacs-pid))))
    (when (integerp pid) (signal-process pid 'KILL))))

(defmacro +test-pr (spec &rest body)
  "BODY with SETUP an Emacs of the test's, LOADED of its packages in it.
SPEC: (SETUP LOADED [PACKAGES])."
  (declare (indent 1))
  `(progn
     (skip-unless +test-pr--client)
     (let ((,(car spec) (+test-pr--start ,(or (nth 2 spec) '+test-pr--packages) ,(nth 1 spec))))
       (unwind-protect (progn ,@body) (+test-pr--stop ,(car spec))))))

(defun +test-pr--run (setup &rest args)
  "The script run with ARGS on SETUP's: (STATUS . OUTPUT)."
  (with-temp-buffer
    (let* ((root (plist-get setup :root))
           (process-environment
            (append (list (concat "EMACS_SOCKET_NAME=" (plist-get setup :socket))
                          (concat "EMACSCLIENT=" +test-pr--client)
                          (concat "STRAIGHT_DIR=" root "straight")
                          (concat "LOAD_LOCK=" (or (plist-get setup :lock) (concat root "load.lock")))
                          "LOCK_POLL=0.1" "NO_COLOR=1")
                    process-environment)))
      (cons (apply #'call-process "bash" nil t nil (expand-file-name "scripts/packages-reload.sh" +test-root) args)
            (buffer-string)))))

(defun +test-pr--note (setup)
  (let ((run (+test-pr--run setup "--note" (concat (plist-get setup :root) "notes"))))
    (should (equal (cons 0 (cdr run)) run))
    ;; What's compiled from here on is newer, whatever the clock's grain.
    (set-file-times (concat (plist-get setup :root) "notes/id") (time-subtract nil 1))
    (dolist (file (directory-files-recursively (concat (plist-get setup :root) "straight/") "\\.elc\\'"))
      (set-file-times file (time-subtract nil 60)))))

(defun +test-pr--noted (setup &rest args)
  (apply #'+test-pr--run setup "--noted" (concat (plist-get setup :root) "notes")
         "--out" (concat (plist-get setup :root) "out") args))

(defun +test-pr--out (setup name)
  (with-temp-buffer
    (insert-file-contents (concat (plist-get setup :root) "out/" name))
    (split-string (buffer-string) "\n" t)))

(defconst +test-pr--new-base "(defvar base-table '(new))
(defvar base-mine 'new)
(defmacro base-m () ''new)
(defun base-f () 'new)")

(ert-deftest packages-reload/a-changed-one-and-those-built-on-it ()
  "Its new code, its macro in what is built on it (one it doesn't say it
needs too), in order; a default set again, one you set kept; the config's
advice on it kept, its file named, not one that only calls it; no restart.
One not loaded, changed, left."
  (+test-pr (setup '(top base))
    (+test-pr--eval setup '(setq base-mine 'yours))
    (+test-pr--note setup)
    (let ((root (plist-get setup :root)))
      (+test-pr--change root "base" +test-pr--new-base)
      (+test-pr--change root "idle" "(defun idle-f () 'new)")
      (let ((run (+test-pr--noted setup)))
        (ert-info ((cdr run))
          (should (eql (car run) 0))
          (should (string-match-p "✔ base: 1 file .*\n.*base: set to its new default: base-table\n.*kept as you have it: base-mine\n.*✔ mid: .*built on one that changed\n.*✔ top: " (cdr run)))
          (should (string-search "idle: changed, not loaded" (cdr run)))))
      (should (equal (+test-pr--eval setup '(list (top-f) (base-f) base-table base-mine order (featurep 'idle)))
                     '((mid new) (mine new) (new) yours (top mid) nil)))
      (should-not (+test-pr--out setup "reasons"))
      (should (equal (+test-pr--out setup "config") (list (concat root "config/config/base.el")))))))

(ert-deftest packages-reload/nothing-changed ()
  "Nothing loaded, nothing said to wait."
  (+test-pr (setup '(top))
    (+test-pr--note setup)
    (let ((run (+test-pr--noted setup)))
      (should (eql (car run) 0))
      (should (string-search "none your Emacs has loaded" (cdr run))))
    (should-not (+test-pr--eval setup 'order))
    (should-not (+test-pr--out setup "reasons"))))

(ert-deftest packages-reload/held-back ()
  "evil, and what is built on it: not loaded, named with why, the others
loaded; 0. The next run, nothing changed since: named again."
  (+test-pr (setup '(evil-more top))
    (+test-pr--note setup)
    (let ((root (plist-get setup :root)))
      (+test-pr--change root "evil" "(defun evil-f () 'new)")
      (+test-pr--change root "base" +test-pr--new-base)
      (let ((run (+test-pr--noted setup)))
        (ert-info ((cdr run)) (should (eql (car run) 0))))
      (should (equal (+test-pr--eval setup '(list (evil-f) (top-f))) '(old (mid new))))
      (let ((reasons '("evil: never loaded into a running Emacs" "evil-more: built on evil")))
        (should (equal (+test-pr--out setup "reasons") reasons))
        (delete-directory (concat root "notes") t)
        (+test-pr--note setup)
        (should (eql (car (+test-pr--noted setup)) 0))
        (should (equal (+test-pr--out setup "reasons") reasons))))))

(ert-deftest packages-reload/slots-changed ()
  "A struct's slots changed, or a class's, a record held: held back with
what is built on it. None held: loaded."
  (pcase-dolist (`(,before ,after ,make ,held)
                 '(("(cl-defstruct base-s a b)" "(cl-defstruct base-s a c b)" (make-base-s) t)
                   ("(cl-defstruct base-s a b)" "(cl-defstruct base-s a c b)" nil nil)
                   ("(require 'eieio)\n(defclass base-s () ((a :initform 1)))"
                    "(require 'eieio)\n(defclass base-s () ((b :initform 1) (a :initform 1)))" (base-s) t)
                   ("(require 'eieio)\n(defclass base-s () ((a :initform 1)))"
                    "(require 'eieio)\n(defclass base-s () ((b :initform 1) (a :initform 1)))" nil nil)))
    (ert-info ((format "%s, held: %s" after held))
      (+test-pr (setup '(mid) `(("base" nil ,(concat before "\n(defmacro base-m () ''old)"))
                                ,(assoc "mid" +test-pr--packages)))
        ;; Anyone's: a property of a symbol.
        (+test-pr--eval setup `(progn (put 'whatever 'some ,make) t))
        (+test-pr--note setup)
        (+test-pr--change (plist-get setup :root) "base" (concat after "\n(defmacro base-m () ''new)"))
        (let ((run (+test-pr--noted setup)))
          (ert-info ((cdr run))
            (should (eql (car run) 0))
            (should (equal (+test-pr--eval setup '(mid-f)) (if held '(mid old) '(mid new))))
            (let ((reasons (+test-pr--out setup "reasons")))
              (if (not held)
                  (should-not reasons)
                (should (string-match-p "\\`base: slots changed (base-s: added [bc])" (car reasons)))
                (should (equal (cadr reasons) "mid: built on base"))))))))))

(ert-deftest packages-reload/a-native-module ()
  "One whose native module is loaded: held back."
  (+test-pr (setup '(base))
    (+test-pr--write (concat (+test-pr--dir (plist-get setup :root) "base") "base-module.so") "")
    (+test-pr--eval setup '(provide 'base-module))
    (+test-pr--note setup)
    (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base)
    (should (eql (car (+test-pr--noted setup)) 0))
    (should (equal (+test-pr--out setup "reasons") '("base: its native module is loaded")))
    (should (equal (+test-pr--eval setup 'base-table) '(old)))))

(ert-deftest packages-reload/one-failing ()
  "One's load failing: named, the others loaded, 5."
  (+test-pr (setup '(top agent-shell))
    (+test-pr--note setup)
    (+test-pr--change (plist-get setup :root) "agent-shell" "(error \"Broken on purpose\")")
    (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base)
    (let ((run (+test-pr--noted setup)))
      (should (eql (car run) 5))
      (should (string-match-p "✖ agent-shell: .*Broken on purpose" (cdr run))))
    (should (equal (+test-pr--out setup "reasons") '("agent-shell: its reload failed")))
    (should (equal (+test-pr--eval setup '(top-f)) '(mid new)))))

(ert-deftest packages-reload/stopped-before-it-loaded ()
  "The Emacs failing to tell what it can't load, or the lock that can't be
made: 1, nothing loaded. The same notes again: loaded."
  (+test-pr (setup '(base))
    (+test-pr--note setup)
    (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base)
    (+test-pr--eval setup '(progn (advice-add '+my/packages-held :before (lambda (&rest _) (error "No")) '((name . no))) t))
    (let ((run (+test-pr--noted setup)))
      (ert-info ((cdr run))
        (should (eql (car run) 1))
        (should (string-search "nothing loaded" (cdr run)))))
    (+test-pr--eval setup '(progn (advice-remove '+my/packages-held 'no) t))
    (let ((run (+test-pr--noted (append setup '(:lock "/dev/null/load.lock")))))
      (ert-info ((cdr run))
        (should (eql (car run) 1))
        (should (string-search "its lock can't be made" (cdr run)))))
    (should (equal (+test-pr--eval setup 'base-table) '(old)))
    (+test-pr--note setup)
    (should (eql (car (+test-pr--noted setup)) 0))
    (should (equal (+test-pr--eval setup 'base-table) '(new)))))

(ert-deftest packages-reload/one-hanging-as-it-is-compared ()
  "One that hangs in the Emacs that compares its defaults (LIB_BUILD set
there): stopped after PACKAGES_LIMIT, said, and loaded all the same."
  (+test-pr (setup '(base))
    (+test-pr--note setup)
    ;; Not for ever: not stopped, it's compared, and the test fails.
    (+test-pr--change (plist-get setup :root) "base"
                      (concat "(when (getenv \"LIB_BUILD\") (dotimes (_ 300) (sleep-for 0.1)))\n" +test-pr--new-base))
    (let ((run (let ((process-environment (cons "PACKAGES_LIMIT=3" process-environment)))
                 (+test-pr--noted setup))))
      (ert-info ((cdr run))
        (should (eql (car run) 0))
        (should (string-search "base: its defaults not compared" (cdr run)))
        (should (string-search "✔ base: 1 file" (cdr run)))))
    (should (equal (+test-pr--eval setup '(base-f)) '(mine new)))))

(ert-deftest packages-reload/agent-sessions ()
  "agent-shell loaded again: said, with the sessions open. Nothing of it
with another package."
  (+test-pr (setup '(agent-shell base))
    (+test-pr--eval setup '(dotimes (i 2) (with-current-buffer (generate-new-buffer "s") (setq major-mode 'agent-shell-mode))))
    (+test-pr--note setup)
    (+test-pr--change (plist-get setup :root) "agent-shell" "(defun agent-shell-f () 'new)")
    (should (string-search "agent-shell loaded again, 2 agent sessions open: their handlers made before keep the old code"
                           (cdr (+test-pr--noted setup))))
    (delete-directory (concat (plist-get setup :root) "notes") t)
    (+test-pr--note setup)
    (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base)
    (should-not (string-search "sessions" (cdr (+test-pr--noted setup))))))

(ert-deftest packages-reload/a-library-named-not-loaded ()
  "An agent library built on a changed package, or on one pulled: for
lib-reload.sh."
  (dolist (pulled '(nil t))
    (+test-pr (setup '(agent-ui) `(,(assoc "base" +test-pr--packages)
                                   ("agent-ui" ("base") "(require 'base)\n(push 'agent-ui order)")))
      (+test-pr--note setup)
      (unless pulled (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base))
      (should (eql 0 (car (apply #'+test-pr--noted setup (and pulled '("--pulled" "agent-ui"))))))
      (should (equal (+test-pr--out setup "libraries") '("agent-ui")))
      (should-not (+test-pr--eval setup 'order)))))

(ert-deftest packages-reload/new-and-removed ()
  "A new package, found by the Emacs, not loaded; one removed, still
loaded: a restart."
  (+test-pr (setup '(base evil))
    (+test-pr--note setup)
    (let ((root (plist-get setup :root)))
      (+test-pr--change root "fresh" "(defun fresh-f () 'fresh)")
      (delete-directory (+test-pr--dir root "evil") t)
      (should (string-search "fresh: new" (cdr (+test-pr--noted setup))))
      (should (equal (+test-pr--eval setup '(list (featurep 'fresh) (progn (require 'fresh) (fresh-f)))) '(nil fresh)))
      (should (equal (+test-pr--out setup "reasons") '("evil: removed, still loaded"))))))

(ert-deftest packages-reload/noted-until-loaded ()
  "Noted again before it was loaded: what it was at first kept, so the
change is still seen; --changed names it. No Emacs: 3."
  (+test-pr (setup '(base))
    (let ((notes (concat (plist-get setup :root) "notes")))
      (+test-pr--note setup)
      (+test-pr--change (plist-get setup :root) "base" +test-pr--new-base)
      (should (string-search "noted by a sync before" (cdr (+test-pr--run setup "--note" notes))))
      (should (equal (+test-pr--run setup "--changed" notes) '(0 . "base\n")))
      (should (equal (+test-pr--eval setup 'base-table) '(old)))
      (should (eql 0 (car (+test-pr--noted setup))))
      (should (equal (+test-pr--eval setup 'base-table) '(new)))
      (+test-pr--stop setup)
      (should (eql 3 (car (+test-pr--run setup "--noted" notes)))))))

(ert-deftest packages-reload/wrong-uses ()
  "No folder, no option of its own, a folder of something else: 2, and that
folder left."
  (let ((setup (list :root temporary-file-directory :socket "/no/such")))
    (should (eql 2 (car (+test-pr--run setup))))
    (should (eql 2 (car (+test-pr--run setup "--what"))))
    (should (eql 2 (car (+test-pr--run setup "--noted" "/no/such/folder"))))))

(ert-deftest packages-reload/telega-s-tdlib ()
  "telega changed: scripts/telega.sh named. Only built on one that did: not."
  (+test-pr (setup '(telega) `(,(assoc "base" +test-pr--packages) ("telega" nil "(require 'base)")))
    (dolist (changed '("base" "telega"))
      (delete-directory (concat (plist-get setup :root) "notes") t)
      (+test-pr--note setup)
      (+test-pr--change (plist-get setup :root) changed "(defvar telega-x 1)")
      (should (eq (equal changed "telega")
                  (and (string-search "another TDLib, scripts/telega.sh" (cdr (+test-pr--noted setup))) t))))))
