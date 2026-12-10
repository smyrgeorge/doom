;;; tests/unit/test-telega-script.el -*- lexical-binding: t; -*-
;; scripts/telega.sh: telega's server, offline. Fake npm (prebuilt-tdlib's
;; package: its library for this system, its package.json naming TDLib's
;; commit), fake curl (a header's or telega's download: the URL written in
;; the file) and fake git (Doom's copy of telega at a commit the test says);
;; a fake telega server/ whose Makefile "builds" a telega-server printing a
;; version. Into a TELEGA_DIR of the test's: Doom's is never touched. The
;; script run is a copy, its pinned sha256 the fake library's: the real one
;; has no way to skip its check.

(defconst +test-telega-script--script (expand-file-name "scripts/telega.sh" +test-root))

(defconst +test-telega-script--pin
  (with-temp-buffer
    (insert-file-contents (expand-file-name "packages.el" +test-root))
    (re-search-forward "^(package! telega :pin \"\\([0-9a-f]\\{40\\}\\)\")")
    (match-string 1))
  "telega's pin in packages.el.")

(defconst +test-telega-script--commit "c8828d50f5eac2fc7089ce1089d7ce9095c61b5e"
  "The TDLib commit the fake prebuilt-tdlib names.")

(defun +test-telega-script--pinned (name)
  "The script's pin NAME (TELEGA_TDLIB, PREBUILT_TDLIB): its value."
  (with-temp-buffer
    (insert-file-contents +test-telega-script--script)
    (re-search-forward (format "^%s=\\([0-9.]+\\)$" name))
    (match-string 1)))

(defconst +test-telega-script--tdlib (+test-telega-script--pinned "TELEGA_TDLIB")
  "TDLib's version, the script's pin.")

(defconst +test-telega-script--release (+test-telega-script--pinned "PREBUILT_TDLIB")
  "prebuilt-tdlib's release, the script's pin.")

(defconst +test-telega-script--builds
  '("darwin-arm64" "darwin-x64" "linux-x64-glibc" "linux-arm64-glibc")
  "prebuilt-tdlib's builds the script installs.")

(defconst +test-telega-script--sha256 (secure-hash 'sha256 "lib\n")
  "The fake library's sha256 (its text: lib).")

(defun +test-telega-script--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(defun +test-telega-script--setup ()
  "A fake system: (:bin DIR :local DOOMLOCALDIR :telega TELEGA_DIR :script
the script's copy)."
  (let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "telega-script/run-") t)))
         (bin (expand-file-name "bin/" root))
         (local (expand-file-name "local/" root)))
    (+test-telega-script--write
     (expand-file-name "npm" bin)
     (concat "#!/bin/sh
echo \"npm $*\" >> \"$(dirname \"$0\")/calls.log\"
[ -n \"$FAKE_NPM_EMPTY\" ] && exit 0
prefix=; while [ $# -gt 0 ]; do [ \"$1\" = --prefix ] && prefix=$2; shift; done
mkdir -p \"$prefix/node_modules/@prebuilt-tdlib/darwin-arm64\" \"$prefix/node_modules/@prebuilt-tdlib/linux-x64-glibc\" \"$prefix/node_modules/prebuilt-tdlib\"
echo \"${FAKE_NPM_LIB:-lib}\" > \"$prefix/node_modules/@prebuilt-tdlib/darwin-arm64/libtdjson.dylib\"
echo \"${FAKE_NPM_LIB:-lib}\" > \"$prefix/node_modules/@prebuilt-tdlib/linux-x64-glibc/libtdjson.so\"
printf '{\\n  \"name\": \"prebuilt-tdlib\",\\n  \"version\": \"" +test-telega-script--release "\",\\n  \"tdlib\": {\\n    \"commit\": \"" +test-telega-script--commit "\",\\n    \"version\": \"%s\"\\n  }\\n}\\n' \"${FAKE_NPM_TDLIB:-" +test-telega-script--tdlib "}\" > \"$prefix/node_modules/prebuilt-tdlib/package.json\"
")
     #o755)
    (+test-telega-script--write
     (expand-file-name "curl" bin)
     "#!/bin/sh
echo \"curl $*\" >> \"$(dirname \"$0\")/calls.log\"
out=; url=; while [ $# -gt 0 ]; do case \"$1\" in -o) out=$2; shift ;; http*) url=$1 ;; esac; shift; done
echo \"/* $url */\" > \"$out\"
"
     #o755)
    (+test-telega-script--write
     (expand-file-name "git" bin)
     "#!/bin/sh
echo \"git $*\" >> \"$(dirname \"$0\")/calls.log\"
echo \"$FAKE_TELEGA_HEAD\"
"
     #o755)
    ;; Doom's copy of telega: its server/, whose Makefile "builds" telega-server.
    (+test-telega-script--write
     (expand-file-name "straight/build-31.1/telega/server/Makefile" local)
     "install:
\tmkdir -p $(INSTALL_PREFIX)
\tprintf '#!/bin/sh\\necho \"Version 1.2.2, with zlib\"\\n' > $(INSTALL_PREFIX)/telega-server
\tchmod +x $(INSTALL_PREFIX)/telega-server
\techo $(LIBS_PREFIX) > $(INSTALL_PREFIX)/built-with
")
    (make-directory (expand-file-name "straight/repos/telega.el/" local) t)
    ;; The script, os.sh and ui.sh, packages.el (telega's pin): the script's
    ;; pinned sha256, each build's, the fake library's.
    (let ((repo (expand-file-name "repo/" root)))
      (dolist (file '("scripts/os.sh" "scripts/ui.sh" "packages.el"))
        (make-directory (file-name-directory (expand-file-name file repo)) t)
        (copy-file (expand-file-name file +test-root) (expand-file-name file repo)))
      (+test-telega-script--write
       (expand-file-name "scripts/telega.sh" repo)
       (with-temp-buffer
         (insert-file-contents +test-telega-script--script)
         (re-search-forward "^TDJSON_SHA256=\"\n\\(\\(?:[a-z0-9-]+ +[0-9a-f]\\{64\\}\n\\)+\\)\"$")
         (replace-match (mapconcat (lambda (build) (format "%s %s\n" build +test-telega-script--sha256))
                                   +test-telega-script--builds "")
                        t t nil 1)
         (buffer-string))
       #o755)
      (list :bin bin :local local :telega (expand-file-name "telega/" root)
            :script (expand-file-name "scripts/telega.sh" repo)))))

(defun +test-telega-script--run (setup &rest args)
  "Run scripts/telega.sh on SETUP (`+test-telega-script--setup'), macOS on
arm64 unless ARGS say: ARGS' VAR=value strings added to its environment,
the others its arguments. (STATUS . OUTPUT)."
  (let* ((env (seq-filter (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args))
         (arguments (seq-remove (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args)))
    (with-temp-buffer
      (let* ((process-environment
              (append env
                      (list (concat "PATH=" (plist-get setup :bin) ":" (getenv "PATH"))
                            (concat "DOOMLOCALDIR=" (plist-get setup :local))
                            (concat "TELEGA_DIR=" (plist-get setup :telega))
                            "OS=macos" "ARCH=arm64"
                            (concat "FAKE_TELEGA_HEAD=" +test-telega-script--pin)
                            "DRY_RUN" "FAKE_NPM_EMPTY" "FAKE_NPM_LIB" "FAKE_NPM_TDLIB")
                      process-environment))
             (status (apply #'call-process "bash" nil t nil (plist-get setup :script) arguments)))
        (cons status (buffer-string))))))

(defun +test-telega-script--calls (setup)
  (let ((log (expand-file-name "calls.log" (plist-get setup :bin))))
    (prog1 (and (file-exists-p log)
                (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))
      (when (file-exists-p log) (delete-file log)))))

(defun +test-telega-script--file (setup name)
  "NAME in SETUP's TELEGA_DIR: its text, or nil."
  (let ((file (expand-file-name name (plist-get setup :telega))))
    (and (file-exists-p file)
         (with-temp-buffer (insert-file-contents file) (buffer-string)))))

;; ====== INSTALLING ======

(ert-deftest telega-script/installs-tdlib-prebuilt-and-builds-telega-server ()
  "prebuilt-tdlib at its exact release, no install script run; its library
(its sha256 the pinned one), TDLib's two headers at its commit and the export
header in tdlib/; telega-server built against it from Doom's copy of telega;
VERSION says what."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup)))
      (should (equal (list status (unless (eql status 0) output)) '(0 nil)))
      (let ((calls (+test-telega-script--calls setup)))
        (should (seq-find (lambda (call)
                            (string-match-p (concat "^npm install --prefix .* --ignore-scripts prebuilt-tdlib@"
                                                    (regexp-quote +test-telega-script--release) "$")
                                            call))
                          calls))
        (dolist (header '("td_json_client.h" "td_log.h"))
          (should (member (format "curl -fsSL -o %s/tdlib/include/td/telegram/%s https://raw.githubusercontent.com/tdlib/td/%s/td/telegram/%s"
                                  (directory-file-name (plist-get setup :telega)) header +test-telega-script--commit header)
                          calls))))
      (should (+test-telega-script--file setup "tdlib/lib/libtdjson.dylib"))
      (should (string-search "#define TDJSON_EXPORT __attribute__((visibility(\"default\")))"
                             (+test-telega-script--file setup "tdlib/include/td/telegram/tdjson_export.h")))
      (should (equal (string-trim (+test-telega-script--file setup "built-with"))
                     (concat (plist-get setup :telega) "tdlib")))
      (should (equal (+test-telega-script--file setup "VERSION")
                     (format "tdlib %s %s\ntelega %s\n" +test-telega-script--tdlib
                             +test-telega-script--commit +test-telega-script--pin)))
      (should (string-match-p (format "✔ TDLib %s +prebuilt-tdlib %s (darwin-arm64, its sha256 checked), c8828d50f5ea"
                                      (regexp-quote +test-telega-script--tdlib)
                                      (regexp-quote +test-telega-script--release))
                              output))
      (should (string-match-p "✔ telega-server 1\\.2\\.2 +built against it" output)))))

(ert-deftest telega-script/nothing-to-do-at-these-versions ()
  "Run again: nothing fetched nor built, said."
  (let ((setup (+test-telega-script--setup)))
    (+test-telega-script--run setup)
    (+test-telega-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup)))
      (should (= status 0))
      (should (string-search "✔ telega-server                  there, at these versions" output))
      (should-not (+test-telega-script--calls setup)))))

(ert-deftest telega-script/again-when-telega-s-pin-or-tdlib-moves ()
  "Built for another telega, or another TDLib: all again."
  (let ((setup (+test-telega-script--setup)))
    (+test-telega-script--run setup)
    (dolist (version (list (format "tdlib %s x\ntelega %s\n" +test-telega-script--tdlib (make-string 40 ?a))
                           (format "tdlib 1.8.66 x\ntelega %s\n" +test-telega-script--pin)))
      (+test-telega-script--calls setup)
      (write-region version nil (expand-file-name "VERSION" (plist-get setup :telega)) nil 'silent)
      (should (= (car (+test-telega-script--run setup)) 0))
      (should (seq-find (lambda (call) (string-prefix-p "npm install" call)) (+test-telega-script--calls setup)))
      (should (string-search (concat "telega " +test-telega-script--pin)
                             (+test-telega-script--file setup "VERSION"))))))

(ert-deftest telega-script/downloads-telega-when-doom-s-isn-t-at-the-pin ()
  "Doom's copy of telega at another commit (doom sync not run since the pin
moved): telega's sources downloaded at the pin instead."
  (let ((setup (+test-telega-script--setup)))
    (let ((output (cdr (+test-telega-script--run setup "DRY_RUN=1" (concat "FAKE_TELEGA_HEAD=" (make-string 40 ?b))))))
      (should (string-match-p (format "\\$ curl -fsSL -o .*/telega\\.tar\\.gz https://codeload\\.github\\.com/zevlg/telega\\.el/tar\\.gz/%s$"
                                      +test-telega-script--pin)
                              output))
      (should-not (string-search "$ cp -RL" output)))
    (let ((output (cdr (+test-telega-script--run setup "DRY_RUN=1"))))
      (should (string-match-p "\\$ cp -RL .*/straight/build-31\\.1/telega/server " output))
      (should-not (string-search "codeload.github.com" output)))))

(ert-deftest telega-script/each-system-its-build ()
  "Linux: prebuilt-tdlib's glibc build, a .so; a system it has none for:
said, with Docker the way."
  (let ((setup (+test-telega-script--setup)))
    (dolist (os '("apt" "dnf"))
      (let ((output (cdr (+test-telega-script--run setup "DRY_RUN=1" (concat "OS=" os) "ARCH=x86_64"))))
        (should (string-match-p "@prebuilt-tdlib/linux-x64-glibc/libtdjson\\.so " output)))
      (let ((output (cdr (+test-telega-script--run setup "DRY_RUN=1" (concat "OS=" os) "ARCH=aarch64"))))
        (should (string-search "@prebuilt-tdlib/linux-arm64-glibc/libtdjson.so " output))))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "ARCH=ppc")))
      (should (= status 1))
      (should (string-search "prebuilt-tdlib has no build for macos on ppc: telega-use-docker" output)))))

(ert-deftest telega-script/npm-giving-nothing-ends-it ()
  "npm installed no library for this system: said, exit 1, nothing
downloaded nor built."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "FAKE_NPM_EMPTY=1")))
      (should (= status 1))
      (should (string-search (format "✖ prebuilt-tdlib %s: no libtdjson.dylib for darwin-arm64"
                                     +test-telega-script--release)
                             output))
      (should-not (seq-find (lambda (call) (string-prefix-p "curl" call)) (+test-telega-script--calls setup)))
      (should-not (+test-telega-script--file setup "VERSION")))))

(ert-deftest telega-script/pins-each-build-s-sha256 ()
  "The script's pin: TDLib's version, prebuilt-tdlib's exact release (not a
td-X.Y.Z tag, which its publisher can move), and a sha256 for each build it
installs, none missing."
  (should (string-match-p "\\`[0-9]+\\.[0-9]+\\.[0-9]+\\'" +test-telega-script--tdlib))
  (should (string-match-p "\\`[0-9]+\\.[0-9]+\\.[0-9]+\\'" +test-telega-script--release))
  (let ((script (with-temp-buffer (insert-file-contents +test-telega-script--script) (buffer-string))))
    (should (string-search "--ignore-scripts \"prebuilt-tdlib@$PREBUILT_TDLIB\"" script))
    (dolist (build +test-telega-script--builds)
      (should (string-search (format "PLATFORM=%s " build) script))
      (should (string-match-p (format "^%s +[0-9a-f]\\{64\\}$" (regexp-quote build)) script)))
    ;; Each build's its own.
    (should (= (length (delete-dups
                        (mapcar (lambda (build)
                                  (string-match (format "^%s +\\([0-9a-f]\\{64\\}\\)$" (regexp-quote build)) script)
                                  (match-string 1 script))
                                +test-telega-script--builds)))
               (length +test-telega-script--builds)))))

(ert-deftest telega-script/another-library-refused ()
  "npm gave a library whose sha256 isn't the pinned one: refused, exit 1,
nothing installed, downloaded nor built; what was there left as it was."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "FAKE_NPM_LIB=changed")))
      (should (= status 1))
      (should (string-search (format "✖ prebuilt-tdlib %s: its libtdjson.dylib for darwin-arm64 has sha256 %s, not the one pinned (%s): refused, nothing installed"
                                     +test-telega-script--release (secure-hash 'sha256 "changed\n")
                                     +test-telega-script--sha256)
                             output))
      (should-not (seq-find (lambda (call) (string-prefix-p "curl" call)) (+test-telega-script--calls setup)))
      (should-not (+test-telega-script--file setup "tdlib/lib/libtdjson.dylib"))
      (should-not (+test-telega-script--file setup "telega-server"))
      (should-not (+test-telega-script--file setup "VERSION")))
    ;; Installed, then an update (another telega) given another library.
    (should (= (car (+test-telega-script--run setup)) 0))
    (write-region (format "tdlib %s x\ntelega %s\n" +test-telega-script--tdlib (make-string 40 ?a))
                  nil (expand-file-name "VERSION" (plist-get setup :telega)) nil 'silent)
    (should (= (car (+test-telega-script--run setup "FAKE_NPM_LIB=changed")) 1))
    (should (equal (+test-telega-script--file setup "tdlib/lib/libtdjson.dylib") "lib\n"))
    (should (string-search (make-string 40 ?a) (+test-telega-script--file setup "VERSION")))))

(ert-deftest telega-script/another-tdlib-refused ()
  "prebuilt-tdlib's release is of another TDLib than the pin's (the pin moved
by half): refused, nothing installed."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "FAKE_NPM_TDLIB=1.8.66")))
      (should (= status 1))
      (should (string-search (format "✖ prebuilt-tdlib %s: TDLib 1.8.66, not %s (the pin in scripts/telega.sh)"
                                     +test-telega-script--release +test-telega-script--tdlib)
                             output))
      (should-not (+test-telega-script--file setup "tdlib/lib/libtdjson.dylib")))))

(ert-deftest telega-script/dry-run-runs-nothing ()
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "DRY_RUN=1")))
      (should (= status 0))
      (should (string-search "$ npm install --prefix" output))
      (should (string-search (concat "$ check libtdjson.dylib's sha256: " +test-telega-script--sha256) output))
      ;; Only a question: which commit Doom's copy of telega is at.
      (should-not (seq-remove (lambda (call) (string-match-p "^git -C .* rev-parse HEAD$" call))
                              (+test-telega-script--calls setup)))
      (should-not (file-exists-p (plist-get setup :telega))))))

