;;; tests/unit/test-telegram-crews.el -*- lexical-binding: t; -*-
;; config/telegram/crews.el, on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired, you away: a crew's agent raising its hand
;; reaches Telegram with its options, a press answering it (with its key:
;; changed meanwhile, said); "Go to it" alone: in Emacs; lowered in Emacs
;; first: said. A crew's session left to it. Your message to an agent or a
;; role, as yours (the room says from Telegram); a reply to a hand, only
;; with +my/telegram-control prompt. The agent-workspace package's
;; functions stood in for: an agent is a plist here.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +test-telegram-crews--done nil "What the crew was asked, the latest first.")
(defvar +test-telegram-crews--key "req-1" "The raised hand's key now.")

(defmacro +test-telegram-crews (&rest body)
  "BODY on the stand-in Telegram, the bot paired, you away, an agent `ada'
\(builder) in a crew of /proj/, its hand's options Allow and Reject."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+test-telegram-crews--done nil)
           (+test-telegram-crews--key "req-1")
           (+my/telegram-control 'answer)
           (+my/presence-change-functions nil)
           (ada (list :name "ada" :role "builder" :project "/proj/")))
       (+my/presence-set 'away)
       (cl-letf (((symbol-function 'agent-workspace-agent-name) (lambda (agent) (plist-get agent :name)))
                 ((symbol-function 'agent-workspace-agent-role) (lambda (agent) (plist-get agent :role)))
                 ((symbol-function 'agent-workspace-agent-project) (lambda (agent) (plist-get agent :project)))
                 ((symbol-function 'agent-workspace-agent-ask) (lambda (_) (list :key +test-telegram-crews--key)))
                 ((symbol-function 'agent-workspace--ask-key) (lambda (ask) (plist-get ask :key)))
                 ((symbol-function 'agent-workspace-state-text) (lambda (_) "wants to run npm install"))
                 ((symbol-function 'agent-workspace-hand-options)
                  (lambda (_) (list (cons "Allow" #'ignore) (cons "Reject" #'ignore) (cons "Go to it" #'ignore))))
                 ((symbol-function 'agent-workspace-hand-answer)
                  (lambda (agent label key)
                    (unless (equal key +test-telegram-crews--key)
                      (user-error "%s no longer asks that: nothing answered" (plist-get agent :name)))
                    (push (list 'answer (plist-get agent :name) label) +test-telegram-crews--done)))
                 ((symbol-function 'agent-workspace-crews) (lambda () '("/proj/")))
                 ((symbol-function 'agent-workspace--recipients)
                  (lambda (_project text)
                    (if (string-match "\\`#\\(ada\\|builder\\) \\(.*\\)" text)
                        (cons (list ada) (match-string 2 text))
                      (cons nil "No agent or role"))))
                 ((symbol-function 'agent-workspace-send)
                  (lambda (agent text &rest args) (push (append (list 'send (plist-get agent :name) text) args)
                                                         +test-telegram-crews--done)))
                 ((symbol-function 'agent-workspace-room-post)
                  (lambda (_project &rest entry) (push (cons 'room entry) +test-telegram-crews--done))))
         (provide 'agent-workspace-core)
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (clrhash +my/telegram--hands))))))

(defun +test-telegram-crews--press (label)
  (let* ((params (+test-telegram-bot-last-sent))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id))
    (+test-telegram-settle 0.1)))

(defun +test-telegram-crews--wait-sent (n)
  (+test-telegram-wait (lambda () (>= (length +test-telegram-bot-sent) n)) (format "%d sent" n)))

;; ====== A RAISED HAND ======

(ert-deftest telegram-crews/a-hand-answered-from-telegram ()
  "Its options (not Go to it) as buttons; a press answers it, with its key."
  (+test-telegram-crews
    (+my/telegram--crew-state-h ada 'working 'hand)
    (+test-telegram-crews--wait-sent 1)
    (let ((sent (+test-telegram-bot-last-sent)))
      (should (equal (plist-get sent :text) "ada (builder) wants to run npm install"))
      (should (equal (mapcar (lambda (b) (plist-get b :text))
                             (car (plist-get (plist-get sent :reply_markup) :inline_keyboard)))
                     '("Allow" "Reject"))))
    (+test-telegram-crews--press "Allow")
    (should (equal (car +test-telegram-crews--done) '(answer "ada" "Allow")))
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "settled")
    (should (string-suffix-p "✓ Allow" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))))

(ert-deftest telegram-crews/a-hand-that-changed-meanwhile ()
  "Another hand since: nothing answered, said."
  (+test-telegram-crews
    (+my/telegram--crew-state-h ada 'working 'hand)
    (+test-telegram-crews--wait-sent 1)
    (setq +test-telegram-crews--key "req-2")
    (+test-telegram-crews--press "Allow")
    (should-not +test-telegram-crews--done)
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "said")
    (should (string-search "not answered" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))))

(ert-deftest telegram-crews/lowered-in-emacs-first ()
  (+test-telegram-crews
    (+my/telegram--crew-state-h ada 'working 'hand)
    (+test-telegram-crews--wait-sent 1)
    (+my/telegram--crew-state-h ada 'hand 'working)
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "said")
    (should (string-suffix-p "— answered in Emacs" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))))

(ert-deftest telegram-crews/only-go-to-it-in-emacs-and-not-while-here ()
  (+test-telegram-crews
    (cl-letf (((symbol-function 'agent-workspace-hand-options) (lambda (_) (list (cons "Go to it" #'ignore)))))
      (+my/telegram--crew-state-h ada 'working 'hand))
    (+test-telegram-crews--wait-sent 1)
    (should (string-suffix-p "Answer it in Emacs." (plist-get (+test-telegram-bot-last-sent) :text)))
    (should-not (plist-get (+test-telegram-bot-last-sent) :reply_markup))
    (+my/presence-set 'here)
    (+my/telegram--crew-state-h ada 'working 'hand)
    (+test-telegram-settle 0.1)
    (should (= (length +test-telegram-bot-sent) 1))))

(ert-deftest telegram-crews/a-crew-s-session-left-here ()
  (let ((session (+test-buffer "Claude Agent @ ada")))
    (unwind-protect
        (cl-letf (((symbol-function 'agent-workspace-buffer-agent) (lambda (_) 'ada))
                  ((symbol-function 'agent-workspace-agent-buffer) (lambda (_) session)))
          (provide 'agent-workspace-core)
          (should (+my/telegram--crew-session-p session))
          (should (memq #'+my/telegram--crew-session-p +my/telegram-session-own-functions)))
      (kill-buffer session))))

;; ====== YOUR MESSAGE ======

(ert-deftest telegram-crews/your-message-to-an-agent-or-a-role ()
  "As yours: its prompt (queued while it works), the room saying it's from
Telegram; no such agent: said."
  (+test-telegram-crews
    (should (equal (+my/telegram-crew-send "builder" "also fix the docs") "ada (builder)"))
    (should (member '(send "ada" "also fix the docs" :submit t) +test-telegram-crews--done))
    (let ((room (cdar +test-telegram-crews--done)))
      (should (equal (plist-get room :kind) 'you))
      (should (equal (plist-get room :text) "also fix the docs  (from Telegram)")))
    (should-error (+my/telegram-crew-send "nobody" "hi") :type 'user-error)))

(ert-deftest telegram-crews/a-reply-to-a-hand ()
  "With answer: said it may not; with prompt: to the agent."
  (+test-telegram-crews
    (+my/telegram--crew-state-h ada 'working 'hand)
    (+test-telegram-crews--wait-sent 1)
    (let ((id (plist-get (+test-telegram-bot-last-sent) :message_id)))
      (+test-telegram-bot-message "use pnpm" :reply-to id)
      (+test-telegram-crews--wait-sent 2)
      (should (string-search "not prompt them" (plist-get (+test-telegram-bot-last-sent) :text)))
      (setq +my/telegram-control 'prompt)
      (+test-telegram-bot-message "use pnpm" :reply-to id)
      (+test-telegram-crews--wait-sent 3)
      (should (equal (plist-get (+test-telegram-bot-last-sent) :text) "→ ada (builder)"))
      (should (member '(send "ada" "use pnpm" :submit t) +test-telegram-crews--done)))))
