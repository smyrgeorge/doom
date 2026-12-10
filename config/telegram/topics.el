;;; $DOOMDIR/config/telegram/topics.el -*- lexical-binding: t; -*-
;; A topic per session in the bot's chat (config/telegram.el, A TOPIC PER
;; SESSION). Loaded from config/telegram.el.
;;
;; With `+my/telegram-topics' and the bot's topics on (the bot turns them on
;; by itself, setMySettings, when it starts and once paired; getMe says
;; whether they are; M-x +my/telegram-topics-enable, again by hand): a
;; session's first message makes its topic, named by its label (config/
;; telegram/sessions.el), and its messages go there, without the label;
;; what you write there, not a reply, answers its question waiting for a
;; text, else is about that session (its next prompt, with
;; `+my/telegram-control' prompt: a 👀 on it says it went).
;; The session ended: its topic renamed "LABEL (ended)"; topics left by an
;; Emacs since gone: renamed so when the bot starts. Ended ones deleted
;; (their messages too) `+my/telegram-topics-delete-after' days later, when
;; the bot starts and every hour; /clean and M-x +my/telegram-topics-clean:
;; all of them, now. The topics made are kept, with the bot's id and when
;; each session ended, in `+my/telegram-topics-file' (another bot's
;; ignored); the bot forgotten, they are too. A message to a topic refused
;; (you deleted it): another made; a topic refused twice: topics off until
;; Emacs restarts, said once, the messages sent to the chat itself,
;; labelled.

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
(defvar +my/telegram-topics--kept (make-hash-table)
  "The topics made, as `+my/telegram-topics-file' keeps them: message_thread_id
→ (LABEL . ENDED), ENDED when its session ended (`float-time'), nil while
it runs.")
(defvar +my/telegram-topics--read nil "Non-nil once `+my/telegram-topics-file' was read.")
(defvar +my/telegram-topics--timer nil "The hourly deletion of ended topics.")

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
                (+my/telegram-topics--keep thread (+my/telegram-session-label session) nil))
               (thread (+my/telegram-topics--rename thread (+my/telegram-topics--name "A session" t))
                       (+my/telegram-topics--keep thread "A session" (float-time)))
               (answer (+my/telegram-topics--refuse (or (plist-get answer :description) "refused"))))
         (dolist (deliver waiting)
           (funcall deliver (and (buffer-live-p session) thread))))))))

(defun +my/telegram-topics--refuse (why)
  "Telegram refused a topic (WHY): the second time, topics off until Emacs
restarts, said once."
  (when (and (>= (cl-incf +my/telegram-topics--refused) 2) (not +my/telegram-topics--off))
    (setq +my/telegram-topics--off why)
    (message "Telegram bot: topics refused (%s): messages to the bot's chat itself until Emacs restarts" why)
    (let ((+my/telegram-bot--reply-chat nil)
          (+my/telegram-bot--reply-thread nil))
      (+my/telegram-bot-say (format "Telegram refused a topic (%s): your agents' messages come here, labelled, until Emacs restarts."
                                    why)))))

