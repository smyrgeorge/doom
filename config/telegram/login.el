;;; $DOOMDIR/config/telegram/login.el -*- lexical-binding: t; -*-
;; Logging in, your session's secrets in the keyring, logging out
;; (config/telegram.el, LOGGING IN). Loaded from config/telegram.el.
;;
;; TDLib keeps your session in its database (telega-directory): whoever
;; copies it is you on Telegram. It's encrypted, its key in the system's
;; keyring (config/emacs/keyring.el), never in a file: given to TDLib as it
;; starts (setTdlibParameters' database_encryption_key, which telega leaves
;; empty). A database with no key yet (the first login, or one made before
;; this) gets one once logged in: a random one, set by TDLib
;; (setDatabaseEncryptionKey), saved once TDLib took it. Your own app's
;; api_id and api_hash (my.telegram.org), when you use one, are in the
;; keyring too. telega-directory is yours alone (0700).

(defvar telega-directory)
(defvar telega-database-dir)
(defvar telega-app)
(defvar telega--auth-state)
(declare-function telega-server--call "telega-server")
(declare-function telega-server-live-p "telega-server")
(declare-function telega-logout "telega-tdlib")
(declare-function telega "telega")

(defconst +my/telegram-keyring-host "telegram"
  "The keyring's host for telega's secrets: user database, the database's
key; user app, your own app's \"API_ID:API_HASH\".")

;; THE DATABASE'S KEY
(defun +my/telegram-database-key ()
  "The key of TDLib's database, from the keyring, or nil."
  (+my/keyring-get :host +my/telegram-keyring-host :user "database"))

(defun +my/telegram--random-bytes (n)
  "N random bytes, the system's (/dev/urandom), as a unibyte string: for
secrets (Emacs's `random' isn't made for them)."
  (with-temp-buffer
    (set-buffer-multibyte nil)
    (let ((coding-system-for-read 'binary))
      (call-process "head" nil t nil "-c" (number-to-string n) "/dev/urandom"))
    (unless (= (buffer-size) n)
      (error "No random bytes from /dev/urandom"))
    (buffer-string)))

(defun +my/telegram--random-key ()
  "A new key: 32 random bytes (the system's, /dev/urandom), base64 (TDLib's
bytes)."
  (base64-encode-string (+my/telegram--random-bytes 32) t))

(defun +my/telegram--own-app ()
  "Your own app, from the keyring: (API_ID . API_HASH), or nil (telega's)."
  (when-let* ((+my/telegram-own-app)
              (secret (+my/keyring-get :host +my/telegram-keyring-host :user "app")))
    (when (string-match "\\`\\([0-9]+\\):\\([0-9a-f]+\\)\\'" secret)
      (cons (string-to-number (match-string 1 secret)) (match-string 2 secret)))))

(defun +my/telegram--tdlib-parameters-a (fn &optional key)
  "TDLib started: with the database's key from the keyring, and your own app
if you use one. Around `telega--setTdlibParameters'. Its request waited for
\(not only sent): an error TDLib answers with reaches no callback in telega,
only its echo area; waited for, it's an error here, and a key TDLib refuses
\(not the one the database was encrypted with) is said with the way out."
  (let ((telega-app (or (+my/telegram--own-app) telega-app))
        (send (symbol-function 'telega-server--send)))
    (condition-case err
        (cl-letf (((symbol-function 'telega-server--send)
                   (lambda (sexp &optional _command)
                     (cl-letf (((symbol-function 'telega-server--send) send))
                       (telega-server--call sexp)))))
          (funcall fn (or key (+my/telegram-database-key) "")))
      (error
       (if (string-match-p "encryption key" (error-message-string err))
           (display-warning 'telegram
                            "Your Telegram session's database won't open with the keyring's key: M-x +my/telegram-logout, then log in again"
                            :error)
         (message "Telegram: %s" (error-message-string err)))))))

(defun +my/telegram--encrypt-database-h ()
  "Logged in with a database that has no key in the keyring: a new one set
by TDLib, then saved (once TDLib took it: never a key it doesn't have). In
`telega-ready-hook'."
  (unless (+my/telegram-database-key)
    (let ((key (+my/telegram--random-key)))
      (telega-server--call
       (list :@type "setDatabaseEncryptionKey" :new_encryption_key key)
       (lambda (reply)
         (when (equal (plist-get reply :@type) "ok")
           (+my/keyring-save :host +my/telegram-keyring-host :user "database" :secret key)
           (message "Telegram: your session's database is encrypted, its key in the keyring")))))))

;; YOUR OWN APP
(defun +my/telegram-own-app-save (api-id api-hash)
  "Save your own app's API-ID and API-HASH (my.telegram.org) in the keyring,
for TDLib to use instead of telega's once `+my/telegram-own-app' is set."
  (interactive (list (read-string "Your app's api_id (my.telegram.org): ")
                     (+my/keyring-read-secret "Its api_hash: ")))
  (unless (string-match-p "\\`[0-9]+\\'" api-id)
    (user-error "An api_id is a number"))
  (unless (string-match-p "\\`[0-9a-f]+\\'" api-hash)
    (user-error "An api_hash is hexadecimal"))
  (+my/keyring-save :host +my/telegram-keyring-host :user "app" :secret (concat api-id ":" api-hash))
  (message "Saved in the keyring: TDLib uses it once (setq +my/telegram-own-app t) in config.el"))

;; ITS FOLDER
(defun +my/telegram--private-directory-a (&rest _)
  "telega-directory yours alone: your session's database is in it. After
`telega--create-hier', which makes it."
  (set-file-modes telega-directory #o700))

;; LOGGING OUT
(defvar +my/telegram--logging-out nil
  "Non-nil while logging out: once TDLib closed, its key and files go.")

(defun +my/telegram-logout ()
  "Log out of Telegram: your session ends, on Telegram's side too; its
database's key leaves the keyring, its files the disk."
  (interactive)
  (unless (and (featurep 'telega) (telega-server-live-p))
    (user-error "Telegram isn't running: SPC o m first (logging out needs it, and the network)"))
  (when (y-or-n-p "Log out of Telegram here? Your session ends, on Telegram's side too ")
    (setq +my/telegram--logging-out t)
    (telega-logout)))

(defun +my/telegram--logged-out-a (event)
  "TDLib closed after logging out: the database's key out of the keyring,
what's left of the database deleted. After
`telega--on-updateAuthorizationState'."
  (when (and +my/telegram--logging-out
             (equal (plist-get (plist-get event :authorization_state) :@type) "authorizationStateClosed"))
    (setq +my/telegram--logging-out nil)
    (+my/keyring-delete :host +my/telegram-keyring-host :user "database")
    (when (file-directory-p telega-database-dir)
      (dolist (file (directory-files telega-database-dir t "\\`\\(td.*\\.binlog\\|db\\.sqlite.*\\)\\'"))
        (delete-file file)))
    (message "Logged out of Telegram: your session's key and files are gone")))

;; STARTING
(defun +my/telegram-connect-at-start-h ()
  "Start telega, not shown, once Emacs has been idle a while after starting,
if `+my/telegram-connect-at-start' and its server is there."
  (when +my/telegram-connect-at-start
    (run-with-idle-timer +my/telegram-connect-delay nil
                         (lambda ()
                           (when (+my/telegram-ready-p)
                             (telega t))))))

(add-hook 'emacs-startup-hook #'+my/telegram-connect-at-start-h)

(advice-add 'telega--setTdlibParameters :around #'+my/telegram--tdlib-parameters-a)
(advice-add 'telega--create-hier :after #'+my/telegram--private-directory-a)
(advice-add 'telega--on-updateAuthorizationState :after #'+my/telegram--logged-out-a)
(add-hook 'telega-ready-hook #'+my/telegram--encrypt-database-h)
