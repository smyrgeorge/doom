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
;; The project's, as the database client reads them (config/database.el,
;; CONNECTIONS: its .databases.eld, then config.el's global ones), sqls's
;; first one the first of them; a .sql buffer's own (SPC m c) switches it.
;; Each is sent as sqls's settings over the language server connection
;; (workspace/didChangeConfiguration): nothing written to a file, nothing in
;; its environment. Its password: the keyring's for that host, user and port
;; (`+my/keyring-get', config/emacs/keyring.el); a :password in the file is
;; left out by the reader, said.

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

(defconst +my/sqls-drivers '((postgres . "postgresql") (mysql . "mysql") (sqlite . "sqlite3"))
  "sqls's driver for each :backend of .databases.eld.")

(when (modulep! :tools lsp)
  (add-hook 'sql-mode-local-vars-hook #'lsp! 'append))

(setq lsp-disabled-clients              ; each once (loaded again: a reload)
      (seq-union '(sql-ls sql-ls-tramp postgres-ls postgres-ls-tramp)
                 (bound-and-true-p lsp-disabled-clients)))

(defun +my/sqls-connection (connection)
  "CONNECTION (the database client's: config/database/connections.el) as
sqls's settings, an alist; its password the keyring's, if it has one."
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
           (dataSourceName . ,(expand-file-name (plist-get connection :file))))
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
    ;; By slot offset, as the client's below.
    (aset workspace (cl-struct-slot-offset 'lsp--workspace 'server-capabilities) capabilities))
  (let* ((root (lsp--workspace-root workspace))
         (connections (mapcar #'+my/sqls-connection
                              (and (fboundp '+my/database-list) (+my/database-list root)))))
    (when connections
      (with-lsp-workspace workspace
        (lsp--set-configuration `(:sqls (:connections ,(vconcat connections))))))))

;; Its slots set by offset, at run time: this file loads (and is eagerly
;; macroexpanded) before lsp-mode, so neither `setf' of its accessors
;; (lsp--client-multi-root...: expanded without them) nor of
;; `cl-struct-slot-value' (whose expansion checks the struct's type, unknown
;; yet: Emacs 31's later builds stop there) can be used here.
(after! lsp-sqls
  (when-let* ((client (gethash 'sqls lsp-clients)))
    (aset client (cl-struct-slot-offset 'lsp--client 'multi-root) nil)
    (aset client (cl-struct-slot-offset 'lsp--client 'initialized-fn) #'+my/sqls-initialized)))
