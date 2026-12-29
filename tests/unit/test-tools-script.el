;;; tests/unit/test-tools-script.el -*- lexical-binding: t; -*-
;; scripts/tools.sh: what init.el and this config need outside Emacs, from its
;; TOOLS table read against init.el's doom! block (Emacs reads it): a module
;; it doesn't know (or a +lsp without its row) fails it, before installing;
;; only the enabled modules' tools; run again, each is updated (Homebrew's
;; installed, upgraded if outdated, else left; apt-get install, dnf install
;; then upgrade, npm @latest, uv --upgrade, rustup update); --check only
;; checks. Its output: ==> steps, ✔ / ✖ lines, $ commands (scripts/ui.sh).
;; Dry (DRY_RUN=1) or with fake installers that record what they're asked:
;; nothing is installed. As each system (OS=macos|apt|dnf, scripts/os.sh).
;; run.sh: split 3 (~140 s whole in a full run: the install script, run).

(defconst +test-tools-script--script (expand-file-name "scripts/tools.sh" +test-root))

(defun +test-tools-script--init (modules)
  "An init.el whose doom! block is MODULES (a string); its path."
  (let ((file (make-temp-file (+test-tmp-file "tools-script/init-") nil ".el")))
    (with-temp-file file
      (insert ";;; init.el\n\n(doom! " modules ")\n"))
    file))

(defun +test-tools-script--fake-bin (&optional installed outdated deps)
  "A folder of fake installers (brew, npm, uv, pipx, rustup) noting their
arguments in calls.log there; its path. Homebrew has INSTALLED (names,
formulae and casks), OUTDATED among them (`brew list', `brew outdated'),
DEPS the installed formulae's dependencies (`brew deps')."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "tools-script/bin-") t))))
    (dolist (program '("brew" "npm" "uv" "pipx" "rustup"))
      (with-temp-file (expand-file-name program dir)
        (insert "#!/bin/sh\n"
                "echo \"" program " $*\" >> \"$(dirname \"$0\")/calls.log\"\n"
                (if (equal program "brew")
                    (format "case \"$1\" in
  list) printf '%%s\\n' %s ;;
  outdated) printf '%%s\\n' %s ;;
  deps) printf '%%s\\n' %s ;;
esac\n"
                            (mapconcat #'shell-quote-argument (or installed '("")) " ")
                            (mapconcat #'shell-quote-argument (or outdated '("")) " ")
                            (mapconcat #'shell-quote-argument (or deps '("")) " "))
                  "")
                "exit 0\n"))
      (set-file-modes (expand-file-name program dir) #o755))
    dir))

(defun +test-tools-script--fake-linker (dir)
  "In DIR (a fake bin), otool and ldd saying git's library is gone: a
library /gone/libgit2.1.9.dylib that /usr/lib/... git needs (otool -L, its
first line its file's name, as macOS's), \"not found\" (ldd, as Linux's).
Any other file: nothing missing."
  (dolist (spec '(("otool" . "echo \"$2:\"
case \"$2\" in */git) printf '\\t/gone/libgit2.1.9.dylib (compatibility version 1.9.0)\\n' ;; esac\n")
                  ("ldd" . "case \"$1\" in */git) printf '\\tlibgit2.so.1.9 => not found\\n' ;; esac\n")))
    (with-temp-file (expand-file-name (car spec) dir)
      (insert "#!/bin/sh\n" (cdr spec) "exit 0\n"))
    (set-file-modes (expand-file-name (car spec) dir) #o755)))

(defconst +test-tools-script--unset
  '("EMACS_VERSION" "XWIDGETS" "NO_DOOM" "DRY_RUN" "OS" "ARCH" "EMACS" "DOOM_INIT" "AGENTS" "CONFIG_EL"
    "EMACSDIR" "DOOMLOCALDIR" "HOMEBREW_PREFIX")
  "What the scripts read from their environment, unset for each run (a bare
name in `process-environment'): a test sets what it means to, not what
the shell running the tests had (CI's).")

(defun +test-tools-script--run (os init &rest args)
  "Run scripts/tools.sh as OS on INIT, the strings of ARGS that look like
VAR=value added to its environment, the others its arguments:
(STATUS . OUTPUT, stderr too). A fake Homebrew (nothing installed) unless
ARGS give a PATH."
  (let* ((env (seq-filter (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args))
         (arguments (seq-remove (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args))
         (env (if (seq-some (lambda (var) (string-prefix-p "PATH=" var)) env)
                  env
                (cons (concat "PATH=" (+test-tools-script--fake-bin) ":" (getenv "PATH")) env))))
    (with-temp-buffer
      (let* (;; Whole: a test's HOME would make its ~ another folder.
             (default-directory (expand-file-name default-directory))
             (process-environment
              (append env
                      (list (concat "OS=" os) (concat "DOOM_INIT=" init)
                            (concat "EMACS=" (expand-file-name invocation-name invocation-directory))
                            ;; telega's server (scripts/telega.sh): in a folder
                            ;; of the test's, never Doom's.
                            (concat "TELEGA_DIR=" (make-temp-file (+test-tmp-file "tools-script/telega-") t)))
                      +test-tools-script--unset
                      process-environment))
             (status (apply #'call-process "bash" nil t nil +test-tools-script--script arguments)))
        (cons status (buffer-string))))))

(defun +test-tools-script--names-p (name output)
  "Non-nil if OUTPUT names NAME whole: not inside a longer word, as in the
random part of a temporary file's name (telega-jquUgS holds \"jq\": a tool
checked absent was found there, once in a few hundred runs)."
  (string-match-p (concat "\\(?:\\`\\|[^[:alnum:]]\\)" (regexp-quote name)
                          "\\(?:[^[:alnum:]]\\|\\'\\)")
                  output))

