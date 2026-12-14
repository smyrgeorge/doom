;;; $DOOMDIR/config/beads/refresh.el -*- lexical-binding: t; -*-
;; Issue lists refreshed in the background, each keeping its own issues.
;; Loaded from config/beads.el.

;; EACH LIST ITS OWN ISSUES
;; beads.el kept a list's issues in one variable for every list
;; (`beads-list--issues', "for current buffer" its doc says, but global):
;; with two projects' lists open, the one refreshed last won, and the other
;; read that project's issues: its sections' separators, its P0 rows' tint,
;; t (toggle marks), * m, the filter by type, the preview, the issue at point
;; sent to the agent. Each list keeps its own now (doom-o5t.5).
(after! beads-list
  (make-variable-buffer-local 'beads-list--issues))

;; IN THE BACKGROUND
;; bd takes ~0.5 s to answer (bd list 0.35 s, bd stats 0.16 s: its database
;; started each time), and beads.el waits for it: Emacs froze that long every
;; 30 s for each open list (beads-autoupdate's timer), shown or not, after
;; each of an agent's bd commands, and for each list after an issue's edit.
;; Those refreshes now ask bd in the background, and redraw the list (or the
;; issue) once its answers came, with beads.el's own code (given them instead
;; of asking bd again). A buffer not shown in a window isn't refreshed: it is
;; when it's shown again. A refresh on its way isn't started again; one the
;; user asks for (gr, an edit in the list) is done as before, waited for, and
;; cancels the one on its way (its answer would be older). One that can't
;; start (no bd) leaves nothing behind, and is said once (the timer's every
;; 30 s said it again, and left a process and two buffers each time), until
;; a refresh works again.
;;
;; Drawn again only when bd's answers changed: the timer's refresh every 30 s
;; read bd's whole answer (3 MB of JSON for 1300 issues: 0.2 s, Emacs
;; waiting) and drew the list again, nothing changed. A list or an issue keeps
;; bd's outputs it was drawn from in the background; the same again, and the
;; buffer untouched since (no gr, no other draw), they're neither read nor
;; drawn (doom-ijuj.29). A list whose width changed is drawn again all the
;; same (config/beads/look.el).
(defvar-local +my/beads--fetching nil
  "This buffer's refresh on its way: (TOKEN . PROCESSES).")

(defvar-local +my/beads--stale nil
  "Non-nil when this buffer wasn't refreshed while not shown.")

(defvar-local +my/beads--drawn nil
  "What this buffer shows, drawn in the background: (TICK . OUTPUTS), bd's
outputs ((OPERATION . TEXT) ...) and its `buffer-chars-modified-tick' once
drawn from them; nil once it may show something else (see above).")

(defvar +my/beads--failure nil
  "What a refresh in the background said last of its failure (said once).")

(defvar +my/beads--fetched nil
  "While a buffer is redrawn from bd's answers fetched in the background: an
alist ((OPERATION . ANSWER) ...), what beads.el's client then returns.")

(defun +my/beads--cli-root ()
  "Where beads.el runs bd: its database's project, else this folder."
  (or (when-let* ((db (beads-client--find-database)))
        (file-name-directory (directory-file-name (file-name-directory db))))
      default-directory))

(defun +my/beads--output (process errors)
  "PROCESS's output, finished: its text, or (:error MESSAGE) with ERRORS, its
standard error."
  (with-current-buffer (process-buffer process)
    (let ((code (process-exit-status process)))
      (if (and (eq (process-status process) 'exit) (zerop code))
          (buffer-string)
        (list :error (format "CLI failed with exit code %d: %s" code
                             (string-trim (concat (buffer-string) errors))))))))

(defun +my/beads--read (text)
  "bd's output TEXT read as beads.el reads it (a list for an array), or
\(:error MESSAGE)."
  (with-temp-buffer
    (insert text)
    (goto-char (point-min))
    (condition-case nil
        (let ((output (json-read)))
          (if (vectorp output) (append output nil) output))
      (error (list :error (format "CLI returned invalid JSON: %s" text))))))

(defun +my/beads--bd-async (operation args callback)
  "bd run for OPERATION with ARGS (an alist), as beads.el's command line runs
it, not waited for: CALLBACK called with its output (see `+my/beads--output')
when it ends, unless it was deleted. The process. bd not started (not found):
an error, nothing left behind."
  (let* ((backend (beads-backend-for-project))
         (program (beads-backend-cli-program-path backend))
         (flags (append (when-let* ((fn (beads-backend-cli-extra-flags backend)))
                          (funcall fn operation))
                        (funcall (beads-backend-op-to-cli-args backend) operation args)
                        '("--json")))
         (default-directory (+my/beads--cli-root))
         (_ (unless (executable-find program)
              (error "%s not found (scripts/tools.sh installs bd)" program)))
         (out (generate-new-buffer " *beads-fetch*" t))
         (err (generate-new-buffer " *beads-fetch-errors*" t))
         (stderr (make-pipe-process :name "beads-fetch-errors" :buffer err :noquery t)))
    (condition-case error
        (make-process
         :name "beads-fetch" :buffer out :stderr stderr :noquery t
         :connection-type 'pipe
         :command (cons program flags)
         :sentinel (lambda (process _event)
                     (unless (process-live-p process)
                       (unwind-protect
                           (unless (process-get process 'cancelled)
                             (funcall callback (+my/beads--output
                                                process (with-current-buffer err (buffer-string)))))
                         (delete-process stderr)
                         (kill-buffer out)
                         (kill-buffer err)))))
      (error
       (delete-process stderr)
       (kill-buffer out)
       (kill-buffer err)
       (signal (car error) (cdr error))))))

(defun +my/beads--failed (text)
  "A refresh in the background failed, as TEXT says: said, unless it was the
last time (see above)."
  (unless (equal text +my/beads--failure)
    (setq +my/beads--failure text)
    (message "%s" text)))

(defun +my/beads--cancel (&optional buffer)
  "BUFFER's (else this one's) refresh on its way, cancelled."
  (with-current-buffer (or buffer (current-buffer))
    (when-let* ((fetching +my/beads--fetching))
      (setq +my/beads--fetching nil)
      (dolist (process (cdr fetching))
        (process-put process 'cancelled t)
        (when (process-live-p process)
          (delete-process process))))))

(defun +my/beads--fetch (buffer operations done &optional changed)
  "bd asked for each of OPERATIONS ((OPERATION . ARGS) ...) in the background,
from BUFFER: DONE called in BUFFER with their answers ((OPERATION . ANSWER)
...) once all came. One failed, or bd couldn't start: said as beads.el says
it (once, see above), the rest dropped. CHANGED: DONE called only if their
outputs aren't those BUFFER shows (see `+my/beads--drawn')."
  (with-current-buffer buffer
    (let ((token (list 'fetch))
          (outputs nil))
      (setq +my/beads--fetching (list token))
      (condition-case error
          (dolist (operation operations)
            (push (+my/beads--bd-async
                   (car operation) (cdr operation)
                   (lambda (output)
                     (when (buffer-live-p buffer)
                       (with-current-buffer buffer
                         ;; Still this buffer's refresh (not cancelled).
                         (when (eq (car +my/beads--fetching) token)
                           (if (eq (car-safe output) :error)
                               (progn (+my/beads--cancel)
                                      (+my/beads--failed (format "Failed to fetch issues: %s" (cadr output))))
                             (push (cons (car operation) output) outputs)
                             (when (= (length outputs) (length operations))
                               (setq +my/beads--fetching nil)
                               (+my/beads--arrived outputs done changed))))))))
                  (cdr +my/beads--fetching)))
        (error
         (+my/beads--cancel)
         (+my/beads--failed (format "Failed to fetch issues: %s" (error-message-string error))))))))

(defun +my/beads--arrived (outputs done changed)
  "A refresh's OUTPUTS ((OPERATION . TEXT) ...), all come, in its buffer: read
and given to DONE (see `+my/beads--fetch'); with CHANGED, not if they're
those the buffer shows, and kept as those it shows once DONE drew them."
  (let ((outputs (sort outputs (lambda (a b) (string< (car a) (car b))))))
    (if (and changed
             (equal (cdr +my/beads--drawn) outputs)
             (eql (car +my/beads--drawn) (buffer-chars-modified-tick)))
        (setq +my/beads--failure nil)
      (let* ((answers (mapcar (lambda (output) (cons (car output) (+my/beads--read (cdr output))))
                              outputs))
             (failed (seq-find (lambda (answer) (eq (car-safe (cdr answer)) :error)) answers)))
        (if failed
            (+my/beads--failed (format "Failed to fetch issues: %s" (nth 2 failed)))
          (setq +my/beads--failure nil)
          (funcall done answers)
          (when changed
            (setq +my/beads--drawn (cons (buffer-chars-modified-tick) outputs))))))))

(defun +my/beads--redraw (buffer answers fn &rest args)
  "FN called with ARGS in BUFFER, beads.el's client answering with ANSWERS
(see `+my/beads--fetched'); in its window, if it has one (beads.el keeps
the place of the selected one), and quietly."
  (when (buffer-live-p buffer)
    (let ((+my/beads--fetched answers)
          (inhibit-message (or inhibit-message (not (eq (window-buffer) buffer)))))
      (if-let* ((window (get-buffer-window buffer 'visible)))
          (with-selected-window window
            (apply fn args))
        (with-current-buffer buffer
          (apply fn args))))))

(defun +my/beads-refresh-async (&optional buffer silent redraw)
  "Refresh BUFFER (else this one), an issue list or an issue, in the
background (see above); SILENT, no message. Drawn again only if bd's
answers changed (see above), or REDRAW."
  (let ((buffer (or buffer (current-buffer))))
    (when (buffer-live-p buffer)
      (with-current-buffer buffer
        (when redraw
          (setq +my/beads--drawn nil))
        (cond ((not (derived-mode-p '(beads-list-mode beads-detail-mode beads-detail-vui-mode))))
              ((not (get-buffer-window buffer 'visible))
               (setq +my/beads--stale t))
              (+my/beads--fetching)    ; on its way
              ((derived-mode-p 'beads-list-mode)
               (setq +my/beads--stale nil)
               (+my/beads--fetch
                buffer
                `(("list") ,@(and beads-list-show-header-stats '(("stats"))))
                (lambda (answers)
                  (+my/beads--redraw buffer answers #'beads-list-refresh silent))
                'changed))
              (beads-detail--current-issue-id
               (setq +my/beads--stale nil)
               (+my/beads--fetch
                buffer
                `(("show" (id . ,beads-detail--current-issue-id)))
                (lambda (answers)
                  (let ((inhibit-message t))
                    (+my/beads--redraw buffer answers #'beads-detail-refresh)))
                'changed)))))))

;; beads.el's client, answering with what was fetched.
(defun +my/beads--fetched-list-a (fn &rest args)
  "`beads-client-list': what was fetched (see above), else bd's answer."
  (if-let* ((answer (and (null args) (assoc "list" +my/beads--fetched))))
      (cdr answer)
    (apply fn args)))

(defun +my/beads--fetched-stats-a (fn &rest args)
  "`beads-client-stats': what was fetched, its counts at the top (config/beads/bd.el)."
  (if-let* ((answer (assoc "stats" +my/beads--fetched)))
      (+my/beads--stats-summary-a (cdr answer))
    (apply fn args)))

(defun +my/beads--fetched-show-a (fn id &rest args)
  "`beads-client-show' of ID: what was fetched, the issue (not bd 1.x's list of
it, config/beads/bd.el), else bd's answer."
  (if-let* ((answer (cdr (assoc "show" +my/beads--fetched)))
            (issue (+my/beads--one-issue-a answer))
            ((equal (alist-get 'id issue) id)))
      issue
    (apply fn id args)))

(defun +my/beads-cancel-a (&rest _)
  "A refresh waited for (gr, an edit): the one on its way cancelled, and
what it was drawn from in the background forgotten (see above)."
  (unless +my/beads--fetched
    (setq +my/beads--drawn nil)
    (+my/beads--cancel)))

;; beads.el's timer and its lists after an issue's edit: in the background.
(defun +my/beads-autoupdate-a ()
  "`beads-autoupdate--refresh': in the background (see above)."
  (when (derived-mode-p 'beads-list-mode)
    (+my/beads-refresh-async (current-buffer) (not beads-autoupdate-message))))

(defun +my/beads-refresh-lists-a ()
  "`beads-detail--refresh-list-buffers': each list in the background."
  (dolist (buffer (buffer-list))
    (when (eq (buffer-local-value 'major-mode buffer) 'beads-list-mode)
      (+my/beads-refresh-async buffer t))))

;; Shown again: refreshed, if it missed one.
(defun +my/beads--shown-h (window)
  "WINDOW shows this buffer now: refreshed if it wasn't while hidden."
  (with-current-buffer (window-buffer window)
    (when +my/beads--stale
      (+my/beads-refresh-async (current-buffer) t))))

(defun +my/beads--follow-h ()
  "In an issue list or an issue: refreshed when shown again (if it missed
one), its refresh on its way cancelled when it's killed."
  (add-hook 'window-buffer-change-functions #'+my/beads--shown-h nil t)
  (add-hook 'kill-buffer-hook #'+my/beads--cancel nil t))

(add-hook 'beads-list-mode-hook #'+my/beads--follow-h)
(add-hook 'beads-detail-mode-hook #'+my/beads--follow-h)
(add-hook 'beads-detail-vui-mode-hook #'+my/beads--follow-h)

(after! beads-client
  (advice-add 'beads-client-list :around #'+my/beads--fetched-list-a)
  (advice-add 'beads-client-stats :around #'+my/beads--fetched-stats-a)
  (advice-add 'beads-client-show :around #'+my/beads--fetched-show-a))
(after! beads-list
  (advice-add 'beads-list-refresh :before #'+my/beads-cancel-a))
(after! beads-detail
  (advice-add 'beads-detail-refresh :before #'+my/beads-cancel-a)
  (advice-add 'beads-detail--refresh-list-buffers :override #'+my/beads-refresh-lists-a))
(after! beads-autoupdate
  (advice-add 'beads-autoupdate--refresh :override #'+my/beads-autoupdate-a))
