;;; $DOOMDIR/config/database/diagram.el -*- lexical-binding: t; -*-
;; An ER diagram of a schema, or of a table and its neighbours: a Mermaid
;; erDiagram built from the catalog, in a mermaid-mode buffer with its
;; preview beside it (see ER DIAGRAMS in config/database.el). Loaded from
;; config/database.el.

(declare-function mermaid-mode "mermaid-mode")
(declare-function +my/mermaid-preview-show "preview")

;; ====== ITS TEXT ======

(defconst +my/database-er-max-size 45000
  "The largest diagram drawn with every column: Mermaid refuses a text
over 50000 characters (its maxTextSize). Larger: only the keys' columns.")

(defun +my/database--er-word (text fallback)
  "TEXT as a word Mermaid reads in an entity's attributes: what isn't a
letter, a digit, _ or - (a type's ( ) [ ] , too) made _; starting with a
letter (FALLBACK before it, else); empty: FALLBACK."
  (let ((word (replace-regexp-in-string "[^][[:alnum:]_(),-]+" "_" (string-trim (or text "")))))
    (cond ((string-empty-p word) fallback)
          ((string-match-p "\\`[[:alpha:]]" word) word)
          (t (concat fallback "_" word)))))

(defun +my/database--er-entity (table current)
  "TABLE's (a plist: :schema :name) entity in the diagram: (ID . LABEL),
LABEL nil when ID is its name. Its schema's name before it unless it's
CURRENT's; an odd name quoted."
  (let* ((schema (plist-get table :schema))
         (name (plist-get table :name))
         (shown (if (or (null schema) (equal schema current)) name (concat schema "." name))))
    (if (string-match-p "\\`[[:alpha:]_][[:alnum:]_]*\\'" shown)
        (cons shown nil)
      (cons (replace-regexp-in-string "[^[:alnum:]_]" "_" shown) shown))))

(defun +my/database--er-key (table)
  "TABLE's key in the diagram's tables: (SCHEMA . NAME)."
  (cons (plist-get table :schema) (plist-get table :name)))

(defun +my/database--er-unique-p (table columns)
  "Non-nil if COLUMNS (names) are TABLE's primary key or a unique index's,
exactly: a foreign key on them points at one row from one row."
  (let ((wanted (sort (copy-sequence columns) #'string<)))
    (or (equal wanted (sort (delq nil (mapcar (lambda (column) (and (plist-get column :pk) (plist-get column :name)))
                                              (plist-get table :columns)))
                            #'string<))
        (seq-some (lambda (index)
                    (and (plist-get index :unique)
                         (equal wanted (sort (split-string (plist-get index :columns) ", *" t) #'string<))))
                  (plist-get table :indexes)))))

(defun +my/database--er-attributes (table keys-only)
  "TABLE's attribute lines: a column each (type, name, PK / FK, \"null\"
when it may be); KEYS-ONLY: only its keys' columns."
  (let ((fk-columns (apply #'append (mapcar (lambda (key) (plist-get key :column-list))
                                            (plist-get table :foreign-keys)))))
    (mapconcat
     (lambda (column)
       (let* ((name (plist-get column :name))
              (keys (delq nil (list (and (plist-get column :pk) "PK")
                                    (and (member name fk-columns) "FK")))))
         (when (or keys (not keys-only))
           (concat "    " (+my/database--er-word (downcase (or (plist-get column :type) "")) "any")
                   " " (+my/database--er-word name "c")
                   (if keys (concat " " (string-join keys ", ")) "")
                   "\n"))))
     (plist-get table :columns) "")))

(defun +my/database--er-relations (tables entities)
  "The relationship lines among TABLES (ENTITIES: key -> (ID . LABEL)): a
foreign key each whose target is there, the parent's side one (zero or
one when its columns may be null), the child's many (zero or one when
they're unique), labelled with its columns."
  (let ((by-key (make-hash-table :test #'equal)))
    (dolist (table tables) (puthash (+my/database--er-key table) table by-key))
    (mapconcat
     (lambda (table)
       (mapconcat
        (lambda (key)
          (let* ((target (cons (plist-get key :ref-schema) (plist-get key :ref-table)))
                 (parent (gethash target entities))
                 (columns (plist-get key :column-list))
                 (nullable (seq-some (lambda (column)
                                       (and (member (plist-get column :name) columns) (plist-get column :nullable)))
                                     (plist-get table :columns))))
            (when parent
              (format "  %s %s--%s %s : \"%s\"\n"
                      (car parent) (if nullable "|o" "||")
                      (if (+my/database--er-unique-p table columns) "o|" "o{")
                      (car (gethash (+my/database--er-key table) entities))
                      (string-replace "\"" "'" (string-join columns ", "))))))
        (plist-get table :foreign-keys) ""))
     tables "")))

(defun +my/database-er-text (tables &optional current title keys-only)
  "TABLES (plists as `+my/database-catalog-everything' has them) as a
Mermaid erDiagram: an entity each with its columns (KEYS-ONLY: only its
keys'), a relationship a foreign key between them. CURRENT: the schema
whose tables go by their name alone. TITLE: a %% comment first."
  (let ((entities (make-hash-table :test #'equal)))
    (dolist (table tables)
      (puthash (+my/database--er-key table) (+my/database--er-entity table current) entities))
    (concat
     (if title (format "%%%% %s\n" title) "")
     "erDiagram\n"
     (mapconcat (lambda (table)
                  (let ((entity (gethash (+my/database--er-key table) entities)))
                    (concat "  " (car entity)
                            (if (cdr entity) (format "[\"%s\"]" (string-replace "\"" "'" (cdr entity))) "")
                            " {\n" (+my/database--er-attributes table keys-only) "  }\n")))
                tables "")
     (+my/database--er-relations tables entities))))

;; ====== WHICH TABLES ======

(defun +my/database-er-tables (everything &optional schema table)
  "The tables of EVERYTHING (`+my/database-catalog-everything''s) drawn:
SCHEMA's TABLE and its neighbours (the tables it refers to, those
referring to it) when TABLE is given; else SCHEMA's every table; else the
current schema's (none: every schema's). Views left out."
  (let* ((tables (seq-filter (lambda (each) (eq (plist-get each :kind) 'table))
                             (plist-get everything :tables)))
         (schema (or schema (plist-get everything :current))))
    (if table
        (let* ((focus (or (seq-find (lambda (each)
                                      (and (equal (plist-get each :name) table)
                                           (or (null schema) (equal (plist-get each :schema) schema))))
                                    tables)
                          (user-error "No table %s here" table)))
               (key (+my/database--er-key focus))
               (refers (mapcar (lambda (fk) (cons (plist-get fk :ref-schema) (plist-get fk :ref-table)))
                               (plist-get focus :foreign-keys))))
          (seq-filter (lambda (each)
                        (or (eq each focus)
                            (member (+my/database--er-key each) refers)
                            (seq-some (lambda (fk) (equal (cons (plist-get fk :ref-schema) (plist-get fk :ref-table)) key))
                                      (plist-get each :foreign-keys))))
                      tables))
      (or (and schema (seq-filter (lambda (each) (equal (plist-get each :schema) schema)) tables))
          (and (null schema) tables)))))

;; ====== SHOWN ======

(defun +my/database-er-diagram-text (connection everything &optional schema table)
  "CONNECTION's diagram (see `+my/database-er-tables'), its text: every
column if it fits Mermaid's limit, else only the keys'. A user error with
no table to draw, or too many even so."
  (let* ((schema (or schema (plist-get everything :current)))
         (tables (or (+my/database-er-tables everything schema table)
                     (user-error "%s: no tables in %s" (plist-get connection :name) (or schema "it"))))
         (title (format "%s · %s%s · %d table%s · read %s" (plist-get connection :name)
                        (or schema "every schema") (if table (format " · %s and its neighbours" table) "")
                        (length tables) (if (cdr tables) "s" "") (format-time-string "%Y-%m-%d %H:%M")))
         (text (+my/database-er-text tables schema title)))
    (when (> (length text) +my/database-er-max-size)
      (setq text (+my/database-er-text tables schema (concat title " · only the keys' columns") t)))
    (when (> (length text) +my/database-er-max-size)
      (user-error "%s: %d tables are too many for one diagram: E on a table draws it and its neighbours"
                  (plist-get connection :name) (length tables)))
    text))

(defun +my/database-show-er (connection text &optional what)
  "TEXT (a Mermaid erDiagram, CONNECTION's: of WHAT) in a mermaid-mode
buffer of its own, in the window of your work, its preview beside it.
Yours to edit (the preview follows) and save (a .mmd)."
  (let ((buffer (get-buffer-create (format "*ER: %s%s*" (plist-get connection :name)
                                           (if what (concat " · " what) "")))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert text)
        (unless (derived-mode-p 'mermaid-mode) (mermaid-mode))
        (goto-char (point-min))
        (set-buffer-modified-p nil)))
    (select-window (+my/database--work-window))
    (switch-to-buffer buffer)
    (when (fboundp '+my/mermaid-preview-show)
      (with-current-buffer buffer (+my/mermaid-preview-show)))
    buffer))

(defun +my/database-er-diagram (connection &optional schema table)
  "An ER diagram of CONNECTION's SCHEMA (nil: the one it's in), or of its
TABLE and its neighbours: read from its catalog (read only, Emacs not
waiting), drawn as a Mermaid erDiagram beside its text (see ER DIAGRAMS
in config/database.el). Interactively, C-u: a table asked for."
  (interactive
   (let ((connection (+my/database-read-connection "ER diagram of: ")))
     (list connection nil (and current-prefix-arg
                               (let ((name (string-trim (read-string "Its table (and its neighbours): "))))
                                 (unless (string-empty-p name) name))))))
  (message "Reading %s's catalog…" (plist-get connection :name))
  (+my/database-catalog-everything
   connection
   (lambda (everything)
     (if (plist-get everything :error)
         (message "%s: %s" (plist-get connection :name) (plist-get everything :error))
       (condition-case err
           (let ((schema (or schema (plist-get everything :current))))
             (+my/database-show-er connection (+my/database-er-diagram-text connection everything schema table)
                                   (or table schema))
             (message nil))
         (user-error (message "%s" (error-message-string err))))))))
