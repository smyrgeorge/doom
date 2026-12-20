;;; tests/unit/test-telegram-voice.el -*- lexical-binding: t; -*-
;; config/telegram/voice.el, on the stand-in Telegram and crew (tests/
;; helper-telegram.el), its group linked, voice input stood in for: your
;; voice note in an agent's topic, ✍ on it, downloaded, transcribed in the
;; agent's session (its project's words), the file deleted, heard back
;; replying to it with Send / Cancel; in General, an agent each and All; a
;; reply to a raised hand naming an option; while the agent asks in its
;; session, its answer, not a prompt; at once without confirming;
;; too long, voice input missing, a transcription failing, your chat with
;; the bot: said. The download through curl: the token on its stdin.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-voice--group (plist-get +test-telegram-group :id))

(defvar +test-voice--heard "run the tests" "What voice input hears.")
(defvar +test-voice--error nil "Voice input's error, if any.")
(defvar +test-voice--missing nil "What voice input lacks, if anything.")
(defvar +test-voice--transcribed nil "The files transcribed: (FILE CONTENT BUFFER), the latest first.")

(defmacro +test-voice (&rest body)
  "BODY with the stand-in crew linked, ada's session `ada-session', voice
input and the download stood in for."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+test-voice--heard "run the tests")
           (+test-voice--error nil)
           (+test-voice--missing nil)
           (+test-voice--transcribed nil)
           (+my/telegram-voice-confirm t)
           (+my/telegram-bot-download-function
            (lambda (_path dest callback)
              (with-temp-file dest (insert "OggS"))
              (run-at-time 0 nil callback nil)))
           (ada-session (+test-buffer "ada · builder")))
       (plist-put (+test-telegram-crew-agent "ada") :buffer ada-session)
       (cl-letf (((symbol-function '+my/voice-missing) (lambda () +test-voice--missing))
                 ((symbol-function '+my/voice-transcribe-file)
                  (lambda (file callback)
                    (push (list file (with-temp-buffer (insert-file-contents file) (buffer-string)) (current-buffer))
                          +test-voice--transcribed)
                    (run-at-time 0 nil callback (and (not +test-voice--error) +test-voice--heard) +test-voice--error))))
         (+test-telegram-crew-link)
         (unwind-protect (progn ,@body)
           (clrhash +my/telegram--hands)
           (kill-buffer ada-session))))))

(defun +test-voice--note (&rest args)
  "Your voice note (12 s) in the crew's group (ARGS: `+test-telegram-bot-
message''s): its update's message."
  (plist-get (apply #'+test-telegram-bot-message nil (append args (list :chat +test-telegram-group :voice 12))) :message))

(defun +test-voice--heard-params ()
  "The last \"Heard: \" message the bot sent the group: its params, waited for."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-prefix-p "Heard: " (plist-get params :text)))
                                            (+test-telegram-bot-sent-to +test-voice--group)))
                       "heard back")
  (car (last (seq-filter (lambda (params) (string-prefix-p "Heard: " (plist-get params :text)))
                         (+test-telegram-bot-sent-to +test-voice--group)))))

(defun +test-voice--buttons (params)
  (mapcar (lambda (button) (plist-get button :text))
          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard))))

