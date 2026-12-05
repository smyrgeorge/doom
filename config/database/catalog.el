;;; $DOOMDIR/config/database/catalog.el -*- lexical-binding: t; -*-
;; What a connection holds, read from its database's catalog: its schemas,
;; their tables and views, a table's columns, indexes and foreign keys (see
;; THE EXPLORER in config/database.el). Loaded from config/database.el.
;; Each a usql -J of its own, read only (`+my/database-read-only-url'),
;; Emacs not waiting.

;; ====== NAMES IN SQL ======

(defun +my/database--literal (text)
  "TEXT as a SQL string: in single quotes, its own doubled. A user error
for one with a backslash (MySQL reads it as an escape; usql, a command)."
  (when (string-search "\\" text)
    (user-error "%S: a name with a backslash isn't read here" text))
  (concat "'" (string-replace "'" "''" text) "'"))

(defun +my/database--identifier (connection name)
  "NAME quoted as an identifier for CONNECTION's database: \"name\"
\(PostgreSQL, SQLite), `name` (MySQL), the quote doubled inside."
  (when (string-search "\\" name)
    (user-error "%S: a name with a backslash isn't read here" name))
  (if (eq (plist-get connection :backend) 'mysql)
      (concat "`" (string-replace "`" "``" name) "`")
    (concat "\"" (string-replace "\"" "\"\"" name) "\"")))

