;;; tests/unit/test-database-diagram.el -*- lexical-binding: t; -*-
;; config/database/diagram.el: a schema's tables (or a table and its
;; neighbours) as a Mermaid erDiagram: entities and their columns (PK, FK,
;; types Mermaid reads), relationships from foreign keys (their sides'
;; cardinality), names of other schemas qualified, only the keys' columns
;; when it's too large; read from the real catalog of a SQLite file, shown
;; in a mermaid-mode buffer with its preview; E in the explorer.

(+test-load "config/emacs" "config/editor" "config/banner" "config/lsp/sql" "config/agent-shell" "config/database"
            "config/notify")
(require 'mermaid-mode)

;; ====== HELPERS ======

(defun +test-diagram--tables ()
  "customers, orders (a foreign key to customers, may be null) and
invoices (one an order: its order_id unique, not null), in public; an
audit table in another schema; and a view."
  (list
   (list :schema "public" :name "customers" :kind 'table
         :columns '((:name "id" :type "bigint" :pk t) (:name "name" :type "character varying(80)" :nullable nil)))
   (list :schema "public" :name "orders" :kind 'table
         :columns '((:name "id" :type "bigint" :pk t)
                    (:name "customer_id" :type "bigint" :nullable t)
                    (:name "total" :type "numeric(10,2)" :nullable t))
         :foreign-keys '((:name "orders_customer" :column-list ("customer_id") :ref-schema "public" :ref-table "customers")))
   (list :schema "public" :name "invoices" :kind 'table
         :columns '((:name "id" :type "bigint" :pk t) (:name "order_id" :type "bigint" :nullable nil))
         :indexes '((:name "invoices_order" :unique t :columns "order_id"))
         :foreign-keys '((:name "invoices_order" :column-list ("order_id") :ref-schema "public" :ref-table "orders")))
   (list :schema "audit" :name "order log" :kind 'table
         :columns '((:name "order_id" :type "bigint" :nullable nil) (:name "at" :type "timestamp with time zone"))
         :foreign-keys '((:name "log_order" :column-list ("order_id") :ref-schema "public" :ref-table "orders")))
   (list :schema "public" :name "big" :kind 'view :columns '((:name "id" :type "bigint")))))

;; ====== ITS TEXT ======

(ert-deftest database-diagram/a-schema-s-text ()
  "An entity a table, its columns (type, name, PK / FK), types made words
Mermaid reads; a relationship a foreign key: the parent's side one (zero
or one when its columns may be null), the child's many (zero or one when
they're unique), labelled with its columns. A title, a %% comment."
  (let ((text (+my/database-er-text (seq-take (+test-diagram--tables) 3) "public" "dev · public")))
    (should (string-prefix-p "%% dev · public\nerDiagram\n" text))
    (should (string-search "  customers {\n    bigint id PK\n    character_varying(80) name\n  }\n" text))
    (should (string-search "    bigint customer_id FK\n    numeric(10,2) total\n" text))
    (should (string-search "  customers |o--o{ orders : \"customer_id\"\n" text))
    (should (string-search "  orders ||--o| invoices : \"order_id\"\n" text))))

(ert-deftest database-diagram/names-mermaid-reads ()
  "A table of another schema: its schema.name, an id Mermaid reads and the
name as its label; a word not starting with a letter prefixed; an empty
type: any; a relationship to a table not drawn left out."
  (let ((text (+my/database-er-text (cdr (+test-diagram--tables)) "public")))
    (should (string-search "  audit_order_log[\"audit.order log\"] {\n" text))
    (should (string-search "    timestamp_with_time_zone at\n" text))
    (should (string-search "  orders ||--o{ audit_order_log : \"order_id\"\n" text))
    ;; customers isn't drawn: orders' key to it left out.
    (should-not (string-search "customers" text)))
  (should (equal (+my/database--er-word "" "any") "any"))
  (should (equal (+my/database--er-word "2nd" "c") "c_2nd"))
  (should (equal (+my/database--er-word "text[]" "any") "text[]")))

(ert-deftest database-diagram/which-tables ()
  "A schema's tables (its views left out); a table and its neighbours:
those it refers to and those referring to it, in any schema; the current
schema's when none is given; a table not there, a user error."
  (let ((everything (list :current "public" :tables (+test-diagram--tables)))
        (names (lambda (tables) (mapcar (lambda (table) (plist-get table :name)) tables))))
    (should (equal (funcall names (+my/database-er-tables everything)) '("customers" "orders" "invoices")))
    (should (equal (funcall names (+my/database-er-tables everything "audit")) '("order log")))
    (should (equal (funcall names (+my/database-er-tables everything "public" "orders"))
                   '("customers" "orders" "invoices" "order log")))
    (should (equal (funcall names (+my/database-er-tables everything "public" "customers")) '("customers" "orders")))
    (should-error (+my/database-er-tables everything "public" "nope") :type 'user-error)))

(ert-deftest database-diagram/too-large-only-its-keys ()
  "A diagram over Mermaid's limit: only its keys' columns (said in its
title); over it even so, a user error pointing at a table's neighbours."
  (let* ((columns (cons '(:name "id" :type "bigint" :pk t)
                        (mapcar (lambda (n) (list :name (format "column_%d" n) :type "text")) (number-sequence 1 30))))
         (everything (list :current "public"
                           :tables (mapcar (lambda (n) (list :schema "public" :name (format "t%d" n) :kind 'table
                                                             :columns columns))
                                           (number-sequence 1 80))))
         (connection '(:name "dev")))
    (let ((text (+my/database-er-diagram-text connection everything)))
      (should (string-search "only the keys' columns" text))
      (should-not (string-search "column_1" text))
      (should (< (length text) +my/database-er-max-size)))
    (let ((+my/database-er-max-size 100))
      (should-error (+my/database-er-diagram-text connection everything) :type 'user-error))))

;; ====== READ AND SHOWN ======

(ert-deftest database-diagram/a-sqlite-diagram-shown ()
  "The real usql on a SQLite file: its tables read, drawn as an erDiagram
in a mermaid-mode buffer (*ER: local · main*), in the window of your work,
its preview opened; E on a table in the explorer: it and its neighbours."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "diagram/project-") t)))
         (previews 0))
    (with-temp-file (expand-file-name ".databases.eld" root)
      (insert "((:name \"local\" :backend sqlite :file \"app.db\"))"))
    (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root)
                  (concat "create table customers (id integer primary key, name text not null);"
                          "create table orders (id integer primary key, customer_id integer not null references customers(id));"
                          "create table tags (id integer primary key, label text);"
                          "create view big as select * from orders;"))
    (cl-letf (((symbol-function '+my/mermaid-preview-show) (lambda () (cl-incf previews))))
      (save-window-excursion
        (delete-other-windows)
        (unwind-protect
            (progn
              (+my/database-er-diagram (car (+my/database-list root)))
              (let ((end (+ (float-time) 15)))
                (while (and (not (get-buffer "*ER: local · main*")) (< (float-time) end))
                  (accept-process-output nil 0.05)))
              (with-current-buffer "*ER: local · main*"
                (should (derived-mode-p 'mermaid-mode))
                (should (eq (window-buffer (selected-window)) (current-buffer)))
                (should (string-match-p "\\`%% local · main · 3 tables · read " (buffer-string)))
                (should (string-search "  customers {\n    integer id PK\n    text name\n  }\n" (buffer-string)))
                (should (string-search "  customers ||--o{ orders : \"customer_id\"\n" (buffer-string)))
                (should (string-search "  tags {" (buffer-string)))
                (should-not (string-search "big" (buffer-string)))
                (should-not (buffer-modified-p)))
              (should (= previews 1))
              ;; E on orders in the explorer: it and its neighbour, not tags.
              (let ((explorer (+my/database-explorer-buffer root)))
                (let ((end (+ (float-time) 15)))
                  (while (and (not (string-search "▸ orders" (with-current-buffer explorer (buffer-string))))
                              (< (float-time) end))
                    (accept-process-output nil 0.05)))
                (with-current-buffer explorer
                  (goto-char (point-min))
                  (search-forward "▸ orders")
                  (+my/database-explorer-er-diagram)))
              (let ((end (+ (float-time) 15)))
                (while (and (not (get-buffer "*ER: local · orders*")) (< (float-time) end))
                  (accept-process-output nil 0.05)))
              (with-current-buffer "*ER: local · orders*"
                (should (string-search "orders and its neighbours · 2 tables" (buffer-string)))
                (should-not (string-search "tags" (buffer-string)))))
          (dolist (name '("*ER: local · main*" "*ER: local · orders*"))
            (when (get-buffer name) (kill-buffer name)))
          (dolist (buffer (buffer-list))
            (when (eq (buffer-local-value 'major-mode buffer) '+my/database-explorer-mode)
              (kill-buffer buffer))))))))