(defun +test-voice--press (params label)
  (let ((button (seq-find (lambda (button) (equal (plist-get button :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(defun +test-voice--said (regexp)
  "Wait until the bot said something matching REGEXP in the group."
  (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (+test-telegram-bot-sent-to +test-voice--group)))
                       regexp))

(defun +test-voice--sent ()
  (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
          (reverse (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done))))

(ert-deftest telegram-voice/in-an-agent-s-topic ()
  "✍ on it; downloaded, transcribed in ada's session, the file deleted;
heard back replying to it, Send / Cancel; Send: to ada, said, 👀."
  (+test-voice
    (let* ((note (+test-voice--note :thread (+test-telegram-crew-thread "ada")))
           (heard (+test-voice--heard-params)))
      (should (equal (plist-get heard :text) "Heard: run the tests"))
      (should (equal (plist-get heard :message_thread_id) (+test-telegram-crew-thread "ada")))
      (should (equal (plist-get (plist-get heard :reply_parameters) :message_id) (plist-get note :message_id)))
      (should (equal (+test-voice--buttons heard) '("Send" "Cancel")))
      (pcase-let ((`(,file ,content ,buffer) (car +test-voice--transcribed)))
        (should (equal content "OggS"))
        (should (eq buffer ada-session))
        (should-not (file-exists-p file)))
      (should (equal (plist-get (car (plist-get (car (+test-telegram-bot-calls-of "setMessageReaction")) :reaction)) :emoji) "✍"))
      (should-not (+test-voice--sent))
      (+test-voice--press heard "Send")
      (should (equal (+test-voice--sent) '(("ada" "[Telegram] run the tests"))))
      (should (string-search "✓ Sent to ada" (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))
      (should (equal (plist-get (car (plist-get (car (last (+test-telegram-bot-calls-of "setMessageReaction"))) :reaction)) :emoji)
                     "👀")))))

(ert-deftest telegram-voice/cancelled ()
  (+test-voice
    (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
    (+test-voice--press (+test-voice--heard-params) "Cancel")
    (should-not (+test-voice--sent))
    (should (string-search "✓ Not sent" (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))))

(ert-deftest telegram-voice/in-general-an-agent-each ()
  (+test-voice
    (+test-voice--note)
    (let ((heard (+test-voice--heard-params)))
      (should (equal (+test-voice--buttons heard) '("ada" "ken" "All" "Cancel")))
      (+test-voice--press heard "ken"))
    (should (equal (+test-voice--sent) '(("ken" "[Telegram] run the tests"))))))

(ert-deftest telegram-voice/a-reply-to-a-hand-naming-its-option ()
  "A reply to ken's raised hand, \"yes allow it\": Allow offered (and Send
as text); pressed, the hand answered."
  (+test-voice
    (+my/presence-set 'away)
    (unwind-protect
        (progn
          (+test-telegram-crew-raise "ken" "req-1" "wants to run npm test")
          (+test-voice--said "ken (reviewer) wants to run npm test")
          (let* ((hand (seq-find (lambda (params) (plist-get params :reply_markup))
                                 (+test-telegram-bot-sent-to +test-voice--group (+test-telegram-crew-thread "ken"))))
                 (+test-voice--heard "yes, allow it"))
            (+test-voice--note :thread (+test-telegram-crew-thread "ken") :reply-to (plist-get hand :message_id))
            (let ((heard (+test-voice--heard-params)))
              (should (equal (+test-voice--buttons heard) '("Allow" "Send as text" "Cancel")))
              (+test-voice--press heard "Allow")))
          (+test-telegram-wait (lambda () (member '(answer "ken" "Allow") +test-telegram-crew-done)) "answered")
          (should-not (+test-voice--sent)))
      (+my/presence-set 'here))))

(ert-deftest telegram-voice/while-it-asks-its-answer ()
  "ada asking in its session: Send answers it with what you said, not a
prompt."
  (+test-voice
    (+test-telegram-crew-raise "ada" "q-1" "asks: Restore or rebuild?"
                               :kind 'question :options '("Restore" "Rebuild") :takes-text t)
    (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
    (+test-voice--press (+test-voice--heard-params) "Send")
    (should (equal (seq-filter (lambda (done) (eq (car done) 'answer-text)) +test-telegram-crew-done)
                   '((answer-text "ada" "run the tests"))))
    (should-not (+test-voice--sent))
    (should (string-search "✓ Answered ada" (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))))

(ert-deftest telegram-voice/at-once-without-confirming ()
  (+test-voice
    (let ((+my/telegram-voice-confirm nil))
      (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
      (+test-voice--said "\\`Heard: run the tests\n\n✓ Sent to ada\\'"))
    (should (equal (+test-voice--sent) '(("ada" "[Telegram] run the tests"))))))

(ert-deftest telegram-voice/refused-or-failing ()
  "Too long: refused before downloading; voice input missing: said; the
transcription failing: said, the file deleted; nothing heard: said."
  (+test-voice
    (+test-voice--note :thread (+test-telegram-crew-thread "ada") :voice 400)
    (+test-voice--said "Too long: at most 5 minutes")
    (should-not (+test-telegram-bot-calls-of "getFile"))
    (let ((+test-voice--missing "Voice input needs whisper.cpp: run scripts/whisper.sh"))
      (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
      (+test-voice--said "Voice input needs whisper.cpp: run scripts/whisper.sh\\.")
      (should-not (+test-telegram-bot-calls-of "getFile")))
    (let ((+test-voice--error "ffmpeg couldn't read it"))
      (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
      (+test-voice--said "Not heard: ffmpeg couldn't read it\\.")
      (should-not (file-exists-p (car (car +test-voice--transcribed)))))
    (let ((+test-voice--heard "  "))
      (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
      (+test-voice--said "\\`Nothing heard\\.\\'"))
    (should-not (+test-voice--sent))))

(ert-deftest telegram-voice/no-transcription-set ()
  "No transcription set (`+my/telegram-voice-transcribe-function' nil, as
voice.el leaves it): said, nothing downloaded. Set, this config's voice
input does it."
  (+test-voice
    (should (eq +my/telegram-voice-transcribe-function #'+my/voice-transcribe-file))
    (should (eq +my/telegram-voice-missing-function #'+my/voice-missing))
    (let ((+my/telegram-voice-transcribe-function nil)
          (+my/telegram-voice-missing-function nil))
      (+test-voice--note :thread (+test-telegram-crew-thread "ada"))
      (+test-voice--said "\\`Voice notes aren't transcribed in this Emacs: type it instead\\.\\'")
      (should-not (+test-telegram-bot-calls-of "getFile"))
      (should-not +test-voice--transcribed))))

(ert-deftest telegram-voice/in-your-chat-with-the-bot ()
  (+test-voice
    (+test-telegram-bot-message nil :voice 5)
    (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-prefix-p "Voice notes go to a crew's agent" (plist-get params :text)))
                                              (+test-telegram-bot-sent-to 4242)))
                         "said where")
    (should-not (+test-telegram-bot-calls-of "getFile"))))

(ert-deftest telegram-voice/an-option-named ()
  (should (equal (+my/telegram-voice--option "always allow it" '("Allow" "Always allow" "Reject")) "Always allow"))
  (should (equal (+my/telegram-voice--option "Reject." '("Allow" "Reject" :done)) "Reject"))
  (should-not (+my/telegram-voice--option "allow or reject" '("Allow" "Reject")))
  (should-not (+my/telegram-voice--option "disallowed" '("Allow" "Reject"))))

(ert-deftest telegram-voice/downloaded-the-token-on-curl-s-stdin ()
  "curl's command line: -K - alone; its stdin: the file's URL with the
token, where to write it."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/curl-") t)))
         (curl (expand-file-name "curl" dir))
         (dest (expand-file-name "note.oga" dir))
         (+my/telegram-bot-curl-program curl)
         (+my/telegram-bot--token "123:SECRET-TOKEN")
         (done :waiting))
    (with-temp-file curl
      (insert "#!/bin/sh\n"
              "echo \"$*\" > \"$(dirname \"$0\")/args\"\n"
              "cat > \"$(dirname \"$0\")/config\"\n"
              "printf OggS > \"$(dirname \"$0\")/note.oga\"\n"))
    (set-file-modes curl #o755)
    (+my/telegram-bot--curl-download "voice/file_7.oga" dest (lambda (why) (setq done why)))
    (+test-telegram-wait (lambda () (not (eq done :waiting))) "downloaded")
    (should-not done)
    (let ((config (with-temp-buffer (insert-file-contents (expand-file-name "config" dir)) (buffer-string))))
      (should (string-search "url = \"https://api.telegram.org/file/bot123:SECRET-TOKEN/voice/file_7.oga\"" config))
      (should (string-search (format "output = \"%s\"" dest) config)))
    (should (equal (string-trim (with-temp-buffer (insert-file-contents (expand-file-name "args" dir)) (buffer-string)))
                   "-K -"))
    (with-temp-file curl (insert "#!/bin/sh\ncat >/dev/null\necho 'curl: (22) 404 bot123:SECRET-TOKEN' >&2\nexit 22\n"))
    (setq done :waiting)
    (+my/telegram-bot--curl-download "voice/gone.oga" (expand-file-name "gone.oga" dir) (lambda (why) (setq done why)))
    (+test-telegram-wait (lambda () (not (eq done :waiting))) "failed")
    (should (equal done "curl: (22) 404 bot[redacted]"))))
