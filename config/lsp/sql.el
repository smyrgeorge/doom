;;; $DOOMDIR/config/lsp/sql.el -*- lexical-binding: t; -*-
;; SQL: sqls (lsp-mode's lsp-sqls) for PostgreSQL, MySQL and SQLite, its
;; connections the project's. Loaded from config/lsp.el.

;; THE SERVER
;; sqls (github.com/sqls-server/sqls, go install: scripts/tools.sh) in
;; sql-mode: completion of the database's tables and columns, hover. A usql
;; session (sql-interactive-mode, a comint) visits no file: no server there.
;; sqls speaks more databases (SQL Server, H2, Vertica...): only these three
;; are set up. lsp-mode's other servers for sql-mode are off (their remote
;; -tramp copies too), so sqls is the one: sql-ls (sql-language-server,
;; priority -1: installed, it would win) and postgres-ls (the Postgres
;; Language Server, which lsp-mode offers to download).

;; ONE PER PROJECT
;; lsp-mode's sqls client is multi-root (one sqls for every project) and sends
;; one list of connections for all of them (`lsp-sqls-connections'). Here each
;; project gets a sqls of its own, sent its own connections as it starts:
;; the client's multi-root off, its initialized function ours.

;; ITS CONNECTIONS
;; The project's .databases.eld, at its root, safe to commit: a list of
;; plists, one per connection, read, never evaluated:
;;   ((:name "dev" :backend postgres :host "localhost" :port 5432
;;     :database "app" :user "app" :params (:sslmode "disable"))
;;    (:name "local" :backend sqlite :file "db/app.sqlite"))
;; :backend postgres, mysql or sqlite; :params the driver's own settings; a
;; SQLite :file relative to the root. sqls uses the first. Each is sent as
;; sqls's settings over the language server connection
;; (workspace/didChangeConfiguration): nothing written to a file, nothing in
;; its environment. Its password: the keyring's for that host, user and port
;; (`+my/keyring-get', config/emacs/keyring.el); a :password in the file
;; (committed, in plain text) is left out, said.

;; EDITING
;; - No formatting: sqls's formatter changes what SQL means (it dropped the
;;   comma before a MySQL table's PRIMARY KEY) or fails (a PostgreSQL
;;   migration with a $$ function: a crash), so its formatting is off and
;;   SPC c f says there's none. Not on save either: a migration already run
;;   would change, and migration tools that checksum their files reject it
;;   (Doom's default has sql-mode there too, for its own reason: kept).
;; - Its code actions (execute the query or paragraph, switch connection or
;;   database) left out of Option+Enter and SPC c a: queries are the
;;   database client's.
;; - Completion is sqls's alone (sql-mode adds none).

(defconst +my/sql-connections-file ".databases.eld"
  "A project's database connections, at its root (see above).")

(defconst +my/sqls-drivers '((postgres . "postgresql") (mysql . "mysql") (sqlite . "sqlite3"))
  "sqls's driver for each :backend of .databases.eld.")

(when (modulep! :tools lsp)
  (add-hook 'sql-mode-local-vars-hook #'lsp! 'append))

(setq lsp-disabled-clients
      (append '(sql-ls sql-ls-tramp postgres-ls postgres-ls-tramp)
              (bound-and-true-p lsp-disabled-clients)))

(defun +my/sql--warn (file format &rest args)
  "A warning about FILE (.databases.eld), FORMAT and ARGS saying what."
  (display-warning 'database (concat (abbreviate-file-name file) ": " (apply #'format format args))))

(defun +my/sql-connections (root)
  "The connections in ROOT's .databases.eld (see above): its plists, those it
can't use left out and a :password dropped, each said; nil without one."
  (let ((file (expand-file-name +my/sql-connections-file root)))
    (when (file-readable-p file)
      (let ((read (condition-case err
                      (with-temp-buffer
                        (insert-file-contents file)
                        (read (current-buffer)))
                    (error (+my/sql--warn file "not read (%s)" (error-message-string err))
                           nil))))
        (if (not (proper-list-p read))
            (progn (+my/sql--warn file "not a list of connections") nil)
          (delq nil (mapcar (lambda (connection) (+my/sql--connection connection file)) read)))))))

(defun +my/sql--connection (connection file)
  "CONNECTION, one of FILE's: itself if usable, without a :password (said);
nil if not (said)."
  (let ((name (and (plistp connection) (plist-get connection :name))))
    (cond
     ((not (and (plistp connection) (stringp name)))
      (+my/sql--warn file "a connection without a :name left out")
      nil)
     ((not (assq (plist-get connection :backend) +my/sqls-drivers))
      (+my/sql--warn file "%s: :backend %S isn't postgres, mysql or sqlite: left out"
                     name (plist-get connection :backend))
      nil)
     ((plist-member connection :password)
      (+my/sql--warn file "%s: its :password is left out: passwords go in the keyring" name)
      (cl-loop for (key value) on connection by #'cddr
               unless (eq key :password) append (list key value)))
     (t connection))))

(defun +my/sqls-connection (connection root)
  "CONNECTION (a plist of ROOT's .databases.eld) as sqls's settings, an
alist; its password the keyring's, if it has one."
  (let* ((backend (plist-get connection :backend))
         (driver (alist-get backend +my/sqls-drivers))
         (host (plist-get connection :host))
         (user (plist-get connection :user))
         (port (plist-get connection :port))
         (password (and host user
                        (ignore-errors (+my/keyring-get :host host :user user :port port))))
         (params (cl-loop for (key value) on (plist-get connection :params) by #'cddr
                          collect (cons (intern (substring (symbol-name key) 1)) (format "%s" value)))))
    (seq-filter
     #'cdr
     (if (eq backend 'sqlite)
         `((alias . ,(plist-get connection :name))
           (driver . ,driver)
           (dataSourceName . ,(expand-file-name (plist-get connection :file) root)))
       `((alias . ,(plist-get connection :name))
         (driver . ,driver)
         (proto . "tcp")              ; sqls builds no address without it
         (host . ,host)
         (port . ,(and port (if (stringp port) (string-to-number port) port)))
         (user . ,user)
         (passwd . ,password)
         (dbName . ,(plist-get connection :database))
         (params . ,params))))))

(unless (eq (bound-and-true-p +format-on-save-disabled-modes) t)
  (setq +format-on-save-disabled-modes
        (cons 'sql-mode (remq 'sql-mode (bound-and-true-p +format-on-save-disabled-modes)))))

(defun +my/sql-no-formatter ()
  "SQL isn't formatted (see EDITING above): said."
  (interactive)
  (user-error "No SQL formatter: sqls's changes what SQL means, or fails"))

(defconst +my/sqls-capabilities-off
  '(:codeActionProvider :documentFormattingProvider :documentRangeFormattingProvider)
  "sqls's capabilities taken out (see EDITING above). Out, not nil: lsp-mode
counts one there with no value as there (a server's {}).")

(defun +my/sqls--without (capabilities keys)
  "CAPABILITIES (a plist, or lsp-mode's hash table when it isn't using
plists) without KEYS."
  (if (hash-table-p capabilities)
      (progn (dolist (key keys) (remhash (substring (symbol-name key) 1) capabilities))
             capabilities)
    (cl-loop for (key value) on capabilities by #'cddr
             unless (memq key keys) append (list key value))))

(defun +my/sqls-initialized (workspace)
  "WORKSPACE's sqls has started: its execute commands on (as lsp-sqls does),
its code actions and formatting out (see EDITING above), its project's
connections sent (see above). Before its buffers are opened in it."
  (let ((capabilities (+my/sqls--without (lsp--workspace-server-capabilities workspace)
                                         +my/sqls-capabilities-off)))
    (lsp:set-server-capabilities-execute-command-provider? capabilities t)
    ;; By slot name, as the client's below.
    (setf (cl-struct-slot-value 'lsp--workspace 'server-capabilities workspace) capabilities))
  (let* ((root (lsp--workspace-root workspace))
         (connections (mapcar (lambda (connection) (+my/sqls-connection connection root))
                              (+my/sql-connections root))))
    (when connections
      (with-lsp-workspace workspace
        (lsp--set-configuration `(:sqls (:connections ,(vconcat connections))))))))

;; Its slots set by name: this file loads before lsp-mode, so `setf' of its
;; accessors (lsp--client-multi-root...) would be expanded without them.
(after! lsp-sqls
  (when-let* ((client (gethash 'sqls lsp-clients)))
    (setf (cl-struct-slot-value 'lsp--client 'multi-root client) nil
          (cl-struct-slot-value 'lsp--client 'initialized-fn client) #'+my/sqls-initialized)))