;; ====== CHECKING ======

(ert-deftest telega-script/check ()
  "--check: missing (exit 1), there (exit 0), built for an older pin (exit 1);
a line as tools.sh's, nothing fetched."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "--check")))
      (should (= status 1))
      (should (string-match-p "^  ✖ telega-server .*(run scripts/telega\\.sh) missing$" output)))
    (+test-telega-script--run setup)
    (+test-telega-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "--check")))
      (should (= status 0))
      (should (string-match-p (format "^  ✔ telega-server +Telegram's server: TDLib %s prebuilt"
                                      (regexp-quote +test-telega-script--tdlib))
                              output)))
    (write-region "tdlib 1.8.66 x\ntelega 0000\n" nil (expand-file-name "VERSION" (plist-get setup :telega)) nil 'silent)
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "--check")))
      (should (= status 1))
      (should (string-search "built for TDLib 1.8.66" output))
      (should (string-match-p "outdated$" output)))
    (should-not (+test-telega-script--calls setup))))

(ert-deftest telega-script/check-says-a-changed-library ()
  "--check: built at these versions, its library changed since (its sha256
not the pinned one): said, exit 1; a run installs it again."
  (let* ((setup (+test-telega-script--setup))
         (lib (expand-file-name "tdlib/lib/libtdjson.dylib" (plist-get setup :telega))))
    (+test-telega-script--run setup)
    (+test-telega-script--calls setup)
    (write-region "changed\n" nil lib nil 'silent)
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "--check")))
      (should (= status 1))
      (should (string-match-p (format "^  ✖ telega-server .*: its libtdjson\\.dylib (sha256 %s) isn't prebuilt-tdlib %s's (run scripts/telega\\.sh) sha256 mismatch$"
                                      (substring (secure-hash 'sha256 "changed\n") 0 12)
                                      (regexp-quote +test-telega-script--release))
                              output)))
    (should-not (+test-telega-script--calls setup))
    (should (= (car (+test-telega-script--run setup)) 0))
    (should (seq-find (lambda (call) (string-prefix-p "npm install" call)) (+test-telega-script--calls setup)))
    (should (equal (+test-telega-script--file setup "tdlib/lib/libtdjson.dylib") "lib\n"))
    (should (= (car (+test-telega-script--run setup "--check")) 0))))
