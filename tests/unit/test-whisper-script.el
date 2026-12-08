;;; tests/unit/test-whisper-script.el -*- lexical-binding: t; -*-
;; scripts/whisper.sh: whisper.cpp and its models, offline. Fake git (a
;; clone: whisper.cpp's download script, a fake one, and its sample), fake
;; cmake (its build: a whisper-cli that hears the sample unless the model's
;; file says it's broken), fake curl, c++ and ffmpeg (its audio inputs). Into
;; a WHISPER_DIR of the test's: the repository's .whisper/ is never touched.

(defconst +test-whisper-script--script (expand-file-name "scripts/whisper.sh" +test-root))

(defconst +test-whisper-script--commit "4e8f4f7d1a2b3c4d5e6f708192a3b4c5d6e7f809"
  "The commit the fake clone is at.")

(defun +test-whisper-script--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(defun +test-whisper-script--setup ()
  "A fake system: (:bin DIR :whisper WHISPER_DIR :root DIR)."
  (let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "whisper-script/run-") t)))
         (bin (expand-file-name "bin/" root))
         (log (expand-file-name "calls.log" bin)))
    ;; git: a clone makes whisper.cpp's tree (its download script, its
    ;; sample); rev-parse says the commit; fetch and checkout logged.
    (+test-whisper-script--write
     (expand-file-name "git" bin)
     (concat "#!/bin/sh
echo \"git $*\" >> " (shell-quote-argument log) "
case \" $* \" in
  *\" clone \"*)
    for dir; do :; done
    mkdir -p \"$dir/.git\" \"$dir/models\" \"$dir/samples\"
    echo wav > \"$dir/samples/jfk.wav\"
    cat > \"$dir/models/download-ggml-model.sh\" <<'EOF'
#!/bin/sh
echo \"download $1\" >> " (shell-quote-argument log) "
[ -n \"$FAKE_DOWNLOAD_FAIL\" ] && { echo partial > \"$2/ggml-$1.bin\"; exit 1; }
if [ -n \"$FAKE_BROKEN_MODEL\" ]; then echo broken > \"$2/ggml-$1.bin\"; else echo \"model $1\" > \"$2/ggml-$1.bin\"; fi
EOF
    chmod +x \"$dir/models/download-ggml-model.sh\" ;;
  *\" rev-parse HEAD\"*) echo " +test-whisper-script--commit " ;;
esac
")
     #o755)
    ;; cmake: --build makes build/bin/whisper-cli and whisper-server.
    (+test-whisper-script--write
     (expand-file-name "cmake" bin)
     (concat "#!/bin/sh
echo \"cmake $*\" >> " (shell-quote-argument log) "
[ -n \"$FAKE_CMAKE_FAIL\" ] && { echo 'error: no compiler'; exit 1; }
build=; while [ $# -gt 0 ]; do [ \"$1\" = --build ] && build=$2; shift; done
[ -n \"$build\" ] || exit 0
mkdir -p \"$build/bin\"
cat > \"$build/bin/whisper-cli\" <<'EOF'
#!/bin/sh
model=; while [ $# -gt 0 ]; do [ \"$1\" = -m ] && model=$2; shift; done
grep -q broken \"$model\" && { echo 'failed to load model' >&2; exit 1; }
echo ' And so, my fellow Americans, ask not what your country can do for you, ask what you can do for your country.'
EOF
printf '#!/bin/sh\\n' > \"$build/bin/whisper-server\"
chmod +x \"$build/bin/whisper-cli\" \"$build/bin/whisper-server\"
")
     #o755)
    (dolist (tool '("curl" "c++"))
      (+test-whisper-script--write (expand-file-name tool bin) "#!/bin/sh\n" #o755))
    ;; ffmpeg: the audio inputs avfoundation lists (on stderr, exit 1).
    (+test-whisper-script--write
     (expand-file-name "ffmpeg" bin)
     "#!/bin/sh
cat >&2 <<'EOF'
[AVFoundation indev @ 0x1] AVFoundation video devices:
[AVFoundation indev @ 0x1] [0] FaceTime HD Camera
[AVFoundation indev @ 0x1] AVFoundation audio devices:
[AVFoundation indev @ 0x1] [0] MacBook Pro Microphone
[AVFoundation indev @ 0x1] [1] AirPods Pro  [uid:AirPodsPro_UID]
: Input/output error
EOF
exit 1
"
     #o755)
    (list :bin bin :root root :whisper (expand-file-name "whisper/" root))))

(defun +test-whisper-script--run (setup &rest args)
  "Run scripts/whisper.sh on SETUP (`+test-whisper-script--setup'), macOS
unless ARGS say: ARGS' VAR=value strings added to its environment, the
others its arguments. (STATUS . OUTPUT)."
  (let* ((env (seq-filter (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args))
         (arguments (seq-remove (lambda (arg) (string-match-p "\\`[A-Z_]+=" arg)) args)))
    (with-temp-buffer
      (let* ((process-environment
              (append env
                      (list (concat "PATH=" (plist-get setup :bin) ":" (getenv "PATH"))
                            (concat "WHISPER_DIR=" (plist-get setup :whisper))
                            "OS=macos"
                            "DRY_RUN" "WHISPER_CPP" "WHISPER_CMAKE_FLAGS" "FAKE_CMAKE_FAIL"
                            "FAKE_BROKEN_MODEL" "FAKE_DOWNLOAD_FAIL" "NO_COLOR=1")
                      process-environment))
             (status (apply #'call-process "bash" nil t nil +test-whisper-script--script arguments)))
        (cons status (buffer-string))))))

(defun +test-whisper-script--calls (setup)
  "The fakes' calls since the last time asked (the log emptied)."
  (let ((log (expand-file-name "calls.log" (plist-get setup :bin))))
    (prog1 (and (file-exists-p log)
                (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))
      (when (file-exists-p log) (delete-file log)))))

(defun +test-whisper-script--file (setup name)
  "NAME in SETUP's WHISPER_DIR: its text, or nil."
  (let ((file (expand-file-name name (plist-get setup :whisper))))
    (and (file-exists-p file)
         (with-temp-buffer (insert-file-contents file) (buffer-string)))))

(defun +test-whisper-script--version (&rest models)
  (concat (format "whisper.cpp v1.9.6 %s\n" +test-whisper-script--commit)
          (mapconcat (lambda (model) (format "model %s\n" model)) models "")))

;; ====== INSTALLING ======

(ert-deftest whisper-script/clones-builds-and-downloads-the-model ()
  "whisper.cpp cloned at its release tag, whisper-cli and whisper-server
built (nothing else), the default model downloaded and checked on the
sample; VERSION says what."
  (let* ((setup (+test-whisper-script--setup))
         (src (concat (plist-get setup :whisper) "whisper.cpp")))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup)))
      (should (equal (list status (unless (eql status 0) output)) '(0 nil)))
      (should (equal (+test-whisper-script--calls setup)
                     (list (format "git -c advice.detachedHead=false clone --depth 1 --branch v1.9.6 https://github.com/ggml-org/whisper.cpp %s" src)
                           (format "git -C %s rev-parse HEAD" src)
                           (format "cmake -S %s -B %s/build -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF -DWHISPER_BUILD_TESTS=OFF" src src)
                           (format "cmake --build %s/build --config Release -j %s --target whisper-cli whisper-server"
                                   src (string-trim (shell-command-to-string "getconf _NPROCESSORS_ONLN")))
                           "download large-v3-turbo-q5_0")))
      (should (file-executable-p (concat src "/build/bin/whisper-cli")))
      (should (+test-whisper-script--file setup "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin"))
      (should (equal (+test-whisper-script--file setup "VERSION")
                     (+test-whisper-script--version "large-v3-turbo-q5_0")))
      (should (string-match-p "✔ whisper.cpp +built v1\\.9\\.6, 4e8f4f7d1a2b" output))
      (should (string-match-p "✔ large-v3-turbo-q5_0 +downloaded checked: \"And so, my fellow Americans" output)))))

(ert-deftest whisper-script/nothing-to-do-when-there ()
  "Run again: nothing cloned, built nor downloaded, said."
  (let ((setup (+test-whisper-script--setup)))
    (+test-whisper-script--run setup)
    (+test-whisper-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup)))
      (should (= status 0))
      (should (string-match-p "✔ whisper.cpp +there, at v1\\.9\\.6" output))
      (should (string-match-p "✔ large-v3-turbo-q5_0 +there" output))
      (should-not (+test-whisper-script--calls setup)))))

(ert-deftest whisper-script/the-pin-moved ()
  "Built at another release: its tag fetched and checked out, built again;
the models there kept, not downloaded again."
  (let* ((setup (+test-whisper-script--setup))
         (src (concat (plist-get setup :whisper) "whisper.cpp")))
    (+test-whisper-script--run setup "WHISPER_CPP=v1.9.5")
    (+test-whisper-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup)))
      (should (equal (list status (unless (eql status 0) output)) '(0 nil)))
      (let ((calls (+test-whisper-script--calls setup)))
        (should (member (format "git -C %s fetch --depth 1 origin refs/tags/v1.9.6:refs/tags/v1.9.6" src) calls))
        (should (member (format "git -C %s -c advice.detachedHead=false checkout --force v1.9.6" src) calls))
        (should-not (seq-find (lambda (call) (string-search " clone " call)) calls))
        (should (seq-find (lambda (call) (string-prefix-p "cmake --build" call)) calls))
        (should-not (seq-find (lambda (call) (string-prefix-p "download" call)) calls)))
      (should (equal (+test-whisper-script--file setup "VERSION")
                     (+test-whisper-script--version "large-v3-turbo-q5_0"))))))

(ert-deftest whisper-script/other-models-as-arguments ()
  "MODEL...: those downloaded and checked, the ones there before kept in
VERSION."
  (let ((setup (+test-whisper-script--setup)))
    (+test-whisper-script--run setup)
    (+test-whisper-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "small" "base.en")))
      (should (= status 0))
      (should (equal (+test-whisper-script--calls setup) '("download small" "download base.en")))
      (should (string-match-p "✔ small +downloaded" output)))
    (should (equal (+test-whisper-script--file setup "VERSION")
                   (+test-whisper-script--version "large-v3-turbo-q5_0" "small" "base.en")))))

(ert-deftest whisper-script/a-model-that-doesn-t-transcribe-is-deleted ()
  "A model whisper-cli can't transcribe the sample with (a cut-off
download): said, deleted, exit 1, not in VERSION; next time downloaded
again."
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "FAKE_BROKEN_MODEL=1")))
      (should (= status 1))
      (should (string-search "✖ large-v3-turbo-q5_0: whisper-cli didn't transcribe whisper.cpp's sample with it (deleted: run it again)" output))
      (should-not (+test-whisper-script--file setup "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin"))
      (should (equal (+test-whisper-script--file setup "VERSION") (+test-whisper-script--version))))
    (+test-whisper-script--calls setup)
    (should (= (car (+test-whisper-script--run setup)) 0))
    (should (equal (+test-whisper-script--calls setup) '("download large-v3-turbo-q5_0")))))

(ert-deftest whisper-script/a-failed-download-leaves-nothing ()
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "FAKE_DOWNLOAD_FAIL=1")))
      (should (= status 1))
      (should (string-search "✖ large-v3-turbo-q5_0: not downloaded" output))
      (should-not (+test-whisper-script--file setup "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin")))))

(ert-deftest whisper-script/a-failed-build-is-said ()
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "FAKE_CMAKE_FAIL=1")))
      (should (= status 1))
      (should (string-search "error: no compiler" output))
      (should (string-search "✖ whisper.cpp v1.9.6: its build failed" output))
      (should-not (+test-whisper-script--file setup "VERSION"))
      (should-not (seq-find (lambda (call) (string-prefix-p "download" call))
                            (+test-whisper-script--calls setup))))))

