;;; $DOOMDIR/config/database.el -*- lexical-binding: t; -*-
;; Databases: PostgreSQL, MySQL and SQLite through usql, in Emacs: a session
;; per connection, statements sent from .sql files. Loaded from config.el;
;; its code is in config/database/. The SQL language server (sqls, for .sql
;; files) is config/lsp/sql.el's.

;; ====== VARIABLES ======

;; USQL
;; usql (github.com/xo/usql) is one command-line client for the three
;; databases: psql's \ commands on every one of them (\dt, \d TABLE, \l...),
;; transactions, history. scripts/tools.sh installs it: Homebrew's on macOS,
;; its release's binary on Linux; v0.22.1 or later, the first release with
;; password_command (PASSWORDS below). No psql or mysql client needed.
(defvar +my/database-usql "usql"
  "usql's command.")

;; CONNECTIONS
;; A project's, in .databases.eld at its root, safe to commit: a list of
;; plists, one per connection, read never evaluated (read again once the
;; file changes):
;;   ((:name "dev" :backend postgres :host "localhost" :port 5432
;;     :database "app" :user "app" :params (:sslmode "disable"))
;;    (:name "shop" :backend mysql :host "db" :port 3306 :database "shop"
;;     :user "me" :params (:tls "true"))
;;    (:name "local" :backend sqlite :file "db/app.sqlite"))
;; :backend postgres, mysql or sqlite; :params the driver's own settings
;; (TLS: PostgreSQL's sslmode, MySQL's tls); a SQLite :file relative to the
;; root. Then the global ones (`+my/database-connections', set in config.el;
;; a SQLite :file there relative to ~), but one with a name of the
;; project's. The project's buffers (its sessions, its .sql files), sqls
;; (config/lsp/sql.el) and the agent get them. What can't be used is left
;; out, said: a connection without a :name, another :backend, a SQLite one
;; without its :file, a name twice. A :password is left out, said:
;; passwords go in the keyring. Each is given to usql as a URL
;; (postgres://app@localhost:5432/app?sslmode=disable, sqlite:/abs/db/
;; app.sqlite), never with a password.
;; For the agent: :agent nil keeps a connection from it (production);
;; :agent-write t lets it change data, each change after you confirm it
;; (default: read only).
;; M-x +my/database-new-connection adds one to the project's file (made if
;; there's none), asking for its name, database, host, port, database name
;; and user (a SQLite file); its password, asked unseen, goes in the
;; keyring (config/emacs/keyring.el) by its host, user and port.
(defvar +my/database-connections nil
  "The global database connections, every project's after its own (see
CONNECTIONS in config/database.el): plists as .databases.eld's. Set in
config.el.")

;; PASSWORDS
;; Never in a file (.databases.eld, config.el), a URL, an argument or the
;; environment: in the system's keyring (config/emacs/keyring.el: macOS's
;; Keychain, Linux's Secret Service), by the connection's host, user and
;; port. usql gets each from its password command
;; (config/database/password-command, given with -U password_command=): it
;; reads the connection's parts on its stdin and prints the keyring's
;; password, read with the system's own tool (security, secret-tool): no
;; Emacs needed, the agent's queries use it too. None there: usql connects
;; without one. sqls (config/lsp/sql.el) gets its with `+my/keyring-get'.
;; M-x +my/database-set-password saves a connection's (asked twice, unseen;
;; pasted, it leaves no copy), M-x +my/database-forget-password deletes it;
;; M-x +my/database-new-connection asks for it too.
(defvar +my/database-password-command
  (expand-file-name "config/database/password-command" doom-user-dir)
  "usql's password command (see PASSWORDS above).")

