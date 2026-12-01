;;; $DOOMDIR/config/emacs/keyring.el -*- lexical-binding: t; -*-
;; Secrets (a password, a token) in the system's keyring, never in a file
;; (config/emacs.el, KEYRING): saved, got and deleted. Loaded from
;; config/emacs.el.
;;
;; Each by :host, :user and :port (optional), auth-source's key, what the
;; packages reading auth-source (forge, gptel, TRAMP, smtpmail) look
;; credentials up by: they find what's saved here.
;; macOS: the login Keychain, internet passwords (server HOST, account USER,
;; port PORT), as Emacs's auth-source reads them (`macos-keychain-internet',
;; in `auth-sources' by Doom's :os macos). Emacs can't write one
;; (`auth-source-macos-keychain-create' is a TODO that calls `debug'), so
;; `security' does, its command written to its stdin: a command line's
;; arguments are visible to every program (ps). Nor does `security' say when
;; a save went wrong (a keychain it can't use: the login one instead,
;; silently): the secret is read back. `security -i' reads a command a line:
;; a line break in a secret (a pasted token's), its host or user would end
;; the command there, the rest run as commands of its own; a save refuses
;; one, on Linux too (the same secrets on both).
;; Linux: the Secret Service (GNOME Keyring, KWallet's), its default
;; collection (`+my/keyring-collection': the spec's "default" alias, GNOME's
;; login keyring, labeled Login; KWallet's default wallet, kdewallet, no Login
;; there), through Emacs's secrets.el; items with host, user and port
;; attributes, found by those and read or deleted by their object paths:
;; another app's item can have the same label. Put in `auth-sources' too
;; (Doom adds nothing there), after the files, as the Keychain on macOS.
;; Labels: USER@HOST, :PORT after it when there's one. auth-source's Secret
;; Service backend reads an item by its label: without the port, two ports'
;; items had the same one, and it returned either's secret.
;; Getting one looks in the keyring alone: never ~/.authinfo or ~/.netrc,
;; which `auth-sources' lists first (plain text).
;; Asking for one (`+my/keyring-read-secret', `read-' as Emacs's own: it asks
;; you): what's pasted at the prompt leaves no copy. Pasting puts the
;; clipboard's text in the kill ring, which savehist saves in a file (Doom's
;; savehist-additional-variables): what the kill ring got while asking is
;; taken out of it, even when asking was quit, the file written again without
;; it, and the clipboard emptied of it.

(defvar +my/keyring-security-program "/usr/bin/security"
  "macOS's keychain tool (the tests use a stand-in).")

;; auth-source and secrets.el load when first used (see `+my/keyring-get').
(defvar auth-sources)
(declare-function auth-source-search "auth-source")
(declare-function secrets-collection-path "secrets")
(declare-function secrets-create-item "secrets")
(declare-function secrets-delete-item "secrets")
(declare-function secrets-get-secret "secrets")
(declare-function secrets-search-item-paths "secrets")

(defun +my/keyring--check (host user)
  "An error unless HOST and USER are strings, not empty: every secret has both."
  (unless (and (stringp host) (not (string-empty-p host))
               (stringp user) (not (string-empty-p user)))
    (error "The keyring needs a :host and a :user (strings)")))

(defun +my/keyring--port (port)
  "PORT as a string, or nil."
  (and port (format "%s" port)))

(defun +my/keyring--label (host user port)
  "An item's label: USER@HOST, :PORT after it when there's one."
  (concat user "@" host (and port (concat ":" port))))

(defun +my/keyring--quote (string)
  "STRING quoted for a `security -i' command: in double quotes, its
backslashes and double quotes escaped."
  (concat "\"" (replace-regexp-in-string "[\\\"]" "\\\\\\&" string) "\""))

