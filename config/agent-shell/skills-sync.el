;;; $DOOMDIR/config/agent-shell/skills-sync.el -*- lexical-binding: t; -*-
;; The skill repositories of the manifest (.agent-skills/skills.eld, then
;; yours, .local/skills.eld, merged by name: see
;; `+my/agent-shell-skills-manifest'), cloned and pulled: M-x
;; +my/agent-shell-skills-sync. Loaded from config/agent-shell.el, after
;; skills.el; in a batch Emacs too, with skills.el, by cmd/skills sync
;; (`+my/agent-shell-skills-sync-batch').
;;
;; In the background, Emacs not blocked: the repositories at once, a git
;; process at a time for each. One missing (no .git in its folder) is
;; cloned, on its :branch if it has one; the others are pulled fast-forward
;; only, one that can't left as it is and reported. Folders the manifest
;; doesn't list, cloned by hand, are left alone. Once all are done, the
;; skills are read again and a summary shows: each repository's new commits
;; (git log --oneline OLD..NEW), the ones cloned, the ones that failed. A
;; pull brings new instructions to agents running with your permissions: so
;; the summary lists every new commit.

(defvar +my/agent-shell--skills-syncing nil
  "Non-nil while a sync of the skill repositories runs.")

(defun +my/agent-shell--skills-git (dir args callback)
  "Run git with ARGS in DIR, in the background, never asking for a password;
then call CALLBACK with its exit status and its output (stderr too),
trimmed. git missing: CALLBACK at once, with -1 and why."
  (let ((buffer (generate-new-buffer " *skills-git*"))
        (default-directory (file-name-as-directory dir))
        (process-environment (cons "GIT_TERMINAL_PROMPT=0" process-environment)))
    (condition-case err
        (make-process
         :name "skills-git" :buffer buffer :command (cons "git" args)
         :connection-type 'pipe :noquery t
         :sentinel (lambda (process _event)
                     (unless (process-live-p process)
                       (let ((output (with-current-buffer buffer (string-trim (buffer-string)))))
                         (kill-buffer buffer)
                         (funcall callback (process-exit-status process) output)))))
      (error (kill-buffer buffer)
             (funcall callback -1 (error-message-string err))))))

(defun +my/agent-shell--skills-sync-repository (name properties callback)
  "Sync the skill repository NAME, PROPERTIES its manifest's: cloned if its
folder has no .git, else pulled fast-forward only. Then call CALLBACK with
how it went, a plist: :name NAME, :status (cloned, updated, current or
failed), :commits (its new ones, git log --oneline's lines; cloned: the
one it's at) and :error (git's message)."
  (let* ((root +my/agent-shell-skill-repositories-directory)
         (dir (expand-file-name name root))
         (url (plist-get properties :url))
         (branch (plist-get properties :branch))
         (done (lambda (&rest how) (funcall callback `(:name ,name ,@how))))
         (failed (lambda (output) (funcall done :status 'failed :error output))))
    (cond
     ((not (string-match-p "\\`[[:alnum:]_][[:alnum:]_.-]*\\'" name))
      (funcall failed (format "%S isn't a folder's name (letters, digits, _, . and -)" name)))
     ((file-exists-p (expand-file-name ".git" dir))
      (+my/agent-shell--skills-git
       dir '("rev-parse" "HEAD")
       (lambda (status old)
         (if (or (/= status 0) (not (string-match-p "\\`[0-9a-f]+\\'" old)))
             (funcall failed old)
           (+my/agent-shell--skills-git
            dir '("pull" "--quiet" "--no-rebase" "--ff-only")
            (lambda (status output)
              (if (/= status 0)
                  (funcall failed output)
                (+my/agent-shell--skills-git
                 dir `("log" "--oneline" "--no-decorate" ,(concat old "..HEAD"))
                 (lambda (status log)
                   (if (/= status 0)
                       (funcall failed log)
                     (let ((commits (split-string log "\n" t)))
                       (funcall done :status (if commits 'updated 'current) :commits commits))))))))))))
     ((not (stringp url))
      (funcall failed "No :url in the manifest to clone it from"))
     (t
      (make-directory root t)
      (+my/agent-shell--skills-git
       root `("clone" "--quiet" ,@(and branch (list "--branch" (format "%s" branch))) "--" ,url ,name)
       (lambda (status output)
         (if (/= status 0)
             (funcall failed output)
           (+my/agent-shell--skills-git
            dir '("log" "--oneline" "--no-decorate" "-1")
            (lambda (_status head)
              (funcall done :status 'cloned :commits (list head)))))))))))

(defun +my/agent-shell--skills-sync-start (callback)
  "Sync the skill repositories of the manifests, merged
\(`+my/agent-shell-skills-manifest'), in the background (see
`+my/agent-shell--skills-sync-repository'): all at once, CALLBACK called
with how each went, in the merged manifest's order, once all are done. An
error, nothing started, where a sync runs already or a manifest can't be
read."
  (when +my/agent-shell--skills-syncing
    (user-error "The skill repositories are being synced already"))
  (let* ((entries (+my/agent-shell-skills-manifest))
         (results (make-vector (length entries) nil))
         (left (length entries)))
    (if (null entries)
        (funcall callback nil)
      (setq +my/agent-shell--skills-syncing t)
      (cl-loop for (name . properties) in entries
               for i from 0
               do (let* ((i i)
                         (finish (lambda (result)
                                   (aset results i result)
                                   (when (zerop (cl-decf left))
                                     (setq +my/agent-shell--skills-syncing nil)
                                     (funcall callback (append results nil))))))
                    ;; One that signals fails alone: the others go on, and
                    ;; the sync still ends.
                    (condition-case err
                        (+my/agent-shell--skills-sync-repository name properties finish)
                      (error (funcall finish `(:name ,name :status failed
                                               :error ,(error-message-string err))))))))))

(defun +my/agent-shell--skills-sync-summary (results)
  "The summary of a sync whose RESULTS are these (see
`+my/agent-shell--skills-sync-repository'), as text."
  (let ((dir (abbreviate-file-name
              (file-name-as-directory +my/agent-shell-skill-repositories-directory))))
    (if (null results)
        (let ((files (mapcar #'abbreviate-file-name (+my/agent-shell--skills-manifest-files))))
          (format "No skill repositories to sync: %s %s none.\n"
                  (string-join files " and ") (if (cdr files) "list" "lists")))
      (let ((count (lambda (status) (seq-count (lambda (result) (eq (plist-get result :status) status))
                                               results))))
        (concat
         (format "Skill repositories (%s): %s.\n" dir
                 (string-join
                  (cl-loop for (status . label) in '((cloned . "cloned") (updated . "with new commits")
                                                     (current . "up to date") (failed . "failed"))
                           for n = (funcall count status)
                           unless (zerop n) collect (format "%d %s" n label))
                  ", "))
         (mapconcat
          (lambda (result)
            (let ((name (plist-get result :name))
                  (commits (plist-get result :commits)))
              (pcase (plist-get result :status)
                ('cloned (format "\n%s: cloned, at %s\n" name (car commits)))
                ('updated (format "\n%s: %d new commit%s\n%s" name (length commits)
                                  (if (cdr commits) "s" "")
                                  (mapconcat (lambda (commit) (concat "  " commit "\n")) commits)))
                ('current (format "\n%s: up to date\n" name))
                (_ (format "\n%s: failed, left as it was\n%s" name
                           (mapconcat (lambda (line) (concat "  " line "\n"))
                                      (split-string (or (plist-get result :error) "") "\n" t)))))))
          results)
         (when (seq-some (lambda (result) (memq (plist-get result :status) '(cloned updated))) results)
           (format "\nNew commits bring new instructions to your agents: read them before you use \
their skills (git -C %sNAME show COMMIT).\n" dir)))))))

(defun +my/agent-shell--skills-sync-failed-p (results)
  "Whether a repository of RESULTS failed to sync."
  (seq-some (lambda (result) (eq (plist-get result :status) 'failed)) results))

(defun +my/agent-shell--skills-sync-show (results)
  "Show the summary of a sync whose RESULTS are these, in a buffer of its
own (q closes it), and a line saying how it went."
  (let ((buffer (get-buffer-create "*skill repositories*")))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (+my/agent-shell--skills-sync-summary results))
        (goto-char (point-min)))
      (special-mode))
    (display-buffer buffer)
    (message "Skill repositories synced%s: their skills read again"
             (if (+my/agent-shell--skills-sync-failed-p results) ", some failed" ""))))

(defun +my/agent-shell-skills-sync ()
  "Clone the skill repositories the manifests (.agent-skills/skills.eld, and
yours, .local/skills.eld) list and that are missing, and pull the others,
fast-forward only: in the background, Emacs not blocked. Then read the
skills again, and show what came: each repository's new commits, the
ones cloned, the ones that failed."
  (interactive)
  (+my/agent-shell--skills-sync-start
   (lambda (results)
     (+my/agent-shell-skills-refresh t)
     (+my/agent-shell--skills-sync-show results)))
  (when +my/agent-shell--skills-syncing
    (message "Syncing the skill repositories in the background...")))

(defun +my/agent-shell-skills-sync-batch ()
  "cmd/skills sync, in a batch Emacs: the sync, its summary printed, then
Emacs killed, its exit status 0 if each repository synced, 1 if one
failed or the manifest couldn't be read."
  (let (done)
    (condition-case err
        (+my/agent-shell--skills-sync-start (lambda (results) (setq done (list results))))
      (error (message "cmd/skills: %s" (error-message-string err))
             (kill-emacs 1)))
    (while (not done)
      (accept-process-output nil 0.1))
    (princ (+my/agent-shell--skills-sync-summary (car done)))
    (kill-emacs (if (+my/agent-shell--skills-sync-failed-p (car done)) 1 0))))
