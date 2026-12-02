;;; tests/unit/test-telegram-topics.el -*- lexical-binding: t; -*-
;; config/telegram/topics.el, on the stand-in Telegram (tests/helper-
;; telegram.el) with topics on: a session's messages in a topic of its own
;; (made once, named by its label, no label on them); yours there its
;; prompt (a 👀 on it) or a waiting question's answer; the bot answering in
;; the topic you wrote in; a session ended, its topic renamed; a topic not
;; known, said; refused, back to the chat itself; topics left by an Emacs
;; gone, renamed. Turned on by the bot itself (started, or paired; out of
;; reach, asked again; refused, said), M-x +my/telegram-topics-enable.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

;; The bot's topics on, as by default (the other files keep them off).
(setq +test-telegram-topics-on t)

(defmacro +test-telegram-topics (names &rest body)
  "BODY on the stand-in Telegram, the bot's topics on and known, paired;
sessions named NAMES (fake agent-shell buffers) bound as `sessions',
killed after."
  (declare (indent 1))
  `(+test-telegram-with
     (setq +test-telegram-bot-topics t)
     (+test-telegram-bot-paired)
     (+test-telegram-wait #'+my/telegram-topics-p "topics on")
     (let ((sessions (mapcar (lambda (name)
                               (let ((buffer (+test-buffer name)))
                                 (with-current-buffer buffer (setq major-mode 'agent-shell-mode))
                                 buffer))
                             ,names))
           (+my/telegram-control 'answer))
       (unwind-protect (progn ,@body)
         (mapc (lambda (buffer) (when (buffer-live-p buffer) (kill-buffer buffer))) sessions)))))

(defun +test-telegram-topics--sent-to (thread)
  "The texts the bot sent to topic THREAD (nil: the chat itself), oldest
first."
  (delq nil (mapcar (lambda (params)
                      (and (eql (plist-get params :message_thread_id) thread) (plist-get params :text)))
                    (reverse +test-telegram-bot-sent))))

(defun +test-telegram-topics--made ()
  "The topics made: createForumTopic's params, oldest first."
  (+test-telegram-bot-calls-of "createForumTopic"))

(defun +test-telegram-replies--text ()
  (plist-get (+test-telegram-bot-last-sent) :text))

(defun +test-telegram-topics--press (label params)
  "Press the button LABEL of PARAMS (a message sent)."
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id))))

(defun +test-telegram-topics--wait-sent (n)
  (+test-telegram-wait (lambda () (>= (length +test-telegram-bot-sent) n)) (format "%d sent" n)))

;; ====== ON OR OFF ======

(defun +test-telegram-topics--labelled-in-the-chat ()
  "A session's message sent: in the chat itself, labelled, no topic made."
  (let ((session (+test-buffer "Claude")))
    (unwind-protect
        (progn
          (with-current-buffer session (setq major-mode 'agent-shell-mode))
          (+my/telegram-bot-send "hello" :session session)
          (+test-telegram-topics--wait-sent 1)
          (should-not (+test-telegram-topics--made))
          (should (string-prefix-p "<b>🟣 Claude" (plist-get (+test-telegram-bot-last-sent) :text))))
      (kill-buffer session))))

(ert-deftest telegram-topics/on-by-itself ()
  "The bot started, its topics off on Telegram: it turns them on
\(setMySettings, listed on the side); a session's first message makes its
topic, unlabelled there. On already: not turned on again.
+my/telegram-topics nil: nothing asked, a session's message in the chat
itself, labelled."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (+test-telegram-wait #'+my/telegram-topics-p "topics on")
    (should (equal (+test-telegram-bot-calls-of "setMySettings") '((:has_topics_enabled t :has_topic_sidebar t))))
    (let ((session (+test-buffer "Claude")))
      (unwind-protect
          (progn
            (with-current-buffer session (setq major-mode 'agent-shell-mode))
            (+my/telegram-bot-send "hello" :session session)
            (+test-telegram-topics--wait-sent 1)
            (should (= (length (+test-telegram-topics--made)) 1))
            (should (equal (+test-telegram-topics--sent-to (gethash session +my/telegram-topics--threads))
                           '("hello"))))
        (kill-buffer session))))
  (+test-telegram-with
    (setq +test-telegram-bot-topics t)
    (+test-telegram-bot-paired)
    (+test-telegram-wait #'+my/telegram-topics-p "topics on")
    (+test-telegram-settle 0.05)
    (should-not (+test-telegram-bot-calls-of "setMySettings")))
  (+test-telegram-with
    (let ((+my/telegram-topics nil))
      (+test-telegram-bot-paired)
      (+test-telegram-settle 0.1)
      (should-not (+test-telegram-bot-calls-of "getMe"))
      (should-not (+test-telegram-bot-calls-of "setMySettings"))
      (should-not (+my/telegram-topics-p))
      (+test-telegram-topics--labelled-in-the-chat))))

(ert-deftest telegram-topics/on-once-paired ()
  "The bot just set up: its topics off until you've paired, then turned
on."
  (+test-telegram-with
    (let (code)
      (cl-letf (((symbol-function 'pop-to-buffer)
                 (lambda (buffer &rest _)
                   (with-current-buffer buffer
                     (goto-char (point-min))
                     (re-search-forward "/start \\([0-9]\\{6\\}\\)")
                     (setq code (match-string 1))))))
        (+my/telegram-bot-setup +test-telegram-bot-token)
        (+test-telegram-wait (lambda () code) "the code shown"))
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling")
      (+test-telegram-settle 0.05)
      (should-not (+test-telegram-bot-calls-of "setMySettings"))
      (let ((inhibit-message t))
        (+test-telegram-bot-message (concat "/start " code))
        (+test-telegram-wait #'+my/telegram-topics-p "topics on"))
      (should (+my/telegram-bot-paired-p))
      (should (equal (+test-telegram-bot-calls-of "setMySettings") '((:has_topics_enabled t :has_topic_sidebar t)))))))

(ert-deftest telegram-topics/out-of-reach-asked-again ()
  "Telegram out of reach when the bot starts (getMe unanswered): asked
again later, the topics turned on once it answers."
  (+test-telegram-with
    (push '("getMe" . network-error) +test-telegram-bot-replies)
    (let ((+my/telegram-topics-retry 0.1))
      (+test-telegram-bot-paired)
      (+test-telegram-wait #'+my/telegram-topics-p "topics on")
      (should-not (assoc "getMe" +test-telegram-bot-replies))
      (should (>= (length (+test-telegram-bot-calls-of "getMe")) 2))
      (should (+test-telegram-bot-calls-of "setMySettings")))))

(ert-deftest telegram-topics/refused-turning-on ()
  "Telegram refusing to turn the bot's topics on: said in Emacs, a
session's message in the chat itself, labelled. M-x
+my/telegram-topics-enable later: on."
  (+test-telegram-with
    (push '("setMySettings" . (:ok nil :error_code 400 :description "Bad Request: not allowed"))
          +test-telegram-bot-replies)
    (let (said)
      (cl-letf (((symbol-function 'message)
                 (lambda (fmt &rest args) (when fmt (push (apply #'format fmt args) said)))))
        (+test-telegram-bot-paired)
        (+test-telegram-wait (lambda ()
                               (seq-find (lambda (m) (string-prefix-p "Telegram bot: topics not turned on (Bad Request: not allowed)" m))
                                         said))
                             "said")
        (should-not (+my/telegram-topics-p))
        (+test-telegram-topics--labelled-in-the-chat)
        (+my/telegram-topics-enable)
        (+test-telegram-wait #'+my/telegram-topics-p "topics on")
        (should (member "Telegram bot: topics on: each session's messages in a topic of their own" said))))))

;; ====== A SESSION'S TOPIC ======

(ert-deftest telegram-topics/a-session-in-its-topic ()
  "A session's first message makes its topic (its label its name, its
marker's colour), every message of its there, unlabelled; another
session, another topic; a message from no session: the chat itself."
  (+test-telegram-topics '("Claude" "Codex")
    (pcase-let ((`(,claude ,codex) sessions))
      (+my/telegram-bot-send "one" :session claude)
      (+my/telegram-bot-send "two" :session claude)
      (+my/telegram-bot-send "three" :session codex)
      (+my/telegram-bot-say "plain")
      (+test-telegram-topics--wait-sent 4)
      (let ((made (+test-telegram-topics--made)))
        (should (= (length made) 2))
        (should (equal (plist-get (car made) :name) (+my/telegram-session-label claude)))
        (should (equal (plist-get (car made) :icon_color) 13338331))
        (should (equal (plist-get (cadr made) :name) (+my/telegram-session-label codex))))
      (let ((claude-thread (gethash claude +my/telegram-topics--threads))
            (codex-thread (gethash codex +my/telegram-topics--threads)))
        (should (and claude-thread codex-thread (/= claude-thread codex-thread)))
        (should (equal (+test-telegram-topics--sent-to claude-thread) '("one" "two")))
        (should (equal (+test-telegram-topics--sent-to codex-thread) '("three")))
        (should (equal (+test-telegram-topics--sent-to nil) '("plain")))
        ;; Its topic made: a later message goes there, none made again.
        (+my/telegram-bot-send "four" :session claude)
        (+test-telegram-topics--wait-sent 5)
        (should (equal (+test-telegram-topics--sent-to claude-thread) '("one" "two" "four")))
        (should (= (length (+test-telegram-topics--made)) 2))))))

(ert-deftest telegram-topics/an-edit-keeps-it-unlabelled ()
  "In a topic, an edit shows no label either."
  (+test-telegram-topics '("Claude")
    (let ((handle (+my/telegram-bot-send "Deploy?" :session (car sessions) :buttons '(("Yes")))))
      (+test-telegram-wait (lambda () (plist-get (gethash handle +my/telegram-bot--handles) :message-id)) "its id")
      (+my/telegram-bot-edit handle "Deployed")
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
      (should (equal (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text) "Deployed")))))

;; ====== YOURS IN A TOPIC ======

(ert-deftest telegram-topics/yours-there-its-prompt ()
  "Written in a session's topic, not a reply: with prompt, its next prompt,
a 👀 on it; with answer, said in that topic it may not."
  (+test-telegram-topics '("Claude")
    (let ((session (car sessions))
          prompted)
      (+my/telegram-bot-send "Done." :session session)
      (+test-telegram-topics--wait-sent 1)
      (let ((thread (gethash session +my/telegram-topics--threads)))
        (+test-telegram-bot-message "and the docs?" :thread thread)
        (+test-telegram-wait (lambda () (seq-find (lambda (text) (string-search "not prompt them" text))
                                                  (+test-telegram-topics--sent-to thread)))
                             "may not, in the topic")
        (cl-letf (((symbol-function '+my/telegram--prompt) (lambda (buffer text) (push (list buffer text) prompted))))
          (let ((+my/telegram-control 'prompt))
            (let ((update (+test-telegram-bot-message "and the docs?" :thread thread)))
              (+test-telegram-wait (lambda () prompted) "prompted")
              (should (equal prompted (list (list session "and the docs?"))))
              (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "setMessageReaction")) "the reaction")
              (should (equal (car (+test-telegram-bot-calls-of "setMessageReaction"))
                             (list :chat_id 4242 :message_id (plist-get (plist-get update :message) :message_id)
                                   :reaction '((:type "emoji" :emoji "👀"))))))))))))

(ert-deftest telegram-topics/a-question-waiting-takes-what-you-write ()
  "A question in the topic waiting for a text: what you write there (not a
reply) answers it, not a prompt; answered, the next goes to the session."
  (+test-telegram-topics '("Claude")
    (let ((session (car sessions))
          answered prompted)
      (cl-letf (((symbol-function '+my/telegram--prompt) (lambda (buffer text) (push (list buffer text) prompted))))
        (let ((+my/telegram-control 'prompt))
          (+my/telegram-bot-send "Its name?" :session session :takes-text t
                                 :about (list :agent-ask (lambda (text) (setq answered text)))
                                 :still (lambda () (not answered)))
          (+test-telegram-topics--wait-sent 1)
          (let ((thread (gethash session +my/telegram-topics--threads)))
            (+test-telegram-bot-message "doom" :thread thread)
            (+test-telegram-wait (lambda () answered) "answered")
            (should (equal answered "doom"))
            (should-not prompted)
            (+test-telegram-bot-message "now the docs" :thread thread)
            (+test-telegram-wait (lambda () prompted) "prompted")
            (should (equal prompted (list (list session "now the docs"))))))))))

(ert-deftest telegram-topics/the-bot-answers-where-you-wrote ()
  "A command in a topic: its answer in that topic; in the chat itself,
there."
  (+test-telegram-topics '("Claude")
    (+my/telegram-bot-send "hi" :session (car sessions))
    (+test-telegram-topics--wait-sent 1)
    (let ((thread (gethash (car sessions) +my/telegram-topics--threads)))
      (+test-telegram-bot-message "/help" :thread thread)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-topics--sent-to thread)) 2)) "/help's answer")
      (should (string-prefix-p "Emacs reaches you here" (cadr (+test-telegram-topics--sent-to thread))))
      (+test-telegram-bot-message "/help")
      (+test-telegram-wait (lambda () (+test-telegram-topics--sent-to nil)) "/help in the chat")
      (should (string-prefix-p "Emacs reaches you here" (car (+test-telegram-topics--sent-to nil)))))))

(ert-deftest telegram-topics/where-to-write ()
  "In the chat itself, not a reply: write in its topic. In a topic not
made since Emacs started: said there."
  (+test-telegram-topics '()
    (+test-telegram-bot-message "hello")
    (+test-telegram-wait (lambda () (+test-telegram-topics--sent-to nil)) "said")
    (should (string-prefix-p "To reach an agent, write in its topic" (car (+test-telegram-topics--sent-to nil))))
    (+test-telegram-bot-message "anyone?" :thread 9999)
    (+test-telegram-wait (lambda () (+test-telegram-topics--sent-to 9999)) "said there")
    (should (string-prefix-p "This topic's session isn't running" (car (+test-telegram-topics--sent-to 9999))))))

;; ====== ENDED ======

(ert-deftest telegram-topics/a-session-ended ()
  "Its buffer killed: its topic renamed LABEL (ended); written there: said
it has ended."
  (+test-telegram-topics '("Claude")
    (let* ((session (car sessions))
           (label (+my/telegram-session-label session)))
      (+my/telegram-bot-send "hi" :session session)
      (+test-telegram-topics--wait-sent 1)
      (let ((thread (gethash session +my/telegram-topics--threads)))
        (kill-buffer session)
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editForumTopic")) "renamed")
        (should (equal (car (+test-telegram-bot-calls-of "editForumTopic"))
                       (list :chat_id 4242 :message_thread_id thread :name (format "%s (ended)" label))))
        (+test-telegram-bot-message "still there?" :thread thread)
        (+test-telegram-wait (lambda () (= (length (+test-telegram-topics--sent-to thread)) 2)) "said")
        (should (equal (cadr (+test-telegram-topics--sent-to thread))
                       (format "%s has ended: /status lists the sessions running." label)))))))

(ert-deftest telegram-topics/left-by-an-emacs-gone ()
  "Topics kept in the file, of no session here: renamed as ended when the
bot starts; the file then keeps only this Emacs's."
  (+test-telegram-with
    (make-directory (file-name-directory +my/telegram-topics-file) t)
    (with-temp-file +my/telegram-topics-file
      (prin1 '(:bot-id 777000 :topics ((555 "🟣 Claude · old" nil))) (current-buffer)))
    (setq +test-telegram-bot-topics t)
    (+test-telegram-bot-paired)
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editForumTopic")) "renamed")
    (should (equal (car (+test-telegram-bot-calls-of "editForumTopic"))
                   '(:chat_id 4242 :message_thread_id 555 :name "🟣 Claude · old (ended)")))
    ;; Kept as ended now (deleted days later); written there: said it ended.
    (let ((kept (with-temp-buffer (insert-file-contents +my/telegram-topics-file) (read (current-buffer)))))
      (should (equal (plist-get kept :bot-id) 777000))
      (should (numberp (nth 2 (car (plist-get kept :topics))))))
    (+test-telegram-bot-message "hello?" :thread 555)
    (+test-telegram-wait (lambda () (+test-telegram-topics--sent-to 555)) "said")
    (should (equal (car (+test-telegram-topics--sent-to 555))
                   "🟣 Claude · old has ended: /status lists the sessions running."))))

(ert-deftest telegram-topics/another-bot-s-ignored ()
  "Topics kept for another bot (one forgotten, a new one set up): left
alone."
  (+test-telegram-with
    (make-directory (file-name-directory +my/telegram-topics-file) t)
    (with-temp-file +my/telegram-topics-file
      (prin1 '(:bot-id 1 :topics ((555 "🟣 Claude · old" nil) (556 "🔵 Codex" 1.0))) (current-buffer)))
    (setq +test-telegram-bot-topics t)
    (+test-telegram-bot-paired)
    (+test-telegram-wait #'+my/telegram-topics-p "topics on")
    (+test-telegram-settle 0.1)
    (should-not (+test-telegram-bot-calls-of "editForumTopic"))
    (should-not (+test-telegram-bot-calls-of "deleteForumTopic"))))

;; ====== ENDED ONES DELETED ======

(ert-deftest telegram-topics/ended-deleted-days-later ()
  "When the bot starts: topics ended more than +my/telegram-topics-delete-after
days ago deleted (their messages too), forgotten; newer ones kept; nil:
none deleted."
  (+test-telegram-with
    (let ((old (- (float-time) (* 86400 10)))
          (recent (- (float-time) 86400)))
      (make-directory (file-name-directory +my/telegram-topics-file) t)
      (with-temp-file +my/telegram-topics-file
        (prin1 `(:bot-id 777000 :topics ((501 "🟣 a" ,old) (502 "🔵 b" ,recent))) (current-buffer)))
      (setq +test-telegram-bot-topics t)
      (let ((+my/telegram-topics-delete-after 7))
        (+test-telegram-bot-paired)
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "deleteForumTopic")) "deleted")
        (+test-telegram-settle 0.1)
        (should (equal (+test-telegram-bot-calls-of "deleteForumTopic") '((:chat_id 4242 :message_thread_id 501))))
        (should (equal (mapcar #'car (plist-get (with-temp-buffer (insert-file-contents +my/telegram-topics-file)
                                                                  (read (current-buffer)))
                                                :topics))
                       '(502))))))
  (+test-telegram-with
    (make-directory (file-name-directory +my/telegram-topics-file) t)
    (with-temp-file +my/telegram-topics-file
      (prin1 `(:bot-id 777000 :topics ((501 "🟣 a" 1.0))) (current-buffer)))
    (setq +test-telegram-bot-topics t)
    (let ((+my/telegram-topics-delete-after nil))
      (+test-telegram-bot-paired)
      (+test-telegram-wait #'+my/telegram-topics-p "topics on")
      (+test-telegram-settle 0.1)
      (should-not (+test-telegram-bot-calls-of "deleteForumTopic")))))

(ert-deftest telegram-topics/clean ()
  "/clean: asked first; Keep, nothing deleted; Delete, every ended topic
deleted (one deleted by hand already: forgotten too), the question says
how many; none ended: said."
  (+test-telegram-topics '("Claude" "Codex")
    (let ((+my/telegram-topics-delete-after nil))
      (+test-telegram-bot-message "/clean")
      (+test-telegram-wait (lambda () (equal (+test-telegram-replies--text) "No ended session's topic to delete."))
                           "none")
      (pcase-dolist (session sessions)
        (+my/telegram-bot-send "hi" :session session))
      (+test-telegram-topics--wait-sent 3)
      (let ((threads (mapcar (lambda (s) (gethash s +my/telegram-topics--threads)) sessions)))
        (mapc #'kill-buffer sessions)
        (setq +test-telegram-bot-replies
              (list (cons "deleteForumTopic"
                          (lambda (params)
                            (if (eql (plist-get params :message_thread_id) (cadr threads))
                                '(:ok nil :error_code 400 :description "Bad Request: message thread not found")
                              (+test-telegram-bot--ok t))))))
        (+test-telegram-bot-message "/clean")
        (+test-telegram-wait (lambda () (string-prefix-p "Delete 2 ended sessions' topics" (or (+test-telegram-replies--text) "")))
                             "asked")
        (let ((question (+test-telegram-bot-last-sent)))
          (+test-telegram-topics--press "Keep" question)
          (+test-telegram-settle 0.1)
          (should-not (+test-telegram-bot-calls-of "deleteForumTopic"))
          (+test-telegram-bot-message "/clean")
          (+test-telegram-wait (lambda () (> (length (seq-filter (lambda (p) (string-prefix-p "Delete 2" (or (plist-get p :text) "")))
                                                                 +test-telegram-bot-sent))
                                             1))
                               "asked again")
          (+test-telegram-topics--press "Delete" (+test-telegram-bot-last-sent))
          (+test-telegram-wait (lambda () (seq-find (lambda (p) (string-suffix-p "✓ Deleted 2" (or (plist-get p :text) "")))
                                                    (+test-telegram-bot-calls-of "editMessageText")))
                               "deleted 2")
          (should (equal (sort (mapcar (lambda (p) (plist-get p :message_thread_id))
                                       (+test-telegram-bot-calls-of "deleteForumTopic"))
                               #'<)
                         (sort (copy-sequence threads) #'<)))
          (should-not (+my/telegram-topics--ended)))))))

;; ====== THE BOT FORGOTTEN ======

(ert-deftest telegram-topics/forgotten-with-the-bot ()
  "The bot forgotten: its topics too (here and the file), topics off."
  (+test-telegram-topics '("Claude")
    (+my/telegram-bot-send "hi" :session (car sessions))
    (+test-telegram-topics--wait-sent 1)
    (should (file-exists-p +my/telegram-topics-file))
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t))
              ((symbol-function 'message) #'ignore))
      (+my/telegram-bot-forget))
    (should-not (file-exists-p +my/telegram-topics-file))
    (should-not (+my/telegram-topics-p))
    (should (= (hash-table-count +my/telegram-topics--threads) 0))
    (should (= (hash-table-count +my/telegram-topics--kept) 0))))

;; ====== REFUSED ======

(ert-deftest telegram-topics/refused-back-to-the-chat ()
  "A message to its topic refused (deleted in Telegram): sent to the chat
itself, labelled; the next makes another topic. Refused again: topics off
until Emacs restarts, said once."
  (+test-telegram-topics '("Claude")
    (let ((session (car sessions))
          (refuse t))
      (setq +test-telegram-bot-replies
            (list (cons "sendMessage"
                        (lambda (params)
                          (if (and refuse (plist-get params :message_thread_id))
                              (list :ok nil :error_code 400 :description "Bad Request: message thread not found")
                            (+test-telegram-bot--answer "sendMessage" params))))))
      (let ((inhibit-message t))
        (+my/telegram-bot-send "first" :session session)
        (+test-telegram-wait (lambda () (+test-telegram-topics--sent-to nil)) "sent to the chat")
        (should (string-match-p "\\`<b>🟣 Claude[^<]*</b>\nfirst\\'" (car (+test-telegram-topics--sent-to nil))))
        (should (+my/telegram-topics-p))
        (should-not (gethash session +my/telegram-topics--threads))
        (+my/telegram-bot-send "second" :session session)
        (+test-telegram-wait (lambda () (= (length (+test-telegram-topics--made)) 2)) "another topic")
        (+test-telegram-wait (lambda () (seq-find (lambda (text) (string-prefix-p "Telegram refused a topic" text))
                                                  (+test-telegram-topics--sent-to nil)))
                             "said")
        (should-not (+my/telegram-topics-p))
        (+my/telegram-bot-send "third" :session session)
        (+test-telegram-wait (lambda () (seq-find (lambda (text) (string-suffix-p "\nthird" text))
                                                  (+test-telegram-topics--sent-to nil)))
                             "third, in the chat")
        (should (= (length (+test-telegram-topics--made)) 2))))))
