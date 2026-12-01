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
;; plists, read never evaluated (config/lsp/sql.el reads it: see ITS
;; CONNECTIONS there):
;;   ((:name "dev" :backend postgres :host "localhost" :port 5432
;;     :database "app" :user "app" :params (:sslmode "disable"))
;;    (:name "local" :backend sqlite :file "db/app.sqlite"))
;; Each is given to usql as a URL (postgres://app@localhost:5432/app?sslmode=
;; disable, sqlite:/abs/db/app.sqlite), never with a password.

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
(load! "database/sessions")