(ert-deftest whisper-script/cmake-flags-added ()
  (let ((setup (+test-whisper-script--setup)))
    (+test-whisper-script--run setup "WHISPER_CMAKE_FLAGS=-DGGML_CUDA=1 -DGGML_BLAS=1")
    (should (seq-find (lambda (call) (string-suffix-p "-DWHISPER_BUILD_TESTS=OFF -DGGML_CUDA=1 -DGGML_BLAS=1" call))
                      (+test-whisper-script--calls setup)))))

(defun +test-whisper-script--bare-path (setup &rest fakes)
  "A PATH of the system's programs the script and the fakes run (not git,
cmake, c++, curl or ffmpeg) and FAKES, those of SETUP's fakes."
  (let ((dir (expand-file-name (format "bare-%s/" (string-join fakes "-")) (plist-get setup :root))))
    (make-directory dir t)
    (dolist (program '("dirname" "id" "awk" "sed" "uname" "getconf" "tr" "cut" "grep"
                       "rm" "mv" "mkdir" "cat" "chmod"))
      (when-let* ((found (executable-find program)))
        (make-symbolic-link found (expand-file-name program dir) t)))
    (dolist (fake fakes)
      (make-symbolic-link (expand-file-name fake (plist-get setup :bin))
                          (expand-file-name fake dir) t))
    (concat "PATH=" dir)))

