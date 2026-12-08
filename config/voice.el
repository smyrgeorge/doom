;;; $DOOMDIR/config/voice.el -*- lexical-binding: t; -*-
;; Voice input: speak, and the text lands where the cursor was. Transcribed
;; on this machine by whisper.cpp (scripts/whisper.sh builds it in
;; .whisper/), through whisper.el (packages.el), which records with ffmpeg.
;; Loaded from config.el; its code is in config/voice/, loaded with whisper.el
;; (`after!'): nothing of it as Emacs starts (docs/voice.md).

;; ====== VARIABLES ======

;; WHISPER.CPP AND ITS MODEL (config/voice/engine.el)
;; scripts/whisper.sh's: whisper.cpp built at a release in .whisper/, its
;; models there. whisper.el never builds or downloads anything itself:
;; whisper.cpp or the model missing, voice input says to run the script.
(defvar +my/voice-directory (expand-file-name ".whisper/" doom-user-dir)
  "Where scripts/whisper.sh put whisper.cpp (whisper.cpp/) and its models.")

(defvar +my/voice-model "large-v3-turbo-q5_0"
  "The model's name: its file whisper.cpp/models/ggml-NAME.bin, downloaded
by `scripts/whisper.sh NAME'. large-v3-turbo-q5_0 (about 550 MB): good at
English and Greek alike.")

;; THE LANGUAGE
;; auto: whisper detects it from the first 30 seconds. A short clip can be
;; taken for another language: M-x whisper-select-language sets one (en,
;; el...), auto again from its list.
(defvar +my/voice-language "auto"
  "The spoken language: auto, or a two-letter code (en, el...).")

;; THE WORDS IT SHOULD SPELL RIGHT
;; whisper is given the project's name (the folder of the buffer where you
;; speak) and these as a hint (whisper-cli's --prompt): names it would
;; otherwise hear as other words.
(defvar +my/voice-words nil
  "Words whisper should spell right: identifiers, product names (strings).")

;; WHERE THE TEXT GOES (config/voice/dictate.el)
;; Where the cursor was when recording started, even if you moved
;; meanwhile, the cursor after it; a space added between it and a word.
;; - Your agent (agent-shell): at the end of its prompt, whichever line you
;;   started on, not sent: you read it, then RET. C-u first (SPC u SPC i v):
;;   sent. While the agent works, it goes into the prompt once it's back
;;   (C-u: queued, sent once the agent is done).
;; - A terminal (ghostel): typed into it.
;; - A read-only buffer (Magit, a transcript's text): copied, and said.

;; WHILE IT RUNS (config/voice/recording.el)
;; A notice over the window where the text will go: ● Recording 0:12 (Stop,
;; Cancel), then Transcribing… 40% (Cancel); gone once the text is in. The
;; mode line's glyph and % too (whisper.el's), for when that window isn't
;; shown. Then what went wrong, if anything: nothing heard (the microphone
;; not allowed: where to allow it), ffmpeg or whisper-cli failing.
;; While recording, Esc or C-g cancels it: nothing transcribed. They do what
;; they always do again once it's over.
(defvar +my/voice-cancel-map
  (let ((map (make-sparse-keymap)))
    (define-key map [escape] #'+my/voice-cancel)
    (define-key map (kbd "C-g") #'+my/voice-cancel)
    map)
  "Keys while recording, over every other (Evil's Esc too).")

;; ====== KEY BINDINGS ======

;; SPC i v (M-SPC i v while typing): record; again, stop and transcribe.
(map! :leader
      :desc "Voice input" "i v" #'+my/voice-dictate)

;; ====== CODE ======

;; The key loads whisper.el, and with it the parts.
(autoload '+my/voice-dictate "whisper" nil t)

;; For the rest of the config (Telegram's voice notes): a file transcribed
;; as you'd be, apart from whisper.el's own recording. Loads whisper.el.
(autoload '+my/voice-transcribe-file "whisper")

(after! whisper
  ;; setopt, not setq: whisper.el derives its folder from it when it's set.
  (setopt whisper-install-directory +my/voice-directory
          ;; Never built nor downloaded by whisper.el (its build would be
          ;; whisper.cpp's latest commit): scripts/whisper.sh's.
          whisper-install-whispercpp 'manual
          ;; Its name as whisper.el checks it; the file is
          ;; `+my/voice-model''s (config/voice/engine.el).
          whisper-model "large-v3-turbo"
          whisper-quantize nil
          whisper-language +my/voice-language
          whisper-translate nil
          ;; The cursor after the text, to go on.
          whisper-return-cursor 'end)
  ;; macOS: the system's input (whisper.el leaves it unset there); Linux:
  ;; PulseAudio's default, whisper.el's own.
  (when (eq system-type 'darwin)
    (setq whisper--ffmpeg-input-device ":default"))
  (load! "voice/engine")
  (load! "voice/dictate")
  (load! "voice/recording"))
