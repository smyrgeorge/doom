;;; tests/unit/test-voice.el -*- lexical-binding: t; -*-
;; config/voice.el: voice input's settings; nothing of it nor of whisper.el
;; loaded as Emacs starts; whisper.el set up once it loads (scripts/
;; whisper.sh's whisper.cpp, never its own install; the model; the
;; language; macOS's input).

(defvar +test-voice--directory
  (file-name-as-directory (make-temp-file (+test-tmp-file "voice/whisper-") t))
  "The test's .whisper/.")

(defvar +my/voice-directory +test-voice--directory)

(+test-load "config/voice")

(ert-deftest voice/defaults ()
  (should (equal (default-value '+my/voice-model) "large-v3-turbo-q5_0"))
  (should (equal (default-value '+my/voice-language) "auto"))
  (should-not (default-value '+my/voice-words))
  ;; config/voice.el's own default: this repository's .whisper/.
  (should (equal (with-temp-buffer
                   (insert-file-contents (expand-file-name "config/voice.el" +test-root))
                   (re-search-forward "(defvar \\+my/voice-directory \\(.*\\)$")
                   (match-string 1))
                 "(expand-file-name \".whisper/\" doom-user-dir)")))

(ert-deftest voice/loads-with-whisper-el ()
  "Nothing loaded at startup: whisper.el and the parts load when first
used, then whisper.el is set up for scripts/whisper.sh's whisper.cpp."
  (should-not (featurep 'whisper))
  (should (autoloadp (symbol-function '+my/voice-transcribe-file)))
  (should-not (fboundp '+my/voice-missing))
  (require 'whisper)
  (should-not (autoloadp (symbol-function '+my/voice-transcribe-file)))
  (should (fboundp '+my/voice-missing))
  (should (equal whisper-install-directory +test-voice--directory))
  ;; Through its setter: where whisper.el looks for whisper-cli.
  (should (equal whisper--install-path (concat +test-voice--directory "whisper.cpp/")))
  (should (eq whisper-install-whispercpp 'manual))
  (should (equal whisper-model "large-v3-turbo"))
  (should-not whisper-quantize)
  (should (equal whisper-language "auto"))
  (should-not whisper-translate)
  (when (eq system-type 'darwin)
    (should (equal whisper--ffmpeg-input-device ":default"))))
