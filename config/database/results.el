;;; $DOOMDIR/config/database/results.el -*- lexical-binding: t; -*-
;; A statement of a .sql buffer run once with usql -J, its rows in a table
;; attached to the buffer's pane (see RESULTS in config/database.el).
;; Loaded from config/database.el.

(declare-function +my/attached-show "attached")
(declare-function +my/attached-close "attached")
(declare-function +my/stripe-other-marks-set "marks")

;; ====== RUNNING ONE ======

(defvar-local +my/database--run nil
  "In a .sql buffer: its run going on, a process (see `+my/database-run').")

(defconst +my/database--backend-queries
  '((postgres "select pg_backend_pid() as backend;" "select pg_cancel_backend(%d);")
    (mysql "select connection_id() as backend;" "kill query %d;"))
  "(BACKEND ID-QUERY CANCEL-QUERY): a run's connection id, read first, and
how the database cancels that connection's query (usql interrupted only
stops waiting: PostgreSQL's query ran on).")

(defun +my/database--run-command (connection &optional url)
  "usql's command line for a run on CONNECTION (at URL, if given: a read
only one): JSON, its statements on stdin, stopping at the first error (as
a script, usql would go on and exit 0)."
  (append (list +my/database-usql) (+my/database-usql-options)
          (list "-J" "-P" "pager=off" "-U" "on_error_stop=on" "-f" "-" (or url (+my/database-url connection)))))

(defun +my/database-run (&optional begin end)
  "Run the statement at point (the region, BEGIN to END) once with usql,
its rows in the results grid beside or below the buffer (see RESULTS in
config/database.el). Emacs doesn't wait; C-c C-k cancels."
  (interactive (and (use-region-p) (list (region-beginning) (region-end))))
  (let* ((connection (+my/database-connection))
         (bounds (if begin (cons begin end)
                   (or (+my/database-statement-at) (user-error "No statement here"))))
         (text (+my/database--terminated (buffer-substring-no-properties (car bounds) (cdr bounds)))))
    (unless (executable-find +my/database-usql)
      (user-error "No usql: scripts/tools.sh installs it"))
    (when (process-live-p +my/database--run)
      (+my/database-cancel))
    (+my/database--error-clear)
    (pulse-momentary-highlight-region (car bounds) (cdr bounds))
    (setq +my/database--run
          (+my/database--start (current-buffer) connection text (copy-marker (car bounds))))
    (+my/database--results-running (current-buffer) connection text)
    (+my/database--running-start +my/database--run (car bounds) (cdr bounds))))

