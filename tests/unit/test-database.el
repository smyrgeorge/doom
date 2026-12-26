;;; tests/unit/test-database.el -*- lexical-binding: t; -*-
;; config/database.el: the statement at point; a project's connections as
;; usql's URLs, never with a password; a .sql buffer's connection (the
;; project's only one, chosen, on its mode line, its SQL coloured as its
;; backend's); a usql session per connection (sql-interactive-mode, over a
;; pipe), a statement or the buffer sent to it as its input; the console
;; key; nothing loaded at startup. Sessions run a stand-in usql (its
;; arguments and input recorded), and the real one on a SQLite file when
;; it's installed.

(+test-load "config/emacs" "config/banner" "config/lsp/sql" "config/agent-shell" "config/database"
            "config/notify")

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
    (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list root))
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
                          (+my/database-list root)))))
    (should (equal (mapcar #'+my/database-url connections)
                   (list "postgres://a%40b@db:5432/my%20app?sslmode=verify-full&application_name=x%20y"
                         "mysql://me@localhost:3307/shop"
                         (concat "sqlite:" root "db/app.sqlite"))))
    (should-not (seq-some (lambda (c) (string-search "secret" (+my/database-url c))) connections))))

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

(defmacro +test-database--warned (&rest body)
  "BODY with warnings noted in `warnings' (the latest first), not shown."
  (declare (indent 0))
  `(let ((warnings nil))
     (cl-letf (((symbol-function 'display-warning)
                (lambda (_type message &rest _) (push message warnings))))
       ,@body)))

(ert-deftest database/connections-as-read ()
  "The project's .databases.eld, as written: its project in :root, a
SQLite :file absolute under it; nothing said."
  (+test-database--warned
    (let* ((root (+test-database--project +test-database--three))
           (connections (+my/database-list root)))
      (should (equal (car connections)
                     `(:name "dev" :backend postgres :host "localhost" :port 5432 :database "app"
                       :user "app" :params (:sslmode "disable") :root ,root)))
      (should (equal (plist-get (nth 2 connections) :file) (expand-file-name "db/app.sqlite" root)))
      (should-not warnings))))

(ert-deftest database/what-cant-be-used-said ()
  "Not read, not a list, a connection without a name, another backend, a
SQLite one without its file, a name twice: left out, said; a :password
dropped, said (passwords go in the keyring)."
  (+test-database--warned
    (should-not (+my/database-list (+test-database--project "((:name \"x\"")))
    (should (string-search "not read" (car warnings)))
    (should-not (+my/database-list (+test-database--project "\"a string\"")))
    (should (string-search "not a list of connections" (car warnings)))
    (should-not (+my/database-list (+test-database--project ";; nothing yet\n")))
    (setq warnings nil)
    (let ((connections (+my/database-list
                        (+test-database--project
                         "((:backend postgres :host \"h\")
                           (:name \"ms\" :backend mssql)
                           (:name \"lite\" :backend sqlite)
                           (:name \"ok\" :backend postgres :host \"h\" :user \"u\" :password \"plain\")
                           (:name \"ok\" :backend sqlite :file \"a.db\"))"))))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) connections) '("ok")))
      (should-not (plist-member (car connections) :password))
      (should (= (length warnings) 5))
      (dolist (said '("without a :name" ":backend mssql isn't postgres, mysql or sqlite"
                      "lite: a SQLite connection without its :file"
                      "ok: its :password is left out: passwords go in the keyring" "ok: named twice"))
        (should (seq-find (lambda (w) (string-search said w)) warnings))))))

(ert-deftest database/read-again-when-changed ()
  "Read once (said once), then again only once the file changes."
  (+test-database--warned
    (let* ((root (+test-database--project "((:name \"a\" :backend sqlite :file \"a.db\" :password \"p\"))"))
           (file (expand-file-name ".databases.eld" root)))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list root)) '("a")))
      (+my/database-list root)
      (should (= (length warnings) 1))
      (with-temp-file file
        (insert "((:name \"a\" :backend sqlite :file \"a.db\") (:name \"b\" :backend sqlite :file \"b.db\"))"))
      (set-file-times file (time-add (current-time) 5))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list root)) '("a" "b")))
      (delete-file file)
      (should-not (+my/database-list root)))))

(ert-deftest database/global-ones-after-the-projects ()
  "config.el's connections every project has, after its own; one with a
name of the project's left out; without :root, a SQLite :file under ~.
Outside a project: the global ones."
  (+test-database--warned
    (let ((+my/database-connections
           '((:name "scratch" :backend sqlite :file "scratch.sqlite")
             (:name "dev" :backend postgres :host "elsewhere")))
          (root (+test-database--project +test-database--three)))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list root))
                     '("dev" "shop" "local" "scratch")))
      (should (equal (plist-get (+my/database-find "dev" root) :host) "localhost"))
      (let ((scratch (+my/database-find "scratch" root)))
        (should-not (plist-get scratch :root))
        (should (equal (plist-get scratch :file) (expand-file-name "~/scratch.sqlite"))))
      (cl-letf (((symbol-function 'doom-project-root) #'ignore))
        (let ((default-directory (+test-database--project nil)))
          (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list))
                         '("scratch" "dev")))))
      (should-not warnings))))

