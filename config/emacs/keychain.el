;;; $DOOMDIR/config/emacs/keychain.el -*- lexical-binding: t; -*-
;; Secrets (a password, a token) in the system's keychain, never in a file
;; (config/emacs.el, KEYCHAIN): saved, read, forgotten. Loaded from
;; config/emacs.el.
;;
;; macOS: the login Keychain, internet passwords (server HOST, account USER,
;; port PORT), as Emacs's auth-source reads them (`macos-keychain-internet').
;; Emacs can't write one (`auth-source-macos-keychain-create' is a TODO that
;; calls `debug'), so `security' does, its command written to its stdin: a
;; command line's arguments are visible to every program (ps). Nor does
;; `security' say when a save went wrong (a keychain it can't use: the login
;; one instead, silently): the secret is read back. `security -i' reads a
;; command a line: a line break in a secret (a pasted token's), its host or
;; user would end the command there, the rest run as commands of its own; a
;; save refuses one, on Linux too (the same secrets on both).
;; Linux: the Secret Service (GNOME Keyring, KWallet's), its default
;; collection (the spec's "default" alias: GNOME's login keyring, labeled
;; Login; KWallet's default wallet, kdewallet, no Login there), through
;; Emacs's secrets.el; items with host, user and port, found by those and
;; read or deleted by their object paths. Never by label (USER@HOST): the same
;; for every port, and another app's item can have it (auth-source's Secret
;; Service backend reads by label: it returned theirs).
;; Reading looks in the keychain alone: never ~/.authinfo or ~/.netrc, which
;; `auth-sources' lists first (plain text).
;; Asking for one (`+my/keychain-read-secret'): what's pasted at the prompt
;; leaves no copy. Pasting puts the clipboard's text in the kill ring, which
;; savehist saves in a file (Doom's savehist-additional-variables): what the
;; kill ring got while asking is taken out of it, even when asking was quit,
;; the file written again without it, and the clipboard emptied of it.

(defvar +my/keychain-security-program "/usr/bin/security"
  "macOS's keychain tool (the tests use a stand-in).")

(defconst +my/keychain-collection "default"
  "Linux: the Secret Service collection secrets go in, by its alias (see
above).")

(defun +my/keychain--port (port)
  "PORT as a string, or nil."
  (and port (format "%s" port)))

(defun +my/keychain--quote (string)
  "STRING quoted for a `security -i' command: in double quotes, its
backslashes and double quotes escaped."
  (concat "\"" (replace-regexp-in-string "[\\\"]" "\\\\\\&" string) "\""))

(defun +my/keychain-read (host user &optional port)
  "The secret saved for USER at HOST (PORT, a number or string), or nil.
From the keychain alone (see above), never a file."
  (let ((port (+my/keychain--port port)))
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
                  (path (car (+my/keychain--secrets-paths host user port))))
        (secrets-get-secret +my/keychain-collection path)))))

(defun +my/keychain-save (host user secret &optional port)
  "Save SECRET for USER at HOST (PORT) in the keychain, replacing one there.
A user error if it didn't take (read back to check)."
  (unless (and (stringp secret) (> (length secret) 0))
    (user-error "Nothing to save"))
  (let ((port (+my/keychain--port port)))
    (pcase-dolist (`(,name . ,value) `(("host" . ,host) ("user" . ,user)
                                       ("port" . ,port) ("secret" . ,secret)))
      (when (and value (string-match-p "[[:cntrl:]]" value))
        (user-error "Not saved: a line break or control character in the %s" name)))
    (if (+my/macos-p)
        (+my/keychain--security
         (concat (mapconcat #'identity
                            (append (list "add-internet-password" "-U"
                                          "-s" (+my/keychain--quote host)
                                          "-a" (+my/keychain--quote user))
                                    (and port (list "-P" (+my/keychain--quote port)))
                                    (list "-l" (+my/keychain--quote (format "%s (Emacs)" host))
                                          "-w" (+my/keychain--quote secret)))
                            " ")
                 "\n"))
      (require 'secrets)
      (unless (bound-and-true-p secrets-enabled)
        (user-error "No Secret Service (GNOME Keyring, KWallet) to save in"))
      (unless (secrets-collection-path +my/keychain-collection)
        (user-error "The Secret Service has no default collection (your keyring app makes it)"))
      (+my/keychain--secrets-delete host user port)
      (apply #'secrets-create-item +my/keychain-collection (format "%s@%s" user host) secret
             :host host :user user (and port (list :port port))))
    (unless (equal (+my/keychain-read host user port) secret)
      (user-error "The keychain didn't keep %s's secret for %s" host user))
    t))

(defun +my/keychain-forget (host user &optional port)
  "Remove the secret saved for USER at HOST (PORT); nil if there was none."
  (let ((port (+my/keychain--port port)))
    (if (+my/macos-p)
        (eql 0 (apply #'call-process +my/keychain-security-program nil nil nil
                      "delete-internet-password" "-s" host "-a" user
                      (and port (list "-P" port))))
      (require 'secrets)
      (and (bound-and-true-p secrets-enabled)
           (+my/keychain--secrets-delete host user port)))))

(defun +my/keychain--security (command)
  "Run `security -i' with COMMAND on its stdin (never on its command line):
a user error if it failed, never saying the command (the secret's in it)."
  (with-temp-buffer
    (insert command)
    (let* ((coding-system-for-write 'utf-8)
           (status (call-process-region (point-min) (point-max) +my/keychain-security-program
                                        t t nil "-i")))
      (unless (eql status 0)
        (user-error "The keychain refused it (security: %s)" status)))))

(defun +my/keychain--secrets-paths (host user port)
  "Linux: the object paths of the Secret Service's items for USER at HOST
(PORT), found by those attributes (never by label: see above)."
  (apply #'secrets-search-item-paths +my/keychain-collection
         :host host :user user (and port (list :port port))))

(defun +my/keychain--secrets-delete (host user port)
  "Linux: delete the Secret Service's items for USER at HOST (PORT), by their
object paths; non-nil if there were some."
  (let ((paths (+my/keychain--secrets-paths host user port)))
    (dolist (path paths)
      (secrets-delete-item +my/keychain-collection path))
    paths))

;; ====== ASKING FOR ONE ======

(defvar savehist-mode)
(declare-function savehist-save "savehist")

(defun +my/keychain-read-secret (prompt)
  "Ask for a secret with PROMPT, unseen as it's typed (`read-passwd'). What
was pasted at the prompt leaves no copy (see this file's head)."
  (let ((before kill-ring)
        secret)
    (unwind-protect
        (setq secret (read-passwd prompt))
      (+my/keychain--unkill before secret))))

(defun +my/keychain--unkill (before secret)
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
