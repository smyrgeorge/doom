;;; $DOOMDIR/config/voice/recording.el -*- lexical-binding: t; -*-
;; While voice input runs (config/voice.el, WHILE IT RUNS): a notice over the
;; window, Esc or C-g cancelling; then what went wrong, said. Loaded from
;; config/voice.el, once whisper.el is.

(require 'whisper)

(defvar +my/voice--job nil
  "The recording, or its transcription, under way: a plist (:buffer where
the text goes, :start its time, :state recording or transcribing, :file a
file being read, :outcome done or silence, :cancelled), or nil.")

(defvar +my/voice--timer nil
  "Redraws the notice while a job runs (its time, its %).")

(defvar +my/voice--keys-exit nil
  "Ends `+my/voice-cancel-map' (from `set-transient-map'), or nil.")

(defvar +my/voice--shown nil
  "The notice's text as last shown: drawn again only when it changes.")

(defun +my/voice--set (key value)
  "The job's KEY set to VALUE."
  (setq +my/voice--job (plist-put +my/voice--job key value)))

;; ====== IT STARTS ======

(defun +my/voice--recording-a (record &rest args)
  "Around `whisper--record-audio' (RECORD, its ARGS): a recording (or a file
read) under way, its notice shown, Esc and C-g cancelling it, its end
followed. Its process new, not live: ffmpeg failing at once may have exited
already, its sentinel still to run."
  (let ((before whisper--recording-process))
    (prog1 (apply record args)
      (unless (eq whisper--recording-process before)
        (+my/voice--recording-follow)))))