(ert-deftest whisper-script/a-missing-prerequisite-is-said-with-how ()
  "git, cmake, a C++ compiler, curl missing: each said with how to install
it on this system, exit 1, nothing run."
  (let ((setup (+test-whisper-script--setup)))
    (pcase-dolist (`(,os . ,hows)
                   '(("macos" "xcode-select --install" "brew install cmake" "xcode-select --install" "macOS has it")
                     ("apt" "sudo apt install git" "sudo apt install cmake" "sudo apt install build-essential" "sudo apt install curl")
                     ("dnf" "sudo dnf install git" "sudo dnf install cmake" "sudo dnf install gcc-c++" "sudo dnf install curl")))
      (pcase-let ((`(,status . ,output)
                   (+test-whisper-script--run setup (+test-whisper-script--bare-path setup "ffmpeg") (concat "OS=" os))))
        (should (= status 1))
        (cl-loop for tool in '("git" "cmake" "c++" "curl")
                 for how in hows
                 do (should (string-match-p (format "✖ %s +needed to build whisper\\.cpp: %s missing$"
                                                    (regexp-quote tool) (regexp-quote how))
                                            output)))
        (should (string-search "install what's missing, then run it again" output))))
    (should-not (file-exists-p (plist-get setup :whisper)))))

(ert-deftest whisper-script/ffmpeg-missing-is-a-warning ()
  "No ffmpeg: said (voice input records with it), the rest done."
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output)
                 (+test-whisper-script--run
                  setup (+test-whisper-script--bare-path setup "git" "cmake" "curl" "c++"))))
      (should (equal (list status (unless (eql status 0) output)) '(0 nil)))
      (should (string-match-p "⚠ ffmpeg +voice input records with it: brew install ffmpeg" output))
      (should (string-match-p "✔ large-v3-turbo-q5_0 +downloaded" output))
      (should-not (string-search "an input:" output)))))

