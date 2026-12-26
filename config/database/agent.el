;;; $DOOMDIR/config/database/agent.el -*- lexical-binding: t; -*-
;; The agent's way to the project's databases: cmd/database, answered here,
;; read only by the database; the agent told the connections' names (see
;; THE AGENT in config/database.el). Loaded from config/database.el.

;; ====== ITS CONNECTIONS ======

(defun +my/database-agent-connections (&optional root)
  "ROOT's (the current project's) connections the agent may use: all but
those with :agent nil."
  (seq-filter #'+my/database-agent-p (+my/database-list root)))

(defun +my/database--agent-params (connection)
  "CONNECTION's :params as usql's URL takes them (KEY=VALUE strings)."
  (cl-loop for (key value) on (plist-get connection :params) by #'cddr
           collect (concat (url-hexify-string (substring (symbol-name key) 1))
                           "=" (url-hexify-string (format "%s" value)))))

(defun +my/database-agent-url (connection)
  "CONNECTION's usql URL for the agent: read only by the database, a
statement's time limited (`+my/database-read-only-url')."
  (+my/database-read-only-url connection +my/database-agent-statement-seconds))

(defun +my/database-read-only-url (connection seconds)
  "CONNECTION's usql URL read only by the database, a statement's time
limited to SECONDS: PostgreSQL's default_transaction_read_only and
statement_timeout, MySQL's transaction_read_only and max_execution_time
\(sent as the session's), SQLite's file opened read only and query_only.
The agent's, the explorer's (config/database/explorer.el). Never a
password."
  (let ((timeout (* 1000 seconds)))
    (pcase (plist-get connection :backend)
      ('sqlite
       ;; A file: URI: a plain path's ?mode=ro is ignored (checked: an
       ;; INSERT went through). mode=ro is that file's alone: query_only keeps
       ;; the statement from writing another (VACUUM INTO, one attached).
       ;; Each SQLite driver has its own name for it and ignores the other's,
       ;; silently: _query_only is the releases' usql's (sqlite3), _pragma
       ;; that of a usql with moderncsqlite.
       (concat "sqlite:file:"
               (replace-regexp-in-string "[%?# ]" (lambda (c) (format "%%%02X" (string-to-char c)))
                                         (expand-file-name (plist-get connection :file)))
               "?mode=ro&_query_only=1&_pragma=query_only(1)"))
      (backend
       (let* ((url (+my/database-url (plist-put (copy-sequence connection) :params nil)))
              (params (append (+my/database--agent-params connection)
                              (if (eq backend 'postgres)
                                  (list "default_transaction_read_only=on" (format "statement_timeout=%d" timeout))
                                (list "transaction_read_only=1" (format "max_execution_time=%d" timeout))))))
         (concat url "?" (string-join params "&")))))))

;; ====== WHAT IT MAY RUN ======

(defun +my/database-agent-check-sql (sql)
  "SQL, the agent's, checked: one statement, as usql reads it. A ; only at
its end and no \\ at all, whatever the quotes: one statement can't turn the
read only default off and write after it, nor run usql's commands (\\!
runs a shell command). A user error saying why if it isn't; SQL with its
; at the end, else."
  (let ((text (string-trim (or sql ""))))
    (cond
     ((string-empty-p text) (user-error "No SQL given"))
     ((string-search "\\" text)
      (user-error "Refused: no \\ in the SQL (usql commands); tables and describe list and show the tables"))
     ((string-search ";" (string-trim-right text ";[ \t\n]*"))
      (user-error "Refused: one statement at a time (a ; only at its end, none in strings or comments)"))
     (t (let ((text (string-trim-right text "[; \t\n]+")))
          ;; After a -- comment, the ; on a line of its own.
          (concat text (if (string-search "--" (car (last (split-string text "\n")))) "\n;" ";")))))))

(defun +my/database-agent-check-table (table)
  "TABLE, a table's name to describe: letters, digits, _, $, . (a schema),
or quoted with \" (no \" inside); a user error if not."
  (unless (and (stringp table)
               (string-match-p "\\`\\(?:[[:alnum:]_$]+\\|\"[^\"\\\n;]+\"\\)\\(?:\\.\\(?:[[:alnum:]_$]+\\|\"[^\"\\\n;]+\"\\)\\)?\\'" table))
    (user-error "Refused: %S isn't a table's name" table))
  table)

;; ====== THE REQUEST ======

;; cmd/database writes a folder: request (its lines: the operation, the
;; connection's name, the most rows, show, its folder, the agent's
;; session, refresh), sql (the statement), and asks Emacs (emacsclient --eval
;; "(+my/database-agent-request DIR)", nothing quoted but the folder).
;; Emacs answers at once, the work going on: a usql of its own, Emacs never
;; waiting; once done it writes out (the reply: CSV), err (what to say),
;; show.json (for --show: a table for the agent's canvas), then status (its
;; exit status, last: cmd/database waits for it).

(defun +my/database--agent-read (file)
  "FILE's text, or nil."
  (when (file-readable-p file)
    (with-temp-buffer
      (let ((coding-system-for-read 'utf-8))
        (insert-file-contents file))
      (buffer-string))))

(defun +my/database--agent-write (dir name text)
  "TEXT written to NAME in DIR (UTF-8)."
  (let ((coding-system-for-write 'utf-8))
    (write-region (or text "") nil (expand-file-name name dir) nil 'silent)))

(defun +my/database--agent-done (dir status &optional out err show)
  "The request in DIR answered: OUT, ERR (scrubbed of passwords), SHOW,
then STATUS (last: cmd/database waits for it)."
  (+my/database--agent-write dir "out" out)
  (+my/database--agent-write dir "err" (and err (+my/database--scrub err)))
  (when show (+my/database--agent-write dir "show.json" show))
  (+my/database--agent-write dir "status.tmp" (number-to-string status))
  (rename-file (expand-file-name "status.tmp" dir) (expand-file-name "status" dir) t))

(defun +my/database--scrub (text)
  "TEXT without what could be a password: a URL's user:PASSWORD@, a
password=..., pwd=..."
  (let ((text (replace-regexp-in-string "\\(://[^:/@ \n]+:\\)[^@ \n]+@" "\\1***@" text)))
    (replace-regexp-in-string "\\(\\(?:password\\|passwd\\|pwd\\)[=:] *\\)[^ &;\n]+" "\\1***" text t)))

(defun +my/database-agent-request (dir)
  "cmd/database's request in DIR (see THE REQUEST above): started, its
answer written there once done. Returns at once."
  (let* ((lines (split-string (or (+my/database--agent-read (expand-file-name "request" dir)) "") "\n"))
         (op (nth 0 lines))
         (name (nth 1 lines))
         (max (string-to-number (or (nth 2 lines) "")))
         (show (equal (nth 3 lines) "show"))
         (cwd (file-name-as-directory (or (nth 4 lines) default-directory)))
         (refresh (equal (nth 6 lines) "refresh"))
         (sql (+my/database--agent-read (expand-file-name "sql" dir))))
    (condition-case err
        (let* ((default-directory cwd)
               (connections (+my/database-agent-connections cwd)))
          (pcase op
            ("connections"
             (+my/database--agent-done
              dir 0
              (concat
               (+my/database-results-csv
               (list :columns '("name" "backend" "access")
                     :rows (mapcar (lambda (c)
                                     (list (plist-get c :name) (symbol-name (plist-get c :backend))
                                           (if (+my/database-agent-write-p c)
                                               "read only; changes with exec, each after the user confirms"
                                             "read only")))
                                   connections)))
               "\n")
              (and (null connections) "No connections here for you (.databases.eld at the project's root, :agent nil keeps one out)")))
            ("schema"
             (let ((connection (+my/database--agent-connection connections name)))
               (+my/database-schema
                connection
                (lambda (answer)
                  (if (plist-get answer :error)
                      (+my/database--agent-done dir 1 nil (plist-get answer :error))
                    (+my/database--agent-done dir 0 (plist-get answer :text))))
                refresh)))
            ("exec"
             (+my/database--agent-exec dir (+my/database--agent-connection connections name)
                                       (+my/database-agent-check-sql sql) (nth 5 lines) cwd))
            ((or "tables" "describe" "query")
             (let ((connection (+my/database--agent-connection connections name))
                   (statement (pcase op
                                ("tables" "\\dt")
                                ("describe" (concat "\\d " (+my/database-agent-check-table (string-trim (or sql "")))))
                                (_ (+my/database-agent-check-sql sql)))))
               (+my/database--agent-run dir connection statement
                                        (if (> max 0) max +my/database-agent-max-rows)
                                        (and show (equal op "query")))))
            (_ (+my/database--agent-done dir 2 nil (format "Unknown operation %S" op)))))
      (error (+my/database--agent-done dir 1 nil (error-message-string err))))
    t))

(defun +my/database--agent-connection (connections name)
  "The connection NAME among CONNECTIONS (the agent's); none given: the
only one. A user error saying which there are, else."
  (cond
   ((null connections)
    (user-error "No database connections here for you (cmd/database connections)"))
   ((and name (not (string-empty-p name)))
    (or (seq-find (lambda (c) (equal (plist-get c :name) name)) connections)
        (user-error "No connection %s here for you: %s" name
                    (mapconcat (lambda (c) (plist-get c :name)) connections ", "))))
   ((null (cdr connections)) (car connections))
   (t (user-error "Several connections: --connection NAME, one of %s"
                  (mapconcat (lambda (c) (plist-get c :name)) connections ", ")))))

;; ====== RUNNING IT ======

(defun +my/database--agent-run (dir connection statement max show)
  "Run STATEMENT on CONNECTION, read only, for the request in DIR: its
results as CSV (at most MAX rows each, said when cut), SHOW: a table for
the agent's canvas too."
  (+my/database--usql
   (+my/database-agent-url connection) statement
   (lambda (status out err)
     (if (eql status 0)
         (+my/database--agent-reply dir connection statement (+my/database--parse out) max show)
       (+my/database--agent-done
        dir 1 nil (+my/database--error-message (if (string-empty-p err) (format "usql failed (%s)" status) err)))))))

(defun +my/database--usql (url sql done &optional timeout)
  "Run SQL with usql on URL (JSON, stopping at an error), then call DONE
with its exit status, its output and its errors. Stopped after TIMEOUT
seconds (`+my/database-agent-timeout')."
  (let* ((timeout (or timeout +my/database-agent-timeout))
         (stdout (generate-new-buffer " *usql*"))
         (stderr (generate-new-buffer " *usql errors*"))
         (errors (make-pipe-process :name "usql-errors" :buffer stderr :noquery t :sentinel #'ignore))
         (process (make-process
                   :name "usql" :buffer stdout :noquery t :connection-type 'pipe :stderr errors :coding 'utf-8
                   :command (append (list +my/database-usql) (+my/database-usql-options)
                                    (list "-J" "-P" "pager=off" "-U" "on_error_stop=on" "-f" "-" url))
                   :sentinel
                   (lambda (process _event)
                     (unless (process-live-p process)
                       (while (and (process-live-p errors) (accept-process-output errors 0.05)))
                       (let ((out (with-current-buffer stdout (buffer-string)))
                             (err (with-current-buffer stderr (string-trim (buffer-string)))))
                         (kill-buffer stdout)
                         (kill-buffer stderr)
                         (delete-process errors)
                         (when (timerp (process-get process 'timer))
                           (cancel-timer (process-get process 'timer)))
                         (funcall done (if (process-get process 'timed-out) 124 (process-exit-status process))
                                  out
                                  (if (process-get process 'timed-out)
                                      (format "Stopped after %d seconds" timeout)
                                    err))))))))
    (process-put process 'timer
                 (run-at-time timeout nil
                              (lambda ()
                                (when (process-live-p process)
                                  (process-put process 'timed-out t)
                                  (interrupt-process process)))))
    (process-send-string process (concat sql "\n"))
    (process-send-eof process)
    process))

(defun +my/database--agent-reply (dir connection statement items max show)
  "The request in DIR answered with ITEMS (STATEMENT's results on
CONNECTION): each set of rows as CSV (MAX at most, said), blank lines
between; what the database said (UPDATE 2) as lines; SHOW: the last rows
for the agent's canvas."
  (let (blocks said last)
    (dolist (item items)
      (if (eq (car item) :message)
          (push (plist-get item :message) blocks)
        (let* ((rows (plist-get item :rows))
               (table (list :columns (mapcar (lambda (cell) (symbol-name (car cell))) (car rows))
                            :rows (mapcar (lambda (row) (mapcar #'cdr row)) (seq-take rows max)))))
          (setq last table)
          (when (> (length rows) max)
            (push (format "%d of %d rows shown: --max N for more" max (length rows)) said))
          (push (if rows (+my/database-results-csv table) "(no rows)") blocks))))
    (+my/database--agent-done
     dir 0 (concat (string-join (nreverse blocks) "\n\n") "\n")
     (and said (string-join (nreverse said) "\n"))
     (and show last
          (json-serialize
           (list :id "database-query" :type "table"
                 :title (format "%s: %s" (plist-get connection :name)
                                (truncate-string-to-width (car (split-string statement "\n")) 60 nil nil "…"))
                 :columns (vconcat (plist-get last :columns))
                 :rows (vconcat (mapcar (lambda (row) (vconcat (mapcar (lambda (v) (if (eq v :null) :null v)) row)))
                                        (plist-get last :rows)))))))))

;; ====== WHAT THE AGENT IS TOLD ======

(defun +my/database-agent-context ()
  "For a session in a project with connections the agent may use: their
names and cmd/database (never a credential); else nil."
  (let* ((cwd (if (fboundp 'agent-shell-cwd) (ignore-errors (agent-shell-cwd)) default-directory))
         (connections (ignore-errors (+my/database-agent-connections (or cwd default-directory)))))
    (when connections
      (format "This project's databases: %s. Reach them with %s: `schema [--connection NAME] [--refresh]` (every \
table's columns, keys and indexes, cached: read it before writing SQL), `connections`, `tables [--connection NAME]`, \
`describe [--connection NAME] TABLE`, `query [--connection NAME] [--max N] [--show] SQL` (or SQL on stdin), \
read only, one statement a run; CSV out, rows capped (said on stderr); --show also puts the rows on your canvas. \
You never need a password: don't look for one."
              (mapconcat (lambda (c)
                           (format "%s (%s%s)" (plist-get c :name) (plist-get c :backend)
                                   (if (+my/database-agent-write-p c) ", changes after the user confirms each" "")))
                         connections ", ")
              (abbreviate-file-name (expand-file-name "cmd/database" doom-user-dir))))))

(add-hook '+my/agent-shell-context-functions #'+my/database-agent-context t)
