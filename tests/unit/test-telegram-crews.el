;;; tests/unit/test-telegram-crews.el -*- lexical-binding: t; -*-
;; config/telegram/crews.el, on the stand-in Telegram and crew (tests/
;; helper-telegram.el), its group linked, you away: a crew's agent raising
;; its hand reaches its topic with its options, a press answering it (with
;; its key: changed meanwhile, said); "Go to it" alone: in Emacs; lowered
;; in Emacs first: said; here (a turn not from Telegram), or the crew not
;; linked: nothing.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-telegram-crews--group (plist-get +test-telegram-group :id))

(defmacro +test-telegram-crews (&rest body)
  "BODY with the stand-in crew linked, you away."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions nil))
       (+test-telegram-crew-link)
       (+my/presence-set 'away)
       (unwind-protect (progn ,@body)
         (+my/presence-set 'here)
         (clrhash +my/telegram--hands)))))

(defun +test-telegram-crews--hand (name)
  "The hand sent to agent NAME's topic: its params, waited for."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-search " wants " (plist-get params :text)))
                                            (+test-telegram-bot-sent-to +test-telegram-crews--group (+test-telegram-crew-thread name))))
                       "the hand")
  (seq-find (lambda (params) (string-search " wants " (plist-get params :text)))
            (+test-telegram-bot-sent-to +test-telegram-crews--group (+test-telegram-crew-thread name))))

(defun +test-telegram-crews--press (params label)
  (let ((button (seq-find (lambda (b) (equal (plist-get b :text) label))
                          (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id) :chat +test-telegram-group)
    (+test-telegram-settle 0.1)))

(defun +test-telegram-crews--edited ()
  "The text of the last edit the bot made."
  (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text))

(ert-deftest telegram-crews/a-hand-answered-from-telegram ()
  "In its topic, its options (not Go to it) as buttons; a press answers it,
with its key; the message settled."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (+test-telegram-crews--hand "ada")))
      (should (equal (plist-get hand :text) "ada (builder) wants to run npm install"))
      (should (equal (mapcar (lambda (b) (plist-get b :text))
                             (car (plist-get (plist-get hand :reply_markup) :inline_keyboard)))
                     '("Allow" "Reject")))
      (+test-telegram-crews--press hand "Allow"))
    (should (member '(answer "ada" "Allow") +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "✓ Allow" (or (+test-telegram-crews--edited) ""))) "settled")))

(ert-deftest telegram-crews/a-hand-that-changed-meanwhile ()
  "Its ask changed before the press: nothing answered, said."
  (+test-telegram-crews
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (let ((hand (+test-telegram-crews--hand "ada")))
      (plist-put (plist-get (+test-telegram-crew-agent "ada") :ask) :key "req-2")
      (+test-telegram-crews--press hand "Allow"))
    (should-not (assq 'answer +test-telegram-crew-done))
    (+test-telegram-wait (lambda () (string-search "not answered: ada no longer asks that" (or (+test-telegram-crews--edited) "")))
                         "said")))

(ert-deftest telegram-crews/lowered-in-emacs-first ()
  (+test-telegram-crews
    (+test-telegram-crew-raise "ken" "req-1" "wants to run rm -rf build")
    (+test-telegram-crews--hand "ken")
    (let ((ken (+test-telegram-crew-agent "ken")))
      (plist-put ken :state 'working)
      (run-hook-with-args 'agent-workspace-state-change-functions ken 'hand 'working))
    (+test-telegram-wait (lambda () (string-search "answered in Emacs" (or (+test-telegram-crews--edited) ""))) "said")))

(ert-deftest telegram-crews/only-go-to-it-in-emacs ()
  "A hand whose only option is Go to it: said, to answer in Emacs."
  (+test-telegram-crews
    (cl-letf (((symbol-function 'agent-workspace-hand-options) (lambda (_) (list (cons "Go to it" #'ignore)))))
      (+test-telegram-crew-raise "ada" "req-1" "wants an answer")
      (let ((hand (+test-telegram-crews--hand "ada")))
        (should (equal (plist-get hand :text) "ada (builder) wants an answer\n\nAnswer it in Emacs."))
        (should-not (plist-get hand :reply_markup))))))

(ert-deftest telegram-crews/here-or-not-linked-nothing ()
  "Here (a turn not from Telegram): nothing; away, the crew not linked:
nothing."
  (+test-telegram-crews
    (+my/presence-set 'here)
    (+test-telegram-crew-raise "ada" "req-1" "wants to run npm install")
    (+my/presence-set 'away)
    (+my/telegram-groups--unlink "/proj/")
    (+test-telegram-crew-raise "ken" "req-2" "wants to run npm test")
    (+test-telegram-settle 0.1)
    (should-not (seq-some (lambda (params) (string-search " wants " (plist-get params :text))) +test-telegram-bot-sent))))
