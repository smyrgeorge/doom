;;; $DOOMDIR/config/database/schema.el -*- lexical-binding: t; -*-
;; A connection's schema as text, for the agent (cmd/database schema), built
;; from its catalog (see THE AGENT'S SCHEMA in config/database.el). Loaded from
;; config/database.el.
;; Cached in Emacs and on disk (Doom's cache folder), by project and
;; connection: built again only when it may have changed.

;; ====== THE CACHE ======

(defvar +my/database--schemas (make-hash-table :test #'equal)
  "The schemas built: (ROOT . NAME) -> (:connection C :at TIME :text TEXT),
or (:building CALLBACKS) while one is.")

(defun +my/database--schema-key (connection)
  "CONNECTION's key in the cache: its project's root and its name."
  (cons (plist-get connection :root) (plist-get connection :name)))

(defun +my/database--schema-file (connection)
  "CONNECTION's schema on disk: in Doom's cache folder, named by its key."
  (expand-file-name (concat (md5 (format "%S" (+my/database--schema-key connection))) ".eld")
                    (expand-file-name "database-schema/" doom-cache-dir)))

(defun +my/database--schema-fresh-p (entry connection)
  "Non-nil if ENTRY (a schema built) is CONNECTION's as it is now, younger
than `+my/database-schema-max-age'."
  (and (plist-get entry :text)
       (equal (plist-get entry :connection) connection)
       (< (- (float-time) (plist-get entry :at)) +my/database-schema-max-age)))

(defun +my/database--schema-read (connection)
  "CONNECTION's schema as saved on disk, or nil."
  (let ((file (+my/database--schema-file connection)))
    (when (file-readable-p file)
      (ignore-errors
        (with-temp-buffer
          (let ((coding-system-for-read 'utf-8)) (insert-file-contents file))
          (read (current-buffer)))))))

(defun +my/database--schema-save (connection entry)
  "ENTRY, CONNECTION's schema built, saved on disk."
  (let ((file (+my/database--schema-file connection))
        (coding-system-for-write 'utf-8-unix)
        (print-length nil) (print-level nil))
    (make-directory (file-name-directory file) t)
    (with-temp-file file (prin1 entry (current-buffer)))))

(defun +my/database-schema-forget (connection)
  "CONNECTION's schema forgotten (in Emacs and on disk): built again when
next asked for. Its DDL run, the explorer's g r on it."
  (let ((key (+my/database--schema-key connection)))
    (unless (plist-get (gethash key +my/database--schemas) :building)
      (remhash key +my/database--schemas)))
  (let ((file (+my/database--schema-file connection)))
    (when (file-exists-p file) (delete-file file))))

;; ====== ITS TEXT ======

(defun +my/database-schema-text (connection everything &optional at)
  "CONNECTION's schema as text: EVERYTHING (`+my/database-catalog-everything''s)
read AT (a float time, now): a line a column (its type, PK, not null, the
foreign key's target), its indexes (not its primary key's), the tables of
its current schema by name, the others' schema.name, views marked."
  (let* ((current (plist-get everything :current))
         (tables (plist-get everything :tables))
         (views (seq-count (lambda (table) (eq (plist-get table :kind) 'view)) tables))
         (schemas (seq-uniq (mapcar (lambda (table) (plist-get table :schema)) tables))))
    (concat
     (format "%s (%s, %s): %d table%s%s. Read %s; cmd/database schema --refresh reads it again.\n"
             (plist-get connection :name) (plist-get connection :backend)
             (+my/database--explorer-where connection)
             (- (length tables) views) (if (= (- (length tables) views) 1) "" "s")
             (if (> views 0) (format ", %d view%s" views (if (= views 1) "" "s")) "")
             (format-time-string "%Y-%m-%d %H:%M" (or at (float-time))))
     (if (and current (cdr schemas)) (format "Names without a schema are %s's.\n" current) "")
     (mapconcat
      (lambda (table)
        (let ((name (if (or (null (plist-get table :schema)) (equal (plist-get table :schema) current))
                        (plist-get table :name)
                      (concat (plist-get table :schema) "." (plist-get table :name)))))
          (concat
           "\n" (if (eq (plist-get table :kind) 'view) "view " "") name
           (and (plist-get table :estimate) (format "  ~%s rows" (+my/database--thousands (plist-get table :estimate))))
           "\n"
           (mapconcat (lambda (column)
                        (concat "  " (plist-get column :name) " " (downcase (or (plist-get column :type) ""))
                                (and (plist-get column :pk) " PK")
                                (and (not (plist-get column :nullable)) (not (plist-get column :pk)) " not null")
                                (and (plist-get column :ref) (concat " → " (plist-get column :ref)))
                                "\n"))
                      (plist-get table :columns) "")
           (mapconcat (lambda (index)
                        (format "  index %s (%s)%s\n" (plist-get index :name) (plist-get index :columns)
                                (if (plist-get index :unique) " unique" "")))
                      (seq-remove (lambda (index) (plist-get index :primary)) (plist-get table :indexes)) ""))))
      tables ""))))

;; ====== ASKED FOR ======

(defun +my/database-schema (connection done &optional refresh)
  "CONNECTION's schema: DONE called with (:text TEXT :at TIME), or with
\(:error MESSAGE). Cached (in Emacs, on disk) while it's CONNECTION's as it
is now and younger than `+my/database-schema-max-age'; else (REFRESH too)
built from the catalog, Emacs not waiting. Asked for again while it's
built: answered with it."
  (when refresh (+my/database-schema-forget connection))
  (let* ((key (+my/database--schema-key connection))
         (entry (gethash key +my/database--schemas)))
    (unless (or (plist-get entry :building) (+my/database--schema-fresh-p entry connection))
      (let ((saved (+my/database--schema-read connection)))
        (when (+my/database--schema-fresh-p saved connection)
          (puthash key saved +my/database--schemas)
          (setq entry saved))))
    (cond
     ((+my/database--schema-fresh-p entry connection)
      (funcall done (list :text (plist-get entry :text) :at (plist-get entry :at))))
     ((plist-get entry :building)
      (puthash key (list :building (append (plist-get entry :building) (list done))) +my/database--schemas))
     (t
      (puthash key (list :building (list done)) +my/database--schemas)
      (+my/database-catalog-everything
       connection
       (lambda (everything)
         (let ((waiting (plist-get (gethash key +my/database--schemas) :building))
               (answer nil))
           (if (plist-get everything :error)
               (progn (remhash key +my/database--schemas)
                      (setq answer everything))
             (let* ((at (float-time))
                    (built (list :connection connection :at at
                                 :text (+my/database-schema-text connection everything at))))
               (puthash key built +my/database--schemas)
               (ignore-errors (+my/database--schema-save connection built))
               (setq answer (list :text (plist-get built :text) :at at))))
           (dolist (callback waiting) (funcall callback answer)))))))))

(defun +my/database-show-schema (connection &optional refresh)
  "CONNECTION's schema as the agent gets it (cmd/database schema), in a
buffer; REFRESH (C-u): built again first."
  (interactive (list (+my/database-read-connection "Schema of: ") current-prefix-arg))
  (+my/database-schema
   connection
   (lambda (answer)
     (if (plist-get answer :error)
         (message "%s: %s" (plist-get connection :name) (plist-get answer :error))
       (with-current-buffer (get-buffer-create (format "*Database schema: %s*" (plist-get connection :name)))
         (let ((inhibit-read-only t))
           (erase-buffer)
           (insert (plist-get answer :text))
           (goto-char (point-min))
           (view-mode-enter nil #'kill-buffer))
         (pop-to-buffer (current-buffer)))))
   refresh))
