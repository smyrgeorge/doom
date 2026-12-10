;;; tests/unit/test-telegram-replies.el -*- lexical-binding: t; -*-
;; config/telegram/replies.el, on the stand-in Telegram (tests/helper-
;; telegram.el), agent-shell's events stood in for: your Telegram message a
;; session's prompt, the turn it starts answers you there (its last part,
;; after its last tool call); one queued behind a turn, that turn not; a
;; prompt typed in Emacs, nothing; stopped, said; watched once.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +test-telegram-replies--subscribed nil
  "agent-shell's subscriptions made: (BUFFER EVENT HANDLER), the latest first.")

(defun +test-telegram-replies--fire (buffer event &rest data)
  "agent-shell's EVENT in BUFFER, with DATA (a plist): to its subscribers."
  (let ((event-data (cl-loop for (key value) on data by #'cddr collect (cons key value))))
    (pcase-dolist (`(,b ,e ,handler) (reverse +test-telegram-replies--subscribed))
      (when (and (eq b buffer) (eq e event))
        (funcall handler (list (cons :event event) (cons :data event-data)))))))

(defmacro +test-telegram-replies (&rest body)
  "BODY on the stand-in Telegram, the bot paired, Telegram allowed to
prompt; `session' a fake session; its prompts submitted at once (BUSY
non-nil: queued), agent-shell's subscriptions recorded."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((session (+test-buffer "Claude"))
           (+my/telegram-control 'prompt)
           (busy nil)
           (+test-telegram-replies--subscribed nil))
       (with-current-buffer session (setq major-mode 'agent-shell-mode))
       (unwind-protect
           (cl-letf (((symbol-function 'agent-shell-subscribe-to)
                      (cl-function (lambda (&key shell-buffer event on-event &allow-other-keys)
                                     (push (list shell-buffer event on-event) +test-telegram-replies--subscribed))))
                     ((symbol-function 'shell-maker-busy) (lambda () busy))
                     ((symbol-function 'agent-shell-prompt-queue) #'ignore)
                     ((symbol-function 'agent-shell-insert)
                      (cl-function (lambda (&key text shell-buffer &allow-other-keys)
                                     (+test-telegram-replies--fire shell-buffer 'input-submitted :prompt text)))))
             ,@body)
         (kill-buffer session)))))

(defun +test-telegram-replies--last ()
  (plist-get (+test-telegram-bot-last-sent) :text))

(ert-deftest telegram-replies/its-answer-back ()
  "Your message from Telegram: the turn it starts answers you there, its
last part (after its last tool call), from the session (labelled), a
reply to it reaching the session."
  (+test-telegram-replies
    (+my/telegram--prompt session "how far are you?")
    (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "Let me check.")
    (+test-telegram-replies--fire session 'tool-call-update)
    (+test-telegram-replies--fire session 'tool-call-update)
    (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "All ")
    (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "**done**.")
    (+test-telegram-replies--fire session 'turn-complete :stop-reason "end_turn")
    (+test-telegram-wait #'+test-telegram-replies--last "sent")
    (should (string-match-p "\\`<b>🟣 Claude[^<]*</b>\nAll <b>done</b>\\.\\'" (+test-telegram-replies--last)))
    (let ((handle (+test-telegram-wait (lambda () (gethash (+my/telegram-bot--message-key nil (plist-get (+test-telegram-bot-last-sent) :message_id))
                                                           +my/telegram-bot--by-message))
                                       "its handle")))
      (should (eq (plist-get (plist-get (gethash handle +my/telegram-bot--handles) :about) :session) session)))
    ;; Its turn over: the next turn (typed in Emacs) isn't sent.
    (let ((before (length +test-telegram-bot-sent)))
      (+test-telegram-replies--fire session 'input-submitted :prompt "something typed in Emacs")
      (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "Sure.")
      (+test-telegram-replies--fire session 'turn-complete :stop-reason "end_turn")
      (+test-telegram-settle 0.1)
      (should (= (length +test-telegram-bot-sent) before)))))

(ert-deftest telegram-replies/queued-behind-a-turn ()
  "Sent while a turn runs (queued): that turn's end isn't your answer; the
turn your message starts is."
  (+test-telegram-replies
    (setq busy t)
    (+my/telegram--prompt session "and the docs?")
    (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "Tests pass.")
    (+test-telegram-replies--fire session 'turn-complete :stop-reason "end_turn")
    (+test-telegram-settle 0.1)
    (should-not +test-telegram-bot-sent)
    (+test-telegram-replies--fire session 'input-submitted :prompt "and the docs?")
    (+test-telegram-replies--fire session 'agent-message-chunk :text-chunk "Docs updated.")
    (+test-telegram-replies--fire session 'turn-complete :stop-reason "end_turn")
    (+test-telegram-wait #'+test-telegram-replies--last "sent")
    (should (string-suffix-p "\nDocs updated." (+test-telegram-replies--last)))))

(ert-deftest telegram-replies/stopped-said ()
  "Cancelled having said nothing: said so. Stopped on an error: its first
line. Nothing said at all: said too."
  (+test-telegram-replies
    (+my/telegram--prompt session "one")
    (+test-telegram-replies--fire session 'turn-complete :stop-reason "cancelled")
    (+test-telegram-wait (lambda () (string-suffix-p "\nCancelled." (or (+test-telegram-replies--last) ""))) "cancelled")
    (+my/telegram--prompt session "two")
    (+test-telegram-replies--fire session 'error :message "Overloaded\nretry later")
    (+test-telegram-wait (lambda () (string-suffix-p "\nStopped on an error: Overloaded" (or (+test-telegram-replies--last) "")))
                         "the error")
    (+my/telegram--prompt session "three")
    (+test-telegram-replies--fire session 'turn-complete :stop-reason "end_turn")
    (+test-telegram-wait (lambda () (string-suffix-p "\nDone (it said nothing)." (or (+test-telegram-replies--last) "")))
                         "nothing said")))

(ert-deftest telegram-replies/watched-once ()
  "A session's turns are watched once, however many messages you send it."
  (+test-telegram-replies
    (+my/telegram--prompt session "one")
    (+my/telegram--prompt session "two")
    (should (= (length +test-telegram-replies--subscribed) 5))))
