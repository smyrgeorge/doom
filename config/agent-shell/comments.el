;;; $DOOMDIR/config/agent-shell/comments.el -*- lexical-binding: t; -*-
;; Who gets a buffer's comments (SPC o n s; see COMMENTS FOR THE AGENT in
;; config/agent-shell.el). Loaded from config/agent-shell.el.

(defvar agent-shell--state)
(defvar agent-shell-annotation--items)
(defvar agent-shell-session-choices-function)
(declare-function agent-shell--auto-preferred-config "agent-shell")
(declare-function agent-shell--shell-buffer "agent-shell")
(declare-function agent-shell--start "agent-shell")
(declare-function agent-shell-annotation-submit-all "agent-shell-annotation")
(declare-function agent-shell-buffers "agent-shell")
(declare-function agent-shell-cwd "agent-shell-project")
(declare-function agent-shell-project-buffers "agent-shell")
(declare-function agent-shell-select-config "agent-shell")
(declare-function agent-shell-status "agent-shell")
(declare-function agent-workspace-agent-buffer "agent-workspace-core")
(declare-function agent-workspace-agent-face "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agents "agent-workspace-core")
(declare-function agent-workspace-buffer-agent "agent-workspace-core")
(declare-function agent-workspace-live-p "agent-workspace-core")
(declare-function agent-workspace-role-text "agent-workspace-core")
(declare-function agent-workspace-state-text "agent-workspace-core")
(declare-function agent-workspace-worktree-of "agent-workspace-worktree-names")

;; agent-shell sends them to a session started in the project's folder. A
;; crew's agents run in worktrees of their own, where it finds none of them:
;; with one of them live, you're asked who gets the comments, and agent-shell
;; sends them there its own way. With none, or in an agent's own worktree
;; (they're for that agent), it's agent-shell's command as it is.

(defun +my/agent-shell--comments-crew ()
  "The live agents of the crew of the buffer's project, in their order.
nil in an agent's own worktree, and with the workspace not loaded (no crew
then)."
  (when (and (featurep 'agent-workspace-core)
             (require 'agent-workspace-worktree-names nil t)
             (not (agent-workspace-worktree-of (or buffer-file-name default-directory))))
    (seq-filter #'agent-workspace-live-p (agent-workspace-agents))))

(defun +my/agent-shell--running-p (session)
  "Non-nil if SESSION, a session's buffer, runs: it didn't fail, nor is it
what a crew's agent that stopped left behind."
  (and (not (eq (agent-shell-status :shell-buffer session) 'failed))
       (if-let* ((agent (and (featurep 'agent-workspace-core) (agent-workspace-buffer-agent session))))
           (and (agent-workspace-live-p agent)
                (eq (agent-workspace-agent-buffer agent) session))
         t)))

(defun +my/agent-shell--comments-choices (crew)
  "Who can get the buffer's comments, (LABEL . WHO) each: `new', CREW (its
live agents), the project's other running sessions' buffers, `resume'."
  (let* ((sessions (seq-filter (lambda (session)
                                 (and (not (agent-workspace-buffer-agent session))
                                      (+my/agent-shell--running-p session)))
                               (agent-shell-project-buffers)))
         ;; (WHO NAME KIND STATE), the first three in columns.
         (rows (append
                (mapcar (lambda (agent)
                          (list agent
                                (propertize (agent-workspace-agent-name agent) 'face
                                            (list :foreground (face-foreground (agent-workspace-agent-face agent) nil t)
                                                  :weight 'bold))
                                (concat "crew · " (agent-workspace-role-text agent))
                                (agent-workspace-state-text agent)))
                        crew)
                (mapcar (lambda (session)
                          (list session
                                (buffer-name session)
                                "session"
                                (string-join
                                 (delq nil (list (symbol-name (agent-shell-status :shell-buffer session))
                                                 (map-nested-elt (buffer-local-value 'agent-shell--state session)
                                                                 '(:session :title))))
                                 "  ")))
                        sessions)))
         (width (lambda (column) (apply #'max (mapcar (lambda (row) (string-width (nth column row))) rows))))
         (name-width (funcall width 1))
         (kind-width (funcall width 2)))
    `(("New session" . new)
      ,@(mapcar (pcase-lambda (`(,who ,name ,kind ,state))
                  (cons (concat (string-pad name name-width) "  "
                                (propertize (string-pad kind kind-width) 'face 'shadow) "  "
                                state)
                        who))
                rows)
      ("Resume an earlier session" . resume))))

(defun +my/agent-shell--comments-read (crew)
  "Ask who gets the buffer's comments, CREW its project's live agents: one of
`+my/agent-shell--comments-choices', in their order."
  (let* ((choices (+my/agent-shell--comments-choices crew))
         (picked (completing-read
                  "Send the comments to: "
                  (lambda (string predicate action)
                    (if (eq action 'metadata)
                        '(metadata (category . agent-session)
                                   (display-sort-function . identity)
                                   (cycle-sort-function . identity))
                      (complete-with-action action choices string predicate)))
                  nil t nil nil (caar choices))))
    (cdr (assoc picked choices))))

(defun +my/agent-shell--comments-start (strategy)
  "A session started for the buffer's comments with your agent, in the
project's folder, as agent-shell starts one for them, STRATEGY its
`agent-shell-session-strategy'."
  (agent-shell--start :config (or (agent-shell--auto-preferred-config)
                                  (agent-shell-select-config :prompt "Start new agent: ")
                                  (user-error "No agent chosen"))
                      :no-focus t
                      :new-session t
                      :session-strategy strategy
                      :cwd (agent-shell-cwd)))

(defun +my/agent-shell--not-open (choices)
  "CHOICES, agent-shell's of a session to start or resume
\(`agent-shell-session-choices-function'), without the conversations open in
a running session: resumed, they'd be in two at once."
  (let ((open (mapcar (lambda (session)
                        (map-nested-elt (buffer-local-value 'agent-shell--state session) '(:session :id)))
                      (seq-filter #'+my/agent-shell--running-p (agent-shell-buffers)))))
    (seq-remove (lambda (choice)
                  (and (consp (cdr choice))
                       (member (map-elt (cdr choice) 'sessionId) open)))
                choices)))

(defun +my/agent-shell--comments-resume ()
  "A session started for the buffer's comments, agent-shell asking which
earlier one it resumes, those open in a running one left out."
  (let ((session (+my/agent-shell--comments-start 'prompt)))
    ;; Its own, as it asks later, once its agent lists them: SPC o c's list
    ;; stays whole.
    (with-current-buffer session
      (let ((yours agent-shell-session-choices-function))
        (setq-local agent-shell-session-choices-function
                    (lambda (choices)
                      (+my/agent-shell--not-open (if yours (funcall yours choices) choices))))))
    session))

(defun +my/agent-shell--comments-session (who)
  "WHO's session's buffer, WHO one of `+my/agent-shell--comments-choices'."
  (cond ((eq who 'new) (+my/agent-shell--comments-start 'new))
        ((eq who 'resume) (+my/agent-shell--comments-resume))
        ((bufferp who) who)
        ;; Stopped while you were choosing.
        ((not (agent-workspace-live-p who))
         (user-error "%s is no longer running: the comments are still here" (agent-workspace-agent-name who)))
        ;; What its crew sends it first would be lost, or the comments: each
        ;; waits for its prompt, which takes one.
        ((eq (agent-workspace-agent-state who) 'waking)
         (user-error "%s is still waking up: send them again in a moment" (agent-workspace-agent-name who)))
        (t (agent-workspace-agent-buffer who))))

(defun +my/agent-shell--comments-submit-to (session)
  "`agent-shell-annotation-submit-all' to SESSION, not the one it finds."
  (let ((find (symbol-function 'agent-shell--shell-buffer)))
    (cl-letf (((symbol-function 'agent-shell--shell-buffer)
               ;; Its own look only, its first: not another's, run while it
               ;; asks about stale comments.
               (lambda (&rest args)
                 (if session
                     (prog1 session (setq session nil))
                   (apply find args)))))
      (agent-shell-annotation-submit-all))))

(defun +my/agent-shell-comments-send ()
  "Send the buffer's comments to an agent, and clear them from the buffer.
With agents of the project's crew live, asks who gets them: a new session,
one of them, another running session of the project, or an earlier one
resumed. Else, and in an agent's own worktree, to the project's session
\(`agent-shell-annotation-submit-all')."
  (interactive)
  (if-let* (((bound-and-true-p agent-shell-annotation--items))
            (crew (+my/agent-shell--comments-crew)))
      (+my/agent-shell--comments-submit-to
       (+my/agent-shell--comments-session (+my/agent-shell--comments-read crew)))
    (agent-shell-annotation-submit-all)))
