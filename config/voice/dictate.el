;;; $DOOMDIR/config/voice/dictate.el -*- lexical-binding: t; -*-
;; The key (SPC i v) and where the text goes: where the cursor was, your
;; agent's prompt, a terminal; copied in a read-only buffer. Loaded from
;; config/voice.el, once whisper.el is.

(require 'whisper)

;; ====== THE KEY ======

(defvar +my/voice--send nil
  "Non-nil: the text of the recording under way is sent (C-u, agent-shell).")

(defvar +my/voice--send-next nil
  "What `+my/voice--send' is for the recording starting (nil from M-x
whisper-run).")

(defun +my/voice-dictate (&optional send)
  "Record; again, stop and transcribe: the text lands where the cursor was
when recording started. In agent-shell, into its prompt, not sent; with
SEND (\\[universal-argument]), sent. While it transcribes, asks to cancel."
  (interactive "P")
  (unless (or (whisper-recording-p) (whisper-transcribing-p))
    (setq +my/voice--send-next (and send t)))
  (unwind-protect (whisper-run)
    (setq +my/voice--send-next nil)))

(defun +my/voice--start-h ()
  "As a recording starts: whether its text is sent."
  (setq +my/voice--send +my/voice--send-next))

(add-hook 'whisper-before-transcription-hook #'+my/voice--start-h)

;; ====== THE TEXT ======

;; whisper-cli says a segment a line, and [BLANK_AUDIO] for silence: one
;; text, as typed.
(defun +my/voice--clean-h ()
  "In whisper.el's output: its lines as one text, silence's marks dropped."
  (let ((text (+my/voice--text (buffer-string))))
    (erase-buffer)
    (insert text)))

(add-hook 'whisper-after-transcription-hook #'+my/voice--clean-h)

(defun +my/voice--spaced (text)
  "TEXT with a space before it when it follows a word or a mark at point,
and after it when a word follows."
  (concat (if (and (not (bolp)) (memq (char-syntax (char-before)) '(?w ?_ ?. ?\))))
              " " "")
          text
          (if (and (not (eobp)) (memq (char-syntax (char-after)) '(?w ?_ ?\()))
              " " "")))

;; ====== WHERE IT GOES ======

;; whisper.el inserts it at its marker, where recording started (a terminal
;; gets it typed). Instead: agent-shell's prompt; in a read-only buffer (or
;; read-only text: a transcript's), copied rather than whisper.el's error.
(remove-hook 'whisper-before-transcription-hook #'whisper--check-buffer-read-only-p)

(defun +my/voice--insert-a (insert text)
  "Around `whisper--insert-text' (INSERT), at its marker: TEXT where it
goes (see above)."
  (cond ((derived-mode-p 'agent-shell-mode)
         (+my/voice--into-agent-shell (current-buffer) text))
        ((memq major-mode '(ghostel-mode vterm-mode eat-mode exwm-mode))
         (funcall insert text))
        (buffer-read-only (+my/voice--copy text))
        (t (condition-case nil
               (funcall insert (+my/voice--spaced text))
             ((buffer-read-only text-read-only) (+my/voice--copy text))))))

(advice-add 'whisper--insert-text :around #'+my/voice--insert-a)

(defun +my/voice--copy (text)
  "TEXT copied (it can't go in here), and said."
  (kill-new text)
  (message "Voice input: read-only here, copied: %s" (truncate-string-to-width text 60 nil nil "…")))

(declare-function agent-shell--prompt-input-start "agent-shell-prompt")
(declare-function agent-shell-insert "agent-shell")
(declare-function agent-shell-prompt-queue "agent-shell-prompt-queue")
(declare-function agent-shell-subscribe-to "agent-shell")
(declare-function agent-shell-unsubscribe "agent-shell")
(declare-function shell-maker-busy "shell-maker")

;; The agent's prompt, whichever line recording started on (the transcript
;; above it too): at its end, as typed, not sent. With C-u, sent (queued
;; while the agent works: sent once it's done). While the agent works and
;; its prompt isn't there, the text waits and goes in once it's back.
(defun +my/voice--into-agent-shell (shell text)
  "TEXT into SHELL's prompt (see above)."
  (with-current-buffer shell
    (cond (+my/voice--send
           (if (shell-maker-busy)
               (progn (agent-shell-prompt-queue text)
                      (message "Voice input: queued, sent once the agent is done"))
             (agent-shell-insert :text text :submit t :no-focus t :shell-buffer shell)))
          ((agent-shell--prompt-input-start)
           (+my/voice--prompt-insert text))
          (t
           (let (token)
             (setq token
                   (agent-shell-subscribe-to
                    :shell-buffer shell :event 'prompt-ready
                    :on-event (lambda (_event)
                                (when (buffer-live-p shell)
                                  (with-current-buffer shell
                                    (agent-shell-unsubscribe :subscription token)
                                    (+my/voice--prompt-insert text)
                                    (dolist (window (get-buffer-window-list shell nil t))
                                      (set-window-point window (point-max)))))))))
           (message "Voice input: into the prompt once the agent is done")))))

(defun +my/voice--prompt-insert (text)
  "TEXT at the end of the current agent-shell's prompt, point after it."
  (goto-char (point-max))
  (insert (+my/voice--spaced text)))