(ert-deftest whisper-script/macos-lists-the-audio-inputs ()
  (let ((setup (+test-whisper-script--setup)))
    (let ((output (cdr (+test-whisper-script--run setup))))
      (should (string-search "macOS asks for the microphone the first time" output))
      (should (string-search "• an input: MacBook Pro Microphone" output))
      (should (string-match-p "• an input: AirPods Pro$" output))
      (should-not (string-search "FaceTime" output)))
    (let ((output (cdr (+test-whisper-script--run setup "OS=apt"))))
      (should-not (string-search "an input:" output)))))

(ert-deftest whisper-script/dry-run-runs-nothing ()
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "DRY_RUN=1")))
      (should (= status 0))
      (should (string-search "$ git -c advice.detachedHead=false clone --depth 1 --branch v1.9.6" output))
      (should (string-search "$ cmake --build" output))
      (should (string-search "/models/download-ggml-model.sh large-v3-turbo-q5_0 " output))
      (should-not (+test-whisper-script--calls setup))
      (should-not (file-exists-p (plist-get setup :whisper))))))

(ert-deftest whisper-script/a-model-s-name-is-checked ()
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "../etc")))
      (should (= status 2))
      (should (string-search "../etc isn't a model's name" output)))
    (should (= (car (+test-whisper-script--run setup "--verbose")) 2))
    (should-not (+test-whisper-script--calls setup))))

;; ====== CHECKING ======

(ert-deftest whisper-script/check ()
  "--check: missing (exit 1), there (exit 0), built at another release or a
model missing (exit 1); nothing run."
  (let ((setup (+test-whisper-script--setup)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "--check")))
      (should (= status 1))
      (should (string-match-p "^  ✖ whisper.cpp .*(run scripts/whisper\\.sh) missing$" output))
      (should (string-match-p "^  ✖ large-v3-turbo-q5_0 +its model (run scripts/whisper\\.sh) missing$" output)))
    (+test-whisper-script--run setup)
    (+test-whisper-script--calls setup)
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "--check")))
      (should (= status 0))
      (should (string-match-p "^  ✔ whisper.cpp +whisper.cpp v1\\.9\\.6, voice input's" output))
      (should (string-match-p "^  ✔ large-v3-turbo-q5_0 +its model, ggml-large-v3-turbo-q5_0\\.bin$" output)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "--check" "small")))
      (should (= status 1))
      (should (string-search "its model (run scripts/whisper.sh small) missing" output)))
    (pcase-let ((`(,status . ,output) (+test-whisper-script--run setup "--check" "WHISPER_CPP=v1.10.0")))
      (should (= status 1))
      (should (string-match-p "built at v1\\.9\\.6 (run scripts/whisper\\.sh) outdated$" output)))
    (should-not (+test-whisper-script--calls setup))))