(defun +my/database--start (source connection text begin &optional url)
  "A usql process running TEXT on CONNECTION (at URL, if given) for SOURCE
\(a .sql buffer, or a table's grid: config/database/table.el), from BEGIN
there: its id query first (PostgreSQL, MySQL), its output collected (at
most `+my/database-results-max-bytes'), shown once it ends. Its `transform'
property, if set, a function given its result before it's shown."
  (let* ((backend (plist-get connection :backend))
         (id-query (nth 1 (assq backend +my/database--backend-queries)))
         (stdout (generate-new-buffer " *usql run*"))
         (stderr (generate-new-buffer " *usql run errors*"))
         (errors (make-pipe-process :name "usql-run-errors" :buffer stderr :noquery t
                                    :sentinel #'ignore))
         (process (make-process :name "usql-run" :buffer stdout :noquery t
                                :command (+my/database--run-command connection url)
                                :connection-type 'pipe :stderr errors
                                :coding 'utf-8
                                :filter #'+my/database--run-filter
                                :sentinel #'+my/database--run-sentinel)))
    (dolist (property `((source . ,source) (connection . ,connection) (text . ,text)
                        (begin . ,begin) (errors . ,errors) (id-query . ,id-query)
                        (started . ,(float-time))))
      (process-put process (car property) (cdr property)))
    (process-send-string process (concat (and id-query (concat id-query "\n")) text "\n"))
    (process-send-eof process)
    process))

(defun +my/database--run-filter (process output)
  "OUTPUT of a run's PROCESS kept; its connection's id read as soon as it's
there (for a cancel); past `+my/database-results-max-bytes', the run
stopped (said)."
  (when (buffer-live-p (process-buffer process))
    (with-current-buffer (process-buffer process)
      (goto-char (point-max))
      (insert output)
      (when (and (process-get process 'id-query) (not (process-get process 'backend-id)))
        (save-excursion
          (goto-char (point-min))
          (when (looking-at "\\[{\"backend\":\\([0-9]+\\)}\\]")
            (process-put process 'backend-id (string-to-number (match-string 1))))))
      (when (> (buffer-size) +my/database-results-max-bytes)
        (process-put process 'too-big t)
        (delete-process process)))))

(defun +my/database-cancel ()
  "Cancel the .sql buffer's run (or the results grid's): the database
cancels its query (PostgreSQL, MySQL: by the run's connection id), usql
is interrupted."
  (interactive)
  (let* ((source (or (and (derived-mode-p '+my/database-results-mode) +my/database-results--source)
                     (current-buffer)))
         (process (and (buffer-live-p source) (buffer-local-value '+my/database--run source))))
    (if (not (process-live-p process))
        (message "No query running")
      (process-put process 'cancelled t)
      (when-let* ((id (process-get process 'backend-id))
                  (cancel (nth 2 (assq (plist-get (process-get process 'connection) :backend)
                                       +my/database--backend-queries))))
        (+my/database--cancel-on-server (process-get process 'connection) (format cancel id)))
      (interrupt-process process)
      (message "Cancelled"))))

(defun +my/database--cancel-on-server (connection query)
  "Run QUERY (a cancel) on CONNECTION, a usql of its own; its output and
errors left (the run is gone already, or goes)."
  (make-process :name "usql-cancel" :noquery t :connection-type 'pipe
                :command (append (list +my/database-usql) (+my/database-usql-options)
                                 (list "-q" "-c" query (+my/database-url connection)))
                :buffer nil :stderr (get-buffer-create " *usql cancel*") :sentinel #'ignore))

;; ====== WHAT IT SAID ======

(defun +my/database--parse (text)
  "TEXT, a run's output: its results in order, each (:rows ROWS) (a JSON
array: ROWS a list of alists, its columns their keys in order) or
(:message LINE) (\"UPDATE 2\")."
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (let (items)
      (while (progn (skip-chars-forward " \t\n\r") (not (eobp)))
        (if (eq (char-after) ?\[)
            (let ((rows (condition-case nil
                            (json-parse-buffer :object-type 'alist :array-type 'list
                                               :null-object :null :false-object :false)
                          (error (prog1 'bad (goto-char (point-max)))))))
              (push (if (eq rows 'bad) (list :message "(output not read)") (list :rows rows)) items))
          (push (list :message (buffer-substring-no-properties (point) (line-end-position))) items)
          (forward-line 1)))
      (nreverse items))))

(defun +my/database--error-message (text)
  "TEXT, usql's stderr, as an error to show: its error: prefix and driver
name taken out."
  (let ((text (string-trim text)))
    (replace-regexp-in-string "\\`error: \\(?:[a-z0-9]+: \\)?" "" text)))

(defun +my/database--run-sentinel (process _event)
  "A run's PROCESS ended: its results shown in the grid, an error marked."
  (unless (process-live-p process)
    (let* ((errors (process-get process 'errors))
           (stdout (process-buffer process))
           (source (process-get process 'source))
           (seconds (- (float-time) (process-get process 'started))))
      ;; What's left of its stderr read.
      (while (and (process-live-p errors) (accept-process-output errors 0.05)))
      (let* ((items (and (buffer-live-p stdout) (with-current-buffer stdout (+my/database--parse (buffer-string)))))
             (error-text (with-current-buffer (process-buffer errors) (string-trim (buffer-string))))
             (status (process-exit-status process))
             result)
        ;; The id query's result: the run's connection, not the user's.
        (when (and (process-get process 'id-query) (eq (car (car items)) :rows))
          (pop items))
        (setq result
              (list :statement (process-get process 'text)
                    :begin (process-get process 'begin)
                    :connection (plist-get (process-get process 'connection) :name)
                    :items items :seconds seconds :at (current-time)
                    :cancelled (process-get process 'cancelled)
                    :too-big (process-get process 'too-big)
                    :error (cond ((process-get process 'too-big)
                                  (format "Stopped: more than %s of results. Add a LIMIT."
                                          (file-size-human-readable +my/database-results-max-bytes)))
                                 ((process-get process 'cancelled) "Cancelled")
                                 ((and (not (eql status 0)) (not (string-empty-p error-text)))
                                  (+my/database--error-message error-text))
                                 ((not (eql status 0)) (format "usql failed (status %s)" status)))))
        (when-let* ((transform (process-get process 'transform)))
          (setq result (funcall transform result)))
        (when (buffer-live-p stdout) (kill-buffer stdout))
        (when (buffer-live-p (process-buffer errors)) (kill-buffer (process-buffer errors)))
        (delete-process errors)
        (when (buffer-live-p source)
          (with-current-buffer source
            (when (eq +my/database--run process)
              (setq +my/database--run nil))
            (when (and (plist-get result :error) (not (plist-get result :cancelled))
                       (not (plist-get result :too-big)))
              (+my/database--error-mark (plist-get result :error) (process-get process 'begin)
                                        (process-get process 'text))))
          (cond ((process-get process 'pin-buffer)
                 (+my/database--pin-buffer-update (process-get process 'pin-buffer) result))
                ((process-get process 'pin)
                 (+my/database--pin-update source (process-get process 'pin) result))
                (t (+my/database--results-show source result))))
        (+my/database--running-stop process source result)))))

;; ====== ITS ERROR IN THE .SQL BUFFER ======

(defface +my/database-error-line
  '((t :inherit error :underline (:style wave)))
  "A .sql buffer's line its last run's error is about.")

(defvar-local +my/database--error-overlay nil
  "In a .sql buffer: its last run's error's line, marked.")

(defun +my/database--error-line (message begin text)
  "The position of the line MESSAGE (a run's error) is about, its statement
TEXT run from BEGIN: MySQL's \"at line N\", else the line of the word it
quotes (near \"x\"), else the statement's first."
  (save-excursion
    (goto-char begin)
    (cond
     ((string-match "at line \\([0-9]+\\)" message)
      (forward-line (1- (string-to-number (match-string 1 message))))
      (point))
     ((and (string-match "near \"\\([^\"]+\\)\"" message)
           (let ((case-fold-search t))
             (search-forward (match-string 1 message) (+ begin (length text)) t)))
      (line-beginning-position))
     (t (point)))))

(defun +my/database--error-mark (message begin text)
  "Mark the line of the .sql buffer MESSAGE (its run's error) is about: its
words underlined, MESSAGE on hover, a mark on the error stripe."
  (+my/database--error-clear)
  (when (and (markerp begin) (marker-buffer begin))
    (save-excursion
      (goto-char (+my/database--error-line message begin text))
      (let ((overlay (make-overlay (progn (skip-chars-forward " \t") (point)) (line-end-position))))
        (overlay-put overlay 'face '+my/database-error-line)
        (overlay-put overlay 'help-echo message)
        (overlay-put overlay '+my/database-error t)
        ;; Edited: the error isn't the text's any more.
        (overlay-put overlay 'modification-hooks
                     (list (lambda (overlay after &rest _)
                             (when after
                               (with-current-buffer (overlay-buffer overlay)
                                 (+my/database--error-clear))))))
        (setq +my/database--error-overlay overlay)
        (when (fboundp '+my/stripe-other-marks-set)
          (let ((line (line-number-at-pos (overlay-start overlay))))
            (+my/stripe-other-marks-set (list (list line line 'error)))))))))

(defun +my/database--error-clear ()
  "The .sql buffer's error mark taken away."
  (when (overlayp +my/database--error-overlay)
    (delete-overlay +my/database--error-overlay))
  (setq +my/database--error-overlay nil)
  (when (and (fboundp '+my/stripe-other-marks-set) (bound-and-true-p +my/stripe-other-marks))
    (+my/stripe-other-marks-set nil)))

;; ====== THE GRID ======

(defvar-local +my/database-results--source nil
  "In a results grid: its .sql buffer.")

(defvar-local +my/database-results--history nil
  "In a results grid: its results, the latest first (at most
`+my/database-results-history').")

(defvar-local +my/database-results--index 0
  "In a results grid: which of its results it shows (0: the latest).")

(defvar-local +my/database-results--pins nil
  "In a results grid: its pinned results, in their tabs' order: plists
\(:id N :name NAME :result RESULT) (config/database/pins.el).")

(defvar-local +my/database-results--tab nil
  "In a results grid: the tab it shows: nil, Latest; else a pin's id.")

(defvar-local +my/database-results--dim nil
  "In a results grid: its rows dimmed while a new run goes on, an overlay.")

(defvar-local +my/database-results--shown nil
  "In a results grid: what it shows, (:columns NAMES :rows ROWS), ROWS
lists of values as JSON gave them, at most `+my/database-results-max-rows'.")

(defface +my/database-results-cell
  '((((background dark)) :background "#2c4058" :extend nil)
    (t :background "#d6e6f5" :extend nil))
  "The cell at point in a results grid.")

(defface +my/database-results-marked
  '((t :inherit font-lock-keyword-face :weight bold))
  "A results grid's column its rows are sorted by (a table's, by the
database: config/database/table.el).")

(defvar-local +my/database-results--marked nil
  "In a results grid: the column its header marks, (NAME . ARROW): a
table's sort (config/database/table.el); nil for none.")

(defvar-local +my/database-results--cell nil
  "In a results grid: the cell at point's highlight, an overlay.")

(defvar +my/database-results-display-hook nil
  "Run in a results grid once it shows a result (its rows, its header):
a table's notice (config/database/table.el), buffer-locally.")

(define-derived-mode +my/database-results-mode tabulated-list-mode "Results"
  "A statement's rows (see RESULTS in config/database.el).
\\{+my/database-results-mode-map}"
  (setq-local tabulated-list-padding 1
              revert-buffer-function #'+my/database-results-rerun
              mode-line-process '(:eval (+my/database-results--summary))
              truncate-lines t)
  (setq-local tabulated-list-sort-key nil)
  (add-hook 'post-command-hook #'+my/database-results--cell-h nil t)
  ;; Its tab line its pins' (config/database/pins.el), not the file tabs'
  ;; (config/editor/tabs.el); kept in its attached pane.
  (setq-local tab-line-exclude t
              +my/attached-tab-line t)
  (when (bound-and-true-p tab-line-mode)
    (tab-line-mode -1)))

(defun +my/database-results-buffer (source &optional create)
  "SOURCE's results grid (a .sql buffer's); CREATE: made if there's none,
killed with SOURCE. SOURCE a grid itself (a table's: config/database/
table.el): SOURCE."
  (let ((name (format "*Results: %s*" (buffer-name source))))
    (or (and (provided-mode-derived-p (buffer-local-value 'major-mode source) '+my/database-results-mode)
             source)
        (get-buffer name)
        (and create
             (prog1 (with-current-buffer (get-buffer-create name)
                      (+my/database-results-mode)
                      (setq +my/database-results--source source)
                      (current-buffer))
               (with-current-buffer source
                 (add-hook 'kill-buffer-hook #'+my/database--results-kill-h nil t)))))))

(defun +my/database--results-kill-h ()
  "A .sql buffer killed: its grid with it (its run stopped), its pins'
panes too."
  (when (process-live-p +my/database--run)
    (delete-process +my/database--run))
  (let ((source (current-buffer)))
    (dolist (buffer (buffer-list))
      (when (and (eq (buffer-local-value 'major-mode buffer) '+my/database-pin-mode)
                 (eq (buffer-local-value '+my/database-results--source buffer) source))
        (let ((kill-buffer-query-functions nil)) (kill-buffer buffer)))))
  (when-let* ((grid (+my/database-results-buffer (current-buffer))))
    (with-current-buffer grid (+my/database-results-quit))))

(defun +my/database--cell (value)
  "VALUE (JSON's) as a cell: NULL dimmed, true/false, a number, a string on
one line cut at `+my/database-results-cell-width' (its whole value on RET)."
  (pcase value
    (:null (propertize "NULL" 'face 'shadow))
    (:false "false")
    ('t "true")
    ((pred numberp) (number-to-string value))
    ((pred stringp)
     (let ((line (replace-regexp-in-string "\n" "↵" value)))
       (if (> (string-width line) +my/database-results-cell-width)
           (concat (truncate-string-to-width line (1- +my/database-results-cell-width)) "…")
         line)))
    (_ (json-serialize value))))

(defun +my/database--numeric-p (value)
  "Non-nil if VALUE (JSON's) is a number, or a string of one (PostgreSQL's
numeric)."
  (or (numberp value)
      (and (stringp value) (string-match-p "\\`-?[0-9]+\\(?:\\.[0-9]+\\)?\\(?:[eE][-+]?[0-9]+\\)?\\'" value))))

(defun +my/database--table (result)
  "RESULT's table: (:columns NAMES :rows ROWS :total N), its last rows, else
its messages, else its error, as a table; ROWS cut at
`+my/database-results-max-rows'."
  (let* ((sets (seq-filter (lambda (item) (eq (car item) :rows)) (plist-get result :items)))
         (messages (seq-keep (lambda (item) (plist-get item :message)) (plist-get result :items))))
    (cond
     ((plist-get result :error)
      (list :columns '("Error") :rows (mapcar #'list (split-string (plist-get result :error) "\n")) :total nil))
     ((and sets (plist-get (car (last sets)) :rows))
      (let* ((rows (plist-get (car (last sets)) :rows)))
        (list :columns (mapcar (lambda (cell) (symbol-name (car cell))) (car rows))
              :rows (mapcar (lambda (row) (mapcar #'cdr row)) (seq-take rows +my/database-results-max-rows))
              :total (length rows))))
     (sets (list :columns '("Result") :rows (list (list "No rows")) :total 0))
     (messages (list :columns '("Result") :rows (mapcar #'list messages) :total nil))
     (t (list :columns '("Result") :rows (list (list "Done")) :total nil)))))

(defun +my/database-results--format (columns rows)
  "`tabulated-list-format' for COLUMNS (names) and ROWS: each as wide as
its widest cell (at most `+my/database-results-cell-width'), numbers on the
right and sorted as numbers."
  (vconcat
   (seq-map-indexed
    (lambda (name i)
      (let* ((values (mapcar (lambda (row) (nth i row)) rows))
             (numeric (and values (seq-every-p (lambda (v) (or (eq v :null) (+my/database--numeric-p v))) values)
                           (seq-some #'+my/database--numeric-p values)))
             (width (min +my/database-results-cell-width
                         (apply #'max (+ (string-width name)
                                         ;; The marked column's arrow (a table's sort).
                                         (if (equal name (car +my/database-results--marked))
                                             (1+ (string-width (cdr +my/database-results--marked)))
                                           0))
                                (mapcar (lambda (v) (string-width (+my/database--cell v))) values)))))
        (append (list name width
                      (if numeric
                          (lambda (a b)
                            ;; Each an entry: (ID CELLS), its ID (ROW . INDEX).
                            (let ((x (nth i (car (car a)))) (y (nth i (car (car b)))))
                              (< (if (+my/database--numeric-p x) (string-to-number (format "%s" x)) -1.0e+INF)
                                 (if (+my/database--numeric-p y) (string-to-number (format "%s" y)) -1.0e+INF))))
                        t))
                ;; Two spaces apart: a column read as one.
                (list :pad-right 2)
                (and numeric (list :right-align t)))))
    columns)))

(defun +my/database-results--display ()
  "Show the grid's current result: its tab's (a pin's), else Latest's
\(`+my/database-results--index' of its history)."
  (let* ((result (+my/database-results--current))
         (table (+my/database--table result))
         (columns (plist-get table :columns))
         (rows (plist-get table :rows)))
    (when (overlayp +my/database-results--dim)
      (delete-overlay +my/database-results--dim)
      (setq +my/database-results--dim nil))
    (setq +my/database-results--shown table
          tabulated-list-format (+my/database-results--format columns rows)
          tabulated-list-sort-key nil
          tabulated-list-entries
          (seq-map-indexed (lambda (row i) (list (cons row i) (vconcat (mapcar #'+my/database--cell row))))
                           rows))
    (tabulated-list-init-header)
    (+my/database-results--style-header)
    (tabulated-list-print)
    (goto-char (point-min))
    (when (overlayp +my/database-results--cell)
      (delete-overlay +my/database-results--cell)
      (setq +my/database-results--cell nil))
    ;; As tall as these rows, if it's shown.
    (when (fboundp '+my/attached-fit)
      (+my/attached-fit (current-buffer) (+my/database-results--min-lines)))
    (run-hooks '+my/database-results-display-hook)))

(defun +my/database-results--style-header ()
  "The grid's header line: its columns' names bold, the marked one's
\(`+my/database-results--marked') in its face, its arrow after it."
  (when-let* (((consp header-line-format))
              (cols (car (last header-line-format)))
              ((stringp cols)))
    (let ((cols (copy-sequence cols))
          (marked (car +my/database-results--marked))
          (end nil))
      (dotimes (i (length cols))
        (when-let* ((name (get-text-property i 'tabulated-list-column-name cols)))
          (add-face-text-property i (1+ i) (if (equal name marked) '+my/database-results-marked 'bold) t cols)
          (when (equal name marked) (setq end (1+ i)))))
      (when end
        (setq cols (concat (substring cols 0 end)
                           (propertize (concat " " (cdr +my/database-results--marked)) 'face '+my/database-results-marked)
                           (substring cols end))))
      ;; Scrolled sideways with the rows (a header line isn't).
      (setcar (last header-line-format) `(:eval (+my/database-results--scrolled-header ,cols))))))

(defun +my/database-results--scrolled-header (cols)
  "COLS, the grid's header line's columns, scrolled as far left as the
window's rows are (`window-hscroll'): Emacs scrolls no header line, and
tabulated-list's puts each column at its place with `:align-to', which a
scroll doesn't move. Scrolled, those places become spaces, the columns
scrolled past are cut off, and what's left starts where the rows do (an
`:align-to' too: a header line's own text starts at the window's edge, over
its left fringe, a column further left)."
  (let ((hscroll (window-hscroll)))
    (if (zerop hscroll)
        cols
      (let ((flat "") (i 0) (len (length cols)))
        (while (< i len)
          (let* ((next (next-single-property-change i 'display cols len))
                 (column (pcase (get-text-property i 'display cols)
                           (`(space :align-to (+ header-line-indent-width ,(and (pred numberp) x))) x)
                           (`(space :align-to ,(and (pred numberp) x)) x))))
            (setq flat (concat flat
                               (if column
                                   (propertize (make-string (max 0 (- column (string-width flat))) ?\s)
                                               'face (get-text-property i 'face cols))
                                 (substring cols i next)))
                  i next)))
        (if (<= (string-width flat) hscroll)
            ""
          (concat (propertize " " 'display '(space :align-to (+ header-line-indent-width 0)))
                  (truncate-string-to-width flat (string-width flat) hscroll)))))))

(defun +my/database-results--cell-h ()
  "The cell at point highlighted (`post-command-hook', in a grid)."
  (let ((name (get-text-property (point) 'tabulated-list-column-name)))
    (if (not (and name (tabulated-list-get-id)))
        (when (overlayp +my/database-results--cell)
          (delete-overlay +my/database-results--cell))
      (let ((start (point)) (end (point)))
        (while (and (> start (line-beginning-position))
                    (equal (get-text-property (1- start) 'tabulated-list-column-name) name))
          (cl-decf start))
        (while (and (< end (line-end-position))
                    (equal (get-text-property end 'tabulated-list-column-name) name))
          (cl-incf end))
        ;; Its value, not the spaces padding it.
        (save-excursion
          (goto-char start) (skip-chars-forward " " end) (setq start (point))
          (goto-char end) (skip-chars-backward " " start) (setq end (point)))
        (unless (overlayp +my/database-results--cell)
          (setq +my/database-results--cell (make-overlay start end))
          (overlay-put +my/database-results--cell 'face '+my/database-results-cell)
          ;; Over the current line's highlight.
          (overlay-put +my/database-results--cell 'priority 10))
        (move-overlay +my/database-results--cell start end)))))

(defun +my/database-results--current ()
  "The result the grid shows: its tab's pin's, else Latest's."
  (if +my/database-results--tab
      (plist-get (seq-find (lambda (pin) (eql (plist-get pin :id) +my/database-results--tab))
                           +my/database-results--pins)
                 :result)
    (nth +my/database-results--index +my/database-results--history)))

(defun +my/database-results--decorations ()
  "The lines the grid's tab line, header line and mode line take: their
pixels in its window (a mode line is often taller than a line: 21 against
17), rounded up; 3 without a window. Its tab line counted while it has
pins, drawn yet or not."
  (if-let* ((window (get-buffer-window (current-buffer) t)))
      (ceiling (+ (if +my/database-results--pins
                      (max (window-tab-line-height window) (frame-char-height (window-frame window)))
                    0)
                  (window-header-line-height window)
                  (window-mode-line-height window))
               (float (frame-char-height (window-frame window))))
    3))

(defun +my/database-results--min-lines ()
  "The fewest lines the grid's window gets: `+my/database-results-min-lines';
with pins, as tall as the tallest of its tabs (Latest's, each pin's: its
rows, its tab, header and mode lines), so a tab shown doesn't move it up
or down."
  (max +my/database-results-min-lines
       (if (not +my/database-results--pins)
           0
         (+ (+my/database-results--decorations)
            (apply #'max (mapcar (lambda (result)
                                     (length (plist-get (+my/database--table result) :rows)))
                                   (delq nil (cons (nth +my/database-results--index +my/database-results--history)
                                                   (mapcar (lambda (pin) (plist-get pin :result))
                                                           +my/database-results--pins)))))))))

(defun +my/database-results--running-here ()
  "The run of the grid's .sql buffer if it's for what the grid shows (a
pin run again, in its tab or its pane; else Latest), or nil."
  (when-let* ((source +my/database-results--source)
              ((buffer-live-p source))
              (run (buffer-local-value '+my/database--run source))
              ((process-live-p run)))
    (cond ((process-get run 'pin-buffer) (and (eq (process-get run 'pin-buffer) (current-buffer)) run))
          ((process-get run 'pin) (and (eql (process-get run 'pin) +my/database-results--tab) run))
          ((and (null +my/database-results--tab) (= +my/database-results--index 0)
                (not (derived-mode-p '+my/database-pin-mode)))
           run))))

(defun +my/database-results--summary ()
  "The grid's mode line: its rows (cut, said), the time it took, its
connection (a pin's: when it ran); running, said."
  (let ((result (+my/database-results--current))
        (table +my/database-results--shown)
        (pinned (or +my/database-results--tab (derived-mode-p '+my/database-pin-mode))))
    (cond
     ((+my/database-results--running-here)
      ;; Short: a narrow pane's mode line drops what doesn't fit, whole
      ;; (Cancel is the file's notice's, C-c C-k).
      (let ((run (+my/database-results--running-here)))
        (concat " " (+my/database-running-text run)
                " · " (plist-get (process-get run 'connection) :name))))
     ((null result) "")
     (t
      (concat
       " "
       (cond ((plist-get result :error) (propertize "failed" 'face 'error))
             ((plist-get table :total)
              (let ((total (plist-get table :total)))
                (if (> total +my/database-results-max-rows)
                    (propertize (format "%d of %d rows" +my/database-results-max-rows total) 'face 'warning)
                  (format "%d row%s" total (if (= total 1) "" "s")))))
             (t "done"))
       ;; A pin's short: when it ran (its pane's name is long, and a
       ;; narrow mode line drops what doesn't fit, whole).
       (if pinned
           (and (plist-get result :at) (format-time-string " · ran %H:%M" (plist-get result :at)))
         (format " · %.2f s · %s" (plist-get result :seconds) (plist-get result :connection)))
       (and (not pinned) (> (length +my/database-results--history) 1)
            (format " · %d/%d" (1+ +my/database-results--index) (length +my/database-results--history))))))))

(defun +my/database--results-running (source connection _text)
  "SOURCE's grid shown, saying its run on CONNECTION goes on."
  (let ((grid (+my/database-results-buffer source t)))
    (with-current-buffer grid
      (setq +my/database-results--index 0)
      ;; A new run's rows go to Latest: shown.
      (when +my/database-results--tab
        (setq +my/database-results--tab nil)
        (+my/database-results--display)
        (+my/database-results--tabs-update))
      ;; The rows there till the new ones come: dimmed.
      (when (and +my/database-results--history (not (overlayp +my/database-results--dim)))
        (setq +my/database-results--dim (make-overlay (point-min) (point-max) nil nil t))
        (overlay-put +my/database-results--dim 'face 'shadow))
      (unless +my/database-results--history
        (setq +my/database-results--shown nil
              tabulated-list-format (vector (list (format "Running on %s…" (plist-get connection :name)) 30 nil))
              tabulated-list-entries nil)
        (tabulated-list-init-header)
        (tabulated-list-print))
      (force-mode-line-update))
    (+my/database--results-attach grid source)))

(defun +my/database--results-show (source result)
  "RESULT, SOURCE's run's, in its grid (the latest of its history), shown."
  (let ((grid (+my/database-results-buffer source t)))
    (with-current-buffer grid
      (setq +my/database-results--history
            (seq-take (cons result +my/database-results--history) +my/database-results-history)
            +my/database-results--index 0)
      (+my/database-results--display)
      (force-mode-line-update))
    (+my/database--results-attach grid source)))

(defun +my/database--results-attach (grid source)
  "GRID shown attached to SOURCE's pane (config/emacs/attached.el), at its
bottom, as tall as its rows (at most half the pane), if SOURCE is on
screen; else left for its pane to show it. GRID its own source (a
table's): left where it is."
  (when (and (fboundp '+my/attached-show) (not (eq grid source)) (get-buffer-window source))
    (let ((window (selected-window)))
      (+my/attached-show grid source 'below)
      (+my/attached-fit grid (with-current-buffer grid (+my/database-results--min-lines)))
      (when (window-live-p window) (select-window window)))))

;; ====== IN THE GRID ======

(defun +my/database-results--row-and-column ()
  "The value at point, its row's and column's: (VALUE ROW COLUMN), or nil."
  (when-let* ((id (tabulated-list-get-id))
              (column (get-text-property (point) 'tabulated-list-column-name))
              (index (seq-position (plist-get +my/database-results--shown :columns) column)))
    (list (nth index (car id)) (car id) column)))

(defun +my/database-results-value ()
  "RET: the whole value at point, in a buffer of its own (JSON indented)."
  (interactive)
  (pcase-let ((`(,value ,_ ,column) (or (+my/database-results--row-and-column)
                                        (user-error "No value here"))))
    (let ((buffer (get-buffer-create "*Database value*"))
          (text (pcase value
                  (:null "NULL") (:false "false") ('t "true")
                  ((pred stringp) value)
                  (_ (format "%s" value)))))
      (with-current-buffer buffer
        (let ((inhibit-read-only t))
          (erase-buffer)
          (insert text)
          (if (and (string-match-p "\\`[ \t\n]*[[{]" text)
                   (ignore-errors (json-parse-string text) t))
              (progn (js-json-mode) (ignore-errors (json-pretty-print-buffer)))
            (fundamental-mode))
          (goto-char (point-min))
          (setq header-line-format (format " %s" column))
          ;; q: closed, killed.
          (view-mode-enter nil #'kill-buffer)))
      (pop-to-buffer buffer))))

(defun +my/database-results-previous ()
  "M-p: the grid's previous result (Latest's history)."
  (interactive)
  (when (or +my/database-results--tab (derived-mode-p '+my/database-pin-mode))
    (user-error "M-p / M-n go through Latest's history; gt / gT the tabs"))
  (if (>= (1+ +my/database-results--index) (length +my/database-results--history))
      (message "No older result")
    (cl-incf +my/database-results--index)
    (+my/database-results--display)))

(defun +my/database-results-next ()
  "M-n: the grid's next (newer) result (Latest's history)."
  (interactive)
  (when (or +my/database-results--tab (derived-mode-p '+my/database-pin-mode))
    (user-error "M-p / M-n go through Latest's history; gt / gT the tabs"))
  (if (<= +my/database-results--index 0)
      (message "The latest result")
    (cl-decf +my/database-results--index)
    (+my/database-results--display)))

(cl-defun +my/database-results-rerun (&rest _)
  "g r: the grid's statement run again, in its .sql buffer; a pin's, in
place (its tab, its pane)."
  (interactive)
  (when (or +my/database-results--tab (derived-mode-p '+my/database-pin-mode))
    (+my/database-pin-rerun)
    (cl-return-from +my/database-results-rerun))
  (let ((result (nth +my/database-results--index +my/database-results--history))
        (source +my/database-results--source))
    (unless (and result (buffer-live-p source))
      (user-error "Nothing to run again"))
    (with-current-buffer source
      (let* ((connection (or (+my/database-find (plist-get result :connection))
                             (user-error "No connection %s here any more" (plist-get result :connection)))))
        (when (process-live-p +my/database--run) (+my/database-cancel))
        (setq +my/database--run (+my/database--start source connection (plist-get result :statement) nil))
        (+my/database--results-running source connection (plist-get result :statement))
        (+my/database--running-start +my/database--run)))))

(defun +my/database-results-quit ()
  "q: the grid closed (its results with it)."
  (interactive)
  (let ((grid (current-buffer)))
    (when (fboundp '+my/attached-close) (+my/attached-close grid))
    (let ((kill-buffer-quit-windows t)
          (kill-buffer-query-functions nil))
      (kill-buffer grid))))

;; ====== COPIED ======

(defun +my/database--plain (value)
  "VALUE (JSON's) as text: NULL as nothing."
  (pcase value
    (:null "") (:false "false") ('t "true")
    ((pred stringp) value)
    ((pred numberp) (number-to-string value))
    (_ (json-serialize value))))

(defun +my/database-results-csv (&optional table)
  "TABLE (the grid's shown: :columns :rows) as CSV, its header first."
  (let ((table (or table +my/database-results--shown)))
    (cl-flet ((field (text)
                (if (string-match-p "[,\"\n\r]" text)
                    (concat "\"" (string-replace "\"" "\"\"" text) "\"")
                  text)))
      (mapconcat (lambda (row) (mapconcat (lambda (value) (field (+my/database--plain value))) row ","))
                 (cons (plist-get table :columns) (plist-get table :rows))
                 "\n"))))

(defun +my/database-results-markdown (&optional table)
  "TABLE (the grid's shown: :columns :rows) as a Markdown table."
  (let ((table (or table +my/database-results--shown)))
    (cl-flet ((cell (text) (string-replace "|" "\\|" (replace-regexp-in-string "\n" "<br>" text))))
      (let ((columns (plist-get table :columns)))
        (mapconcat #'identity
                   (append
                    (list (concat "| " (mapconcat #'cell columns " | ") " |")
                          (concat "|" (mapconcat (lambda (_) "---") columns "|") "|"))
                    (mapcar (lambda (row)
                              (concat "| " (mapconcat (lambda (v) (cell (if (eq v :null) "NULL" (+my/database--plain v))))
                                                      row " | ")
                                      " |"))
                            (plist-get table :rows)))
                   "\n")))))

(defun +my/database-results-copy-csv ()
  "Copy the grid's rows as CSV."
  (interactive)
  (unless +my/database-results--shown (user-error "No rows"))
  (kill-new (+my/database-results-csv))
  (message "Copied %d rows as CSV" (length (plist-get +my/database-results--shown :rows))))

(defun +my/database-results-copy-markdown ()
  "Copy the grid's rows as a Markdown table."
  (interactive)
  (unless +my/database-results--shown (user-error "No rows"))
  (kill-new (+my/database-results-markdown))
  (message "Copied %d rows as a Markdown table" (length (plist-get +my/database-results--shown :rows))))

;; ====== INTO THE AGENT'S PROMPT ======

(declare-function agent-shell--shell-buffer "agent-shell")
(declare-function agent-shell-insert "agent-shell")

(defun +my/database-prompt-text (statement connection &optional result)
  "STATEMENT on CONNECTION (its name) and RESULT (a run's, if any) as
Markdown for the agent's prompt: the statement in a sql block, the rows a
table (at most `+my/database-prompt-max-rows', said when cut), else what
the database said, or its error."
  (concat
   (format "On the database connection `%s`:\n\n```sql\n%s\n```" connection (string-trim statement))
   (when result
     (let* ((table (+my/database--table result))
            (total (plist-get table :total)))
       (cond
        ((plist-get result :error)
         (format "\n\nIt failed:\n\n```\n%s\n```" (plist-get result :error)))
        ((and total (> total 0))
         (let ((shown (min total +my/database-prompt-max-rows +my/database-results-max-rows)))
           (concat (format "\n\nIts result (%s):\n\n"
                           (if (< shown total) (format "the first %d of %d rows" shown total)
                             (format "%d row%s" total (if (= total 1) "" "s"))))
                   (+my/database-results-markdown
                    (list :columns (plist-get table :columns)
                          :rows (seq-take (plist-get table :rows) shown))))))
        (t (format "\n\nIts result: %s" (mapconcat #'car (plist-get table :rows) ", "))))))))

(defun +my/database--prompt-insert (text)
  "TEXT into the prompt of the project's agent session, not sent."
  (require 'agent-shell)
  (let ((shell (or (agent-shell--shell-buffer :no-create t :no-error t)
                   (user-error "No agent session in this project: SPC o c starts one"))))
    (agent-shell-insert :text text :shell-buffer shell)))

(defun +my/database-to-agent ()
  "C-c C-a, SPC m a: what you're looking at into the project's agent
session's prompt, not sent (see RESULTS in config/database.el). In the
results grid: its statement, connection and rows; in a .sql buffer: the
statement at point (the region) and its connection, its result too when
the grid's latest is that statement's."
  (interactive)
  (if (derived-mode-p '+my/database-results-mode)
      (let ((result (or (+my/database-results--current)
                        (user-error "No result here"))))
        (+my/database--prompt-insert
         (+my/database-prompt-text (plist-get result :statement) (plist-get result :connection) result)))
    (let* ((connection (+my/database-connection))
           (bounds (if (use-region-p) (cons (region-beginning) (region-end))
                     (or (+my/database-statement-at) (user-error "No statement here"))))
           (statement (+my/database--terminated (buffer-substring-no-properties (car bounds) (cdr bounds))))
           (grid (+my/database-results-buffer (current-buffer)))
           (latest (and grid (car (buffer-local-value '+my/database-results--history grid)))))
      (+my/database--prompt-insert
       (+my/database-prompt-text statement (plist-get connection :name)
                                 (and latest
                                      (equal (plist-get latest :statement) statement)
                                      (equal (plist-get latest :connection) (plist-get connection :name))
                                      latest))))))
