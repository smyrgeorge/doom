;;; tests/unit/test-engine.el -*- lexical-binding: t; -*-
;; config/voice/engine.el: whisper.el on scripts/whisper.sh's whisper.cpp
;; and model; what's missing said (the script named); the words given as a
;; hint; a file transcribed for the rest of the config, queued, apart from
;; whisper.el's own recording. Stand-in ffmpeg and whisper-cli: ffmpeg copies
;; the file, whisper-cli says what the file asks it to (a text, silence, an
;; error), each logging its calls.
;; run.sh: mac (the real whisper.cpp, as scripts/whisper.sh built it here)

(defvar +test-engine--directory
  (file-name-as-directory (make-temp-file (+test-tmp-file "engine/whisper-") t))
  "The test's .whisper/.")

(defvar +test-engine--bin (file-name-as-directory (make-temp-file (+test-tmp-file "engine/bin-") t))
  "The stand-in ffmpeg's folder, first on `exec-path'.")

(defvar +test-engine--log (expand-file-name "calls.log" +test-engine--bin))

(defvar +my/voice-directory +test-engine--directory)

(defun +test-engine--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(defun +test-engine--whisper-cli ()
  (expand-file-name "whisper.cpp/build/bin/whisper-cli" +test-engine--directory))

(defun +test-engine--model ()
  (expand-file-name "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin" +test-engine--directory))

(defun +test-engine--install ()
  "scripts/whisper.sh's whisper.cpp and model, stand-ins."
  ;; whisper-cli: the WAV's first line says what to do: text TEXT (on two
  ;; lines, as whisper-cli's segments), silence, fail; slow sleeps first.
  (+test-engine--write
   (+test-engine--whisper-cli)
   (concat "#!/bin/sh
echo \"whisper-cli $*\" >> " (shell-quote-argument +test-engine--log) "
file=; while [ $# -gt 0 ]; do [ \"$1\" = --file ] && file=$2; shift; done
read -r what rest < \"$file\"
case \"$what\" in
  slow) sleep 0.5; echo \" $rest\" ;;
  silence) echo ' [BLANK_AUDIO]' ;;
  fail) echo 'whisper_init: failed to load model' >&2; echo 'error: failed to initialize whisper context' >&2; exit 2 ;;
  *) echo \" $rest\"; echo ' second line.' ;;
esac
echo \"whisper-cli done $rest\" >> " (shell-quote-argument +test-engine--log) "
")
   #o755)
  (+test-engine--write (+test-engine--model) "model"))

(defun +test-engine--uninstall ()
  (ignore-errors (delete-file (+test-engine--whisper-cli)))
  (ignore-errors (delete-file (+test-engine--model))))