(defun +my/telegram-topics--failed-h (session thread why)
  "A message to SESSION's topic THREAD refused (WHY;
`+my/telegram-bot-thread-failed-functions'): that topic forgotten (its
next message makes another), the refusal counted."
  (when (eql (gethash session +my/telegram-topics--threads) thread)
    (remhash session +my/telegram-topics--threads))
  (remhash thread +my/telegram-topics--sessions)
  (remhash thread +my/telegram-topics--kept)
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
its session ended (here, or in an Emacs since gone), (:ended LABEL); a
topic Emacs didn't make, nil."
  (+my/telegram-topics--read)
  (let ((what (gethash thread +my/telegram-topics--sessions))
        (kept (gethash thread +my/telegram-topics--kept))
        (waiting (+my/telegram-bot-waiting-text thread)))
    (cond (waiting (plist-get (gethash waiting +my/telegram-bot--handles) :about))
          ((buffer-live-p what) (list :session what :topic thread))
          ((stringp what) (list :ended what))
          (kept (list :ended (car kept)))
          (what (list :ended nil)))))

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
      (+my/telegram-topics--keep thread label (float-time)))))

;; KEPT (in `+my/telegram-topics-file', with the bot's id)
(defun +my/telegram-topics--read ()
  "The topics `+my/telegram-topics-file' keeps, once, into
`+my/telegram-topics--kept' (those known here win); another bot's, or none
paired: nothing."
  (when (and (not +my/telegram-topics--read) (+my/telegram-bot-id))
    (setq +my/telegram-topics--read t)
    (let ((file (and (file-readable-p +my/telegram-topics-file)
                     (ignore-errors (with-temp-buffer
                                      (insert-file-contents +my/telegram-topics-file)
                                      (read (current-buffer)))))))
      (when (and (plist-member file :bot-id) (equal (plist-get file :bot-id) (+my/telegram-bot-id)))
        (pcase-dolist (`(,thread ,label ,ended) (plist-get file :topics))
          (unless (gethash thread +my/telegram-topics--kept)
            (puthash thread (cons label ended) +my/telegram-topics--kept)))))))

(defun +my/telegram-topics--save ()
  "The topics kept, in `+my/telegram-topics-file', with the bot's id."
  (+my/telegram-topics--read)
  (let (topics)
    (maphash (lambda (thread entry) (push (list thread (car entry) (cdr entry)) topics))
             +my/telegram-topics--kept)
    (ignore-errors
      (make-directory (file-name-directory +my/telegram-topics-file) t)
      (with-temp-file +my/telegram-topics-file
        (insert ";; The bot's topics (config/telegram/topics.el): no secret.\n")
        (prin1 (list :bot-id (+my/telegram-bot-id) :topics (sort topics (lambda (a b) (< (car a) (car b)))))
               (current-buffer))
        (insert "\n")))))

(defun +my/telegram-topics--keep (thread label ended)
  "Topic THREAD kept: LABEL, ENDED when its session ended (nil: it runs)."
  (+my/telegram-topics--read)
  (puthash thread (cons label ended) +my/telegram-topics--kept)
  (+my/telegram-topics--save))

