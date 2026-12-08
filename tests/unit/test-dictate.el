;;; tests/unit/test-dictate.el -*- lexical-binding: t; -*-
;; config/voice/dictate.el: SPC i v records, again stops and transcribes
;; (whisper.el's own flow); the text where the cursor was when recording
;; started, its lines as one, spaced from the words around it, the cursor
;; after it; agent-shell's prompt (not sent, C-u sends; while the agent
;; works, in once its prompt is back, C-u queued); a terminal typed into; a
;; read-only buffer's text copied. Stand-in ffmpeg (records until
;; interrupted: what FAKE_SPEECH says) and whisper-cli (says the recording's
;; lines back); agent-shell's functions stubbed.

(defvar +test-dictate--directory
  (file-name-as-directory (make-temp-file (+test-tmp-file "dictate/whisper-") t))
  "The test's .whisper/.")

(defvar +test-dictate--bin (file-name-as-directory (make-temp-file (+test-tmp-file "dictate/bin-") t))
  "The stand-in ffmpeg's folder, first on `exec-path'.")

(defvar +my/voice-directory +test-dictate--directory)

(defun +test-dictate--write (file text &optional mode)
  (make-directory (file-name-directory file) t)
  (with-temp-file file (insert text))
  (when mode (set-file-modes file mode)))

