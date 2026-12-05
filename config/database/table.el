;;; $DOOMDIR/config/database/table.el -*- lexical-binding: t; -*-
;; A table opened from the explorer: its rows, a page at a time, in a
;; results grid of its own (see TABLES in config/database.el). Loaded from
;; config/database.el.
;; Its SELECT built here (LIMIT, OFFSET, ORDER BY, WHERE) and run as a .sql
;; file's is (config/database/results.el), on a read only connection.

;; ====== ITS STATE ======

(defvar-local +my/database-table--spec nil
  "In a table's grid: what it shows, a plist: :connection (its plist)
:schema :table :limit :offset :order ((COLUMN . DESCENDING) or nil) :where
:estimate (the catalog's count, or nil) :more (a next page is there).")

(defun +my/database-browse-limit (connection)
  "The rows a page of CONNECTION's tables has: its :browse-limit, else
`+my/database-browse-limit'."
  (let ((limit (or (plist-get connection :browse-limit) +my/database-browse-limit)))
    (unless (and (natnump limit) (> limit 0))
      (user-error "%s's :browse-limit isn't a number of rows: %S" (plist-get connection :name) limit))
    limit))

(defun +my/database-table-statement (spec &optional peek)
  "SPEC's SELECT (see `+my/database-table--spec'): its WHERE, ORDER BY,
LIMIT and OFFSET (no :limit: every row, an export's); PEEK: a row past its
limit (whether there's a next page)."
  (let* ((connection (plist-get spec :connection))
         (order (plist-get spec :order))
         (offset (or (plist-get spec :offset) 0)))
    (concat "select * from " (+my/database-qualified connection (plist-get spec :schema) (plist-get spec :table))
            (and (plist-get spec :where) (concat " where " (plist-get spec :where)))
            (and order (concat " order by " (+my/database--identifier connection (car order))
                               (if (cdr order) " desc" " asc")))
            (and (plist-get spec :limit) (format " limit %d" (+ (plist-get spec :limit) (if peek 1 0))))
            (and (> offset 0) (format " offset %d" offset))
            ";")))

(defun +my/database-table-count-statement (spec)
  "SPEC's rows counted: its table's, its WHERE's."
  (concat "select count(*) as n from "
          (+my/database-qualified (plist-get spec :connection) (plist-get spec :schema) (plist-get spec :table))
          (and (plist-get spec :where) (concat " where " (plist-get spec :where)))
          ";"))

(defun +my/database--table-where (text)
  "TEXT, a WHERE typed, checked: one condition, no ; and no \\ (another
statement, usql's commands). Nil if it's empty; a user error if it isn't
one."
  (let ((text (string-trim (or text ""))))
    (cond ((string-empty-p text) nil)
          ((string-search ";" text) (user-error "No ; in a WHERE: one condition, not another statement"))
          ((string-search "\\" text) (user-error "No \\ in a WHERE (usql's commands)"))
          (t (replace-regexp-in-string "\\`where[ \t\n]+" "" text t)))))

;; ====== ITS GRID ======

(define-derived-mode +my/database-table-mode +my/database-results-mode "Table"
  "A table's rows, a page at a time (see TABLES in config/database.el).
\\{+my/database-table-mode-map}"
  (setq-local +my/database-results--source (current-buffer)
              ;; Its pages aren't a history: M-p / M-n have none.
              +my/database-results-history 1
              revert-buffer-function #'+my/database-table-reload
              mode-line-process '(:eval (+my/database-table--summary)))
  ;; A buffer of the window of your work, a tab of it (a .sql file's grid,
  ;; attached below it, has none: config/editor/tabs.el turns it on again).
  (kill-local-variable 'tab-line-exclude)
  (kill-local-variable '+my/attached-tab-line)
  ;; Its notice, again once a page is shown (the grid's header line made
  ;; anew: config/banner.el makes room in it again).
  (add-hook '+my/database-results-display-hook #'+my/database-table--notice nil t)
  (add-hook 'kill-buffer-hook #'+my/database--table-kill-h nil t))

(defvar-local +my/database-table--notice-shown nil
  "In a table's grid: its notice shown (config/banner.el); its ✕ closes it
for good.")

(defun +my/database-table--notice ()
  "The grid's notice at its top: its table, connection and WHERE, with
Clear filter (a WHERE), N rows a page (its page's size, changed) and Edit as
SQL. None once its ✕ closed it."
  (when (and (fboundp '+my/banner-show) +my/database-table--spec
             (not (eq +my/database-table--notice-shown 'closed)))
    (if (and +my/database-table--notice-shown (not (+my/banner-shown-p 'database-table)))
        (setq +my/database-table--notice-shown 'closed)
      (let* ((spec +my/database-table--spec)
             (connection (plist-get spec :connection)))
        (+my/banner-show
         'database-table
         (concat (if (or (eq (plist-get connection :backend) 'sqlite) (null (plist-get spec :schema)))
                     (plist-get spec :table)
                   (concat (plist-get spec :schema) "." (plist-get spec :table)))
                 " on " (plist-get connection :name)
                 (and (plist-get spec :where) (concat " · where " (plist-get spec :where))))
         :type 'info
         ;; Its page's size the button changing it.
         :actions (append (and (plist-get spec :where) '(("Clear filter" . +my/database-table-clear-filter)))
                          (list (cons (format "%d rows a page" (plist-get spec :limit)) #'+my/database-table-limit)
                                '("Edit as SQL" . +my/database-table-edit))))
        (setq +my/database-table--notice-shown t)))))

(defun +my/database--table-kill-h ()
  "A table's grid killed: its run with it."
  (when (process-live-p +my/database--run)
    (delete-process +my/database--run)))

(defun +my/database--table-name (connection schema table current)
  "The grid's name for SCHEMA's TABLE on CONNECTION: TABLE · NAME, its
schema first when it isn't CURRENT (the connection's)."
  (format "%s · %s" (if (or (null schema) (equal schema current) (eq (plist-get connection :backend) 'sqlite))
                        table
                      (concat schema "." table))
          (plist-get connection :name)))

(defun +my/database-open-table-view (connection schema table &rest options)
  "SCHEMA's TABLE on CONNECTION, its rows in a grid of its own, shown in
the window of your work and selected; its first page read. OPTIONS: :limit
\(else `+my/database-browse-limit'), :estimate (the catalog's count),
:current (the connection's schema, for its name). The grid it is already,
its page read again."
  (let* ((root (or (plist-get connection :root) default-directory))
         (name (+my/database--table-name connection schema table (plist-get options :current)))
         (existing (seq-find (lambda (buffer)
                               (with-current-buffer buffer
                                 (and (derived-mode-p '+my/database-table-mode)
                                      (equal (plist-get (plist-get +my/database-table--spec :connection) :name)
                                             (plist-get connection :name))
                                      (equal (plist-get +my/database-table--spec :schema) schema)
                                      (equal (plist-get +my/database-table--spec :table) table)
                                      (equal default-directory root))))
                             (buffer-list)))
         (buffer (or existing (generate-new-buffer name))))
    (with-current-buffer buffer
      (unless existing
        (setq default-directory root)
        (+my/database-table-mode))
      (setq +my/database-table--spec
            (list :connection connection :schema schema :table table
                  :limit (or (plist-get options :limit) (+my/database-browse-limit connection))
                  :offset 0 :order nil :where nil
                  :estimate (plist-get options :estimate) :more nil))
      (+my/database-table--run))
    (let ((window (+my/database--work-window)))
      (set-window-buffer window buffer)
      (select-window window))
    (unless existing
      (message "%s" (+my/database-table--keys)))
    buffer))

(defun +my/database-table--keys ()
  "The table's keys, for the echo area: ] next page  [ previous..."
  (mapconcat (lambda (key)
               (concat (propertize (car key) 'face 'help-key-binding) " " (propertize (cdr key) 'face 'shadow)))
             '(("]" . "next page") ("[" . "previous") ("S" . "sort by column") ("/" . "filter")
               ("e" . "edit as SQL") ("RET" . "whole value") ("C-c C-a" . "to your agent") ("q" . "close"))
             "   "))

(defun +my/database-table--run ()
  "The grid's page read (its spec's SELECT, a row past its limit), read
only; its rows shown once they come."
  (let* ((spec +my/database-table--spec)
         (connection (plist-get spec :connection))
         (statement (+my/database-table-statement spec t))
         (shown (+my/database-table-statement spec))
         (grid (current-buffer)))
    (unless (executable-find +my/database-usql)
      (user-error "No usql: scripts/tools.sh installs it"))
    (when (process-live-p +my/database--run)
      (+my/database-cancel))
    ;; As many rows as a page has, not the .sql grids' cap.
    (setq-local +my/database-results-max-rows (max (plist-get spec :limit) (default-value '+my/database-results-max-rows)))
    (setq +my/database--run
          (+my/database--start grid connection statement nil
                               (+my/database-read-only-url connection +my/database-browse-statement-seconds)))
    (process-put +my/database--run 'transform
                 (lambda (result) (+my/database--table-page grid shown result)))
    (+my/database--results-running grid connection statement)
    (+my/database--running-start +my/database--run)))

(defun +my/database--table-page (grid shown result)
  "RESULT, GRID's page read with a row past its limit: that row taken out,
whether it was there kept (:more); its statement SHOWN (without it)."
  (let ((result (plist-put (copy-sequence result) :statement shown)))
    (when (buffer-live-p grid)
      (with-current-buffer grid
        (let* ((limit (plist-get +my/database-table--spec :limit))
               (items (plist-get result :items))
               (last (car (last items)))
               (rows (and (eq (car last) :rows) (plist-get last :rows))))
          (setq +my/database-table--spec
                (plist-put +my/database-table--spec :more (and rows (> (length rows) limit) t)))
          ;; Its sort marked in its header.
          (let ((order (plist-get +my/database-table--spec :order)))
            (setq +my/database-results--marked (and order (cons (car order) (if (cdr order) "↓" "↑")))))
          (when (and rows (> (length rows) limit))
            (setq result (plist-put result :items
                                    (append (butlast items) (list (list :rows (seq-take rows limit))))))))))
    result))

(defun +my/database-table--summary ()
  "The grid's mode line: the rows shown (of about how many), its page, its
sort and WHERE, the time it took, its connection; running, said."
  (let* ((spec +my/database-table--spec)
         (run +my/database--run)
         (result (car +my/database-results--history))
         (connection (plist-get (plist-get spec :connection) :name)))
    (cond
     ((process-live-p run)
      (concat " " (+my/database-running-text run) " · " connection))
     ((null result) "")
     ((plist-get result :error) (concat " " (propertize "failed" 'face 'error) " · " connection))
     (t
      (let* ((count (length (plist-get +my/database-results--shown :rows)))
             (offset (or (plist-get spec :offset) 0))
             (limit (plist-get spec :limit))
             (estimate (and (null (plist-get spec :where)) (plist-get spec :estimate)))
             (order (plist-get spec :order)))
        (cl-flet ((dim (text) (propertize text 'face 'shadow)))
          (concat
           " "
           (cond ((zerop count) (if (zerop offset) "no rows" "no more rows"))
                 ((and (zerop offset) (not (plist-get spec :more)))
                  (concat (propertize (number-to-string count) 'face 'bold) (dim (if (= count 1) " row" " rows"))))
                 (t (concat (dim "rows ") (propertize (format "%d–%d" (1+ offset) (+ offset count)) 'face 'bold))))
           (cond ((and estimate (or (plist-get spec :more) (> offset 0)))
                  (concat (dim (format " of ~%s  page " (+my/database--thousands estimate)))
                          (format "%d/~%d" (1+ (/ offset limit))
                                  (max (1+ (/ offset limit)) (ceiling estimate (float limit))))))
                 ((plist-get spec :more) (concat (dim "  page ") (format "%d" (1+ (/ offset limit))) (dim ", more")))
                 ((> offset 0) (concat (dim "  page ") (format "%d" (1+ (/ offset limit))) (dim ", the last"))))
           (and order (concat (dim "  by ")
                              (propertize (format "%s %s" (car order) (if (cdr order) "↓" "↑"))
                                          'face '+my/database-results-marked)))
           (and (plist-get spec :where)
                (concat (dim "  where ")
                        (propertize (truncate-string-to-width (plist-get spec :where) 30 nil nil "…") 'face 'warning)))
           ;; Its connection is in its name (orders · dev).
           (dim (format "  %d ms" (round (* 1000 (plist-get result :seconds))))))))))))

(defun +my/database--thousands (n)
  "N with its thousands separated: 48,210."
  (let ((text (number-to-string n)))
    (while (string-match "\\([0-9]\\)\\([0-9]\\{3\\}\\)\\(\\'\\|,\\)" text)
      (setq text (replace-match "\\1,\\2\\3" t nil text)))
    text))

;; ====== ITS COMMANDS ======

(defun +my/database-table--check ()
  "A user error outside a table's grid."
  (unless (derived-mode-p '+my/database-table-mode)
    (user-error "Not a table's rows (the explorer opens one: SPC o Q)")))

(defun +my/database-table-reload (&rest _)
  "g r: the page read again."
  (interactive)
  (+my/database-table--check)
  (+my/database-table--run))

(defun +my/database-table-next-page ()
  "]: the next page."
  (interactive)
  (+my/database-table--check)
  (if (not (plist-get +my/database-table--spec :more))
      (message "The last page")
    (setq +my/database-table--spec
          (plist-put +my/database-table--spec :offset
                     (+ (plist-get +my/database-table--spec :offset) (plist-get +my/database-table--spec :limit))))
    (+my/database-table--run)))

(defun +my/database-table-previous-page ()
  "[: the previous page."
  (interactive)
  (+my/database-table--check)
  (let ((offset (plist-get +my/database-table--spec :offset)))
    (if (zerop offset)
        (message "The first page")
      (setq +my/database-table--spec
            (plist-put +my/database-table--spec :offset
                       (max 0 (- offset (plist-get +my/database-table--spec :limit)))))
      (+my/database-table--run))))

(defun +my/database-table-sort ()
  "S: sorted by the column at point, on the server; again the other way,
a third time as it was. Back to the first page."
  (interactive)
  (+my/database-table--check)
  (let* ((column (or (get-text-property (point) 'tabulated-list-column-name)
                     (user-error "No column here")))
         (order (plist-get +my/database-table--spec :order))
         (next (cond ((not (equal (car order) column)) (cons column nil))
                     ((not (cdr order)) (cons column t))
                     (t nil))))
    (setq +my/database-table--spec
          (plist-put (plist-put +my/database-table--spec :order next) :offset 0))
    (+my/database-table--run)))

(defun +my/database-table-filter (where)
  "/: only the rows WHERE says (a condition, typed; empty: all). Back to the
first page."
  (interactive (progn (+my/database-table--check)
                      (list (read-string "Where (empty: all rows): " (plist-get +my/database-table--spec :where)))))
  (+my/database-table--check)
  (setq +my/database-table--spec
        (plist-put (plist-put +my/database-table--spec :where (+my/database--table-where where)) :offset 0))
  (+my/database-table--run))

(defun +my/database-table-limit (limit)
  "The rows a page shows: LIMIT (asked for). Back to the first page."
  (interactive (progn (+my/database-table--check)
                      (list (read-number "Rows a page: " (plist-get +my/database-table--spec :limit)))))
  (+my/database-table--check)
  (unless (and (natnump limit) (> limit 0))
    (user-error "A page has 1 row or more"))
  (setq +my/database-table--spec
        (plist-put (plist-put +my/database-table--spec :limit limit) :offset 0))
  (+my/database-table--run))

(defun +my/database-table-clear-filter ()
  "All the rows again: the WHERE dropped. Back to the first page."
  (interactive)
  (+my/database-table-filter ""))

(defun +my/database-table-edit ()
  "e: the page's SELECT in a .sql buffer of its own, on its connection, to
change and run there (C-c C-c)."
  (interactive)
  (+my/database-table--check)
  (let* ((spec +my/database-table--spec)
         (connection (plist-get spec :connection))
         (root default-directory)
         (buffer (generate-new-buffer (format "SELECT %s · %s" (plist-get spec :table) (plist-get connection :name)))))
    (with-current-buffer buffer
      (setq default-directory root)
      (sql-mode)
      ;; A tab kept as SPC b N's new buffer is (config/editor/tabs.el).
      (setq-local +my/tabs--new-buffer t)
      (insert (+my/database-table-statement spec) "\n")
      (goto-char (point-min))
      (+my/database-use connection))
    (switch-to-buffer buffer)))

(defun +my/database-table-no-pins ()
  "Pins are a .sql file's results'."
  (interactive)
  (user-error "A table's pages aren't pinned: e puts its SELECT in a .sql buffer, whose results are"))

(defun +my/database-open-table (connection)
  "A table of CONNECTION's (asked for among the project's), picked by name
among its tables and views (read first, Emacs not waiting), its rows in a
grid of its own (see TABLES in config/database.el)."
  (interactive (list (+my/database-read-connection "Table of: ")))
  (message "Reading %s's tables…" (plist-get connection :name))
  (+my/database-catalog-schemas
   connection
   (lambda (schemas)
     (+my/database-catalog-tables
      connection nil
      (lambda (tables)
        (run-at-time
         0 nil
         (lambda ()
           (cond
            ((plist-get schemas :error) (message "%s: %s" (plist-get connection :name) (plist-get schemas :error)))
            ((plist-get tables :error) (message "%s: %s" (plist-get connection :name) (plist-get tables :error)))
            ((null tables) (message "%s has no tables" (plist-get connection :name)))
            (t
             (let* ((current (plist-get schemas :current))
                    ;; The current schema's by name, another's schema.name.
                    (names (mapcar (lambda (table)
                                     (cons (if (or (equal (plist-get table :schema) current)
                                                   (eq (plist-get connection :backend) 'sqlite))
                                               (plist-get table :name)
                                             (concat (plist-get table :schema) "." (plist-get table :name)))
                                           table))
                                   tables))
                    (picked (cdr (assoc (completing-read (format "Table of %s: " (plist-get connection :name))
                                                         (mapcar #'car names) nil t)
                                        names))))
               (+my/database-open-table-view connection (plist-get picked :schema) (plist-get picked :name)
                                             :estimate (plist-get picked :estimate) :current current)))))))))))