(defun +test-tools-script--calls (dir)
  (let ((log (expand-file-name "calls.log" dir)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(defconst +test-tools-script--small
  ":completion vertico :checkers (spell +everywhere) :tools (lsp +peek) magit
   :lang emacs-lisp (python +pyright +lsp +uv) (rust +lsp) (web +lsp) (json +lsp)
         (javascript +lsp) (sh +lsp) ;;(yaml +lsp)
   :config (default +bindings)"
  "A small init.el, every module known to tools.sh (yaml commented out).")

(ert-deftest tools-script/a-tool-named-whole ()
  "A tool checked absent: named whole, not inside a temporary file's name."
  (should-not (+test-tools-script--names-p "jq" "  ✔ telega-server  in /tmp/telega-jquUgS"))
  (should-not (+test-tools-script--names-p "sqls" "/tmp/bin-sqlsA1/calls.log"))
  (should (+test-tools-script--names-p "jq" "  $ brew install jq\n"))
  (should (+test-tools-script--names-p "jq" "jq"))
  (should (+test-tools-script--names-p "lua" "npm install lua-language-server@latest")))

;; ====== VALIDATION ======

(ert-deftest tools-script/fails-on-modules-it-doesnt-know ()
  "A new language, a new tool module, +lsp on a language that had none:
each named, nothing installed, exit 2."
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run
                "macos" (+test-tools-script--init
                         ":tools terraform (lsp +peek) :lang (go +lsp) (org +pretty +lsp) (sh +lsp)")
                "DRY_RUN=1")))
    (should (= status 2))
    (should (string-search "✖ tools.sh: init.el enables modules this script doesn't know" output))
    (should (string-search ":tools terraform: no row in TOOLS or NOTHING" output))
    (should (string-search ":lang go: no row" output))
    (should (string-search ":lang go +lsp: no \":lang go +lsp\" row" output))
    (should (string-search ":lang org +lsp: no \":lang org +lsp\" row" output))
    (should-not (string-search ":lang sh" output))
    (should-not (string-search "$ " output))))

(ert-deftest tools-script/the-real-init-el-passes ()
  "This config's init.el: every module known, on each system (each row's
installers valid there)."
  (dolist (os '("macos" "apt" "dnf"))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run os (expand-file-name "init.el" +test-root) "DRY_RUN=1")))
      ;; Failed: its output in the log, what ended it with it.
      (should (equal (list os status (unless (eql status 0) output)) (list os 0 nil)))
      (should (string-match-p "^==> init.el: [0-9]+ modules, every one known" output))
      (should (string-search "==> Checking" output)))))

(ert-deftest tools-script/needs-emacs-to-read-init-el ()
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run "macos" (+test-tools-script--init ":lang (sh +lsp)")
                                        "DRY_RUN=1" "EMACS=no-such-emacs")))
    (should (= status 1))
    (should (string-search "✖ tools.sh: Emacs isn't installed: run scripts/emacs.sh first" output))))

(defun +test-tools-script--fake-emacs (script)
  "A stand-in Emacs, SCRIPT its sh body (its arguments in \"$*\"); its path."
  (let ((file (make-temp-file (+test-tmp-file "tools-script/emacs-"))))
    (with-temp-file file (insert "#!/bin/sh\n" script "\n"))
    (set-file-modes file #o755)
    file))

(ert-deftest tools-script/an-emacs-that-doesnt-run-says-why ()
  "Its version asked, Emacs failing: said, with what it said."
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run
                "macos" (+test-tools-script--init ":lang emacs-lisp") "DRY_RUN=1"
                (concat "EMACS=" (+test-tools-script--fake-emacs
                                  "echo 'dyld: Library not loaded: libgnutls.30.dylib' >&2; exit 6")))))
    (should (= status 1))
    (should (string-search "doesn't run: run scripts/emacs.sh first" output))
    (should (string-search "dyld: Library not loaded: libgnutls.30.dylib" output))))

(ert-deftest tools-script/an-init-el-with-no-modules ()
  "No doom! block, or an empty one: said, exit 1, nothing installed (it
ended at a `grep -c' finding no line, printing nothing)."
  (dolist (init '(";;; init.el\n\n(setq x 1)\n" ";;; init.el\n\n(doom!)\n"))
    (let ((file (make-temp-file (+test-tmp-file "tools-script/init-") nil ".el" init)))
      (pcase-let ((`(,status . ,output) (+test-tools-script--run "macos" file "DRY_RUN=1")))
        ;; Not said: its output in the log.
        (should (equal (list status (unless (string-search "✖ tools.sh: no modules read from" output)
                                      output))
                       (list 1 nil)))
        (should-not (string-search "$ " output))))))

(ert-deftest tools-script/a-command-failing-says-so ()
  "A command ending the script (set -e): its line and status said, the
status kept. Emacs failing as it reads init.el, here."
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run
                "macos" (+test-tools-script--init ":lang emacs-lisp") "DRY_RUN=1"
                (concat "EMACS=" (+test-tools-script--fake-emacs
                                  "case \"$*\" in *emacs-major-version*) printf 31 ;; *) exit 3 ;; esac")))))
    (should (= status 3))
    (should (string-match-p "^✖ tools\\.sh: line [0-9]+: \"MODULES=\\$(\"\\$EMACS\" --batch -Q --eval '\" failed (status 3)$"
                            output))
    (should-not (string-search "$ " output))))

;; ====== WHAT IT INSTALLS ======

(ert-deftest tools-script/only-what-init-el-enables ()
  "The enabled modules' tools, Doom's and this config's; not those of
modules left out (yaml commented out, no markdown, no kotlin)."
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                        "DRY_RUN=1")))
    ;; Failed: its output in the log, what ended it with it.
    (should (equal (list status (unless (eql status 0) output)) (list 0 nil)))
    (dolist (expected '("$ brew install ripgrep" "$ brew install git-delta" "$ brew install aspell"
                        "$ brew install uv" "$ brew install shellcheck"
                        "$ brew install --cask font-jetbrains-mono"
                        "$ rustup component add rust-analyzer rustfmt clippy"
                        "$ uv tool install --upgrade basedpyright" "bash-language-server@latest"
                        "vscode-langservers-extracted@latest" "typescript@latest"))
      (should (string-search expected output)))
    (dolist (absent '("yaml-language-server" "marksman" "pandoc" "kotlin" "ktlint" "lua"
                      "clang" "openjdk" "jq" "texlab" "glslang"))
      (should-not (+test-tools-script--names-p absent output)))))