;; ffmpeg: copies -i's file to its last argument (an unreadable one fails).
(+test-engine--write
 (expand-file-name "ffmpeg" +test-engine--bin)
 (concat "#!/bin/sh
echo \"ffmpeg $*\" >> " (shell-quote-argument +test-engine--log) "
in=; for arg; do out=$arg; done
while [ $# -gt 0 ]; do [ \"$1\" = -i ] && in=$2; shift; done
grep -q unreadable \"$in\" && { echo \"$in: Invalid data found when processing input\" >&2; exit 1; }
cp \"$in\" \"$out\"
")
 #o755)

(push +test-engine--bin exec-path)

(+test-load "config/voice")
(require 'whisper)

(defun +test-engine--calls ()
  "The stand-ins' calls since the last time asked (the log emptied)."
  (prog1 (and (file-exists-p +test-engine--log)
              (split-string (with-temp-buffer (insert-file-contents +test-engine--log) (buffer-string))
                            "\n" t))
    (when (file-exists-p +test-engine--log) (delete-file +test-engine--log))))

(defun +test-engine--audio (text)
  "An audio file of the test's, saying TEXT (what the stand-ins read)."
  (let ((file (make-temp-file (+test-tmp-file "engine/note-") nil ".ogg")))
    (with-temp-file file (insert text "\n"))
    file))

(defun +test-engine--transcribe (file)
  "FILE transcribed: (TEXT ERROR), as the callback got them."
  (let (result)
    (+my/voice-transcribe-file file (lambda (text error) (setq result (list text error))))
    (should (+test-wait-for (lambda () result) 10))
    result))

;; ====== WHISPER.CPP AND ITS MODEL ======

(ert-deftest engine/the-model-s-file-is-ours ()
  "whisper.el's model file, quantized or not: `+my/voice-model''s."
  (should (equal (whisper--model-file nil) (+test-engine--model)))
  (should (equal (whisper--model-file t) (+test-engine--model)))
  (let ((+my/voice-model "small"))
    (should (equal (whisper--model-file nil)
                   (expand-file-name "whisper.cpp/models/ggml-small.bin" +test-engine--directory)))))

(ert-deftest engine/whisper-command ()
  "whisper-cli from .whisper/, the model, the language; the project's name
and `+my/voice-words' as its hint."
  (+test-engine--install)
  (let* ((project (file-name-as-directory (make-temp-file (+test-tmp-file "engine/sqlx4k-") t)))
         (name (file-name-nondirectory (directory-file-name project))))
    (make-directory (expand-file-name ".git" project))
    (with-temp-buffer
      (setq default-directory project)
      (let ((+my/voice--words-buffer (current-buffer))
            (+my/voice-words '("agent-shell" "Doom")))
        (let ((command (whisper-command "/tmp/a.wav")))
          (should (equal (car command) (+test-engine--whisper-cli)))
          (should (equal (member "--model" command) (list "--model" (+test-engine--model) "--no-timestamps" "--file" "/tmp/a.wav" "--prompt" (concat name ", agent-shell, Doom"))))
          (should (equal (cadr (member "--language" command)) "auto")))))
    ;; No project, no words: no hint.
    (with-temp-buffer
      (setq default-directory (file-name-as-directory (make-temp-file (+test-tmp-file "engine/none-") t)))
      (let ((+my/voice--words-buffer (current-buffer)))
        (should-not (member "--prompt" (whisper-command "/tmp/a.wav")))))))

(ert-deftest engine/what-s-missing-is-said ()
  "whisper.cpp or the model missing: said, scripts/whisper.sh named (the
model's name too); whisper-run stops there, nothing recorded."
  (+test-engine--uninstall)
  (should (string-match-p "\\`Voice input needs whisper\\.cpp: run .*scripts/whisper\\.sh\\'" (+my/voice-missing)))
  (+test-engine--write (+test-engine--whisper-cli) "#!/bin/sh\n" #o755)
  (should (string-match-p "\\`Voice input needs its model, large-v3-turbo-q5_0: run .*scripts/whisper\\.sh large-v3-turbo-q5_0\\'"
                          (+my/voice-missing)))
  (+test-engine--calls)
  (with-temp-buffer
    (should (equal (cadr (should-error (whisper-run) :type 'user-error)) (+my/voice-missing))))
  (should-not (whisper-recording-p))
  (should-not (+test-engine--calls))
  (+test-engine--install)
  (should-not (+my/voice-missing)))

;; ====== A FILE TRANSCRIBED ======

(ert-deftest engine/a-file-transcribed ()
  "Converted to a 16 kHz mono WAV, transcribed: its lines as one text; the
WAV gone, the file left; whisper.el's own job untouched."
  (+test-engine--install)
  (+test-engine--calls)
  (let ((file (+test-engine--audio "text Hello from Telegram."))
        wav)
    (should (equal (+test-engine--transcribe file) '("Hello from Telegram. second line." nil)))
    (let ((calls (+test-engine--calls)))
      (should (string-match "\\`ffmpeg -nostdin -hide_banner -loglevel error -y -i \\(.*\\) -ar 16000 -ac 1 -c:a pcm_s16le \\(.*\\.wav\\)\\'" (car calls)))
      (should (equal (match-string 1 (car calls)) file))
      (setq wav (match-string 2 (car calls)))
      (should (string-match-p (format "\\`whisper-cli .* --model %s .* --file %s" (regexp-quote (+test-engine--model)) (regexp-quote wav))
                              (cadr calls)))
      ;; No progress asked for: nobody shows it.
      (should-not (string-search "--print-progress" (cadr calls))))
    (should-not (file-exists-p wav))
    (should (file-exists-p file))
    (should-not whisper--transcribing-process)
    (should-not (get-buffer whisper--stdout-buffer-name))))

(ert-deftest engine/files-queued-one-at-a-time ()
  "Two files: the second transcribed once the first is done, each its own
text called back."
  (+test-engine--install)
  (+test-engine--calls)
  (let (results)
    (+my/voice-transcribe-file (+test-engine--audio "slow first") (lambda (text _) (push text results)))
    (+my/voice-transcribe-file (+test-engine--audio "slow second") (lambda (text _) (push text results)))
    (should (+test-wait-for (lambda () (= (length results) 2)) 10))
    (should (equal (nreverse results) '("first" "second")))
    (should (equal (seq-filter (lambda (call) (string-prefix-p "whisper-cli done" call)) (+test-engine--calls))
                   '("whisper-cli done first" "whisper-cli done second")))
    (should-not +my/voice--busy)
    (should-not +my/voice--queue)))

(ert-deftest engine/errors-called-back ()
  "Silence, whisper-cli failing, ffmpeg failing, whisper.cpp missing: the
error called back, the WAV gone, the next file still transcribed."
  (+test-engine--install)
  (should (equal (+test-engine--transcribe (+test-engine--audio "silence")) '(nil "Nothing heard in it")))
  (should (equal (+test-engine--transcribe (+test-engine--audio "fail"))
                 '(nil "whisper-cli failed: whisper_init: failed to load model / error: failed to initialize whisper context")))
  (let ((file (+test-engine--audio "unreadable")))
    (pcase-let ((`(,text ,error) (+test-engine--transcribe file)))
      (should-not text)
      (should (string-match-p (format "\\`ffmpeg couldn't read %s: .*Invalid data found" (regexp-quote (file-name-nondirectory file)))
                              error))))
  (+test-engine--uninstall)
  (should (equal (+test-engine--transcribe (+test-engine--audio "text Hi"))
                 (list nil (+my/voice-missing))))
  (+test-engine--install)
  (should (equal (car (+test-engine--transcribe (+test-engine--audio "text Hi"))) "Hi second line."))
  (should-not (directory-files temporary-file-directory nil "\\`voice-.*\\.wav\\'")))

(ert-deftest engine/a-callback-s-error-doesn-t-stop-the-queue ()
  (+test-engine--install)
  (let (second)
    (+my/voice-transcribe-file (+test-engine--audio "text one") (lambda (&rest _) (error "Boom")))
    (+my/voice-transcribe-file (+test-engine--audio "text two") (lambda (text _) (setq second text)))
    (should (+test-wait-for (lambda () second) 10))
    (should (equal second "two second line."))))

;; ====== THE REAL WHISPER.CPP ======

(ert-deftest engine/the-real-whisper-cpp ()
  "scripts/whisper.sh's whisper.cpp and model (WHISPER_DIR, else this
repository's .whisper/): ffmpeg converts whisper.cpp's jfk.mp3, whisper-cli
transcribes it. Skipped where it isn't built (CI); scripts/whisper.sh
--upgrade runs it on a new release."
  :tags '(mac)
  (let* ((dir (file-name-as-directory (or (getenv "WHISPER_DIR") (expand-file-name ".whisper/" +test-root))))
         (sample (expand-file-name "whisper.cpp/samples/jfk.mp3" dir))
         (exec-path (remove +test-engine--bin exec-path))
         (saved (list +my/voice-directory whisper--install-path))
         result)
    (skip-unless (and (file-executable-p (expand-file-name "whisper.cpp/build/bin/whisper-cli" dir))
                      (file-exists-p (expand-file-name (format "whisper.cpp/models/ggml-%s.bin" +my/voice-model) dir))
                      (file-exists-p sample)
                      (executable-find "ffmpeg")))
    (unwind-protect
        (progn
          ;; Set, not bound: whisper-cli starts from ffmpeg's sentinel.
          (setq +my/voice-directory dir
                whisper--install-path (expand-file-name "whisper.cpp/" dir))
          (+my/voice-transcribe-file sample (lambda (text error) (setq result (list text error))))
          (should (+test-wait-for (lambda () result) 60))
          (should-not (cadr result))
          (should (string-match-p "ask not what your country can do for you" (car result))))
      (setq +my/voice-directory (car saved)
            whisper--install-path (cadr saved)))))
