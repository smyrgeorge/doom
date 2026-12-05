;;; $DOOMDIR/config/database/connections.el -*- lexical-binding: t; -*-
;; A project's database connections, each a usql URL; a .sql buffer's
;; connection (see CONNECTIONS and .SQL FILES in config/database.el).
;; Loaded from config/database.el.

;; ====== READING THEM ======

(defconst +my/database-connections-file ".databases.eld"
  "A project's database connections, at its root (see CONNECTIONS in
config/database.el).")

(defconst +my/database-backends '(postgres mysql sqlite)
  "The databases a connection can be (its :backend).")

(defvar +my/database--read (make-hash-table :test #'equal)
  "The .databases.eld files read: FILE -> (STAMP . CONNECTIONS), STAMP its
modification time and size then: read again once they change.")

(defvar +my/database--global-read nil
  "The global connections checked: (VALUE . CONNECTIONS), VALUE
`+my/database-connections' then: checked again once it changes.")

(defun +my/database--warn (source format &rest args)
  "A warning about SOURCE (.databases.eld, or config.el's connections),
FORMAT and ARGS saying what."
  (display-warning 'database (concat source ": " (apply #'format format args))))

(defun +my/database--check (connection source root)
  "CONNECTION, one of SOURCE's (ROOT's project's; nil: the global ones),
as the module uses it: :root ROOT added, a SQLite :file absolute (under
ROOT, else ~), a :password dropped (said). Nil if it can't be used (said)."
  (let ((name (and (plistp connection) (plist-get connection :name))))
    (cond
     ((not (and (plistp connection) (stringp name) (not (string-empty-p name))))
      (+my/database--warn source "a connection without a :name left out")
      nil)
     ((not (memq (plist-get connection :backend) +my/database-backends))
      (+my/database--warn source "%s: :backend %S isn't postgres, mysql or sqlite: left out"
                          name (plist-get connection :backend))
      nil)
     ((and (eq (plist-get connection :backend) 'sqlite)
           (not (stringp (plist-get connection :file))))
      (+my/database--warn source "%s: a SQLite connection without its :file left out" name)
      nil)
     (t
      (when (plist-member connection :password)
        (+my/database--warn source "%s: its :password is left out: passwords go in the keyring (M-x +my/database-new-connection, docs/database.md)" name))
      (let ((checked (cl-loop for (key value) on connection by #'cddr
                              unless (memq key '(:password :root)) append (list key value))))
        (when (eq (plist-get checked :backend) 'sqlite)
          (setq checked (plist-put checked :file (expand-file-name (plist-get checked :file) (or root "~")))))
        (append checked (list :root root)))))))

(defun +my/database--check-all (connections source root)
  "CONNECTIONS (SOURCE's, ROOT's) checked (`+my/database--check'), those it
can't use left out; a name twice: its first."
  (let (seen)
    (if (not (proper-list-p connections))
        (progn (+my/database--warn source "not a list of connections") nil)
      (delq nil (mapcar (lambda (connection)
                          (when-let* ((checked (+my/database--check connection source root)))
                            (if (member (plist-get checked :name) seen)
                                (progn (+my/database--warn source "%s: named twice: its first kept"
                                                           (plist-get checked :name))
                                       nil)
                              (push (plist-get checked :name) seen)
                              checked)))
                        connections)))))

(defun +my/database-file-connections (root)
  "ROOT's .databases.eld's connections (see CONNECTIONS in
config/database.el), read never evaluated; read again once the file
changes; nil without one."
  (let* ((file (expand-file-name +my/database-connections-file root))
         (attributes (file-attributes file))
         (stamp (and attributes (list (file-attribute-modification-time attributes)
                                      (file-attribute-size attributes))))
         (cached (gethash file +my/database--read)))
    (cond
     ((not (and stamp (file-readable-p file)))
      (remhash file +my/database--read)
      nil)
     ((equal (car cached) stamp) (cdr cached))
     (t
      (let* ((source (abbreviate-file-name file))
             (read (with-temp-buffer
                     (insert-file-contents file)
                     (condition-case err
                         (read (current-buffer))
                       (error
                        ;; Comments alone (a file just made): no connections yet.
                        (goto-char (point-min))
                        (with-syntax-table emacs-lisp-mode-syntax-table
                          (forward-comment (buffer-size)))
                        (unless (eobp)
                          (+my/database--warn source "not read (%s)" (error-message-string err)))
                        nil))))
             (connections (+my/database--check-all read source root)))
        (puthash file (cons stamp connections) +my/database--read)
        connections)))))

(defun +my/database-global-connections ()
  "The global connections (`+my/database-connections', config.el's),
checked; again once it changes."
  (unless (eq (car +my/database--global-read) +my/database-connections)
    (setq +my/database--global-read
          (cons +my/database-connections
                (+my/database--check-all +my/database-connections
                                         "+my/database-connections (config.el)" nil))))
  (cdr +my/database--global-read))

;; ====== THE PROJECT'S ======

(defun +my/database-root (&optional dir)
  "DIR's (`default-directory''s) project root: the folder of the nearest
.databases.eld, else the project's; nil outside one."
  (let ((default-directory (or dir default-directory)))
    (when-let* ((root (or (locate-dominating-file default-directory +my/database-connections-file)
                          (and (fboundp 'doom-project-root) (doom-project-root)))))
      (file-name-as-directory (expand-file-name root)))))

(defun +my/database-list (&optional root)
  "ROOT's (the current project's) connections: its .databases.eld's,
then the global ones (one with a name of the project's left out). Each a
plist, its project in :root (nil: a global one)."
  (let* ((root (when-let* ((root (or root (+my/database-root))))
                 (file-name-as-directory (expand-file-name root))))
         (own (and root (+my/database-file-connections root)))
         (names (mapcar (lambda (c) (plist-get c :name)) own)))
    (append own (seq-remove (lambda (c) (member (plist-get c :name) names))
                            (+my/database-global-connections)))))

(defun +my/database-find (name &optional root)
  "The connection NAME of ROOT's (the current project's), or nil."
  (seq-find (lambda (connection) (equal (plist-get connection :name) name))
            (+my/database-list root)))

(defun +my/database-read-connection (prompt &optional root)
  "A connection of ROOT's (the current project's), asked for with PROMPT
\(the only one: it, not asked). A user error if there's none."
  (let ((connections (+my/database-list root)))
    (cond
     ((null connections)
      (user-error "No database connections here: M-x +my/database-new-connection adds one"))
     ((null (cdr connections)) (car connections))
     (t (+my/database-find
         (completing-read prompt (mapcar (lambda (c) (plist-get c :name)) connections) nil t)
         root)))))

;; ====== FOR THE AGENT ======

(defun +my/database-agent-p (connection)
  "Non-nil if the agent may use CONNECTION: unless it says :agent nil
\(production)."
  (or (not (plist-member connection :agent)) (plist-get connection :agent)))

(defun +my/database-agent-write-p (connection)
  "Non-nil if the agent may change CONNECTION's data, after you confirm
each change: :agent-write t (default: read only)."
  (and (+my/database-agent-p connection) (plist-get connection :agent-write) t))

;; ====== AS USQL'S URL ======

(defconst +my/database-schemes '((postgres . "postgres") (mysql . "mysql") (sqlite . "sqlite"))
  "usql's URL scheme for each :backend of .databases.eld.")

(defun +my/database-url (connection &optional more)
  "CONNECTION as usql's URL, MORE parameters (KEY=VALUE strings, escaped)
after its own: never with a password (usql asks its password command for
it). A SQLite :file absolute (as read)."
  (let ((backend (plist-get connection :backend)))
    (if (eq backend 'sqlite)
        (concat "sqlite:" (expand-file-name (plist-get connection :file)))
      (let ((user (plist-get connection :user))
            (port (plist-get connection :port))
            (database (plist-get connection :database))
            (params (append (cl-loop for (key value) on (plist-get connection :params) by #'cddr
                                     collect (concat (url-hexify-string (substring (symbol-name key) 1))
                                                     "=" (url-hexify-string (format "%s" value))))
                            more)))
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
    (when-let* ((session (+my/database-session-buffer connection)))
      (setq-local sql-buffer (buffer-name session)))
    (when (and (bound-and-true-p lsp-mode) (fboundp 'lsp-workspace-command-execute))
      (ignore-errors (lsp-workspace-command-execute "switchConnections" (vector name))))
    (when (fboundp '+my/database-notice-update)
      (+my/database-notice-update))
    (force-mode-line-update)))

(defun +my/database-choose-connection ()
  "Choose the .sql buffer's connection among the project's (see .SQL FILES
in config/database.el)."
  (interactive)
  (let ((connection (+my/database-read-connection "Connection: ")))
    (+my/database-use connection)
    (message "This buffer's connection: %s" (plist-get connection :name))))

(defun +my/database-mode-line ()
  "The .sql buffer's connection, for its mode line (after the mode's name);
a spinner after it while a run goes on."
  (when +my/database-buffer-connection
    (concat " " (propertize +my/database-buffer-connection 'face 'font-lock-constant-face
                            'help-echo "Its database connection (SPC m c changes it)")
            ;; A space after it: never last (config/database/running.el).
            (and (process-live-p (bound-and-true-p +my/database--run))
                 (concat " " (propertize (+my/database-spinner) 'help-echo "A query runs (C-c C-k cancels)") " ")))))

(defun +my/database-sql-mode-h ()
  "A .sql buffer: its connection on its mode line; the project's only one
used at once (its SQL coloured as its backend's)."
  (setq-local mode-line-process '(:eval (+my/database-mode-line)))
  ;; Its notice: its connection, or what it lacks (config/database/
  ;; notices.el); the project's only connection taken first.
  (if (fboundp '+my/database-notice-update)
      (+my/database-notice-update)
    (unless +my/database-buffer-connection
      (when-let* ((connections (ignore-errors (+my/database-list)))
                  ((null (cdr connections))))
        (+my/database-use (car connections))))))

(add-hook 'sql-mode-hook #'+my/database-sql-mode-h)

;; ====== A NEW ONE ======

(defun +my/database--append (file connection)
  "CONNECTION (a plist) added to FILE's list (made if there's none), its
comments and layout kept. A user error if FILE holds something else."
  (let ((text (prin1-to-string connection)))
    (with-temp-buffer
      (when (file-exists-p file)
        (insert-file-contents file))
      (with-syntax-table emacs-lisp-mode-syntax-table
        (goto-char (point-min))
        (let ((parse-sexp-ignore-comments t)
              (data (condition-case nil (list (read (current-buffer))) (end-of-file nil))))
          (cond
           ((null data)                   ; empty, or comments alone
            (goto-char (point-max))
            (unless (bolp) (insert "\n"))
            (when (= (point) (point-min))
              (insert ";; This project's database connections (docs/database.md). Safe to commit:\n"
                      ";; no passwords here, they're in the keyring.\n"))
            (insert "(" text ")\n"))
           ((null (car data))             ; nil, or ()
            (let ((end (point)))
              (delete-region (scan-sexps end -1) end)
              (insert "(" text ")")))
           ((proper-list-p (car data))
            (backward-char 1)             ; before its )
            (insert "\n " text))
           (t (user-error "%s isn't a list of connections: not changed" (abbreviate-file-name file))))))
      (write-region nil nil file nil 'silent))))

(defun +my/database-new-connection ()
  "Add a connection to the project's .databases.eld (made if there's none),
asked for: its name, backend, host, port, database and user, or a SQLite
file; its password (if any) saved in the keyring, never in the file."
  (interactive)
  (let* ((root (or (+my/database-root) (user-error "Not in a project")))
         (file (expand-file-name +my/database-connections-file root))
         (names (mapcar (lambda (c) (plist-get c :name)) (+my/database-file-connections root)))
         (name (string-trim (read-string "Connection's name: ")))
         (_ (cond ((string-empty-p name) (user-error "A connection needs a name"))
                  ((member name names) (user-error "The project has a connection %s already" name))))
         (backend (intern (completing-read "Database: " (mapcar #'symbol-name +my/database-backends) nil t)))
         (connection
          (if (eq backend 'sqlite)
              (list :name name :backend backend
                    :file (file-relative-name (read-file-name "SQLite file: " root) root))
            (let* ((host (read-string "Host (localhost): " nil nil "localhost"))
                   (port (read-number "Port: " (if (eq backend 'postgres) 5432 3306)))
                   (database (read-string "Database: "))
                   (user (read-string "User: ")))
              (append (list :name name :backend backend :host host :port port)
                      (and (not (string-empty-p database)) (list :database database))
                      (and (not (string-empty-p user)) (list :user user)))))))
    (+my/database--append file connection)
    (when-let* ((user (plist-get connection :user))
                (password (+my/keyring-read-secret (format "%s's password (none: RET): " user) t))
                ((not (string-empty-p password))))
      (+my/keyring-save :host (plist-get connection :host) :user user
                        :port (plist-get connection :port) :secret password))
    (when (fboundp '+my/database-notices-update)
      (+my/database-notices-update root))
    (when (fboundp '+my/database-explorer-update)
      (+my/database-explorer-update root))
    (message "%s added to %s" name (abbreviate-file-name file))))