(ert-deftest tools-script/java-is-openjdk ()
  "Java's JDK: Homebrew's openjdk on macOS (not Temurin), the distributions'
OpenJDK on Linux."
  (let ((init (+test-tools-script--init ":lang (java +lsp)")))
    (let ((output (cdr (+test-tools-script--run "macos" init "DRY_RUN=1"))))
      (should (string-search "$ brew install openjdk" output))
      (should-not (+test-tools-script--names-p "temurin" output)))
    (should (string-search "default-jdk" (cdr (+test-tools-script--run "apt" init "DRY_RUN=1"))))
    (should (string-search "java-21-openjdk-devel" (cdr (+test-tools-script--run "dnf" init "DRY_RUN=1"))))))

(ert-deftest tools-script/each-npm-package-once ()
  "web, json and javascript share vscode-langservers-extracted: once, in one
npm call (npm -g: telega's TDLib goes in a folder of its own, its own call)."
  (pcase-let ((`(,_ . ,output)
               (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                        "DRY_RUN=1")))
    (let ((npm (seq-filter (lambda (line) (string-prefix-p "  $ npm install -g" line))
                           (split-string output "\n"))))
      (should (= (length npm) 1))
      (with-temp-buffer
        (insert (car npm))
        (should (= (how-many "vscode-langservers-extracted@" (point-min) (point-max)) 1))
        (should (= (how-many "prettier@" (point-min) (point-max)) 1))))))

;; ====== RUN AGAIN: UPDATED ======

(ert-deftest tools-script/macos-installs-upgrades-or-leaves ()
  "Homebrew: what isn't installed installed, what's outdated upgraded, what's
up to date left (said so), one package a call; casks the same; npm
@latest; uv --upgrade; rustup's components, then rustup update."
  (let ((bin (+test-tools-script--fake-bin
              '("git" "ripgrep" "fd" "fontconfig" "git-delta" "imagemagick" "node" "coreutils"
                "uv" "shellcheck" "shfmt" "tidy-html5" "font-symbols-only-nerd-font")
              '("ripgrep" "font-symbols-only-nerd-font"))))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":" (getenv "PATH")))))
      (should (= status 0))
      (let ((calls (+test-tools-script--calls bin)))
        ;; Not installed: installed.
        (should (member "brew install aspell" calls))
        (should (member "brew install --cask font-jetbrains-mono" calls))
        ;; Outdated: upgraded.
        (should (member "brew upgrade ripgrep" calls))
        (should (member "brew upgrade --cask font-symbols-only-nerd-font" calls))
        ;; Up to date: left.
        (should-not (seq-some (lambda (call) (string-match-p "^brew \\(install\\|upgrade\\) git$" call)) calls))
        ;; One package a call.
        (should-not (seq-some (lambda (call)
                                (string-match-p "^brew \\(upgrade\\|install\\) \\(--cask \\)?[^ -][^ ]* [^ ]" call))
                              calls))
        (should (seq-some (lambda (call) (string-match-p "^npm install -g .*bash-language-server@latest" call)) calls))
        (should (member "uv tool install --upgrade basedpyright" calls))
        (should (member "rustup component add rust-analyzer rustfmt clippy" calls))
        (should (member "rustup update" calls)))
      ;; Said, per package.
      (should (string-match-p "✔ aspell +installed" output))
      (should (string-match-p "✔ ripgrep +upgraded" output))
      (should (string-match-p "✔ git +up to date" output))
      (should (string-match-p "✔ basedpyright +at its latest" output)))))

(ert-deftest tools-script/debian-installs-what-upgrades ()
  "apt: its lists refreshed, one apt-get install (it upgrades); uv through
pipx, upgraded; packages-less servers named, to install by hand."
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run "apt" (+test-tools-script--init
                                               (concat +test-tools-script--small " :lang (markdown +lsp)"))
                                        ;; Not this machine's tools: marksman not found.
                                        "DRY_RUN=1" "PATH=/usr/bin:/bin")))
    (should (= status 0))
    (should (string-match-p "\\$ \\(sudo \\)?apt-get update" output))
    (should (string-match-p "apt-get install -y -q .*aspell aspell-en" output))
    (should (string-search "fd-find" output))
    (should (string-search "$ pipx upgrade uv" output))
    (should (string-search "$ uv tool install --upgrade basedpyright" output))
    (should (string-match-p "✖ marksman .*(by hand: github.com/artempyanykh/marksman/releases) missing" output))))

(ert-deftest tools-script/fedora-installs-then-upgrades ()
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run "dnf" (+test-tools-script--init +test-tools-script--small) "DRY_RUN=1")))
    (should (= status 0))
    (should (string-match-p "dnf install -y -q .*ShellCheck" output))
    (should (string-match-p "dnf upgrade -y -q .*ShellCheck" output))))

(ert-deftest tools-script/email-notmuch-and-lieer ()
  ":email notmuch: notmuch and lieer (gmi). On macOS lieer's notmuch2 is
built against Homebrew's notmuch: uv gets its include and lib folders; on
Linux the -dev package has the headers."
  (let* ((init (+test-tools-script--init (concat +test-tools-script--small " :email notmuch")))
         (bin (+test-tools-script--fake-bin)))
    ;; A uv noting what the compiler would be pointed at.
    (with-temp-file (expand-file-name "uv" bin)
      (insert "#!/bin/sh\n"
              "echo \"uv $* CPATH=$CPATH LIBRARY_PATH=$LIBRARY_PATH\" >> \"$(dirname \"$0\")/calls.log\"\n"))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" init "HOMEBREW_PREFIX=/opt/test-brew"
                                          (concat "PATH=" bin ":" (getenv "PATH")))))
      (should (equal (list status (unless (eql status 0) output)) (list 0 nil)))
      (let ((calls (+test-tools-script--calls bin)))
        (should (member "brew install notmuch" calls))
        ;; Homebrew's first, the environment's own (if any) after them.
        (should (seq-some (lambda (call)
                            (string-match-p (concat "\\`uv tool install --upgrade lieer"
                                                    " CPATH=/opt/test-brew/include\\(:.*\\)?"
                                                    " LIBRARY_PATH=/opt/test-brew/lib\\(:.*\\)?\\'")
                                            call))
                          calls))))
    (let ((output (cdr (+test-tools-script--run "apt" init "DRY_RUN=1" "PATH=/usr/bin:/bin"))))
      (should (string-match-p "apt-get install -y -q .*notmuch .*libnotmuch-dev" output))
      (should (string-search "$ uv tool install --upgrade lieer" output)))
    (should (string-match-p "dnf install -y -q .*notmuch-devel"
                            (cdr (+test-tools-script--run "dnf" init "DRY_RUN=1"))))))

