---
name: databases
description: >-
  Write a project's .databases.eld: the connections this Doom config's database client reads (PostgreSQL, MySQL and
  SQLite through usql: its sessions, .sql files, the SQL language server and the agent's cmd/database), passwords in
  the system's keyring, never in the file. Use when the user asks to set up, add, change or check a project's database
  connections, or to configure the database client for a project.
---

# A project's database connections

This Doom config has a database client: [usql](https://github.com/xo/usql) in Emacs, for PostgreSQL, MySQL and SQLite.
A project lists its databases in `.databases.eld` at its root. Everything that reaches a database reads that one file:

- a usql session per connection (`SPC o q`);
- `.sql` files, which run their statements on a connection and show the rows in a grid;
- the SQL language server (sqls), for completion of tables and columns;
- the explorer (`SPC o Q`), a tree of the schemas, tables, functions and triggers that opens a table's rows a page at
  a time, shows a function's or view's definition and draws an ER diagram (`E`);
- your own `cmd/database` (`~/.config/doom/cmd/database`), which reads the databases for an agent.

Your job here is to write that file: find the project's databases, describe each as a connection, and check that the
client takes them. The user's guide is `~/.config/doom/docs/database.md`; the code that reads the file is
`~/.config/doom/config/database/connections.el`.

## The file

```elisp
;; This project's database connections (docs/database.md). Safe to commit: no passwords here,
;; they're in the keyring.
((:name "dev" :backend postgres :host "localhost" :port 5432
  :database "app" :user "app" :params (:sslmode "disable"))
 (:name "shop" :backend mysql :host "db.internal" :port 3306 :database "shop"
  :user "me" :params (:tls "true") :agent nil)
 (:name "local" :backend sqlite :file "db/app.sqlite" :agent-write t))
```

It's Emacs Lisp data: **read, never evaluated**. One list, a plist per connection. So:

- A backend is a bare symbol: `postgres`, not `'postgres` or `"postgres"` (either is left out).
- Strings in double quotes, a port as a number, `t` and `nil` bare.
- Comments start with `;;`. Nothing but comments and the one list.

| Key | What |
|---|---|
| `:name` | What the user picks it by, in menus and `cmd/database --connection NAME`. Required, unique in the file |
| `:backend` | `postgres`, `mysql` or `sqlite`. Required. MariaDB is `mysql` |
| `:host` | Default `"localhost"` |
| `:port` | A number. Leave it out for the driver's default (5432, 3306) |
| `:database` | The database's name |
| `:user` | Who connects. With `:host` and `:port`, the key of its password in the keyring |
| `:file` | SQLite only, and required there: the file, relative to the folder holding `.databases.eld` |
| `:params` | The driver's own settings, a plist of strings: PostgreSQL's `(:sslmode "require")`, MySQL's `(:tls "true")` |
| `:agent nil` | Keeps the connection from coding agents: `cmd/database` doesn't list it. For production. The user still has it: in sessions, `.sql` files and the explorer |
| `:agent-write t` | An agent may change its data with `cmd/database exec`, each change after the user confirms it in Emacs. Default: read only |
| `:browse-limit` | The rows a table opened in the explorer shows at a time, a number. Default: 500 (`+my/database-browse-limit`). Set it only when the user asks |

Each connection becomes a usql URL, never with a password: `postgres://app@localhost:5432/app?sslmode=disable`,
`mysql://me@db.internal:3306/shop?tls=true`, `sqlite:/abs/path/db/app.sqlite`. That tells you what `:params` can hold:
the URL parameters of usql's driver (pgx for PostgreSQL, go-sql-driver/mysql for MySQL).

The module leaves out, with a warning in Emacs's `*Warnings*`: a connection without a `:name`, another `:backend`, a
SQLite one without its `:file`, a name used twice (the first is kept). It drops a `:password` too, with a warning.

The file is read again whenever it changes: nothing to restart. Connections every project has go in the user's
`config.el` (`+my/database-connections`, the same plists); the project's own come first and win by name. Don't touch
`config.el` unless the user asks for a connection in every project.

## Passwords

Never in the file, nor in a command you run. A password lives in the system's keyring (macOS's Keychain, Linux's Secret
Service), keyed by the connection's `:host`, `:user` and `:port`; usql gets it from there through a small command of
this config. Two connections with the same host, user and port share one password.

- **The user saves it**, in Emacs: `M-x +my/database-set-password`, which asks for the connection and then the password
  twice, unseen. `M-x +my/database-forget-password` deletes it.
- You don't save, read or pass one. Don't run `security`, `secret-tool` or an `emacsclient` call touching the keyring
  (they ask the user first anyway), and don't copy a password you find in `.env` or `docker-compose.yml` anywhere. Tell
  the user which connections need one instead.
- No password in the keyring: usql connects without one. A local database that trusts local connections needs none;
  a SQLite file never has one.

## Agents' access

Every connection is open to agents, read only, unless it says otherwise. The database enforces it: a connection of
the agent's own, opened read only, one statement at a time.

- **Production, or anything shared with others**: `:agent nil`, unless the user says otherwise. Suggest they give
  agents a database user that can only read (`docs/database.md`, "Your agent and the keyring", has the SQL).
- `:agent-write t` only when the user asks for it, and only on a database of their own (local, a dev container).
- Unsure whether a database is production: ask.
- `:agent nil` only keeps a connection from agents. The user still sees it in the explorer (`SPC o Q`) and in sessions.
  The explorer only reads, on a read-only connection of its own (production too), so it's no reason to leave a
  database out of the file.

## Writing it

1. **Find the databases.** Read the project's configuration: compose files, `.env` and its examples, the framework's
   settings, SQLite files. [references/finding.md](references/finding.md) says where each kind of project keeps them.
   Ask the user for what you can't find out: a host behind a VPN, which ones are production, which to leave out.
2. **The project's root** is the repository's, unless a `.databases.eld` already sits higher or lower: the module uses
   the nearest one above a file. With one there, read it first: keep its comments and connections, and change or add
   in place.
3. **Write it.** Names short, lowercase and telling: `local`, `dev`, `staging`, `prod`, or the database's name when
   there are several of one kind. A new file starts with a comment or two saying what it holds. One connection a line
   or two, as above.
4. **Check that the client takes it**, from the project's root:

   ```sh
   # The module's own reading: the names it kept (the user's Emacs runs a server).
   emacsclient --eval '(mapcar (lambda (c) (plist-get c :name)) (+my/database-file-connections "/abs/project/root/"))'
   # The ones agents may use, then one actually connecting.
   ~/.config/doom/cmd/database connections
   ~/.config/doom/cmd/database tables --connection dev
   ```

   A name missing from the first: the module left it out (its warning is in `*Warnings*`; check the backend's a bare
   symbol, a SQLite one has its `:file`). `nil` for a file you wrote: it doesn't read; look for an unbalanced
   parenthesis or quote. Only connections with no `:agent nil` are in the second. The third fails with an
   authentication error until the user saves the password: that's expected, say so.
5. **Tell the user** what you wrote: each connection in a line (name, what it is, the agent's access), which ones need
   a password and the command to save it (`M-x +my/database-set-password`), and that `SPC o Q` shows them in the
   explorer (`g r` there if it was open: a file written outside Emacs isn't followed until then). The file is safe to
   commit; whether to commit it is theirs.

Supported: PostgreSQL, MySQL (MariaDB) and SQLite. For another database (SQL Server, Oracle, MongoDB...), say the client
doesn't reach it, and leave it out.
