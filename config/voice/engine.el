;;; $DOOMDIR/config/voice/engine.el -*- lexical-binding: t; -*-
;; Voice input's engine: whisper.el on scripts/whisper.sh's whisper.cpp and
;; model, the words it should spell right; a file transcribed for the rest of
;; the config. Loaded from config/voice.el, once whisper.el is.

(require 'whisper)

;; ====== WHISPER.CPP AND ITS MODEL ======

(defun +my/voice--whisper-cli ()
  "whisper-cli, as scripts/whisper.sh built it."
  (expand-file-name "whisper.cpp/build/bin/whisper-cli" +my/voice-directory))

(defun +my/voice--model-file ()
  "`+my/voice-model''s file."
  (expand-file-name (format "whisper.cpp/models/ggml-%s.bin" +my/voice-model)
                    +my/voice-directory))

;; whisper.el names a model's file from whisper-model and whisper-quantize
;; (ggml-large-v3-turbo-q5_0.bin, quantized by itself), and refuses a
;; ready-made quantized model's name: its file is ours.
(defun +my/voice--model-file-a (&rest _)
  "`whisper--model-file': `+my/voice-model''s."
  (+my/voice--model-file))

(advice-add 'whisper--model-file :override #'+my/voice--model-file-a)

(defun +my/voice-missing ()
  "What voice input lacks, said with how to get it (scripts/whisper.sh), or
nil."
  (let ((script (abbreviate-file-name (expand-file-name "scripts/whisper.sh" doom-user-dir))))
    (cond ((not (file-executable-p (+my/voice--whisper-cli)))
           (format "Voice input needs whisper.cpp: run %s" script))
          ((not (file-exists-p (+my/voice--model-file)))
           (format "Voice input needs its model, %s: run %s %s" +my/voice-model script +my/voice-model)))))

;; Said before whisper.el's own questions: it would offer to download the
;; full model under its own name.
(defun +my/voice--check-a (&rest _)
  "Before `whisper-run' starts recording: whisper.cpp and the model there,
else what's missing said."
  (unless (or (whisper-recording-p) (whisper-transcribing-p))
    (when-let* ((missing (+my/voice-missing)))
      (user-error "%s" missing))))

(advice-add 'whisper-run :before #'+my/voice--check-a)

;; ====== THE WORDS IT SHOULD SPELL RIGHT ======

(defvar +my/voice--words-buffer nil
  "The buffer whose project's name `whisper-command' gives as a hint; nil:
the one where recording started.")

(defun +my/voice--project-name (buffer)
  "BUFFER's project's name (its folder's): projectile's project, else
project.el's; or nil."
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (when-let* ((root (or (and (featurep 'projectile)
                                 (ignore-errors (projectile-project-root)))
                            (when-let* ((project (ignore-errors (project-current))))
                              (project-root project)))))
        (file-name-nondirectory (directory-file-name root))))))

(defun +my/voice--words (buffer)
  "The words whisper should spell right: BUFFER's project's name, then
`+my/voice-words'."
  (delete-dups (delq nil (cons (+my/voice--project-name buffer)
                               (copy-sequence +my/voice-words)))))

(defun +my/voice--command-a (command)
  "`whisper-command''s COMMAND, the words given as its hint (--prompt)."
  (let ((words (+my/voice--words (or +my/voice--words-buffer
                                     (and (markerp whisper--marker) (marker-buffer whisper--marker))
                                     whisper--point-buffer))))
    (if words
        (append command (list "--prompt" (string-join words ", ")))
      command)))

(advice-add 'whisper-command :filter-return #'+my/voice--command-a)

;; ====== A FILE TRANSCRIBED ======

;; For the rest of the config (Telegram's voice notes): any audio file
;; ffmpeg reads, converted to whisper.cpp's 16 kHz WAV, then transcribed by
;; the command whisper.el runs (the model, the language, the words). Its own
;; processes: whisper.el keeps one job in global state and inserts at a
;; buffer's point, so a file transcribed while you dictate leaves your
;; recording alone. One file at a time (one GPU), the others queued.

(defvar +my/voice--queue nil
  "Files waiting to be transcribed: (FILE CALLBACK BUFFER), the next first.")

(defvar +my/voice--busy nil
  "Non-nil while a file is being transcribed.")

(defun +my/voice-transcribe-file (file callback)
  "Transcribe FILE (any audio ffmpeg reads) as voice input would, in the
background. CALLBACK is called with (TEXT nil) once it's done, or with (nil
ERROR), ERROR a message (whisper.cpp or the model missing, nothing heard, a
program failing). One file at a time, the others queued; FILE is left as
it is. The current buffer's project names the words it should spell right."
  (setq +my/voice--queue (append +my/voice--queue
                                 (list (list (expand-file-name file) callback (current-buffer)))))
  (+my/voice--next))

(defun +my/voice--next ()
  "Transcribe the next file queued, unless one is being transcribed."
  (when (and +my/voice--queue (not +my/voice--busy))
    (pcase-let ((`(,file ,callback ,buffer) (pop +my/voice--queue)))
      (setq +my/voice--busy t)
      (if-let* ((missing (+my/voice-missing)))
          (+my/voice--done callback nil missing nil)
        (+my/voice--convert file callback buffer)))))

(defun +my/voice--done (callback text error wav)
  "A file's transcription over: WAV deleted, CALLBACK told TEXT or ERROR,
the next file's started."
  (when (and wav (file-exists-p wav))
    (delete-file wav))
  (setq +my/voice--busy nil)
  (unwind-protect
      (condition-case err
          (funcall callback text error)
        (error (message "Voice input: %s" (error-message-string err))))
    (+my/voice--next)))

(defun +my/voice--convert (file callback buffer)
  "FILE to a 16 kHz mono WAV of its own, then transcribed."
  (let ((wav (make-temp-file "voice-" nil ".wav")))
    (+my/voice--run
     "voice-ffmpeg"
     (list "ffmpeg" "-nostdin" "-hide_banner" "-loglevel" "error" "-y"
           "-i" file "-ar" "16000" "-ac" "1" "-c:a" "pcm_s16le" wav)
     (lambda (ok _output errors)
       (if ok
           (+my/voice--transcribe wav callback buffer)
         (+my/voice--done callback nil
                          (format "ffmpeg couldn't read %s: %s"
                                  (file-name-nondirectory file) (+my/voice--last-lines errors))
                          wav))))))

(defun +my/voice--transcribe (wav callback buffer)
  "WAV transcribed by whisper-cli, as whisper.el would run it."
  (let ((command (let ((+my/voice--words-buffer buffer)
                       (whisper-show-progress-in-mode-line nil))
                   (whisper-command wav))))
    (+my/voice--run
     "voice-whisper" command
     (lambda (ok output errors)
       (let ((text (+my/voice--text output)))
         (cond ((not ok)
                (+my/voice--done callback nil
                                 (format "whisper-cli failed: %s" (+my/voice--last-lines errors))
                                 wav))
               ((string-empty-p text)
                (+my/voice--done callback nil "Nothing heard in it" wav))
               (t (+my/voice--done callback text nil wav))))))))

(defun +my/voice--text (output)
  "whisper-cli's OUTPUT as text: its lines joined, what it hears in silence
([BLANK_AUDIO]) dropped."
  (string-join (split-string (replace-regexp-in-string "\\[BLANK_AUDIO\\]" "" output)
                             "\n" t "[ \t]+")
               " "))

(defun +my/voice--last-lines (text)
  "TEXT's last lines (a program's errors), one line."
  (let ((lines (last (split-string text "\n" t "[ \t]+") 3)))
    (if lines (string-join lines " / ") "no output")))

(defun +my/voice--run (name command done)
  "Run COMMAND (a process NAME); DONE called with (OK OUTPUT ERRORS) once
it's over, OK non-nil when it exited with 0."
  (let* ((output (generate-new-buffer (format " *%s*" name)))
         (errors (generate-new-buffer (format " *%s errors*" name)))
         ;; Its errors through a pipe of their own, nothing added to them
         ;; (the default sentinel's "Process ... finished").
         (pipe (make-pipe-process :name (concat name " errors") :buffer errors
                                  :sentinel #'ignore :noquery t :coding 'utf-8)))
    (make-process
     :name name :command command :buffer output :stderr pipe
     :connection-type 'pipe :noquery t :coding 'utf-8
     :sentinel
     (lambda (process _event)
       (unless (process-live-p process)
         ;; All of its errors read, then the pipe gone before its buffer.
         (let ((until (+ (float-time) 2)))
           (while (and (process-live-p pipe) (< (float-time) until))
             (accept-process-output pipe 0.05)))
         (delete-process pipe)
         (let ((ok (and (eq (process-status process) 'exit)
                        (zerop (process-exit-status process))))
               (out (with-current-buffer output (buffer-string)))
               (err (with-current-buffer errors (buffer-string))))
           (kill-buffer output)
           (kill-buffer errors)
           (funcall done ok out err)))))))