;; SESSIONS
;; A usql session per connection, in a buffer of its own (*usql: NAME
;; (PROJECT)*): sql.el's interactive mode (a comint, usql added to its
;; products). SPC o q opens one, asking which connection (the project's;
;; its only one: that), in a new pane (config/tiling.el); its pane if it's
;; shown. In it: RET sends what's typed (a statement runs once it ends
;; with ;), psql's \ commands work, M-p / M-n go through its history (kept
;; per connection, in Doom's cache), C-c C-c cancels the query running:
;; on the server, by the session's connection's name there (PostgreSQL's
;; application_name, MySQL's program_name: config/database/sessions.el,
;; CANCELLING), the session going on; else usql interrupted (it stays).
;; A transaction (BEGIN... COMMIT) is the session's: it goes on over what's
;; sent from .sql files too.
;; usql runs over a pipe: a terminal's line holds 1024 bytes at most
;; (macOS), and usql in Emacs (TERM=dumb, or a pipe) reads plain lines
;; anyway, printing no prompt: each statement's result after it.

;; .SQL FILES
;; Each .sql buffer has a connection: the project's only one, else asked
;; for the first time it's needed; SPC m c changes it. It's on the mode
;; line after the mode's name, its SQL coloured as its backend's, and sqls
;; (config/lsp/sql.el) uses it too.
;;   SPC m r, C-c C-c            run the statement at point (the region, if
;;                               any): its rows in the results grid (below)
;;   C-c C-k                     cancel that run
;;   SPC m s, C-c C-s            send it to the connection's session instead
;;                               (started if it doesn't run, shown)
;;   SPC m b, C-c C-b            send the whole buffer to the session
;;   C-c C-r                     send the region to the session
;;   SPC m o, C-c C-z            the session, shown
;; The statement at point: from its first word to its ; (a ; in a string, a
;; comment or a $$ body doesn't count), a line starting with \ one of its
;; own (config/database/statement.el). One without a ; gets one.

;; WHILE IT RUNS
;; A slow query is seen running (config/database/running.el):
;; - its statement in the .sql file highlighted (a soft background) until
;;   its rows come;
;; - the file's notice: "Running on NAME: 12 s", counting, with Cancel
;;   (C-c C-k);
;; - the grid's mode line: a spinner and the seconds ("⠹ running 12 s ·
;;   sample"), the previous rows dimmed until the new ones replace
;;   them;
;; - the file's mode line: a spinner after its connection's name, seen with
;;   the grid hidden too;
;; - done after a while, Emacs not in front: a desktop notification
;;   (config/notify/database.el);
;; - a session: "waiting 12 s" on its mode line from a statement sent (its
;;   ; typed) until its output comes (usql prints a result once it's done).
;; One timer for all of them, ticking while something runs.

;; NOTICES
;; A .sql file shows one notice at its top (config/banner.el), replaced as
;; things change (config/database/notices.el):
;; - its connection: its name, database and where it is; its session
;;   running or not ("Open session" / "Show session"); "Choose another" when
;;   the project has several;
;; - several connections, none chosen for it yet: "Choose connection";
;; - no .databases.eld (and no global connections): "Create .databases.eld"
;;   makes it at the repository's root (the file's folder outside one),
;;   samples and how to set a password in its comments, no connection yet,
;;   and opens it;
;; - a .databases.eld with no connection yet: "New connection…", "Open
;;   .databases.eld";
;; - no usql: nothing here reaches a database (scripts/tools.sh installs it).
;; Updated as a connection is chosen or added, a session starts or ends, a
;; .databases.eld is saved. Its ✕ closes it for good in that buffer.
(defvar +my/database-notices t
  "Show a .sql file's notice (see NOTICES above); nil: none.")

;; RESULTS
;; A run is usql's of its own (-J: JSON), the statement given on its
;; stdin, its connection's own: no state between runs (a transaction across
;; statements is a session's). Emacs doesn't wait. Its rows go in a table
;; of our own (config/database/results.el), at the bottom of the .sql
;; buffer's pane, as Agent UI is of its session's (config/emacs/attached.el,
;; always below): as tall as its rows, half the pane at most
;; (`+my/database-results-min-lines' at least); hidden with its tab, back
;; with it; closed with its window. The cursor stays in the .sql buffer.
;; In the table: columns as wide as their widest cell (at most
;; `+my/database-results-cell-width', a longer value cut: RET shows it
;; whole, JSON indented, q kills it), two spaces apart, their names bold,
;; numbers on the right, NULL dimmed, the cell at point highlighted; S sorts by
;; the column at point (numbers as numbers), again the other way; M-p /
;; M-n the previous / next results (`+my/database-results-history' kept);
;; g r runs it again; SPC m c / SPC m m copy its rows as CSV / a Markdown
;; table; q closes it. Its mode line: the row count, the time it took, the
;; connection. Rows past `+my/database-results-max-rows' are left out
;; (said); output past `+my/database-results-max-bytes' stops the run
;; (said: add a LIMIT). Several statements run (a region): the last rows
;; shown; none (an UPDATE): what the database said (UPDATE 2). No row
;; editing.
;; An error shows in the table, its line in the .sql buffer underlined
;; (the error on hover) and marked on the error stripe, until the next run
;; or an edit there: MySQL's "at line N", else the line of the word it
;; quotes (near "x"), else the statement's first.
;; C-c C-k cancels a run: the database cancels its query (PostgreSQL's
;; pg_cancel_backend, MySQL's KILL QUERY, by the run's connection id, read
;; first), then usql is interrupted. Interrupting usql alone only stops it
;; waiting: PostgreSQL's query ran on.
(defvar +my/database-results-max-rows 1000
  "The most rows the results grid shows of a run's.")

(defvar +my/database-results-max-bytes (* 50 1024 1024)
  "A run producing more output than this is stopped (see RESULTS above).")

(defvar +my/database-results-cell-width 40
  "The widest a results grid's column is; a longer value is cut (RET
shows it whole).")

(defvar +my/database-results-min-lines 6
  "The fewest lines the results grid takes at the bottom of its .sql
buffer's pane (as tall as its rows, half the pane at most).")

;; PINS
;; A result pinned stays when the next run replaces the grid's rows
;; (config/database/pins.el). The grid then has tabs (its tab line, kept in
;; its attached pane): Latest, what a run replaces (its history M-p / M-n),
;; then a tab per pin (󰐃 NAME ✕), named by the comment above its
;; statement (else its first words). In the grid:
;;   p        pin Latest's result
;;   gt / gT  the next / previous tab (a click on one too)
;;   x        unpin the pin shown (its ✕ too)
;;   g r      a pin's statement run again, its result replacing the pin's
;;   D        the pin in a pane of its own (a tiled pane, a frozen grid, its
;;            mode line saying when it ran), to see it beside another; q
;;            there puts it back as a tab, closing it (SPC b k) unpins it
;; With pins, the grid is as tall as its tallest tab (half the pane at
;; most): a tab shown doesn't move it up or down.
;; A new run shows Latest. Pins live with their .sql file (killed with it),
;; not across restarts.

;; INTO THE AGENT'S PROMPT
;; C-c C-a / SPC m a in a .sql buffer or the results grid (as an issue goes
;; to the agent: config/agent-shell/beads.el): the statement, its
;; connection's name and its result (the rows a Markdown table, at most
;; `+my/database-prompt-max-rows', said when cut; else what the database
;; said, or its error) put into the prompt of the project's agent session,
;; not sent. From a .sql buffer, the statement at point (the region): its
;; result too when the grid's latest is that statement's on that
;; connection; else the statement and its connection alone.
(defvar +my/database-prompt-max-rows 50
  "The most rows of a result put into the agent's prompt.")

(defvar +my/database-results-history 20
  "How many results a grid keeps (M-p / M-n).")

;; THE AGENT
;; Your agent reaches the project's databases with cmd/database (docs/
;; cmd.md): connections, tables, describe TABLE, query SQL. cmd/database
;; asks Emacs (emacsclient: request and reply files, nothing quoted into
;; Lisp but their folder), which starts a usql of its own and answers once
;; it's done: Emacs never waits for a query. The connections are its
;; folder's project's, less those with :agent nil; --connection NAME picks
;; one, the only one needs none.
;; Read only, by the database, on a connection of its own (never a
;; session's): PostgreSQL default_transaction_read_only and a
;; statement_timeout, MySQL transaction_read_only and max_execution_time
;; (`+my/database-agent-statement-seconds'), SQLite's file opened read only
;; (a file: URI: a plain path's mode=ro is ignored) and query_only. And one
;; statement a run, however it's quoted: a ; only at its end, no \ at all.
;; Two statements could turn the read only default off and write after it;
;; a \ is usql's commands (\! runs a shell command). A user that can only
;; read is safer still: docs/database.md says how to make one.
;; Its output: CSV with a header, a block per result, rows capped
;; (`+my/database-agent-max-rows', --max N), said on stderr; an error on
;; stderr, exit status 1, passwords scrubbed from it (a driver's error can
;; quote a connection string). --show puts the rows on the session's Agent
;; UI canvas too, as a table. Stopped after `+my/database-agent-timeout'
;; seconds.
;; A session in a project with connections for it is told their names and
;; the command (config/agent-shell/context.el's context functions), never a
;; credential.
;; THE AGENT'S CHANGES
;; cmd/database exec SQL: only on a connection with :agent-write t
;; (elsewhere refused, said), one statement as query's. Emacs asks you, not
;; the agent: a confirm on the agent's session's canvas "database" (its own:
;; its buttons answer here, never into the agent's prompt), the statement
;; in it; for an UPDATE or DELETE, the rows it would change (counted first,
;; read only, when it's simply written); in red for DDL (CREATE, ALTER,
;; DROP, TRUNCATE...) or an UPDATE / DELETE without WHERE, the connection's
;; name to type before it goes. Proceed: run in a transaction of its own
;; (BEGIN, it, COMMIT in one usql stopping at an error: committed only if it
;; succeeds; MySQL commits DDL itself), what the database said (UPDATE 3)
;; back to the agent. Cancel, or no answer in
;; `+my/database-agent-confirm-timeout' seconds: nothing runs, the agent
;; told. Without Agent UI to ask you: refused.
(defvar +my/database-agent-confirm-timeout 300
  "Seconds a change waits for your answer before it's cancelled.")

(defvar +my/database-agent-max-rows 200
  "The most rows cmd/database prints of a result, unless --max says.")

(defvar +my/database-agent-statement-seconds 30
  "How long the database runs one of the agent's statements (PostgreSQL's
statement_timeout, MySQL's max_execution_time).")

(defvar +my/database-agent-timeout 60
  "Seconds an agent's run may take before it's stopped.")

;; THE AGENT'S SCHEMA
;; cmd/database schema: a connection's every table, its columns (type, PK,
;; not null, a foreign key's target) and indexes, as compact text, so the
;; agent writes SQL right the first time (config/database/schema.el). Read
;; from the catalog in one run (config/database/catalog.el, read only, Emacs
;; not waiting), then cached: in Emacs and on disk (Doom's cache folder, by
;; project and connection), across restarts. Built again when: the
;; connection changed in .databases.eld; the agent's cmd/database exec ran a
;; DDL on it; the explorer's g r on it; --refresh; it's older than
;; `+my/database-schema-max-age'. M-x +my/database-show-schema shows it as
;; the agent gets it (C-u: built again).
(defvar +my/database-schema-max-age (* 24 60 60)
  "Seconds the agent's cached schema of a connection is kept: older, it's
built again when asked for.")

;; THE EXPLORER
;; SPC o Q: the project's databases in a side window on the right, a tree
;; (config/database/explorer.el), its connections as the sessions and .sql
;; files have them (.databases.eld's, then config.el's):
;;   ▾ ● dev  postgres · localhost:5432/app
;;     ▾ public
;;       ▾ Tables 12
;;         ▾ orders                       ~48,210
;;             PK id          bigint
;;                customer_id bigint → customers.id
;;           ▸ Indexes 3
;;           ▸ Foreign keys 1
;;       ▸ Views 2
;;       ▾ Functions 1
;;           order_total(p_customer bigint) → numeric
;;       ▸ Triggers 1
;;   ▸ ● local  sqlite · db/app.sqlite
;; Each level read from the database's catalog when you open it
;; (config/database/catalog.el: a usql -J of its own, read only by the
;; database as the agent's are, Emacs not waiting), a spinner while it
;; comes; the schema a connection is in opened with it. A table's count is
;; the catalog's estimate (PostgreSQL's reltuples, MySQL's table_rows):
;; counting would read it all. Read again: g r (the node at point, what's
;; under it too). Its .databases.eld saved: the tree as the file says now.
;; None: it says so, with Create .databases.eld and New connection…; a
;; .sql file's notice has an Explore button. A schema's functions,
;; procedures, sequences and triggers are read with its tables (one query):
;; a branch each kind it has (PostgreSQL's extensions' functions left out;
;; MySQL has no sequences, SQLite only triggers). Their definitions (RET,
;; d; a view's: d) read from the database (pg_get_*def, SHOW CREATE,
;; sqlite_master.sql) into a buffer of their own: sql-mode, read only, q
;; kills it.
;;   TAB, za        expand / collapse (a table: its columns, indexes and
;;                  foreign keys); a click on its arrow (▸ ▾) too
;;   l, zo, →       expand
;;   h, zc, ←       collapse; on a line in a node (a column), up to it
;;   RET, a click   a table or view: its rows (below), it expanded too;
;;                  a function, procedure, sequence, trigger: its
;;                  definition; else expand / collapse
;;   C-u RET        a table's rows, its limit asked for once
;;   d              a view's definition (a function's... too)
;;   E              an ER diagram (below): a table and its neighbours, a
;;                  schema's tables, a connection's current schema's
;;   g r            read again
;;   q              closed, killed (SPC o Q again: hidden, kept)
;; ER DIAGRAMS
;; E in the explorer, M-x +my/database-er-diagram (a connection's current
;; schema; C-u: a table and its neighbours, asked for): an erDiagram read
;; from the catalog (`+my/database-catalog-everything', read only), in a
;; mermaid-mode buffer of its own with its preview beside it
;; (config/database/diagram.el, config/mermaid.el): a table an entity, its
;; columns' types and names, PK / FK; a foreign key a relationship, its
;; parent's side one (zero or one when its columns may be null), its
;; child's many (zero or one when they're unique). Views left out. Over
;; Mermaid's 50000 characters: only the keys' columns
;; (`+my/database-er-max-size'); still over, a table's neighbours it is.
;; TABLES
;; A table or view opened: its rows in a buffer of its own (in the window
;; of your work), a results grid as a .sql file's (config/database/
;; table.el): RET a value, copied as CSV / Markdown, C-c C-a into the
;; agent's prompt. Its SELECT * has a LIMIT, sent to the server (not rows
;; cut after reading them all): `+my/database-browse-limit', a connection's
;; :browse-limit in .databases.eld, C-u RET's. Read only, as the tree.
;;   ] / [   the next / previous page (OFFSET)
;;   S       sorted by the column at point, on the server (ORDER BY): again
;;           the other way, a third time as it was
;;   /       a WHERE (one condition, typed: empty for none)
;;   e       its SELECT in a .sql buffer, to change and run there
;;   g r     read again
;; A notice at its top (config/banner.el): its table, connection and WHERE,
;; Clear filter (a WHERE), 500 rows a page (its page's size, changed), Edit as
;; SQL. Its header marks its sort (an arrow). Its mode line: the rows shown
;; (1–500), of about how many (the catalog's estimate, without a WHERE),
;; the page, its sort and WHERE, the time it took. It reads a row past its
;; limit: whether a next page is there. A tab of the window (config/editor/
;; tabs.el, `+my/tabs-real-modes'), kept as a file's is while others are
;; opened; q closes it, killed once no window has it as a tab.
;; Only the explorer's queries are limited: a .sql file's run as written.
(defvar +my/database-browse-limit 500
  "The rows a table opened in the explorer shows at a time (a page), unless
its connection's :browse-limit says otherwise.")

(defvar +my/database-browse-statement-seconds 30
  "How long the database runs one of the explorer's statements (its
catalog's, a table's rows): PostgreSQL's statement_timeout, MySQL's
max_execution_time.")

;; EXPORT
;; SPC m e (C-c C-e) in a results grid, a .sql file's or a table's
;; (config/database/export.el): its rows written to a file, in the project
;; (named after its table, else the one its statement reads FROM), as CSV,
;; JSON (an array of objects) or INSERT statements (its connection's
;; quoting; into its table, else one asked for). A table's grid can write
;; all its rows (its WHERE and sort, no LIMIT): usql writes the CSV or JSON
;; straight to the file, read only, Emacs not waiting, then they're counted
;; and said. INSERT statements: the rows shown only (all of them would go
;; through Emacs).
(defvar +my/database-export-statement-seconds 600
  "How long the database runs a table's export of all its rows (and its
count): PostgreSQL's statement_timeout, MySQL's max_execution_time.")

(defvar +my/database-explorer-width 50
  "The explorer's side window's width, in columns.")

;; ====== KEY BINDINGS ======

(map! :leader
      :desc "Database session" "o q" #'+my/database-console
      :desc "Database explorer" "o Q" #'+my/database-explorer)

(map! :after sql
      :map sql-interactive-mode-map
      [remap comint-interrupt-subjob] #'+my/database-session-interrupt)

(map! :after sql
      :map sql-mode-map
      [remap sql-send-paragraph]   #'+my/database-run
      [remap sql-send-region]      #'+my/database-send-region
      [remap sql-send-buffer]      #'+my/database-send-buffer
      [remap sql-show-sqli-buffer] #'+my/database-session-show
      "C-c C-s"                    #'+my/database-send-statement
      "C-c C-k"                    #'+my/database-cancel
      "C-c C-a"                    #'+my/database-to-agent
      :localleader
      :desc "Into the agent's prompt" "a" #'+my/database-to-agent
      :desc "Connection…"          "c" #'+my/database-choose-connection
      :desc "Run (results)"        "r" #'+my/database-run
      :desc "Send the statement"   "s" #'+my/database-send-statement
      :desc "Send the buffer"      "b" #'+my/database-send-buffer
      :desc "Session"              "o" #'+my/database-session-show)

;; The results grid's (config/database/results.el defines its mode).
(defvar +my/database-results-mode-map (make-sparse-keymap)
  "Keys of a results grid (see RESULTS above).")

(map! :map +my/database-results-mode-map
      "RET"     #'+my/database-results-value
      "M-p"     #'+my/database-results-previous
      "M-n"     #'+my/database-results-next
      "C-c C-k" #'+my/database-cancel
      "C-c C-a" #'+my/database-to-agent
      "C-c C-e" #'+my/database-results-export
      :n "RET"  #'+my/database-results-value
      :n "M-p"  #'+my/database-results-previous
      :n "M-n"  #'+my/database-results-next
      :n "S"    #'tabulated-list-sort
      :n "gr"   #'+my/database-results-rerun
      :n "q"    #'+my/database-results-quit
      :n "p"    #'+my/database-pin
      :n "x"    #'+my/database-unpin
      :n "gt"   #'+my/database-results-next-tab
      :n "gT"   #'+my/database-results-previous-tab
      :n "D"    #'+my/database-pin-detach
      :localleader
      :desc "Into the agent's prompt" "a" #'+my/database-to-agent
      :desc "Copy as CSV"          "c" #'+my/database-results-copy-csv
      :desc "Copy as Markdown"     "m" #'+my/database-results-copy-markdown
      :desc "Export to a file…"    "e" #'+my/database-results-export
      :desc "Run again"            "r" #'+my/database-results-rerun)

;; A pin in a pane of its own: q puts it back as a tab.
(defvar +my/database-pin-mode-map (make-sparse-keymap)
  "Keys of a pin in a pane of its own (see PINS above).")

(map! :map +my/database-pin-mode-map
      "q"    #'+my/database-pin-attach
      :n "q" #'+my/database-pin-attach)

;; The explorer's (config/database/explorer.el).
(defvar +my/database-explorer-mode-map (make-sparse-keymap)
  "Keys of the explorer (see THE EXPLORER above).")

(map! :map +my/database-explorer-mode-map
      "RET"       #'+my/database-explorer-open
      "TAB"       #'+my/database-explorer-toggle
      [tab]       #'+my/database-explorer-toggle
      [mouse-1]   #'+my/database-explorer-click
      "q"         #'+my/database-explorer-quit
      :n "RET"    #'+my/database-explorer-open
      :n "TAB"    #'+my/database-explorer-toggle
      :n [tab]    #'+my/database-explorer-toggle
      :n "l"      #'+my/database-explorer-expand
      :n "h"      #'+my/database-explorer-collapse
      :n [right]  #'+my/database-explorer-expand
      :n [left]   #'+my/database-explorer-collapse
      :n "za"     #'+my/database-explorer-toggle
      :n "zo"     #'+my/database-explorer-expand
      :n "zc"     #'+my/database-explorer-collapse
      :n "gr"     #'+my/database-explorer-reload
      :n "d"      #'+my/database-explorer-definition
      :n "E"      #'+my/database-explorer-er-diagram
      :n "q"      #'+my/database-explorer-quit)

;; A table's rows (config/database/table.el): a results grid's keys, and
;; its pages'.
(defvar +my/database-table-mode-map (make-sparse-keymap)
  "Keys of a table's rows (see TABLES above).")

(map! :map +my/database-table-mode-map
      :n "]"    #'+my/database-table-next-page
      :n "["    #'+my/database-table-previous-page
      :n "S"    #'+my/database-table-sort
      :n "/"    #'+my/database-table-filter
      :n "e"    #'+my/database-table-edit
      :n "gr"   #'+my/database-table-reload
      ;; A tab of the window of your work (config/editor/tabs.el): killed
      ;; once no window has it as a tab.
      :n "q"    #'quit-window
      :n "p"    #'+my/database-table-no-pins
      :n "x"    #'+my/database-table-no-pins
      :n "gt"   #'+my/database-table-no-pins
      :n "gT"   #'+my/database-table-no-pins
      :n "D"    #'+my/database-table-no-pins
      :localleader
      :desc "Run again"            "r" #'+my/database-table-reload)

(after! evil
  (evil-set-initial-state '+my/database-results-mode 'normal)
  (evil-set-initial-state '+my/database-pin-mode 'normal)
  (evil-set-initial-state '+my/database-explorer-mode 'normal)
  (evil-set-initial-state '+my/database-table-mode 'normal))

;; ====== CODE ======

;; In config/database/, in this order: each part can use what the ones
;; before it define.
(load! "database/statement")
(load! "database/connections")
(load! "database/passwords")
(load! "database/sessions")
(load! "database/running")
(load! "database/notices")
(load! "database/results")
(load! "database/pins")
(load! "database/agent")
(load! "database/exec")
(load! "database/catalog")
(load! "database/explorer")
(load! "database/table")
(load! "database/schema")
(load! "database/export")
(load! "database/diagram")
(when +my/neomacs-p
  (load! "database/neomacs"))
