;;; $DOOMDIR/config/telegram/voice.el -*- lexical-binding: t; -*-
;; Your voice notes in a crew's group (config/telegram.el, A CREW'S GROUP):
;; transcribed on this machine, heard back, then sent as if you'd typed
;; them. Loaded from config/telegram.el.
;;
;; A voice note (or an audio file) from you in a linked group: refused at
;; once when longer than `+my/telegram-voice-max-seconds', or there's no
;; transcription here (`+my/telegram-voice-transcribe-function' none, or
;; `+my/telegram-voice-missing-function' saying what it lacks); else a ✍
;; on it, downloaded (bot-http.el: the token on no command line),
;; transcribed (in the agent's session's buffer: its project's names), the
;; file deleted whatever happened. Then "Heard: ..." replying to it, with
;; what to do:
;; - in an agent's topic, or a reply to its message: Send (to it; its
;;   question's answer, while it asks you in its session, as typed there:
;;   config/telegram/crew-talk.el; a reply to one of its several
;;   questions: your words for it, kept, config/telegram/crew-questions.el);
;; - a reply to a message with buttons (a raised hand, cmd/telegram's
;;   question) whose text names one of them: that one, as if pressed (an
;;   agent's, Send as text too);
;; - a reply to cmd/telegram's question waiting for a text: Send (its
;;   answer);
;; - in General: a button per agent awake, and All.
;; Cancel sends nothing. With `+my/telegram-voice-confirm' nil, the first
;; is done at once. Not telega's speech recognition (Telegram Premium, on
;; Telegram's servers): transcribed here. Elsewhere (your chat with the
;; bot), where voice notes go said.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-workspace-live-p "agent-workspace-core")

(defvar +my/telegram-voice-transcribe-function nil
  "Function transcribing a voice note, called with (FILE CALLBACK) in the
agent's session's buffer (its project naming the words): CALLBACK called
with (TEXT nil) once done, or (nil ERROR), ERROR a message; FILE left as
it is. nil: voice notes aren't heard here, said.")

(defvar +my/telegram-voice-missing-function nil
  "Function called with no argument: what transcription lacks here (a
sentence, with how to get it), or nil when it has all it needs.")

(defun +my/telegram-voice--note (message)
  "MESSAGE's voice note or audio file (Telegram's: :file_id :duration
:file_size), or nil."
  (or (plist-get message :voice) (plist-get message :audio)))

(defun +my/telegram-voice--option (text values)
  "The one of VALUES (button labels: strings) TEXT names, as a word, or nil
\(none, or more than one: one inside another counts once, as the longer)."
  (let* ((text (downcase text))
         (named (seq-filter (lambda (value)
                              (and (stringp value)
                                   (string-match-p (concat "\\b" (regexp-quote (downcase value)) "\\b") text)))
                            values))
         (named (seq-remove (lambda (value)
                              (seq-some (lambda (other) (and (not (equal other value))
                                                             (string-search (downcase value) (downcase other))))
                                        named))
                            named)))
    (and (= (length named) 1) (car named))))