(defun +my/voice--recording-follow ()
  "The recording just started, followed to its end."
  (setq +my/voice--job (list :buffer whisper--point-buffer :start (float-time)
                             :state 'recording :file whisper--ffmpeg-input-file)
        +my/voice--shown nil)
  (add-function :around (process-sentinel whisper--recording-process) #'+my/voice--recorded)
  (+my/voice--keys-off)
  (setq +my/voice--keys-exit (set-transient-map +my/voice-cancel-map #'whisper-recording-p))
  (+my/voice--tick))

(advice-add 'whisper--record-audio :around #'+my/voice--recording-a)

(defun +my/voice--transcribing-a (&rest _)
  "After `whisper--transcribe-audio': transcribing."
  (unless +my/voice--job
    (setq +my/voice--job (list :buffer whisper--point-buffer :start (float-time))))
  (+my/voice--set :state 'transcribing)
  (+my/voice--tick))

(advice-add 'whisper--transcribe-audio :after #'+my/voice--transcribing-a)

;; ====== THE NOTICE ======

(defun +my/voice--tick ()
  "The notice drawn as the job stands; again in half a second while it runs."
  (when (timerp +my/voice--timer)
    (cancel-timer +my/voice--timer))
  (setq +my/voice--timer nil)
  (when +my/voice--job
    (+my/voice--show)
    (setq +my/voice--timer (run-at-time 0.5 nil #'+my/voice--tick))))

(defun +my/voice--show ()
  "The job's notice, in the buffer where the text goes."
  (let ((buffer (plist-get +my/voice--job :buffer))
        (text (pcase (plist-get +my/voice--job :state)
                ('recording
                 (if (plist-get +my/voice--job :file)
                     "Reading the file…"
                   (format "● Recording %s   SPC i v again to stop, Esc to cancel"
                           (format-seconds "%m:%02s" (- (float-time) (plist-get +my/voice--job :start))))))
                ('transcribing
                 (format "Transcribing… %s%%" whisper--progress-level)))))
    (when (and text (buffer-live-p buffer) (not (equal text +my/voice--shown)))
      (setq +my/voice--shown text)
      (with-current-buffer buffer
        (+my/banner-show 'voice text
                         :actions (if (eq (plist-get +my/voice--job :state) 'recording)
                                      '(("Stop" . +my/voice-dictate) ("Cancel" . +my/voice-cancel))
                                    '(("Cancel" . +my/voice-cancel))))))))

;; ====== IT ENDS ======

(defun +my/voice--recorded (sentinel process event)
  "Around the recording's SENTINEL (PROCESS, EVENT): over without a
transcription (cancelled, ffmpeg failing), said once, in the notice:
whisper.el's error in its sentinel (\"FFmpeg failed to record audio\")
kept from the echo area."
  (let ((failed (condition-case err
                    (progn (funcall sentinel process event) nil)
                  (error (error-message-string err)))))
    (unless (process-live-p process)
      (+my/voice--keys-off)
      (when (eq (plist-get +my/voice--job :state) 'recording)
        (+my/voice--over
         (cond ((plist-get +my/voice--job :cancelled) nil)
               ;; Ended as a recording does: whisper.el's own trouble.
               ((member event '("finished\n" "terminated\n" "exited abnormally with code 255\n"))
                (format "Voice input: %s" (or failed "nothing recorded")))
               (t (format "Voice input: ffmpeg couldn't record (%s)" (string-trim event)))))))))

;; What came of a transcription, seen as whisper.el goes: its text (after
;; config/voice/dictate.el's cleaning: nothing, silence), then in.
(defun +my/voice--heard-h ()
  "In whisper.el's output, cleaned: nothing heard?"
  (when (and +my/voice--job (= (buffer-size) 0))
    (+my/voice--set :outcome 'silence)))

(add-hook 'whisper-after-transcription-hook #'+my/voice--heard-h 90)

(defun +my/voice--in-h ()
  "The text is in (or copied)."
  (when +my/voice--job
    (+my/voice--set :outcome 'done)))

(add-hook 'whisper-after-insert-hook #'+my/voice--in-h)

(defun +my/voice--transcribed-a (&rest _)
  "After `whisper--cleanup-transcription': the job over, how it went said."
  (when +my/voice--job
    (let ((process whisper--transcribing-process))
      (+my/voice--over
       (cond ((plist-get +my/voice--job :cancelled) nil)
             ((eq (plist-get +my/voice--job :outcome) 'done) nil)
             ((or (eq (plist-get +my/voice--job :outcome) 'silence)
                  ;; Exited well, said nothing.
                  (and (processp process) (eq (process-status process) 'exit)
                       (zerop (process-exit-status process))))
              'silence)
             ((processp process)
              (format "Voice input: whisper-cli failed (%s)"
                      (if (eq (process-status process) 'exit)
                          (format "exit %d" (process-exit-status process))
                        (process-status process))))
             (t "Voice input: transcribing failed"))))))

(advice-add 'whisper--cleanup-transcription :after #'+my/voice--transcribed-a)

(defun +my/voice--over (&optional error)
  "The job over: its keys and timer gone, its notice closed; or ERROR said
there (silence: what to check)."
  (+my/voice--keys-off)
  (when (timerp +my/voice--timer)
    (cancel-timer +my/voice--timer))
  (setq +my/voice--timer nil
        +my/voice--shown nil)
  (let ((buffer (plist-get +my/voice--job :buffer)))
    (setq +my/voice--job nil)
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (pcase error
          ('nil (+my/banner-close 'voice))
          ('silence
           (+my/banner-show 'voice (+my/voice--silence) :type 'warning
                            :actions (when (eq system-type 'darwin)
                                       '(("Open settings" . +my/voice-microphone-settings)))))
          (_ (+my/banner-show 'voice error :type 'error)))))
    (pcase error
      ('nil nil)
      ('silence (message "%s" (+my/voice--silence)))
      (_ (message "%s" error)))))

(defun +my/voice--silence ()
  "What nothing heard says."
  (if (eq system-type 'darwin)
      "Nothing heard. Is Emacs allowed the microphone? System Settings > Privacy & Security > Microphone"
    "Nothing heard. Is the microphone muted, or another input chosen?"))

(defun +my/voice-microphone-settings ()
  "macOS's microphone settings: the apps allowed it."
  (interactive)
  (call-process "open" nil 0 nil
                "x-apple.systempreferences:com.apple.preference.security?Privacy_Microphone"))

;; ====== CANCELLING ======

(defun +my/voice-cancel ()
  "Cancel voice input: the recording (nothing transcribed, its audio
deleted), or its transcription."
  (interactive)
  (cond ((whisper-recording-p)
         (+my/voice--set :cancelled t)
         (delete-process whisper--recording-process)
         (whisper--setup-mode-line :hide 'recording)
         (when (file-exists-p whisper--temp-file)
           (delete-file whisper--temp-file))
         (+my/voice--over)
         (message "Voice input: cancelled"))
        ((whisper-transcribing-p)
         (+my/voice--set :cancelled t)
         (delete-process whisper--transcribing-process)
         (message "Voice input: cancelled"))
        (t (+my/voice--keys-off))))

(defun +my/voice--keys-off ()
  "Esc and C-g as they always are."
  (when (functionp +my/voice--keys-exit)
    (funcall +my/voice--keys-exit))
  (setq +my/voice--keys-exit nil))