(defun +my/database-qualified (connection schema table)
  "SCHEMA's TABLE as CONNECTION's SQL names it: schema.table, quoted
\(SQLite's main: the table alone)."
  (if (or (eq (plist-get connection :backend) 'sqlite) (null schema))
      (+my/database--identifier connection table)
    (concat (+my/database--identifier connection schema) "." (+my/database--identifier connection table))))

;; ====== THE QUERIES ======
;; Each backend's, their columns named alike: schemas (name); the current
;; schema (name); tables (schema_name, name, kind: table or view, estimate:
;; the catalog's row count, null when it has none); a table's columns
;; (name, type, nullable, default_value, pk), indexes (name, is_unique,
;; columns) and foreign keys (name, column_name, ref_schema, ref_table,
;; ref_column: a row a column). Every column aliased: MySQL's
;; information_schema answers COLUMN_NAME otherwise.

(defconst +my/database--system-schemas
  '((postgres . "nspname !~ '^pg_' and nspname <> 'information_schema'")
    (mysql . "schema_name not in ('mysql', 'information_schema', 'performance_schema', 'sys')"))
  "The condition leaving each backend's own schemas out.")

(defun +my/database--catalog-schemas-sql (backend)
  "BACKEND's schemas, then its current one (two statements)."
  (pcase backend
    ('postgres
     (concat "select nspname as name from pg_namespace where "
             (alist-get 'postgres +my/database--system-schemas) " order by nspname;\n"
             "select current_schema() as name;"))
    ('mysql
     (concat "select schema_name as name from information_schema.schemata where "
             (alist-get 'mysql +my/database--system-schemas) " order by schema_name;\n"
             "select database() as name;"))
    ('sqlite "select 'main' as name;\nselect 'main' as name;")))

(defun +my/database--catalog-tables-sql (backend &optional schema)
  "BACKEND's tables and views, SCHEMA's (nil: every schema's)."
  (pcase backend
    ('postgres
     (concat "select n.nspname as schema_name, c.relname as name,"
             " case when c.relkind in ('v', 'm') then 'view' else 'table' end as kind,"
             " case when c.relkind in ('v', 'm') or c.reltuples < 0 then null else c.reltuples::bigint end as estimate"
             " from pg_class c join pg_namespace n on n.oid = c.relnamespace"
             " where c.relkind in ('r', 'p', 'v', 'm', 'f') and "
             (if schema (concat "n.nspname = " (+my/database--literal schema))
               (alist-get 'postgres +my/database--system-schemas))
             " order by n.nspname, c.relname;"))
    ('mysql
     (concat "select table_schema as schema_name, table_name as name,"
             " case table_type when 'VIEW' then 'view' else 'table' end as kind,"
             " case when table_type = 'VIEW' then null else table_rows end as estimate"
             " from information_schema.tables where "
             (if schema (concat "table_schema = " (+my/database--literal schema))
               (string-replace "schema_name" "table_schema" (alist-get 'mysql +my/database--system-schemas)))
             " order by table_schema, table_name;"))
    ('sqlite
     (concat "select 'main' as schema_name, name, type as kind, null as estimate from sqlite_master"
             " where type in ('table', 'view') and name not like 'sqlite!_%' escape '!' order by name;"))))

(defun +my/database--catalog-table-sql (connection schema table)
  "SCHEMA's TABLE on CONNECTION: its columns, indexes and foreign keys
\(three statements)."
  (let ((schema-l (and schema (+my/database--literal schema)))
        (table-l (+my/database--literal table)))
    (pcase (plist-get connection :backend)
      ('postgres
       (let ((relation (format "(quote_ident(%s) || '.' || quote_ident(%s))::regclass" schema-l table-l)))
         (concat
          "select a.attname as name, format_type(a.atttypid, a.atttypmod) as type, not a.attnotnull as nullable,"
          " pg_get_expr(d.adbin, d.adrelid) as default_value,"
          " exists (select 1 from pg_index i where i.indrelid = a.attrelid and i.indisprimary and a.attnum = any(i.indkey)) as pk"
          " from pg_attribute a left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum"
          " where a.attrelid = " relation " and a.attnum > 0 and not a.attisdropped order by a.attnum;\n"
          "select ic.relname as name, i.indisunique as is_unique, pg_get_indexdef(i.indexrelid) as columns"
          " from pg_index i join pg_class ic on ic.oid = i.indexrelid where i.indrelid = " relation
          " order by ic.relname;\n"
          "select con.conname as name, a.attname as column_name, nf.nspname as ref_schema, cf.relname as ref_table,"
          " af.attname as ref_column"
          " from pg_constraint con cross join lateral unnest(con.conkey, con.confkey) as k(col, ref)"
          " join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k.col"
          " join pg_class cf on cf.oid = con.confrelid join pg_namespace nf on nf.oid = cf.relnamespace"
          " join pg_attribute af on af.attrelid = con.confrelid and af.attnum = k.ref"
          " where con.conrelid = " relation " and con.contype = 'f' order by con.conname;")))
      ('mysql
       (let ((where (format "table_schema = %s and table_name = %s" schema-l table-l)))
         (concat
          "select column_name as name, column_type as type, is_nullable = 'YES' as nullable,"
          " column_default as default_value, column_key = 'PRI' as pk"
          " from information_schema.columns where " where " order by ordinal_position;\n"
          "select index_name as name, non_unique = 0 as is_unique,"
          " group_concat(column_name order by seq_in_index separator ', ') as columns"
          " from information_schema.statistics where " where " group by index_name, non_unique order by index_name;\n"
          "select constraint_name as name, column_name as column_name, referenced_table_schema as ref_schema,"
          " referenced_table_name as ref_table, referenced_column_name as ref_column"
          " from information_schema.key_column_usage where " where
          " and referenced_table_name is not null order by constraint_name, ordinal_position;")))
      ('sqlite
       (concat
        "select name as name, type as type, \"notnull\" = 0 as nullable, dflt_value as default_value, pk > 0 as pk"
        " from pragma_table_info(" table-l ");\n"
        "select il.name as name, il.\"unique\" as is_unique, group_concat(ii.name, ', ') as columns"
        " from pragma_index_list(" table-l ") il join pragma_index_info(il.name) ii"
        " group by il.name, il.\"unique\" order by il.name;\n"
        "select 'fk' || id as name, \"from\" as column_name, null as ref_schema, \"table\" as ref_table,"
        " \"to\" as ref_column from pragma_foreign_key_list(" table-l ") order by id, seq;")))))

;; ====== RUNNING THEM ======

(defun +my/database--catalog-run (connection sql done)
  "SQL (statements) run on CONNECTION, read only, Emacs not waiting; then
DONE called with their results, each a list of rows (alists, a column's
name a symbol), or with (:error MESSAGE)."
  (+my/database--usql
   (+my/database-read-only-url connection +my/database-browse-statement-seconds)
   sql
   (lambda (status out err)
     (funcall done
              (if (eql status 0)
                  (mapcar (lambda (item) (plist-get item :rows))
                          (seq-filter (lambda (item) (eq (car item) :rows)) (+my/database--parse out)))
                (list :error (+my/database--error-message
                              (if (string-empty-p err) (format "usql failed (%s)" status) err))))))
   (+ +my/database-browse-statement-seconds 15)))

(defun +my/database--true-p (value)
  "Non-nil if VALUE (JSON's: true, 1, \"t\") says yes."
  (or (eq value t) (equal value 1) (member value '("t" "true" "1" "YES"))))

(defun +my/database--value (row column)
  "ROW's COLUMN (a symbol), nil for NULL."
  (let ((value (alist-get column row)))
    (unless (memq value '(:null nil)) value)))

(defun +my/database-catalog-schemas (connection done)
  "CONNECTION's schemas: DONE called with (:schemas NAMES :current NAME),
or (:error MESSAGE)."
  (+my/database--catalog-run
   connection (+my/database--catalog-schemas-sql (plist-get connection :backend))
   (lambda (results)
     (funcall done
              (if (plist-get results :error) results
                (list :schemas (mapcar (lambda (row) (+my/database--value row 'name)) (nth 0 results))
                      :current (+my/database--value (car (nth 1 results)) 'name)))))))

(defun +my/database--catalog-table-rows (rows)
  "ROWS of a tables query as plists (:schema :name :kind :estimate), kind
a symbol (table, view)."
  (mapcar (lambda (row)
            (list :schema (+my/database--value row 'schema_name)
                  :name (+my/database--value row 'name)
                  :kind (if (equal (+my/database--value row 'kind) "view") 'view 'table)
                  :estimate (let ((n (+my/database--value row 'estimate)))
                              (if (stringp n) (string-to-number n) n))))
          rows))

(defun +my/database-catalog-tables (connection schema done)
  "SCHEMA's tables and views on CONNECTION (nil: every schema's): DONE
called with a list of plists (:schema :name :kind :estimate), or with
\(:error MESSAGE)."
  (+my/database--catalog-run
   connection (+my/database--catalog-tables-sql (plist-get connection :backend) schema)
   (lambda (results)
     (funcall done (if (plist-get results :error) results
                     (+my/database--catalog-table-rows (nth 0 results)))))))

(defun +my/database--index-columns (definition)
  "An index's columns from DEFINITION: PostgreSQL's CREATE INDEX ... USING
btree (a, b) WHERE ...: what follows its method; else DEFINITION."
  (if (string-match " USING [[:alnum:]_]+ \\(.*\\)\\'" definition)
      (let ((columns (match-string 1 definition)))
        (if (string-match "\\`(\\([^()]*\\))\\'" columns) (match-string 1 columns) columns))
    definition))

(defun +my/database-catalog-table (connection schema table done)
  "SCHEMA's TABLE on CONNECTION: DONE called with (:columns :indexes
:foreign-keys), or with (:error MESSAGE). A column (:name :type :nullable
:default :pk :ref), :ref the table and column it refers to (\"customers.id\");
an index (:name :unique :columns); a foreign key (:name :columns :ref)."
  (+my/database--catalog-run
   connection (+my/database--catalog-table-sql connection schema table)
   (lambda (results)
     (funcall
      done
      (if (plist-get results :error) results
        (let* ((fk-rows (nth 2 results))
               (refs (mapcar (lambda (row)
                               (cons (+my/database--value row 'column_name)
                                     (concat (let ((ref-schema (+my/database--value row 'ref_schema)))
                                               (if (and ref-schema (not (equal ref-schema schema)))
                                                   (concat ref-schema ".") ""))
                                             (+my/database--value row 'ref_table)
                                             "." (+my/database--value row 'ref_column))))
                             fk-rows))
               (keys nil))
          ;; A key over several columns: its rows, one key.
          (dolist (row fk-rows)
            (let* ((name (+my/database--value row 'name))
                   (key (assoc name keys)))
              (if key
                  (setcdr key (append (cdr key) (list row)))
                (push (list name row) keys))))
          (list
           :columns (mapcar (lambda (row)
                              (let ((name (+my/database--value row 'name)))
                                (list :name name
                                      :type (+my/database--value row 'type)
                                      :nullable (+my/database--true-p (alist-get 'nullable row))
                                      :default (let ((d (+my/database--value row 'default_value)))
                                                 (and d (format "%s" d)))
                                      :pk (+my/database--true-p (alist-get 'pk row))
                                      :ref (cdr (assoc name refs)))))
                            (nth 0 results))
           :indexes (mapcar (lambda (row)
                              (list :name (+my/database--value row 'name)
                                    :unique (+my/database--true-p (alist-get 'is_unique row))
                                    :columns (+my/database--index-columns
                                              (or (+my/database--value row 'columns) ""))))
                            (nth 1 results))
           :foreign-keys (mapcar (lambda (key)
                                   (let ((rows (cdr key)))
                                     (list :name (car key)
                                           :columns (mapconcat (lambda (row) (+my/database--value row 'column_name))
                                                               rows ", ")
                                           :ref (format "%s(%s)"
                                                        (+my/database--value (car rows) 'ref_table)
                                                        (mapconcat (lambda (row) (+my/database--value row 'ref_column))
                                                                   rows ", ")))))
                                 (nreverse keys)))))))))

;; ====== EVERYTHING AT ONCE ======
;; A connection's every table with its columns, keys and indexes: one run
;; of six statements (schemas, the current one, tables, columns, foreign
;; keys, indexes), not a run a table: hundreds of tables in a second. For
;; the agent's schema (config/database/schema.el). Each statement's rows
;; name their table (schema_name, table_name).

(defun +my/database--catalog-all-sql (backend)
  "BACKEND's catalog, every table's: six statements (see above)."
  ;; The table's own namespace's (n): a foreign key's joins its target's too.
  (let ((pg-schemas (string-replace "nspname" "n.nspname" (alist-get 'postgres +my/database--system-schemas)))
        (my-schemas (string-replace "schema_name" "table_schema" (alist-get 'mysql +my/database--system-schemas))))
    (concat
     (+my/database--catalog-schemas-sql backend) "\n"
     (+my/database--catalog-tables-sql backend) "\n"
     (pcase backend
       ('postgres
        (concat
         "select n.nspname as schema_name, c.relname as table_name, a.attname as name,"
         " format_type(a.atttypid, a.atttypmod) as type, not a.attnotnull as nullable,"
         " exists (select 1 from pg_index i where i.indrelid = c.oid and i.indisprimary and a.attnum = any(i.indkey)) as pk"
         " from pg_attribute a join pg_class c on c.oid = a.attrelid join pg_namespace n on n.oid = c.relnamespace"
         " where c.relkind in ('r', 'p', 'v', 'm', 'f') and a.attnum > 0 and not a.attisdropped and " pg-schemas
         " order by n.nspname, c.relname, a.attnum;\n"
         "select n.nspname as schema_name, c.relname as table_name, con.conname as name, a.attname as column_name,"
         " nf.nspname as ref_schema, cf.relname as ref_table, af.attname as ref_column"
         " from pg_constraint con join pg_class c on c.oid = con.conrelid join pg_namespace n on n.oid = c.relnamespace"
         " cross join lateral unnest(con.conkey, con.confkey) as k(col, ref)"
         " join pg_attribute a on a.attrelid = con.conrelid and a.attnum = k.col"
         " join pg_class cf on cf.oid = con.confrelid join pg_namespace nf on nf.oid = cf.relnamespace"
         " join pg_attribute af on af.attrelid = con.confrelid and af.attnum = k.ref"
         " where con.contype = 'f' and " pg-schemas " order by n.nspname, c.relname, con.conname;\n"
         "select n.nspname as schema_name, c.relname as table_name, ic.relname as name, i.indisunique as is_unique,"
         " i.indisprimary as is_primary, pg_get_indexdef(i.indexrelid) as columns"
         " from pg_index i join pg_class ic on ic.oid = i.indexrelid join pg_class c on c.oid = i.indrelid"
         " join pg_namespace n on n.oid = c.relnamespace where " pg-schemas
         " order by n.nspname, c.relname, ic.relname;"))
       ('mysql
        (concat
         "select table_schema as schema_name, table_name as table_name, column_name as name, column_type as type,"
         " is_nullable = 'YES' as nullable, column_key = 'PRI' as pk"
         " from information_schema.columns where " my-schemas
         " order by table_schema, table_name, ordinal_position;\n"
         "select table_schema as schema_name, table_name as table_name, constraint_name as name,"
         " column_name as column_name, referenced_table_schema as ref_schema, referenced_table_name as ref_table,"
         " referenced_column_name as ref_column from information_schema.key_column_usage"
         " where referenced_table_name is not null and " my-schemas
         " order by table_schema, table_name, constraint_name, ordinal_position;\n"
         "select table_schema as schema_name, table_name as table_name, index_name as name,"
         " non_unique = 0 as is_unique, index_name = 'PRIMARY' as is_primary,"
         " group_concat(column_name order by seq_in_index separator ', ') as columns"
         " from information_schema.statistics where " my-schemas
         " group by table_schema, table_name, index_name, non_unique order by table_schema, table_name, index_name;"))
       ('sqlite
        (let ((tables "from sqlite_master m join %s where m.type in ('table', 'view') and m.name not like 'sqlite!_%%' escape '!'"))
          (concat
           "select 'main' as schema_name, m.name as table_name, p.name as name, p.type as type,"
           " p.\"notnull\" = 0 as nullable, p.pk > 0 as pk "
           (format tables "pragma_table_info(m.name) p") " order by m.name, p.cid;\n"
           "select 'main' as schema_name, m.name as table_name, 'fk' || f.id as name, f.\"from\" as column_name,"
           " null as ref_schema, f.\"table\" as ref_table, f.\"to\" as ref_column "
           (format tables "pragma_foreign_key_list(m.name) f") " order by m.name, f.id, f.seq;\n"
           "select 'main' as schema_name, m.name as table_name, il.name as name, il.\"unique\" as is_unique,"
           " il.origin = 'pk' as is_primary, group_concat(ii.name, ', ') as columns "
           (format tables "pragma_index_list(m.name) il join pragma_index_info(il.name) ii")
           " group by m.name, il.name, il.\"unique\", il.origin order by m.name, il.name;")))))))

(defun +my/database--catalog-group (rows)
  "ROWS by their table: a hash table, (SCHEMA . TABLE) -> its rows, in
order."
  (let ((groups (make-hash-table :test #'equal)))
    (dolist (row (reverse rows))
      (push row (gethash (cons (+my/database--value row 'schema_name) (+my/database--value row 'table_name)) groups)))
    groups))

(defun +my/database-catalog-everything (connection done)
  "CONNECTION's every table: DONE called with (:current SCHEMA :tables
TABLES), each table a plist (:schema :name :kind :estimate :columns
:indexes :foreign-keys) as `+my/database-catalog-table' has them (an
index's :primary too), or with (:error MESSAGE)."
  (+my/database--catalog-run
   connection (+my/database--catalog-all-sql (plist-get connection :backend))
   (lambda (results)
     (funcall
      done
      (if (plist-get results :error) results
        (let ((columns (+my/database--catalog-group (nth 3 results)))
              (fks (+my/database--catalog-group (nth 4 results)))
              (indexes (+my/database--catalog-group (nth 5 results))))
          (list
           :current (+my/database--value (car (nth 1 results)) 'name)
           :tables
           (mapcar
            (lambda (table)
              (let* ((key (cons (plist-get table :schema) (plist-get table :name)))
                     (fk-rows (gethash key fks))
                     (refs (mapcar (lambda (row)
                                     (cons (+my/database--value row 'column_name)
                                           (concat (let ((ref-schema (+my/database--value row 'ref_schema)))
                                                     (if (and ref-schema (not (equal ref-schema (car key))))
                                                         (concat ref-schema ".") ""))
                                                   (+my/database--value row 'ref_table)
                                                   "." (+my/database--value row 'ref_column))))
                                   fk-rows))
                     (keys nil))
                (dolist (row fk-rows)
                  (let* ((name (+my/database--value row 'name))
                         (entry (assoc name keys)))
                    (if entry (setcdr entry (append (cdr entry) (list row))) (push (list name row) keys))))
                (append
                 table
                 (list
                  :columns (mapcar (lambda (row)
                                     (let ((name (+my/database--value row 'name)))
                                       (list :name name :type (+my/database--value row 'type)
                                             :nullable (+my/database--true-p (alist-get 'nullable row))
                                             :pk (+my/database--true-p (alist-get 'pk row))
                                             :ref (cdr (assoc name refs)))))
                                   (gethash key columns))
                  :indexes (mapcar (lambda (row)
                                     (list :name (+my/database--value row 'name)
                                           :unique (+my/database--true-p (alist-get 'is_unique row))
                                           :primary (+my/database--true-p (alist-get 'is_primary row))
                                           :columns (+my/database--index-columns
                                                     (or (+my/database--value row 'columns) ""))))
                                   (gethash key indexes))
                  :foreign-keys (mapcar (lambda (entry)
                                          (let ((rows (cdr entry)))
                                            (list :name (car entry)
                                                  :columns (mapconcat (lambda (row) (+my/database--value row 'column_name)) rows ", ")
                                                  :ref (format "%s(%s)" (+my/database--value (car rows) 'ref_table)
                                                               (mapconcat (lambda (row) (+my/database--value row 'ref_column)) rows ", ")))))
                                        (nreverse keys))))))
            (+my/database--catalog-table-rows (nth 2 results))))))))))