;; HEARD
(defun +my/telegram-voice--offer (message chat thread text actions)
  "Heard TEXT from your voice MESSAGE in CHAT's topic THREAD: said,
replying to it, with ACTIONS ((LABEL . FUNCTION)...: each returning what
it did, said under the text) and Cancel; with `+my/telegram-voice-confirm'
nil, the first done at once."
  (let ((heard (format "Heard: %s" text))
        (id (plist-get message :message_id)))
    (if (not +my/telegram-voice-confirm)
        (let ((+my/telegram-bot--reply-chat chat)
              (+my/telegram-bot--reply-thread thread))
          (+my/telegram-bot-send (format "%s\n\n✓ %s" heard (funcall (cdar actions)))
                                 :chat chat :thread thread :reply-to id))
      (let (handle)
        (setq handle
              (+my/telegram-bot-send
               heard :chat chat :thread thread :reply-to id
               :buttons (let ((buttons (append (mapcar (lambda (action) (cons (car action) (car action))) actions)
                                               (list (cons "Cancel" :cancel)))))
                          (if (> (length buttons) 3) (mapcar #'list buttons) (list buttons)))
               :callback (lambda (value _about)
                           (if (eq value :cancel)
                               (+my/telegram-bot-settled handle "Not sent")
                             (+my/telegram-bot-settled handle (funcall (cdr (assoc value actions))))))))))))

(defun +my/telegram-voice--to (message project agents text &optional about)
  "An action: TEXT to AGENTS of PROJECT's crew, as typed there; what it did.
ABOUT (:agent AGENT...: in its topic, or a reply to its message): AGENT
asking you in its session (when it's pressed) gets TEXT as its answer;
a reply to one of its several questions (:hand-question), your words
for it, kept until you Submit them (config/telegram/crew-questions.el)."
  (cond
   ((and (plist-get about :agent) (plist-get about :hand-question))
    (or (+my/telegram--question-words (plist-get about :agent) about text)
        "Kept: Submit under the last question sends them all"))
   ((and (plist-get about :agent) (or (+my/telegram--hand-question-p (plist-get about :agent))
                                      (+my/telegram--hand-questions-sent (plist-get about :agent))))
    (let ((agent (plist-get about :agent)))
      (or (+my/telegram-crew-talk--answer message agent text (plist-get about :hand))
          (format "Answered %s" (agent-workspace-agent-name agent)))))
   (t
    (let ((how (+my/telegram-crew-talk--send project agents text message)))
      (when (seq-some (lambda (entry) (not (stringp (cdr entry)))) how)
        (+my/telegram-bot-react message "👀"))
      (mapconcat (lambda (entry)
                   (if (stringp (cdr entry))
                       (format "Not sent: %s" (cdr entry))
                     (format "Sent to %s" (agent-workspace-agent-name (car entry)))))
                 how "; ")))))

(defun +my/telegram-voice--heard (message project chat thread handle about text)
  "TEXT heard in your voice MESSAGE in PROJECT's group CHAT (topic THREAD),
replying to the bot's HANDLE if any, ABOUT what: what to do with it
offered (see above), or why nothing can be said there."
  (let* ((say (lambda (what) (+my/telegram-bot-send what :chat chat :thread thread)))
         (entry (and handle (gethash handle +my/telegram-bot--handles)))
         (option (and entry (plist-get entry :callback) (not (plist-get entry :answered))
                      (+my/telegram-voice--option text (plist-get entry :values))))
         (agent (plist-get about :agent))
         (ask (plist-get about :agent-ask)))
    (cond
     ((not (member project (and (featurep 'agent-workspace-core) (agent-workspace-crews))))
      (funcall say (format "Heard: %s\n\n%s isn't open in Emacs: open it, then send it again."
                           text (+my/telegram-crew-name project))))
     ((plist-member about :gone)
      (funcall say (format "Heard: %s\n\n%s is no longer in %s." text (plist-get about :gone)
                           (+my/telegram-crew-name project))))
     (option
      (+my/telegram-voice--offer
       message chat thread text
       (append (list (cons option (lambda ()
                                    (funcall (plist-get entry :callback) option (plist-get entry :about))
                                    option)))
               (and agent (list (cons "Send as text" (lambda () (+my/telegram-voice--to message project (list agent) text about))))))))
     (ask
      (+my/telegram-voice--offer message chat thread text (list (cons "Send" (lambda () (funcall ask text) "Answered")))))
     (agent
      (+my/telegram-voice--offer message chat thread text
                                 (list (cons "Send" (lambda () (+my/telegram-voice--to message project (list agent) text about))))))
     ((not thread)
      (let ((awake (seq-filter #'agent-workspace-live-p (agent-workspace-agents project))))
        (if (not awake)
            (funcall say (format "Heard: %s\n\nNo agent of %s is awake." text (+my/telegram-crew-name project)))
          (+my/telegram-voice--offer
           message chat thread text
           (append (mapcar (lambda (agent)
                             (cons (agent-workspace-agent-name agent)
                                   (lambda () (+my/telegram-voice--to message project (list agent) text))))
                           awake)
                   (and (cdr awake)
                        (list (cons "All" (lambda () (+my/telegram-voice--to message project awake text))))))))))
     (t (funcall say (format "Heard: %s\n\nThis topic is no agent's: send it in an agent's topic." text))))))

;; A VOICE NOTE
(defun +my/telegram-voice--transcribe (file agent then)
  "FILE transcribed (`+my/telegram-voice-transcribe-function'), AGENT's
project naming its words; THEN called with (TEXT ERROR)."
  (let ((buffer (and agent (agent-workspace-agent-buffer agent))))
    (with-current-buffer (if (buffer-live-p buffer) buffer (current-buffer))
      (funcall +my/telegram-voice-transcribe-function file then))))

(defun +my/telegram-voice--message-h (message about)
  "Your MESSAGE, a voice note (ABOUT what it replies to, or its topic): in a
linked group, transcribed and heard back (see above); elsewhere, where
voice notes go said. Non-nil if taken (`+my/telegram-bot-message-
functions', before the crew's text)."
  (when-let* ((note (+my/telegram-voice--note message)))
    (let* ((chat (plist-get (plist-get message :chat) :id))
           (project (+my/telegram-group-crew chat))
           (thread (plist-get message :message_thread_id))
           (replied (+my/telegram-bot--replied message))
           (handle (and replied (gethash (+my/telegram-bot--message-key chat replied) +my/telegram-bot--by-message)))
           (about (or about (and project thread (+my/telegram-crew-talk--about chat thread))))
           (missing (and (functionp +my/telegram-voice-missing-function)
                         (funcall +my/telegram-voice-missing-function))))
      (cond
       ((not project)
        (+my/telegram-bot-say "Voice notes go to a crew's agent: send it in its topic, in the crew's group."))
       ((> (or (plist-get note :duration) 0) +my/telegram-voice-max-seconds)
        (+my/telegram-bot-say (format "Too long: at most %d minutes." (/ +my/telegram-voice-max-seconds 60))))
       ((not (functionp +my/telegram-voice-transcribe-function))
        (+my/telegram-bot-say "Voice notes aren't transcribed in this Emacs: type it instead."))
       (missing (+my/telegram-bot-say (format "%s." missing)))
       (t
        (let ((file (make-temp-file "telegram-voice-" nil ".oga"))
              (agent (plist-get about :agent))
              (say (lambda (what) (+my/telegram-bot-send what :chat chat :thread thread :reply-to (plist-get message :message_id)))))
          (+my/telegram-bot-react message "✍")
          (+my/telegram-bot-download
           (plist-get note :file_id) file
           (lambda (why)
             (if why
                 (progn (ignore-errors (delete-file file))
                        (funcall say (format "Not heard: %s." why)))
               (+my/telegram-voice--transcribe
                file agent
                (lambda (text error)
                  (ignore-errors (delete-file file))
                  (let ((text (and text (string-trim text))))
                    (cond (error (funcall say (format "Not heard: %s." error)))
                          ((or (null text) (string-empty-p text)) (funcall say "Nothing heard."))
                          (t (+my/telegram-voice--heard message project chat thread handle about text))))))))))))
      t)))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-voice--message-h -20)