(defun +my/telegram-topics--leftovers ()
  "Topics kept as running whose session isn't here (their Emacs gone):
renamed as ended, ended now."
  (+my/telegram-topics--read)
  (let (left)
    (maphash (lambda (thread entry)
               (unless (or (cdr entry) (buffer-live-p (gethash thread +my/telegram-topics--sessions)))
                 (push (cons thread (car entry)) left)))
             +my/telegram-topics--kept)
    (pcase-dolist (`(,thread . ,label) left)
      (+my/telegram-topics--rename thread (+my/telegram-topics--name label t))
      (puthash thread (cons label (float-time)) +my/telegram-topics--kept))
    (when left (+my/telegram-topics--save))))

;; ENDED ONES DELETED
(defun +my/telegram-topics--ended (&optional before)
  "The ended topics' threads (ended before BEFORE, a `float-time', if given)."
  (+my/telegram-topics--read)
  (let (ended)
    (maphash (lambda (thread entry)
               (when (and (cdr entry) (or (not before) (< (cdr entry) before)))
                 (push thread ended)))
             +my/telegram-topics--kept)
    (sort ended #'<)))

(defun +my/telegram-topics--delete (threads &optional then)
  "THREADS (topics) deleted, their messages too; THEN called with how many
went once Telegram answered for each. One gone already (deleted by hand):
forgotten too."
  (let ((left (length threads)) (deleted 0))
    (if (null threads)
        (when then (funcall then 0))
      (dolist (thread threads)
        (+my/telegram-bot--enqueue
         "deleteForumTopic"
         (list :chat_id (plist-get (+my/telegram-bot-pairing) :chat-id) :message_thread_id thread)
         (lambda (answer)
           (when (or (plist-get answer :ok)
                     (string-match-p "not found\\|thread_id_invalid\\|topic_id_invalid"
                                     (downcase (or (plist-get answer :description) ""))))
             (cl-incf deleted)
             (remhash thread +my/telegram-topics--kept)
             (remhash thread +my/telegram-topics--sessions)
             (+my/telegram-topics--save))
           (when (and (= (cl-decf left) 0) then)
             (funcall then deleted))))))))

(defun +my/telegram-topics--purge ()
  "The topics ended more than `+my/telegram-topics-delete-after' days ago,
deleted (when the bot starts, and every hour)."
  (when (and +my/telegram-topics-delete-after (+my/telegram-bot-paired-p) (+my/telegram-topics-p))
    (+my/telegram-topics--delete
     (+my/telegram-topics--ended (- (float-time) (* 86400 +my/telegram-topics-delete-after))))))

(defun +my/telegram-topics-clean ()
  "Delete every ended session's topic now, its messages too."
  (interactive)
  (unless (+my/telegram-bot-paired-p)
    (user-error "The Telegram bot isn't set up: M-x +my/telegram-bot-setup"))
  (let ((ended (+my/telegram-topics--ended)))
    (cond ((null ended) (message "Telegram bot: no ended session's topic to delete"))
          ((y-or-n-p (format "Delete %d ended session%s topic%s in Telegram, their messages too? "
                             (length ended) (if (cdr ended) "s'" "'s") (if (cdr ended) "s" "")))
           (+my/telegram-topics--delete
            ended (lambda (n) (message "Telegram bot: %d topic%s deleted" n (if (= n 1) "" "s"))))))))

(defun +my/telegram-topics-clean-ask ()
  "/clean: every ended session's topic deleted, asked first (Delete / Keep)."
  (let ((ended (+my/telegram-topics--ended)))
    (if (null ended)
        (+my/telegram-bot-say "No ended session's topic to delete.")
      (let (handle)
        (setq handle
              (+my/telegram-bot-send
               (format "Delete %d ended session%s topic%s, their messages too?"
                       (length ended) (if (cdr ended) "s'" "'s") (if (cdr ended) "s" ""))
               :buttons '((("Delete" . delete) ("Keep" . keep)))
               :callback (lambda (value _about)
                           (if (eq value 'keep)
                               (+my/telegram--settled handle "Kept")
                             (+my/telegram-topics--delete
                              (+my/telegram-topics--ended)
                              (lambda (n)
                                (let ((+my/telegram-bot--reply-thread nil))
                                  (+my/telegram--settled handle (format "Deleted %d" n)))))))))))))

;; THE BOT FORGOTTEN
(defun +my/telegram-topics--forget-h ()
  "The bot forgotten (`+my/telegram-bot-forgotten-functions'): its topics too,
here and in `+my/telegram-topics-file'."
  (dolist (table (list +my/telegram-topics--threads +my/telegram-topics--sessions
                       +my/telegram-topics--waiting +my/telegram-topics--kept))
    (clrhash table))
  (+my/telegram-topics--retry-cancel)
  (setq +my/telegram-topics--enabled nil
        +my/telegram-topics--off nil
        +my/telegram-topics--refused 0
        +my/telegram-topics--read nil)
  (when (file-exists-p +my/telegram-topics-file)
    (delete-file +my/telegram-topics-file)))

;; ON OR OFF
;; On by default: the bot turns its topics on by itself, when it starts and
;; once paired. Telegram out of reach: tried again every
;; `+my/telegram-topics-retry' seconds, until it answers.
(defvar +my/telegram-topics--retry-timer nil
  "The next try at turning the bot's topics on, Telegram out of reach.")

(defun +my/telegram-topics--check (&optional then)
  "Ask Telegram whether the bot has topics on (getMe); THEN called once it
answers, with on or off, or nil: no answer (the network down), or an error."
  (+my/telegram-bot-call
   "getMe" nil
   (lambda (answer)
     (let ((state (and (plist-get answer :ok)
                       (if (plist-get (plist-get answer :result) :has_topics_enabled) 'on 'off))))
       (when state
         (setq +my/telegram-topics--enabled (eq state 'on))
         (when +my/telegram-topics--enabled
           (+my/telegram-topics--leftovers)
           (+my/telegram-topics--purge)))
       (when then (funcall then state answer))))))

(defun +my/telegram-topics--turn-on (then)
  "The bot's topics turned on (setMySettings, listed on the side of its
chat), then checked (getMe); THEN called with nil once they're on, else
why not."
  (+my/telegram-bot-call
   "setMySettings" (list :has_topics_enabled t :has_topic_sidebar t)
   (lambda (answer)
     (if (not (plist-get answer :ok))
         (funcall then (+my/telegram-bot-redact (or (plist-get answer :description) "no answer")))
       (setq +my/telegram-topics--off nil
             +my/telegram-topics--refused 0)
       (+my/telegram-topics--check
        (lambda (state _answer)
          (funcall then (and (not (eq state 'on)) "Telegram took it, but says they're still off"))))))))

(defun +my/telegram-topics--retry-cancel ()
  (when (timerp +my/telegram-topics--retry-timer)
    (cancel-timer +my/telegram-topics--retry-timer))
  (setq +my/telegram-topics--retry-timer nil))

(defun +my/telegram-topics--start-h ()
  "The bot started, or paired (`+my/telegram-bot-started-functions',
`+my/telegram-bot-paired-functions'): its topics on, by default. On
already: nothing to do; off: turned on; Telegram out of reach: asked again
later; refused: said, the sessions' messages in the chat itself,
labelled. `+my/telegram-topics' nil: nothing asked."
  (+my/telegram-topics--retry-cancel)
  (when (and +my/telegram-topics (+my/telegram-bot-paired-p) (+my/telegram-bot-polling-p))
    (+my/telegram-topics--check
     (lambda (state answer)
       (pcase state
         ('on nil)
         ('off (+my/telegram-topics--turn-on
                (lambda (why)
                  (when why
                    (message "Telegram bot: topics not turned on (%s): your agents' messages in its chat itself, labelled. Turn them on in @BotFather, then M-x +my/telegram-topics-enable"
                             why)))))
         (_ (unless answer
              (setq +my/telegram-topics--retry-timer
                    (run-at-time +my/telegram-topics-retry nil #'+my/telegram-topics--start-h)))))))))

(defun +my/telegram-topics-enable ()
  "Turn the bot's topics on now (it does so itself when it starts): after
Telegram refused them, or once turned on in @BotFather."
  (interactive)
  (unless (+my/telegram-bot-paired-p)
    (user-error "The Telegram bot isn't set up: M-x +my/telegram-bot-setup"))
  (+my/telegram-topics--turn-on
   (lambda (why)
     (if why
         (message "Telegram bot: topics not turned on (%s): turn them on in @BotFather, then M-x +my/telegram-topics-enable" why)
       (message "Telegram bot: topics on: each session's messages in a topic of their own")))))

(setq +my/telegram-bot-thread-function #'+my/telegram-topics--thread
      +my/telegram-bot-thread-about-function #'+my/telegram-topics--about)
(add-hook '+my/telegram-bot-thread-failed-functions #'+my/telegram-topics--failed-h)
(add-hook '+my/telegram-bot-message-functions #'+my/telegram-topics--message-h 90)
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-topics--start-h)
(add-hook '+my/telegram-bot-paired-functions #'+my/telegram-topics--start-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-topics--forget-h)
(add-hook 'kill-buffer-hook #'+my/telegram-topics--ended-h)
(unless (timerp +my/telegram-topics--timer)
  (setq +my/telegram-topics--timer (run-with-timer 3600 3600 #'+my/telegram-topics--purge)))
