# Databases

PostgreSQL, MySQL and SQLite in Emacs, through [usql](https://github.com/xo/usql): a session per connection, and
statements sent to it from `.sql` files. A project lists its connections in `.databases.eld`.

usql is one command-line client for the three databases. psql's `\` commands work on each of them: `\dt`, `\d TABLE`,
`\l`. `scripts/tools.sh` builds it with only their drivers. You need no psql or mysql client.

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

- `M-x +my/database-new-connection` adds one to the project's file, or makes the file. It asks for its name, database,
  host, port, database name and user, or a SQLite file. It asks for the password unseen and saves it in the system's
  keyring, by host, user and port.
- Connections every project has go in `config.el`: `(setq +my/database-connections '(...))`, the same plists. A SQLite
  `:file` there is relative to your home folder. A project's own come first, and one with the same name wins.
- The file is read again when it changes.
- A connection that can't be used is left out, with a warning: no `:name`, another `:backend`, a SQLite one without its
  `:file`, a name used twice. A `:password` is left out too: passwords go in the keyring.
- The same file gives `.sql` files their [language server](editor.md#sql).

## Sessions

`SPC o q` opens a session on one of the project's connections, in a new pane. It asks which one, unless the project has
only one.

- Type a statement and press `RET`. It runs once it ends with `;`. Its result shows under it.
- `M-p` / `M-n` go through the session's history, kept for each connection.
- `C-c C-c` cancels the query that's running. The session stays.
- A transaction (`BEGIN` ... `COMMIT`) belongs to the session. Statements sent from `.sql` files run in it too.
- usql shows no prompt in Emacs. Each statement's result follows it.

## .sql files

Each `.sql` file has a connection: the project's only one, or else the one you pick the first time it's needed. It shows
on the mode line after the mode's name, and the file's SQL is coloured as its database's.

| Key | Action |
|---|---|
| `SPC m s`, `C-c C-c`, `C-c C-s` | Send the statement at point (or the region) to the connection's session |
| `SPC m b`, `C-c C-b` | Send the whole file |
| `C-c C-r` | Send the region |
| `SPC m o`, `C-c C-z` | Show the connection's session |
| `SPC m c` | Choose the file's connection |

- The session starts if it isn't running, and shows in its pane.
- The statement at point runs from its first word to its `;`. A `;` in a string, a comment or a `$$` body doesn't end it.
  A line starting with `\` is a statement of its own.
- A statement without a `;` gets one.
- What you send shows in the session as if you typed it, and goes into its history.
