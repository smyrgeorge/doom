;;; tests/unit/test-lsp-sql.el -*- lexical-binding: t; -*-
;; config/lsp/sql.el: sqls in sql-mode (not in a session), one per project
;; (lsp-mode's client multi-root no more), sent the project's .databases.eld
;; connections as it starts, their passwords the keyring's, over the language
;; server connection: nothing written to a file. No sqls is started.

(load (expand-file-name "../helper-lsp" (file-name-directory (or load-file-name buffer-file-name))) nil t)
(require 'lsp-sqls)

;; ====== HELPERS ======

(defun +test-lsp-sql--project (contents)
  "A project whose .databases.eld holds CONTENTS (a string; nil: no file)."
  (let ((root (+test-lsp--project)))
    (when contents
      (with-temp-file (expand-file-name ".databases.eld" root) (insert contents)))
    root))

(defmacro +test-lsp-sql--with (&rest body)
  "BODY with the keyring a stand-in (`keyring': ((HOST USER PORT) . SECRET),
`asked': what it was asked, the latest first) and warnings noted in
`warnings'."
  (declare (indent 0))
  `(let ((keyring nil) (asked nil) (warnings nil))
     (cl-letf (((symbol-function '+my/keyring-get)
                (cl-function
                 (lambda (&key host user port)
                   (push (list host user port) asked)
                   (cdr (assoc (list host user port) keyring)))))
               ((symbol-function 'display-warning)
                (lambda (_type message &rest _) (push message warnings))))
       ,@body)))

(defconst +test-lsp-sql--three
  "((:name \"dev\" :backend postgres :host \"localhost\" :port 5432
   :database \"app\" :user \"app\" :params (:sslmode \"disable\"))
  (:name \"shop\" :backend mysql :host \"db.example.com\" :port \"3307\"
   :database \"shop\" :user \"me\")
  (:name \"local\" :backend sqlite :file \"db/app.sqlite\"))"
  "A .databases.eld with one connection of each backend.")

;; ====== THE SERVER ======

(ert-deftest lsp-sql/sql-mode-starts-it ()
  "A .sql file (sql-mode) starts its server, as Doom's +lsp modules do."
  (should (memq 'lsp! sql-mode-local-vars-hook)))

(ert-deftest lsp-sql/not-in-a-session ()
  "A usql session (sql-interactive-mode) isn't sql-mode: no server."
  (require 'sql)
  (should-not (provided-mode-derived-p 'sql-interactive-mode 'sql-mode))
  (should-not (memq 'lsp! (bound-and-true-p sql-interactive-mode-local-vars-hook))))

(ert-deftest lsp-sql/one-per-project ()
  "lsp-mode's sqls client, multi-root no more, started by ours."
  (let ((client (gethash 'sqls lsp-clients)))
    (should client)
    (should (equal (lsp--client-major-modes client) '(sql-mode)))
    (should-not (lsp--client-multi-root client))
    (should (eq (lsp--client-initialized-fn client) #'+my/sqls-initialized))))

(ert-deftest lsp-sql/the-only-sql-server ()
  "lsp-mode's other servers for sql-mode off: sql-ls would win over sqls
(priority -1), postgres-ls is offered for download."
  (require 'lsp-sql)
  (require 'lsp-postgres)
  (let ((for-sql (seq-filter (lambda (id)
                               (memq 'sql-mode (lsp--client-major-modes (gethash id lsp-clients))))
                             (hash-table-keys lsp-clients))))
    (should (equal (sort (seq-remove (lambda (id) (memq id lsp-disabled-clients)) for-sql) #'string<)
                   '(sqls sqls-tramp)))
    (should (seq-every-p (lambda (id) (memq id for-sql))
                         '(sql-ls sql-ls-tramp postgres-ls postgres-ls-tramp)))))

;; ====== ITS CONNECTIONS ======

(ert-deftest lsp-sql/connections-read ()
  "The project's .databases.eld, as written."
  (+test-lsp-sql--with
    (let ((connections (+my/sql-connections (+test-lsp-sql--project +test-lsp-sql--three))))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) connections) '("dev" "shop" "local")))
      (should (equal (plist-get (car connections) :params) '(:sslmode "disable")))
      (should-not warnings))))

(ert-deftest lsp-sql/no-file-no-connections ()
  (+test-lsp-sql--with
    (should-not (+my/sql-connections (+test-lsp-sql--project nil)))
    (should-not warnings)))

(ert-deftest lsp-sql/what-it-cant-use-said ()
  "Not read, not a list, a connection without a name or with another
backend: left out, said."
  (+test-lsp-sql--with
    (should-not (+my/sql-connections (+test-lsp-sql--project "((:name \"x\"")))
    (should (string-search "not read" (car warnings)))
    (should-not (+my/sql-connections (+test-lsp-sql--project "\"a string\"")))
    (should (string-search "not a list of connections" (car warnings)))
    (setq warnings nil)
    (let ((connections (+my/sql-connections
                        (+test-lsp-sql--project
                         "((:backend postgres :host \"h\")
                           (:name \"ms\" :backend mssql)
                           (:name \"ok\" :backend sqlite :file \"a.db\"))"))))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) connections) '("ok")))
      (should (= (length warnings) 2))
      (should (seq-find (lambda (w) (string-search "without a :name" w)) warnings))
      (should (seq-find (lambda (w) (string-search ":backend mssql isn't postgres, mysql or sqlite" w))
                        warnings)))))

(ert-deftest lsp-sql/a-password-in-the-file-left-out ()
  "A :password in .databases.eld (committed, plain text) isn't used: said."
  (+test-lsp-sql--with
    (let ((connection (car (+my/sql-connections
                            (+test-lsp-sql--project
                             "((:name \"dev\" :backend postgres :host \"h\" :user \"u\" :password \"plain\"))")))))
      (should (equal connection '(:name "dev" :backend postgres :host "h" :user "u")))
      (should (string-search "dev: its :password is left out: passwords go in the keyring" (car warnings)))
      (should-not (rassoc "plain" (+my/sqls-connection connection "/p/"))))))

(ert-deftest lsp-sql/postgres-mysql-sqlite-as-sqls-takes-them ()
  "Each backend as sqls's settings: its driver, tcp, the port a number, the
password the keyring's for its host, user and port; SQLite's file under the
root, no password asked."
  (+test-lsp-sql--with
    (setq keyring '((("localhost" "app" 5432) . "pg-secret")
                    (("db.example.com" "me" "3307") . "my-secret")))
    (let* ((root (+test-lsp-sql--project +test-lsp-sql--three))
           (sqls (mapcar (lambda (c) (+my/sqls-connection c root)) (+my/sql-connections root))))
      (should (equal (nth 0 sqls)
                     '((alias . "dev") (driver . "postgresql") (proto . "tcp") (host . "localhost")
                       (port . 5432) (user . "app") (passwd . "pg-secret") (dbName . "app")
                       (params (sslmode . "disable")))))
      (should (equal (nth 1 sqls)
                     '((alias . "shop") (driver . "mysql") (proto . "tcp") (host . "db.example.com")
                       (port . 3307) (user . "me") (passwd . "my-secret") (dbName . "shop"))))
      (should (equal (nth 2 sqls)
                     `((alias . "local") (driver . "sqlite3")
                       (dataSourceName . ,(expand-file-name "db/app.sqlite" root)))))
      (should (equal (reverse asked) '(("localhost" "app" 5432) ("db.example.com" "me" "3307")))))))

(ert-deftest lsp-sql/no-password-none-sent ()
  "None in the keyring (a database trusting local users): no passwd."
  (+test-lsp-sql--with
    (should-not (assq 'passwd (+my/sqls-connection
                               '(:name "dev" :backend postgres :host "localhost" :user "app") "/p/")))))

;; ====== SENT AS IT STARTS ======

(defmacro +test-lsp-sql--started (root &rest body)
  "BODY once a stand-in sqls workspace for ROOT has started (its
`capabilities'), what it was sent in `sent'."
  (declare (indent 1))
  `(let ((sent nil)
         (capabilities (list :hoverProvider t)))
     (cl-letf (((symbol-function 'lsp--set-configuration)
                (lambda (settings) (push (list lsp--cur-workspace settings) sent))))
       (let ((workspace (make-lsp--workspace :root ,root :server-capabilities capabilities)))
         (+my/sqls-initialized workspace)
         ,@body))))

(ert-deftest lsp-sql/sent-the-projects-connections ()
  "As its sqls starts: the project's connections, to that workspace, as
lsp-mode's JSON gives them to sqls; its execute commands on."
  (+test-lsp-sql--with
    (setq keyring '((("localhost" "app" 5432) . "pg-secret")))
    (let ((root (+test-lsp-sql--project +test-lsp-sql--three)))
      (+test-lsp-sql--started root
        (should (= (length sent) 1))
        (should (eq (lsp--workspace-root (car (car sent))) root))
        (should (eq (plist-get (lsp--workspace-server-capabilities (car (car sent)))
                               :executeCommandProvider)
                    t))
        (let* ((json (json-parse-string (lsp--json-serialize (cadr (car sent))) :object-type 'alist))
               (connections (alist-get 'connections (alist-get 'sqls json))))
          (should (= (length connections) 3))
          (should (equal (aref connections 0)
                         '((alias . "dev") (driver . "postgresql") (proto . "tcp") (host . "localhost")
                           (port . 5432) (user . "app") (passwd . "pg-secret") (dbName . "app")
                           (params (sslmode . "disable")))))
          (should (equal (alist-get 'driver (aref connections 2)) "sqlite3")))))))

(ert-deftest lsp-sql/nothing-written ()
  "Nothing written in the project (no .sqls/config.json, no config.yml)
nor ~/.config/sqls; nothing sent without connections."
  (+test-lsp-sql--with
    (let* ((root (+test-lsp-sql--project +test-lsp-sql--three))
           (before (directory-files-recursively root "" t)))
      (+test-lsp-sql--started root
        (should (equal (directory-files-recursively root "" t) before))
        (should-not (file-exists-p (expand-file-name "sqls" (or (getenv "XDG_CONFIG_HOME") "~/.config"))))))
    (+test-lsp-sql--started (+test-lsp-sql--project nil)
      (should-not sent))))

;; ====== EDITING ======

(ert-deftest lsp-sql/no-format-on-save ()
  "A migration already run mustn't change on save (its checksum)."
  (should (memq 'sql-mode +format-on-save-disabled-modes)))

(ert-deftest lsp-sql/no-formatter-said ()
  "SPC c f in SQL says there's none (sqls's breaks SQL)."
  (require 'sql)
  (should (eq (lookup-key sql-mode-map [remap +format/region-or-buffer]) #'+my/sql-no-formatter))
  (should (string-search "No SQL formatter"
                         (cadr (should-error (+my/sql-no-formatter) :type 'user-error)))))

(ert-deftest lsp-sql/no-code-actions-no-formatting ()
  "Once started, lsp-mode asks sqls for no code actions (Option+Enter, SPC c
a) and no formatting (Doom's SPC c f, on save); completion and hover stay."
  (+test-lsp-sql--with
    (let ((sent nil)
          (capabilities (list :codeActionProvider t :documentFormattingProvider t
                              :documentRangeFormattingProvider t :hoverProvider t
                              :completionProvider (list :triggerCharacters ["."]))))
      (cl-letf (((symbol-function 'lsp--set-configuration) (lambda (settings) (push settings sent))))
        (let ((workspace (make-lsp--workspace :root (+test-lsp-sql--project nil)
                                              :server-capabilities capabilities)))
          (+my/sqls-initialized workspace)
          (let ((lsp--buffer-workspaces (list workspace)))
            (should-not (lsp-feature? "textDocument/codeAction"))
            (should-not (lsp-feature? "textDocument/formatting"))
            (should-not (lsp-feature? "textDocument/rangeFormatting"))
            (should (lsp-feature? "textDocument/completion"))
            (should (lsp-feature? "textDocument/hover"))))))))

(ert-deftest lsp-sql/capabilities-taken-out-not-nil ()
  "Out of the plist, or of the hash table lsp-mode uses without plists:
there with no value, lsp-mode counts one as there."
  (should (equal (+my/sqls--without '(:hoverProvider t :codeActionProvider t :documentFormattingProvider t)
                                    +my/sqls-capabilities-off)
                 '(:hoverProvider t)))
  (let ((table (make-hash-table :test #'equal)))
    (puthash "hoverProvider" t table)
    (puthash "codeActionProvider" t table)
    (puthash "documentRangeFormattingProvider" t table)
    (+my/sqls--without table +my/sqls-capabilities-off)
    (should (equal (hash-table-keys table) '("hoverProvider"))))
  (should (lsp--capability :codeActionProvider '(:codeActionProvider nil))))

(ert-deftest lsp-sql/completion-is-sqls-alone ()
  "sql-mode adds no completion of its own: sqls's alone."
  (with-temp-buffer
    (sql-mode)
    (should-not (seq-find (lambda (fn) (and (symbolp fn) (string-prefix-p "sql" (symbol-name fn))))
                          completion-at-point-functions))))
