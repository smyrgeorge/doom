;;; $DOOMDIR/examples/database-explorer.el -*- lexical-binding: t; -*-
;; Example: the database explorer (config/database.el, THE EXPLORER; docs/
;; database.md). M-x +my/example-database-explorer makes a shop's SQLite
;; database in the temp folder (customers, products, orders and their items,
;; a view), its .databases.eld, and opens the explorer on it (SPC o Q): its
;; tables, orders opened to its columns; then orders' rows (RET on it), the
;; paid ones the latest first, a page at a time. Try ] and [ for the pages,
;; S on a column, / for another condition, e for its SELECT, TAB on a table
;; in the explorer. Needs usql (scripts/tools.sh). Deleted once its buffers
;; are closed.

;; ====== VARIABLES ======

(defconst +my/example-database-explorer--schema "create table customers (
  id integer primary key,
  name text not null,
  email text unique,
  city text
);
create table products (
  id integer primary key,
  name text not null,
  price numeric(10,2) not null
);
create table orders (
  id integer primary key,
  customer_id integer not null references customers (id),
  status text not null default 'new',
  total numeric(10,2) not null,
  created_at text not null,
  note text
);
create table order_items (
  order_id integer not null references orders (id),
  product_id integer not null references products (id),
  quantity integer not null,
  primary key (order_id, product_id)
);
create index orders_customer on orders (customer_id);
create index orders_created on orders (created_at);
create view paid_orders as select * from orders where status = 'paid';
insert into customers values
  (1, 'Ada', 'ada@example.com', 'London'), (2, 'Grace', 'grace@example.com', 'New York'),
  (3, 'Linus', 'linus@example.com', 'Helsinki'), (4, 'Margaret', 'margaret@example.com', 'Boston'),
  (5, 'Barbara', 'barbara@example.com', null), (6, 'Alan', 'alan@example.com', 'Manchester');
insert into products values
  (1, 'Apples', 2.40), (2, 'Pears', 3.10), (3, 'Plums', 4.50), (4, 'Oranges', 2.90), (5, 'Cherries', 7.80);
with recursive n(i) as (select 1 union all select i + 1 from n where i < 240)
insert into orders
select i, 1 + (i * 7) % 6,
       case when i % 5 = 0 then 'new' when i % 7 = 0 then 'refunded' else 'paid' end,
       round(12 + (i * 37) % 290 + (i % 9) * 0.45, 2),
       datetime('2026-12-05 10:45:00', '-' || (i * 23) || ' minutes'),
       case i % 11 when 0 then 'gift wrap' when 3 then 'deliver after 18:00, call first' when 6 then 'invoice to company' end
from n;
insert into order_items select id, 1 + id % 5, 1 + id % 4 from orders;
"
  "The shop's database: its tables, a view and their rows.")

;; ====== CODE ======

(defun +my/example-database-explorer ()
  "Example: the database explorer on a shop's SQLite database, a table's
rows a page at a time (deleted once closed). See
examples/database-explorer.el."
  (interactive)
  (unless (executable-find +my/database-usql)
    (user-error "This example needs usql: scripts/tools.sh installs it"))
  (let* ((dir (+my/example-folder "database-explorer"))
         (schema (+my/example-write dir "schema.sql" +my/example-database-explorer--schema)))
    (+my/example-write dir ".databases.eld" "((:name \"shop\" :backend sqlite :file \"shop.db\" :browse-limit 100))\n")
    (unless (eql 0 (let ((default-directory dir))
                     (call-process +my/database-usql nil nil nil
                                   "-f" schema (concat "sqlite:" (expand-file-name "shop.db" dir)))))
      (user-error "usql couldn't make the example's database"))
    (+my/example-alone)
    (find-file (+my/example-write dir "README.md" "# The shop\n\nIts database: `shop.db` (SQLite), in `.databases.eld`.\n"))
    (let* ((readme (current-buffer))
           (explorer (+my/database-explorer-buffer dir)))
      (with-current-buffer explorer
        ;; Orders opened to its columns, as you would with TAB.
        (push '("shop" "main" "orders") +my/database-explorer--open))
      (+my/database-explorer-show)
      ;; Orders' rows: the paid ones, the latest first.
      (let ((grid (+my/database-open-table-view (car (+my/database-list dir)) "main" "orders" :current "main")))
        (with-current-buffer grid
          (setq +my/database-table--spec
                (plist-put (plist-put +my/database-table--spec :where "status = 'paid'")
                           :order '("created_at" . t)))
          (+my/database-table-reload))
        (+my/example-delete-when-closed dir (list readme explorer grid))
        (message "Explorer example: ] and [ the pages, S sorts, / filters, e its SELECT")
        grid))))

(defun +my/example-database-explorer-ready ()
  "Non-nil once the example's explorer shows orders' columns and its rows
are in their grid."
  (and (seq-some (lambda (buffer)
                   (and (eq (buffer-local-value 'major-mode buffer) '+my/database-explorer-mode)
                        (buffer-local-value '+my/example--closing buffer)
                        (with-current-buffer buffer (string-search "Foreign keys" (buffer-string)))))
                 (buffer-list))
       (seq-some (lambda (buffer)
                   (and (eq (buffer-local-value 'major-mode buffer) '+my/database-table-mode)
                        (buffer-local-value '+my/example--closing buffer)
                        (with-current-buffer buffer
                          (and (null +my/database--run) +my/database-results--history))))
                 (buffer-list))))