;; ffmpeg: ready to be interrupted (exit 255, as ffmpeg does), writes
;; FAKE_SPEECH to its output (its last argument), then records until it is.
(+test-dictate--write
 (expand-file-name "ffmpeg" +test-dictate--bin)
 "#!/bin/sh
trap 'exit 255' INT TERM
for out; do :; done
printf '%s\\n' \"$FAKE_SPEECH\" > \"$out\"
while :; do sleep 0.05; done
"
 #o755)

;; whisper-cli: the recording's lines back, each a segment (a space first).
(+test-dictate--write
 (expand-file-name "whisper.cpp/build/bin/whisper-cli" +test-dictate--directory)
 "#!/bin/sh
file=; while [ $# -gt 0 ]; do [ \"$1\" = --file ] && file=$2; shift; done
tr '|' '\\n' < \"$file\" | sed 's/^/ /'
"
 #o755)
(+test-dictate--write
 (expand-file-name "whisper.cpp/models/ggml-large-v3-turbo-q5_0.bin" +test-dictate--directory)
 "model")

(push +test-dictate--bin exec-path)

(+test-load "config/emacs" "config/banner" "config/voice")

(ert-deftest dictate/spc-i-v ()
  "SPC i v (M-SPC i v while typing, Doom's leader there), autoloaded from
whisper.el (tests/unit/test-voice.el: nothing loaded before)."
  (should (eq (lookup-key doom-leader-map "iv") #'+my/voice-dictate))
  (should (commandp '+my/voice-dictate)))

(should (autoloadp (symbol-function '+my/voice-dictate)))
(require 'whisper)

(defvar +test-dictate--done nil
  "Non-nil once whisper.el's transcription is over (its clean-up run).")

(advice-add 'whisper--cleanup-transcription :after
            (lambda (&rest _) (setq +test-dictate--done t)))

;; Any system: recorded through avfoundation's :default (the stand-in
;; doesn't read it).
(setq whisper--ffmpeg-input-format "avfoundation"
      whisper--ffmpeg-input-device ":default")

(defun +test-dictate--say (speech &optional between send)
  "SPC i v in the current buffer, SPEECH recorded (`|' between segments),
BETWEEN called while it records, SPC i v again; once transcribed. SEND: C-u
the first time."
  (when (file-exists-p whisper--temp-file)
    (delete-file whisper--temp-file))
  (setq +test-dictate--done nil)
  (let ((process-environment (cons (concat "FAKE_SPEECH=" speech) process-environment)))
    (+my/voice-dictate send)
    ;; Recording: its file there.
    (should (+test-wait-for (lambda () (file-exists-p whisper--temp-file)) 5))
    (when between (funcall between))
    (+my/voice-dictate)
    (should (+test-wait-for (lambda () +test-dictate--done) 10))))

;; ====== WHERE THE CURSOR WAS ======

(ert-deftest dictate/the-text-where-recording-started ()
  "Where the cursor was when recording started, even moved meanwhile; its
lines as one text, a space between it and the word before; the cursor
after it."
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (insert "Hello world")
    (goto-char 6)
    (+test-dictate--say "there,|my friend" (lambda () (goto-char (point-max))))
    (should (equal (buffer-string) "Hello there, my friend world"))
    (should (= (point) (1+ (length "Hello there, my friend"))))))

(ert-deftest dictate/spaced-from-the-words-around ()
  (with-temp-buffer
    (insert "ab")
    (goto-char 2)
    (should (equal (+my/voice--spaced "x") " x "))
    (goto-char (point-min))
    (should (equal (+my/voice--spaced "x") "x "))
    (goto-char (point-max))
    (insert ". ")
    (should (equal (+my/voice--spaced "x") "x"))
    (insert "\n")
    (should (equal (+my/voice--spaced "x") "x"))))

(ert-deftest dictate/silence-s-marks-dropped ()
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (+test-dictate--say "Hi.|[BLANK_AUDIO]")
    (should (equal (buffer-string) "Hi."))))

(ert-deftest dictate/read-only-copied ()
  "A read-only buffer, or read-only text: copied and said, nothing
changed."
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (insert "log")
    (setq buffer-read-only t)
    (+test-dictate--say "copy me")
    (should (equal (buffer-string) "log"))
    (should (equal (current-kill 0) "copy me")))
  (with-temp-buffer
    (switch-to-buffer (current-buffer))
    (insert (propertize "transcript" 'read-only t))
    (goto-char 3)
    (+test-dictate--say "and me")
    (should (equal (buffer-string) "transcript"))
    (should (equal (current-kill 0) "and me"))))

(ert-deftest dictate/a-terminal-typed-into ()
  (let (sent)
    (cl-letf (((symbol-function 'ghostel-send-string) (lambda (text) (push text sent))))
      (with-temp-buffer
        (switch-to-buffer (current-buffer))
        (setq major-mode 'ghostel-mode
              buffer-read-only t)
        (+test-dictate--say "ls -la")
        (should (equal sent '("ls -la")))))))

;; ====== YOUR AGENT ======

(defmacro +test-dictate--agent-shell (busy prompt &rest body)
  "BODY in a stand-in agent-shell buffer (its transcript, then its prompt
holding PROMPT): BUSY the agent working, PROMPT nil no live prompt. Calls
to agent-shell recorded in `calls'."
  (declare (indent 2))
  `(let (calls subscription)
     (ignore subscription)
     (with-temp-buffer
       (switch-to-buffer (current-buffer))
       (setq major-mode 'agent-shell-mode)
       (let ((inhibit-read-only t))
         (insert (propertize "agent> the transcript\n" 'read-only t) "> "))
       (let ((input-start (point)))
         (when ,prompt (insert ,prompt))
         (cl-letf (((symbol-function 'shell-maker-busy) (lambda () ,busy))
                   ((symbol-function 'agent-shell--prompt-input-start)
                    (lambda () (and ,prompt input-start)))
                   ((symbol-function 'agent-shell-insert)
                    (lambda (&rest args) (push (cons 'insert args) calls)))
                   ((symbol-function 'agent-shell-prompt-queue)
                    (lambda (text) (push (list 'queue text) calls)))
                   ((symbol-function 'agent-shell-subscribe-to)
                    (lambda (&rest args) (setq subscription args) 'token))
                   ((symbol-function 'agent-shell-unsubscribe)
                    (lambda (&rest args) (push (cons 'unsubscribe args) calls))))
           ,@body)))))

(ert-deftest dictate/agent-shell-its-prompt-not-sent ()
  "Into the prompt, at its end, after what's typed there; not sent; started
from the transcript too; the cursor after it."
  (+test-dictate--agent-shell nil "Fix"
    (goto-char 3)
    (+test-dictate--say "the parser")
    (should (string-suffix-p "> Fix the parser" (buffer-string)))
    (should (= (point) (point-max)))
    (should-not calls)))

(ert-deftest dictate/agent-shell-c-u-sends ()
  (+test-dictate--agent-shell nil ""
    (+test-dictate--say "Run the tests" nil t)
    (should (equal calls `((insert :text "Run the tests" :submit t :no-focus t :shell-buffer ,(current-buffer)))))
    ;; The next one without C-u: not sent.
    (setq calls nil)
    (+test-dictate--say "and then")
    (should-not calls)
    (should (string-suffix-p "> and then" (buffer-string)))))

(ert-deftest dictate/agent-shell-busy-in-once-its-prompt-is-back ()
  "The agent working, no prompt: the text waits for prompt-ready, then into
the prompt, not sent; C-u: queued."
  (+test-dictate--agent-shell t nil
    (+test-dictate--say "Then update the docs")
    (should-not calls)
    (should (equal (plist-get subscription :event) 'prompt-ready))
    (should (eq (plist-get subscription :shell-buffer) (current-buffer)))
    (funcall (plist-get subscription :on-event) '((:event . prompt-ready)))
    (should (equal calls '((unsubscribe :subscription token))))
    (should (string-suffix-p "> Then update the docs" (buffer-string))))
  (+test-dictate--agent-shell t nil
    (+test-dictate--say "Then the tests" nil t)
    (should (equal calls '((queue "Then the tests"))))
    (should-not subscription)))

(ert-deftest dictate/m-x-whisper-run-sends-nothing ()
  "whisper.el's own command after a C-u one: not sent."
  (+test-dictate--agent-shell nil ""
    (setq +my/voice--send t)
    (when (file-exists-p whisper--temp-file)
      (delete-file whisper--temp-file))
    (setq +test-dictate--done nil)
    (let ((process-environment (cons "FAKE_SPEECH=plain" process-environment)))
      (whisper-run)
      (should (+test-wait-for (lambda () (file-exists-p whisper--temp-file)) 5))
      (whisper-run)
      (should (+test-wait-for (lambda () +test-dictate--done) 10)))
    (should-not calls)
    (should (string-suffix-p "> plain" (buffer-string)))))
