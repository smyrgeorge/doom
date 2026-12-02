;;; tests/unit/test-telega-script.el -*- lexical-binding: t; -*-
;; scripts/telega.sh: telega's server, offline. Fake npm (prebuilt-tdlib's
;; package: its library for this system, its package.json naming TDLib's
;; commit), fake curl (a header's or telega's download: the URL written in
;; the file) and fake git (Doom's copy of telega at a commit the test says);
;; a fake telega server/ whose Makefile "builds" a telega-server printing a
;; version. Into a TELEGA_DIR of the test's: Doom's is never touched.

(defconst +test-telega-script--script (expand-file-name "scripts/telega.sh" +test-root))

(defconst +test-telega-script--pin
  (with-temp-buffer
    (insert-file-contents (expand-file-name "packages.el" +test-root))
    (re-search-forward "^(package! telega :pin \"\\([0-9a-f]\\{40\\}\\)\")")
    (match-string 1))
  "telega's pin in packages.el.")

(defconst +test-telega-script--commit "c8828d50f5eac2fc7089ce1089d7ce9095c61b5e"
  "The TDLib commit the fake prebuilt-tdlib names.")

(defun +test-telega-script--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(defun +test-telega-script--setup ()
  "A fake system: (:bin DIR :local DOOMLOCALDIR :telega TELEGA_DIR)."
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
echo lib > \"$prefix/node_modules/@prebuilt-tdlib/darwin-arm64/libtdjson.dylib\"
echo lib > \"$prefix/node_modules/@prebuilt-tdlib/linux-x64-glibc/libtdjson.so\"
printf '{\\n  \"name\": \"prebuilt-tdlib\",\\n  \"tdlib\": {\\n    \"commit\": \"" +test-telega-script--commit "\",\\n    \"version\": \"1.8.70\"\\n  }\\n}\\n' > \"$prefix/node_modules/prebuilt-tdlib/package.json\"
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
    (list :bin bin :local local :telega (expand-file-name "telega/" root))))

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
                            "DRY_RUN" "TELEGA_TDLIB" "FAKE_NPM_EMPTY")
                      process-environment))
             (status (apply #'call-process "bash" nil t nil +test-telega-script--script arguments)))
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
  "prebuilt-tdlib at its version; its library, TDLib's two headers at its
commit and the export header in tdlib/; telega-server built against it from
Doom's copy of telega; VERSION says what."
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup)))
      (should (equal (list status (unless (eql status 0) output)) '(0 nil)))
      (let ((calls (+test-telega-script--calls setup)))
        (should (seq-find (lambda (call) (string-match-p "^npm install --prefix .* prebuilt-tdlib@td-1\\.8\\.70$" call)) calls))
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
                     (format "tdlib 1.8.70 %s\ntelega %s\n" +test-telega-script--commit +test-telega-script--pin)))
      (should (string-match-p "✔ TDLib 1\\.8\\.70 +prebuilt (darwin-arm64), c8828d50f5ea" output))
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
    (dolist (version (list (format "tdlib 1.8.70 x\ntelega %s\n" (make-string 40 ?a))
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
      (should (string-search "✖ prebuilt-tdlib 1.8.70: no libtdjson.dylib for darwin-arm64" output))
      (should-not (seq-find (lambda (call) (string-prefix-p "curl" call)) (+test-telega-script--calls setup)))
      (should-not (+test-telega-script--file setup "VERSION")))))

(ert-deftest telega-script/dry-run-runs-nothing ()
  (let ((setup (+test-telega-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "DRY_RUN=1")))
      (should (= status 0))
      (should (string-search "$ npm install --prefix" output))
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
      (should (string-match-p "^  ✔ telega-server +Telegram's server: TDLib 1\\.8\\.70 prebuilt" output)))
    (write-region "tdlib 1.8.66 x\ntelega 0000\n" nil (expand-file-name "VERSION" (plist-get setup :telega)) nil 'silent)
    (pcase-let ((`(,status . ,output) (+test-telega-script--run setup "--check")))
      (should (= status 1))
      (should (string-search "built for TDLib 1.8.66" output))
      (should (string-match-p "outdated$" output)))
    (should-not (+test-telega-script--calls setup))))