(cl-defun +my/keyring-get (&key host user port)
  "The secret saved for USER at HOST (PORT: a number or string; none, any
port's), or nil. From the keyring alone (see above), never a file."
  (+my/keyring--check host user)
  (let ((port (+my/keyring--port port)))
    (if (+my/macos-p)
        (progn
          (require 'auth-source)
          (dlet ((auth-sources '(macos-keychain-internet))
                 (auth-source-do-cache nil))
            (let* ((found (car (apply #'auth-source-search :host host :user user :max 1
                                      (and port (list :port port)))))
                   (secret (plist-get found :secret)))
              (if (functionp secret) (funcall secret) secret))))
      (require 'secrets)
      (when-let* (((bound-and-true-p secrets-enabled))
                  (path (car (+my/keyring--secrets-paths host user port))))
        (secrets-get-secret +my/keyring-collection path)))))

(cl-defun +my/keyring-save (&key host user port secret)
  "Save SECRET for USER at HOST (PORT: a number or string, optional) in the
keyring, replacing one there. A user error if it didn't take (read back to
check)."
  (+my/keyring--check host user)
  (unless (and (stringp secret) (> (length secret) 0))
    (user-error "Nothing to save"))
  (let ((port (+my/keyring--port port)))
    (pcase-dolist (`(,name . ,value) `(("host" . ,host) ("user" . ,user)
                                       ("port" . ,port) ("secret" . ,secret)))
      (when (and value (string-match-p "[[:cntrl:]]" value))
        (user-error "Not saved: a line break or control character in the %s" name)))
    (if (+my/macos-p)
        (+my/keyring--security
         (concat (mapconcat #'identity
                            (append (list "add-internet-password" "-U"
                                          "-s" (+my/keyring--quote host)
                                          "-a" (+my/keyring--quote user))
                                    (and port (list "-P" (+my/keyring--quote port)))
                                    (list "-l" (+my/keyring--quote (+my/keyring--label host user port))
                                          "-w" (+my/keyring--quote secret)))
                            " ")
                 "\n"))
      (require 'secrets)
      (unless (bound-and-true-p secrets-enabled)
        (user-error "No Secret Service (GNOME Keyring, KWallet) to save in"))
      (unless (secrets-collection-path +my/keyring-collection)
        (user-error "The Secret Service has no default collection (your keyring app makes it)"))
      (+my/keyring--secrets-delete host user port)
      (apply #'secrets-create-item +my/keyring-collection (+my/keyring--label host user port) secret
             :host host :user user (and port (list :port port))))
    (unless (equal (+my/keyring-get :host host :user user :port port) secret)
      (user-error "The keyring didn't keep %s's secret for %s" host user))
    t))

(cl-defun +my/keyring-delete (&key host user port)
  "Delete the secret saved for USER at HOST (PORT: a number or string,
optional); nil if there was none."
  (+my/keyring--check host user)
  (let ((port (+my/keyring--port port)))
    (if (+my/macos-p)
        (eql 0 (apply #'call-process +my/keyring-security-program nil nil nil
                      "delete-internet-password" "-s" host "-a" user
                      (and port (list "-P" port))))
      (require 'secrets)
      (and (bound-and-true-p secrets-enabled)
           (+my/keyring--secrets-delete host user port)))))

(defun +my/keyring--security (command)
  "Run `security -i' with COMMAND on its stdin (never on its command line):
a user error if it failed, never saying the command (the secret's in it)."
  (with-temp-buffer
    (insert command)
    (let* ((coding-system-for-write 'utf-8)
           (status (call-process-region (point-min) (point-max) +my/keyring-security-program
                                        t t nil "-i")))
      (unless (eql status 0)
        (user-error "The keychain refused it (security: %s)" status)))))

(defun +my/keyring--secrets-paths (host user port)
  "Linux: the object paths of the Secret Service's items for USER at HOST
(PORT), found by those attributes (never by label: see above)."
  (apply #'secrets-search-item-paths +my/keyring-collection
         :host host :user user (and port (list :port port))))

(defun +my/keyring--secrets-delete (host user port)
  "Linux: delete the Secret Service's items for USER at HOST (PORT), by their
object paths; non-nil if there were some."
  (let ((paths (+my/keyring--secrets-paths host user port)))
    (dolist (path paths)
      (secrets-delete-item +my/keyring-collection path))
    paths))

;; ====== OTHER PACKAGES ======

(defun +my/keyring--add-to-auth-sources ()
  "Linux: the Secret Service's collection in `auth-sources', after the files
(as Doom's :os macos puts the Keychain on macOS), so the packages reading
auth-source find what's saved here. With no Secret Service running,
auth-source passes it by, saying nothing."
  (unless (+my/macos-p)
    (add-to-list 'auth-sources (concat "secrets:" +my/keyring-collection) t)))

(with-eval-after-load 'auth-source (+my/keyring--add-to-auth-sources))

;; ====== ASKING FOR ONE ======

(defvar savehist-mode)
(declare-function savehist-save "savehist")

(defun +my/keyring-read-secret (prompt &optional confirm)
  "Ask for a secret with PROMPT, unseen as it's typed (`read-passwd');
CONFIRM non-nil: twice, the same (a typo caught). What was pasted at the
prompt leaves no copy (see this file's head)."
  (let ((before kill-ring)
        secret)
    (unwind-protect
        (setq secret (read-passwd prompt confirm))
      (+my/keyring--unkill before secret))))

(defun +my/keyring--unkill (before secret)
  "Take out of the kill ring what it got since it was BEFORE, and any entry
holding SECRET; savehist's file written again if it had them, the clipboard
emptied if it holds one."
  (let* ((secret (and (stringp secret) (not (string-empty-p secret)) secret))
         (pasted (seq-remove (lambda (kill) (memq kill before)) kill-ring))
         (copy-p (lambda (text)
                   (and (stringp text)
                        (or (member text pasted)
                            (and secret (string-search secret text)))))))
    (when (seq-some copy-p kill-ring)
      (setq kill-ring (seq-remove copy-p kill-ring)
            kill-ring-yank-pointer kill-ring)
      (when (bound-and-true-p savehist-mode)
        (savehist-save)))
    (when (funcall copy-p (ignore-errors (gui-get-selection 'CLIPBOARD)))
      (ignore-errors (gui-set-selection 'CLIPBOARD "")))))
