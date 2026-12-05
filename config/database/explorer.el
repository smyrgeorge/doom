;;; $DOOMDIR/config/database/explorer.el -*- lexical-binding: t; -*-
;; The project's databases in a side window: a tree of its connections,
;; schemas, tables, functions, procedures, sequences, triggers, a table's
;; columns, indexes and foreign keys, read when opened; a definition (see
;; THE EXPLORER in config/database.el). Loaded from config/database.el.
;; Drawn again whole from what's open and what's read (a few lines:
;; quick), its line at point kept.

(declare-function +my/database-open-table-view "table")
(declare-function +my/database-browse-limit "table")
(declare-function sql-set-product "sql")

;; ====== ITS STATE ======
;; A node is a path: ("dev") a connection, ("dev" "public") a schema,
;; ("dev" "public" :tables) its tables (:views its views, :functions,
;; :procedures, :sequences, :triggers its other objects, an object's line
;; ("dev" "public" :functions "name(arguments)")), ("dev" "public"
;; "orders") a table, then :indexes, :foreign-keys under it. What's read
;; is kept by the path it was read for: a connection's schemas at (NAME),
;; a schema's tables and other objects at (NAME SCHEMA) (:tables :objects),
;; a table's columns... at (NAME SCHEMA TABLE), each (:loading TIME),
;; (:error MESSAGE) or (:value VALUE).

(defvar-local +my/database-explorer--root nil
  "In the explorer: its project's root.")

(defvar-local +my/database-explorer--open nil
  "In the explorer: the nodes open (paths).")

(defvar-local +my/database-explorer--read nil
  "In the explorer: what's been read, a hash table: path -> state.")

