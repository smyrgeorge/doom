;;; tests/unit/test-database-schema.el -*- lexical-binding: t; -*-
;; config/database/schema.el and export.el: a connection's every table read
;; in one run (catalog.el's bulk queries), its schema as text for the agent,
;; cached (in Emacs, on disk) and built again when it may have changed
;; (its connection changed, the agent's DDL, the explorer's g r, --refresh,
;; its age), cmd/database schema; a grid's rows exported (CSV, JSON,
;; INSERT statements), a table's every row written by usql. The real usql
;; on SQLite files when it's installed.

(+test-load "config/emacs" "config/banner" "config/lsp/sql" "config/agent-shell" "config/database"
            "config/notify")

;; ====== HELPERS ======

(defun +test-schema--project (&optional more)
  "A project with one SQLite connection (MORE: its other keys), its file
holding customers, orders (a foreign key, an index) and a view; its root."
  (let ((root (file-name-as-directory (make-temp-file (+test-tmp-file "schema/project-") t))))
    (with-temp-file (expand-file-name ".databases.eld" root)
      (insert (format "((:name \"local\" :backend sqlite :file \"app.db\"%s))" (or more ""))))
    (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root)
                  (concat "create table customers (id integer primary key, name text not null, email text unique);"
                          "create table orders (id integer primary key, customer_id integer references customers(id),"
                          " total numeric(10,2), note text);"
                          "create index orders_customer on orders (customer_id);"
                          "create view big as select * from orders where total > 100;"
                          "insert into customers values (1, 'ada', 'a@x'), (2, 'o''neil', null);"
                          "insert into orders values (1, 1, 10, null), (2, 2, 250, 'it''s, \"quoted\"'), (3, 1, 30, null);"))
    root))

(defun +test-schema--wait (predicate &optional seconds)
  "Wait up to SECONDS (15) for PREDICATE, processes' output read meanwhile."
  (let ((end (+ (float-time) (or seconds 15))))
    (while (and (not (funcall predicate)) (< (float-time) end))
      (accept-process-output nil 0.05))
    (funcall predicate)))

