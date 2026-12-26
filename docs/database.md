# Databases

PostgreSQL, MySQL and SQLite in Emacs, through [usql](https://github.com/xo/usql): a session per connection,
statements sent to it from `.sql` files, and an [explorer](#explorer) of the schemas, tables, functions and triggers, which opens a
table's rows a page at a time and draws [ER diagrams](#er-diagrams). A project lists its connections in `.databases.eld`.

Try it: `M-x +my/example-database`.

![A query's rows in the results grid at the bottom of its file's pane, a usql session beside them](../examples/database.png)

usql is one command-line client for the three databases. psql's `\` commands work on each of them: `\dt`, `\d TABLE`,
`\l`. `scripts/tools.sh` installs it (v0.22.1 or later is needed). You need no psql or mysql client.

## Connections

A project's connections are in `.databases.eld` at its root. It's safe to commit: it holds no password.

```elisp
((:name "dev" :backend postgres :host "localhost" :port 5432
  :database "app" :user "app" :params (:sslmode "disable"))
 (:name "shop" :backend mysql :host "db" :port 3306 :database "shop"
  :user "me" :params (:tls "true") :agent nil)
 (:name "local" :backend sqlite :file "db/app.sqlite" :agent-write t))
```

| Key | What |
|---|---|
| `:name` | What you pick it by |
| `:backend` | `postgres`, `mysql` or `sqlite` |
| `:host`, `:port`, `:database`, `:user` | Where it is and who you are |
| `:file` | A SQLite file, relative to the project's root |
| `:params` | The driver's own settings, e.g. TLS: PostgreSQL's `sslmode`, MySQL's `tls` |
| `:agent nil` | Keep it from your agent (production) |
| `:agent-write t` | Your agent may change its data, each change after you confirm it (default: read only) |
| `:browse-limit` | The rows a table opened in the [explorer](#explorer) shows at a time (default: 500) |

- `M-x +my/database-new-connection` adds one to the project's file, or makes the file. It asks for its name, database,
  host, port, database name and user, or a SQLite file. It asks for the password unseen and saves it in the system's
  keyring, by host, user and port.
- Your agent can write the file: `/doom-databases` in a session ([the `databases` skill](ai-agents.md#databases)) finds
  the project's databases and describes them. It leaves the passwords to you.
- Connections every project has go in `config.el`: `(setq +my/database-connections '(...))`, the same plists. A SQLite
  `:file` there is relative to your home folder. A project's own come first, and one with the same name wins.
- The file is read again when it changes.
- A connection that can't be used is left out, with a warning: no `:name`, another `:backend`, a SQLite one without its
  `:file`, a name used twice. A `:password` is left out too: passwords go in the keyring.
- The same file gives `.sql` files their [language server](editor.md#sql).

## Your agent

Your agent reads the project's databases with [`cmd/database`](cmd.md#cmddatabase): the schema, the tables, a table's
columns, a query's rows as CSV. Its sessions are told the connections' names, never a password.

- It only reads, and the database enforces it, on a connection of its own: PostgreSQL's
  `default_transaction_read_only`, MySQL's `transaction_read_only`, SQLite's file opened read only. A statement may run
  for 30 seconds.
- One statement at a time, with a `;` only at its end and no `\`. Two statements could turn the read-only default off;
  a `\` is a usql command, and `\!` runs a shell command.
- `:agent nil` keeps a connection from it. For production, also give the agent a database user that can only read (see
  below).
- Your Emacs never waits for its queries.

### Its schema

`cmd/database schema` gives your agent a connection's every table at once, as compact text: its columns (type, primary
key, `not null`, a foreign key's target) and indexes, views marked. Its sessions are told to read it before writing
SQL, so its queries name the right tables and columns the first time.

```text
orders  ~48,210 rows
  id bigint PK
  customer_id bigint → customers.id
  status text not null
  index orders_created (created_at DESC)
```

- It's read from the database's catalog in one go, whatever the number of tables, then cached: in Emacs, and on disk in
  Doom's cache folder, so it survives a restart.
- It's read again when it may have changed: the connection changed in `.databases.eld`, your agent changed the schema
  (`cmd/database exec` with a `CREATE`, `ALTER`, `DROP`...), `g r` on the connection in the [explorer](#explorer),
  `--refresh`, or after a day (`+my/database-schema-max-age`).
- `M-x +my/database-show-schema` shows it as your agent gets it (`C-u`: read it again first).

### Its changes

On a connection with `:agent-write t`, your agent can change data with `cmd/database exec` (seed a dev database, run a
migration it wrote). Each change waits for you:

- Emacs asks you, on a canvas of the agent's session of its own, "database". Its buttons answer Emacs, never the agent.
- It shows the statement. For an `UPDATE` or `DELETE`, it shows how many rows it would change, counted first.
- A schema change (`CREATE`, `ALTER`, `DROP`, `TRUNCATE`...) or an `UPDATE` / `DELETE` without `WHERE` is in red, and
  you type the connection's name before it goes.
- **Proceed** runs it in a transaction of its own, committed only if it succeeds. The agent is told what changed:
  `UPDATE 3`. MySQL commits a schema change by itself.
- **Cancel**, or no answer in 5 minutes (`+my/database-agent-confirm-timeout`): nothing runs, and the agent is told.
- On any other connection, `exec` is refused.

## Passwords

Passwords are never in a file, a URL, a command line or the environment. They're in the system's keyring: macOS's
Keychain, or Linux's Secret Service (GNOME Keyring, KWallet), by the connection's host, user and port.

| Command | What |
|---|---|
| `M-x +my/database-set-password` | Save a connection's password. It asks twice, unseen |
| `M-x +my/database-forget-password` | Delete it from the keyring |

- usql asks a small command of this config for the password (`config/database/password-command`). It reads the
  keyring with the system's own tool (`security`, `secret-tool`), so it needs no Emacs. On Linux, install
  `libsecret-tools` (`secret-tool`).
- With no password in the keyring, usql connects without one.
- What you paste at the prompt leaves no copy: not in the kill ring, its saved history, or the clipboard.
- The language server gets the same password.

### Your agent and the keyring

The system's tools read the keyring for any program running as you, your agent's shell included. An agent free to run
`emacsclient --eval` also reaches whatever Emacs can. So these always ask you first, whatever a session allows: `security
find-internet-password`, `find-generic-password` and `dump-keychain`, `secret-tool lookup`, and an `emacsclient` call
naming `auth-source`, `secrets`, the keyring or a password. Claude Code's sessions get the same rules (their settings'
`permissions.ask`).

For the connections your agent uses, make a database user that can only read. A password that leaks then changes
nothing:

```sql
-- PostgreSQL
CREATE ROLE agent LOGIN PASSWORD '...';
GRANT CONNECT ON DATABASE app TO agent;
GRANT USAGE ON SCHEMA public TO agent;
GRANT SELECT ON ALL TABLES IN SCHEMA public TO agent;
ALTER DEFAULT PRIVILEGES IN SCHEMA public GRANT SELECT ON TABLES TO agent;

-- MySQL
CREATE USER 'agent'@'%' IDENTIFIED BY '...';
GRANT SELECT ON app.* TO 'agent'@'%';
```

## Sessions

`SPC o q` opens a session on one of the project's connections, in a new pane. It asks which one, unless the project has
only one.

- Type a statement and press `RET`. It runs once it ends with `;`. Its result shows under it.
- `M-p` / `M-n` go through the session's history, kept for each connection.
- `C-c C-c` cancels the query that's running, on the server: PostgreSQL's and MySQL's are cancelled there, so only
  the query fails and the session keeps its connection (and its transaction, to roll back). Nothing running there
  (SQLite): usql is interrupted. The session stays either way.
- A transaction (`BEGIN` ... `COMMIT`) belongs to the session. Statements sent from `.sql` files run in it too.
- usql shows no prompt in Emacs. Each statement's result follows it.

## .sql files

Each `.sql` file has a connection: the project's only one, or else the one you pick the first time it's needed. It shows
on the mode line after the mode's name, and the file's SQL is coloured as its database's.

| Key | Action |
|---|---|
| `SPC m r`, `C-c C-c` | Run the statement at point (or the region): its rows in the results grid |
| `C-c C-k` | Cancel that run |
| `SPC m s`, `C-c C-s` | Send the statement at point (or the region) to the connection's session instead |
| `SPC m b`, `C-c C-b` | Send the whole file to the session |
| `C-c C-r` | Send the region to the session |
| `SPC m o`, `C-c C-z` | Show the connection's session |
| `SPC m c` | Choose the file's connection |
| `SPC m a`, `C-c C-a` | Put the statement at point into your agent's prompt, with its result when the grid has it |

- The statement at point runs from its first word to its `;`. A `;` in a string, a comment or a `$$` body doesn't end it.
  A line starting with `\` is a statement of its own.
- A statement without a `;` gets one.
- Sent to the session, it shows there as if you typed it, and goes into its history. The session starts if it isn't
  running, and shows in its pane.

## Explorer

`SPC o Q` shows the project's databases in a side window on the right: a tree of its connections, their schemas, tables
and views, functions, procedures, sequences and triggers, and a table's columns, indexes and foreign keys. `SPC o Q`
again hides it.

Try it: `M-x +my/example-database-explorer`.

![The explorer on the right, orders opened to its columns; orders' paid rows on the left, the latest first, its notice above them](../examples/database-explorer.png)

```text
▾ ● dev  postgres · localhost:5432/app
  ▾ public
    ▾ Tables 12
      ▾ orders                        ~48,210
          PK id           bigint
             customer_id  bigint → customers.id
             status       text not null
        ▸ Indexes 3
        ▸ Foreign keys 1
    ▸ Views 2
    ▾ Functions 1
        order_total(p_customer bigint) → numeric
    ▸ Sequences 4
    ▾ Triggers 1
        orders_touch  before insert or update on orders
▸ ● local  sqlite · db/app.sqlite
```

| Key | Action |
|---|---|
| `TAB`, `za`, a click on `▸` | Expand or collapse. A table expands to its columns, indexes and foreign keys |
| `l`, `zo`, `→` | Expand |
| `h`, `zc`, `←` | Collapse. On a column, go up to its table |
| `RET`, a click | On a table or view: its rows ([below](#a-tables-rows)), and the table expanded in the tree. On a function, procedure, sequence or trigger: its [definition](#definitions). Elsewhere: expand or collapse |
| `C-u RET` | A table's rows, asking how many a page shows |
| `d` | A view's definition, or a function's, procedure's, sequence's or trigger's |
| `E` | An [ER diagram](#er-diagrams): on a table, it and its neighbours; on a schema (or a line in it), its every table; on a connection, the schema it's in |
| `g r` | Read the node at point again, and what's under it |
| `q` | Close the explorer and kill it (`SPC o Q` reads it again) |

- It shows the connections `.databases.eld` lists, then the global ones: the same as the sessions and `.sql` files. A
  project with one connection opens it at once.
- Opening it, the echo area shows its keys. Its mode line reminds you: `TAB expand · RET open · E diagram`.
- Each level is read from the database when you open it, with a spinner meanwhile. Emacs doesn't wait. A connection
  opens on the schema it's in (PostgreSQL's `public`, MySQL's database), its tables listed.
- A schema's functions, procedures, sequences and triggers are read with its tables, in the same query: a branch each,
  only when it has some. A function shows its arguments and what it returns, a trigger when it fires. PostgreSQL's
  extensions' functions (pgcrypto's...) are left out. MySQL has no sequences; SQLite has only triggers.
- A table's count is the database's estimate (PostgreSQL's `reltuples`, MySQL's `table_rows`): counting the rows would
  read them all. SQLite has none.
- It only reads, and the database enforces it, as for [your agent](#your-agent): its own connection, opened read only,
  a statement stopped after 30 seconds (`+my/database-browse-statement-seconds`).
- Save `.databases.eld` and the tree follows: a connection added, changed or removed. Written outside Emacs (by your
  agent): `g r`.
- With no connections, it says so, with **Create .databases.eld** and **New connection…**.
- `+my/database-explorer-width` sets its width (50 columns).

### Definitions

`RET` on a function, procedure, sequence or trigger, or `d` on one or on a view, reads its definition from the database
and shows it in a buffer of its own, in the window of your work: `sql-mode`, read only, `q` kills it.

| Backend | What it shows |
|---|---|
| PostgreSQL | `pg_get_functiondef`, `pg_get_viewdef` (a materialized view's too), a trigger's `CREATE TRIGGER` followed by its function's, a sequence's `CREATE SEQUENCE` built from `pg_sequences` (its last value as a comment) |
| MySQL | `SHOW CREATE VIEW`, `FUNCTION`, `PROCEDURE`, `TRIGGER` |
| SQLite | The SQL it stored for the view or trigger |

A definition you may not read (MySQL without the privilege on a routine) says so.

### ER diagrams

`E` in the explorer draws an entity-relationship diagram from the catalog: on a table, that table and its neighbours
(the tables it refers to and those referring to it, in any schema); on a schema, or a line in it, its every table; on a
connection, the schema it's in. `M-x +my/database-er-diagram` asks for a connection and draws the schema it's in;
`C-u` asks for a table too.

It's a [Mermaid](mermaid.md) `erDiagram` in a buffer of its own (`*ER: dev · public*`), in `mermaid-mode`, its preview
beside it, in the theme's colours: `SPC m p` closes the preview or shows it, zoom as in any preview. The text is yours:
edit it and the preview follows, save it as a `.mmd`, paste it in a Markdown file.

```mermaid
erDiagram
  customers {
    bigint id PK
    varchar(80) name
  }
  orders {
    bigint id PK
    bigint customer_id FK
    numeric(10,2) total
  }
  customers |o--o{ orders : "customer_id"
```

- An entity is a table (views are left out), its columns with their types, `PK` and `FK` marked.
- A relationship is a foreign key, labelled with its columns. The parent's side is one, or zero or one when the key's
  columns may be null; the child's is many, or zero or one when they're its primary key or a unique index.
- A table of another schema is named `schema.table`.
- Mermaid draws up to 50,000 characters: a larger schema shows only its keys' columns (its first line says so). Larger
  still, `E` on a table draws its neighbourhood.
- It's read from the catalog as [your agent's schema](#its-schema) is, read only, every table at once.

### A table's rows

`RET` on a table opens its rows in the window of your work, in the [results grid](#results): `RET` on a value, `SPC m c`
/ `SPC m m` to copy them, `C-c C-a` into your agent's prompt. `M-x +my/database-open-table` opens one by name, without
the tree. Each table you open is a [tab](editor.md) of that window, kept as a file's is while you open others; so is
its `SELECT` opened with `e`.

Its `SELECT *` has a `LIMIT`, sent to the database: only a page of rows is read, however big the table. A page is 500
rows (`+my/database-browse-limit`), a connection's `:browse-limit`, or what `C-u RET` asked for.

| Key | Action |
|---|---|
| `]` / `[` | The next / previous page |
| `S` | Sort by the column at point, in the database (`ORDER BY`). Again: the other way. A third time: as it was |
| `/` | Only the rows a condition keeps (a `WHERE`, typed). Empty: all of them |
| `e` | Its `SELECT` in a `.sql` buffer, to change and run there |
| `g r` | Read the page again |
| `q` | Close it: killed once no window has it as a tab |

- A notice at its top names the table, its connection and its condition, with buttons: **Clear filter** (with a
  condition), **500 rows a page** (its page's size: click to change it) and **Edit as SQL**. Its `✕` closes it for good in
  that buffer.
- Its header marks the column it's sorted by, with an arrow.
- Its mode line says which rows it shows, of about how many, the page, its sort and condition: `rows 1–500 of ~48,210
  page 1/~97  by created_at ↓`. It reads one row past the page, to know whether there's a next one.
- Sorting the page alone would mislead: the database sorts the whole table, then sends the first page.
- A condition is one: no `;`, no `\`.
- It doesn't edit rows. Change them with SQL, in a `.sql` file.
- Only the explorer limits its rows. A statement you run from a `.sql` file runs as you wrote it.

## Notices

A `.sql` file shows a notice at its top, which changes as things do:

| When | It says | Its buttons |
|---|---|---|
| The file has a connection | Its name, its database and where it is, its session running or not | **Open session** / **Show session**, **Explore**, **Choose another** (with several) |
| Several connections, none chosen for the file | Which there are | **Choose connection** |
| No `.databases.eld` | The project has no connections | **Create .databases.eld** |
| A `.databases.eld` without connections | It has none yet | **New connection…**, **Open .databases.eld** |
| No usql | Nothing here reaches a database: `scripts/tools.sh` installs usql | |

- **Create .databases.eld** makes the file at the repository's root and opens it. Its comments show sample
  connections, what each key does, and how to set a password. Uncomment a sample, change it and save, or run `M-x
  +my/database-new-connection`.
- The notice follows: a connection chosen or added, a session started or ended, `.databases.eld` saved. When the
  project has just one connection, the file takes it.
- Its `✕` closes it for good in that buffer. `(setq +my/database-notices nil)` turns them off.

## Results

`C-c C-c` runs the statement on its own connection, apart from your session: a transaction across statements belongs to
the session. Emacs doesn't wait. The rows show in a table at the bottom of the file's pane, as [Agent UI](agent-ui.md)
is under a session: as tall as its rows, half the pane at most. It follows the file's tab and closes with its window.
The cursor stays in the file.

| Key | Action |
|---|---|
| `RET` | The whole value at point, in a buffer of its own (JSON indented) |
| `S` | Sort by the column at point, again the other way |
| `M-p` / `M-n` | The previous / next results |
| `g r` | Run it again |
| `SPC m c` / `SPC m m` | Copy the rows as CSV / as a Markdown table |
| `SPC m a`, `C-c C-a` | Put the statement, its connection and its rows into your agent's prompt |
| `p` | Pin the result: the next runs leave it ([Pins](#pins)) |
| `C-c C-k` | Cancel the run |
| `SPC m e`, `C-c C-e` | Export its rows to a file ([below](#export)) |
| `q` | Close it |

- Numbers sit on the right and sort as numbers. NULL is dimmed. A long value is cut at 40 columns. The cell under the
  cursor is highlighted.
- The mode line says how many rows, how long the query took and on which connection.
- It shows at most 1000 rows (`+my/database-results-max-rows`), and says when it cut some. A run printing more than 50
  MB is stopped: add a `LIMIT`.
- With several statements (a region), it shows the last one's rows, and stops at the first error. A statement without
  rows (an `UPDATE`) shows what the database said: `UPDATE 2`.
- An error shows in the table. Its line in the file is underlined, with the error on hover, and marked on the
  [error stripe](editor.md#error-stripe), until you run again or edit it.
- `C-c C-k` asks the database to cancel the query (PostgreSQL's `pg_cancel_backend`, MySQL's `KILL QUERY`), then stops
  usql. Stopping usql alone leaves a PostgreSQL query running on the server.
- No row editing.

### Export

`SPC m e` (or `C-c C-e`) in a results grid writes its rows to a file. It asks the format, then the file: in the project,
named after the table (in a `.sql` file's grid, the one its statement reads `FROM`).

| Format | What |
|---|---|
| CSV | A header line, then a line a row. NULL is empty |
| JSON | An array of objects, one a row, its columns in order. NULL is `null` |
| INSERT statements | One a row, quoted for the connection's database. In a `.sql` file's grid, it asks which table they go into |

In a [table's rows](#a-tables-rows), it also asks which rows: the page shown, or all of them (its condition and sort,
no limit). All of them go as CSV or JSON, written by usql straight to the file: Emacs doesn't wait, nor hold them.
Once done, it says how many rows and how big the file is. On its own read-only connection, the export may run for 10
minutes (`+my/database-export-statement-seconds`).

## Pins

A new run replaces the grid's rows. To keep a result, pin it with `p`. The grid then gets tabs: **Latest**, what the
next run replaces, and one tab per pin.

| Key | Action |
|---|---|
| `p` | Pin Latest's result |
| `gt` / `gT` | The next / previous tab (a click on one too) |
| `x` | Unpin the pin shown (its `✕` too) |
| `g r` | Run a pin's statement again: its new rows replace the pin's, in place |
| `D` | Put the pin in a pane of its own, to see it beside another result |
| `q` (in a pin's pane) | Put it back as a tab |

- A pin is named after the comment just above its statement (`-- The products, the dearest first`), else its first
  words.
- A pin's mode line says how many rows it has and when it ran.
- With pins, the grid is as tall as its tallest tab (half the file's pane at most), so switching tabs doesn't move it.
- `M-p` / `M-n` go through Latest's history; on a pin they say so.
- A new run shows Latest.
- Pins belong to their `.sql` file and close with it. They don't survive a restart. Closing a pin's pane (`SPC b k`)
  unpins it.

## While a query runs

A query can take a while. Emacs doesn't wait, and shows it running:

- Its statement in the `.sql` file has a soft background until its rows come.
- The file's notice says **Running on sample: 12 s**, the seconds counting, with a **Cancel** button (`C-c C-k`).
- The grid's mode line shows a spinner and the seconds (`⠹ running 12 s · sample`). The previous rows stay,
  dimmed, until the new ones replace them.
- The file's mode line has a spinner after the connection's name, so you see it with the grid hidden too.
- A query that took 10 seconds or more says it's done in a [desktop notification](notifications.md), while Emacs isn't
  in front: its rows, or its error. A click brings its file up. `SPC t N` turns this kind off.
- In a session, the mode line says **waiting 12 s** from a statement you send (its `;` typed) until its output comes:
  usql prints a result only once it's done. `C-c C-c` cancels it.

## Into your agent's prompt

`C-c C-a` (or `SPC m a`) puts what you're looking at into the prompt of the project's [agent](agent-shell.md) session,
for you to add to and send: the statement, its connection's name, and its result. The rows become a Markdown table, the
first 50 at most (`+my/database-prompt-max-rows`), and it says when it cut some. A failed run gives its error, a
statement without rows what the database said.

- In the results grid: the result it shows.
- In a `.sql` file: the statement at point, or the region. Its result comes too when the grid's latest run is that
  statement on that connection.
