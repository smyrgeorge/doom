;;; tests/unit/test-telegram-login.el -*- lexical-binding: t; -*-
;; config/telegram/login.el, on the stand-in Telegram (tests/helper-telegram.el,
;; its keyring in memory): the database's key from the keyring given to
;; TDLib; one made once logged in, kept only once TDLib took it; a key TDLib
;; refuses said; your own app; telega-directory yours alone; logging out
;; (the key and files gone); starting with Emacs.

(+test-load "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar telega-directory)
(defvar telega-database-dir)
(defvar telega--auth-state)

(defun +test-telegram-login--key ()
  (+test-telegram--keyring-get :host "telegram" :user "database"))

(defun +test-telegram-login--parameters ()
  "The setTdlibParameters telega sent."
  (car (+my/telegram-standin-requests-of "setTdlibParameters")))

;; ====== THE DATABASE'S KEY ======

(ert-deftest telegram-login/the-keyring-s-key-given-to-tdlib ()
  "A key in the keyring: TDLib starts with it, and none is made."
  (+test-telegram-with
    (+test-telegram--keyring-save :host "telegram" :user "database" :secret "a2V5LWZyb20tdGhlLWtleXJpbmc=")
    (+test-telega-start)
    (+test-telegram-settle)
    (should (equal (plist-get (+test-telegram-login--parameters) :database_encryption_key)
                   "a2V5LWZyb20tdGhlLWtleXJpbmc="))
    (should-not (+my/telegram-standin-requests-of "setDatabaseEncryptionKey"))))

(ert-deftest telegram-login/a-key-made-once-logged-in ()
  "No key yet (the first login, or a database from before): TDLib starts
unencrypted; once logged in, a new key (32 random bytes) set by TDLib, then
kept in the keyring."
  (+test-telegram-with
    (+test-telega-start)
    (should (equal (plist-get (+test-telegram-login--parameters) :database_encryption_key) ""))
    (+test-telegram-wait (lambda () (+test-telegram-login--key)) "the key kept")
    (let ((sent (plist-get (car (+my/telegram-standin-requests-of "setDatabaseEncryptionKey")) :new_encryption_key)))
      (should (equal sent (+test-telegram-login--key)))
      (should (= (length (base64-decode-string sent)) 32)))))

(ert-deftest telegram-login/a-key-tdlib-refused-isn-t-kept ()
  "TDLib didn't take the new key: none in the keyring (never one the
database wasn't encrypted with)."
  (+test-telegram-with
    (push '("setDatabaseEncryptionKey" . (:@type "error" :code 400 :message "Can't change the key")) +my/telegram-standin-replies)
    (+test-telega-start)
    (+test-telegram-settle 0.2)
    (should (+my/telegram-standin-requests-of "setDatabaseEncryptionKey"))
    (should-not (+test-telegram-login--key))))

(ert-deftest telegram-login/a-key-tdlib-won-t-open-the-database-with ()
  "TDLib refuses the keyring's key: said, with the way out."
  (+test-telegram-with
    (+test-telegram--keyring-save :host "telegram" :user "database" :secret "d3Jvbmc=")
    (setq +my/telegram-standin-auth "WaitTdlibParameters")
    (push '("setTdlibParameters" . (:@type "error" :code 401 :message "Wrong database encryption key"))
          +my/telegram-standin-replies)
    (let (warned)
      (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
        (+test-telega-start)
        (+test-telegram-wait (lambda () warned) "the warning"))
      (should (string-search "+my/telegram-logout" (car warned))))))

(ert-deftest telegram-login/random-keys ()
  (let ((one (+my/telegram--random-key))
        (two (+my/telegram--random-key)))
    (should (= (length (base64-decode-string one)) 32))
    (should-not (equal one two))))

;; ====== YOUR OWN APP ======

(ert-deftest telegram-login/your-own-app ()
  "+my/telegram-own-app: TDLib logs in as your app, from the keyring; else
as telega's."
  (+test-telegram-with
    (+test-telegram--keyring-save :host "telegram" :user "app" :secret "12345:0123abcd")
    (let ((+my/telegram-own-app t))
      (+test-telega-start)
      (should (equal (plist-get (+test-telegram-login--parameters) :api_id) 12345))
      (should (equal (plist-get (+test-telegram-login--parameters) :api_hash) "0123abcd"))))
  (+test-telegram-with
    (+test-telegram--keyring-save :host "telegram" :user "app" :secret "12345:0123abcd")
    (+test-telega-start)
    (should (equal (plist-get (+test-telegram-login--parameters) :api_id) (car telega-app)))))

(ert-deftest telegram-login/your-own-app-saved ()
  "M-x +my/telegram-own-app-save: its id and hash in the keyring; anything
else refused."
  (+test-telegram-with
    (+my/telegram-own-app-save "12345" "0123abcd")
    (should (equal (+test-telegram--keyring-get :host "telegram" :user "app") "12345:0123abcd"))
    (should-error (+my/telegram-own-app-save "abc" "0123") :type 'user-error)
    (should-error (+my/telegram-own-app-save "12" "not hex") :type 'user-error)))

;; ====== ITS FOLDER ======

(ert-deftest telegram-login/the-folder-is-yours-alone ()
  (+test-telegram-with
    (set-file-modes telega-directory #o755)
    (+test-telega-start)
    (should (= (file-modes telega-directory) #o700))))

;; ====== LOGGING OUT ======

(ert-deftest telegram-login/logging-out ()
  "Asked first; TDLib logs out; once it closed, the key leaves the keyring,
what's left of the database the disk."
  (+test-telegram-with
    (+test-telegram--keyring-save :host "telegram" :user "database" :secret "a2V5")
    (+test-telega-start)
    (make-directory telega-database-dir t)
    (write-region "" nil (expand-file-name "td.binlog" telega-database-dir) nil 'silent)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t)))
      (+my/telegram-logout))
    (should (+my/telegram-standin-requests-of "logOut"))
    (+test-telegram-wait (lambda () (not (+test-telegram-login--key))) "the key gone")
    (should-not (file-exists-p (expand-file-name "td.binlog" telega-database-dir)))))

(ert-deftest telegram-login/logging-out-refused-or-not-running ()
  "Not running: said. Refused: nothing sent."
  (should-error (+my/telegram-logout) :type 'user-error)
  (+test-telegram-with
    (+test-telega-start)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) nil)))
      (+my/telegram-logout))
    (should-not (+my/telegram-standin-requests-of "logOut"))))

;; ====== STARTING ======

(ert-deftest telegram-login/starting-with-emacs ()
  "+my/telegram-connect-at-start: telega started once Emacs is idle, if its
server is there; by default, not."
  (let ((timer-idle-list nil)
        started)
    (+my/telegram-connect-at-start-h)
    (should-not timer-idle-list)
    (let ((+my/telegram-connect-at-start t))
      (+my/telegram-connect-at-start-h))
    (should (= (length timer-idle-list) 1))
    (cl-letf (((symbol-function 'telega) (lambda (&rest args) (push args started)))
              ((symbol-function '+my/telegram-ready-p) (lambda () t)))
      (timer-event-handler (car timer-idle-list)))
    (should (equal started '((t))))))
