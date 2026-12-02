;;; $DOOMDIR/config/telegram/topics.el -*- lexical-binding: t; -*-
;; A topic per session in the bot's chat (config/telegram.el, A TOPIC PER
;; SESSION). Loaded from config/telegram.el.
;;
;; With `+my/telegram-topics' and the bot's topics on (getMe says so, asked
;; when the bot starts; M-x +my/telegram-topics-enable turns them on): a
;; session's first message makes its topic, named by its label (config/
;; telegram/sessions.el), and its messages go there, without the label;
;; what you write there, not a reply, answers its question waiting for a
;; text, else is about that session (its next prompt, with
;; `+my/telegram-control' prompt: a 👀 on it says it went).
;; The session ended: its topic renamed "LABEL (ended)"; topics left by an
;; Emacs since gone (`+my/telegram-topics-file'): renamed so when the bot
;; starts. A message to a topic refused (you deleted it): another made; a
;; topic refused twice: topics off until Emacs restarts, said once, the
;; messages sent to the chat itself, labelled.

(defvar +my/telegram-topics--enabled nil
  "Non-nil once Telegram said the bot has topics on (getMe).")
(defvar +my/telegram-topics--off nil
  "Why Telegram refused topics, once it did twice: off until Emacs restarts.")
(defvar +my/telegram-topics--refused 0 "Topics Telegram refused since Emacs started.")
(defvar +my/telegram-topics--threads (make-hash-table :test #'eq)
  "Each session's topic: its buffer → the topic's message_thread_id.")
(defvar +my/telegram-topics--sessions (make-hash-table)
  "Each topic made since Emacs started: its message_thread_id → its session
\(a buffer), or its label once the session ended.")
(defvar +my/telegram-topics--waiting (make-hash-table :test #'eq)
  "Sessions whose topic is being made: buffer → the deliveries waiting for
it, the latest first.")

(defconst +my/telegram-topics--colors
  '(("🟣" . 13338331) ("🔵" . 7322096) ("🟢" . 9367192) ("🟡" . 16766590) ("🟠" . 16766590) ("🔴" . 16478047))
  "A topic's icon colour by its session's marker: Telegram takes only six.")

(defun +my/telegram-topics-p ()
  "Non-nil if sessions' messages go to their topics now."
  (and +my/telegram-topics +my/telegram-topics--enabled (not +my/telegram-topics--off) t))

(defun +my/telegram-topics--name (label &optional ended)
  "A topic's name: LABEL, \"(ended)\" after it if ENDED; 128 characters at
most (Telegram's)."
  (let ((name (if ended (format "%s (ended)" label) label)))
    (substring name 0 (min 128 (length name)))))

;; A SESSION'S TOPIC
(defun +my/telegram-topics--thread (session deliver)
  "SESSION's messages' topic, given to DELIVER: its own, made on its first
message; nil while topics are off (`+my/telegram-bot-thread-function')."
  (cond ((not (+my/telegram-topics-p)) (funcall deliver nil))
        ((gethash session +my/telegram-topics--threads)
         (funcall deliver (gethash session +my/telegram-topics--threads)))
        ((gethash session +my/telegram-topics--waiting)
         (push deliver (gethash session +my/telegram-topics--waiting)))
        (t (puthash session (list deliver) +my/telegram-topics--waiting)
           (+my/telegram-topics--make session))))

