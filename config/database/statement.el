;;; $DOOMDIR/config/database/statement.el -*- lexical-binding: t; -*-
;; The statement at point in a .sql buffer: what's sent to its session, and
;; run (see .SQL FILES in config/database.el). Loaded from
;; config/database.el.

;; A buffer's statements, as usql splits them: each ends with a ; that isn't
;; in a string ('...', its '' kept), a quoted name ("...", MySQL's `...`), a
;; comment (-- to the line's end, /* ... */) or a PostgreSQL body between
;; dollar quotes ($$ ... $$, $body$ ... $body$; not $1, a parameter). A line
;; starting with \ (psql's commands: \d, \dt...) is one of its own. The last
;; may have no ;. Each from its first word (comments and blank lines before
;; it left out) to its ; (or its last word).

(defun +my/database--skip-quoted (close)
  "Point just after CLOSE (a string: its end), from inside what it closes;
at the buffer's end if it isn't closed. A ' or \" doubled inside is kept,
not an end."
  (let ((doubled (and (member close '("'" "\"")) (concat close close))))
    (while (and (search-forward close nil 'move)
                doubled
                (looking-at-p (regexp-quote close)))
      (forward-char 1))))

(defun +my/database-statements (&optional start end)
  "The statements between START and END (the buffer's), in order: a list
of (BEGIN . END), each from its first word to its ; (see above)."
  (save-excursion
    (save-restriction
      (narrow-to-region (or start (point-min)) (or end (point-max)))
      (goto-char (point-min))
      (let ((case-fold-search nil)
            statements begin last)
        (while (progn (skip-chars-forward " \t\n\r\f") (not (eobp)))
          (cond
           ;; Comments: skipped, never a statement's start nor end.
           ((looking-at-p "--")
            (forward-line 1))
           ((looking-at-p "/\\*")
            (forward-char 2)
            (+my/database--skip-quoted "*/"))
           ;; A \ command, first on its line: its line.
           ((and (null begin) (looking-at-p "\\\\")
                 (save-excursion (skip-chars-backward " \t") (bolp)))
            (let ((from (point)))
              (end-of-line)
              (skip-chars-backward " \t")
              (push (cons from (point)) statements)
              (forward-line 1)))
           ((looking-at-p ";")
            (forward-char 1)
            (when begin
              (push (cons begin (point)) statements)
              (setq begin nil)))
           (t
            (unless begin (setq begin (point)))
            (cond
             ((looking-at "['\"`]")
              (forward-char 1)
              (+my/database--skip-quoted (match-string 0)))
             ((looking-at "\\$\\([[:alpha:]_][[:alnum:]_]*\\)?\\$")
              (goto-char (match-end 0))
              (+my/database--skip-quoted (match-string 0)))
             (t
              ;; A word, a number, an operator: to the next thing that
              ;; counts (a quote, a comment, a ;, a $ quote, a space).
              (forward-char 1)
              (skip-chars-forward "^-/;'\"`$ \t\n\r\f")))
            ;; Where a statement without ; ends: its last word.
            (setq last (point)))))
        (when begin
          (push (cons begin last) statements))
        (nreverse statements)))))

(defun +my/database-statement-at (&optional pos)
  "The statement at POS (point), (BEGIN . END), or nil if the buffer has
none: the one POS is in; between two, the one ending on POS's line before
it (just after its ;), else the next, else the last."
  (let* ((pos (or pos (point)))
         (statements (+my/database-statements))
         (line-start (save-excursion (goto-char pos) (line-beginning-position))))
    (or (seq-find (lambda (s) (and (<= (car s) pos) (< pos (cdr s)))) statements)
        (seq-find (lambda (s) (and (= (cdr s) pos))) statements)
        (car (last (seq-filter (lambda (s) (and (<= (cdr s) pos) (>= (cdr s) line-start)))
                               statements)))
        (seq-find (lambda (s) (> (car s) pos)) statements)
        (car (last statements)))))