(defvar-local +my/database-explorer--connections nil
  "In the explorer: the connections as it last drew them (plists): one
changed since (its host, its database...), what was read of it is
dropped.")

(defvar-local +my/database-explorer--timer nil
  "In the explorer: its next drawing, while something's being read.")

(defconst +my/database-explorer-name "*Database explorer: %s*"
  "The explorer's buffer's name, its project's (a folder's name).")

;; ====== READING ======

(defun +my/database--explorer-connection (name)
  "The connection NAME of the explorer's project, or nil."
  (+my/database-find name +my/database-explorer--root))

(defun +my/database--explorer-ensure (path)
  "What PATH needs read (a connection's schemas, a schema's tables, a
table's columns...), started if it isn't: drawn again once it comes."
  (unless (gethash path +my/database-explorer--read)
    (when-let* ((connection (+my/database--explorer-connection (car path))))
      (puthash path (list :loading (float-time)) +my/database-explorer--read)
      (let* ((explorer (current-buffer))
             (done (lambda (value)
                    (when (buffer-live-p explorer)
                      (with-current-buffer explorer
                        ;; Read again meanwhile (g r): this one's stale.
                        (when (eq (car (gethash path +my/database-explorer--read)) :loading)
                          (puthash path (if (plist-get value :error) value (list :value value))
                                   +my/database-explorer--read)
                          (when (= (length path) 1)
                            (+my/database--explorer-open-current path value))
                          (+my/database-explorer--draw)))))))
        (pcase (length path)
          (1 (+my/database-catalog-schemas connection done))
          (2 (+my/database-catalog-schema-contents connection (nth 1 path) done))
          (3 (+my/database-catalog-table connection (nth 1 path) (nth 2 path) done)))))))

(defun +my/database--explorer-open-current (path value)
  "A connection (PATH) read, its schemas VALUE: the schema it's in opened,
and its tables (the only one, else the current one)."
  (let* ((schemas (plist-get value :schemas))
         (schema (cond ((null (cdr schemas)) (car schemas))
                       ((member (plist-get value :current) schemas) (plist-get value :current)))))
    (when schema
      (dolist (node (list (list (car path) schema) (list (car path) schema :tables)))
        (cl-pushnew node +my/database-explorer--open :test #'equal)))))

(defun +my/database--explorer-state (path)
  "What's read for PATH: (:loading TIME), (:error MESSAGE), (:value VALUE),
or nil."
  (gethash path +my/database-explorer--read))

(defun +my/database--explorer-forget (path)
  "What was read for PATH and under it forgotten (read again when shown)."
  (let (keys)
    (maphash (lambda (key _) (when (equal (seq-take key (length path)) path) (push key keys)))
             +my/database-explorer--read)
    (dolist (key keys) (remhash key +my/database-explorer--read))))

;; ====== DRAWING ======

(defface +my/database-explorer-connection
  '((t :inherit font-lock-keyword-face :weight bold))
  "An open connection's name and dot in the explorer.")

(defface +my/database-explorer-schema
  '((t :inherit font-lock-function-name-face))
  "A schema's name in the explorer.")

(defun +my/database--explorer-spinner ()
  "The spinner's frame now."
  (propertize (aref +my/database--spinner-frames (mod (floor (* 8 (float-time))) (length +my/database--spinner-frames)))
              'face 'warning))

(defun +my/database--explorer-where (connection)
  "Where CONNECTION is, in a few words: postgres · localhost:5432/app,
sqlite · db/app.sqlite."
  (concat (symbol-name (plist-get connection :backend)) " · "
          (if (eq (plist-get connection :backend) 'sqlite)
              (let ((file (plist-get connection :file))
                    (root (plist-get connection :root)))
                (if (and root (file-in-directory-p file root)) (file-relative-name file root) (abbreviate-file-name file)))
            (concat (or (plist-get connection :host) "localhost")
                    (and (plist-get connection :port) (format ":%s" (plist-get connection :port)))
                    (and (plist-get connection :database) (concat "/" (plist-get connection :database)))))))

(defun +my/database--explorer-line (path kind depth text &optional right properties)
  "A line of the tree: TEXT indented DEPTH levels, RIGHT at the window's
right, the node PATH and its KIND (and PROPERTIES) on it."
  (insert (apply #'propertize
                 (concat (make-string (* 2 depth) ?\s) text
                         (and right (concat (propertize " " 'display `(space :align-to (- right ,(1+ (string-width right)))))
                                            right))
                         "\n")
                 '+my/database-node path '+my/database-kind kind
                 properties)))

(defun +my/database--explorer-arrow (path)
  "PATH's arrow: ▾ open, ▸ closed."
  (if (member path +my/database-explorer--open) "▾" "▸"))

(defun +my/database--explorer-loading (state)
  "STATE's words after its node's name while it's being read: the spinner,
the seconds; nil once it's read."
  (when (eq (car state) :loading)
    (concat "  " (+my/database--explorer-spinner) " "
            (propertize (format "loading… %d s" (floor (- (float-time) (plist-get state :loading)))) 'face 'shadow))))

(defun +my/database--explorer-failed (path depth state)
  "STATE's error under PATH's node, if it failed, DEPTH levels in."
  (when (eq (car state) :error)
    (let ((message (plist-get state :error)))
      (+my/database--explorer-line path 'error depth
                                   (propertize (concat "✖ " (car (split-string message "\n"))) 'face 'error)
                                   nil (list 'help-echo message)))))

(defun +my/database--explorer-draw-connection (connection)
  "CONNECTION's lines: its own, then (open) its schemas'."
  (let* ((name (plist-get connection :name))
         (path (list name))
         (open (member path +my/database-explorer--open))
         (state (and open (progn (+my/database--explorer-ensure path) (+my/database--explorer-state path)))))
    (+my/database--explorer-line
     path 'connection 0
     (concat (propertize (+my/database--explorer-arrow path) 'face (if open '+my/database-explorer-connection 'default))
             " "
             (propertize "●" 'face (pcase (car state)
                                     (:value '+my/database-explorer-connection)
                                     (:error 'error)
                                     (_ 'shadow)))
             " " (propertize name 'face (if open '+my/database-explorer-connection 'bold))
             "  " (propertize (+my/database--explorer-where connection) 'face 'shadow)
             (+my/database--explorer-loading state))
     nil (list 'help-echo (format "%s\nRET or TAB: open / close" (+my/database--explorer-where connection))
               ;; A little room above each connection.
               'line-height 1.45))
    (+my/database--explorer-failed path 1 state)
    (when (eq (car state) :value)
      (dolist (schema (plist-get (plist-get state :value) :schemas))
        (+my/database--explorer-draw-schema connection schema)))))

(defun +my/database--explorer-draw-schema (connection schema)
  "SCHEMA's lines (CONNECTION's): its own, then (open) its tables and
views, functions, procedures, sequences and triggers, each kind under a
line of its own (none: no line)."
  (let* ((name (plist-get connection :name))
         (path (list name schema))
         (open (member path +my/database-explorer--open))
         (state (and open (progn (+my/database--explorer-ensure path) (+my/database--explorer-state path)))))
    (+my/database--explorer-line path 'schema 1
                                 (concat (+my/database--explorer-arrow path) " "
                                         (propertize schema 'face '+my/database-explorer-schema)
                                         (+my/database--explorer-loading state)))
    (+my/database--explorer-failed path 2 state)
    (when (eq (car state) :value)
      (let* ((value (plist-get state :value))
             (tables (seq-filter (lambda (table) (eq (plist-get table :kind) 'table)) (plist-get value :tables)))
             (views (seq-filter (lambda (table) (eq (plist-get table :kind) 'view)) (plist-get value :tables)))
             (objects (plist-get value :objects)))
        (unless (or tables views objects)
          (+my/database--explorer-line path 'empty 2 (propertize "no tables" 'face 'shadow)))
        (dolist (group (list (list :tables "Tables" tables) (list :views "Views" views)))
          (when (nth 2 group)
            (let ((group-path (append path (list (car group)))))
              (+my/database--explorer-line group-path 'group 2
                                           (concat (+my/database--explorer-arrow group-path) " " (nth 1 group) " "
                                                   (propertize (number-to-string (length (nth 2 group))) 'face 'shadow)))
              (when (member group-path +my/database-explorer--open)
                (dolist (table (nth 2 group))
                  (+my/database--explorer-draw-table connection schema table))))))
        (dolist (kind +my/database-object-kinds)
          (when-let* ((items (seq-filter (lambda (object) (eq (plist-get object :kind) (car kind))) objects)))
            (let ((group-path (append path (list (intern (format ":%ss" (car kind)))))))
              (+my/database--explorer-line group-path 'group 2
                                           (concat (+my/database--explorer-arrow group-path) " " (cdr kind) " "
                                                   (propertize (number-to-string (length items)) 'face 'shadow)))
              (when (member group-path +my/database-explorer--open)
                (dolist (object items)
                  (+my/database--explorer-draw-object group-path object))))))))))

(defun +my/database--explorer-draw-object (group-path object)
  "OBJECT's line (a function, procedure, sequence or trigger: a plist, see
`+my/database--catalog-object-rows') under GROUP-PATH: its name, its
arguments and result (a trigger: when it fires) in grey."
  (let ((arguments (plist-get object :arguments))
        (detail (plist-get object :detail)))
    (+my/database--explorer-line
     (append group-path (list (concat (plist-get object :name) "(" (or arguments "") ")")))
     'object 3
     (concat "  " (plist-get object :name)
             (pcase (plist-get object :kind)
               ((or 'function 'procedure)
                (concat (propertize (concat "(" (or arguments "") ")") 'face 'shadow)
                        (and detail (propertize (concat " → " (downcase detail)) 'face 'font-lock-type-face))))
               ('trigger (and detail (propertize (concat "  " detail) 'face 'shadow)))))
     nil (list '+my/database-object object
               'help-echo (format "%s %s\nRET: its definition" (plist-get object :kind) (plist-get object :name))))))

(defun +my/database--explorer-draw-table (connection schema table)
  "TABLE's lines (a plist: :name :kind :estimate; SCHEMA's on
CONNECTION's): its own, its estimated rows at the right; then (open) its
columns, indexes and foreign keys."
  (let* ((path (list (plist-get connection :name) schema (plist-get table :name)))
         (open (member path +my/database-explorer--open))
         (state (and open (progn (+my/database--explorer-ensure path) (+my/database--explorer-state path))))
         (estimate (plist-get table :estimate)))
    (+my/database--explorer-line path 'table 3
                                 (concat (+my/database--explorer-arrow path) " "
                                         (if open (propertize (plist-get table :name) 'face 'bold) (plist-get table :name))
                                         (+my/database--explorer-loading state))
                                 (and estimate (propertize (concat "~" (+my/database--thousands estimate)) 'face 'shadow))
                                 (list '+my/database-table table
                                       'help-echo (format "%s %s\nRET: its rows · TAB, l or a click on ▸: its columns"
                                                          (plist-get table :kind) (plist-get table :name))))
    (+my/database--explorer-failed path 4 state)
    (when (eq (car state) :value)
      (let* ((value (plist-get state :value))
             (columns (plist-get value :columns))
             (width (apply #'max 0 (mapcar (lambda (column) (string-width (plist-get column :name))) columns))))
        (dolist (column columns)
          (+my/database--explorer-line
           path 'column 4
           (concat (if (plist-get column :pk) (propertize "PK " 'face 'warning) "   ")
                   (string-pad (plist-get column :name) (+ width 2))
                   (propertize (downcase (or (plist-get column :type) "")) 'face 'shadow)
                   (and (plist-get column :ref)
                        (propertize (concat " → " (plist-get column :ref)) 'face 'font-lock-constant-face)))
           nil (list 'help-echo (format "%s %s%s%s" (plist-get column :name) (plist-get column :type)
                                        (if (plist-get column :nullable) ", null" ", not null")
                                        (if (plist-get column :default)
                                            (concat ", default " (plist-get column :default)) "")))))
        (dolist (group (list (list :indexes "Indexes" (plist-get value :indexes))
                             (list :foreign-keys "Foreign keys" (plist-get value :foreign-keys))))
          (when (nth 2 group)
            (let ((group-path (append path (list (car group)))))
              (+my/database--explorer-line group-path 'group 4
                                           (concat (+my/database--explorer-arrow group-path) " " (nth 1 group) " "
                                                   (propertize (number-to-string (length (nth 2 group))) 'face 'shadow)))
              (when (member group-path +my/database-explorer--open)
                (dolist (item (nth 2 group))
                  (+my/database--explorer-line
                   group-path 'item 5
                   (if (eq (car group) :indexes)
                       (concat (plist-get item :name) "  "
                               (propertize (concat "(" (plist-get item :columns) ")") 'face 'shadow)
                               (and (plist-get item :unique) (propertize " unique" 'face 'shadow)))
                     (concat (plist-get item :name) "  "
                             (propertize (plist-get item :columns) 'face 'shadow)
                             (propertize (concat " → " (plist-get item :ref)) 'face 'font-lock-constant-face)))))))))))))

(defun +my/database--explorer-draw-empty ()
  "No connections: said, with what makes one."
  (let* ((root +my/database-explorer--root)
         (file (and root (expand-file-name +my/database-connections-file root)))
         (button (lambda (label command)
                   (insert-text-button label 'action (lambda (_)
                                                       ;; In the window of your work, for the project's
                                                       ;; root (not that window's buffer's).
                                                       (select-window (+my/database--work-window))
                                                       (with-temp-buffer
                                                         (setq default-directory root)
                                                         (call-interactively command)))
                                       'follow-link t)
                   (insert "  "))))
    (insert (propertize (if (and file (file-exists-p file))
                            " No connections in .databases.eld yet.\n\n "
                          " No database connections in this project.\n\n ")
                        'face 'shadow))
    (if (and file (file-exists-p file))
        (funcall button "Open .databases.eld" #'+my/database-open-connections-file)
      (funcall button "Create .databases.eld" #'+my/database-create-connections-file))
    (funcall button "New connection…" #'+my/database-new-connection)
    (insert "\n")))

(defun +my/database-explorer--draw ()
  "The explorer drawn again: its connections (forgetting what was read of
one that changed), what's open of them; its line at point kept; drawn
again soon while something's being read."
  (let* ((connections (+my/database-list +my/database-explorer--root))
         (window (get-buffer-window (current-buffer) t))
         ;; The window's point: the buffer's is another while it isn't selected.
         (node (save-excursion
                 (goto-char (if window (window-point window) (point)))
                 (get-text-property (line-beginning-position) '+my/database-node)))
         (start-line (and window (count-lines (point-min) (window-start window))))
         (inhibit-read-only t))
    ;; A connection changed or gone: what was read of it forgotten.
    (dolist (old +my/database-explorer--connections)
      (unless (equal old (seq-find (lambda (c) (equal (plist-get c :name) (plist-get old :name))) connections))
        (+my/database--explorer-forget (list (plist-get old :name)))))
    (setq +my/database-explorer--connections connections)
    (erase-buffer)
    (if (null connections)
        (+my/database--explorer-draw-empty)
      (mapc #'+my/database--explorer-draw-connection connections))
    ;; Back to its node's line, else where it was.
    (goto-char (point-min))
    (when node
      (let ((match (text-property-search-forward '+my/database-node node #'equal)))
        (goto-char (if match (prop-match-beginning match) (point-min)))))
    (when (and window start-line)
      (set-window-start window (save-excursion (goto-char (point-min)) (forward-line start-line) (point)) t)
      (set-window-point window (point)))
    ;; While something's being read: its spinner, again soon.
    (when (timerp +my/database-explorer--timer)
      (cancel-timer +my/database-explorer--timer))
    (setq +my/database-explorer--timer
          (let (loading)
            (maphash (lambda (_ state) (when (eq (car state) :loading) (setq loading t)))
                     +my/database-explorer--read)
            (and loading
                 (let ((explorer (current-buffer)))
                   (run-at-time 0.25 nil
                                (lambda ()
                                  (when (buffer-live-p explorer)
                                    (with-current-buffer explorer
                                      (setq +my/database-explorer--timer nil)
                                      (+my/database-explorer--draw)))))))))))

(defun +my/database-explorer--header ()
  "The explorer's header line: DATABASES, its project and connections at
the right (the project's name cut to fit)."
  (let* ((count (format " · %d " (length +my/database-explorer--connections)))
         (room (max 4 (- (window-total-width) 12 (string-width count))))
         (right (concat (truncate-string-to-width
                         (file-name-nondirectory (directory-file-name (or +my/database-explorer--root "")))
                         room nil nil "…")
                        count)))
    (concat " " (propertize "DATABASES" 'face 'bold)
            (propertize " " 'display `(space :align-to (- right ,(string-width right))))
            (propertize right 'face 'shadow))))

;; ====== ITS WINDOW ======

(define-derived-mode +my/database-explorer-mode special-mode "Explorer"
  "The project's databases, a tree (see THE EXPLORER in config/database.el).
\\{+my/database-explorer-mode-map}"
  (setq-local truncate-lines t
              buffer-read-only t
              cursor-in-non-selected-windows nil
              revert-buffer-function (lambda (&rest _) (+my/database-explorer-reload t))
              header-line-format '(:eval (+my/database-explorer--header))
              mode-line-format (list " " (propertize "Explorer" 'face 'bold)
                                     (propertize "  TAB expand · RET open · E diagram" 'face 'shadow)))
  ;; A side panel: no tabs (config/editor/tabs.el), as treemacs has none.
  (setq-local tab-line-exclude t)
  (when (bound-and-true-p tab-line-mode)
    (tab-line-mode -1))
  (setq +my/database-explorer--read (make-hash-table :test #'equal))
  (add-hook 'kill-buffer-hook #'+my/database--explorer-kill-h nil t)
  (hl-line-mode 1))

(defun +my/database--explorer-kill-h ()
  "The explorer killed: its next drawing with it."
  (when (timerp +my/database-explorer--timer)
    (cancel-timer +my/database-explorer--timer)))

(defun +my/database--work-window ()
  "The window of your work used last: not a side window (the explorer's,
treemacs's), not a dedicated one; else the selected one."
  (or (car (sort (seq-filter (lambda (window)
                               (and (not (window-parameter window 'window-side))
                                    (not (window-dedicated-p window))))
                             (window-list nil 'nomini))
                 (lambda (a b) (> (window-use-time a) (window-use-time b)))))
      (selected-window)))

(defun +my/database-explorer-buffer (root)
  "ROOT's explorer (a project's), made and drawn the first time."
  (let ((root (file-name-as-directory (expand-file-name root))))
    (or (seq-find (lambda (buffer)
                    (and (eq (buffer-local-value 'major-mode buffer) '+my/database-explorer-mode)
                         (equal (buffer-local-value '+my/database-explorer--root buffer) root)))
                  (buffer-list))
        (with-current-buffer (generate-new-buffer
                              (format +my/database-explorer-name (file-name-nondirectory (directory-file-name root))))
          (+my/database-explorer-mode)
          (setq default-directory root
                +my/database-explorer--root root)
          ;; Its only connection: opened.
          (let ((connections (+my/database-list root)))
            (when (and connections (null (cdr connections)))
              (push (list (plist-get (car connections) :name)) +my/database-explorer--open)))
          (+my/database-explorer--draw)
          (current-buffer)))))

(defun +my/database--explorer-root ()
  "The current project's root, for its explorer; a user error outside one."
  (or (+my/database-root) (user-error "Not in a project")))

(defun +my/database-explorer-show ()
  "The project's databases in the explorer, on the right, selected."
  (interactive)
  (let* ((buffer (+my/database-explorer-buffer (+my/database--explorer-root)))
         (window (or (get-buffer-window buffer)
                     (display-buffer-in-side-window
                      buffer `((side . right) (slot . 0) (window-width . ,+my/database-explorer-width)
                               (preserve-size . (t . nil)) (dedicated . t)
                               (window-parameters . ((no-delete-other-windows . t))))))))
    (with-current-buffer buffer (+my/database-explorer--draw))
    (select-window window)
    (message "%s" (+my/database--explorer-keys))
    window))

(defun +my/database--explorer-keys ()
  "The explorer's keys, for the echo area."
  (mapconcat (lambda (key)
               (concat (propertize (car key) 'face 'help-key-binding) " " (propertize (cdr key) 'face 'shadow)))
             '(("TAB" . "expand / collapse (a table: its columns)") ("RET" . "a table's rows, a function's source")
               ("d" . "a view's source") ("E" . "ER diagram") ("g r" . "read again") ("q" . "close"))
             "   "))

(defun +my/database-explorer ()
  "SPC o Q: the explorer of the project's databases shown, or closed if
it's shown (see THE EXPLORER in config/database.el)."
  (interactive)
  (let ((shown (seq-find (lambda (window)
                           (eq (buffer-local-value 'major-mode (window-buffer window)) '+my/database-explorer-mode))
                         (window-list nil 'nomini))))
    (if (and shown (or (eq (selected-window) shown)
                       (equal (buffer-local-value '+my/database-explorer--root (window-buffer shown))
                              (ignore-errors (file-name-as-directory (+my/database--explorer-root))))))
        (delete-window shown)
      (when shown (delete-window shown))
      (+my/database-explorer-show))))

(defun +my/database-explorer-update (root)
  "ROOT's explorer (if there's one) drawn as its connections are now: its
.databases.eld saved, a connection added."
  (let ((root (file-name-as-directory (expand-file-name root))))
    (dolist (buffer (buffer-list))
      (when (and (eq (buffer-local-value 'major-mode buffer) '+my/database-explorer-mode)
                 (equal (buffer-local-value '+my/database-explorer--root buffer) root))
        (with-current-buffer buffer (+my/database-explorer--draw))))))

(defun +my/database--explorer-saved-h ()
  "After a save: the file a .databases.eld, its project's explorer drawn
again."
  (when (and buffer-file-name
             (equal (file-name-nondirectory buffer-file-name) +my/database-connections-file))
    (+my/database-explorer-update (file-name-directory buffer-file-name))))

(add-hook 'after-save-hook #'+my/database--explorer-saved-h)

;; ====== ITS COMMANDS ======

(defun +my/database--explorer-at ()
  "The node at point (its path) and its kind: (PATH . KIND), or nil."
  (when-let* ((path (get-text-property (line-beginning-position) '+my/database-node)))
    (cons path (get-text-property (line-beginning-position) '+my/database-kind))))

(defconst +my/database--explorer-folding '(connection schema group table)
  "The kinds of nodes that open (expand) and close.")

(defun +my/database--explorer-set (path open)
  "PATH's node OPEN (expanded) or not, the tree drawn again if it changed."
  (unless (eq (and (member path +my/database-explorer--open) t) (and open t))
    (setq +my/database-explorer--open
          (if open (cons path +my/database-explorer--open) (delete path +my/database-explorer--open)))
    (+my/database-explorer--draw)))

(defun +my/database-explorer-toggle ()
  "TAB, za: the node at point expanded, or collapsed."
  (interactive)
  (pcase (+my/database--explorer-at)
    (`(,path . ,(pred (lambda (kind) (memq kind +my/database--explorer-folding))))
     (+my/database--explorer-set path (not (member path +my/database-explorer--open))))))

(defun +my/database-explorer-expand ()
  "l, zo: the node at point expanded (a table: its columns, indexes and
foreign keys)."
  (interactive)
  (pcase (+my/database--explorer-at)
    (`(,path . ,(pred (lambda (kind) (memq kind +my/database--explorer-folding))))
     (+my/database--explorer-set path t))))

(defun +my/database-explorer-collapse ()
  "h, zc: the node at point collapsed; collapsed already, or a line in it
\(a column, an index), point to the node above it."
  (interactive)
  (pcase-let ((`(,path . ,kind) (+my/database--explorer-at)))
    (if (and path (memq kind +my/database--explorer-folding) (member path +my/database-explorer--open))
        (+my/database--explorer-set path nil)
      ;; The node holding this line: the nearest one above it less indented
      ;; that expands (not a column's line: PK ones are less indented).
      (let ((indent (current-indentation)))
        (while (and (> indent 0) (zerop (forward-line -1))
                    (or (>= (current-indentation) indent)
                        (not (memq (get-text-property (point) '+my/database-kind)
                                   +my/database--explorer-folding)))))
        (back-to-indentation)))))

(defun +my/database-explorer-open (&optional ask)
  "RET: a table or view at point, its rows in a grid of its own (ASK, C-u:
how many a page has, asked for); another node opened or closed."
  (interactive "P")
  (pcase (+my/database--explorer-at)
    (`(,path . table)
     (let* ((connection (or (+my/database--explorer-connection (car path))
                            (user-error "No connection %s here any more" (car path))))
            (table (get-text-property (line-beginning-position) '+my/database-table))
            (schemas (plist-get (+my/database--explorer-state (list (car path))) :value))
            (limit (and ask (read-number (format "Rows a page (%s): " (plist-get table :name))
                                         (+my/database-browse-limit connection)))))
       (when (and limit (not (and (natnump limit) (> limit 0))))
         (user-error "A page has 1 row or more"))
       ;; Its columns shown in the tree too, beside its rows.
       (+my/database--explorer-set path t)
       (+my/database-open-table-view connection (nth 1 path) (nth 2 path)
                                     :limit limit :estimate (plist-get table :estimate)
                                     :current (plist-get schemas :current))))
    (`(,_ . object) (+my/database-explorer-definition))
    (_ (+my/database-explorer-toggle))))

;; ====== DEFINITIONS ======

(defun +my/database--definition-product (connection)
  "sql-mode's product for CONNECTION's SQL: its keywords coloured."
  (pcase (plist-get connection :backend)
    ('postgres 'postgres) ('mysql 'mysql) ('sqlite 'sqlite) (_ 'ansi)))

(defun +my/database-show-definition (connection schema object text)
  "TEXT, OBJECT's definition (SCHEMA's on CONNECTION), in a buffer of its
own, read only, in sql-mode; q kills it. In the window of your work."
  (let ((buffer (get-buffer-create (format "*Definition: %s (%s)*" (plist-get object :name)
                                           (plist-get connection :name)))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (when view-mode (view-mode -1))
        (erase-buffer)
        (insert text "\n")
        (delay-mode-hooks (sql-mode))
        (ignore-errors (sql-set-product (+my/database--definition-product connection)))
        (font-lock-mode 1)
        (font-lock-ensure)
        (goto-char (point-min))
        (setq header-line-format
              (format " %s %s · %s%s" (plist-get object :kind) (plist-get object :name)
                      (plist-get connection :name) (if schema (concat " · " schema) "")))
        ;; q: closed, killed.
        (view-mode-enter nil #'kill-buffer)))
    (select-window (+my/database--work-window))
    (switch-to-buffer buffer)
    buffer))

(defun +my/database-explorer-definition ()
  "RET on a function, procedure, sequence or trigger, d on one or on a
view: its definition read from the database, in a buffer of its own (see
`+my/database-show-definition')."
  (interactive)
  (pcase-let* ((`(,path . ,kind) (or (+my/database--explorer-at) (user-error "No object here")))
               (object (pcase kind
                         ('object (get-text-property (line-beginning-position) '+my/database-object))
                         ('table (let ((table (get-text-property (line-beginning-position) '+my/database-table)))
                                   (unless (eq (plist-get table :kind) 'view)
                                     (user-error "%s is a table: TAB shows its columns, RET its rows"
                                                 (plist-get table :name)))
                                   table))
                         (_ (user-error "d: a view's, function's, procedure's, trigger's or sequence's definition"))))
               (connection (or (+my/database--explorer-connection (car path))
                               (user-error "No connection %s here any more" (car path))))
               (schema (nth 1 path)))
    (message "Reading %s's definition…" (plist-get object :name))
    (+my/database-catalog-definition
     connection schema object
     (lambda (answer)
       (if (plist-get answer :error)
           (message "%s" (plist-get answer :error))
         (+my/database-show-definition connection schema object (plist-get answer :text))
         (message nil))))))

(defun +my/database-explorer-er-diagram ()
  "E: an ER diagram (config/database/diagram.el) of the node at point: a
table (or a line in it) and its neighbours, a schema's (or a line in it)
every table, a connection's current schema."
  (interactive)
  (pcase-let* ((`(,path . ,_) (or (+my/database--explorer-at) (user-error "No connection here")))
               (connection (or (+my/database--explorer-connection (car path))
                               (user-error "No connection %s here any more" (car path))))
               (names (seq-take-while #'stringp path)))
    (+my/database-er-diagram connection (nth 1 names) (nth 2 names))))

(defun +my/database-explorer-click (event)
  "A click (EVENT): on a node's arrow (▸ ▾), it expanded or collapsed; else
as RET (a table: its rows)."
  (interactive "e")
  (mouse-set-point event)
  (if (and (memq (char-after) '(?▸ ?▾))
           (memq (cdr (+my/database--explorer-at)) +my/database--explorer-folding))
      (+my/database-explorer-toggle)
    (+my/database-explorer-open)))

(defun +my/database-explorer-reload (&optional all)
  "g r: what's under the node at point read again (ALL, or on no node:
everything)."
  (interactive)
  (let* ((at (and (not all) (car (+my/database--explorer-at))))
         ;; What was read for it: a group's, its schema's; an item's, its table's.
         (path (and at (seq-take-while #'stringp at))))
    (if path
        (+my/database--explorer-forget path)
      (clrhash +my/database-explorer--read))
    ;; The agent's schema of it (them) built again when next asked for.
    (dolist (connection (if path
                            (delq nil (list (+my/database--explorer-connection (car path))))
                          (+my/database-list +my/database-explorer--root)))
      (+my/database-schema-forget connection))
    (+my/database-explorer--draw)))

(defun +my/database-explorer-quit ()
  "q: the explorer closed, killed (what it read with it; SPC o Q reads it
again)."
  (interactive)
  (let ((buffer (current-buffer))
        (window (selected-window)))
    (when (window-parameter window 'window-side)
      (delete-window window))
    (kill-buffer buffer)))