(defun +test-schema--call (function &rest args)
  "FUNCTION called with ARGS, a callback last but for a trailing REFRESH...:
what the callback got, waited for."
  (let ((got 'waiting))
    (apply function (append (list (car args) (lambda (value) (setq got value))) (cdr args)))
    (should (+test-schema--wait (lambda () (not (eq got 'waiting)))))
    got))

(defmacro +test-schema--cache (&rest body)
  "BODY with a cache of its own: Doom's cache folder a temp one, the
schemas in Emacs none."
  (declare (indent 0))
  `(let ((doom-cache-dir (file-name-as-directory (make-temp-file (+test-tmp-file "schema/cache-") t)))
         (+my/database--schemas (make-hash-table :test #'equal)))
     ,@body))

(defun +test-schema--request (root op &rest more)
  "cmd/database's request OP in ROOT (MORE: :connection :refresh),
answered: (STATUS OUT ERR)."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "schema/request-") t))))
    (with-temp-file (expand-file-name "request" dir)
      (insert (string-join (list op (or (plist-get more :connection) "") "" "" root ""
                                 (if (plist-get more :refresh) "refresh" ""))
                           "\n")))
    (with-temp-file (expand-file-name "sql" dir) (insert ""))
    (should (eq (+my/database-agent-request dir) t))
    (should (+test-schema--wait (lambda () (file-exists-p (expand-file-name "status" dir)))))
    (mapcar (lambda (name) (let ((file (expand-file-name name dir)))
                             (and (file-exists-p file) (with-temp-buffer (insert-file-contents file) (buffer-string)))))
            '("status" "out" "err"))))

;; ====== EVERY TABLE AT ONCE ======

(ert-deftest database-schema/every-table-in-one-run ()
  "Each backend's bulk catalog: six statements (schemas, the current one,
tables, columns, foreign keys, indexes), every column aliased alike, its
own schemas left out; one usql run for every table."
  (dolist (backend '(postgres mysql sqlite))
    (let ((sql (+my/database--catalog-all-sql backend)))
      (should (= (length (split-string (string-trim sql) ";\n")) 6))
      (dolist (alias '("as schema_name" "as table_name" "as name" "as type" "as nullable" "as pk"
                       "as column_name" "as ref_table" "as ref_column" "as is_unique" "as is_primary" "as columns"))
        (should (string-search alias sql)))))
  (should (string-search "nspname !~ '^pg_'" (+my/database--catalog-all-sql 'postgres)))
  (should (string-search "table_schema not in" (+my/database--catalog-all-sql 'mysql)))
  (let ((runs 0))
    (cl-letf (((symbol-function '+my/database--usql) (lambda (&rest _) (cl-incf runs))))
      (+my/database-catalog-everything '(:name "a" :backend sqlite :file "/tmp/a.db") #'ignore))
    (should (= runs 1))))

(ert-deftest database-schema/a-sqlite-file-s-every-table ()
  "The real usql on a SQLite file: every table and view, each with its
columns (primary key, a foreign key's target), indexes (its primary key's
marked) and foreign keys."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (+test-schema--project))
         (everything (+test-schema--call #'+my/database-catalog-everything (car (+my/database-list root))))
         (orders (seq-find (lambda (table) (equal (plist-get table :name) "orders")) (plist-get everything :tables))))
    (should (equal (plist-get everything :current) "main"))
    (should (equal (mapcar (lambda (table) (plist-get table :name)) (plist-get everything :tables))
                   '("big" "customers" "orders")))
    (should (equal (mapcar (lambda (c) (plist-get c :name)) (plist-get orders :columns)) '("id" "customer_id" "total" "note")))
    (should (plist-get (car (plist-get orders :columns)) :pk))
    (should (equal (plist-get (nth 1 (plist-get orders :columns)) :ref) "customers.id"))
    (should (equal (plist-get orders :indexes) '((:name "orders_customer" :unique nil :primary nil :columns "customer_id"))))
    (should (equal (plist-get orders :foreign-keys)
                   '((:name "fk0" :columns "customer_id" :column-list ("customer_id") :ref-schema "main"
                            :ref-table "customers" :ref "customers(id)"))))))

;; ====== THE SCHEMA'S TEXT ======

(ert-deftest database-schema/its-text ()
  "The schema as text: a header (the connection, its tables and views, when
read, how to read it again); a table a block, a line a column (type, PK,
not null, a foreign key's target), its indexes but its primary key's;
views marked; another schema's tables by schema.name, said; estimates."
  (let* ((connection '(:name "dev" :backend postgres :host "localhost" :port 5432 :database "app"))
         (text (+my/database-schema-text
                connection
                '(:current "public"
                  :tables ((:schema "public" :name "orders" :kind table :estimate 48210
                            :columns ((:name "id" :type "bigint" :nullable nil :pk t)
                                      (:name "customer_id" :type "bigint" :nullable t :ref "customers.id")
                                      (:name "status" :type "TEXT" :nullable nil))
                            :indexes ((:name "orders_pkey" :unique t :primary t :columns "id")
                                      (:name "orders_created" :unique nil :columns "created_at DESC")))
                           (:schema "audit" :name "log" :kind table :columns ((:name "at" :type "timestamptz" :nullable t)))
                           (:schema "public" :name "paid" :kind view :columns ((:name "id" :type "bigint" :nullable t)))))
                (float-time (encode-time '(0 30 14 5 12 2026 nil nil nil))))))
    (should (string-prefix-p "dev (postgres, postgres · localhost:5432/app): 2 tables, 1 view. Read 2026-12-05 14:30;" text))
    (should (string-search "Names without a schema are public's.\n" text))
    (should (string-search "\norders  ~48,210 rows\n  id bigint PK\n  customer_id bigint → customers.id\n  status text not null\n  index orders_created (created_at DESC)\n" text))
    (should-not (string-search "orders_pkey" text))
    (should (string-search "\naudit.log\n  at timestamptz\n" text))
    (should (string-search "\nview paid\n  id bigint\n" text))))

;; ====== ITS CACHE ======

(ert-deftest database-schema/cached-then-built-again-when-it-may-have-changed ()
  "Built once, then answered from Emacs, then from disk (a restart); built
again when: its connection changed, --refresh, it's older than its max age,
it was forgotten. Asked for twice while built: one build, both answered."
  (+test-schema--cache
    (let* ((builds 0)
           (pending nil)
           (connection '(:name "a" :backend sqlite :file "/tmp/a.db" :root "/tmp/p/"))
           (everything '(:current "main" :tables ((:schema "main" :name "t" :kind table
                                                  :columns ((:name "id" :type "integer" :nullable t)))))))
      (cl-letf (((symbol-function '+my/database-catalog-everything)
                 (lambda (_connection done) (cl-incf builds) (push done pending))))
        (cl-flet ((ask (c &optional refresh)
                    (let (got)
                      (+my/database-schema c (lambda (answer) (setq got answer)) refresh)
                      ;; The catalog answers.
                      (while pending (funcall (pop pending) everything))
                      got)))
          (should (string-search "\nt\n  id integer\n" (plist-get (ask connection) :text)))
          (should (= builds 1))
          (ask connection)
          (should (= builds 1))
          ;; On disk, across a restart.
          (should (file-exists-p (+my/database--schema-file connection)))
          (clrhash +my/database--schemas)
          (ask connection)
          (should (= builds 1))
          ;; Its connection changed.
          (ask (plist-put (copy-sequence connection) :file "/tmp/b.db"))
          (should (= builds 2))
          ;; --refresh.
          (ask connection t)
          (should (= builds 3))
          ;; Older than its max age.
          (let ((+my/database-schema-max-age 0))
            (ask connection))
          (should (= builds 4))
          ;; Forgotten.
          (+my/database-schema-forget connection)
          (should-not (file-exists-p (+my/database--schema-file connection)))
          (ask connection)
          (should (= builds 5))
          ;; Twice while it's built: one build.
          (let (first second)
            (+my/database-schema connection (lambda (a) (setq first a)) t)
            (+my/database-schema connection (lambda (a) (setq second a)))
            (should (= builds 6))
            (funcall (pop pending) everything)
            (should (plist-get first :text))
            (should (equal first second))))))))

(ert-deftest database-schema/the-agent-s-ddl-and-the-explorer-s-g-r-forget-it ()
  "The agent's DDL committed (cmd/database exec), the explorer's g r on its
connection: its cached schema forgotten. Another statement: kept."
  (+test-schema--cache
    (let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "schema/forget-") t)))
           (_ (with-temp-file (expand-file-name ".databases.eld" root)
                (insert "((:name \"a\" :backend sqlite :file \"a.db\"))")))
           (connection (car (+my/database-list root)))
           (key (+my/database--schema-key connection))
           (dir (file-name-as-directory (make-temp-file (+test-tmp-file "schema/dir-") t))))
      (cl-flet ((cache () (puthash key (list :connection connection :at (float-time) :text "x") +my/database--schemas)))
        (cl-letf (((symbol-function '+my/database--usql) (lambda (_url _sql done &optional _) (funcall done 0 "" ""))))
          (cache)
          (+my/database--agent-commit dir connection "insert into t values (1);")
          (should (gethash key +my/database--schemas))
          (+my/database--agent-commit dir connection "alter table t add column x int;")
          (should-not (gethash key +my/database--schemas)))
        (cache)
        (cl-letf (((symbol-function '+my/database--explorer-ensure) #'ignore))
          (let ((explorer (+my/database-explorer-buffer root)))
            (unwind-protect
                (with-current-buffer explorer
                  (goto-char (point-min))
                  (+my/database-explorer-reload)
                  (should-not (gethash key +my/database--schemas)))
              (kill-buffer explorer))))))))

;; ====== CMD/DATABASE SCHEMA ======

(ert-deftest database-schema/cmd-database-schema ()
  "cmd/database schema: the connection's schema as text (the real usql on
a SQLite file), cached: --refresh builds it again; a connection kept from
agents refused. Sessions are told of it."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-schema--cache
    (let ((root (+test-schema--project)))
      (pcase-let ((`(,status ,out ,_) (+test-schema--request root "schema")))
        (should (equal status "0"))
        (should (string-prefix-p "local (sqlite, sqlite · app.db): 2 tables, 1 view." out))
        (should (string-search "\norders\n  id integer PK\n  customer_id integer → customers.id\n" out))
        (should (string-search "  index orders_customer (customer_id)\n" out)))
      (let ((at (plist-get (gethash (+my/database--schema-key (car (+my/database-list root))) +my/database--schemas) :at)))
        (sleep-for 0.01)
        (+test-schema--request root "schema")
        (should (= at (plist-get (gethash (+my/database--schema-key (car (+my/database-list root))) +my/database--schemas) :at)))
        (+test-schema--request root "schema" :refresh t)
        (should (> (plist-get (gethash (+my/database--schema-key (car (+my/database-list root))) +my/database--schemas) :at) at))))
    (let ((kept (+test-schema--project " :agent nil")))
      (pcase-let ((`(,status ,_ ,err) (+test-schema--request kept "schema")))
        (should (equal status "1"))
        (should (string-search "No database connections here for you" err))))
    (let ((root (+test-schema--project)))
      (let ((default-directory root))
        (should (string-search "`schema [--connection NAME] [--refresh]`" (+my/database-agent-context)))))))

(ert-deftest database-schema/the-script-takes-schema ()
  "cmd/database, the script: schema takes --connection and --refresh (no
Emacs to ask: status 3), no other argument (a wrong use: 2)."
  (let ((script (expand-file-name "cmd/database" +test-root))
        (process-environment (cons "EMACSCLIENT=false" process-environment)))
    (should (= (call-process script nil nil nil "schema" "--refresh" "--connection" "a") 3))
    (should (= (call-process script nil nil nil "schema" "extra") 2))))

;; ====== EXPORT ======

(ert-deftest database-schema/export-formats ()
  "A grid's rows as JSON (objects, columns in order, NULL null) and as
INSERT statements (its backend's quoting: quotes doubled, MySQL's
backslashes too; NULL, TRUE, FALSE, numbers as they are)."
  (let ((table '(:columns ("id" "name" "ok") :rows ((1 "o'neil" t) (2 :null :false)))))
    (should (equal (+my/database-export-json table)
                   "[\n  {\"id\": 1, \"name\": \"o'neil\", \"ok\": true},\n  {\"id\": 2, \"name\": null, \"ok\": false}\n]\n"))
    (should (equal (+my/database-export-json '(:columns ("a") :rows nil)) "[\n]\n"))
    (should (equal (+my/database-export-insert table "\"t\"" '(:backend postgres))
                   "insert into \"t\" (\"id\", \"name\", \"ok\") values (1, 'o''neil', TRUE);\ninsert into \"t\" (\"id\", \"name\", \"ok\") values (2, NULL, FALSE);\n"))
    (should (equal (+my/database--sql-value "a\\b" 'mysql) "'a\\\\b'"))
    (should (equal (+my/database--sql-value "a\\b" 'postgres) "'a\\b'"))))

(ert-deftest database-schema/a-table-s-page-and-every-row-exported ()
  "A table's grid exported: its page as CSV and INSERT statements (named
after its table, in the project); every row (its WHERE, no LIMIT) as CSV,
written by usql, counted and said."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (+test-schema--project " :browse-limit 2"))
         (connection (car (+my/database-list root)))
         (grid (save-window-excursion (+my/database-open-table-view connection "main" "orders"))))
    (unwind-protect
        (with-current-buffer grid
          (should (+test-schema--wait (lambda () (null +my/database--run))))
          (cl-letf (((symbol-function 'read-file-name)
                     (lambda (_prompt dir &rest _) (expand-file-name "out" dir)))
                    ((symbol-function 'y-or-n-p) (lambda (&rest _) t)))
            ;; Its page as CSV.
            (+my/database-results-export 'csv)
            (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "out" root)) (buffer-string))
                           "id,customer_id,total,note\n1,1,10,\n2,2,250,\"it's, \"\"quoted\"\"\"\n"))
            ;; As INSERT statements, into its table.
            (+my/database-results-export 'insert)
            (should (string-search "insert into \"orders\" (\"id\", \"customer_id\", \"total\", \"note\") values (2, 2, 250, 'it''s, \"quoted\"');"
                                   (with-temp-buffer (insert-file-contents (expand-file-name "out" root)) (buffer-string))))
            ;; Every row, a WHERE: usql writes them, counted.
            (+my/database-table-filter "total > 5")
            (should (+test-schema--wait (lambda () (null +my/database--run))))
            (delete-file (expand-file-name "out" root))
            (+my/database-results-export 'csv t)
            (should (+test-schema--wait (lambda () (> (+test-messages "orders: 3 rows written to") 0))))
            (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "out" root)) (buffer-string))
                           "id,customer_id,total,note\n1,1,10,\n2,2,250,\"it's, \"\"quoted\"\"\"\n3,1,30,\n"))))
      (kill-buffer grid))))

(ert-deftest database-schema/a-sql-file-s-result-exported ()
  "A .sql file's grid exported as JSON, its file named after the table its
statement reads FROM; SPC m e and C-c C-e in a grid."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let ((root (+test-schema--project)))
    (with-current-buffer (find-file-noselect (expand-file-name "q.sql" root))
      (unwind-protect
          (progn
            (erase-buffer)
            (insert "select id, name from customers order by id;\n")
            (goto-char (point-min))
            (+my/database-run)
            (should (+test-schema--wait (lambda () (null +my/database--run))))
            (with-current-buffer (+my/database-results-buffer (current-buffer))
              (should (eq (lookup-key +my/database-results-mode-map (kbd "C-c C-e")) #'+my/database-results-export))
              (let (offered)
                (cl-letf (((symbol-function 'read-file-name)
                           (lambda (_prompt dir _ _ default) (setq offered default) (expand-file-name default dir))))
                  (+my/database-results-export 'json))
                (should (equal offered "customers.json"))
                (should (equal (with-temp-buffer (insert-file-contents (expand-file-name "customers.json" root)) (buffer-string))
                               "[\n  {\"id\": 1, \"name\": \"ada\"},\n  {\"id\": 2, \"name\": \"o'neil\"}\n]\n")))))
        (set-buffer-modified-p nil)
        (when-let* ((grid (+my/database-results-buffer (current-buffer)))) (kill-buffer grid))
        (kill-buffer)))))