(ert-deftest tools-script/npm-keeps-a-version-given ()
  "npm_global (scripts/os.sh): @latest added, a version given kept."
  (with-temp-buffer
    (call-process "bash" nil t nil "-c"
                  (format "OS=macos DRY_RUN=1; . %s; npm_global a @scope/b c@1.2 @scope/d@3"
                          (shell-quote-argument (expand-file-name "scripts/os.sh" +test-root))))
    (should (equal (string-trim (buffer-string))
                   "$ npm install -g --no-fund --no-audit a@latest @scope/b@latest c@1.2 @scope/d@3"))))

(ert-deftest tools-script/go-installs-into-local-bin ()
  "go_install (scripts/os.sh): each package at the version given, into
~/.local/bin (made), the Go it asks for fetched (GOTOOLCHAIN=auto)."
  (let* ((home (make-temp-file (+test-tmp-file "tools-script/home-") t))
         (bin (make-temp-file (+test-tmp-file "tools-script/go-bin-") t))
         (go (expand-file-name "go" bin)))
    (with-temp-file go
      (insert "#!/bin/sh\necho \"go $* GOBIN=$GOBIN GOTOOLCHAIN=$GOTOOLCHAIN\" >> \"$(dirname \"$0\")/calls.log\"\n"))
    (set-file-modes go #o755)
    (with-temp-buffer
      (should (eql 0 (call-process "bash" nil t nil "-c"
                                   (format "HOME=%s PATH=%s:$PATH OS=apt; . %s; go_install example.com/a@v1.2.3 example.com/b@v4"
                                           (shell-quote-argument home) (shell-quote-argument bin)
                                           (shell-quote-argument (expand-file-name "scripts/os.sh" +test-root)))))))
    (should (file-directory-p (expand-file-name ".local/bin" home)))
    (should (equal (+test-tools-script--calls bin)
                   (list (format "go install example.com/a@v1.2.3 GOBIN=%s/.local/bin GOTOOLCHAIN=auto" home)
                         (format "go install example.com/b@v4 GOBIN=%s/.local/bin GOTOOLCHAIN=auto" home))))))

(ert-deftest tools-script/sqls-with-lsp ()
  "With :tools lsp: Go from the system, then sqls by go install at its
newest release (on Linux with gcc too: its SQLite driver is C); checked."
  (dolist (os '("macos" "apt"))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run os (+test-tools-script--init ":tools lsp :lang emacs-lisp") "DRY_RUN=1")))
      (should (equal (list os status (unless (eql status 0) output)) (list os 0 nil)))
      (should (seq-some (lambda (line)
                          (string-match-p "GOTOOLCHAIN=auto go install github\\.com/sqls-server/sqls@latest$" line))
                        (seq-filter (lambda (line) (string-search "$ env GOBIN=" line))
                                    (split-string output "\n"))))
      (should (string-match-p "^  [✔✖] sqls +SQL's server" output))
      (when (equal os "apt")
        (should (string-match-p "apt-get install .*golang-go" output))
        (should (string-match-p "apt-get install .*gcc" output)))))
  (pcase-let ((`(,_ . ,output)
               (+test-tools-script--run "macos" (+test-tools-script--init ":lang emacs-lisp") "DRY_RUN=1")))
    (should-not (+test-tools-script--names-p "sqls" output))))

;; Before: built from a commit of its main branch by go install, until a
;; release had password_command.
(ert-deftest tools-script/usql-from-its-releases ()
  "usql (config/database.el), whatever init.el enables: Homebrew's, by its
tap's full name; on Linux its release's static binary for the machine
(another one: said), its sha256 pinned, unless that version is there;
never built, so no Go for it. Checked."
  (let ((init (+test-tools-script--init ":lang emacs-lisp"))
        (home (make-temp-file (+test-tmp-file "tools-script/home-") t)))
    (dolist (case '(("macos" "arm64") ("apt" "x86_64" "amd64") ("apt" "aarch64" "arm64") ("dnf" "x86_64" "amd64")
                    ("apt" "riscv64")))
      (pcase-let* ((`(,os ,arch ,release) case)
                   (`(,status . ,output)
                    (+test-tools-script--run os init "DRY_RUN=1" (concat "ARCH=" arch) (concat "HOME=" home))))
        ;; telega's server has no build for riscv64 either: said, not fatal.
        (should (equal (list case status (unless (eql status 0) output)) (list case 0 nil)))
        (should (eq (and (string-search "$ brew install xo/xo/usql\n" output) t) (equal os "macos")))
        (should (eq (and (string-match (concat "\\$ curl -fsSL https://github\\.com/xo/usql/releases/download/"
                                               "v\\([0-9.]+\\)/usql_static-\\1-linux-\\([a-z0-9]+\\)\\.tar\\.bz2$")
                                       output)
                         t)
                    (and release t)))
        (when release
          (should (equal (match-string 2 output) release))
          (should (string-match-p "^  \\$ check its sha256: [0-9a-f]\\{64\\}$" output))
          (should (string-search (format "$ install usql_static as %s/.local/bin/usql\n" home) output))
          ;; What downloads and unpacks it.
          (should (string-match-p "install -y -q .*\\_<curl bzip2\\_>" output)))
        (when (equal arch "riscv64")
          (should (string-search "✖ usql: no release for riscv64" output)))
        (should (string-match-p "^  [✔✖] usql +databases" output))
        (should-not (string-search "go install" output))
        (should-not (string-match-p "^  [✔✖] go " output))
        ;; Linux: secret-tool, which reads the keyring's passwords.
        (should (eq (and (string-match-p "^  [✔✖] secret-tool +database passwords" output) t)
                    (not (equal os "macos"))))
        (when (equal os "apt")
          (should (string-match-p "apt-get install .*libsecret-tools" output)))
        ;; That version there: left.
        (when (equal case '("apt" "x86_64" "amd64"))
          (string-match "usql_static-\\([0-9.]+\\)-linux" output)
          (let ((there (make-temp-file (+test-tmp-file "tools-script/home-") t)))
            (+test-tools-script--program (expand-file-name ".local/bin/usql" there)
                                         (format "echo 'usql %s'" (match-string 1 output)))
            (let ((again (cdr (+test-tools-script--run os init "DRY_RUN=1" "ARCH=x86_64" (concat "HOME=" there)))))
              (should (string-match-p "^  ✔ usql [0-9.]+ +up to date$" again))
              (should-not (string-search "usql_static" again)))))))))

(defun +test-tools-script--program (file script)
  "FILE made, a program (its folder too): SCRIPT its sh body."
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert "#!/bin/sh\n" script "\n"))
  (set-file-modes file #o755))

(ert-deftest tools-script/a-release-s-binary-checked-then-installed ()
  "release_install (scripts/os.sh): the archive's file installed into
~/.local/bin under the program's name, over the one there; an archive with
another sha256, or none downloaded: refused, the one there left, nothing
left behind."
  (skip-unless (executable-find "sha256sum"))
  (let* ((home (make-temp-file (+test-tmp-file "tools-script/home-") t))
         (bin (make-temp-file (+test-tmp-file "tools-script/curl-bin-") t))
         (tmp (make-temp-file (+test-tmp-file "tools-script/release-tmp-") t))
         (source (make-temp-file (+test-tmp-file "tools-script/release-") t))
         (archive (expand-file-name "tool.tar.gz" source))
         (installed (expand-file-name ".local/bin/tool" home)))
    (+test-tools-script--program (expand-file-name "tool_static" source) "echo new")
    (should (eql 0 (call-process "tar" nil nil nil "-czf" archive "-C" source "tool_static")))
    (+test-tools-script--program installed "echo old")
    ;; A curl giving that archive (its -o FILE), but for a URL without one.
    (+test-tools-script--program
     (expand-file-name "curl" bin)
     (concat "while [ $# -gt 1 ]; do [ \"$1\" = -o ] && out=$2; shift; done\n"
             "case $1 in */gone) exit 22 ;; esac\n"
             "cp " (shell-quote-argument archive) " \"$out\""))
    (cl-flet ((install (url sha256)
                (with-temp-buffer
                  (let ((status (call-process
                                 "bash" nil t nil "-c"
                                 (format "HOME=%s PATH=%s:$PATH TMPDIR=%s OS=apt; . %s; release_install tool %s %s tool_static"
                                         (shell-quote-argument home) (shell-quote-argument bin)
                                         (shell-quote-argument tmp)
                                         (shell-quote-argument (expand-file-name "scripts/os.sh" +test-root))
                                         url sha256))))
                    (list status (buffer-string)))))
              (says () (string-trim (shell-command-to-string (shell-quote-argument installed)))))
      (let ((sha256 (with-temp-buffer
                      (set-buffer-multibyte nil)
                      (insert-file-contents-literally archive)
                      (secure-hash 'sha256 (current-buffer)))))
        (pcase-let ((`(,status ,output) (install "https://example.com/tool" (make-string 64 ?0))))
          (should (eql status 1))
          (should (string-search "sha256 isn't the one pinned: refused" output))
          (should (equal (says) "old")))
        (should (eql 1 (car (install "https://example.com/gone" sha256))))
        (should (equal (says) "old"))
        (should (equal (list 0 "new")
                       (list (car (install "https://example.com/tool" sha256)) (says))))
        (should (equal (directory-files (file-name-directory installed) nil "tool") '("tool")))
        (should-not (directory-files tmp nil directory-files-no-dot-files-regexp))))))

