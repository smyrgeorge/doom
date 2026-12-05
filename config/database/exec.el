;;; $DOOMDIR/config/database/exec.el -*- lexical-binding: t; -*-
;; The agent's changes (cmd/database exec): only on a connection with
;; :agent-write t, each after you confirm it in Emacs (see THE AGENT'S
;; CHANGES in config/database.el). Loaded from config/database.el.

(defvar agent-ui-answer-function)
(declare-function agent-ui-request "agent-ui-request")
(declare-function agent-ui-canvas-buffer-name "agent-ui-canvas")

;; ====== WHAT IT IS ======

(defconst +my/database--ddl-words
  '("create" "alter" "drop" "truncate" "rename" "grant" "revoke" "comment")
  "A statement starting with one of these changes the schema (DDL).")

(defun +my/database--first-word (statement)
  "STATEMENT's first word, downcased (comments before it skipped)."
  (with-temp-buffer
    (insert statement)
    (goto-char (point-min))
    (with-syntax-table (+my/database--syntax-table)
      (forward-comment (buffer-size)))
    (and (looking-at "[[:alpha:]]+") (downcase (match-string 0)))))

(defun +my/database--syntax-table ()
  "SQL's syntax table: strings, -- and /* */ comments."
  (require 'sql)
  sql-mode-syntax-table)

(defun +my/database--top-level (statement word &optional from)
  "Where WORD (a keyword) starts in STATEMENT, the first time outside
parentheses, strings and comments, from FROM: a position from 0, or nil."
  (with-temp-buffer
    (insert statement)
    (with-syntax-table (+my/database--syntax-table)
      (goto-char (1+ (or from 0)))
      (let ((case-fold-search t) found)
        (while (and (not found) (re-search-forward (concat "\\_<" word "\\_>") nil t))
          ;; `syntax-ppss' moves point: kept after the match.
          (let ((state (save-excursion (syntax-ppss (match-beginning 0)))))
            (when (and (= (nth 0 state) 0) (not (nth 8 state)))
              (setq found (1- (match-beginning 0))))))
        found))))

(defun +my/database--kind (statement)
  "What STATEMENT does: (KIND . DANGER), KIND ddl, update, delete or
other; DANGER non-nil for DDL, or an UPDATE / DELETE without WHERE."
  (let ((word (+my/database--first-word statement)))
    (cond
     ((member word +my/database--ddl-words) (cons 'ddl t))
     ((member word '("update" "delete"))
      (cons (intern word) (not (+my/database--top-level statement "where"))))
     (t (cons 'other nil)))))

(defun +my/database--count-sql (statement)
  "The rows an UPDATE or DELETE STATEMENT would touch, as a count's SQL
\(select count(*) from its table where its WHERE), or nil if it isn't one
of those as simply written (the count's left out then)."
  (let* ((text (string-trim-right (string-trim statement) "[; \t\n]+"))
         (word (+my/database--first-word text))
         (case-fold-search t))
    (pcase word
      ("delete"
       (when (string-match "\\`[ \t\n]*delete[ \t\n]+from[ \t\n]" text)
         (concat "select count(*) from " (substring text (match-end 0)) ";")))
      ("update"
       (when-let* (((string-match "\\`[ \t\n]*update[ \t\n]+" text))
                   (start (match-end 0))
                   (set (+my/database--top-level text "set" start))
                   (where (+my/database--top-level text "where" set)))
         (concat "select count(*) from " (string-trim (substring text start set)) " "
                 (substring text where) ";"))))))

;; ====== ASKING YOU ======

;; On the agent's session's canvas "database" (its own: its buttons answer
;; here, not into the agent's prompt, `agent-ui-answer-function'), shown
;; through Agent UI's own request (as its command does).

(defvar +my/database-agent-canvas "database"
  "The canvas of the agent's session the database's confirms go on.")

(defvar +my/database--pending nil
  "The changes waiting for your answer: (ID . PLIST) each, PLIST's :run its
function of whether you proceeded.")

(defvar +my/database--exec-count 0
  "Changes asked about so far: each confirm's id from it.")

(defun +my/database--agent-ui (op session cwd &optional id payload)
  "Agent UI's OP (show, update, remove) on SESSION's (else CWD's)
database canvas, ID, PAYLOAD (a plist: JSON), as its command asks it: its
reply, a plist."
  (let ((dir (make-temp-file "database-ui-" t)))
    (unwind-protect
        (progn
          (with-temp-file (expand-file-name "request" dir)
            (insert (string-join (list op (or id "") (or session "") (or cwd "") "" +my/database-agent-canvas "")
                                 "\n")))
          (when payload
            (with-temp-file (expand-file-name "payload" dir)
              (insert (json-serialize payload))))
          (agent-ui-request dir)
          (json-parse-string (with-temp-buffer
                               (insert-file-contents (expand-file-name "reply" dir))
                               (buffer-string))
                             :object-type 'plist :false-object nil))
      (delete-directory dir t))))

(defun +my/database--confirm (session cwd connection statement count danger run)
  "Ask you, on SESSION's database canvas, to confirm STATEMENT on
CONNECTION (COUNT: the rows it would touch, or nil; DANGER: in red, its
connection's name to type). RUN, called with t (proceed) or nil (cancel,
or no answer in `+my/database-agent-confirm-timeout' seconds), once. Its
id; a user error if it can't be shown."
  (unless (fboundp 'agent-ui-request)
    (user-error "exec needs Agent UI to ask the user (config/agent-ui.el)"))
  (let* ((id (format "database-exec-%d" (cl-incf +my/database--exec-count)))
         (name (plist-get connection :name))
         ;; Agent UI's details: lines of text, none blank.
         (lines (seq-remove #'string-blank-p (split-string (string-trim statement) "\n")))
         (details (append (seq-take lines 20)
                          (and (> (length lines) 20) (list (format "… %d more lines" (- (length lines) 20))))
                          (and count (list (format "Rows it would change: %s" count)))
                          (and danger (list "It changes the schema, or every row: it can't be undone"))))
         (reply (+my/database--agent-ui
                 "show" session cwd nil
                 (append (list :id id :type "confirm"
                               :title (format "Your agent wants to change %s" name)
                               :question (format "Run this on %s (%s)?" name (plist-get connection :backend))
                               :details (vconcat details))
                         (and danger (list :danger "high" :word name))))))
    (unless (plist-get reply :ok)
      (user-error "Couldn't ask the user: %s" (plist-get reply :error)))
    ;; Its canvas answers its buttons here.
    (when-let* ((link (plist-get reply :link))
                ((string-match "\\`agent-ui://canvas/\\([^#]+\\)#" link))
                (buffer (get-buffer (agent-ui-canvas-buffer-name (url-unhex-string (match-string 1 link))))))
      (with-current-buffer buffer
        (setq-local agent-ui-answer-function #'+my/database--confirm-answered)))
    (push (cons id (list :session session :cwd cwd :run run
                         :timer (run-at-time +my/database-agent-confirm-timeout nil
                                             #'+my/database--confirm-timed-out id)))
          +my/database--pending)
    id))

(defun +my/database--confirm-done (id proceed)
  "The change ID answered (PROCEED t or nil): its run called, its confirm
taken off the canvas a little later."
  (when-let* ((pending (assoc id +my/database--pending)))
    (setq +my/database--pending (delq pending +my/database--pending))
    (let ((plist (cdr pending)))
      (when (timerp (plist-get plist :timer)) (cancel-timer (plist-get plist :timer)))
      (run-at-time 5 nil (lambda ()
                           (ignore-errors
                             (+my/database--agent-ui "remove" (plist-get plist :session) (plist-get plist :cwd) id))))
      (funcall (plist-get plist :run) proceed))))

(defun +my/database--confirm-answered (prompt _submit key)
  "A button of the database canvas pressed (`agent-ui-answer-function'):
PROMPT its answer (\"... proceed\" or \"... cancel\"), KEY its confirm's."
  ;; KEY: ID, or SECTION/ID in a section.
  (+my/database--confirm-done (car (last (split-string (format "%s" key) "/")))
                              (string-suffix-p "proceed" (string-trim prompt))))

(defun +my/database--confirm-timed-out (id)
  "No answer to the change ID in time: cancelled, said on its confirm."
  (when-let* ((pending (assoc id +my/database--pending)))
    (ignore-errors
      (+my/database--agent-ui "update" (plist-get (cdr pending) :session) (plist-get (cdr pending) :cwd)
                              id (list :answered "cancel")))
    (+my/database--confirm-done id nil)))

;; ====== EXEC ======

(defun +my/database--agent-exec (dir connection statement session cwd)
  "cmd/database exec's request in DIR: STATEMENT on CONNECTION (it allows
the agent's changes), asked of you first (SESSION's canvas, CWD's), its
rows counted first for an UPDATE or DELETE; run in a transaction only if
you proceed, committed only if it succeeds."
  (unless (+my/database-agent-write-p connection)
    (user-error "Refused: %s is read only for you (:agent-write t in .databases.eld lets you change it, each change after the user confirms)"
                (plist-get connection :name)))
  (let* ((kind (+my/database--kind statement))
         (ask (lambda (count)
                (condition-case err
                    (+my/database--confirm
                     session cwd connection statement count (cdr kind)
                     (lambda (proceed)
                       (if proceed
                           (+my/database--agent-commit dir connection statement)
                         (+my/database--agent-done dir 1 nil "The user didn't confirm it: nothing ran"))))
                  (error (+my/database--agent-done dir 1 nil (error-message-string err)))))))
    (if-let* ((count-sql (and (memq (car kind) '(update delete)) (+my/database--count-sql statement))))
        (+my/database--usql
         (+my/database-agent-url connection) count-sql
         (lambda (status out _err)
           (funcall ask (and (eql status 0)
                             (let ((rows (plist-get (car (+my/database--parse out)) :rows)))
                               (cdr (car (car rows))))))))
      (funcall ask nil))))

(defun +my/database--agent-commit (dir connection statement)
  "STATEMENT run on CONNECTION in a transaction of its own (BEGIN, it,
COMMIT in one usql, stopping at an error: committed only if it
succeeded), the request in DIR answered with what the database said."
  (+my/database--usql
   (+my/database-url connection) (concat "begin;\n" statement "\ncommit;")
   (lambda (status out err)
     ;; The schema changed: the agent's cached one built again when asked.
     (when (and (eql status 0) (eq (car (+my/database--kind statement)) 'ddl)
                (fboundp '+my/database-schema-forget))
       (+my/database-schema-forget connection))
     (if (eql status 0)
         (+my/database--agent-done
          dir 0 (concat (string-join (seq-remove (lambda (line) (member line '("BEGIN" "COMMIT")))
                                                 (seq-keep (lambda (item) (plist-get item :message))
                                                           (+my/database--parse out)))
                                     "\n")
                        "\nCommitted.\n"))
       (+my/database--agent-done dir 1 nil
                                 (concat (+my/database--error-message (if (string-empty-p err) "usql failed" err))
                                         "\nNothing was committed."))))))