(ert-deftest database/the-agents-flags ()
  ":agent nil keeps a connection from the agent; :agent-write t lets it
change data (not with :agent nil); default: the agent's, read only."
  (should (+my/database-agent-p '(:name "a")))
  (should-not (+my/database-agent-p '(:name "prod" :agent nil)))
  (should-not (+my/database-agent-write-p '(:name "a")))
  (should (+my/database-agent-write-p '(:name "dev" :agent-write t)))
  (should-not (+my/database-agent-write-p '(:name "prod" :agent nil :agent-write t)))
  (+test-database--warned
    (let ((root (+test-database--project "((:name \"prod\" :backend sqlite :file \"p.db\" :agent nil)
                                          (:name \"dev\" :backend sqlite :file \"d.db\" :agent-write t))")))
      (should (equal (mapcar #'+my/database-agent-p (+my/database-list root)) '(nil t)))
      (should (equal (mapcar #'+my/database-agent-write-p (+my/database-list root)) '(nil t))))))

(defmacro +test-database--asked (answers &rest body)
  "BODY with the minibuffer answering ANSWERS in turn (strings; numbers
for `read-number'); the keyring a stand-in: `saved' its saves."
  (declare (indent 1))
  `(let ((answers ,answers) (saved nil))
     (cl-letf (((symbol-function 'read-string) (lambda (&rest _) (pop answers)))
               ((symbol-function 'completing-read) (lambda (&rest _) (pop answers)))
               ((symbol-function 'read-number) (lambda (&rest _) (pop answers)))
               ((symbol-function 'read-file-name) (lambda (&rest _) (pop answers)))
               ((symbol-function '+my/keyring-read-secret) (lambda (&rest _) (pop answers)))
               ((symbol-function '+my/keyring-save) (lambda (&rest args) (push args saved) t)))
       ,@body)))

(ert-deftest database/new-connection-added-password-in-the-keyring ()
  "M-x +my/database-new-connection: appended to the file, its comments
kept; its password saved in the keyring by host, user and port, never in
the file; read at once."
  (let* ((root (+test-database--project ";; ours\n((:name \"local\" :backend sqlite :file \"a.db\")) ; the list\n"))
         (file (expand-file-name ".databases.eld" root))
         (default-directory root))
    (+my/database-list root)
    (+test-database--asked '("dev" "postgres" "db.local" 5433 "app" "me" "s3cret")
      (+my/database-new-connection)
      (should (equal saved '((:host "db.local" :user "me" :port 5433 :secret "s3cret")))))
    (let ((text (with-temp-buffer (insert-file-contents file) (buffer-string))))
      (should (string-prefix-p ";; ours\n" text))
      (should (string-search "; the list" text))
      (should-not (string-search "s3cret" text)))
    (should (equal (+my/database-find "dev" root)
                   `(:name "dev" :backend postgres :host "db.local" :port 5433 :database "app"
                     :user "me" :root ,root)))))

(ert-deftest database/new-connection-file-made-sqlite ()
  "No file yet: made, with a line saying what it is; a SQLite file
relative to the root, nothing asked of the keyring; a name twice refused."
  (let* ((root (+test-database--project nil))
         (default-directory root))
    (cl-letf (((symbol-function 'doom-project-root) (lambda (&rest _) root)))
      (+test-database--asked (list "local" "sqlite" (expand-file-name "db/a.sqlite" root))
        (+my/database-new-connection)
        (should-not saved)))
    (should (equal (+my/database-find "local" root)
                   `(:name "local" :backend sqlite :file ,(expand-file-name "db/a.sqlite" root) :root ,root)))
    (should (string-search "db/a.sqlite\"" (with-temp-buffer (insert-file-contents (expand-file-name ".databases.eld" root))
                                                              (buffer-string))))
    (+test-database--asked '("local")
      (should-error (+my/database-new-connection) :type 'user-error))))

(ert-deftest database/new-connection-no-password-none-saved ()
  "An empty password: nothing saved in the keyring."
  (let* ((root (+test-database--project "()"))
         (default-directory root))
    (+test-database--asked '("dev" "mysql" "localhost" 3306 "" "root" "")
      (+my/database-new-connection)
      (should-not saved))
    (should (equal (+my/database-find "dev" root)
                   `(:name "dev" :backend mysql :host "localhost" :port 3306 :user "root" :root ,root)))))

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
        (let ((session (+my/database-session connection)))
          (should (equal (buffer-name session)
                         (format "*usql: dev (%s)*" (file-name-nondirectory (directory-file-name root)))))
          (should (eq (+my/database-session connection) session))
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
                         (append (+my/database-usql-options)
                                 (list "-P" "pager=off"
                                       (concat "postgres://app@localhost:5432/app?sslmode=disable&application_name="
                                               (buffer-local-value '+my/database--session-tag session))))))
          (should (equal (+test-database--file +my/database-usql "env.txt") '("TERM=dumb"))))
      (+test-database--kill-sessions))))

(ert-deftest database/no-usql-said ()
  "Without usql: said, what installs it."
  (let ((+my/database-usql "no-such-usql-here")
        (root (+test-database--project +test-database--three)))
    (should-error (+my/database-session (+my/database-find "dev" root)) :type 'user-error)))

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
            ;; Its echo after its line in input.txt (the stand-in's order):
            ;; read once it comes.
            (should (+test-database--wait (lambda () (string-search "got: select 2;" (buffer-string)))))))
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
         (session (+my/database-session (+my/database-find "dev" root))))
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

;; ====== PASSWORDS ======

(defun +test-database--stand-in (name secret)
  "A stand-in NAME (security, secret-tool) in a folder of its own: it
writes its arguments to NAME.args and its environment to NAME.env there,
and prints SECRET; the folder."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "database/keyring-") t)))
         (program (expand-file-name name dir)))
    (with-temp-file program
      (insert "#!/bin/sh\n"
              "printf '%s\\n' \"$@\" > \"$(dirname \"$0\")/" name ".args\"\n"
              "env > \"$(dirname \"$0\")/" name ".env\"\n"
              "printf '%s\\n' " (shell-quote-argument secret) "\n"))
    (set-file-modes program #o755)
    dir))

(defun +test-database--password-command (input &rest env)
  "Run the password command with INPUT on its stdin and ENV (VAR=value)
added: (STATUS . STDOUT)."
  (with-temp-buffer
    (let* ((process-environment (append env process-environment))
           (status (with-temp-buffer
                     (insert input)
                     (call-process-region (point-min) (point-max) +my/database-password-command
                                          nil (list (get-buffer-create " *pw-out*") nil) nil))))
      (prog1 (cons status (with-current-buffer " *pw-out*" (buffer-string)))
        (kill-buffer " *pw-out*")))))

(defun +test-database--lines (dir name)
  "The lines of DIR's NAME, or nil."
  (let ((file (expand-file-name name dir)))
    (and (file-exists-p file)
         (with-temp-buffer (insert-file-contents file) (split-string (buffer-string) "\n" t)))))

(ert-deftest database/password-command-macos-keychain ()
  "macOS: usql's lines in (protocol, host, port, database, username), the
Keychain's internet password for that host, user and port out; the secret
in no argument nor environment; no port given, any port's."
  (let ((dir (+test-database--stand-in "security" "s3cret")))
    (should (equal (+test-database--password-command
                    "protocol=postgres\nhost=db.example.com\nport=5433\ndatabase=app\nusername=me\n"
                    "DATABASE_OS=Darwin" (concat "DATABASE_SECURITY=" dir "security"))
                   '(0 . "s3cret\n")))
    (should (equal (+test-database--lines dir "security.args")
                   '("find-internet-password" "-s" "db.example.com" "-a" "me" "-P" "5433" "-w")))
    (should-not (seq-some (lambda (line) (string-search "s3cret" line))
                          (+test-database--lines dir "security.env")))
    (+test-database--password-command "host=db\nusername=me" "DATABASE_OS=Darwin"
                                      (concat "DATABASE_SECURITY=" dir "security"))
    (should (equal (+test-database--lines dir "security.args")
                   '("find-internet-password" "-s" "db" "-a" "me" "-w")))))

(ert-deftest database/password-command-linux-secret-service ()
  "Linux: secret-tool lookup by the item's host, user and port attributes
\(the keyring module's)."
  (let ((dir (+test-database--stand-in "secret-tool" "s3cret")))
    (should (equal (+test-database--password-command
                    "protocol=mysql\nhost=db\nport=3306\ndatabase=shop\nusername=me\n"
                    "DATABASE_OS=Linux" (concat "PATH=" dir ":" (getenv "PATH")))
                   '(0 . "s3cret\n")))
    (should (equal (+test-database--lines dir "secret-tool.args")
                   '("lookup" "host" "db" "user" "me" "port" "3306")))))

(ert-deftest database/password-command-no-user-nothing ()
  "No host or user: nothing asked of the keyring, nothing printed, status 1
\(usql connects without a password)."
  (let ((dir (+test-database--stand-in "security" "s3cret")))
    (should (equal (+test-database--password-command "protocol=postgres\nhost=db\n"
                                                      "DATABASE_OS=Darwin" (concat "DATABASE_SECURITY=" dir "security"))
                   '(1 . "")))
    (should-not (file-exists-p (expand-file-name "security.args" dir)))))

(ert-deftest database/usql-given-the-password-command ()
  "A session's usql gets the password command (-U password_command=, its
path quoted for the shell), never a password: the command is executable."
  (should (file-executable-p +my/database-password-command))
  (let ((+my/database-password-command "/a b/password-command"))
    (should (equal (+my/database-usql-options) '("-U" "password_command=/a\\ b/password-command"))))
  (let ((root (+test-database--project +test-database--three)))
    (should (equal (seq-take (+my/database--session-args (+my/database-find "dev" root)) 2)
                   (list "-U" (concat "password_command=" (shell-quote-argument +my/database-password-command)))))))

(ert-deftest database/set-and-forget-a-password ()
  "M-x +my/database-set-password: asked twice (confirm), saved in the
keyring by the connection's host, user and port; forgotten: deleted. A
SQLite file has none; nor a connection without a :user."
  (let ((root (+test-database--project +test-database--three))
        saved deleted asked)
    (cl-letf (((symbol-function '+my/keyring-read-secret)
               (lambda (prompt &optional confirm) (push (list prompt confirm) asked) "pw"))
              ((symbol-function '+my/keyring-save) (lambda (&rest args) (push args saved) t))
              ((symbol-function '+my/keyring-delete) (lambda (&rest args) (push args deleted) t)))
      (+my/database-set-password (+my/database-find "shop" root))
      (should (equal saved '((:secret "pw" :host "db.example.com" :user "me" :port "3307"))))
      (should (equal (cadr (car asked)) t))
      (+my/database-forget-password (+my/database-find "dev" root))
      (should (equal deleted '((:host "localhost" :user "app" :port 5432))))
      (should-error (+my/database-set-password (+my/database-find "local" root)) :type 'user-error)
      (should-error (+my/database-set-password '(:name "x" :backend postgres :host "h")) :type 'user-error))))

;; ====== CANCELLING A SESSION'S QUERY ======

(ert-deftest database/session-named-on-the-server ()
  "Each session's connection named on the server by a tag of its own:
PostgreSQL's application_name, MySQL's program_name connection attribute;
SQLite's not."
  (let* ((root (+test-database--project +test-database--three))
         (a (+my/database--session-tag))
         (b (+my/database--session-tag)))
    (should (string-match-p (format "\\`doom-usql-%d-[0-9]+\\'" (emacs-pid)) a))
    (should-not (equal a b))
    (should (equal (car (last (+my/database--session-args (+my/database-find "dev" root) "doom-usql-1-2")))
                   "postgres://app@localhost:5432/app?sslmode=disable&application_name=doom-usql-1-2"))
    (should (equal (car (last (+my/database--session-args (+my/database-find "shop" root) "doom-usql-1-2")))
                   "mysql://me@db.example.com:3307/shop?connectionAttributes=program_name:doom-usql-1-2"))
    (should (equal (car (last (+my/database--session-args (+my/database-find "local" root) "doom-usql-1-2")))
                   (concat "sqlite:" root "db/app.sqlite")))
    (should (string-search "application_name = 'doom-usql-1-2'"
                           (+my/database--cancel-sql (+my/database-find "dev" root) "doom-usql-1-2")))
    (should (string-search "attr_value = 'doom-usql-1-2'"
                           (+my/database--cancel-sql (+my/database-find "shop" root) "doom-usql-1-2")))
    (should-not (+my/database--cancel-sql (+my/database-find "local" root) "doom-usql-1-2"))))

(defmacro +test-database--interrupting (answers &rest body)
  "BODY with usql's runs stood in for: each answered by the next of
ANSWERS (OUTPUT strings, status 0), `ran' their URL and SQL (the latest
first); `interrupted' how many times usql was interrupted."
  (declare (indent 1))
  `(let ((answers ,answers) (ran nil) (interrupted 0) (inhibit-message t))
     (cl-letf (((symbol-function '+my/database--usql)
                (lambda (url sql done) (push (list url sql) ran) (funcall done 0 (pop answers) "")))
               ((symbol-function 'comint-interrupt-subjob) (lambda () (interactive) (cl-incf interrupted))))
       ,@body)))

(ert-deftest database/session-interrupt-cancels-on-the-server ()
  "C-c C-c in a session: what runs under its tag cancelled on the server
\(PostgreSQL: pg_cancel_backend; MySQL: its ids, then KILL QUERY each),
usql left alone; nothing there: usql interrupted; SQLite: interrupted."
  (let ((root (+test-database--project +test-database--three)))
    (with-temp-buffer
      (setq-local +my/database--session (+my/database-find "dev" root)
                  +my/database--session-tag "doom-usql-1-9")
      (+test-database--interrupting '("[{\"cancelled\":1}]")
        (+my/database-session-interrupt)
        (should (= interrupted 0))
        (should (string-search "pg_cancel_backend" (cadr (car ran))))
        (should-not (string-search "application_name=" (car (car ran)))))
      (+test-database--interrupting '("[{\"cancelled\":0}]")
        (+my/database-session-interrupt)
        (should (= interrupted 1))))
    (with-temp-buffer
      (setq-local +my/database--session (+my/database-find "shop" root)
                  +my/database--session-tag "doom-usql-1-9")
      (+test-database--interrupting '("[{\"id\":12},{\"id\":15}]" "")
        (+my/database-session-interrupt)
        (should (= interrupted 0))
        (should (equal (cadr (car ran)) "kill query 12;\nkill query 15;")))
      (+test-database--interrupting '("[]")
        (+my/database-session-interrupt)
        (should (= (length ran) 1))
        (should (= interrupted 1))))
    (with-temp-buffer
      (setq-local +my/database--session (+my/database-find "local" root)
                  +my/database--session-tag "doom-usql-1-9")
      (+test-database--interrupting nil
        (+my/database-session-interrupt)
        (should-not ran)
        (should (= interrupted 1))))))

(ert-deftest database/session-c-c-c-is-ours ()
  "In a session, C-c C-c (comint's interrupt) is ours."
  (require 'sql)
  (should (eq (command-remapping 'comint-interrupt-subjob nil (list sql-interactive-mode-map))
              #'+my/database-session-interrupt)))

;; ====== RESULTS ======

(defun +test-database--sqlite-project ()
  "A project with one SQLite connection, its file made with a few rows;
its root."
  (let* ((root (+test-database--project "((:name \"local\" :backend sqlite :file \"app.db\"))")))
    (with-temp-buffer
      (call-process "sqlite3" nil t nil (expand-file-name "app.db" root)
                    (concat "create table users (id integer primary key, name text, score real, note text);"
                            "insert into users values (1, 'ada', 9.5, null), (2, 'linus', 10, 'a, \"b\"'),"
                            " (3, 'grace', 2, 'line one\nline two'), (10, 'bjarne', 7, 'x|y');")))
    root))

(defun +test-database--run (text &optional root whole)
  "TEXT in a .sql buffer of ROOT's (a SQLite project's), run with C-c C-c
from its start (WHOLE: all of it, as a region); its results grid once
it's done."
  (let ((root (or root (+test-database--sqlite-project))))
    (with-current-buffer (find-file-noselect (expand-file-name "q.sql" root))
      (erase-buffer)
      (insert text)
      (goto-char (point-min))
      (if whole (+my/database-run (point-min) (point-max)) (+my/database-run))
      (should (+test-database--wait (lambda () (null +my/database--run)) 15))
      (+my/database-results-buffer (current-buffer)))))

(defun +test-database--grid-rows (grid)
  "GRID's rows as shown: lists of cells (strings)."
  (with-current-buffer grid
    (mapcar (lambda (entry) (mapcar #'substring-no-properties (append (cadr entry) nil)))
            tabulated-list-entries)))

(defmacro +test-database--grids (&rest body)
  "BODY, then every .sql buffer and grid killed."
  (declare (indent 0))
  `(unwind-protect (progn ,@body)
     (dolist (buffer (buffer-list))
       (when (or (string-prefix-p "*Results: " (buffer-name buffer))
                 (and (buffer-file-name buffer) (string-suffix-p ".sql" (buffer-file-name buffer))))
         (with-current-buffer buffer (set-buffer-modified-p nil))
         (let ((kill-buffer-query-functions nil)) (kill-buffer buffer))))))

(ert-deftest database/run-rows-in-the-grid ()
  "C-c C-c: the statement at point run with usql -J, its rows in the grid
in their columns' order; NULL dimmed, numbers on the right (sorted as
numbers), a value on one line; its mode line: rows, time, connection."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let ((grid (+test-database--run "select id, name, score, note from users order by id;\nselect 1;")))
      (should grid)
      (with-current-buffer grid
        (should (derived-mode-p '+my/database-results-mode))
        (should (equal (mapcar #'car tabulated-list-format) '("id" "name" "score" "note")))
        (should (plist-get (nthcdr 3 (aref tabulated-list-format 0)) :right-align))
        (should-not (plist-get (nthcdr 3 (aref tabulated-list-format 1)) :right-align))
        (should (equal (+test-database--grid-rows grid)
                       '(("1" "ada" "9.5" "NULL") ("2" "linus" "10" "a, \"b\"")
                         ("3" "grace" "2" "line one↵line two") ("10" "bjarne" "7" "x|y"))))
        (should (eq (get-text-property 0 'face (aref (cadr (car tabulated-list-entries)) 3)) 'shadow))
        (should (string-match-p "\\` 4 rows · [0-9.]+ s · local\\'" (substring-no-properties (+my/database-results--summary))))
        ;; Sorted by id as numbers: 10 last, not after 1.
        (setq tabulated-list-sort-key (cons "id" t))
        (tabulated-list-print)
        (should (equal (mapcar #'car (+test-database--grid-rows grid)) '("10" "3" "2" "1")))))))

(ert-deftest database/grid-header-scrolls-sideways ()
  "Rows wider than the window, scrolled sideways: the header line's
column names scrolled as far, each over its column (right-aligned ones
too); not scrolled, the header as tabulated-list made it."
  (with-temp-buffer
    (+my/database-results-mode)
    (setq tabulated-list-format [("id" 4 t :right-align t :pad-right 2) ("name" 30 t :pad-right 2)
                                 ("note" 40 t :pad-right 2) ("score" 6 t :right-align t :pad-right 2)]
          tabulated-list-entries `((1 ["7" "ada" ,(make-string 40 ?x) "12"])))
    (tabulated-list-init-header)
    (+my/database-results--style-header)
    (tabulated-list-print)
    (save-window-excursion
      (set-window-buffer nil (current-buffer))
      ;; The header line's columns: (:eval (+my/database-results--scrolled-header COLS)).
      (let* ((form (car (last header-line-format)))
             (cols (progn (should (eq (car form) :eval))
                          (should (eq (car (nth 1 form)) '+my/database-results--scrolled-header))
                          (nth 1 (nth 1 form))))
             ;; (format-mode-line shows no header line in batch Emacs.)
             (header (lambda () (substring-no-properties (eval (nth 1 form) t))))
             (row (save-excursion (goto-char (point-min))
                                  (buffer-substring-no-properties (point) (line-end-position)))))
        (should (eq (eval (nth 1 form) t) cols))
        (dolist (hscroll '(3 20 40 80))
          (set-window-hscroll nil hscroll)
          (let* ((header-string (eval (nth 1 form) t))
                 ;; Its first a space to where the rows start (past the left fringe).
                 (shown (progn (should (equal (get-text-property 0 'display header-string)
                                              '(space :align-to (+ header-line-indent-width 0))))
                               (substring (funcall header) 1)))
                 (rest (substring row hscroll)))
            ;; Each name where its column's cell ends (right-aligned) or starts.
            (dolist (pair '(("name" . "ada") ("note" . "xxxx") ("score" . "12")))
              ;; (A column begun before the scroll: its name cut too.)
              (when-let* ((at (string-search (cdr pair) rest))
                          ((or (> at 0) (equal (car pair) "score"))))
                (should (string-search (car pair) shown))
                (should (= (if (equal (car pair) "score")
                               (+ (string-search "score" shown) 5)
                             (string-search (car pair) shown))
                           (if (equal (car pair) "score") (+ at 2) at)))))
            ;; Right-aligned, over its 7 (its column cols 1 to 4).
            (if (< hscroll 5)
                (should (= (string-search "id" shown) (- 3 hscroll)))
              (should-not (string-search "id" shown)))))
        (set-window-hscroll nil 200)
        (should (string-empty-p (string-trim (funcall header))))))))

(ert-deftest database/run-error-marked ()
  "An error: shown in the grid, its line in the .sql buffer underlined
\(the word it quotes), on the error stripe; cleared by an edit there."
  (skip-unless (executable-find "usql"))
  (+test-load "config/stripe")
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (grid (+test-database--run "select id,\n  name frm users;" root)))
      (should (equal (with-current-buffer grid (mapcar #'car tabulated-list-format)) '("Error")))
      (should (string-search "syntax error" (caar (+test-database--grid-rows grid))))
      (with-current-buffer (get-file-buffer (expand-file-name "q.sql" root))
        (should (overlayp +my/database--error-overlay))
        (should (= (line-number-at-pos (overlay-start +my/database--error-overlay)) 2))
        (should (string-search "syntax error" (overlay-get +my/database--error-overlay 'help-echo)))
        (should (equal +my/stripe-other-marks '((2 2 error))))
        (erase-buffer)
        (insert "select 1 as one;")
        (should-not +my/database--error-overlay)
        (should-not +my/stripe-other-marks)))))

(ert-deftest database/error-line-found ()
  "MySQL's at line N, else the word quoted, else the statement's first."
  (with-temp-buffer
    (insert "-- x\nselect a,\n  b frm t;")
    (let ((begin (copy-marker 6)) (text "select a,\n  b frm t;"))
      (should (= (line-number-at-pos (+my/database--error-line "near 'frm t' at line 2" begin text)) 3))
      (should (= (line-number-at-pos (+my/database--error-line "near \"frm\": syntax error" begin text)) 3))
      (should (= (line-number-at-pos (+my/database--error-line "syntax error at or near \"FRM\"" begin text)) 3))
      (should (= (line-number-at-pos (+my/database--error-line "relation does not exist" begin text)) 2)))))

(ert-deftest database/run-messages-and-several ()
  "Several statements: the last rows shown; none with rows (an UPDATE):
what the database said."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let ((root (+test-database--sqlite-project)))
      (should (equal (+test-database--grid-rows
                      (+test-database--run "update users set score = 0 where id > 2;\nselect count(*) as n from users where score = 0;" root t))
                     '(("2"))))
      ;; Stopped at the first error: the next statements not run.
      (should (string-search "no such column: nope"
                             (caar (+test-database--grid-rows
                                    (+test-database--run "update users set score = 5;\nselect nope;\nupdate users set score = 6;" root t)))))
      (should (equal (+test-database--grid-rows (+test-database--run "select distinct score from users;" root))
                     '(("5"))))
      (should (equal (+test-database--grid-rows (+test-database--run "update users set score = 1 where id = 1" root))
                     '(("UPDATE 1"))))
      (should (equal (+test-database--grid-rows (+test-database--run "select * from users where id < 0;" root))
                     '(("No rows")))))))

(ert-deftest database/results-history-copy ()
  "M-p / M-n: the previous / next results; copied as CSV (quoted where it
must) and as a Markdown table (| escaped)."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (_ (+test-database--run "select name from users where id = 1;" root))
           (grid (+test-database--run "select id, note from users where id in (1, 2, 10) order by id;" root)))
      (with-current-buffer grid
        (should (equal (+my/database-results-csv)
                       "id,note\n1,\n2,\"a, \"\"b\"\"\"\n10,x|y"))
        (should (equal (+my/database-results-markdown)
                       "| id | note |\n|---|---|\n| 1 | NULL |\n| 2 | a, \"b\" |\n| 10 | x\\|y |"))
        (+my/database-results-previous)
        (should (equal (+test-database--grid-rows grid) '(("ada"))))
        (should (string-search "2/2" (+my/database-results--summary)))
        (+my/database-results-next)
        (should (equal (length (+test-database--grid-rows grid)) 3))))))

(ert-deftest database/rows-capped-said ()
  "Rows past the most shown: left out, said on its mode line."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((+my/database-results-max-rows 2)
           (grid (+test-database--run "select id from users;")))
      (should (= (length (+test-database--grid-rows grid)) 2))
      (should (string-search "2 of 4 rows" (with-current-buffer grid (+my/database-results--summary)))))))

(ert-deftest database/run-cancelled ()
  "C-c C-k: the run stopped, said in the grid; nothing marked."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let ((root (+test-database--sqlite-project)))
      (with-current-buffer (find-file-noselect (expand-file-name "q.sql" root))
        (insert "with recursive c(x) as (select 1 union all select x + 1 from c where x < 1000000000) select count(*) from c;")
        (goto-char (point-min))
        (+my/database-run)
        (sleep-for 0.5)
        (+my/database-cancel)
        (should (+test-database--wait (lambda () (null +my/database--run)) 10))
        (should (equal (+test-database--grid-rows (+my/database-results-buffer (current-buffer))) '(("Cancelled"))))
        (should-not +my/database--error-overlay)))))

(ert-deftest database/run-cancels-on-the-server ()
  "PostgreSQL and MySQL: the run's connection id read first (not shown),
the database asked to cancel its query by it, then usql interrupted."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (process (+my/database--start (current-buffer) '(:name "dev" :backend postgres :host "h" :user "u") "select 1;" nil))
         cancelled)
    (unwind-protect
        (progn
          (should (+test-database--wait (lambda () (+test-database--file +my/database-usql "input.txt"))))
          (should (equal (car (+test-database--file +my/database-usql "input.txt")) "select pg_backend_pid() as backend;"))
          ;; A run going on (the stand-in has ended: one that waits).
          (delete-process process)
          (setq process (make-process :name "waits" :command '("sleep" "30") :noquery t))
          (process-put process 'connection '(:name "dev" :backend postgres :host "h" :user "u"))
          (should (equal (+my/database--parse "[{\"backend\":42}]\n[{\"a\":1}]\nUPDATE 2\n")
                         '((:rows (((backend . 42)))) (:rows (((a . 1)))) (:message "UPDATE 2"))))
          (process-put process 'backend-id 42)
          (setq-local +my/database--run process)
          (cl-letf (((symbol-function '+my/database--cancel-on-server)
                     (lambda (connection query) (setq cancelled (list (plist-get connection :name) query)))))
            (+my/database-cancel))
          (should (equal cancelled '("dev" "select pg_cancel_backend(42);"))))
      (when (process-live-p process) (delete-process process))
      (setq-local +my/database--run nil))))

(ert-deftest database/grid-at-the-bottom ()
  "The grid at the bottom of the .sql buffer's pane (attached below, even
in a pane wide enough for two), as tall as its rows, half the pane at
most, a few lines at least; taller rows, taller; the cursor staying in
the .sql buffer."
  (skip-unless (executable-find "usql"))
  (+test-load "config/emacs")
  (+test-with-reset
    (+test-database--grids
      (let ((root (+test-database--sqlite-project))
            (frame-height (window-total-height (frame-root-window))))
        (switch-to-buffer (find-file-noselect (expand-file-name "q.sql" root)))
        (insert "select 1 as one;\nselect id from users union all select id from users;")
        (goto-char (point-min))
        (+my/database-run)
        (should (+test-database--wait (lambda () (null +my/database--run)) 15))
        (let* ((grid (+my/database-results-buffer (current-buffer)))
               (cell (get-buffer-window grid)))
          (should (+my/attached-window-p cell))
          (should (window-combined-p cell))     ; below, not beside
          (should (> (window-top-line cell) (window-top-line (selected-window))))
          (should (eq (window-buffer (selected-window)) (current-buffer)))
          (let ((one (window-total-height cell)))
            (should (>= one +my/database-results-min-lines))
            (should (< one (/ frame-height 2)))
            ;; Eight rows: taller, still half the pane at most.
            (goto-char (point-max))
            (+my/database-run)
            (should (+test-database--wait (lambda () (null +my/database--run)) 15))
            (should (> (window-total-height cell) one))
            (should (<= (window-total-height cell) (/ frame-height 2)))))))))

(ert-deftest database/agent-urls-read-only ()
  "The agent's URLs: read only by the database, time limited; the
connection's own parameters kept; SQLite's a file: URI (escaped), opened
read only, query_only; never a password."
  (let* ((root (+test-database--project
                (concat "((:name \"pg\" :backend postgres :host \"db\" :port 5432 :database \"app\" :user \"me\""
                        " :params (:sslmode \"disable\"))"
                        " (:name \"my\" :backend mysql :host \"db\" :database \"shop\" :user \"me\")"
                        " (:name \"lite\" :backend sqlite :file \"a b?#%.db\"))")))
         (urls (mapcar #'+my/database-agent-url (+my/database-list root))))
    (should (equal urls
                   (list "postgres://me@db:5432/app?sslmode=disable&default_transaction_read_only=on&statement_timeout=30000"
                         "mysql://me@db/shop?transaction_read_only=1&max_execution_time=30000"
                         (concat "sqlite:file:" root "a%20b%3F%23%25.db?mode=ro&_query_only=1&_pragma=query_only(1)"))))))

(ert-deftest database/agent-one-statement-no-backslash ()
  "The agent's SQL: one statement, a ; only at its end (whatever its
quotes: two could turn the read only default off and write); no \\ (usql's
commands, \\! a shell's); its ; added."
  (should (equal (+my/database-agent-check-sql "  select 1  ") "select 1;"))
  (should (equal (+my/database-agent-check-sql "select 1;\n") "select 1;"))
  ;; After a -- comment: its ; on a line of its own, not in the comment.
  (should (equal (+my/database-agent-check-sql "select 1 -- ;") "select 1 --\n;"))
  (dolist (sql '("" "  " "select 1; select 2" "set default_transaction_read_only = off; insert into t values (1)"
                 "select 'a;b'" "select 1 \\! touch x" "\\dt" "select E'\\'' \\! id '"
                 "select 1;;"))
    (ert-info (sql) (should-error (+my/database-agent-check-sql sql) :type 'user-error)))
  (should (equal (+my/database-agent-check-table "users") "users"))
  (should (equal (+my/database-agent-check-table "public.users") "public.users"))
  (should (equal (+my/database-agent-check-table "\"My Table\"") "\"My Table\""))
  (dolist (table '("users; drop table x" "a b" "x\\y" "" "\"a\"b\""))
    (ert-info (table) (should-error (+my/database-agent-check-table table) :type 'user-error))))

(ert-deftest database/agent-connections-and-context ()
  ":agent nil connections aren't the agent's; a session is told the others'
names and cmd/database, never a credential; none: nothing told."
  (let ((root (+test-database--project
               "((:name \"prod\" :backend postgres :host \"db\" :user \"me\" :agent nil)
                 (:name \"dev\" :backend postgres :host \"db\" :user \"me\" :password \"plain\")
                 (:name \"lite\" :backend sqlite :file \"a.db\" :agent-write t))")))
    (cl-letf (((symbol-function 'display-warning) #'ignore))
      (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-agent-connections root)) '("dev" "lite")))
      (let* ((default-directory root)
             (text (+my/database-agent-context)))
        (should (string-search "dev (postgres)" text))
        (should (string-search "lite (sqlite, changes after the user confirms each)" text))
        (should (string-search "cmd/database" text))
        (should-not (string-search "prod" text))
        (should-not (string-search "plain" text)))
      (let ((default-directory (+test-database--project nil)))
        (cl-letf (((symbol-function 'doom-project-root) #'ignore))
          (should-not (+my/database-agent-context))))
      (should (memq #'+my/database-agent-context +my/agent-shell-context-functions)))))

(defun +test-database--request (root op &rest more)
  "cmd/database's request OP in ROOT (MORE: :connection :max :show :sql),
answered by `+my/database-agent-request': (STATUS OUT ERR SHOW)."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "database/request-") t))))
    (with-temp-file (expand-file-name "request" dir)
      (insert (string-join (list op (or (plist-get more :connection) "")
                                 (format "%s" (or (plist-get more :max) ""))
                                 (if (plist-get more :show) "show" "") root "")
                           "\n")))
    (with-temp-file (expand-file-name "sql" dir) (insert (or (plist-get more :sql) "")))
    (should (eq (+my/database-agent-request dir) t))
    (should (+test-database--wait (lambda () (file-exists-p (expand-file-name "status" dir))) 15))
    (mapcar (lambda (name) (let ((file (expand-file-name name dir)))
                             (and (file-exists-p file) (with-temp-buffer (insert-file-contents file) (buffer-string)))))
            '("status" "out" "err" "show.json"))))

(ert-deftest database/agent-request-on-sqlite ()
  "Requests answered on a SQLite file (the real usql): connections, tables,
describe, a query as CSV (quoted where it must, NULL empty), capped
\(said), --show's table; a write refused by the database; refused SQL and
an unknown connection said, exit status 1."
  (skip-unless (executable-find "usql"))
  (let* ((root (+test-database--sqlite-project)))
    (should (equal (+test-database--request root "connections")
                   '("0" "name,backend,access\nlocal,sqlite,read only\n" "" nil)))
    (should (string-search "main,users,table" (nth 1 (+test-database--request root "tables"))))
    (should (string-search "name,TEXT" (nth 1 (+test-database--request root "describe" :sql "users"))))
    (pcase-let ((`(,status ,out ,err ,show) (+test-database--request root "query" :sql "select id, note from users order by id" :max 3 :show t)))
      (should (equal status "0"))
      (should (equal out "id,note\n1,\n2,\"a, \"\"b\"\"\"\n3,\"line one\nline two\"\n"))
      (should (equal err "3 of 4 rows shown: --max N for more"))
      (let ((table (json-parse-string show :object-type 'plist :null-object nil)))
        (should (equal (plist-get table :type) "table"))
        (should (equal (plist-get table :columns) ["id" "note"]))
        (should (= (length (plist-get table :rows)) 3))
        (should (string-prefix-p "local: select id" (plist-get table :title)))))
    (pcase-let ((`(,status ,_ ,err) (+test-database--request root "query" :sql "delete from users")))
      (should (equal status "1"))
      (should (string-search "readonly database" err)))
    (should (equal (with-temp-buffer
                     (call-process "sqlite3" nil t nil (expand-file-name "app.db" root) "select count(*) from users")
                     (string-trim (buffer-string)))
                   "4"))
    ;; Nor another file written: query_only on, whichever SQLite driver
    ;; this usql has (each its own parameter for it, ignored by the other).
    (let ((copy (expand-file-name "copy.db" root)))
      (pcase-let ((`(,status ,_ ,err) (+test-database--request root "query" :sql (format "vacuum into '%s'" copy))))
        (should (equal status "1"))
        (should (string-search "readonly database" err)))
      ;; SQLite makes it before refusing: nothing in it.
      (should (member (file-attribute-size (file-attributes copy)) '(nil 0))))
    (should (equal (nth 1 (+test-database--request root "query" :sql "select query_only from pragma_query_only"))
                   "query_only\n1\n"))
    (pcase-let ((`(,status ,_ ,err) (+test-database--request root "query" :sql "select 1; delete from users")))
      (should (equal status "1"))
      (should (string-search "one statement at a time" err)))
    (pcase-let ((`(,status ,_ ,err) (+test-database--request root "query" :connection "nope" :sql "select 1")))
      (should (equal status "1"))
      (should (string-search "No connection nope here for you: local" err)))))

(ert-deftest database/agent-errors-scrubbed ()
  "What could be a password taken out of what the agent is told."
  (should (equal (+my/database--scrub "failed: postgres://me:s3cret@db/app password=hunter2 pwd: x1")
                 "failed: postgres://me:***@db/app password=*** pwd: ***")))

(ert-deftest database/cmd-database-through-emacsclient ()
  "cmd/database, the script: its request through emacsclient to an Emacs
server (this test's), CSV on stdout, what to say on stderr, the exit
status; a wrong use, 2; no Emacs, 3."
  (skip-unless (and (executable-find "usql") (executable-find "emacsclient")))
  (+test-with-server socket
    (let ((root (+test-database--sqlite-project))
          (script (expand-file-name "cmd/database" +test-root))
          (use-socket socket))
      (cl-flet ((run (&rest args)
                  (let* ((out (generate-new-buffer " *cmd out*"))
                         (err (generate-new-buffer " *cmd err*"))
                         (default-directory root)
                         (process-environment (cons (concat "EMACS_SOCKET_NAME=" use-socket) process-environment))
                         (errors (make-pipe-process :name "cmd-database-errors" :buffer err :noquery t
                                                    :sentinel #'ignore))
                         (process (make-process :name "cmd-database" :buffer out :command (cons script args)
                                                :stderr errors :connection-type 'pipe :noquery t
                                                :sentinel #'ignore)))
                    (+test-database--wait (lambda () (not (process-live-p process))) 30)
                    (while (accept-process-output errors 0.05))
                    (prog1 (list (process-exit-status process)
                                 (with-current-buffer out (buffer-string))
                                 (with-current-buffer err (buffer-string)))
                      (kill-buffer out) (kill-buffer err)))))
        (should (equal (run "query" "select name from users where id = 1") '(0 "name\nada\n" "")))
        (pcase-let ((`(,status ,_ ,err) (run "query" "update users set name = 'x'")))
          (should (= status 1))
          (should (string-search "readonly" err)))
        (should (= (car (run "query" "--max" "lots" "select 1")) 2))
        (should (= (car (run "frob")) 2))
        (setq use-socket "/nonexistent/socket")
        (should (= (car (run "connections")) 3))))))

;; ====== THE AGENT'S CHANGES ======

(ert-deftest database/exec-what-it-is ()
  "DDL and an UPDATE / DELETE without WHERE (outside parentheses, strings
and comments) in red; the rows an UPDATE / DELETE would touch counted by
its table and WHERE; none for what isn't simply written."
  (should (equal (+my/database--kind "drop table users;") '(ddl . t)))
  (should (equal (+my/database--kind "-- note\nCREATE INDEX i ON t (a);") '(ddl . t)))
  (should (equal (+my/database--kind "update users set name = 'where';") '(update . t)))
  (should (equal (+my/database--kind "delete from users /* where */;") '(delete . t)))
  (should (equal (+my/database--kind "update users set a = (select max(x) from y where y.k = 1);") '(update . t)))
  (should (equal (+my/database--kind "update users set a = 1 where id > 2;") '(update . nil)))
  (should (equal (+my/database--kind "insert into users (name) values ('x');") '(other . nil)))
  (should (equal (+my/database--count-sql "UPDATE users u SET name = 'x' WHERE id > 2;")
                 "select count(*) from users u WHERE id > 2;"))
  (should (equal (+my/database--count-sql "update t set a = (select max(x) from y where y.k = t.k) where t.id in (select id from z where q)")
                 "select count(*) from t where t.id in (select id from z where q);"))
  (should (equal (+my/database--count-sql "delete from users where id = 3;")
                 "select count(*) from users where id = 3;"))
  (should (equal (+my/database--count-sql "delete from users;") "select count(*) from users;"))
  (should-not (+my/database--count-sql "update users set a = 1;"))
  (should-not (+my/database--count-sql "delete t1 from t1 join t2 on t1.id = t2.id where 1;")))

(defmacro +test-database--asking (&rest body)
  "BODY with Agent UI stood in for: `shown' what it was asked (OP ID
PAYLOAD), the latest first."
  (declare (indent 0))
  `(let ((shown nil) (+my/database--pending nil))
     (cl-letf (((symbol-function 'agent-ui-request) #'ignore)
               ((symbol-function '+my/database--agent-ui)
                (lambda (op _session _cwd &optional id payload)
                  (push (list op (or id (plist-get payload :id)) payload) shown)
                  (list :ok t))))
       ,@body)))

(defun +test-database--exec (root sql &optional name)
  "cmd/database exec SQL in ROOT (on NAME), started: its request folder."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "database/exec-") t))))
    (with-temp-file (expand-file-name "request" dir)
      (insert (string-join (list "exec" (or name "") "" "" root "session-1") "\n")))
    (with-temp-file (expand-file-name "sql" dir) (insert sql))
    (should (eq (+my/database-agent-request dir) t))
    dir))

(defun +test-database--answer (dir)
  "The request in DIR's answer, once written: (STATUS OUT ERR)."
  (should (+test-database--wait (lambda () (file-exists-p (expand-file-name "status" dir))) 15))
  (mapcar (lambda (name) (with-temp-buffer (insert-file-contents (expand-file-name name dir)) (buffer-string)))
          '("status" "out" "err")))

(defun +test-database--writable-project ()
  "A SQLite project whose connection lets the agent change it."
  (let ((root (+test-database--sqlite-project)))
    (with-temp-file (expand-file-name ".databases.eld" root)
      (insert "((:name \"local\" :backend sqlite :file \"app.db\" :agent-write t))"))
    root))

(defun +test-database--sqlite (root sql)
  "SQL's answer from ROOT's app.db (sqlite3)."
  (with-temp-buffer
    (call-process "sqlite3" nil t nil (expand-file-name "app.db" root) sql)
    (string-trim (buffer-string))))

(ert-deftest database/exec-refused-read-only ()
  "exec on a connection without :agent-write: refused, nothing asked."
  (skip-unless (executable-find "usql"))
  (+test-database--asking
    (let ((root (+test-database--sqlite-project)))
      (pcase-let ((`(,status ,_ ,err) (+test-database--answer (+test-database--exec root "delete from users where id = 1"))))
        (should (equal status "1"))
        (should (string-search "local is read only for you" err)))
      (should-not shown))))

(ert-deftest database/exec-asked-then-committed ()
  "exec: nothing runs until you confirm; an UPDATE's rows counted first, in
the confirm; proceed: run in a transaction, committed, what it changed told."
  (skip-unless (executable-find "usql"))
  (+test-database--asking
    (let* ((root (+test-database--writable-project))
           (dir (+test-database--exec root "update users set score = 0 where id > 1")))
      (should (+test-database--wait (lambda () shown) 15))
      (pcase-let ((`(,op ,id ,payload) (car shown)))
        (should (equal op "show"))
        (should (equal (plist-get payload :type) "confirm"))
        (should (equal (plist-get payload :question) "Run this on local (sqlite)?"))
        (should (seq-contains-p (plist-get payload :details) "update users set score = 0 where id > 1;"))
        (should (seq-contains-p (plist-get payload :details) "Rows it would change: 3"))
        ;; As Agent UI takes them: lines of text, none blank.
        (should (seq-every-p (lambda (line) (and (stringp line) (not (string-blank-p line))))
                             (plist-get payload :details)))
        (should-not (plist-get payload :danger))
        (should-not (file-exists-p (expand-file-name "status" dir)))
        (should (equal (+test-database--sqlite root "select count(*) from users where score = 0") "0"))
        (+my/database--confirm-answered (format "Answer to confirm %s (Run this?): proceed" id) t id))
      (pcase-let ((`(,status ,out ,_) (+test-database--answer dir)))
        (should (equal status "0"))
        (should (equal out "UPDATE 3\nCommitted.\n")))
      (should (equal (+test-database--sqlite root "select count(*) from users where score = 0") "3"))
      (should-not +my/database--pending))))

(ert-deftest database/exec-cancelled-or-unanswered-runs-nothing ()
  "Cancelled, or no answer in time: nothing runs, the agent told; DDL and
a DELETE without WHERE in red, the connection's name to type."
  (skip-unless (executable-find "usql"))
  (+test-database--asking
    (let* ((root (+test-database--writable-project))
           (dir (+test-database--exec root "drop table users")))
      (should (+test-database--wait (lambda () shown) 15))
      (pcase-let ((`(,_ ,id ,payload) (car shown)))
        (should (equal (plist-get payload :danger) "high"))
        (should (equal (plist-get payload :word) "local"))
        (+my/database--confirm-answered (format "Answer to confirm %s (Run this?): cancel" id) t id))
      (pcase-let ((`(,status ,_ ,err) (+test-database--answer dir)))
        (should (equal status "1"))
        (should (string-search "didn't confirm it: nothing ran" err)))
      (should (equal (+test-database--sqlite root "select count(*) from users") "4")))
    (let* ((+my/database-agent-confirm-timeout 0.3)
           (root (+test-database--writable-project))
           (dir (+test-database--exec root "delete from users")))
      (pcase-let ((`(,status ,_ ,err) (+test-database--answer dir)))
        (should (equal status "1"))
        (should (string-search "nothing ran" err)))
      (should (equal (seq-take (car shown) 1) '("update")))
      (should (equal (plist-get (nth 2 (car shown)) :answered) "cancel"))
      (should (equal (+test-database--sqlite root "select count(*) from users") "4")))))

(ert-deftest database/exec-failing-commits-nothing ()
  "A change that fails: nothing committed, the error told."
  (skip-unless (executable-find "usql"))
  (+test-database--asking
    (let* ((root (+test-database--writable-project))
           (dir (+test-database--exec root "insert into users (id, name) values (1, 'again')")))
      (should (+test-database--wait (lambda () shown) 15))
      (let ((id (nth 1 (car shown))))
        (+my/database--confirm-answered (format "Answer to confirm %s (Run this?): proceed" id) t id))
      (pcase-let ((`(,status ,_ ,err) (+test-database--answer dir)))
        (should (equal status "1"))
        (should (string-search "UNIQUE constraint failed" err))
        (should (string-search "Nothing was committed." err))))))

;; ====== INTO THE AGENT'S PROMPT ======

(ert-deftest database/prompt-text ()
  "The statement in a sql block, its connection, its rows a Markdown table
\(capped, said), else what the database said, or its error."
  (should (equal (+my/database-prompt-text "select 1;" "dev")
                 "On the database connection `dev`:\n\n```sql\nselect 1;\n```"))
  (let ((rows (list :items (list (list :rows (list '((id . 1) (name . "a|b")) '((id . 2) (name . :null))))))))
    (should (equal (+my/database-prompt-text "select id, name from t;" "dev" rows)
                   (concat "On the database connection `dev`:\n\n```sql\nselect id, name from t;\n```"
                           "\n\nIts result (2 rows):\n\n| id | name |\n|---|---|\n| 1 | a\\|b |\n| 2 | NULL |")))
    (let ((+my/database-prompt-max-rows 1))
      (should (string-search "Its result (the first 1 of 2 rows):" (+my/database-prompt-text "x" "dev" rows)))
      (should-not (string-search "| 2 |" (+my/database-prompt-text "x" "dev" rows)))))
  (should (string-suffix-p "It failed:\n\n```\nno such table: t\n```"
                           (+my/database-prompt-text "x" "dev" '(:error "no such table: t"))))
  (should (string-suffix-p "Its result: UPDATE 2"
                           (+my/database-prompt-text "x" "dev" '(:items ((:message "UPDATE 2"))))))
  (should (string-suffix-p "Its result: No rows" (+my/database-prompt-text "x" "dev" '(:items ((:rows nil)))))))

(ert-deftest database/to-the-agents-prompt ()
  "C-c C-a: from the grid, its result; from the .sql buffer, the statement
at point, its result only when the grid's latest is that statement's;
into the project's session's prompt, not sent; no session: said."
  (skip-unless (executable-find "usql"))
  (require 'agent-shell)
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (grid (+test-database--run "select name from users where id = 1;\nselect 2 as two;" root))
           (shell (get-buffer-create " *a session*"))
           inserted)
      (cl-letf (((symbol-function 'agent-shell--shell-buffer) (lambda (&rest _) shell))
                ((symbol-function 'agent-shell-insert) (lambda (&rest args) (push args inserted))))
        (with-current-buffer grid (+my/database-to-agent))
        (should (equal (plist-get (car inserted) :shell-buffer) shell))
        (should-not (plist-get (car inserted) :submit))
        (should (string-search "| name |\n|---|\n| ada |" (plist-get (car inserted) :text)))
        (with-current-buffer (get-file-buffer (expand-file-name "q.sql" root))
          (goto-char (point-min))
          (+my/database-to-agent)
          (should (string-search "```sql\nselect name from users where id = 1;\n```\n\nIts result (1 row)"
                                 (plist-get (car inserted) :text)))
          (goto-char (point-max))
          (+my/database-to-agent)
          (should (string-suffix-p "```sql\nselect 2 as two;\n```" (plist-get (car inserted) :text)))))
      (cl-letf (((symbol-function 'agent-shell--shell-buffer) #'ignore))
        (with-current-buffer grid
          (should-error (+my/database-to-agent) :type 'user-error)))
      (kill-buffer shell))))

;; ====== PINS ======

(defun +test-database--sql (root text)
  "ROOT's q.sql buffer, holding TEXT; point at its start."
  (with-current-buffer (find-file-noselect (expand-file-name "q.sql" root))
    (erase-buffer)
    (insert text)
    (goto-char (point-min))
    (current-buffer)))

(defun +test-database--run-at (sql regexp)
  "Run the statement of SQL at REGEXP (C-c C-c); once done."
  (with-current-buffer sql
    (goto-char (point-min))
    (re-search-forward regexp)
    (+my/database-run)
    (should (+test-database--wait (lambda () (null +my/database--run)) 15))))

(ert-deftest database/pin-a-result-keep-it ()
  "p pins Latest, named by the comment above its statement; a new run
replaces Latest, not the pin; gt / gT go through the tabs; x unpins; the
tab line only while there are pins."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (sql (+test-database--sql root "-- Who's first\nselect name from users where id = 1;\n\nselect count(*) as n from users;\n")))
      (+test-database--run-at sql "select name")
      (with-current-buffer (+my/database-results-buffer sql)
        (should-not tab-line-format)
        (+my/database-pin)
        (should (equal (mapcar (lambda (p) (plist-get p :name)) +my/database-results--pins) '("Who's first")))
        (should tab-line-format)
        (should (string-search (concat +my/database-pin-icon " Who's first") (substring-no-properties (+my/database-results--tab-line)))))
      (+test-database--run-at sql "select count")
      (with-current-buffer (+my/database-results-buffer sql)
        (should-not +my/database-results--tab)
        (should (equal (+test-database--grid-rows (current-buffer)) '(("4"))))
        (+my/database-results-next-tab)
        (should (eql +my/database-results--tab 1))
        (should (equal (+test-database--grid-rows (current-buffer)) '(("ada"))))
        (should (string-match-p "\\` 1 row · ran [0-9]+:[0-9]+\\'" (substring-no-properties (+my/database-results--summary))))
        (should-error (+my/database-results-previous) :type 'user-error)
        (+my/database-results-previous-tab)
        (should-not +my/database-results--tab)
        (should (equal (+test-database--grid-rows (current-buffer)) '(("4"))))
        ;; Without a comment: its first words; a name twice: numbered.
        (+my/database-pin)
        (+my/database-pin)
        (should (equal (mapcar (lambda (p) (plist-get p :name)) +my/database-results--pins)
                       '("Who's first" "select count(*) as n from users" "select count(*) as n from users 2")))
        (dotimes (_ 3)
          (+my/database-results-next-tab)
          (+my/database-unpin))
        (should-not +my/database-results--pins)
        (should-not tab-line-format)))))

(ert-deftest database/pins-the-tallest-tab ()
  "With pins, the grid as tall as its tallest tab (Latest, each pin):
switching tabs doesn't move it; half the pane at most; without pins, its
rows'."
  (skip-unless (executable-find "usql"))
  (+test-load "config/emacs")
  (+test-with-reset
    (+test-database--grids
      (let* ((root (+test-database--sqlite-project))
             (sql (+test-database--sql root "select id from users;\nselect 1 as one;\n")))
        (switch-to-buffer sql)
        (+test-database--run-at sql "select id")
        (let* ((grid (+my/database-results-buffer sql))
               (cell (get-buffer-window grid)))
          (with-current-buffer grid (+my/database-pin))
          (let ((tall (window-total-height cell)))
            (+test-database--run-at sql "select 1")
            ;; Latest one row, the pin four: as tall as the pin's.
            (should (= (window-total-height cell) tall))
            (with-current-buffer grid
              (should (= (+my/database-results--min-lines) (+ 3 4)))
              (+my/database-results-next-tab)
              (should (= (window-total-height cell) tall))
              (+my/database-results-previous-tab)
              (should (= (window-total-height cell) tall))
              (+my/database-results-next-tab)
              (+my/database-unpin)
              (should (= (+my/database-results--min-lines) +my/database-results-min-lines)))))))))

(ert-deftest database/pin-names ()
  "A pin's name: the comment just above its statement, else its first
line; 40 columns at most; a name twice, numbered."
  (with-temp-buffer
    (insert "-- one\n--   The products, the dearest first  \nselect name from products;\nselect 1;")
    (let ((source (current-buffer)))
      (should (equal (+my/database--pin-name (list :statement "select name from products;"
                                                   :begin (copy-marker (progn (goto-char (point-min)) (forward-line 2) (point))))
                                             source)
                     "The products, the dearest first"))
      (should (equal (+my/database--pin-name (list :statement "select 1;" :begin (copy-marker (point-max))) source)
                     "select 1"))
      (should (equal (+my/database--pin-name (list :statement (concat "select " (make-string 60 ?x)) :begin nil) source)
                     (concat "select " (make-string 32 ?x) "…"))))))

(ert-deftest database/pin-run-again-in-place ()
  "g r on a pin: its statement run again, its result replacing the pin's;
Latest left as it was."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (sql (+test-database--sql root "select count(*) as n from users;\nselect 7 as seven;\n")))
      (+test-database--run-at sql "select count")
      (let ((grid (+my/database-results-buffer sql)))
        (with-current-buffer grid (+my/database-pin))
        (+test-database--run-at sql "select 7")
        (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root) "insert into users (name) values ('new');")
        (with-current-buffer grid
          (+my/database-results-next-tab)
          (should (equal (+test-database--grid-rows grid) '(("4"))))
          (+my/database-results-rerun)
          (should (string-search "running" (substring-no-properties (+my/database-results--summary)))))
        (with-current-buffer sql
          (should (+test-database--wait (lambda () (null +my/database--run)) 15)))
        (with-current-buffer grid
          (should (equal (+test-database--grid-rows grid) '(("5"))))
          (+my/database-results-previous-tab)
          (should (equal (+test-database--grid-rows grid) '(("7")))))))))

(ert-deftest database/pin-in-a-pane-and-back ()
  "D: the pin in a pane of its own (a pin's mode, its rows, out of the
tabs); g r there runs it again in place; q puts it back as a tab. Its
.sql file killed: its grid and its pins' panes too."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (sql (+test-database--sql root "select count(*) as n from users;\n")))
      (+test-database--run-at sql "select count")
      (let ((grid (+my/database-results-buffer sql)) pane)
        (with-current-buffer grid
          (+my/database-pin)
          (+my/database-results-next-tab)
          (cl-letf (((symbol-function 'pop-to-buffer) (lambda (buffer &rest _) (setq pane buffer))))
            (+my/database-pin-detach))
          (should-not +my/database-results--pins)
          (should-not +my/database-results--tab))
        (with-current-buffer pane
          (should (derived-mode-p '+my/database-pin-mode))
          (should (equal (+test-database--grid-rows pane) '(("4"))))
          (should (string-match-p "ran [0-9]+:[0-9]+" (substring-no-properties (+my/database-results--summary))))
          (call-process "sqlite3" nil nil nil (expand-file-name "app.db" root) "insert into users (name) values ('new');")
          (+my/database-results-rerun))
        (with-current-buffer sql
          (should (+test-database--wait (lambda () (null +my/database--run)) 15)))
        (should (equal (+test-database--grid-rows pane) '(("5"))))
        (with-current-buffer pane (+my/database-pin-attach))
        (should-not (buffer-live-p pane))
        (with-current-buffer grid
          (should (= (length +my/database-results--pins) 1))
          (+my/database-results-next-tab)
          (should (equal (+test-database--grid-rows grid) '(("5"))))
          (cl-letf (((symbol-function 'pop-to-buffer) (lambda (buffer &rest _) (setq pane buffer))))
            (+my/database-pin-detach)))
        (kill-buffer sql)
        (should-not (buffer-live-p grid))
        (should-not (buffer-live-p pane))))))

(ert-deftest database/pin-tab-line-and-keys ()
  "Its tab line clickable: each tab shows it, a pin's ✕ unpins; not the
file tabs' (tab-line excluded), kept in its attached pane; the keys."
  (with-temp-buffer
    (+my/database-results-mode)
    (should tab-line-exclude)
    (should +my/attached-tab-line)
    (setq +my/database-results--pins (list (list :id 1 :name "one" :result nil)))
    (let ((line (+my/database-results--tab-line)))
      (should (equal (substring-no-properties line) (concat " Latest   " +my/database-pin-icon " one ✕  ")))
      ;; On the press (not the global `mouse-drag-tab-line'), its release
      ;; taken: the grid refits, and the release fell elsewhere (the
      ;; .sql window's mode line: the previous buffer there).
      (let ((press (lookup-key (get-text-property 1 'keymap line) [tab-line down-mouse-1]))
            (shown nil))
        (should (functionp press))
        (should (eq (lookup-key (get-text-property 1 'keymap line) [tab-line mouse-1]) #'ignore))
        (should (functionp (lookup-key (get-text-property (string-search "✕" line) 'keymap line)
                                       [tab-line down-mouse-1])))
        (cl-letf (((symbol-function '+my/database-results--select) (lambda (tab) (setq shown (list tab)))))
          ;; Its release next: read, dropped; a key after it: left.
          (let ((unread-command-events (list '(mouse-1 (nil)) ?a))
                (event (list 'down-mouse-1 (list (selected-window)))))
            (funcall press event)
            (should (equal shown '(nil)))
            (should (equal unread-command-events '(?a))))
          ;; Anything else first: put back.
          (let ((unread-command-events (list ?b)))
            (funcall press (list 'down-mouse-1 (list (selected-window))))
            (should (equal unread-command-events '(?b))))))))
  (require 'evil)
  (pcase-dolist (`(,key . ,command) '(("p" . +my/database-pin) ("x" . +my/database-unpin)
                                      ("gt" . +my/database-results-next-tab) ("gT" . +my/database-results-previous-tab)
                                      ("D" . +my/database-pin-detach)))
    (should (eq (lookup-key (evil-get-auxiliary-keymap +my/database-results-mode-map 'normal) (kbd key)) command)))
  (should (eq (lookup-key (evil-get-auxiliary-keymap +my/database-pin-mode-map 'normal) "q") #'+my/database-pin-attach)))

;; ====== WHILE IT RUNS ======

(defconst +test-database--slow
  "with recursive c(x) as (select 1 union all select x + 1 from c where x < 300000000) select count(*) as n from c;"
  "A statement SQLite takes seconds over.")

(ert-deftest database/running-seen-everywhere ()
  "A run going on: its statement highlighted, the clock ticking, the
file's notice counting with Cancel, a spinner on the file's mode line, the
grid's mode line running with its seconds, the previous rows dimmed; once
it's done (cancelled here): all gone, the clock stopped, the rows
undimmed."
  (skip-unless (executable-find "usql"))
  (+test-database--grids
    (let* ((root (+test-database--sqlite-project))
           (grid (+test-database--run "select name from users where id = 1;" root)))
      (with-current-buffer (get-file-buffer (expand-file-name "q.sql" root))
        (erase-buffer)
        (insert "select 1;\n" +test-database--slow "\n")
        (goto-char (point-max))
        (+my/database-run)
        (let ((overlay (process-get +my/database--run 'overlay)))
          (should (overlayp overlay))
          (should (eq (overlay-get overlay 'face) '+my/database-running-statement))
          ;; Its last line's newline too (the background past its end).
          (should (equal (buffer-substring (overlay-start overlay) (overlay-end overlay))
                         (concat +test-database--slow "\n"))))
        (should (memq (current-buffer) +my/database--busy))
        (should (timerp +my/database--clock))
        (pcase-let ((`(,text ,_ ,actions) (+test-database--notice)))
          (should (string-match-p "\\`Running on local: [0-9]+ s\\.\\'" text))
          (should (equal actions '("Cancel"))))
        (should (string-match-p "local [⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏] \\'" (substring-no-properties (+my/database-mode-line))))
        (with-current-buffer grid
          (should (string-match-p "\\` [⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏] running [0-9]+ s · local\\'"
                                  (substring-no-properties (+my/database-results--summary))))
          (should (overlayp +my/database-results--dim))
          (should (eq (overlay-get +my/database-results--dim 'face) 'shadow)))
        ;; Its seconds counting in its notice, the clock's ticks.
        (sleep-for 1.3)
        (should (string-match-p "Running on local: [1-9][0-9]* s" (car (+test-database--notice))))
        (let ((process +my/database--run))
          (+my/database-cancel)
          (should (+test-database--wait (lambda () (null +my/database--run)) 10))
          (should-not (overlay-buffer (process-get process 'overlay))))
        (should (string-prefix-p "Database local" (car (+test-database--notice))))
        (should-not (string-match-p "[⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏]" (+my/database-mode-line)))
        (with-current-buffer grid
          (should-not +my/database-results--dim)
          (should-not (string-search "running" (+my/database-results--summary))))
        (should (+test-database--wait (lambda () (null +my/database--clock)) 2))))))

(ert-deftest database/running-said-once-done ()
  "Once a run is done: `+my/database-run-done-functions' called with its
buffer and result; a slow one (10 s or more) a desktop notification, its
rows or its error, a click showing its file; a quick one or a cancel, none."
  (let (notified)
    (cl-letf (((symbol-function '+my/notify)
               (lambda (kind text &rest args) (push (list kind text (plist-get args :buffer)) notified))))
      (with-temp-buffer
        (+my/notify-database--done (current-buffer) (list :connection "dev" :seconds 63
                                                          :items '((:rows (((n . 1)) ((n . 2)))))))
        (should (equal (car notified) (list 'database-query-done "Query on dev done: 2 rows in 1 min 3 s" (current-buffer))))
        (+my/notify-database--done (current-buffer) '(:connection "dev" :seconds 12 :error "57014: canceling\nmore"))
        (should (equal (nth 1 (car notified)) "Query on dev failed after 12 s: 57014: canceling"))
        (+my/notify-database--done (current-buffer) '(:connection "dev" :seconds 11 :items ((:message "UPDATE 3"))))
        (should (equal (nth 1 (car notified)) "Query on dev done: UPDATE 3 in 11 s"))
        (setq notified nil)
        (+my/notify-database--done (current-buffer) '(:connection "dev" :seconds 3 :items ((:rows nil))))
        (+my/notify-database--done (current-buffer) '(:connection "dev" :seconds 30 :cancelled t :error "Cancelled"))
        (should-not notified))))
  (should (memq #'+my/notify-database--done +my/database-run-done-functions))
  (should (assq 'database-query-done +my/notify-kinds))
  (should (equal (mapcar #'+my/database-duration '(0 12.7 63 3599 3725)) '("0 s" "12 s" "1 min 3 s" "59 min 59 s" "1 h 2 min"))))

(ert-deftest database/session-waiting-said ()
  "A session: a statement sent (its ;, a \\ command) waits, said with its
seconds on the mode line, until its output comes; a line without ; (the
statement going on) doesn't."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project +test-database--three))
         (session (+my/database-session (+my/database-find "local" root))))
    (unwind-protect
        (with-current-buffer session
          (should (equal mode-line-process '(":%s" (:eval (+my/database-session-mode-line)))))
          (+my/database--session-sent "select 1 as one\n")
          (should-not +my/database--session-waiting)
          (+my/database--session-sent "  ;\n")
          (should +my/database--session-waiting)
          (should (string-match-p "waiting [0-9]+ s · C-c C-c cancels"
                                  (substring-no-properties (+my/database-session-mode-line))))
          (+my/database--session-output "got it")
          (should-not +my/database--session-waiting)
          (should-not (+my/database-session-mode-line))
          ;; Through the session itself: the stand-in answers at once.
          (+my/database-session-input session "\\dt")
          (should (+test-database--wait (lambda () (null +my/database--session-waiting)) 5)))
      (+test-database--kill-sessions))))

;; ====== NOTICES ======

(defun +test-database--notice (&optional buffer)
  "BUFFER's (the current one's) database notice: (TEXT TYPE ACTION-LABELS),
or nil."
  (with-current-buffer (or buffer (current-buffer))
    (when-let* ((notice (assq 'database +my/banner--list)))
      (list (nth 1 notice) (nth 3 notice) (mapcar #'car (nth 2 notice))))))

(ert-deftest database/notice-no-connections-file-create ()
  "No .databases.eld: a notice offering to create it; created at the
project's root, help and samples in comments (passwords: the keyring), no
connection, opened; the .sql file's notice then offers a new connection."
  (+test-with-reset
    (let* ((root (+test-database--project nil))
           (default-directory root))
      (cl-letf (((symbol-function 'doom-project-root) (lambda (&rest _) root)))
        (+test-database--in root
          (pcase-let ((`(,text ,type ,actions) (+test-database--notice)))
            (should (eq type 'info))
            (should (string-prefix-p "No database connections in this project" text))
            (should (equal actions '("Create .databases.eld"))))
          (let ((sql (current-buffer)))
            (+my/database-create-connections-file)
            (let ((file (expand-file-name ".databases.eld" root)))
              (should (equal (buffer-file-name) file))
              (let ((text (with-temp-buffer (insert-file-contents file) (buffer-string))))
                (should (string-search ";; ((:name \"dev\" :backend postgres" text))
                (should (string-search "M-x +my/database-set-password" text))
                (should (string-search ":agent-write t" text)))
              (cl-letf (((symbol-function 'display-warning) (lambda (&rest _) (error "Warned"))))
                (should-not (+my/database-list root)))
              (kill-buffer (current-buffer)))
            (pcase-let ((`(,text ,_ ,actions) (+test-database--notice sql)))
              (should (string-prefix-p "No connections in .databases.eld yet" text))
              (should (equal actions '("New connection…" "Open .databases.eld"))))))))))

(ert-deftest database/notice-a-new-connection-into-the-made-file ()
  "M-x +my/database-new-connection on the file made empty: its () becomes
the connection, the comments kept; the .sql file's notice says it."
  (+test-with-reset
    (let* ((root (+test-database--project nil))
           (default-directory root)
           (+my/database-usql (+test-database--fake-usql)))
      (cl-letf (((symbol-function 'doom-project-root) (lambda (&rest _) root)))
        (write-region +my/database-connections-template nil (expand-file-name ".databases.eld" root))
        (+test-database--in root
          (+test-database--asked (list "local" "sqlite" (expand-file-name "app.db" root))
            (+my/database-new-connection))
          (should (string-search ";; Passwords: never in this file"
                                 (with-temp-buffer (insert-file-contents (expand-file-name ".databases.eld" root))
                                                   (buffer-string))))
          (should (equal (mapcar (lambda (c) (plist-get c :name)) (+my/database-list root)) '("local")))
          (should (equal +my/database-buffer-connection "local"))
          (should (string-prefix-p "Database local (SQLite, app.db)" (car (+test-database--notice)))))))))

(ert-deftest database/notice-the-connection-and-its-session ()
  "The project's only connection: its name, database and where; no
session (Open session), then its session running (Show session), then
gone again; no Choose another with one connection."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project "((:name \"local\" :backend sqlite :file \"db/app.db\"))")))
    (unwind-protect
        (+test-database--in root
          (pcase-let ((`(,text ,_ ,actions) (+test-database--notice)))
            (should (equal text "Database local (SQLite, db/app.db): no session."))
            (should (equal actions '("Open session" "Explore"))))
          (let ((session (+my/database-session (+my/database-connection))))
            (should (string-search "session open" (car (+test-database--notice))))
            (should (equal (nth 2 (+test-database--notice)) '("Show session" "Explore")))
            (set-process-query-on-exit-flag (get-buffer-process session) nil)
            (kill-buffer session)
            (should (+test-database--wait (lambda () (string-search "no session" (car (+test-database--notice))))))))
      (+test-database--kill-sessions))))

(ert-deftest database/notice-choose-among-several ()
  "Several connections, none chosen: a notice listing them (Choose
connection); chosen: its connection, with Choose another; a server's
database and where it is said."
  (let ((+my/database-usql (+test-database--fake-usql))
        (root (+test-database--project +test-database--three)))
    (+test-database--in root
      (pcase-let ((`(,text ,_ ,actions) (+test-database--notice)))
        (should (equal text "This file has no connection yet: choose one of 3 (dev, shop, local)."))
        (should (equal actions '("Choose connection"))))
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "shop")))
        (+my/database-choose-connection))
      (pcase-let ((`(,text ,_ ,actions) (+test-database--notice)))
        (should (equal text "Database shop (MySQL, shop on db.example.com:3307): no session."))
        (should (equal actions '("Open session" "Explore" "Choose another")))))))

(ert-deftest database/notice-no-usql ()
  "No usql: an error notice saying nothing reaches a database."
  (let ((+my/database-usql "no-such-usql-here")
        (root (+test-database--project +test-database--three)))
    (+test-database--in root
      (pcase-let ((`(,text ,type ,_) (+test-database--notice)))
        (should (eq type 'error))
        (should (string-search "usql isn't installed" text))))))

(ert-deftest database/notice-follows-the-file-saved ()
  "A .databases.eld saved: its project's .sql files' notices updated."
  (let* ((+my/database-usql (+test-database--fake-usql))
         (root (+test-database--project "()"))
         (file (expand-file-name ".databases.eld" root)))
    (+test-database--in root
      (should (string-prefix-p "No connections in .databases.eld yet" (car (+test-database--notice))))
      (let ((sql (current-buffer)))
        (with-current-buffer (find-file-noselect file)
          (erase-buffer)
          (insert "((:name \"local\" :backend sqlite :file \"a.db\"))")
          (save-buffer)
          (kill-buffer))
        (with-current-buffer sql
          ;; The only connection: the file's at once, as at its opening.
          (should (equal +my/database-buffer-connection "local"))
          (should (string-prefix-p "Database local" (car (+test-database--notice)))))))))

(ert-deftest database/notice-closed-stays-closed ()
  "Its ✕ closes it for good in that buffer; nil `+my/database-notices':
none."
  (let ((+my/database-usql (+test-database--fake-usql))
        (root (+test-database--project +test-database--three)))
    (+test-database--in root
      (should (+test-database--notice))
      (+my/banner-close 'database)
      (+my/database-notice-update)
      (should-not (+test-database--notice))
      (cl-letf (((symbol-function 'completing-read) (lambda (&rest _) "dev")))
        (+my/database-choose-connection))
      (should-not (+test-database--notice)))
    (let ((+my/database-notices nil))
      (+test-database--in root
        (should-not (+test-database--notice))))))

;; ====== THE CONSOLE ======

(ert-deftest database/console-key-and-pane ()
  "SPC o q opens a session; a database's session is a tiling application
\(a new pane)."
  (should (eq (lookup-key doom-leader-map "oq") #'+my/database-console))
  (+test-load "config/tiling")
  (should (equal (assq 'database +my/tiling-known-apps) '(database sql-interactive-mode +my/database-pin-mode))))

(ert-deftest database/sql-mode-keys ()
  "In a .sql buffer: sql.el's send keys send to the connection's session;
SPC m c / s / b / o."
  (require 'sql)
  (cl-flet ((command (keys)
              (let ((command (lookup-key sql-mode-map (kbd keys))))
                (or (command-remapping command nil (list sql-mode-map)) command))))
    (should (eq (command "C-c C-c") #'+my/database-run))
    (should (eq (command "C-c C-k") #'+my/database-cancel))
    (should (eq (command "C-c C-a") #'+my/database-to-agent))
    (should (eq (command "C-c C-s") #'+my/database-send-statement))
    (should (eq (command "C-c C-b") #'+my/database-send-buffer))
    (should (eq (command "C-c C-r") #'+my/database-send-region))
    (should (eq (command "C-c C-z") #'+my/database-session-show))))

(ert-deftest database/usql-a-product ()
  "usql is one of sql.el's products, once."
  (require 'sql)
  (should (assq 'usql sql-product-alist))
  (should (= (seq-count (lambda (p) (eq (car p) 'usql)) sql-product-alist) 1)))