(ert-deftest tools-script/a-tap-s-formula ()
  "Homebrew's `list' names a tap's formula alone, its `outdated' with its
tap: installed by its full name, left once there, upgraded when outdated."
  (dolist (case '((nil nil "brew install xo/xo/usql")
                  (("usql") nil nil)
                  (("usql") ("xo/xo/usql") "brew upgrade xo/xo/usql")))
    (let ((bin (+test-tools-script--fake-bin (nth 0 case) (nth 1 case))))
      (with-temp-buffer
        (should (eql 0 (call-process "bash" nil t nil "-c"
                                     (format "PATH=%s:$PATH OS=macos; . %s; brew_latest xo/xo/usql"
                                             (shell-quote-argument bin)
                                             (shell-quote-argument (expand-file-name "scripts/os.sh" +test-root))))))
        (should (equal (list case (seq-filter (lambda (call) (string-match-p "^brew \\(install\\|upgrade\\) " call))
                                              (+test-tools-script--calls bin)))
                       (list case (and (nth 2 case) (list (nth 2 case))))))))))

(ert-deftest tools-script/usql-s-old-build-removed ()
  "macOS: the usql once built into ~/.local/bin, removed once Homebrew's is
there (either may come first on PATH); not before, nor one that isn't that
build."
  (let ((init (+test-tools-script--init ":lang emacs-lisp")))
    (dolist (case '(("usql 0.0.0-dev" t t) ("usql 0.0.0-dev" nil nil) ("usql 0.22.1" t nil)))
      (pcase-let ((`(,version ,homebrew ,removed) case)
                  (home (make-temp-file (+test-tmp-file "tools-script/home-") t))
                  (prefix (make-temp-file (+test-tmp-file "tools-script/prefix-") t)))
        (+test-tools-script--program (expand-file-name ".local/bin/usql" home) (format "echo '%s'" version))
        (when homebrew
          (+test-tools-script--program (expand-file-name "bin/usql" prefix) "echo 'usql 0.22.1'"))
        (let ((output (cdr (+test-tools-script--run "macos" init "DRY_RUN=1" (concat "HOME=" home)
                                                    (concat "HOMEBREW_PREFIX=" prefix)))))
          (should (equal (list case (and (string-search (format "$ rm -f %s/.local/bin/usql\n" home) output) t))
                         (list case removed))))))))

;; The database tests' files are made by it (test-database.el).
(ert-deftest tools-script/sqlite3-for-the-databases ()
  "SQLite's shell, whatever init.el enables: macOS's own, apt's sqlite3,
dnf's sqlite; checked."
  (dolist (os '("macos" "apt" "dnf"))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run os (+test-tools-script--init ":lang emacs-lisp") "DRY_RUN=1")))
      (should (equal (list os status (unless (eql status 0) output)) (list os 0 nil)))
      (should (string-match-p "^  [✔✖] sqlite3 +SQLite's shell" output))
      (pcase os
        ("apt" (should (string-match-p "apt-get install .*\\_<sqlite3\\_>" output)))
        ("dnf" (should (string-match-p "dnf install -y -q .*\\_<sqlite\\_>" output)))
        ("macos" (should-not (string-match-p "brew install .*sqlite" output)))))))

(ert-deftest tools-script/telega-s-server-last ()
  "telega's server (scripts/telega.sh), whatever init.el enables: its own
step, the last, after npm (which fetches TDLib) and the rest; checked with
the others."
  (dolist (os '("macos" "apt" "dnf"))
    (let ((output (cdr (+test-tools-script--run os (+test-tools-script--init ":lang emacs-lisp") "DRY_RUN=1"))))
      (should (string-match-p "^==> Telegram's server (TDLib [0-9.]+ prebuilt, telega [0-9a-f]\\{12\\})$" output))
      (should (string-match-p "^  \\$ npm install --prefix .* --ignore-scripts prebuilt-tdlib@[0-9]+\\.[0-9]+\\.[0-9]+$" output))
      (should (< (string-search "==> npm" output) (string-search "==> Telegram's server" output)
                 (string-search "==> Checking" output)))
      (should (string-match-p "^  ✖ telega-server .* missing$" output)))))

;; ====== CHECK ======

(ert-deftest tools-script/macos-upgrades-outdated-dependencies ()
  "Homebrew: a tool up to date whose installed dependency is outdated (git-delta
and its libgit2, left behind by llhttp's upgrade): the dependency upgraded,
first, said to be one; a dependency that's a tool itself (node) upgraded
once, as itself."
  (let ((bin (+test-tools-script--fake-bin
              '("git" "ripgrep" "fd" "fontconfig" "git-delta" "imagemagick" "node" "coreutils"
                "uv" "shellcheck" "shfmt" "tidy-html5" "libgit2" "llhttp")
              '("libgit2" "node")
              '("libgit2" "llhttp" "node"))))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":" (getenv "PATH")))))
      (should (= status 0))
      (let ((calls (+test-tools-script--calls bin)))
        ;; Asked about the installed tools' dependencies, formulae only. Not
        ;; --installed: it leaves the outdated ones out.
        (should (seq-some (lambda (call) (string-match-p "^brew deps --union --formula .*git-delta" call)) calls))
        (should-not (seq-some (lambda (call) (string-match-p "^brew deps .*--installed" call)) calls))
        (should (member "brew upgrade libgit2" calls))
        ;; Up to date: left.
        (should-not (member "brew upgrade llhttp" calls))
        (should (= (seq-count (lambda (call) (equal call "brew upgrade node")) calls) 1))
        ;; Before the tools.
        (should (< (seq-position calls "brew upgrade libgit2") (seq-position calls "brew upgrade node"))))
      (should (string-match-p "✔ libgit2 +upgraded (a dependency)" output))
      (should (string-match-p "✔ node +upgraded$" output)))))

(ert-deftest tools-script/check-finds-a-broken-tool ()
  "--check: a tool there whose shared library is gone (Homebrew upgraded it,
not what was built against it): broken (✖), what's missing said, how to
mend it after the checks; counted apart from the missing ones. macOS's
otool -L, Linux's ldd: read, the tool never run."
  (dolist (os '("macos" "apt"))
    (let ((bin (+test-tools-script--fake-bin)))
      (+test-tools-script--fake-linker bin)
      (pcase-let ((`(,status . ,output)
                   (+test-tools-script--run os (+test-tools-script--init +test-tools-script--small)
                                            (concat "PATH=" bin ":/usr/bin:/bin") "--check")))
        (should (= status 0))
        (should (string-match-p
                 (if (equal os "macos")
                     "^  ✖ git .* broken: libgit2\\.1\\.9\\.dylib (git's) missing$"
                   "^  ✖ git .* broken: libgit2\\.so\\.1\\.9 missing$")
                 output))
        (should-not (string-match-p "^  ✔ git " output))
        (should (string-match-p "==> Broken tools" output))
        (should (string-match-p (if (equal os "macos") "brew reinstall FORMULA" "reinstall their packages") output))
        (should (string-match-p "==> ⚠ [0-9]+ of [0-9]+ tools missing, 1 broken (see above)\\'" (string-trim output)))))))

(ert-deftest tools-script/check-only-checks ()
  "--check: nothing installed; each tool that applies, there (✔) or missing
(✖), each once; how many are missing, last."
  (let ((bin (+test-tools-script--fake-bin)))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":/usr/bin:/bin") "--check")))
      (should (= status 0))
      ;; Only questions: Homebrew's packages, npm's global modules.
      (should-not (seq-remove (lambda (call) (string-match-p "^\\(brew \\(list\\|outdated\\)\\|npm root -g\\)" call))
                              (+test-tools-script--calls bin)))
      (should (string-match-p "^  ✔ git " output))
      (should (string-match-p "^  ✖ basedpyright .* missing$" output))
      (should (string-match-p "==> ⚠ [0-9]+ of [0-9]+ tools missing (see above)\\'" (string-trim output)))
      (with-temp-buffer
        (insert output)
        (should (= (how-many "^  [✔✖] npm " (point-min) (point-max)) 1))))))