(defun +my/telegram-topics--make (session)
  "SESSION's topic made, then the messages waiting for it sent there. Not
made: refused (said, `+my/telegram-topics--refuse'), or the network down
\(made with its next message); they go to the chat itself."
  (let ((color (alist-get (+my/telegram-session-marker session) +my/telegram-topics--colors nil nil #'equal)))
    (+my/telegram-bot--enqueue
     "createForumTopic"
     (append (list :chat_id (plist-get (+my/telegram-bot-pairing) :chat-id)
                   :name (+my/telegram-topics--name (+my/telegram-session-label session)))
             (and color (list :icon_color color)))
     (lambda (answer)
       (let ((thread (plist-get (plist-get answer :result) :message_thread_id))
             (waiting (reverse (gethash session +my/telegram-topics--waiting))))
         (remhash session +my/telegram-topics--waiting)
         (cond ((and thread (buffer-live-p session))
                (puthash session thread +my/telegram-topics--threads)
                (puthash thread session +my/telegram-topics--sessions)
                (+my/telegram-topics--save))
               (thread (+my/telegram-topics--rename thread (+my/telegram-topics--name "A session" t)))
               (answer (+my/telegram-topics--refuse (or (plist-get answer :description) "refused"))))
         (dolist (deliver waiting)
           (funcall deliver (and (buffer-live-p session) thread))))))))

(defun +my/telegram-topics--refuse (why)
  "Telegram refused a topic (WHY): the second time, topics off until Emacs
restarts, said once."
  (when (and (>= (cl-incf +my/telegram-topics--refused) 2) (not +my/telegram-topics--off))
    (setq +my/telegram-topics--off why)
    (message "Telegram bot: topics refused (%s): messages to the bot's chat itself until Emacs restarts" why)
    (let ((+my/telegram-bot--reply-thread nil))
      (+my/telegram-bot-say (format "Telegram refused a topic (%s): your agents' messages come here, labelled, until Emacs restarts."
                                    why)))))

(defun +my/telegram-topics--failed-h (session thread why)
  "A message to SESSION's topic THREAD refused (WHY;
`+my/telegram-bot-thread-failed-functions'): that topic forgotten (its
next message makes another), the refusal counted."
  (when (eql (gethash session +my/telegram-topics--threads) thread)
    (remhash session +my/telegram-topics--threads))
  (remhash thread +my/telegram-topics--sessions)
  (+my/telegram-topics--save)
  (+my/telegram-topics--refuse why))

