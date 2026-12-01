;;; $DOOMDIR/config/database/connections.el -*- lexical-binding: t; -*-
;; A project's database connections, each a usql URL; a .sql buffer's
;; connection (see CONNECTIONS and .SQL FILES in config/database.el).
;; Loaded from config/database.el.

;; ====== THE PROJECT'S ======

(defun +my/database-root (&optional dir)
  "DIR's (`default-directory''s) project root: the folder of the nearest
.databases.eld, else the project's; nil outside one."
  (let ((default-directory (or dir default-directory)))
    (when-let* ((root (or (locate-dominating-file default-directory +my/sql-connections-file)
                          (and (fboundp 'doom-project-root) (doom-project-root)))))
      (file-name-as-directory (expand-file-name root)))))

(defun +my/database-connections (&optional root)
  "ROOT's (the current project's) connections: its .databases.eld's
plists (config/lsp/sql.el reads it), those it can't use left out."
  (when-let* ((root (or root (+my/database-root))))
    (+my/sql-connections root)))

(defun +my/database-find (name &optional root)
  "The connection NAME of ROOT's (the current project's), or nil."
  (seq-find (lambda (connection) (equal (plist-get connection :name) name))
            (+my/database-connections root)))

(defun +my/database-read-connection (prompt &optional root)
  "A connection of ROOT's (the current project's), asked for with PROMPT
\(the only one: it, not asked). A user error if there's none."
  (let ((connections (+my/database-connections root)))
    (cond
     ((null connections)
      (user-error "No database connections here: a .databases.eld at the project's root lists them"))
     ((null (cdr connections)) (car connections))
     (t (+my/database-find
         (completing-read prompt (mapcar (lambda (c) (plist-get c :name)) connections) nil t)
         root)))))

;; ====== AS USQL'S URL ======

(defconst +my/database-schemes '((postgres . "postgres") (mysql . "mysql") (sqlite . "sqlite"))
  "usql's URL scheme for each :backend of .databases.eld.")

(defun +my/database-url (connection &optional root)
  "CONNECTION (a plist of ROOT's .databases.eld) as usql's URL: never with
a password (usql asks its password command: config/database/passwords.el).
A SQLite :file relative to ROOT."
  (let ((backend (plist-get connection :backend)))
    (if (eq backend 'sqlite)
        (concat "sqlite:" (expand-file-name (plist-get connection :file) root))
      (let ((user (plist-get connection :user))
            (port (plist-get connection :port))
            (database (plist-get connection :database))
            (params (cl-loop for (key value) on (plist-get connection :params) by #'cddr
                             collect (concat (url-hexify-string (substring (symbol-name key) 1))
                                             "=" (url-hexify-string (format "%s" value))))))
        (concat (alist-get backend +my/database-schemes) "://"
                (and user (concat (url-hexify-string user) "@"))
                (or (plist-get connection :host) "localhost")
                (and port (format ":%s" port))
                "/" (and database (url-hexify-string database))
                (and params (concat "?" (string-join params "&"))))))))

;; ====== A .SQL BUFFER'S ======

(defvar-local +my/database-buffer-connection nil
  "In a .sql buffer: its connection's name (see .SQL FILES in
config/database.el).")
;; Kept when the buffer is reverted (its mode set again).
(put '+my/database-buffer-connection 'permanent-local t)

(defconst +my/database-products '((postgres . postgres) (mysql . mysql) (sqlite . sqlite))
  "sql.el's product for each :backend: how its SQL is coloured.")

(defun +my/database-connection ()
  "The current .sql buffer's connection: the one chosen (SPC m c), else the
project's only one, else asked for and kept. A user error if the project
has none."
  (let ((root (+my/database-root)))
    (or (and +my/database-buffer-connection
             (+my/database-find +my/database-buffer-connection root))
        (let ((connection (+my/database-read-connection "Connection: " root)))
          (+my/database-use connection)
          connection))))

(defun +my/database-use (connection)
  "CONNECTION the current .sql buffer's: its SQL coloured as its backend's,
its session the one sql.el's commands send to (if it runs), sqls on it too
\(its switchConnections), said on the mode line."
  (let ((name (plist-get connection :name)))
    (setq +my/database-buffer-connection name)
    (when-let* (((derived-mode-p 'sql-mode))
                (product (alist-get (plist-get connection :backend) +my/database-products))
                ((not (eq product (bound-and-true-p sql-product)))))
      (sql-set-product product))
    (when-let* ((session (+my/database-session-buffer connection (+my/database-root))))
      (setq-local sql-buffer (buffer-name session)))
    (when (and (bound-and-true-p lsp-mode) (fboundp 'lsp-workspace-command-execute))
      (ignore-errors (lsp-workspace-command-execute "switchConnections" (vector name))))
    (force-mode-line-update)))

(defun +my/database-choose-connection ()
  "Choose the .sql buffer's connection among the project's (see .SQL FILES
in config/database.el)."
  (interactive)
  (let ((connection (+my/database-read-connection "Connection: ")))
    (+my/database-use connection)
    (message "This buffer's connection: %s" (plist-get connection :name))))

(defun +my/database-mode-line ()
  "The .sql buffer's connection, for its mode line (after the mode's name)."
  (when +my/database-buffer-connection
    (concat " " (propertize +my/database-buffer-connection 'face 'font-lock-constant-face
                            'help-echo "Its database connection (SPC m c changes it)"))))

(defun +my/database-sql-mode-h ()
  "A .sql buffer: its connection on its mode line; the project's only one
used at once (its SQL coloured as its backend's)."
  (setq-local mode-line-process '(:eval (+my/database-mode-line)))
  (unless +my/database-buffer-connection
    (when-let* ((connections (ignore-errors (+my/database-connections)))
                ((null (cdr connections))))
      (+my/database-use (car connections)))))

(add-hook 'sql-mode-hook #'+my/database-sql-mode-h)
