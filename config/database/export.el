;;; $DOOMDIR/config/database/export.el -*- lexical-binding: t; -*-
;; A results grid's rows written to a file: CSV, JSON or INSERT statements;
;; a table's all rows written by usql (see EXPORT in config/database.el).
;; Loaded from config/database.el.

;; ====== ITS FORMATS ======

(defconst +my/database-export-formats
  '(("CSV" . csv) ("JSON" . json) ("INSERT statements" . insert))
  "The formats a grid's rows are written in: their names, their symbols.")

(defun +my/database--export-extension (format)
  "FORMAT's file extension."
  (pcase format ('csv "csv") ('json "json") ('insert "sql")))

(defun +my/database-export-json (table)
  "TABLE (:columns :rows, as a grid shows it) as JSON: an array of objects,
a row each, its columns in order, NULL as null."
  (concat "[\n"
          (mapconcat (lambda (row)
                       (concat "  {"
                               (mapconcat (lambda (cell)
                                            (concat (json-serialize (car cell)) ": " (json-serialize (cdr cell))))
                                          (cl-mapcar #'cons (plist-get table :columns) row)
                                          ", ")
                               "}"))
                     (plist-get table :rows) ",\n")
          (if (plist-get table :rows) "\n" "")
          "]\n"))

(defun +my/database--sql-value (value backend)
  "VALUE (JSON's) as a SQL literal for BACKEND: a number as it is, NULL,
TRUE / FALSE, a string quoted (its quotes doubled; MySQL's backslashes too),
an object or array as its JSON text."
  (pcase value
    (:null "NULL")
    (:false "FALSE")
    ('t "TRUE")
    ((pred numberp) (number-to-string value))
    (_ (let ((text (if (stringp value) value (json-serialize value))))
         (when (eq backend 'mysql)
           (setq text (string-replace "\\" "\\\\" text)))
         (concat "'" (string-replace "'" "''" text) "'")))))

(defun +my/database-export-insert (table name connection)
  "TABLE (:columns :rows) as INSERT statements into NAME (as given:
quoted already, or not) on CONNECTION's database (its quoting), a row
each."
  (let* ((backend (plist-get connection :backend))
         (columns (mapconcat (lambda (column) (+my/database--identifier connection column))
                             (plist-get table :columns) ", ")))
    (mapconcat (lambda (row)
                 (format "insert into %s (%s) values (%s);\n" name columns
                         (mapconcat (lambda (value) (+my/database--sql-value value backend)) row ", ")))
               (plist-get table :rows) "")))

;; ====== THE ROWS SHOWN ======

(defun +my/database--export-root ()
  "Where the grid's exports go by default: its project's root (its .sql
file's, a table's), else its folder."
  (let ((source +my/database-results--source))
    (if (buffer-live-p source)
        (with-current-buffer source (or (+my/database-root) default-directory))
      default-directory)))

(defun +my/database--export-name (result)
  "A name for RESULT's file: the table's (a table's grid), the one its
statement reads FROM, else its connection's and result."
  (or (and (derived-mode-p '+my/database-table-mode) (plist-get +my/database-table--spec :table))
      (let ((case-fold-search t)
            (statement (or (plist-get result :statement) "")))
        (and (string-match "\\bfrom[ \t\n]+\\(?:[\"`]?[[:alnum:]_$]+[\"`]?\\.\\)?[\"`]?\\([[:alnum:]_$]+\\)" statement)
             (match-string 1 statement)))
      (format "%s-result" (or (plist-get result :connection) "query"))))

(defun +my/database--export-file (default)
  "A file asked for, DEFAULT offered; an existing one replaced only once
you say so (else a user error)."
  (let ((file (expand-file-name (read-file-name "Write to: " (file-name-directory default) nil nil
                                                (file-name-nondirectory default)))))
    (when (and (file-exists-p file) (not (y-or-n-p (format "%s exists: replace it? " (abbreviate-file-name file)))))
      (user-error "Not written"))
    file))

(defun +my/database-export-write (file text)
  "TEXT written to FILE (UTF-8), its folder made."
  (make-directory (file-name-directory file) t)
  (let ((coding-system-for-write 'utf-8-unix))
    (write-region text nil file nil 'silent)))

(defun +my/database-results-export (format &optional all)
  "SPC m e in a results grid: its rows written to a file in FORMAT (CSV,
JSON, INSERT statements; asked for), the file asked for (in the project,
named after its table). A table's grid: ALL (asked for, CSV or JSON) its
every row, its WHERE and sort, no LIMIT, written by usql (see EXPORT in
config/database.el)."
  (interactive
   (progn
     (unless (derived-mode-p '+my/database-results-mode)
       (user-error "Not a results grid"))
     (let* ((format (cdr (assoc (completing-read "Export as: " (mapcar #'car +my/database-export-formats) nil t)
                                +my/database-export-formats)))
            (count (length (plist-get +my/database-results--shown :rows))))
       (list format
             (and (derived-mode-p '+my/database-table-mode)
                  (not (eq format 'insert))
                  (equal (completing-read "Rows: " (list (format "This page (%d rows)" count)
                                                         "All of them (its WHERE and sort, no limit)")
                                          nil t)
                         "All of them (its WHERE and sort, no limit)"))))))
  (let* ((result (+my/database-results--current))
         (table +my/database-results--shown)
         (file (+my/database--export-file
                (expand-file-name (concat (+my/database--export-name result) "."
                                          (+my/database--export-extension format))
                                  (+my/database--export-root)))))
    (cond
     (all (+my/database-table-export-all format file))
     ((or (null result) (plist-get result :error) (null (plist-get table :total)))
      (user-error "No rows here to export"))
     (t
      (+my/database-export-write
       file
       (pcase format
         ('csv (concat (+my/database-results-csv table) "\n"))
         ('json (+my/database-export-json table))
         ('insert
          (let* ((connection (or (if (derived-mode-p '+my/database-table-mode)
                                     (plist-get +my/database-table--spec :connection)
                                   (with-current-buffer +my/database-results--source
                                     (+my/database-find (plist-get result :connection))))
                                 (list :backend 'postgres)))
                 (name (if (derived-mode-p '+my/database-table-mode)
                           (+my/database-qualified connection (plist-get +my/database-table--spec :schema)
                                                   (plist-get +my/database-table--spec :table))
                         (read-string "Into the table: " (+my/database--export-name result)))))
            (+my/database-export-insert table name connection)))))
      (message "%d row%s written to %s" (length (plist-get table :rows))
               (if (= (length (plist-get table :rows)) 1) "" "s") (abbreviate-file-name file))))))

;; ====== A TABLE'S EVERY ROW ======

(defun +my/database-table-export-all (format file)
  "The table grid's every row (its WHERE and sort, no LIMIT) written to
FILE in FORMAT (csv, json) by usql, read only, Emacs not waiting; then
counted (a count of its own) and said."
  (unless (memq format '(csv json))
    (user-error "All the rows go as CSV or JSON (INSERT statements: the rows shown)"))
  (let* ((spec (plist-put (plist-put (copy-sequence +my/database-table--spec) :limit nil) :offset 0))
         (connection (plist-get spec :connection))
         (url (+my/database-read-only-url connection +my/database-export-statement-seconds))
         (name (plist-get spec :table))
         (errors (generate-new-buffer " *usql export errors*")))
    (make-directory (file-name-directory file) t)
    (make-process
     :name "usql-export" :noquery t :connection-type 'pipe :buffer nil :stderr errors
     :command (append (list +my/database-usql) (+my/database-usql-options)
                      (list "-q" (if (eq format 'csv) "-C" "-J") "-o" file
                            "-c" (+my/database-table-statement spec) url))
     :sentinel
     (lambda (process _event)
       (unless (process-live-p process)
         (let ((err (with-current-buffer errors (string-trim (buffer-string)))))
           (kill-buffer errors)
           (if (not (eql (process-exit-status process) 0))
               (message "%s: not exported: %s" name
                        (+my/database--error-message (if (string-empty-p err) "usql failed" err)))
             (let ((size (file-size-human-readable (or (file-attribute-size (file-attributes file)) 0) 'si " " "B")))
               (+my/database--usql
                url (+my/database-table-count-statement spec)
                (lambda (status out _err)
                  (let* ((value (and (eql status 0)
                                     (cdr (car (car (plist-get (car (+my/database--parse out)) :rows))))))
                         (count (if (stringp value) (string-to-number value) value)))
                    (message "%s: %s written to %s (%s)" name
                             (if count (format "%s rows" (+my/database--thousands count)) "its rows")
                             (abbreviate-file-name file) size)))
                +my/database-export-statement-seconds)))))))
    (message "Exporting %s to %s…" name (abbreviate-file-name file))))
