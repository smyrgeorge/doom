;;; $DOOMDIR/examples/database.el -*- lexical-binding: t; -*-
;; Example: a database (config/database.el, docs/database.md). M-x
;; +my/example-database makes a small shop's SQLite database in the temp
;; folder (customers, products, orders), its .databases.eld and a .sql file
;; of queries, and opens them: the queries' file, a usql session on the
;; database in a pane beside it (SPC o q), the first query run (C-c C-c) and
;; its rows in the results grid below it. Try C-c C-c on the other queries,
;; S on a column of the grid to sort it, RET on a value, M-p / M-n the
;; previous results, SPC m s to send a statement to the session, SPC m a to
;; put one and its rows into your agent's prompt. Needs usql
;; (scripts/tools.sh). Deleted once its buffers are closed.

;; ====== VARIABLES ======

(defconst +my/example-database--schema "create table customers (
  id integer primary key,
  name text not null,
  city text
);
create table products (
  id integer primary key,
  name text not null,
  price real not null
);
create table orders (
  id integer primary key,
  customer_id integer references customers (id),
  product_id integer references products (id),
  quantity integer not null,
  ordered_on text not null
);
insert into customers values
  (1, 'Ada', 'London'), (2, 'Grace', 'New York'), (3, 'Linus', 'Helsinki'),
  (4, 'Margaret', 'Boston'), (5, 'Barbara', null);
insert into products values
  (1, 'Apples', 2.40), (2, 'Pears', 3.10), (3, 'Plums', 4.50),
  (4, 'Oranges', 2.90), (5, 'Cherries', 7.80);
insert into orders values
  (1, 1, 1, 3, '2026-11-02'), (2, 1, 5, 1, '2026-11-09'), (3, 2, 2, 4, '2026-11-03'),
  (4, 2, 3, 2, '2026-11-17'), (5, 2, 5, 2, '2026-11-24'), (6, 3, 4, 6, '2026-11-11'),
  (7, 4, 1, 1, '2026-11-20'), (8, 4, 2, 2, '2026-11-21'), (9, 1, 3, 1, '2026-11-28');
"
  "The shop's database: its tables and rows.")

(defconst +my/example-database--queries "-- A small shop's database (SQLite: .databases.eld names it).
-- C-c C-c runs the statement at point: its rows in the grid below.
-- SPC m s sends it to the session on the right instead.

-- What each customer spent, the most first
select c.name, c.city, count(o.id) as orders,
       round(sum(o.quantity * p.price), 2) as spent
from customers c
left join orders o on o.customer_id = c.id
left join products p on p.id = o.product_id
group by c.id
order by spent desc;

-- The products, the dearest first
select name, price from products order by price desc;

-- November's orders, day by day
select ordered_on, count(*) as orders, sum(quantity) as pieces
from orders
group by ordered_on
order by ordered_on;

-- A mistake: its line marked, the error in the grid
select name from customer;
"
  "The queries' file.")

;; ====== CODE ======

(defun +my/example-database ()
  "Example: a SQLite database, its queries, a session and the results grid
\(deleted once closed). See examples/database.el."
  (interactive)
  (unless (executable-find +my/database-usql)
    (user-error "This example needs usql: scripts/tools.sh installs it"))
  (let* ((dir (+my/example-folder "database"))
         (schema (+my/example-write dir "schema.sql" +my/example-database--schema)))
    (+my/example-write dir ".databases.eld" "((:name \"shop\" :backend sqlite :file \"shop.db\"))\n")
    (unless (eql 0 (let ((default-directory dir))
                     (call-process +my/database-usql nil nil nil
                                   "-f" schema (concat "sqlite:" (expand-file-name "shop.db" dir)))))
      (user-error "usql couldn't make the example's database"))
    (+my/example-alone)
    (find-file (+my/example-write dir "queries.sql" +my/example-database--queries))
    (let ((sql (current-buffer))
          (window (selected-window)))
      ;; Its session, in a pane of its own: a statement of its own there.
      (+my/database-console)
      (let ((session (current-buffer)))
        (set-process-query-on-exit-flag (get-buffer-process session) nil)
        (+my/database-session-input session "select name, price from products where price > 3;")
        (select-window window)
        (goto-char (point-min))
        (re-search-forward "^select")
        (beginning-of-line)
        (+my/database-run)
        (+my/example-delete-when-closed dir (list sql session))
        (message "Database example: C-c C-c runs a statement, SPC m s sends it")
        sql))))

(defun +my/example-database-ready ()
  "Non-nil once the example's query has its rows in the grid and its
session has answered."
  (seq-some (lambda (buffer)
              (and (buffer-local-value '+my/example--closing buffer)
                   (with-current-buffer buffer
                     (and (derived-mode-p 'sql-mode)
                          ;; Its run over: its sentinel done, the grid filled.
                          (null +my/database--run)
                          (when-let* ((grid (+my/database-results-buffer buffer)))
                            (buffer-local-value '+my/database-results--history grid))
                          (seq-some (lambda (b) (and (string-prefix-p "*usql: shop" (buffer-name b))
                                                     (with-current-buffer b (string-search "(3 rows)" (buffer-string)))))
                                    (buffer-list))))))
            (buffer-list)))