(defun +my/telegram-topics--rename (thread name)
  (+my/telegram-bot--enqueue "editForumTopic"
                             (list :chat_id (plist-get (+my/telegram-bot-pairing) :chat-id)
                                   :message_thread_id thread :name name)
                             #'ignore))

;; YOUR MESSAGE IN A TOPIC
(defun +my/telegram-topics--about (thread)
  "What your message in topic THREAD is about
\(`+my/telegram-bot-thread-about-function'): a question there waiting for a
text, what it's about; else its session, (:session BUFFER :topic THREAD);
its session ended, (:ended LABEL); a topic not made since Emacs started,
nil."
  (let ((what (gethash thread +my/telegram-topics--sessions))
        (waiting (+my/telegram-bot-waiting-text thread)))
    (cond (waiting (plist-get (gethash waiting +my/telegram-bot--handles) :about))
          ((buffer-live-p what) (list :session what :topic thread))
          (what (list :ended (and (stringp what) what))))))

(defun +my/telegram-topics--message-h (message about)
  "Your MESSAGE (ABOUT what), none took it: in a topic whose session ended,
or from before Emacs started, said; in the chat itself, not a reply,
while sessions have topics: where to write. Non-nil if taken
\(`+my/telegram-bot-message-functions', after the others)."
  (let ((thread (plist-get message :message_thread_id))
        (replied (+my/telegram-bot--replied message)))
    (cond ((string-prefix-p "/" (string-trim (or (plist-get message :text) ""))) nil)
          ((plist-member about :ended)
           (+my/telegram-bot-say (format "%s has ended: /status lists the sessions running."
                                         (or (plist-get about :ended) "This topic's session")))
           t)
          ((and thread (not about) (not replied))
           (+my/telegram-bot-say "This topic's session isn't running (from before Emacs started?): /status lists those that are.")
           t)
          ((and (not thread) (not about) (not replied) (+my/telegram-topics-p))
           (+my/telegram-bot-say "To reach an agent, write in its topic, or send /to NAME TEXT (/status numbers them).")
           t))))

;; A SESSION ENDED
(defun +my/telegram-topics--ended-h ()
  "A session's buffer killed (`kill-buffer-hook'): its topic renamed as
ended."
  (when-let* ((thread (gethash (current-buffer) +my/telegram-topics--threads)))
    (let ((label (+my/telegram-session-label (current-buffer))))
      (remhash (current-buffer) +my/telegram-topics--threads)
      (puthash thread label +my/telegram-topics--sessions)
      (+my/telegram-topics--rename thread (+my/telegram-topics--name label t))
      (+my/telegram-topics--save))))

;; KEPT (topics left by an Emacs since gone)
(defun +my/telegram-topics--save ()
  "The topics of sessions running, in `+my/telegram-topics-file'."
  (let (live)
    (maphash (lambda (session thread) (push (cons thread (+my/telegram-session-label session)) live))
             +my/telegram-topics--threads)
    (ignore-errors
      (make-directory (file-name-directory +my/telegram-topics-file) t)
      (with-temp-file +my/telegram-topics-file
        (insert ";; The bot's topics of sessions running (config/telegram/topics.el).\n")
        (prin1 live (current-buffer))
        (insert "\n")))))

(defun +my/telegram-topics--leftovers ()
  "Topics `+my/telegram-topics-file' keeps that no session here has: renamed
as ended (their Emacs gone), the file kept to the rest."
  (let ((kept (and (file-readable-p +my/telegram-topics-file)
                   (ignore-errors (with-temp-buffer
                                    (insert-file-contents +my/telegram-topics-file)
                                    (read (current-buffer)))))))
    (pcase-dolist (`(,thread . ,label) kept)
      (unless (buffer-live-p (gethash thread +my/telegram-topics--sessions))
        (+my/telegram-topics--rename thread (+my/telegram-topics--name label t))))
    (when kept (+my/telegram-topics--save))))

;; ON OR OFF
(defun +my/telegram-topics--check (&optional then)
  "Ask Telegram whether the bot has topics on (getMe); THEN called with the
answer (t or nil), once it comes."
  (+my/telegram-bot-call
   "getMe" nil
   (lambda (answer)
     (when (plist-get answer :ok)
       (setq +my/telegram-topics--enabled (and (plist-get (plist-get answer :result) :has_topics_enabled) t))
       (when +my/telegram-topics--enabled
         (+my/telegram-topics--leftovers)))
     (when then (funcall then (and (plist-get answer :ok) +my/telegram-topics--enabled))))))

(defun +my/telegram-topics--start-h ()
  "The bot started (`+my/telegram-bot-started-functions'): topics on or off."
  (when +my/telegram-topics
    (+my/telegram-topics--check)))

(defun +my/telegram-topics-enable ()
  "Turn the bot's topics on (setMySettings, its topics listed on the side),
then check: each session's messages in a topic of their own."
  (interactive)
  (unless (+my/telegram-bot-paired-p)
    (user-error "The Telegram bot isn't set up: M-x +my/telegram-bot-setup"))
  (+my/telegram-bot-call
   "setMySettings" (list :has_topics_enabled t :has_topic_sidebar t)
   (lambda (answer)
     (if (not (plist-get answer :ok))
         (message "Telegram bot: topics not turned on (%s): turn them on in @BotFather, then M-x +my/telegram-topics-enable"
                  (+my/telegram-bot-redact (or (plist-get answer :description) "no answer")))
       (setq +my/telegram-topics--off nil
             +my/telegram-topics--refused 0)
       (+my/telegram-topics--check
        (lambda (on)
          (message (if on "Telegram bot: topics on: each session's messages in a topic of their own"
                     "Telegram bot: Telegram took it, but says topics are still off: turn them on in @BotFather"))))))))

(setq +my/telegram-bot-thread-function #'+my/telegram-topics--thread
      +my/telegram-bot-thread-about-function #'+my/telegram-topics--about)
(add-hook '+my/telegram-bot-thread-failed-functions #'+my/telegram-topics--failed-h)
(add-hook '+my/telegram-bot-message-functions #'+my/telegram-topics--message-h 90)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-topics--start-h)
(add-hook 'kill-buffer-hook #'+my/telegram-topics--ended-h)
