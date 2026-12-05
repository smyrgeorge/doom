;;; tests/unit/test-database-explorer.el -*- lexical-binding: t; -*-
;; config/database/catalog.el, explorer.el and table.el: what a connection
;; holds read from its catalog (each backend's SQL; the real usql on a
;; SQLite file when it's installed), the explorer's tree (a connection's
;; schemas, tables and views, a table's columns, indexes and foreign keys,
;; read when opened; no connections said; .databases.eld saved, followed),
;; and a table's rows a page at a time (a LIMIT sent to the server, a row
;; past it telling a next page; sorted, filtered on the server; read only).

(+test-load "config/emacs" "config/editor" "config/banner" "config/lsp/sql" "config/agent-shell" "config/database"
            "config/notify")

;; ====== HELPERS ======

(defun +test-explorer--project (contents)
  "A project folder whose .databases.eld holds CONTENTS (nil: none); its
root (a directory name)."
  (let ((root (file-name-as-directory (make-temp-file (+test-tmp-file "explorer/project-") t))))
    (when contents
      (with-temp-file (expand-file-name ".databases.eld" root) (insert contents)))
    root))

(defun +test-explorer--sqlite-project (&optional more)
  "A project with one SQLite connection (MORE: its other keys, a string),
its file holding customers, orders (a foreign key, an index) and a view;
its root."
  (let ((root (+test-explorer--project
               (format "((:name \"local\" :backend sqlite :file \"app.db\"%s))" (or more "")))))
    (with-temp-buffer
      (call-process "sqlite3" nil t nil (expand-file-name "app.db" root)
                    (concat "create table customers (id integer primary key, name text not null);"
                            "create table orders (id integer primary key, customer_id integer references customers(id),"
                            " total numeric(10,2) default 0, note text);"
                            "create index orders_customer on orders (customer_id);"
                            "create view big as select * from orders where total > 100;"
                            "insert into customers values (1, 'ada'), (2, 'linus');"
                            "insert into orders values (1, 1, 10, null), (2, 2, 250, 'gift'), (3, 1, 30, null),"
                            " (4, 2, 120, null), (5, 1, 5, 'x');")))
    root))

(defun +test-explorer--wait (predicate &optional seconds)
  "Wait up to SECONDS (15) for PREDICATE, processes' output and timers
run meanwhile."
  (let ((end (+ (float-time) (or seconds 15))))
    (while (and (not (funcall predicate)) (< (float-time) end))
      (accept-process-output nil 0.05))
    (funcall predicate)))

