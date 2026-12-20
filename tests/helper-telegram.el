;;; tests/helper-telegram.el -*- lexical-binding: t; -*-
;; A stand-in Telegram for the tests: no network, no account, ever. Your
;; account, in Emacs (docs/telegram.md); the bot your agents reach you
;; through is Agent workspace Telegram's, its stand-in its own (its tests).
;;
;; TELEGA (your account, in Emacs): telega runs as it is, its server cat (no
;; TDLib): what telega sends is caught (`telega-server--send'), never written
;; to it; the stand-in's answers are, in TDLib's way ("event N\nSEXP\n"), and
;; come back as the server's output, through telega's own filter (its
;; parsing, its dispatch), in order: telega waiting for an answer
;; (accept-process-output) gets it at once, as from TDLib. Answered as TDLib
;; would: the login's steps as `+my/telegram-standin-auth' says, the chats
;; (`+my/telegram-standin-chats', sent as updateNewChat on loadChats), their users,
;; their history, a message sent; anything else "ok". Events fed by the test
;; (`+my/telegram-standin-event', `+my/telegram-standin-message'), handled before they
;; return. Each request recorded.
;;
;; THE KEYRING: config/emacs/keyring.el's functions stood in for, in memory
;; (`+test-telegram-keyring'): login.el keeps the database's key there.
;;
;; `+test-telegram-with' runs a test's body with all of it, everything
;; emptied before and after; `+test-telega-start' starts telega in it.

(require 'cl-lib)
(require 'seq)
(require 'subr-x)

;; ====== TELEGA ======
;; The stand-in itself: examples/telegram/stand-in.el (the example uses it too).

(load (expand-file-name "examples/telegram/stand-in" +test-root) nil t)

(defun +test-telega-start ()
  "Start telega on the stand-in server (`M-x telega', not shown). Logged in
already (`+my/telegram-standin-auth' \"Ready\"): waits until its chats are loaded."
  (require 'telega)
  (telega t)
  (when (equal +my/telegram-standin-auth "Ready")
    (+test-telega-wait-chats)))

(defun +test-telega-wait-chats ()
  "Wait until telega has the stand-in account's chats."
  (+test-telegram-wait (lambda () (telega-chat-get (plist-get (car +my/telegram-standin-chats) :id) 'offline))
                       "telega's chats"))

;; ====== THE KEYRING ======
;; config/emacs/keyring.el's functions stood in for: no test reaches the
;; system's keyring (macOS's Keychain, the Secret Service).

(defvar +test-telegram-keyring nil
  "What the stand-in keyring holds: ((HOST USER PORT) . SECRET).")

(cl-defun +test-telegram--keyring-get (&key host user port)
  (cdr (assoc (list host user port) +test-telegram-keyring)))

(cl-defun +test-telegram--keyring-save (&key host user port secret)
  (setf (alist-get (list host user port) +test-telegram-keyring nil nil #'equal) secret)
  t)

(cl-defun +test-telegram--keyring-delete (&key host user port)
  (prog1 (and (assoc (list host user port) +test-telegram-keyring) t)
    (setq +test-telegram-keyring (seq-remove (lambda (entry) (equal (car entry) (list host user port)))
                                             +test-telegram-keyring))))

;; ====== WAITING ======

(defun +test-telegram-wait (predicate &optional what seconds)
  "Wait until PREDICATE is non-nil (at most SECONDS, 5), timers and processes
running meanwhile; its value. Never: the test fails, saying WHAT."
  (let ((end (+ (float-time) (or seconds 5)))
        value)
    (while (and (not (setq value (funcall predicate)))
                (< (float-time) end))
      (accept-process-output nil 0.01))
    (or value (ert-fail (list "Waited in vain" (or what predicate))))))

(defun +test-telegram-settle (&optional seconds)
  "Let timers and processes run for SECONDS (0.05): what's due delivered."
  (let ((end (+ (float-time) (or seconds 0.05))))
    (while (< (float-time) end)
      (accept-process-output nil 0.01))))

(defvar +test-telegram--fetched nil "The URLs a test fetched: none, ever.")

(defmacro +test-telegram-with (&rest body)
  "BODY with the stand-in Telegram (see above): telega's server stood in
for, telega-directory a folder of the test's, the keyring in memory;
everything emptied before and after, telega stopped. A URL fetched fails
the test. telega is loaded first: its functions stood in for would be its
own again once it loaded."
  (declare (indent 0))
  `(progn
     (require 'telega)
     (setq +test-telegram--fetched nil)
     (+my/telegram-standin--reset)
     (setq +test-telegram-keyring nil)
     (dlet ((telega-directory (file-name-as-directory (make-temp-file (+test-tmp-file "telega/dir-") t))))
       (dlet ((telega-server-libs-prefix (expand-file-name "tdlib/" telega-directory)))
         (cl-letf (((symbol-function '+my/keyring-get) #'+test-telegram--keyring-get)
                   ((symbol-function '+my/keyring-save) #'+test-telegram--keyring-save)
                   ((symbol-function '+my/keyring-delete) #'+test-telegram--keyring-delete)
                   ;; Nothing reaches the network: no URL fetched.
                   ((symbol-function 'url-retrieve)
                    (lambda (url &rest _) (push url +test-telegram--fetched) nil)))
           (+my/telegram-standin-on)
           (unwind-protect
               (progn ,@body
                      (should-not +test-telegram--fetched))
             (+my/telegram-standin--stop)
             (+my/telegram-standin-off)))))))

(provide 'helper-telegram)
