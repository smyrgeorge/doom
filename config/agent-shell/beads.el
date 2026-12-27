;;; $DOOMDIR/config/agent-shell/beads.el -*- lexical-binding: t; -*-
;; Issues for the agent: a project's Beads issues (config/beads.el) in its
;; sessions (see ISSUES FOR THE AGENT there). Loaded from config/agent-shell.el.

;; THE PROJECT'S ISSUES

(defun +my/agent-shell-beads--root (&optional dir)
  "DIR's (else the session's, else a new session's) folder, if it tracks its
issues with Beads (a .beads/ folder there)."
  (let ((dir (file-name-as-directory
              (expand-file-name (or dir (if (fboundp 'agent-shell-cwd)
                                            (agent-shell-cwd)
                                          default-directory))))))
    (and (file-directory-p (expand-file-name ".beads" dir))
         dir)))

(defun +my/agent-shell-beads--bd (root &rest args)
  "bd's output with ARGS in ROOT, or nil (no bd, or it failed)."
  (when (executable-find "bd")
    (with-temp-buffer
      (let ((default-directory root))
        (when (eql 0 (ignore-errors (apply #'call-process "bd" nil '(t nil) nil args)))
          (string-trim (buffer-string)))))))

;; WHAT THE AGENT IS TOLD (config/agent-shell/context.el)

;; Beads' guide once: a project whose Claude Code settings run bd prime as a
;; session starts (a SessionStart hook: `bd setup claude' adds one; this
;; config's own .claude/settings.json has it) gives Claude Code the guide
;; already, 7 KB: claude-agent-acp loads the user's, the project's and its
;; local settings, as Claude Code in a terminal does. Another agent reads
;; none of them: it's given the guide. The guide says to claim and close issues
;; with bd, which a crew's agent is denied (config/agent-workspace.el): its own
;; is scripts/beads-prime.sh's, which the hook of this config runs too.
(defun +my/agent-shell-beads--claude-settings (root)
  "Claude Code's settings files for a session in ROOT: the project's, its
local ones, the user's."
  (list (expand-file-name ".claude/settings.json" root)
        (expand-file-name ".claude/settings.local.json" root)
        (expand-file-name "settings.json" (or (getenv "CLAUDE_CONFIG_DIR") "~/.claude"))))

(defun +my/agent-shell-beads--primed-p (root)
  "Non-nil if Claude Code's settings for ROOT run bd prime when a session
starts (see above)."
  (seq-some
   (lambda (file)
     (when-let* (((file-readable-p file))
                 (settings (ignore-errors
                             (with-temp-buffer
                               (insert-file-contents file)
                               (json-parse-buffer :object-type 'alist :array-type 'list
                                                  :null-object nil :false-object nil)))))
       (seq-some (lambda (matcher)
                   (seq-some (lambda (hook)
                               (let ((command (alist-get 'command hook)))
                                 (and (stringp command)
                                      (string-match-p "\\bbd prime\\b\\|/beads-prime\\.sh\\b" command))))
                             (alist-get 'hooks matcher)))
                 (alist-get 'SessionStart (alist-get 'hooks settings)))))
   (+my/agent-shell-beads--claude-settings root)))

(defun +my/agent-shell-beads--claude-code-p ()
  "Non-nil if the session whose context is worked out is Claude Code's
\(`+my/agent-shell-context-config'), or none is said (the default agent):
only Claude Code reads Claude Code's settings."
  (memq (map-elt +my/agent-shell-context-config :identifier) '(nil claude-code)))

(declare-function +my/agent-workspace-agent-context "agent-workspace/doom")

(defun +my/agent-shell-beads--guide (root)
  "Beads' guide for the session starting in ROOT: bd prime's; a crew's agent's,
scripts/beads-prime.sh's."
  (if (and (fboundp '+my/agent-workspace-agent-context) (+my/agent-workspace-agent-context))
      (with-temp-buffer
        ;; It only looks at whether there's a name.
        (let ((default-directory root)
              (process-environment (cons "AGENT_WORKSPACE_AGENT=crew" process-environment)))
          (when (eql 0 (call-process (expand-file-name "scripts/beads-prime.sh" doom-user-dir) nil '(t nil) nil))
            (string-trim (buffer-string)))))
    (+my/agent-shell-beads--bd root "prime")))

(defun +my/agent-shell-beads-context ()
  "For a session in a project tracking its issues with Beads: what its agent
is told of them, Beads' guide after (see ISSUES FOR THE AGENT), unless it's
Claude Code and the project's Claude Code settings give it already (see
above); else nil."
  (when-let* ((root (+my/agent-shell-beads--root))
              ((executable-find "bd")))
    (string-join (delq nil (list +my/agent-shell-beads-context
                                 (and +my/agent-shell-beads-prime
                                      (not (and (+my/agent-shell-beads--claude-code-p)
                                                (+my/agent-shell-beads--primed-p root)))
                                      (+my/agent-shell-beads--guide root))))
                 "\n\n")))

(add-hook '+my/agent-shell-context-functions #'+my/agent-shell-beads-context t)

;; EMACS FOLLOWS THE AGENT'S CHANGES
;; Each of the agent's shell commands running bd, once done: the project's issue
;; lists and issues open in Emacs refreshed (once for a burst of them in that
;; project, each project its own: one for all refreshed only the last one's),
;; in the background (config/beads/refresh.el: those not shown, once shown
;; again).

(defconst +my/agent-shell-beads--command-regexp
  "\\(?:\\`\\|[;&|(`\"']\\|\\$(\\|[[:space:]]\\)bd\\(?:[[:space:]]\\|[\"']\\|\\'\\)"
  "A shell command running bd: also one a shell runs quoted, as agent-shell
writes an argv (bash -lc \"bd list --json\").")

(defvar +my/agent-shell-beads--refresh-timers (make-hash-table :test #'equal)
  "Each project's refresh to come: its root -> a timer.")

(defun +my/agent-shell-beads--buffers (root)
  "Beads' issue lists and issues of ROOT's project."
  (seq-filter (lambda (buffer)
                (with-current-buffer buffer
                  (and (derived-mode-p '(beads-list-mode beads-detail-mode beads-detail-vui-mode))
                       (string-prefix-p root (file-name-as-directory
                                              (expand-file-name default-directory))))))
              (buffer-list)))

(defun +my/agent-shell-beads-refresh (root)
  "Refresh the issue lists and issues of ROOT's project open in Emacs."
  (remhash root +my/agent-shell-beads--refresh-timers)
  (dolist (buffer (+my/agent-shell-beads--buffers root))
    (with-current-buffer buffer
      (with-demoted-errors "Beads refresh: %S"
        (let ((inhibit-message t))
          (cond ((fboundp '+my/beads-refresh-async) (+my/beads-refresh-async buffer t))
                ((derived-mode-p 'beads-list-mode) (beads-list-refresh))
                ((fboundp 'beads-detail-refresh) (beads-detail-refresh))))))))

(defun +my/agent-shell-beads--tool-call (root event)
  "EVENT (a tool call updated) in a session in ROOT: a bd command done
refreshes ROOT's issues soon."
  (let* ((tool-call (map-nested-elt event '(:data :tool-call)))
         (command (map-elt tool-call :command)))
    (when (and (member (map-elt tool-call :status) '("completed" "failed"))
               (stringp command)
               (string-match-p +my/agent-shell-beads--command-regexp command))
      (when-let* ((timer (gethash root +my/agent-shell-beads--refresh-timers))
                  ((timerp timer)))
        (cancel-timer timer))
      (puthash root (run-at-time 0.3 nil #'+my/agent-shell-beads-refresh root)
               +my/agent-shell-beads--refresh-timers))))

(defun +my/agent-shell-beads--watch-h ()
  "In a new session in a project tracking its issues with Beads: follow
the agent's bd commands (see above)."
  (when-let* ((root (+my/agent-shell-beads--root)))
    (agent-shell-subscribe-to
     :shell-buffer (current-buffer)
     :event 'tool-call-update
     :on-event (lambda (event) (+my/agent-shell-beads--tool-call root event)))))

(add-hook 'agent-shell-mode-hook #'+my/agent-shell-beads--watch-h)

;; AN ISSUE INTO THE PROMPT
;; SPC m i: one of the project's open issues, picked, into the prompt. Each
;; drawn as the issue list draws it (config/beads/look.el): its status icon
;; (○ ready, ◔ in progress, ⊘2 blocked by 2), priority badge and type icon,
;; its id and title, then an epic's progress (its issues done of all) and its
;; labels as tags, who has it muted. Grouped as you'd take them, a title over
;; each: Ready (open, nothing open blocking it, as the list says), In
;; progress, Blocked, Deferred; P0 first in each. A row as wide as the
;; minibuffer: a long title cut with … so what's after it shows, that dropped
;; first when the title would be left under 20 columns.

(defun +my/agent-shell-beads--text (issue)
  "How ISSUE (bd's JSON) goes into a prompt: Beads issue ID: title."
  (format "Beads issue %s: %s" (alist-get 'id issue) (alist-get 'title issue)))

(defconst +my/agent-shell-beads--groups
  '((ready . "Ready") (in_progress . "In progress") (blocked . "Blocked")
    (deferred . "Deferred") (other . "Other"))
  "The picker's groups, in their order: (GROUP . TITLE) (see above).")

(defun +my/agent-shell-beads--group (issue)
  "ISSUE's group in the picker (see above), its blockers counted as the issue
list counts them (`+my/beads--statuses' bound)."
  (pcase (alist-get 'status issue)
    ("in_progress" 'in_progress)
    ("deferred" 'deferred)
    ("blocked" 'blocked)
    ("open" (if (> (+my/beads--blockers issue) 0) 'blocked 'ready))
    (_ 'other)))

(defun +my/agent-shell-beads--picker (issues)
  "ISSUES (bd's JSON, closed ones too) as the picker shows them (see above):
a plist, :rows its open ones ((CANDIDATE ISSUE GROUP PREFIX AFTER)...) in
their order, CANDIDATE \"ID  TITLE\" (the ids a column), PREFIX its icons and
badge (a column too), AFTER what follows its title; :ids a table, id ->
its row."
  (let ((statuses (make-hash-table :test #'equal))
        (children (make-hash-table :test #'equal)))
    (dolist (issue issues)
      (puthash (alist-get 'id issue) (alist-get 'status issue) statuses)
      (when-let* ((parent (alist-get 'parent issue)))
        (let ((counts (gethash parent children (cons 0 0))))
          (puthash parent (cons (+ (car counts) (if (equal (alist-get 'status issue) "closed") 1 0))
                                (1+ (cdr counts)))
                   children))))
    (let* ((+my/beads--statuses statuses)
           (open (seq-remove (lambda (issue) (equal (alist-get 'status issue) "closed")) issues))
           (grouped (mapcar (lambda (issue) (cons issue (+my/agent-shell-beads--group issue))) open))
           (order (mapcar #'car +my/agent-shell-beads--groups))
           (sorted (sort grouped
                         (lambda (a b)
                           (let ((ga (seq-position order (cdr a)))
                                 (gb (seq-position order (cdr b))))
                             (if (/= ga gb)
                                 (< ga gb)
                               (< (or (alist-get 'priority (car a)) 9)
                                  (or (alist-get 'priority (car b)) 9)))))))
           (id-width (apply #'max 0 (mapcar (lambda (issue) (string-width (alist-get 'id issue))) open)))
           (cells (mapcar (lambda (entry)
                            (let ((issue (car entry)))
                              (list (+my/beads-format-status issue)
                                    (+my/beads-format-priority issue)
                                    (+my/beads-format-type issue))))
                          sorted))
           (widest (lambda (n) (apply #'max 0 (mapcar (lambda (cell) (string-width (nth n cell))) cells))))
           (pad (lambda (text width) (concat text (make-string (max 0 (- width (string-width text))) ?\s))))
           (status-width (funcall widest 0))
           (type-width (funcall widest 2))
           (ids (make-hash-table :test #'equal))
           (rows
            (cl-mapcar
             (lambda (entry cell)
               (let* ((issue (car entry))
                      (counts (gethash (alist-get 'id issue) children))
                      (assignee (alist-get 'assignee issue))
                      (after (string-join
                              (delq nil (append
                                         (list (and counts (+my/beads--progress (car counts) (cdr counts))))
                                         (mapcar #'+my/beads--label-tag (append (alist-get 'labels issue) nil))
                                         (list (and (stringp assignee) (not (string-empty-p assignee))
                                                    (propertize assignee 'face 'shadow)))))
                              " "))
                      (row (list (concat (funcall pad (alist-get 'id issue) id-width) "  "
                                         (or (alist-get 'title issue) ""))
                                 issue (cdr entry)
                                 (concat (funcall pad (nth 0 cell) status-width)
                                         (nth 1 cell) " "
                                         (funcall pad (nth 2 cell) type-width) " ")
                                 after)))
                 (puthash (alist-get 'id issue) row ids)
                 row))
             sorted cells)))
      (list :rows rows :ids ids :id-width id-width))))

(defun +my/agent-shell-beads--row (picker candidate)
  "CANDIDATE's row in PICKER (`+my/agent-shell-beads--picker'), by its id:
CANDIDATE may be its text cut to fit."
  (gethash (car (split-string candidate)) (plist-get picker :ids)))

(defun +my/agent-shell-beads--fit (picker candidate width)
  "CANDIDATE of PICKER as its row shows it, WIDTH columns at most:
\(TEXT PREFIX SUFFIX), as an affixation function gives them (see above)."
  (pcase-let* ((`(,_ ,_ ,_ ,prefix ,after) (+my/agent-shell-beads--row picker candidate))
               (suffix (if (string-empty-p after) "" (concat "  " after)))
               (room (- width (string-width prefix) (string-width suffix))))
    ;; The title left under 20 columns: what's after it goes first.
    (when (< (- room (plist-get picker :id-width) 2) 20)
      (setq suffix ""
            room (- width (string-width prefix))))
    (list (if (> (string-width candidate) room)
              (truncate-string-to-width candidate (max 1 room) nil nil "…")
            candidate)
          prefix suffix)))

(defun +my/agent-shell-beads--table (picker)
  "A completion table of PICKER's rows (`+my/agent-shell-beads--picker'),
drawn and grouped (see above), in their order."
  (let ((candidates (mapcar #'car (plist-get picker :rows))))
    (lambda (string predicate action)
      (if (eq action 'metadata)
          `(metadata
            (display-sort-function . identity)
            (cycle-sort-function . identity)
            (group-function
             . ,(lambda (candidate transform)
                  (if transform
                      candidate
                    (alist-get (nth 2 (+my/agent-shell-beads--row picker candidate))
                               +my/agent-shell-beads--groups))))
            (affixation-function
             . ,(lambda (shown)
                  (let ((width (1- (window-body-width (or (active-minibuffer-window) (minibuffer-window))))))
                    (mapcar (lambda (candidate) (+my/agent-shell-beads--fit picker candidate width))
                            shown)))))
        (complete-with-action action candidates string predicate)))))

(defun +my/agent-shell-beads-insert ()
  "One of the project's open issues, picked, into this session's prompt (see
AN ISSUE INTO THE PROMPT, and ISSUES FOR THE AGENT in config/agent-shell.el)."
  (interactive)
  (let ((shell (if (derived-mode-p 'agent-shell-mode)
                   (current-buffer)
                 (user-error "Not in an agent-shell"))))
    (let* ((root (or (+my/agent-shell-beads--root)
                     (user-error "This session's project doesn't track its issues with Beads (bd init)")))
           (picker (progn (require 'beads)
                          (+my/agent-shell-beads--picker (let ((default-directory root))
                                                           (append (beads-client-list) nil)))))
           (choice (if (plist-get picker :rows)
                       (completing-read "Issue: " (+my/agent-shell-beads--table picker) nil t)
                     (user-error "No open issues"))))
      (agent-shell-insert :text (+my/agent-shell-beads--text
                                 (nth 1 (+my/agent-shell-beads--row picker choice)))
                          :shell-buffer shell))))

(defun +my/agent-shell-beads--issue-here ()
  "The issue at point (an issue list) or shown (an issue's buffer)."
  (cond ((derived-mode-p 'beads-list-mode) (beads-list--get-issue-at-point))
        ((bound-and-true-p beads-detail--current-issue))))

(defun +my/agent-shell-beads-send ()
  "The issue at point, or shown, into the prompt of the project's session (see
ISSUES FOR THE AGENT in config/agent-shell.el)."
  (interactive)
  (let* ((issue (or (+my/agent-shell-beads--issue-here)
                    (user-error "No issue here")))
         (shell (progn (require 'agent-shell)
                       (or (agent-shell--shell-buffer :no-create t :no-error t)
                           (user-error "No Claude Code session in this project: SPC o c starts one")))))
    (agent-shell-insert :text (+my/agent-shell-beads--text issue) :shell-buffer shell)))
