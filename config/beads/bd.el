;;; $DOOMDIR/config/beads/bd.el -*- lexical-binding: t; -*-
;; beads.el mended for bd 1.x (it was written for bd 0.49). Loaded from
;; config/beads.el.

;; BD 1.x
;; beads.el (0.1.0) was written for bd 0.49, which ran a daemon it talked to;
;; bd 1.x has none, only its command line (`bd ... --json'), where beads.el
;; trips: its arguments built with string keys but read with symbols (create,
;; update, close, labels, dependencies all failed), flags bd renamed, `bd
;; show' answering a list, `bd delete' only previewing without --force, `bd
;; stats' nesting its counts under summary (the list's bar and S said 0), an
;; issue's epic as parent (beads.el read parent_id: P found no parent), `bd
;; show' without an issue's comments and dependents unless asked.
;; Mended here; the activity feed (`bd mutations')
;; and the merge conflicts view (`bd resolve-conflicts') are gone from bd and
;; say so. Only bd's command line is used (config/beads.el).
;; tests/unit/test-beads.el runs each against the real bd.
(defconst +my/beads--flags
  '(("--issue-type" . "--type")
    ("--acceptance-criteria" . "--acceptance"))
  "beads.el's flags bd renamed: (OLD . NEW).")

(defun +my/beads--symbol-keys-a (args)
  "`beads-backend-cli-execute''s ARGS (OPERATION ALIST ...) with ALIST's
keys symbols: beads.el's client makes them strings, its CLI reads symbols."
  (pcase-let ((`(,operation ,alist . ,rest) args))
    `(,operation
      ,(mapcar (lambda (pair)
                 (if (and (consp pair) (stringp (car pair)))
                     (cons (intern (car pair)) (cdr pair))
                   pair))
               alist)
      ,@rest)))

(defun +my/beads--flags-a (args)
  "bd's command line ARGS, with the flags bd renamed (see above); a delete
forced: without --force bd 1.x only previews it (and exits 0: beads.el said
\"Deleted\", nothing was), and beads.el has asked first. A list or ready of
every issue: bd 1.x lists 50 at most (ready 100), and no closed ones (the
list's status filter couldn't show them), unless asked; the list hides the
closed ones itself (config/beads/hidden.el). An issue shown with its
comments and the issues depending on it (an epic's, a blocker's): bd 1.x
only counts them, unless asked."
  (let ((args (mapcar (lambda (arg) (or (cdr (assoc arg +my/beads--flags)) arg)) args)))
    (pcase (car args)
      ((and "delete" (guard (not (member "--force" args))))
       (append args '("--force")))
      ("show"
       (append args (seq-remove (lambda (flag) (member flag args))
                                '("--include-comments" "--include-dependents"))))
      ("list"
       (append args
               (unless (member "--limit" args) '("--limit" "0"))
               (unless (member "--status" args) '("--all"))))
      ((and "ready" (guard (not (member "--limit" args))))
       (append args '("--limit" "0")))
      (_ args))))

(defun +my/beads--no-daemon-a (flags)
  "beads.el's extra FLAGS, without --no-daemon (bd 1.x has no daemon, nor the flag)."
  (remove "--no-daemon" flags))

(defun +my/beads--one-issue-a (result)
  "`bd show''s RESULT, a list of the one issue: the issue."
  (if (and (consp result) (consp (car result)) (consp (caar result)))
      (car result)
    result))

(defun +my/beads--parent-id (issue)
  "ISSUE (bd's JSON) with its epic as parent_id too, where beads.el reads it
\(bd 1.x says parent): P (its parent), its view's Parent: row, C's filter."
  (if-let* (((consp issue))
            (parent (alist-get 'parent issue))
            ((not (alist-get 'parent_id issue))))
      (cons (cons 'parent_id parent) issue)
    issue))

(defun +my/beads--parent-ids-a (result)
  "`beads-client-show''s or `beads-client-list''s RESULT, an issue or a list of
them: each with its parent_id (see `+my/beads--parent-id')."
  (cond ((and (consp result) (consp (car result)) (symbolp (caar result)))
         (+my/beads--parent-id result))
        ((sequencep result) (mapcar #'+my/beads--parent-id result))
        (t result)))

(defun +my/beads--stats-summary-a (stats)
  "`bd stats''s STATS with its summary's counts at the top, where beads.el
reads them (bd 0.49 had them there); the rest kept."
  (if-let* (((consp stats))
            (summary (alist-get 'summary stats))
            ((consp summary)))
      (append summary (assq-delete-all 'summary (copy-alist stats)))
    stats))

;; BD'S JSON
;; Read by Emacs's own parser, in the shapes json.el's `json-read' gave
;; beads.el: objects alists with symbol keys, arrays vectors, null nil, false
;; :json-false; a top-level array a list. json-read took ~0.25 s for this
;; project's list (bd list --all, 3 MB), Emacs waiting, at each change; this,
;; ~10 ms. Its errors are `json-error's too.
(defun +my/beads--json ()
  "bd's JSON at point, read as beads.el reads it (see above)."
  (let ((output (json-parse-buffer :object-type 'alist :array-type 'array
                                   :null-object nil :false-object :json-false)))
    (if (vectorp output) (append output nil) output)))

;; BD'S WARNINGS
;; beads.el waits for bd with its output and its warnings in one buffer
;; (`beads-backend-cli-execute'): a warning of bd's before its JSON (beads.role
;; not configured, GH#2950, in a project fetched with bd bootstrap) and
;; beads.el couldn't read it ("CLI returned invalid JSON"): the list came
;; empty, its bar and its closed issues' notice only with the next refresh
;; in the background (config/beads/refresh.el, reading them apart). Apart
;; here too: bd's warnings said with its failure only.
(defun +my/beads-cli-execute-a (operation args &optional project-root)
  "`beads-backend-cli-execute': bd run for OPERATION with ARGS in
PROJECT-ROOT, its JSON read without its warnings (see above)."
  (let* ((backend (beads-backend-for-project))
         (program (beads-backend-cli-program-path backend))
         (cmd-args (append (when-let* ((fn (beads-backend-cli-extra-flags backend)))
                             (funcall fn operation))
                           (funcall (beads-backend-op-to-cli-args backend) operation args)
                           '("--json")))
         (errors (make-temp-file "beads-errors-")))
    (unwind-protect
        (with-temp-buffer
          (let* ((default-directory (or project-root default-directory))
                 (code (apply #'call-process program nil (list t errors) nil cmd-args)))
            (unless (zerop code)
              (signal 'beads-backend-error
                      (list (format "CLI failed with exit code %d: %s" code
                                    (string-trim
                                     (concat (buffer-string)
                                             (with-temp-buffer
                                               (insert-file-contents errors)
                                               (buffer-string))))))))
            (goto-char (point-min))
            (condition-case nil
                (+my/beads--json)
              (json-error
               (signal 'beads-backend-error
                       (list (format "CLI returned invalid JSON: %s" (buffer-string))))))))
      (delete-file errors))))

(defun +my/beads--gone (what)
  (user-error "Beads: bd %s has no %s (beads.el was written for bd 0.49)"
              (or (ignore-errors (car (process-lines "bd" "version"))) "1.x")
              what))

(defun +my/beads-activity-a (&rest _)
  (+my/beads--gone "activity feed"))

(defun +my/beads-conflicts-a (&rest _)
  (+my/beads--gone "merge conflicts view (bd conflicts, in a terminal)"))

(after! beads-backend
  (advice-add 'beads-backend-cli-execute :filter-args #'+my/beads--symbol-keys-a)
  ;; Innermost: the other advice around it.
  (advice-add 'beads-backend-cli-execute :override #'+my/beads-cli-execute-a '((depth . 100))))
(after! beads-backend-bd
  (advice-add 'beads-backend-bd--operation-to-cli-args :filter-return #'+my/beads--flags-a)
  (advice-add 'beads-backend-bd--cli-extra-flags :filter-return #'+my/beads--no-daemon-a))
(after! beads-client
  (advice-add 'beads-client-show :filter-return #'+my/beads--one-issue-a)
  (advice-add 'beads-client-stats :filter-return #'+my/beads--stats-summary-a)
  ;; Outermost: around the answers fetched in the background too
  ;; (config/beads/refresh.el).
  (advice-add 'beads-client-show :filter-return #'+my/beads--parent-ids-a '((depth . -90)))
  (advice-add 'beads-client-list :filter-return #'+my/beads--parent-ids-a '((depth . -90))))
(advice-add 'beads-activity :override #'+my/beads-activity-a)
(advice-add 'beads-conflicts :override #'+my/beads-conflicts-a)