(ert-deftest tools-script/your-agent-s-adapter ()
  "Your agent's adapter, config.el's (claude-code: claude-agent-acp), and
those of the others you use; .local/init.el's values win; AGENTS names others
instead (codex, gemini-cli: each its own installer), none
with nothing; one it has no row for, said."
  ;; Failed under the full unit run's load once (doom-17r2), the run with
  ;; config.el naming Codex installing neither adapter, why unknown: the
  ;; test kept neither the script's status nor its output. Now a run that
  ;; fails, or installs others, puts both in the log.
  (cl-flet ((installs (expected &rest env)
              "The output of a dry run with ENV, after checking it ended
well and installed the EXPECTED adapters (claude, codex, gemini)."
              (pcase-let* ((`(,status . ,output)
                            (apply #'+test-tools-script--run "macos"
                                   (+test-tools-script--init +test-tools-script--small)
                                   "DRY_RUN=1" env))
                           (found (seq-filter
                                   #'identity
                                   (list (and (string-match-p "claude-agent-acp@" output) 'claude)
                                         (and (string-match-p "codex-acp@" output) 'codex)
                                         (and (string-match-p "brew install .*gemini-cli\\|brew install gemini-cli"
                                                              output)
                                              'gemini)))))
                (should (equal (list env status found
                                     (unless (and (eql status 0) (equal found expected)) output))
                               (list env 0 expected nil)))
                output)))
    ;; This config's: Claude Code. A copy: yours has your .local/ beside it.
    (let* ((folder (make-temp-file (+test-tmp-file "tools-script/config-") t))
           (config (expand-file-name "config.el" folder))
           (local (expand-file-name ".local/init.el" folder))
           (env (concat "CONFIG_EL=" config)))
      (copy-file (expand-file-name "config.el" +test-root) config)
      (installs '(claude) env)
      ;; .local/init.el: others beside it, another in its place, none.
      (make-directory (file-name-directory local))
      (pcase-dolist (`(,text . ,expected)
                     '(("(setq user-full-name \"Jo\")\n" claude)
                       (";; (setq +my/more-agents '(codex))\n" claude)
                       ("(setq +my/more-agents '(codex))\n" claude codex)
                       ("(setq +my/more-agents '(codex gemini-cli))\n" claude codex gemini)
                       ("(setq agent-shell-preferred-agent-config 'codex)\n" codex)
                       ("(setq agent-shell-preferred-agent-config nil)\n")))
        (with-temp-file local (insert text))
        (installs expected env))
      ;; AGENTS wins over it.
      (with-temp-file local (insert "(setq +my/more-agents '(codex))\n"))
      (installs '(gemini) env "AGENTS=gemini-cli"))
    ;; Another config.el's: Codex.
    (let ((config (make-temp-file (+test-tmp-file "tools-script/config-") nil ".el")))
      (with-temp-file config (insert "(setq agent-shell-preferred-agent-config 'codex)\n"))
      (installs '(codex) (concat "CONFIG_EL=" config))
      (with-temp-file config (insert "(setq agent-shell-preferred-agent-config nil)\n"))
      (installs nil (concat "CONFIG_EL=" config)))
    ;; AGENTS: those.
    (should (string-match-p "agent kiro: no row in TOOLS"
                            (installs '(codex gemini) "AGENTS=codex gemini-cli kiro")))
    (installs nil "AGENTS=")))

(ert-deftest tools-script/mathjax-for-agent-ui-s-formulas ()
  "MathJax (Agent UI's math): installed by npm, everywhere; checked as a
global npm package (no command), in npm's global modules."
  (let ((bin (+test-tools-script--fake-bin))
        (modules (file-name-as-directory (make-temp-file (+test-tmp-file "tools-script/modules-") t))))
    ;; npm root -g: this folder.
    (with-temp-file (expand-file-name "npm" bin)
      (insert "#!/bin/sh
echo \"npm $*\" >> \"$(dirname \"$0\")/calls.log\"
"
              "[ \"$1\" = root ] && echo " (shell-quote-argument (directory-file-name modules)) "
exit 0
"))
    (set-file-modes (expand-file-name "npm" bin) #o755)
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":/usr/bin:/bin"))))
      (should (= status 0))
      (should (seq-some (lambda (call) (string-match-p "^npm install -g .*mathjax-full@latest" call))
                        (+test-tools-script--calls bin)))
      (should (string-match-p "^  ✖ node:mathjax-full .*math\\.el) missing$" output)))
    (make-directory (expand-file-name "mathjax-full" modules))
    (pcase-let ((`(,_ . ,output)
                 (+test-tools-script--run "apt" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":/usr/bin:/bin") "--check")))
      (should (string-match-p "^  ✔ node:mathjax-full " output)))))

(ert-deftest tools-script/mmdc-for-mermaid-and-its-browser ()
  "mmdc (Mermaid's diagrams): installed by npm, everywhere, then its headless
Chrome by mermaid-cli's own puppeteer (npm 11 runs no install script that
isn't allowed); checked as a command."
  (let ((bin (+test-tools-script--fake-bin))
        (modules (file-name-as-directory (make-temp-file (+test-tmp-file "tools-script/modules-") t))))
    (with-temp-file (expand-file-name "npm" bin)
      (insert "#!/bin/sh
echo \"npm $*\" >> \"$(dirname \"$0\")/calls.log\"
"
              "[ \"$1\" = root ] && echo " (shell-quote-argument (directory-file-name modules)) "
exit 0
"))
    (set-file-modes (expand-file-name "npm" bin) #o755)
    ;; mermaid-cli's puppeteer, there once npm installed it.
    (let ((puppeteer (expand-file-name "@mermaid-js/mermaid-cli/node_modules/.bin/puppeteer" modules)))
      (make-directory (file-name-directory puppeteer) t)
      (with-temp-file puppeteer
        (insert "#!/bin/sh\necho \"puppeteer $*\" >> " (shell-quote-argument (expand-file-name "calls.log" bin)) "\n"))
      (set-file-modes puppeteer #o755))
    (pcase-let ((`(,status . ,output)
                 (+test-tools-script--run "macos" (+test-tools-script--init +test-tools-script--small)
                                          (concat "PATH=" bin ":/usr/bin:/bin"))))
      (should (= status 0))
      (let ((calls (+test-tools-script--calls bin)))
        (should (seq-some (lambda (call) (string-match-p "^npm install -g .*@mermaid-js/mermaid-cli@latest" call))
                          calls))
        ;; The browser after the package.
        (should (< (seq-position calls "npm install" (lambda (call prefix) (string-prefix-p prefix call)))
                   (seq-position calls "puppeteer browsers install chrome-headless-shell"))))
      (should (string-match-p "^  ✔ mmdc's browser" output))
      (should (string-match-p "^  ✖ mmdc .*config/mermaid\\.el) missing$" output)))
    ;; Linux's: the same (dry: no system installer runs); on ARM, where
    ;; Chrome's headless shell has no build, the system's chromium. The
    ;; download's cache: none (a dry run, a cache elsewhere: on apt, finding
    ;; its libraries' list there failed, and the script ended, exit 1,
    ;; saying nothing), or one listing them (apt: installed).
    (dolist (os '("apt" "dnf"))
      (pcase-let ((`(,status . ,output)
                   (+test-tools-script--run os (+test-tools-script--init +test-tools-script--small)
                                            (concat "PATH=" bin ":/usr/bin:/bin") "DRY_RUN=1" "ARCH=x86_64"
                                            (concat "PUPPETEER_CACHE_DIR="
                                                    (make-temp-file (+test-tmp-file "tools-script/no-cache-") t)))))
        (should (= status 0))
        (should (string-match-p "\\$ npm install -g .*@mermaid-js/mermaid-cli@latest" output))
        (should (string-match-p "\\$ .*/puppeteer browsers install chrome-headless-shell" output))
        ;; unzip first (puppeteer unzips Chrome with it), with the system's packages.
        (should (string-match-p (format "\\$ \\(sudo \\)?%s install -y -q .*\\_<unzip\\_>"
                                        (if (equal os "apt") "apt-get" "dnf"))
                                output))
        (should-not (+test-tools-script--names-p "chromium" output))
        (should-not (+test-tools-script--names-p "satisfy" output))
        ;; Checked to the end.
        (should (string-search "==> Checking" output)))
      (let ((cache (make-temp-file (+test-tmp-file "tools-script/cache-") t)))
        (make-directory (expand-file-name "chrome-headless-shell/linux-131/chrome-headless-shell-linux64" cache) t)
        (with-temp-file (expand-file-name "chrome-headless-shell/linux-131/chrome-headless-shell-linux64/deb.deps"
                                          cache)
          (insert "libnss3\nlibgbm1\n"))
        (pcase-let ((`(,status . ,output)
                     (+test-tools-script--run os (+test-tools-script--init +test-tools-script--small)
                                              (concat "PATH=" bin ":/usr/bin:/bin") "DRY_RUN=1" "ARCH=x86_64"
                                              (concat "PUPPETEER_CACHE_DIR=" cache))))
          (should (= status 0))
          (if (equal os "apt")
              (progn
                (should (string-match-p "\\$ \\(sudo \\)?apt-get satisfy -y -q --no-install-recommends libnss3,libgbm1$"
                                        output))
                (should (string-search "✔ mmdc's browser's libraries" output)))
            (should-not (+test-tools-script--names-p "satisfy" output)))))
      (pcase-let ((`(,status . ,output)
                   (+test-tools-script--run os (+test-tools-script--init +test-tools-script--small)
                                            (concat "PATH=" bin ":/usr/bin:/bin") "DRY_RUN=1" "ARCH=aarch64")))
        (should (= status 0))
        (should (string-match-p (format "\\$ \\(sudo \\)?%s install -y -q chromium$"
                                        (if (equal os "apt") "apt-get" "dnf"))
                                output))
        (should (string-search "✔ mmdc's browser: chromium" output))
        (should-not (string-search "puppeteer browsers install" output))))))

(ert-deftest tools-script/plain-without-a-terminal ()
  "Output to a file or a pipe (a log, these tests): no colour codes."
  (pcase-let ((`(,_ . ,output)
               (+test-tools-script--run "macos" (expand-file-name "init.el" +test-root) "DRY_RUN=1")))
    (should-not (string-search "\e[" output))))

(ert-deftest tools-script/bad-arguments ()
  (pcase-let ((`(,status . ,output)
               (+test-tools-script--run "macos" (+test-tools-script--init ":lang emacs-lisp") "--nope")))
    (should (= status 2))
    (should (string-search "✖ usage:" output))))
