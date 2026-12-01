;;; $DOOMDIR/config/database.el -*- lexical-binding: t; -*-
;; Databases: PostgreSQL, MySQL and SQLite through usql, in Emacs: a session
;; per connection, statements sent from .sql files. Loaded from config.el;
;; its code is in config/database/. The SQL language server (sqls, for .sql
;; files) is config/lsp/sql.el's.

;; ====== VARIABLES ======

;; USQL
;; usql (github.com/xo/usql) is one command-line client for the three
;; databases: psql's \ commands on every one of them (\dt, \d TABLE, \l...),
;; transactions, history. scripts/tools.sh builds it with only their drivers
;; (the standard Go ones: pgx, go-sql-driver/mysql, a pure Go SQLite). No
;; psql or mysql client needed.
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
;; per connection, in Doom's cache), C-c C-c cancels the query running
;; (usql stays). A transaction (BEGIN... COMMIT) is the session's: it goes
;; on over what's sent from .sql files too.
;; usql runs over a pipe: a terminal's line holds 1024 bytes at most
;; (macOS), and usql in Emacs (TERM=dumb, or a pipe) reads plain lines
;; anyway, printing no prompt: each statement's result after it.

;; .SQL FILES
;; Each .sql buffer has a connection: the project's only one, else asked
;; for the first time it's needed; SPC m c changes it. It's on the mode
;; line after the mode's name, its SQL coloured as its backend's, and sqls
;; (config/lsp/sql.el) uses it too. Sent to its session (started if it
;; doesn't run, shown):
;;   SPC m s, C-c C-c, C-c C-s   the statement at point (the region, if any)
;;   SPC m b, C-c C-b            the whole buffer
;;   C-c C-r                     the region
;;   SPC m o, C-c C-z            its session, shown
;; The statement at point: from its first word to its ; (a ; in a string, a
;; comment or a $$ body doesn't count), a line starting with \ one of its
;; own (config/database/statement.el). One without a ; gets one.

;; ====== KEY BINDINGS ======

(map! :leader
      :desc "Database session" "o q" #'+my/database-console)

(map! :after sql
      :map sql-mode-map
      [remap sql-send-paragraph]   #'+my/database-send-statement
      [remap sql-send-region]      #'+my/database-send-region
      [remap sql-send-buffer]      #'+my/database-send-buffer
      [remap sql-show-sqli-buffer] #'+my/database-session-show
      "C-c C-s"                    #'+my/database-send-statement
      :localleader
      :desc "Connection…"          "c" #'+my/database-choose-connection
      :desc "Send the statement"   "s" #'+my/database-send-statement
      :desc "Send the buffer"      "b" #'+my/database-send-buffer
      :desc "Session"              "o" #'+my/database-session-show)

;; ====== CODE ======

;; In config/database/, in this order: each part can use what the ones
;; before it define.
(load! "database/statement")
(load! "database/connections")
(load! "database/passwords")
(load! "database/sessions")
