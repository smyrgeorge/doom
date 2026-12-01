;;; $DOOMDIR/config/database/passwords.el -*- lexical-binding: t; -*-
;; Database passwords in the keyring, given to usql by its password command
;; (see PASSWORDS in config/database.el); set and forgotten. Loaded from
;; config/database.el.

(defun +my/database-usql-options ()
  "usql's options every run of it gets: its password command (ours, run
through the shell: its path quoted)."
  (list "-U" (concat "password_command=" (shell-quote-argument +my/database-password-command))))

(defun +my/database--password-key (connection)
  "CONNECTION's key in the keyring: (:host HOST :user USER :port PORT), as
config/lsp/sql.el reads it and the password command looks it up. A user
error for one without (a SQLite file has no password)."
  (let ((host (or (plist-get connection :host) "localhost"))
        (user (plist-get connection :user)))
    (when (eq (plist-get connection :backend) 'sqlite)
      (user-error "%s is a SQLite file: no password" (plist-get connection :name)))
    (unless user
      (user-error "%s has no :user: its password is the one of no one" (plist-get connection :name)))
    (list :host host :user user :port (plist-get connection :port))))

(defun +my/database--password-connection (prompt)
  "A connection with a password, the project's or a global one, asked for
with PROMPT."
  (let ((connections (seq-remove (lambda (c) (eq (plist-get c :backend) 'sqlite))
                                 (+my/database-list))))
    (unless connections
      (user-error "No connection with a password here (SQLite files have none)"))
    (+my/database-find
     (completing-read prompt (mapcar (lambda (c) (plist-get c :name)) connections) nil t))))

(defun +my/database-set-password (connection)
  "Save CONNECTION's password (asked twice, unseen) in the keyring, by its
host, user and port: usql's sessions, the agent's queries and sqls find it."
  (interactive (list (+my/database--password-connection "Password of: ")))
  (let ((key (+my/database--password-key connection)))
    (apply #'+my/keyring-save
           :secret (+my/keyring-read-secret
                    (format "%s's password (%s@%s): " (plist-get connection :name)
                            (plist-get key :user) (plist-get key :host))
                    t)
           key)
    (message "%s's password saved in the keyring" (plist-get connection :name))))

(defun +my/database-forget-password (connection)
  "Delete CONNECTION's password from the keyring."
  (interactive (list (+my/database--password-connection "Forget the password of: ")))
  (message (if (apply #'+my/keyring-delete (+my/database--password-key connection))
               "%s's password deleted from the keyring"
             "%s had no password in the keyring")
           (plist-get connection :name)))
