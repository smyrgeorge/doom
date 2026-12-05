;;; $DOOMDIR/config/database/notices.el -*- lexical-binding: t; -*-
;; A .sql file's notice: its connection and session, or what it lacks to
;; reach a database (see NOTICES in config/database.el). Loaded from
;; config/database.el.

(declare-function +my/banner-show "show")
(declare-function +my/banner-close "show")
(declare-function +my/banner-shown-p "show")

;; ====== WHAT IT SAYS ======

(defvar-local +my/database--notice-shown nil
  "In a .sql buffer: non-nil while its notice is shown by us; its notice
gone then (closed by its ✕): no notice in the buffer any more.")

(defvar-local +my/database--notice-closed nil
  "In a .sql buffer: non-nil once its notice was closed by its ✕.")

(defvar +my/database--notice-adopting nil
  "The .sql buffer whose notice took the project's only connection as its
own, while it does (`+my/database-use' updates the notice).")

(defconst +my/database--backend-names '((postgres . "PostgreSQL") (mysql . "MySQL") (sqlite . "SQLite"))
  "Each :backend as it's said.")

(defun +my/database--describe (connection)
  "CONNECTION in a few words: its name, database and where it is."
  (let ((root (plist-get connection :root)))
    (format "%s (%s, %s)" (plist-get connection :name)
            (alist-get (plist-get connection :backend) +my/database--backend-names)
            (if (eq (plist-get connection :backend) 'sqlite)
                (let ((file (plist-get connection :file)))
                  (if (and root (string-prefix-p root file)) (file-relative-name file root) (abbreviate-file-name file)))
              (concat (or (plist-get connection :database) "")
                      " on " (or (plist-get connection :host) "localhost")
                      (if (plist-get connection :port) (format ":%s" (plist-get connection :port)) ""))))))

(defun +my/database--notice ()
  "What the current .sql buffer's notice says: (TYPE TEXT ACTIONS), or nil
for none."
  (let* ((root (+my/database-root))
         (file (and root (expand-file-name +my/database-connections-file root)))
         (connections (+my/database-list root))
         (connection (and +my/database-buffer-connection
                          (+my/database-find +my/database-buffer-connection root))))
    (cond
     ((and (null connections) (not (and file (file-exists-p file))))
      (list 'info "No database connections in this project: create .databases.eld at its root, then run SQL here."
            '(("Create .databases.eld" . +my/database-create-connections-file))))
     ((null connections)
      (list 'info "No connections in .databases.eld yet: add one to run SQL here."
            '(("New connection…" . +my/database-new-connection)
              ("Open .databases.eld" . +my/database-open-connections-file))))
     ((not (executable-find +my/database-usql))
      (list 'error "usql isn't installed: nothing here reaches a database. scripts/tools.sh installs it." nil))
     ((and connection (process-live-p +my/database--run))
      (list 'info (format "Running on %s: %s." (plist-get connection :name)
                          (+my/database-duration (- (float-time) (process-get +my/database--run 'started))))
            '(("Cancel" . +my/database-cancel))))
     ((null connection)
      (list 'info (format "This file has no connection yet: choose one of %d (%s)." (length connections)
                          (mapconcat (lambda (c) (plist-get c :name)) connections ", "))
            '(("Choose connection" . +my/database-choose-connection))))
     (t
      (let ((running (+my/database-session-buffer connection)))
        (list 'info
              (format "Database %s: %s." (+my/database--describe connection)
                      (if running "session open" "no session"))
              (append (if running
                          '(("Show session" . +my/database-session-show))
                        '(("Open session" . +my/database-session-show)))
                      '(("Explore" . +my/database-explorer-show))
                      (and (cdr connections)
                           '(("Choose another" . +my/database-choose-connection))))))))))

(defun +my/database-notice-update ()
  "The current .sql buffer's notice, as things are now (see NOTICES in
config/database.el): shown, replaced in place, or closed; none once its ✕
closed it."
  ;; No connection yet, the project's only one now (just added): it.
  (when-let* (((and buffer-file-name (derived-mode-p 'sql-mode) (not +my/database-buffer-connection)))
              (connections (ignore-errors (+my/database-list)))
              ((null (cdr connections)))
              ((not (eq +my/database--notice-adopting (current-buffer)))))
    (let ((+my/database--notice-adopting (current-buffer)))
      (+my/database-use (car connections))))
  (when (and +my/database-notices buffer-file-name (derived-mode-p 'sql-mode)
             (fboundp '+my/banner-show))
    ;; Shown by us and gone: its ✕ closed it.
    (when (and +my/database--notice-shown (not (+my/banner-shown-p 'database)))
      (setq +my/database--notice-closed t
            +my/database--notice-shown nil))
    (unless +my/database--notice-closed
      (pcase (ignore-errors (+my/database--notice))
        (`(,type ,text ,actions)
         (+my/banner-show 'database text :type type :actions actions)
         (setq +my/database--notice-shown t))
        (_ (when (+my/banner-shown-p 'database)
             (+my/banner-close 'database))
           (setq +my/database--notice-shown nil))))))

(defun +my/database-notices-update (&optional root)
  "Every .sql buffer's notice (ROOT's project's only, if given) updated."
  (dolist (buffer (buffer-list))
    (when (and (buffer-local-value 'buffer-file-name buffer)
               (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'sql-mode))
      (with-current-buffer buffer
        (when (or (null root) (equal (+my/database-root) (file-name-as-directory (expand-file-name root))))
          (+my/database-notice-update))))))

;; Its connections file saved (made, edited): its .sql buffers' notices.
(defun +my/database--connections-saved-h ()
  "After a save: the file a .databases.eld, its project's .sql buffers'
notices updated."
  (when (and buffer-file-name
             (equal (file-name-nondirectory buffer-file-name) +my/database-connections-file))
    (+my/database-notices-update (file-name-directory buffer-file-name))))

(add-hook 'after-save-hook #'+my/database--connections-saved-h)

;; ====== ITS ACTIONS ======

(defconst +my/database-connections-template
  ";; This project's database connections, for its .sql files, their usql
;; sessions and your coding agent (docs/database.md). A list of plists, one
;; per connection, read never evaluated. Safe to commit: no passwords here.
;;
;; Examples (uncomment one, change it, save):
;;
;; ((:name \"dev\" :backend postgres :host \"localhost\" :port 5432
;;   :database \"app\" :user \"app\" :params (:sslmode \"disable\"))
;;  (:name \"shop\" :backend mysql :host \"localhost\" :port 3306
;;   :database \"shop\" :user \"me\")
;;  (:name \"local\" :backend sqlite :file \"db/app.sqlite\"))
;;
;;   :name           what you pick it by
;;   :backend        postgres, mysql or sqlite
;;   :file           a SQLite file, relative to this folder
;;   :params         the driver's own settings (TLS: PostgreSQL's sslmode,
;;                   MySQL's tls)
;;   :agent nil      keep it from your coding agent (production)
;;   :agent-write t  your agent may change its data, each change after you
;;                   confirm it (default: read only)
;;   :browse-limit N the rows a table opened in the explorer (SPC o Q)
;;                   shows at a time (default: 500)
;;
;; Passwords: never in this file. Each goes in your system's keyring (macOS's
;; Keychain, Linux's Secret Service) by its connection's :host, :user and
;; :port: M-x +my/database-set-password, which asks for it twice, unseen.
;; M-x +my/database-forget-password deletes it. M-x
;; +my/database-new-connection adds a connection here and asks for its
;; password too. A database that needs none (SQLite, a local trust): nothing
;; to do.

()
"
  "What a new .databases.eld holds: help in comments, no connection.")

(defun +my/database-create-connections-file ()
  "Make the project's .databases.eld at its root (the repository's; the
file's folder outside one): help and samples in comments, no connection;
opened."
  (interactive)
  (let* ((root (file-name-as-directory
                (expand-file-name (or (and (fboundp 'doom-project-root) (doom-project-root))
                                      default-directory))))
         (file (expand-file-name +my/database-connections-file root)))
    (unless (file-exists-p file)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region +my/database-connections-template nil file nil 'silent)))
    (+my/database-notices-update root)
    (when (fboundp '+my/database-explorer-update)
      (+my/database-explorer-update root))
    (find-file file)
    (goto-char (point-min))
    (when (re-search-forward "^;; ((:name" nil t)
      (beginning-of-line))
    (message "%s: uncomment a sample and change it, or M-x +my/database-new-connection"
             (abbreviate-file-name file))))

(defun +my/database-open-connections-file ()
  "Open the project's .databases.eld."
  (interactive)
  (find-file (expand-file-name +my/database-connections-file
                               (or (+my/database-root) (user-error "Not in a project")))))
