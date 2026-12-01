;;; $DOOMDIR/config/database/sessions.el -*- lexical-binding: t; -*-
;; A usql session per connection, in a buffer of its own; statements sent to
;; it from .sql buffers (see SESSIONS and .SQL FILES in config/database.el).
;; Loaded from config/database.el.

(defvar sql-product-alist)
(defvar sql-interactive-product)
(defvar sql-input-ring-file-name)
(declare-function sql-add-product "sql")
(declare-function sql-interactive-mode "sql")

;; usql among sql.el's products: its sessions' mode (sql-interactive-mode)
;; needs one. Started by `+my/database-session', not sql.el's
;; `sql-product-interactive' (it waits seconds for a prompt usql doesn't
;; print here).
(after! sql
  (unless (assq 'usql sql-product-alist)
    (sql-add-product 'usql "usql"
                     :free-software t
                     :font-lock 'sql-mode-postgres-font-lock-keywords
                     :prompt-regexp "^"
                     :prompt-length 0
                     :terminator '(";" . ";"))))

;; ====== A CONNECTION'S SESSION ======

(defvar-local +my/database--session nil
  "In a session's buffer: its connection.")

(defun +my/database--session-name (connection)
  "The name of CONNECTION's session buffer: *usql: NAME (PROJECT)*, a
global one's without its project."
  (let ((root (plist-get connection :root)))
    (format "*usql: %s%s*" (plist-get connection :name)
            (if root (format " (%s)" (file-name-nondirectory (directory-file-name root))) ""))))

(defun +my/database-session-buffer (connection)
  "CONNECTION's session buffer if it runs, else nil."
  (let ((buffer (get-buffer (+my/database--session-name connection))))
    (and buffer (comint-check-proc buffer) buffer)))

(defun +my/database--history-file (connection)
  "Where CONNECTION's session keeps its history: Doom's cache."
  (expand-file-name (format "database/history/%s"
                            (md5 (concat (or (plist-get connection :root) "") "\0"
                                         (plist-get connection :name))))
                    doom-cache-dir))

(defun +my/database--session-args (connection)
  "usql's arguments for CONNECTION's session: its password from the
keyring (`+my/database-usql-options'), no pager, its URL."
  (append (+my/database-usql-options) (list "-P" "pager=off" (+my/database-url connection))))

(defun +my/database-session (connection)
  "CONNECTION's session buffer, started if it doesn't run (see SESSIONS
in config/database.el)."
  (require 'sql)
  (unless (executable-find +my/database-usql)
    (user-error "No usql: scripts/tools.sh installs it"))
  (or (+my/database-session-buffer connection)
      (let* ((name (+my/database--session-name connection))
             (root (plist-get connection :root))
             (buffer (get-buffer-create name))
             (history (+my/database--history-file connection)))
        (make-directory (file-name-directory history) t)
        (with-current-buffer buffer
          ;; A pipe, not a terminal: a terminal's line holds 1024 bytes at
          ;; most (macOS), a longer statement cut. usql then reads plain
          ;; lines, as with TERM=dumb (comint's).
          (let ((process-connection-type nil)
                (default-directory (or root default-directory)))
            (apply #'make-comint-in-buffer (substring name 1 -1) buffer +my/database-usql nil
                   (+my/database--session-args connection)))
          (let ((sql-interactive-product 'usql))
            (sql-interactive-mode))
          ;; Its history: kept per connection (sql.el writes it as the
          ;; session ends), read now.
          (setq-local sql-input-ring-file-name history)
          (let ((comint-input-ring-file-name history))
            (comint-read-input-ring t))
          (setq-local sql-connection (plist-get connection :name)
                      sql-buffer (buffer-name)
                      +my/database--session connection))
        buffer)))

;; ====== OPENING ONE ======

(defun +my/database-console (&optional connection)
  "A session on CONNECTION, asked for among the project's (the only one:
it), in a new pane (a tiled pane: config/tiling.el), or its pane if
it's shown."
  (interactive)
  (pop-to-buffer (+my/database-session (or connection (+my/database-read-connection "Session on: ")))))

(defun +my/database-session-show ()
  "The .sql buffer's connection's session, started if it doesn't run."
  (interactive)
  (+my/database-console (+my/database-connection)))

;; ====== SENDING TO IT ======

(defun +my/database--terminated (text)
  "TEXT (one or more statements) ended so usql runs it: a ; added unless it
ends with one, or is a \\ command."
  (let ((text (string-trim-right text)))
    (if (or (string-suffix-p ";" text)
            (string-match-p "\\(?:\\`\\|\n\\)[ \t]*\\\\[^\n]*\\'" text))
        text
      (concat text ";"))))

(defun +my/database-session-input (session text)
  "Send TEXT to SESSION as if typed there: shown as its input, in its
history; what was being typed there kept after it."
  (with-current-buffer session
    (let* ((process (get-buffer-process session))
           (mark (process-mark process))
           (typed (buffer-substring mark (point-max))))
      (delete-region mark (point-max))
      (goto-char mark)
      (insert text)
      (comint-send-input)
      (save-excursion (insert typed))
      (dolist (window (get-buffer-window-list session nil t))
        (set-window-point window (point))))))

(defun +my/database-send-text (text)
  "Send TEXT to the .sql buffer's connection's session (started if it
doesn't run), shown in its pane."
  (let* ((connection (+my/database-connection))
         (session (+my/database-session connection)))
    (setq-local sql-buffer (buffer-name session))
    (+my/database-session-input session (+my/database--terminated text))
    (unless (get-buffer-window session t)
      (display-buffer session))))

(defun +my/database-send-statement ()
  "Send the statement at point (the region, if active) to the buffer's
connection's session."
  (interactive)
  (if (use-region-p)
      (+my/database-send-region (region-beginning) (region-end))
    (pcase-let ((`(,begin . ,end) (or (+my/database-statement-at)
                                      (user-error "No statement here"))))
      (pulse-momentary-highlight-region begin end)
      (+my/database-send-text (buffer-substring-no-properties begin end)))))

(defun +my/database-send-region (begin end)
  "Send the region from BEGIN to END to the buffer's connection's session."
  (interactive "r")
  (+my/database-send-text (buffer-substring-no-properties begin end)))

(defun +my/database-send-buffer ()
  "Send the whole buffer to its connection's session."
  (interactive)
  (+my/database-send-region (point-min) (point-max)))
