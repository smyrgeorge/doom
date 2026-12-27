;;; tests/unit/test-recording.el -*- lexical-binding: t; -*-
;; config/voice/recording.el: while voice input runs, its notice (recording
;; and its time, Stop and Cancel; transcribing and its %), Esc and C-g
;; cancelling a recording (nothing transcribed, its audio gone, the keys as
;; before after); then nothing heard (the microphone) or ffmpeg or
;; whisper-cli failing, said. Stand-in ffmpeg (records FAKE_SPEECH until
;; interrupted; FAKE_FFMPEG_FAIL: fails at once, FAKE_FFMPEG_QUIET: saying
;; nothing) and whisper-cli (says the recording back; slow, silence, fail: as
;; it says).

(defvar +test-recording--directory
  (file-name-as-directory (make-temp-file (+test-tmp-file "recording/whisper-") t))
  "The test's .whisper/.")

(defvar +test-recording--bin (file-name-as-directory (make-temp-file (+test-tmp-file "recording/bin-") t))
  "The stand-in ffmpeg's folder, first on `exec-path'.")

(defvar +my/voice-directory +test-recording--directory)

(defun +test-recording--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

(+test-recording--write
 (expand-file-name "ffmpeg" +test-recording--bin)
 "#!/bin/sh
[ -n \"$FAKE_FFMPEG_FAIL\" ] && { [ -n \"$FAKE_FFMPEG_QUIET\" ] || echo ':default: Input/output error' >&2; exit 1; }
trap 'exit 255' INT TERM
for out; do :; done
printf '%s\\n' \"$FAKE_SPEECH\" > \"$out\"
while :; do sleep 0.05; done
"
 #o755)

(+test-recording--write
 (expand-file-name "whisper.cpp/build/bin/whisper-cli" +test-recording--directory)
 "#!/bin/sh
file=; while [ $# -gt 0 ]; do [ \"$1\" = --file ] && file=$2; shift; done
read -r what rest < \"$file\"
case \"$what\" in
  slow) echo 'whisper_print_progress_callback: progress =  40%' >&2; sleep 1; echo \" $rest\" ;;
  silence) echo ' [BLANK_AUDIO]' ;;
  fail) echo 'error: failed to read audio' >&2; exit 2 ;;
  *) echo \" $what $rest\" ;;
esac
"
 #o755)
(+test-recording--write
 (expand-file-name "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin" +test-recording--directory)
 "model")

(push +test-recording--bin exec-path)

(+test-load "config/emacs" "config/banner" "config/voice")
(require 'whisper)

(setq whisper--ffmpeg-input-format "avfoundation"
      whisper--ffmpeg-input-device ":default")

(defvar +test-recording--done nil
  "Non-nil once whisper.el's transcription is over (its clean-up run).")

(advice-add 'whisper--cleanup-transcription :after
            (lambda (&rest _) (setq +test-recording--done t)))

(defun +test-recording--notice ()
  "The voice notice in the current buffer: (TEXT TYPE ACTIONS' LABELS), or
nil."
  (when-let* ((notice (assq 'voice +my/banner--list)))
    (pcase-let ((`(_ ,text ,actions ,type) notice))
      (list text type (mapcar #'car actions)))))

(defun +test-recording--escape ()
  "What Esc runs now (the transient map first)."
  (and overriding-terminal-local-map
       (lookup-key overriding-terminal-local-map [escape])))

(defun +test-recording--start (speech &rest env)
  "SPC i v in the current buffer, SPEECH recorded (ENV: more of its
environment); once it records."
  (when (file-exists-p whisper--temp-file)
    (delete-file whisper--temp-file))
  (setq +test-recording--done nil)
  (let ((process-environment (append (cons (concat "FAKE_SPEECH=" speech) env) process-environment)))
    (+my/voice-dictate)
    (unless (member "FAKE_FFMPEG_FAIL=1" env)
      (should (+test-wait-for (lambda () (file-exists-p whisper--temp-file)) 5)))))

(defun +test-recording--stop ()
  "SPC i v again; once transcribed."
  (+my/voice-dictate)
  (should (+test-wait-for (lambda () +test-recording--done) 10)))

;; ====== THE NOTICE ======

(ert-deftest recording/its-notice-then-gone ()
  "Recording: its time, Stop and Cancel; Esc cancels. Transcribing: its %,
Cancel. The text in: gone, Esc as before."
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-recording--start "slow Hello")
    (should (equal (+test-recording--notice)
                   '("● Recording 0:00   SPC i v again to stop, Esc to cancel" info ("Stop" "Cancel"))))
    (should (eq (+test-recording--escape) #'+my/voice-cancel))
    (should (eq (lookup-key overriding-terminal-local-map (kbd "C-g")) #'+my/voice-cancel))
    (+my/voice-dictate)
    (should (+test-wait-for #'whisper-transcribing-p 5))
    (should (+test-wait-for (lambda () (string-prefix-p "Transcribing… 40%" (car (+test-recording--notice)))) 5))
    (should (equal (nth 2 (+test-recording--notice)) '("Cancel")))
    (should (+test-wait-for (lambda () +test-recording--done) 10))
    (should (equal (buffer-string) "Hello"))
    (should-not (+test-recording--notice))
    (should-not (+test-recording--escape))
    (should-not +my/voice--timer)))

(ert-deftest recording/its-time-goes-on ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-recording--start "Hi")
    (should (+test-wait-for (lambda () (string-prefix-p "● Recording 0:01" (car (+test-recording--notice)))) 3))
    (+test-recording--stop)))

;; ====== CANCELLING ======

(ert-deftest recording/esc-cancels ()
  "Esc (or C-g) while recording: nothing transcribed nor inserted, its
audio deleted, the notice and the mode line's glyph gone, Esc as before."
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (insert "kept")
    (+test-recording--start "never")
    (call-interactively (+test-recording--escape))
    (should-not (whisper-recording-p))
    (should-not (file-exists-p whisper--temp-file))
    (should-not (+test-recording--notice))
    (should-not (+test-recording--escape))
    ;; Its sentinel run: still nothing.
    (sleep-for 0.3)
    (accept-process-output nil 0.1)
    (should-not (whisper-transcribing-p))
    (should (equal (buffer-string) "kept"))
    (should-not (seq-find (lambda (item) (and (consp item) (eq (car item) t))) global-mode-string))
    (should-not (+test-recording--notice))))

(ert-deftest recording/cancel-while-transcribing ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-recording--start "slow never")
    (+my/voice-dictate)
    (should (+test-wait-for #'whisper-transcribing-p 5))
    (+my/voice-cancel)
    (should (+test-wait-for (lambda () +test-recording--done) 5))
    (should (equal (buffer-string) ""))
    (should-not (+test-recording--notice))))

;; ====== WHAT WENT WRONG ======

(ert-deftest recording/nothing-heard-says-where-to-allow-the-microphone ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-recording--start "silence")
    (+test-recording--stop)
    (pcase-let ((`(,text ,type ,actions) (+test-recording--notice)))
      (should (string-prefix-p "Nothing heard." text))
      (should (eq type 'warning))
      (if (eq system-type 'darwin)
          (progn (should (string-search "Privacy & Security > Microphone" text))
                 (should (equal actions '("Open settings"))))
        (should-not actions)))
    (should (equal (buffer-string) ""))
    ;; The next recording: its notice instead.
    (+test-recording--start "Hi")
    (should (string-prefix-p "● Recording" (car (+test-recording--notice))))
    (+test-recording--stop)
    (should-not (+test-recording--notice))))

(ert-deftest recording/ffmpeg-failing-said ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    ;; whisper.el's sentinel signals it: what it says, kept from the test.
    (let ((debug-on-error nil))
      (+test-recording--start "x" "FAKE_FFMPEG_FAIL=1")
      (should (+test-wait-for (lambda () (eq (cadr (+test-recording--notice)) 'error)) 5)))
    (should (equal (car (+test-recording--notice))
                   "Voice input: ffmpeg couldn't record (exited abnormally with code 1)"))
    (should-not (+test-recording--escape))
    (should-not +my/voice--job)))

(defun +test-recording--ended-a (&rest _)
  "The recording's process has exited, its sentinel still to run."
  (let ((end (+ (float-time) 5)))
    ;; `call-process' runs no sentinel, as `sleep-for' would.
    (while (and (process-live-p whisper--recording-process) (< (float-time) end))
      (call-process "sleep" nil nil nil "0.05"))
    (should-not (process-live-p whisper--recording-process))))

(ert-deftest recording/ffmpeg-failing-at-once-said ()
  "ffmpeg gone before its recording is followed (a busy machine): said too,
whisper.el's error in its sentinel not let out."
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    ;; Innermost: before config/voice/recording.el's own advice goes on. Quiet:
    ;; on macOS a process doesn't exit while its terminal has output unread.
    (advice-add 'whisper--record-audio :after #'+test-recording--ended-a '((depth . 100)))
    (unwind-protect
        (let ((debug-on-error nil))
          (+test-recording--start "x" "FAKE_FFMPEG_FAIL=1" "FAKE_FFMPEG_QUIET=1")
          (should (+test-wait-for (lambda () (eq (cadr (+test-recording--notice)) 'error)) 5)))
      (advice-remove 'whisper--record-audio #'+test-recording--ended-a))
    (should (equal (car (+test-recording--notice))
                   "Voice input: ffmpeg couldn't record (exited abnormally with code 1)"))
    (should-not (+test-recording--escape))
    (should-not +my/voice--job)))

(ert-deftest recording/whisper-cli-failing-said ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-recording--start "fail")
    (+test-recording--stop)
    (should (equal (+test-recording--notice) '("Voice input: whisper-cli failed (exit 2)" error nil)))
    (should (equal (buffer-string) ""))))
