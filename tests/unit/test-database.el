;;; tests/unit/test-database.el -*- lexical-binding: t; -*-
;; config/database.el: the statement at point; a project's connections as
;; usql's URLs, never with a password; a .sql buffer's connection (the
;; project's only one, chosen, on its mode line, its SQL coloured as its
;; backend's); a usql session per connection (sql-interactive-mode, over a
;; pipe), a statement or the buffer sent to it as its input; the console
;; key; nothing loaded at startup. Sessions run a stand-in usql (its
;; arguments and input recorded), and the real one on a SQLite file when
;; it's installed.

(+test-load "config/emacs" "config/lsp/sql" "config/database")

;; ====== HELPERS ======

(defun +test-database--project (contents)
  "A project folder whose .databases.eld holds CONTENTS (a string; nil:
none); its path (a directory name)."
  (let ((root (file-name-as-directory (make-temp-file (+test-tmp-file "database/project-") t))))
    (when contents
      (with-temp-file (expand-file-name ".databases.eld" root) (insert contents)))
    root))

(defconst +test-database--three
  "((:name \"dev\" :backend postgres :host \"localhost\" :port 5432
   :database \"app\" :user \"app\" :params (:sslmode \"disable\"))
  (:name \"shop\" :backend mysql :host \"db.example.com\" :port \"3307\"
   :database \"shop\" :user \"me\")
  (:name \"local\" :backend sqlite :file \"db/app.sqlite\"))"
  "A .databases.eld with one connection of each backend.")

(defmacro +test-database--in (root &rest body)
  "BODY in a .sql buffer of ROOT's (visiting ROOT/q.sql, not saved)."
  (declare (indent 1))
  `(with-temp-buffer
     (setq default-directory ,root
           buffer-file-name (expand-file-name "q.sql" ,root))
     (sql-mode)
     ,@body))

(defun +test-database--statements (text)
  "TEXT's statements, as strings."
  (with-temp-buffer
    (insert text)
    (mapcar (lambda (s) (buffer-substring-no-properties (car s) (cdr s)))
            (+my/database-statements))))

(defun +test-database--at (text)
  "The statement at | in TEXT (| taken out), as a string."
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (search-forward "|")
    (delete-char -1)
    (when-let* ((s (+my/database-statement-at)))
      (buffer-substring-no-properties (car s) (cdr s)))))

(defun +test-database--fake-usql ()
  "A stand-in usql: it writes its arguments to args.txt beside it, then
copies its input to input.txt and echoes each line; its path."
  (let* ((dir (make-temp-file (+test-tmp-file "database/bin-") t))
         (program (expand-file-name "usql" dir)))
    (with-temp-file program
      (insert "#!/bin/sh\n"
              "dir=$(dirname \"$0\")\n"
              "printf '%s\\n' \"$@\" > \"$dir/args.txt\"\n"
              "printf '%s\\n' \"TERM=$TERM\" > \"$dir/env.txt\"\n"
              "while IFS= read -r line; do printf '%s\\n' \"$line\" >> \"$dir/input.txt\"; echo \"got: $line\"; done\n"))
    (set-file-modes program #o755)
    program))

(defun +test-database--file (program name)
  "The lines of NAME (args.txt, input.txt) beside PROGRAM, the stand-in."
  (let ((file (expand-file-name name (file-name-directory program))))
    (when (file-exists-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (split-string (buffer-string) "\n" t)))))

(defun +test-database--wait (predicate &optional seconds)
  "Wait up to SECONDS (5) for PREDICATE, processes' output read meanwhile."
  (let ((end (+ (float-time) (or seconds 5))))
    (while (and (not (funcall predicate)) (< (float-time) end))
      (accept-process-output nil 0.05))
    (funcall predicate)))

(defun +test-database--kill-sessions ()
  "Kill every session buffer (their processes too)."
  (dolist (buffer (buffer-list))
    (when (string-prefix-p "*usql: " (buffer-name buffer))
      (let ((kill-buffer-query-functions nil))
        (kill-buffer buffer)))))

;; ====== THE STATEMENT AT POINT ======

(ert-deftest database/statements-end-with-semicolons ()
  "Statements end with their ;, from their first word; comments and blank
lines between them aren't part of them; the last may have none."
  (should (equal (+test-database--statements
                  "-- the users\nselect * from users;\n\n/* two */ select 1\n  from b ;\nselect 3")
                 '("select * from users;" "select 1\n  from b ;" "select 3"))))

(ert-deftest database/semicolons-in-strings-comments-bodies ()
  "A ; in a string (its '' kept), a quoted name, a comment or a $$ body
doesn't end a statement; $1 is a parameter, not a quote."
  (should (equal (+test-database--statements
                  "select 'a;b', 'it''s;', \"x;y\", `m;n` from t; -- c;d\nselect 2;")
                 '("select 'a;b', 'it''s;', \"x;y\", `m;n` from t;" "select 2;")))
  (should (equal (+test-database--statements
                  "select 1 /* ; */ + 2;\ncreate function f() returns int as $$ begin; return 1; end $$ language plpgsql;\nselect $1;")
                 '("select 1 /* ; */ + 2;"
                   "create function f() returns int as $$ begin; return 1; end $$ language plpgsql;"
                   "select $1;")))
  (should (equal (+test-database--statements "do $body$ begin; end $body$;\nselect 1;")
                 '("do $body$ begin; end $body$;" "select 1;"))))

(ert-deftest database/backslash-commands-their-own-line ()
  "A line starting with \\ (psql's commands) is a statement of its own."
  (should (equal (+test-database--statements "\\dt\nselect 1;\n  \\d users  \nselect 2;")
                 '("\\dt" "select 1;" "\\d users" "select 2;"))))

(ert-deftest database/unclosed-string-to-the-end ()
  "A string never closed runs to the buffer's end: one statement, no
error."
  (should (equal (+test-database--statements "select 'abc;\nselect 2;")
                 '("select 'abc;\nselect 2;"))))

(ert-deftest database/statement-at-point ()
  "The one point is in; just after its ;, that one; between two on its own
line, the next; after the last, the last."
  (should (equal (+test-database--at "select 1;\nselect |2;\nselect 3;") "select 2;"))
  (should (equal (+test-database--at "select 1;|\nselect 2;") "select 1;"))
  (should (equal (+test-database--at "select 1;\n|\nselect 2;") "select 2;"))
  (should (equal (+test-database--at "select 1;\nselect 2;\n\n|") "select 2;"))
  (should (equal (+test-database--at "|  select 1;") "select 1;"))
  (should-not (+test-database--at "-- nothing|\n")))

;; ====== CONNECTIONS ======

(ert-deftest database/connections-the-projects ()
  "A project's connections: its .databases.eld's, found from a folder
under it; none outside one."
  (let* ((root (+test-database--project +test-database--three))
         (sub (expand-file-name "src/" root)))
    (make-directory sub t)
    (should (equal (+my/database-root sub) root))
    (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-connections root))
                   '("dev" "shop" "local")))
    (should (equal (plist-get (+my/database-find "shop" root) :database) "shop"))
    (cl-letf (((symbol-function 'doom-project-root) #'ignore))
      (should-not (+my/database-root (+test-database--project nil))))))

(ert-deftest database/urls-without-passwords ()
  "Each backend as usql's URL: user, host, port, database and the
driver's parameters escaped; SQLite's file under the root; never a
password, even one in the file (left out, said)."
  (let* ((root (+test-database--project
                (concat "((:name \"p\" :backend postgres :host \"db\" :port 5432 :database \"my app\""
                        " :user \"a@b\" :password \"secret\" :params (:sslmode \"verify-full\" :application_name \"x y\"))"
                        " (:name \"m\" :backend mysql :port \"3307\" :database \"shop\" :user \"me\")"
                        " (:name \"s\" :backend sqlite :file \"db/app.sqlite\"))")))
         (connections (let ((inhibit-message t))
                        (cl-letf (((symbol-function 'display-warning) #'ignore))
                          (+my/database-connections root)))))
    (should (equal (mapcar (lambda (c) (+my/database-url c root)) connections)
                   (list "postgres://a%40b@db:5432/my%20app?sslmode=verify-full&application_name=x%20y"
                         "mysql://me@localhost:3307/shop"
                         (concat "sqlite:" root "db/app.sqlite"))))
    (should-not (seq-some (lambda (c) (string-search "secret" (+my/database-url c root))) connections))))

(ert-deftest database/read-connection-only-one-not-asked ()
  "The project's only connection: it, nothing asked; several: asked; none:
said."
  (let ((one (+test-database--project "((:name \"only\" :backend sqlite :file \"a.db\"))"))
        (three (+test-database--project +test-database--three)))
    (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) (error "Asked"))))
      (should (equal (plist-get (+my/database-read-connection "? " one) :name) "only")))
    (cl-letf (((symbol-function 'completing-read)
               (lambda (_prompt names &rest _) (should (equal names '("dev" "shop" "local"))) "shop")))
      (should (equal (plist-get (+my/database-read-connection "? " three) :name) "shop")))
    (should-error (+my/database-read-connection "? " (+test-database--project nil)) :type 'user-error)))

;; ====== A .SQL BUFFER'S CONNECTION ======

(ert-deftest database/sql-buffer-uses-the-only-one ()
  "A .sql buffer in a project with one connection uses it at once: on its
mode line, its SQL coloured as its backend's."
  (let ((root (+test-database--project "((:name \"local\" :backend sqlite :file \"a.db\"))")))
    (+test-database--in root
      (should (equal +my/database-buffer-connection "local"))
      (should (eq sql-product 'sqlite))
      (should (equal mode-line-process '(:eval (+my/database-mode-line))))
      (should (equal (substring-no-properties (+my/database-mode-line)) " local")))))

(ert-deftest database/sql-buffer-asks-then-keeps ()
  "Several connections: none until needed, then asked once and kept; SPC m
c changes it (its colouring follows); kept when the buffer is reverted."
  (let ((root (+test-database--project +test-database--three))
        (asked 0))
    (+test-database--in root
      (should-not +my/database-buffer-connection)
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) (cl-incf asked) "dev")))
        (should (equal (plist-get (+my/database-connection) :name) "dev"))
        (should (equal (plist-get (+my/database-connection) :name) "dev"))
        (should (= asked 1))
        (should (eq sql-product 'postgres)))
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "shop")))
        (+my/database-choose-connection))
      (should (equal +my/database-buffer-connection "shop"))
      (should (eq sql-product 'mysql))
      (should (get '+my/database-buffer-connection 'permanent-local)))))

;; ====== SESSIONS ======

(ert-deftest database/session-runs-usql-over-a-pipe ()
  "A connection's session: usql on its URL, its pager off, over a pipe;
sql-interactive-mode, its product usql, its connection's name; one per
connection (asked again: the same); a buffer named after it and its
project; its history in Doom's cache."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project +test-database--three))
         (connection (+my/database-find "dev" root)))
    (unwind-protect
        (let ((session (+my/database-session connection root)))
          (should (equal (buffer-name session)
                         (format "*usql: dev (%s)*" (file-name-nondirectory (directory-file-name root)))))
          (should (eq (+my/database-session connection root) session))
          (with-current-buffer session
            (should (derived-mode-p 'sql-interactive-mode))
            (should (eq sql-product 'usql))
            (should (equal sql-connection "dev"))
            (should-not (process-tty-name (get-buffer-process session)))
            (should (string-prefix-p (expand-file-name "database/history/" doom-cache-dir)
                                     sql-input-ring-file-name)))
          (should (+test-database--wait
                   (lambda () (+test-database--file +my/database-usql "args.txt"))))
          (should (equal (+test-database--file +my/database-usql "args.txt")
                         '("-P" "pager=off" "postgres://app@localhost:5432/app?sslmode=disable")))
          (should (equal (+test-database--file +my/database-usql "env.txt") '("TERM=dumb"))))
      (+test-database--kill-sessions))))

(ert-deftest database/no-usql-said ()
  "Without usql: said, what installs it."
  (let ((+my/database-usql "no-such-usql-here")
        (root (+test-database--project +test-database--three)))
    (should-error (+my/database-session (+my/database-find "dev" root) root) :type 'user-error)))

(ert-deftest database/send-the-statement-as-input ()
  "SPC m s: the statement at point goes to the session as its input (a ;
added if it has none), shown there and in its history; the region if
active; the buffer with SPC m b."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project "((:name \"local\" :backend sqlite :file \"a.db\"))")))
    (unwind-protect
        (+test-database--in root
          (insert "select 1;\nselect 2\n")
          (goto-char (point-min))
          (cl-letf (((symbol-function 'display-buffer) #'ignore))
            (+my/database-send-statement)
            (goto-char (point-max))
            (+my/database-send-statement)
            (+my/database-send-buffer))
          (should (+test-database--wait
                   (lambda () (= (length (+test-database--file +my/database-usql "input.txt")) 4))))
          (should (equal (+test-database--file +my/database-usql "input.txt")
                         '("select 1;" "select 2;" "select 1;" "select 2;")))
          (with-current-buffer sql-buffer
            (should (equal (ring-ref comint-input-ring 0) "select 1;\nselect 2;"))
            (should (string-search "got: select 2;" (buffer-string)))))
      (+test-database--kill-sessions))))

(ert-deftest database/terminated ()
  "A ; added unless there's one, or it's a \\ command."
  (should (equal (+my/database--terminated "select 1 \n") "select 1;"))
  (should (equal (+my/database--terminated "select 1;") "select 1;"))
  (should (equal (+my/database--terminated "select 1;\n\\dt") "select 1;\n\\dt")))

(ert-deftest database/what-was-typed-kept ()
  "What was being typed in the session stays after what's sent."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project +test-database--three))
         (session (+my/database-session (+my/database-find "dev" root) root)))
    (unwind-protect
        (with-current-buffer session
          (goto-char (point-max))
          (insert "select hal")
          (+my/database-session-input session "select 9;")
          (should (equal (buffer-substring (process-mark (get-buffer-process session)) (point-max))
                         "select hal")))
      (+test-database--kill-sessions))))

(ert-deftest database/real-usql-on-sqlite ()
  "The real usql (when installed) on a SQLite file: a statement sent runs,
its rows shown."
  (skip-unless (executable-find "usql"))
  (let* ((root (+test-database--project "((:name \"local\" :backend sqlite :file \"a.db\"))")))
    (unwind-protect
        (+test-database--in root
          (insert "create table t (id integer, name text);\ninsert into t values (1, 'ada');\nselect name from t;\n")
          (cl-letf (((symbol-function 'display-buffer) #'ignore))
            (+my/database-send-buffer))
          (should (+test-database--wait
                   (lambda () (with-current-buffer sql-buffer (string-search "(1 row)" (buffer-string))))
                   15))
          (with-current-buffer sql-buffer
            (should (string-search " ada" (buffer-string)))))
      (+test-database--kill-sessions))))

;; ====== THE CONSOLE ======

(ert-deftest database/console-key-and-pane ()
  "SPC o q opens a session; a database's session is a tiling application
\(a new pane)."
  (should (eq (lookup-key doom-leader-map "oq") #'+my/database-console))
  (+test-load "config/tiling")
  (should (equal (assq 'database +my/tiling-known-apps) '(database sql-interactive-mode))))

(ert-deftest database/sql-mode-keys ()
  "In a .sql buffer: sql.el's send keys send to the connection's session;
SPC m c / s / b / o."
  (require 'sql)
  (cl-flet ((command (keys)
              (let ((command (lookup-key sql-mode-map (kbd keys))))
                (or (command-remapping command nil (list sql-mode-map)) command))))
    (should (eq (command "C-c C-c") #'+my/database-send-statement))
    (should (eq (command "C-c C-s") #'+my/database-send-statement))
    (should (eq (command "C-c C-b") #'+my/database-send-buffer))
    (should (eq (command "C-c C-r") #'+my/database-send-region))
    (should (eq (command "C-c C-z") #'+my/database-session-show))))

(ert-deftest database/usql-a-product ()
  "usql is one of sql.el's products, once."
  (require 'sql)
  (should (assq 'usql sql-product-alist))
  (should (= (seq-count (lambda (p) (eq (car p) 'usql)) sql-product-alist) 1)))
