;;; tests/e2e/test-database-explorer.el -*- lexical-binding: t; -*-
;; The database explorer in a GUI Emacs, with the real usql on a SQLite
;; file: SPC o Q's side window on the right, its tree read and drawn (the
;; counts at its right edge), RET on a table its rows in the window of
;; your work, a page at a time (] and [), the explorer still beside it;
;; SPC o Q again, closed.

(+test-load "config/emacs" "config/banner" "config/lsp/sql" "config/agent-shell" "config/database"
            "config/notify")

(defun +test-e2e-explorer--project ()
  "A project with one SQLite connection (pages of 3 rows), its file
holding orders (7 rows) and customers; its root."
  (let ((root (file-name-as-directory (make-temp-file (+test-tmp-file "explorer-e2e-") t))))
    (with-temp-file (expand-file-name ".databases.eld" root)
      (insert "((:name \"local\" :backend sqlite :file \"app.db\" :browse-limit 3))"))
    (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root)
                  (concat "create table customers (id integer primary key, name text);"
                          "create table orders (id integer primary key, customer_id integer references customers(id), total real);"
                          "insert into customers values (1, 'ada');"
                          "insert into orders values (1,1,10),(2,1,20),(3,1,30),(4,1,40),(5,1,50),(6,1,60),(7,1,70);"))
    root))

(defun +test-e2e-explorer--wait (predicate &optional seconds)
  "Wait up to SECONDS (15) for PREDICATE, redisplaying meanwhile."
  (let ((end (+ (float-time) (or seconds 15))))
    (while (and (not (funcall predicate)) (< (float-time) end))
      (accept-process-output nil 0.05)
      (redisplay t))
    (funcall predicate)))

(defun +test-e2e-explorer--first-ids ()
  "The ids of the selected table grid's rows."
  (mapcar (lambda (entry) (aref (cadr entry) 0)) tabulated-list-entries))

(ert-deftest e2e-database-explorer/the-tree-and-a-table-s-pages ()
  "SPC o Q: the explorer on the right, as wide as set, its tree read; RET
on orders: its first 3 rows in the window of your work (left), ] the next
3, [ back; the explorer still shown; SPC o Q, closed."
  (skip-unless (and (executable-find "usql") (executable-find "sqlite3")))
  (let* ((root (+test-e2e-explorer--project))
         (file (expand-file-name "notes.txt" root)))
    (write-region "notes\n" nil file)
    (delete-other-windows)
    (find-file file)
    (let ((work (selected-window)))
      (+my/database-explorer)
      (let* ((explorer-window (selected-window))
             (explorer (window-buffer explorer-window)))
        (should (eq (window-parameter explorer-window 'window-side) 'right))
        (should (<= (abs (- (window-total-width explorer-window) +my/database-explorer-width)) 2))
        (should (+test-e2e-explorer--wait
                 (lambda () (string-search "Tables 2" (with-current-buffer explorer (buffer-string))))))
        ;; Drawn: its header line, a table's line.
        (redisplay t)
        (should (string-search "DATABASES" (format-mode-line header-line-format nil explorer-window)))
        (with-current-buffer explorer
          (goto-char (point-min))
          (search-forward "▸ orders")
          (set-window-point explorer-window (point)))
        (+my/database-explorer-open)
        ;; Its rows in the window of your work, selected.
        (should (eq (selected-window) work))
        (should (derived-mode-p '+my/database-table-mode))
        (should (+test-e2e-explorer--wait (lambda () (null +my/database--run))))
        (should (equal (+test-e2e-explorer--first-ids) '("1" "2" "3")))
        (should (window-live-p explorer-window))
        (redisplay t)
        (should (string-match-p "rows 1–3 · page 1, more" (format-mode-line mode-line-process)))
        (+my/database-table-next-page)
        (should (+test-e2e-explorer--wait (lambda () (null +my/database--run))))
        (should (equal (+test-e2e-explorer--first-ids) '("4" "5" "6")))
        (+my/database-table-previous-page)
        (should (+test-e2e-explorer--wait (lambda () (null +my/database--run))))
        (should (equal (+test-e2e-explorer--first-ids) '("1" "2" "3")))
        ;; SPC o Q again: closed.
        (+my/database-explorer)
        (should-not (window-live-p explorer-window))))))