(defun +test-explorer--call (function &rest args)
  "FUNCTION called with ARGS and a callback, waited for: what the callback
got."
  (let ((got 'waiting))
    (apply function (append args (list (lambda (value) (setq got value)))))
    (should (+test-explorer--wait (lambda () (not (eq got 'waiting)))))
    got))

(defun +test-explorer--text (buffer)
  "BUFFER's text, without properties."
  (with-current-buffer buffer (buffer-substring-no-properties (point-min) (point-max))))

(defun +test-explorer--goto (buffer text)
  "Point in BUFFER on the line with TEXT."
  (with-current-buffer buffer
    (goto-char (point-min))
    (should (search-forward text nil t))
    (beginning-of-line)))

(defmacro +test-explorer--cleanly (&rest body)
  "BODY, then every explorer, table and .sql buffer made killed."
  (declare (indent 0))
  `(unwind-protect (progn ,@body)
     (dolist (buffer (buffer-list))
       (when (memq (buffer-local-value 'major-mode buffer)
                   '(+my/database-explorer-mode +my/database-table-mode sql-mode))
         (with-current-buffer buffer (set-buffer-modified-p nil))
         (let ((kill-buffer-query-functions nil)) (kill-buffer buffer))))))

;; ====== THE CATALOG'S SQL ======

(ert-deftest database-explorer/names-quoted-for-each-backend ()
  "A name in SQL: a string in single quotes (its own doubled); an
identifier in double quotes (PostgreSQL, SQLite) or backticks (MySQL);
schema.table, SQLite's main the table alone. A backslash refused (MySQL's
escape, usql's commands)."
  (should (equal (+my/database--literal "o'neil") "'o''neil'"))
  (should (equal (+my/database--identifier '(:backend postgres) "my \"t\"") "\"my \"\"t\"\"\""))
  (should (equal (+my/database--identifier '(:backend mysql) "a`b") "`a``b`"))
  (should (equal (+my/database-qualified '(:backend postgres) "public" "orders") "\"public\".\"orders\""))
  (should (equal (+my/database-qualified '(:backend mysql) "shop" "orders") "`shop`.`orders`"))
  (should (equal (+my/database-qualified '(:backend sqlite) "main" "orders") "\"orders\""))
  (should-error (+my/database--literal "a\\b") :type 'user-error)
  (should-error (+my/database--identifier '(:backend postgres) "a\\b") :type 'user-error))

(ert-deftest database-explorer/each-backend-s-catalog ()
  "Each backend's catalog queries: their own schemas left out, every
column aliased alike (MySQL's information_schema answers COLUMN_NAME
otherwise), a table's three statements (columns, indexes, foreign keys)."
  (let ((pg (+my/database--catalog-schemas-sql 'postgres))
        (my (+my/database--catalog-schemas-sql 'mysql)))
    (should (string-search "nspname !~ '^pg_'" pg))
    (should (string-search "current_schema()" pg))
    (should (string-search "'performance_schema'" my))
    (should (string-search "database()" my)))
  (should (string-search "n.nspname = 'public'" (+my/database--catalog-tables-sql 'postgres "public")))
  (should (string-search "c.reltuples" (+my/database--catalog-tables-sql 'postgres "public")))
  (should (string-search "table_schema = 'shop'" (+my/database--catalog-tables-sql 'mysql "shop")))
  (should (string-search "table_schema not in" (+my/database--catalog-tables-sql 'mysql nil)))
  (should (string-search "sqlite_master" (+my/database--catalog-tables-sql 'sqlite)))
  (dolist (backend '(postgres mysql sqlite))
    (let ((sql (+my/database--catalog-table-sql (list :backend backend) "s" "o'rders")))
      (should (= (length (split-string sql ";\n")) 3))
      (should (string-search "'o''rders'" sql))
      (dolist (alias '("as name" "as type" "as nullable" "as default_value" "as pk" "as is_unique"
                       "as columns" "as column_name" "as ref_table" "as ref_column"))
        (should (string-search alias sql))))))

(ert-deftest database-explorer/an-index-s-columns ()
  "An index's columns: PostgreSQL's definition cut to what follows its
method (its parentheses dropped when it's them alone); MySQL's and
SQLite's lists as they are."
  (should (equal (+my/database--index-columns "CREATE UNIQUE INDEX orders_pkey ON public.orders USING btree (id)") "id"))
  (should (equal (+my/database--index-columns "CREATE INDEX o ON public.orders USING btree (created_at DESC, id)")
                 "created_at DESC, id"))
  (should (equal (+my/database--index-columns "CREATE INDEX o ON t USING btree (a) WHERE (b > 0)") "(a) WHERE (b > 0)"))
  (should (equal (+my/database--index-columns "status, total") "status, total")))

;; ====== THE CATALOG, READ ======

(ert-deftest database-explorer/a-sqlite-catalog-read ()
  "The real usql on a SQLite file, read only: its one schema (main), its
tables and views, a table's columns (its primary key, a foreign key's
target), indexes and foreign keys."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (+test-explorer--sqlite-project))
         (connection (car (+my/database-list root))))
    (should (equal (+test-explorer--call #'+my/database-catalog-schemas connection)
                   '(:schemas ("main") :current "main")))
    (should (equal (mapcar (lambda (table) (list (plist-get table :name) (plist-get table :kind)))
                           (+test-explorer--call #'+my/database-catalog-tables connection "main"))
                   '(("big" view) ("customers" table) ("orders" table))))
    (let* ((table (+test-explorer--call #'+my/database-catalog-table connection "main" "orders"))
           (columns (plist-get table :columns)))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) columns) '("id" "customer_id" "total" "note")))
      (should (plist-get (nth 0 columns) :pk))
      (should-not (plist-get (nth 1 columns) :pk))
      (should (equal (plist-get (nth 1 columns) :ref) "customers.id"))
      (should (equal (plist-get (nth 2 columns) :default) "0"))
      (should (equal (plist-get table :indexes) '((:name "orders_customer" :unique nil :columns "customer_id"))))
      (should (equal (plist-get table :foreign-keys)
                     '((:name "fk0" :columns "customer_id" :ref "customers(id)")))))))

(ert-deftest database-explorer/a-catalog-that-fails-says-why ()
  "A connection that can't be read: its error, not an exception."
  (skip-unless (executable-find "usql"))
  (let* ((root (+test-explorer--project "((:name \"gone\" :backend sqlite :file \"nowhere/x.db\"))"))
         (got (+test-explorer--call #'+my/database-catalog-schemas (car (+my/database-list root)))))
    (should (string-match-p "unable to open database file" (plist-get got :error)))))

(ert-deftest database-explorer/read-only-with-a-time-limit ()
  "The catalog read on a read only URL, a statement's time limited:
PostgreSQL's default_transaction_read_only and statement_timeout, MySQL's
transaction_read_only and max_execution_time, SQLite's file read only."
  (let ((+my/database-browse-statement-seconds 7)
        urls)
    (cl-letf (((symbol-function '+my/database--usql)
               (lambda (url _sql _done &optional timeout) (push (cons url timeout) urls))))
      (dolist (connection '((:name "p" :backend postgres :host "h" :database "d" :user "u")
                            (:name "m" :backend mysql :host "h" :database "d" :user "u")
                            (:name "s" :backend sqlite :file "/tmp/a.db")))
        (+my/database-catalog-schemas connection #'ignore)))
    (pcase-let ((`((,sqlite . ,_) (,mysql . ,_) (,postgres . ,timeout)) urls))
      (should (string-search "default_transaction_read_only=on" postgres))
      (should (string-search "statement_timeout=7000" postgres))
      (should (string-search "transaction_read_only=1" mysql))
      (should (string-search "max_execution_time=7000" mysql))
      (should (string-search "mode=ro" sqlite))
      (should (= timeout 22)))))

;; ====== THE TREE ======

(ert-deftest database-explorer/the-tree-read-as-it-opens ()
  "The explorer of a project with one connection: it opened, its schema
and tables read (a spinner meanwhile), the schema it's in and its tables
open; a table opened (TAB): its columns (PK, a foreign key's target),
its indexes and foreign keys; g r reads it again; its line kept."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--sqlite-project))
           (explorer (+my/database-explorer-buffer root)))
      ;; Being read: a spinner on its line.
      (should (string-match-p "▾ ● local  sqlite · app\\.db  . loading… [0-9]+ s" (+test-explorer--text explorer)))
      (should (+test-explorer--wait (lambda () (string-search "Tables 2" (+test-explorer--text explorer)))))
      (let ((text (+test-explorer--text explorer)))
        (should (string-search "▾ ● local  sqlite · app.db\n" text))
        (should (string-search "  ▾ main\n" text))
        (should (string-search "    ▾ Tables 2\n" text))
        (should (string-search "      ▸ customers" text))
        (should (string-search "      ▸ orders" text))
        (should (string-search "    ▸ Views 1\n" text)))
      (+test-explorer--goto explorer "▸ orders")
      (with-current-buffer explorer (+my/database-explorer-toggle))
      (should (+test-explorer--wait (lambda () (string-search "Indexes 1" (+test-explorer--text explorer)))))
      (let ((text (+test-explorer--text explorer)))
        (should (string-match-p "        PK id +integer" text))
        (should (string-match-p "           customer_id +integer → customers\\.id" text))
        (should (string-search "        ▸ Foreign keys 1" text)))
      ;; Its line kept as it's drawn again.
      (with-current-buffer explorer
        (should (equal (get-text-property (line-beginning-position) '+my/database-node) '("local" "main" "orders"))))
      ;; Its indexes opened.
      (+test-explorer--goto explorer "▸ Indexes 1")
      (with-current-buffer explorer (+my/database-explorer-toggle))
      (should (string-search "orders_customer  (customer_id)" (+test-explorer--text explorer)))
      ;; Read again: forgotten, read again.
      (+test-explorer--goto explorer "▾ orders")
      (with-current-buffer explorer
        (+my/database-explorer-reload)
        (should (eq (car (gethash '("local" "main" "orders") +my/database-explorer--read)) :loading)))
      (should (+test-explorer--wait (lambda () (string-search "Indexes 1" (+test-explorer--text explorer))))))))

(ert-deftest database-explorer/its-connections-as-the-file-says ()
  "No connections: said, with Create .databases.eld and New connection…;
the file made with none yet: Open .databases.eld. A connection saved in
it: in the tree; one gone: gone, what was read of it forgotten."
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--project nil))
           (+my/database-connections nil)
           (explorer (+my/database-explorer-buffer root)))
      (should (string-search "No database connections in this project." (+test-explorer--text explorer)))
      (should (string-search "Create .databases.eld" (+test-explorer--text explorer)))
      (should (string-search "New connection…" (+test-explorer--text explorer)))
      (with-temp-file (expand-file-name ".databases.eld" root) (insert ";; none yet\n"))
      (+my/database-explorer-update root)
      (should (string-search "No connections in .databases.eld yet." (+test-explorer--text explorer)))
      (should (string-search "Open .databases.eld" (+test-explorer--text explorer)))
      ;; Saved from Emacs: followed.
      (with-current-buffer (find-file-noselect (expand-file-name ".databases.eld" root))
        (erase-buffer)
        (insert "((:name \"a\" :backend sqlite :file \"a.db\") (:name \"b\" :backend postgres :host \"h\"))")
        (save-buffer))
      (let ((text (+test-explorer--text explorer)))
        (should (string-search "▸ ● a  sqlite · a.db" text))
        (should (string-search "▸ ● b  postgres · h" text)))
      (with-current-buffer explorer
        (puthash '("b") '(:value (:schemas ("public"))) +my/database-explorer--read))
      (with-current-buffer (find-buffer-visiting (expand-file-name ".databases.eld" root))
        (erase-buffer)
        (insert "((:name \"a\" :backend sqlite :file \"a.db\"))")
        (save-buffer))
      (should-not (string-search "● b" (+test-explorer--text explorer)))
      (with-current-buffer explorer
        (should-not (gethash '("b") +my/database-explorer--read))))))

(ert-deftest database-explorer/spc-o-capital-q-toggles-it ()
  "SPC o Q: the explorer of the project on the right, selected; again,
closed. q closes it too."
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--project "((:name \"a\" :backend sqlite :file \"a.db\"))"))
           (default-directory root))
      (should (eq (lookup-key doom-leader-map (kbd "o Q")) #'+my/database-explorer))
      (save-window-excursion
        (delete-other-windows)
        (cl-letf (((symbol-function '+my/database--explorer-ensure) #'ignore))
          (with-temp-buffer
            (setq default-directory root)
            (+my/database-explorer)
            (let ((window (selected-window)))
              (should (eq (buffer-local-value 'major-mode (window-buffer window)) '+my/database-explorer-mode))
              (should (eq (window-parameter window 'window-side) 'right))
              (+my/database-explorer)
              (should-not (window-live-p window)))))))))

;; ====== A TABLE'S ROWS ======

(ert-deftest database-explorer/a-table-s-select ()
  "A table's SELECT: its WHERE, ORDER BY, LIMIT and OFFSET, quoted for its
backend; a row past its limit when peeking. A WHERE typed: one condition
(no ;, no \\), a leading WHERE dropped."
  (let ((spec (list :connection '(:backend postgres) :schema "public" :table "orders" :limit 500 :offset 1000
                    :order '("created_at" . t) :where "status = 'paid'")))
    (should (equal (+my/database-table-statement spec)
                   "select * from \"public\".\"orders\" where status = 'paid' order by \"created_at\" desc limit 500 offset 1000;"))
    (should (string-search "limit 501 offset 1000;" (+my/database-table-statement spec t))))
  (should (equal (+my/database-table-statement (list :connection '(:backend mysql) :schema "shop" :table "orders"
                                                     :limit 10 :offset 0 :order '("id"))
                                               t)
                 "select * from `shop`.`orders` order by `id` asc limit 11;"))
  (should (equal (+my/database--table-where "  WHERE a > 1 ") "a > 1"))
  (should-not (+my/database--table-where "   "))
  (should-error (+my/database--table-where "1=1; drop table t") :type 'user-error)
  (should-error (+my/database--table-where "\\! ls") :type 'user-error))

(ert-deftest database-explorer/the-limit ()
  "A page's rows: the connection's :browse-limit, else
`+my/database-browse-limit' (500); not a number of rows: said."
  (should (= (default-value '+my/database-browse-limit) 500))
  (should (= (+my/database-browse-limit '(:name "a")) 500))
  (should (= (+my/database-browse-limit '(:name "a" :browse-limit 50)) 50))
  (should-error (+my/database-browse-limit '(:name "a" :browse-limit "many")) :type 'user-error))

(ert-deftest database-explorer/a-table-a-page-at-a-time ()
  "A table opened: its first page (the limit's rows) in a grid of its own,
read only; a row past it telling a next page; ] the next, [ back; S sorts
on the server (again the other way, a third time as it was); / a WHERE;
its mode line saying which rows; the statement shown without the row
peeked at. e: its SELECT in a .sql buffer on its connection."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--sqlite-project " :browse-limit 2"))
           (connection (car (+my/database-list root)))
           (urls nil)
           (grid (save-window-excursion
                   (cl-letf* ((start (symbol-function '+my/database--start))
                              ((symbol-function '+my/database--start)
                               (lambda (source connection text begin &optional url)
                                 (push url urls)
                                 (funcall start source connection text begin url))))
                     (+my/database-open-table-view connection "main" "orders")))))
      (cl-flet ((rows () (with-current-buffer grid
                           (should (+test-explorer--wait (lambda () (null +my/database--run))))
                           (mapcar (lambda (entry) (aref (cadr entry) 0)) tabulated-list-entries)))
                (summary () (with-current-buffer grid (substring-no-properties (+my/database-table--summary)))))
        (should (equal (rows) '("1" "2")))
        (should (string-match-p "mode=ro" (car urls)))
        (with-current-buffer grid
          (should (derived-mode-p '+my/database-table-mode))
          (should (equal (buffer-name) "orders · local"))
          (should (plist-get +my/database-table--spec :more))
          (should (string-search "limit 2;" (plist-get (car +my/database-results--history) :statement))))
        (should (string-match-p "\\` rows 1–2  page 1, more  [0-9]+ ms\\'" (summary)))
        ;; Its notice: the table, its connection, its page; its buttons.
        (with-current-buffer grid
          (should (+my/banner-shown-p 'database-table))
          (should (equal (nth 1 (assq 'database-table +my/banner--list)) "orders on local"))
          (should (equal (mapcar #'car (nth 2 (assq 'database-table +my/banner--list))) '("2 rows a page" "Edit as SQL"))))
        (with-current-buffer grid (+my/database-table-next-page))
        (should (equal (rows) '("3" "4")))
        (with-current-buffer grid (+my/database-table-next-page))
        (should (equal (rows) '("5")))
        (should (string-match-p "\\` rows 5–5  page 3, the last" (summary)))
        (with-current-buffer grid (+my/database-table-next-page))
        (should (equal (rows) '("5")))
        (with-current-buffer grid (+my/database-table-previous-page))
        (should (equal (rows) '("3" "4")))
        ;; Sorted on the server, by the column at point: back to page 1.
        (with-current-buffer grid
          (goto-char (point-min))
          (should (text-property-search-forward 'tabulated-list-column-name "total" #'equal))
          (backward-char)
          (+my/database-table-sort))
        (should (equal (rows) '("5" "1")))
        (should (string-search "by total ↑" (summary)))
        ;; Its header marks it.
        (with-current-buffer grid
          (let ((header (car (last header-line-format 1))))
            (setq header (if (stringp header) header (car (last header 1))))
            ;; (:eval (+my/database-results--scrolled-header COLS)): scrolled sideways.
            (when (eq (car-safe header) :eval)
              (setq header (nth 1 (nth 1 header))))
            (should (string-search "total ↑" header))
            (should (eq (get-text-property (string-search "total ↑" header) 'face header) '+my/database-results-marked))))
        (with-current-buffer grid
          (goto-char (point-min))
          (text-property-search-forward 'tabulated-list-column-name "total" #'equal)
          (backward-char)
          (+my/database-table-sort))
        (should (equal (rows) '("2" "4")))
        (should (string-search "by total ↓" (summary)))
        ;; A WHERE.
        (with-current-buffer grid (+my/database-table-filter "note is not null"))
        (should (equal (rows) '("2" "5")))
        (should (string-search "where note is not null" (summary)))
        ;; Its notice: the WHERE, Clear filter.
        (with-current-buffer grid
          (should (string-search "where note is not null" (nth 1 (assq 'database-table +my/banner--list))))
          (should (equal (car (car (nth 2 (assq 'database-table +my/banner--list)))) "Clear filter")))
        (with-current-buffer grid
          (should (string-search "where note is not null order by \"total\" desc limit 2;"
                                 (plist-get (car +my/database-results--history) :statement))))
        ;; Into a .sql buffer.
        (save-window-excursion
          (with-current-buffer (with-current-buffer grid (+my/database-table-edit) (current-buffer))
            (should (derived-mode-p 'sql-mode))
            (should (equal +my/database-buffer-connection "local"))
            (should (string-prefix-p "select * from \"orders\" where note is not null" (buffer-string)))))))))

(ert-deftest database-explorer/a-table-from-the-tree ()
  "RET on a table in the explorer: its rows in a grid of its own, in the
window of your work (not the explorer's), selected; C-u RET: its limit
asked for."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (save-window-excursion
      (delete-other-windows)
      (let* ((root (+test-explorer--sqlite-project))
             (work (selected-window))
             (explorer (+my/database-explorer-buffer root)))
        (should (+test-explorer--wait (lambda () (string-search "Tables 2" (+test-explorer--text explorer)))))
        (select-window (display-buffer-in-side-window explorer '((side . right))))
        (+test-explorer--goto explorer "▸ customers")
        (cl-letf (((symbol-function 'read-number) (lambda (&rest _) 1)))
          (+my/database-explorer-open '(4)))
        (should (eq (selected-window) work))
        (should (derived-mode-p '+my/database-table-mode))
        (should (= (plist-get +my/database-table--spec :limit) 1))
        (should (+test-explorer--wait (lambda () (null +my/database--run))))
        (should (equal (mapcar (lambda (entry) (aref (cadr entry) 1)) tabulated-list-entries) '("ada")))))))

(ert-deftest database-explorer/q-kills ()
  "q in the explorer: closed and killed; in a value's buffer (RET on a cell):
killed too."
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--project "((:name \"a\" :backend sqlite :file \"a.db\"))")))
      (save-window-excursion
        (delete-other-windows)
        (cl-letf (((symbol-function '+my/database--explorer-ensure) #'ignore))
          (with-temp-buffer
            (setq default-directory root)
            (+my/database-explorer-show)
            (let ((buffer (current-buffer)) (window (selected-window)))
              (+my/database-explorer-quit)
              (should-not (buffer-live-p buffer))
              (should-not (window-live-p window)))))))))

(ert-deftest database-explorer/a-value-s-buffer-killed-by-q ()
  "RET on a cell: its value in a buffer of its own, which q kills."
  (with-temp-buffer
    (+my/database-results-mode)
    (setq +my/database-results--history (list (list :items (list (list :rows (list '((name . "ada")))))))
          +my/database-results--index 0)
    (+my/database-results--display)
    (goto-char (point-min))
    (text-property-search-forward 'tabulated-list-column-name "name" #'equal)
    (backward-char)
    (save-window-excursion
      (+my/database-results-value)
      (should (equal (buffer-string) "ada"))
      (should (eq view-exit-action #'kill-buffer)))
    (kill-buffer "*Database value*")))

(ert-deftest database-explorer/the-cell-at-point-highlighted ()
  "In a grid, the cell at point highlighted: its value, not its padding."
  (with-temp-buffer
    (+my/database-results-mode)
    (setq +my/database-results--history (list (list :items (list (list :rows (list '((id . 1) (name . "ada")))))))
          +my/database-results--index 0)
    (+my/database-results--display)
    (goto-char (point-min))
    (text-property-search-forward 'tabulated-list-column-name "name" #'equal)
    (backward-char)
    (+my/database-results--cell-h)
    (should (overlayp +my/database-results--cell))
    (should (equal (buffer-substring (overlay-start +my/database-results--cell) (overlay-end +my/database-results--cell))
                   "ada"))))

(ert-deftest database-explorer/tables-keep-their-tabs ()
  "Tables opened one after the other in the window of your work: each a tab
of it, kept when another is shown (a mode of `+my/tabs-real-modes': real
for Doom, no file though); q closes one, killed, the other's tab kept. Its
SELECT's .sql buffer (e) keeps its tab too."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (save-window-excursion
      (delete-other-windows)
      (let* ((root (+test-explorer--sqlite-project))
             (connection (car (+my/database-list root)))
             (predicate (frame-parameter nil 'buffer-predicate))
             (file (find-file-noselect (expand-file-name ".databases.eld" root))))
        (set-frame-parameter nil 'buffer-predicate #'doom-buffer-frame-predicate)
        (unwind-protect
            (progn
              (switch-to-buffer file)
              (with-current-buffer file (tab-line-mode 1))
              (let* ((orders (+my/database-open-table-view connection "main" "orders"))
                     (customers (progn (with-current-buffer orders (tab-line-mode 1))
                                       (+my/database-open-table-view connection "main" "customers"))))
                (with-current-buffer customers (tab-line-mode 1))
                (should (doom-real-buffer-p orders))
                (should-not (doom-unreal-buffer-p orders))
                (should (equal (+my/tabs-window-buffers) (list file orders customers)))
                ;; Back to the file: both tables still its tabs.
                (switch-to-buffer file)
                (should (equal (+my/tabs-window-buffers) (list file orders customers)))
                ;; q on one: killed, the other kept.
                (switch-to-buffer orders)
                (should (eq (lookup-key (evil-get-auxiliary-keymap +my/database-table-mode-map 'normal) "q")
                            #'quit-window))
                (quit-window)
                (should-not (buffer-live-p orders))
                (should (memq customers (+my/tabs-window-buffers)))
                ;; Its SELECT in a .sql buffer: a tab too.
                (switch-to-buffer customers)
                (should (+test-explorer--wait (lambda () (null (buffer-local-value '+my/database--run customers)))))
                (let ((sql (with-current-buffer customers (+my/database-table-edit) (current-buffer))))
                  (should (doom-real-buffer-p sql)))))
          (set-frame-parameter nil 'buffer-predicate predicate))))))

(ert-deftest database-explorer/expanding-a-table ()
  "A table expanded to its columns: l (and zo, →), TAB, a click on its
arrow; h collapses it, and on a column goes up to its table; RET on a table
expands it too. Its keys: in normal state, the fold keys too."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (let* ((root (+test-explorer--sqlite-project))
           (explorer (+my/database-explorer-buffer root))
           (columns (lambda () (string-search "PK id" (+test-explorer--text explorer)))))
      (should (+test-explorer--wait (lambda () (string-search "Tables 2" (+test-explorer--text explorer)))))
      (with-current-buffer explorer
        (dolist (key '("l" "h" "za" "zo" "zc" "TAB"))
          (should (lookup-key (evil-get-auxiliary-keymap +my/database-explorer-mode-map 'normal) (kbd key))))
        ;; l: expanded.
        (+test-explorer--goto explorer "▸ orders")
        (+my/database-explorer-expand)
        (should (+test-explorer--wait columns))
        ;; l again: still expanded.
        (+my/database-explorer-expand)
        (should (funcall columns))
        ;; h on a column: up to its table; h there: collapsed.
        (+test-explorer--goto explorer "customer_id")
        (+my/database-explorer-collapse)
        (should (equal (get-text-property (point) '+my/database-node) '("local" "main" "orders")))
        (should (eq (get-text-property (point) '+my/database-kind) 'table))
        (+my/database-explorer-collapse)
        (should-not (funcall columns))
        ;; A click on its arrow: expanded.
        (+test-explorer--goto explorer "▸ orders")
        (search-forward "▸")
        (backward-char)
        (cl-letf (((symbol-function 'mouse-set-point) #'ignore))
          (+my/database-explorer-click nil))
        (should (funcall columns))))))

(ert-deftest database-explorer/ret-on-a-table-expands-it-too ()
  "RET on a table: its rows, and its columns shown in the tree beside them."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (save-window-excursion
      (delete-other-windows)
      (let* ((root (+test-explorer--sqlite-project))
             (explorer (+my/database-explorer-buffer root)))
        (should (+test-explorer--wait (lambda () (string-search "Tables 2" (+test-explorer--text explorer)))))
        (select-window (display-buffer-in-side-window explorer '((side . right))))
        (+test-explorer--goto explorer "▸ orders")
        (+my/database-explorer-open)
        (with-current-buffer explorer
          (should (member '("local" "main" "orders") +my/database-explorer--open)))
        (should (+test-explorer--wait (lambda () (string-search "PK id" (+test-explorer--text explorer)))))))))

;; ====== A SCHEMA'S OTHER OBJECTS ======

(defun +test-explorer--sqlite-with-trigger ()
  "The SQLite project (`+test-explorer--sqlite-project') with a trigger on
orders; its root."
  (let ((root (+test-explorer--sqlite-project)))
    (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root)
                  (concat "create table audit (id integer primary key, order_id integer);"
                          "create trigger orders_audit after insert on orders"
                          " begin insert into audit (order_id) values (new.id); end;"))
    root))

(ert-deftest database-explorer/each-backend-s-other-objects ()
  "A schema's functions, procedures, sequences and triggers: PostgreSQL's
from pg_proc (its extensions' left out), pg_class, pg_trigger; MySQL's
routines and triggers; SQLite's triggers. Their columns aliased alike."
  (let ((pg (+my/database--catalog-objects-sql 'postgres "public"))
        (my (+my/database--catalog-objects-sql 'mysql "shop"))
        (lite (+my/database--catalog-objects-sql 'sqlite "main")))
    (should (string-search "pg_proc" pg))
    (should (string-search "d.deptype = 'e'" pg))
    (should (string-search "c.relkind = 'S'" pg))
    (should (string-search "not t.tgisinternal" pg))
    (should (string-search "n.nspname = 'public'" pg))
    (should (string-search "information_schema.routines" my))
    (should (string-search "information_schema.triggers" my))
    (should (string-search "trigger_schema = 'shop'" my))
    (should (string-search "type = 'trigger'" lite))
    (dolist (sql (list pg my lite))
      (dolist (alias '("as kind" "as name" "as arguments" "as detail" "as ident"))
        (should (string-search alias sql)))))
  ;; Usql's commands start with a backslash: none in them.
  (dolist (backend '(postgres mysql sqlite))
    (should-not (string-search "\\" (+my/database--catalog-objects-sql backend "s")))))

(ert-deftest database-explorer/when-a-trigger-fires ()
  "A trigger's short line: when it fires and on what, from PostgreSQL's
and SQLite's CREATE TRIGGER (schema names left out) and MySQL's columns."
  (should (equal (+my/database--trigger-detail
                  "CREATE TRIGGER t BEFORE INSERT OR UPDATE ON public.orders FOR EACH ROW EXECUTE FUNCTION f()")
                 "before insert or update on orders"))
  (should (equal (+my/database--trigger-detail
                  "CREATE TRIGGER orders_audit after insert on orders begin select 1; end")
                 "after insert on orders"))
  (should (equal (+my/database--trigger-detail "CREATE TRIGGER v INSTEAD OF DELETE ON v_items BEGIN END")
                 "instead of delete on v_items"))
  (should (equal (+my/database--trigger-detail "AFTER UPDATE ON orders") "after update on orders"))
  (should-not (+my/database--trigger-detail "something else")))

(ert-deftest database-explorer/each-backend-s-definitions ()
  "An object's definition read: PostgreSQL's pg_get_*def (a function's by
its oid, a trigger's with its function's), MySQL's SHOW CREATE, SQLite's
stored SQL; no backslash; an oid that isn't one refused."
  (let ((pg '(:backend postgres)) (my '(:backend mysql)) (lite '(:backend sqlite)))
    (should (string-search "pg_get_functiondef(16384::oid)"
                           (+my/database--catalog-definition-sql pg "public" '(:kind function :name "f" :ident "16384"))))
    (should (string-search "pg_get_triggerdef(t.oid, true)"
                           (+my/database--catalog-definition-sql pg "public" '(:kind trigger :name "t" :ident "9"))))
    (should (string-search "pg_get_viewdef(c.oid, true)"
                           (+my/database--catalog-definition-sql pg "public" '(:kind view :name "big"))))
    (should (string-search "from pg_sequences where schemaname = 'public' and sequencename = 's'"
                           (+my/database--catalog-definition-sql pg "public" '(:kind sequence :name "s"))))
    (should-error (+my/database--catalog-definition-sql pg "public" '(:kind function :name "f" :ident "1; drop"))
                  :type 'user-error)
    (should (equal (+my/database--catalog-definition-sql my "shop" '(:kind procedure :name "p"))
                   "show create procedure `shop`.`p`;"))
    (should (equal (+my/database--catalog-definition-sql my "shop" '(:kind trigger :name "t"))
                   "show create trigger `shop`.`t`;"))
    (should (string-search "type = 'view'" (+my/database--catalog-definition-sql lite "main" '(:kind view :name "big"))))
    (should-not (+my/database--catalog-definition-sql lite "main" '(:kind trigger :name "t" :definition "CREATE TRIGGER t")))
    (dolist (kind '(view function trigger sequence))
      (should-not (string-search "\\" (+my/database--catalog-definition-sql pg "public" (list :kind kind :name "x" :ident "1"))))))
  ;; MySQL's SHOW CREATE: its text column, not its name's.
  (should (equal (+my/database--definition-text '((View . "big") (Create\ View . "CREATE VIEW big AS select 1")))
                 "CREATE VIEW big AS select 1;"))
  (should (equal (+my/database--definition-text '((definition . "select 1;  "))) "select 1;"))
  (should-not (+my/database--definition-text '((definition . :null)))))

(ert-deftest database-explorer/a-sqlite-schema-s-objects-read ()
  "The real usql on a SQLite file: a schema's contents, its tables and its
trigger (when it fires, its CREATE TRIGGER), in one run; a view's
definition read."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (+test-explorer--sqlite-with-trigger))
         (connection (car (+my/database-list root)))
         (contents (+test-explorer--call #'+my/database-catalog-schema-contents connection "main"))
         (trigger (car (plist-get contents :objects))))
    (should (equal (mapcar (lambda (table) (plist-get table :name)) (plist-get contents :tables))
                   '("audit" "big" "customers" "orders")))
    (should (= (length (plist-get contents :objects)) 1))
    (should (eq (plist-get trigger :kind) 'trigger))
    (should (equal (plist-get trigger :name) "orders_audit"))
    (should (equal (plist-get trigger :detail) "after insert on orders"))
    (should (string-prefix-p "CREATE TRIGGER orders_audit" (plist-get trigger :definition)))
    (should (equal (+test-explorer--call #'+my/database-catalog-definition connection "main" trigger)
                   (list :text (concat (plist-get trigger :definition) ";"))))
    (should (string-match-p "\\`CREATE VIEW big AS select \\* from orders where total > 100;\\'"
                            (plist-get (+test-explorer--call #'+my/database-catalog-definition connection "main"
                                                             '(:kind view :name "big"))
                                       :text)))))

(ert-deftest database-explorer/objects-in-the-tree ()
  "A schema's triggers under a line of their own, with their count; opened:
each with when it fires. RET on one: its definition in a buffer of its own
\(sql-mode, read only, q kills it); d on a view: its; d on a table: a user
error saying what TAB and RET do."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (+test-explorer--cleanly
    (save-window-excursion
      (delete-other-windows)
      (let* ((root (+test-explorer--sqlite-with-trigger))
             (explorer (+my/database-explorer-buffer root)))
        (should (+test-explorer--wait (lambda () (string-search "Tables 3" (+test-explorer--text explorer)))))
        (should (string-search "    ▸ Triggers 1\n" (+test-explorer--text explorer)))
        (should-not (string-search "Functions" (+test-explorer--text explorer)))
        (select-window (display-buffer-in-side-window explorer '((side . right))))
        (+test-explorer--goto explorer "▸ Triggers 1")
        (with-current-buffer explorer (+my/database-explorer-toggle))
        (should (string-search "orders_audit  after insert on orders" (+test-explorer--text explorer)))
        (with-current-buffer explorer
          (should (lookup-key (evil-get-auxiliary-keymap +my/database-explorer-mode-map 'normal) "d"))
          (should (lookup-key (evil-get-auxiliary-keymap +my/database-explorer-mode-map 'normal) "E")))
        ;; RET on it: its definition.
        (+test-explorer--goto explorer "orders_audit")
        (+my/database-explorer-open)
        (should (+test-explorer--wait (lambda () (get-buffer "*Definition: orders_audit (local)*"))))
        (with-current-buffer "*Definition: orders_audit (local)*"
          (should (derived-mode-p 'sql-mode))
          (should (string-prefix-p "CREATE TRIGGER orders_audit" (buffer-string)))
          (should buffer-read-only)
          (should (eq view-exit-action #'kill-buffer))
          (kill-buffer))
        ;; d on the view: its definition; on a table: what to do instead.
        (select-window (get-buffer-window explorer))
        (+test-explorer--goto explorer "▸ Views 1")
        (+my/database-explorer-toggle)
        (+test-explorer--goto explorer "▸ big")
        (+my/database-explorer-definition)
        (should (+test-explorer--wait (lambda () (get-buffer "*Definition: big (local)*"))))
        (should (string-prefix-p "CREATE VIEW big" (+test-explorer--text "*Definition: big (local)*")))
        (kill-buffer "*Definition: big (local)*")
        (select-window (get-buffer-window explorer))
        (+test-explorer--goto explorer "▸ orders")
        (should-error (+my/database-explorer-definition) :type 'user-error)))))
