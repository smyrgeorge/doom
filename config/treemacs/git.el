;;; $DOOMDIR/config/treemacs/git.el -*- lexical-binding: t; -*-
;; Git colours kept up to date. Loaded from config/treemacs.el.

;; The trees' git colours follow changes made outside a save in Emacs (an
;; agent, a terminal). A file saved or reverted is checked again (config/
;; treemacs/follow.el). The rest is the poll's: each shown project's `git
;; status' compared with its last one, the trees redrawn only if it changed.
;; It runs every few seconds while Emacs is in front, at once when Emacs
;; comes to the front, and when a shown project's git folder changes (a
;; commit, git add, a checkout), in front or not. Nothing else redraws the
;; trees: a redraw on each focus and on any entry of .git changing
;; (index.lock, with each git command) redrew every tree each time, for a
;; status the poll had mostly seen already (doom-ijuj.27).
(defvar +my/treemacs--refresh-timer nil)

(defvar treemacs-silent-refresh)

(defvar +my/treemacs--git-poll-state (make-hash-table :test #'equal)
  "Each project's last `git status' output.")

(defvar +my/treemacs--git-poll-running (make-hash-table :test #'equal)
  "Projects whose check is still running.")

;; An expanded folder gets its git colours a moment later; if the tree is
;; redrawn meanwhile (a project switch, a refresh), that folder's button is gone:
;; "Error running timer `treemacs--apply-annotations-deferred':
;; (wrong-type-argument number-or-marker-p nil)". The redrawn tree gets its own
;; colours, so skip that (the git status is still cached first).
(defadvice! +my/treemacs-stale-annotations-a (fn &rest args)
  :around #'treemacs--apply-annotations-deferred
  (condition-case nil
      (apply fn args)
    (wrong-type-argument nil)))

;; THE GIT CACHE: OPEN FOLDERS ONLY
;; treemacs keeps the git status of every folder it has shown
;; (`treemacs--git-cache'), to colour a folder at once while it's drawn again;
;; it's meant to be cut back at 60 folders, but treemacs never calls its
;; cutting. A folder open in an ignored tree (follow mode opens them to show
;; a file: .agent-shell's review checkouts) lists every file under it, up to
;; `treemacs-max-git-entries' (5000), each nested folder again: after two
;; days, 202 folders, 76k files, 12 MB of paths, three quarters of them for
;; folders shut long ago. As treemacs records folders' statuses, those of
;; folders no tree has open are dropped, once for a burst (a redraw records
;; every open folder's; one opened again: its colours come with its own
;; fresh status, half a second later).
(defun +my/treemacs--open-folders ()
  "The folders open in any treemacs tree (its DOM's keys)."
  (let ((open (make-hash-table :test #'equal)))
    (dolist (buffer (buffer-list))
      (when (eq (buffer-local-value 'major-mode buffer) 'treemacs-mode)
        (let ((dom (buffer-local-value 'treemacs-dom buffer)))
          (when (hash-table-p dom)
            (maphash (lambda (key _) (puthash key t open)) dom)))))
    open))

(defvar +my/treemacs--git-cache-prune-timer nil
  "The cache's pruning to come: once for a burst of folders' statuses (a
redraw records one per open folder, each pruning walking every tree).")

(defun +my/treemacs--git-cache-prune ()
  "The cached git statuses of folders no tree has open, dropped (see above)."
  (setq +my/treemacs--git-cache-prune-timer nil)
  (when (bound-and-true-p treemacs--git-cache)
    (let ((open (+my/treemacs--open-folders)))
      (maphash (lambda (folder _)
                 (unless (gethash folder open)
                   (remhash folder treemacs--git-cache)))
               treemacs--git-cache))))

(defadvice! +my/treemacs-git-cache-open-only-a (&rest _)
  "After a folder's git status is recorded: the shut folders' dropped a
second later, once for those recorded meanwhile (see above)."
  :after #'treemacs--apply-annotations-deferred
  (unless (timerp +my/treemacs--git-cache-prune-timer)
    (setq +my/treemacs--git-cache-prune-timer
          (run-with-timer 1 nil #'+my/treemacs--git-cache-prune))))

;; ANOTHER WORKSPACE'S TREE
;; Each workspace has a tree of its own (treemacs-persp). A file changing in
;; the project of one not shown (the doom tree while in another workspace: an
;; agent's edit, bd's .beads.gate.lock) gets its git colour from a check that
;; treemacs starts with that tree's workspace bound, but whose answer comes
;; later, in that tree's buffer without it. There, the file's project was
;; looked up in the workspace shown, which hasn't it: "error in process
;; sentinel: treemacs-find-file-node: Wrong type argument: arrayp, nil", and
;; its colour not updated. Now a tree looks its files up in its own workspace
;; (one bound around it still wins).
(defvar treemacs-override-workspace)

(defun +my/treemacs--tree-workspace ()
  "The workspace of the treemacs tree in the current buffer, if it is one."
  (when-let* ((shelf (+my/treemacs--own-shelf)))
    (treemacs-scope-shelf->workspace shelf)))

(defadvice! +my/treemacs-find-in-own-workspace-a (fn &rest args)
  :around #'treemacs-find-file-node
  (let ((treemacs-override-workspace (or treemacs-override-workspace
                                         (+my/treemacs--tree-workspace))))
    (apply fn args)))

(defun +my/treemacs-refresh-all ()
  "Refresh the trees on screen. Not the hidden ones (another workspace's):
their git colours wait until they're shown, when the poll compares their
projects' status with the last one it saw (forgotten if a hidden tree was
redrawn meanwhile: A HIDDEN TREE REDRAWN)."
  (when (featurep 'treemacs)
    ;; Quietly: no "[Treemacs] Refresh complete." on every change the poll
    ;; sees (a manual refresh, g in treemacs, still says it).
    (let ((treemacs-silent-refresh t))
      (treemacs-run-in-every-buffer
       (when (get-buffer-window (current-buffer) t)
         (ignore-errors
           (treemacs-without-recenter
            (treemacs--do-refresh (current-buffer) 'all))))))))

;; A REFRESH FROM A FILE THE TREE STILL HAS
;; After a refresh, treemacs puts the cursor back on the file it was on, else
;; on the nearest folder above it the tree shows, going up until one is
;; (`treemacs-save-position'). A file of none of the tree's projects (the tree
;; switched to another project under it) has none: it went up from / forever,
;; Emacs hung (a refresh of the last workspace's tree, after SPC p p). From
;; such a file, the refresh starts at a project of the tree drawn there; with
;; none drawn, there's nothing a refresh can redraw (it failed, or went up
;; forever): none, the tree is drawn anew when it's shown.
(defun +my/treemacs--in-tree-p (path)
  "Non-nil if file PATH is one of the current treemacs workspace's projects,
or in one."
  (seq-some (lambda (project)
              (let ((root (treemacs-project->path project)))
                (or (string= path root)
                    (string-prefix-p (file-name-as-directory root) path))))
            (treemacs-workspace->projects (treemacs-current-workspace))))

(defun +my/treemacs--drawn-project ()
  "Where the first of the current workspace's projects drawn in this tree is,
if one is."
  (seq-some (lambda (project) (ignore-errors (treemacs-project->position project)))
            (treemacs-workspace->projects (treemacs-current-workspace))))

(defadvice! +my/treemacs-refresh-from-the-tree-a (fn buffer project)
  :around #'treemacs--do-refresh
  (if-let* ((path (with-current-buffer buffer
                    (when-let* ((button (ignore-errors (treemacs-current-button))))
                      (treemacs-button-get button :path))))
            ((stringp path))
            ((not (with-current-buffer buffer (+my/treemacs--in-tree-p path)))))
      (when-let* ((drawn (with-current-buffer buffer (+my/treemacs--drawn-project))))
        (with-current-buffer buffer (goto-char drawn))
        (funcall fn buffer project))
    (funcall fn buffer project)))

(defun +my/treemacs--git-poll-project (root)
  "Compare ROOT's `git status' with the last one; refresh treemacs if it changed."
  (unless (gethash root +my/treemacs--git-poll-running)
    (puthash root t +my/treemacs--git-poll-running)
    (let ((output (generate-new-buffer " *treemacs-git-poll*" t)) ; no buffer hooks, every 3 s
          ;; Started from the project: the current buffer's folder may be gone
          ;; (deleted outside Emacs), and git couldn't start there.
          (default-directory root))
      (condition-case nil
          (make-process
           :name "treemacs-git-poll" :buffer output :noquery t
           :connection-type 'pipe
           :command (list "git" "--no-optional-locks" "-C" root
                          ;; --branch: its first line, the branch and ↑↓,
                          ;; so a switch or a fetch elsewhere refreshes too.
                          "status" "--porcelain" "-z" "--branch")
           :sentinel
           (lambda (process _event)
             (unless (process-live-p process)
               (remhash root +my/treemacs--git-poll-running)
               (let ((status (and (zerop (process-exit-status process))
                                  (buffer-live-p output)
                                  (with-current-buffer output (buffer-string))))
                     (old (gethash root +my/treemacs--git-poll-state 'none)))
                 (when (buffer-live-p output) (kill-buffer output))
                 (when status
                   (puthash root status +my/treemacs--git-poll-state)
                   (unless (or (eq old 'none) (equal old status))
                     (when (timerp +my/treemacs--refresh-timer)
                       (cancel-timer +my/treemacs--refresh-timer))
                     (setq +my/treemacs--refresh-timer
                           (run-with-timer 0.3 nil #'+my/treemacs-refresh-all))))))))
        (error (remhash root +my/treemacs--git-poll-running)
               (kill-buffer output))))))

;; A HIDDEN TREE REDRAWN
;; treemacs-filewatch-mode redraws every tree, hidden ones too (another
;; workspace's): a file created or deleted in its project while it's hidden
;; gives it that moment's git colours. The poll refreshes a tree shown again
;; only if its projects' status differs from the last one the poll saw, from
;; before it was hidden: a commit made meanwhile (only .git changed: no file
;; event, no redraw) left it showing the files as modified, the repository
;; clean, however often it was shown again (doom-djc.61). A hidden tree
;; redrawn: its project's last status forgotten, so the first poll once it's
;; shown again refreshes it, whatever git says then.
(defadvice! +my/treemacs-hidden-redrawn-a (fn node project)
  "`treemacs--recursive-refresh-descent' in a tree not on screen that redrew
something: PROJECT's last status forgotten (see above)."
  :around #'treemacs--recursive-refresh-descent
  (let ((refreshed (funcall fn node project)))
    (when (and refreshed (not (get-buffer-window (current-buffer) t)))
      (puthash (treemacs-project->path project) 'redrawn-hidden +my/treemacs--git-poll-state))
    refreshed))

(defun +my/treemacs--shown-projects ()
  "The roots of the projects of the tree on screen (the current workspace's);
none while it isn't shown (a hidden tree is checked once shown again)."
  (when (and (featurep 'treemacs)
             (eq (treemacs-current-visibility) 'visible))
    (mapcar #'treemacs-project->path
            (ignore-errors
              (treemacs-workspace->projects (treemacs-current-workspace))))))

(defun +my/treemacs--git-poll ()
  "While Emacs is in front: each shown project checked (see above), its git
folder watched (see .git CHANGES)."
  (when (frame-focus-state)       ; not in front: its git folders' changes only
    (dolist (root (+my/treemacs--shown-projects))
      (when (file-directory-p root)
        (when (fboundp '+my/git-watch) (+my/git-watch root))
        (+my/treemacs--git-poll-project root)))))

(defvar +my/treemacs--git-poll-timer nil)

(when (timerp +my/treemacs--git-poll-timer)  ; reloading this file
  (cancel-timer +my/treemacs--git-poll-timer))

(setq +my/treemacs--git-poll-timer
      (and +my/treemacs-git-poll-interval
           (run-with-timer +my/treemacs-git-poll-interval +my/treemacs-git-poll-interval
                           #'+my/treemacs--git-poll)))

(defun +my/treemacs-focus-refresh ()
  "Emacs come to the front: the shown projects checked at once, not at the
poll's next tick (what changed while it wasn't: an agent's edits); the trees
redrawn only if their status changed."
  (when (frame-focus-state) (+my/treemacs--git-poll)))

(add-function :after after-focus-change-function #'+my/treemacs-focus-refresh)

;; .git CHANGES
;; A commit, git add, a reset or a checkout made outside Emacs changes a
;; project's git status, maybe nothing else. Each shown project's git folder
;; is watched (the poll watches it) by the gutter's watch (config/git/
;; gutter.el): its index, HEAD, ORIG_HEAD and packed-refs only, once for a
;; burst, kept while the tree shows the project. One changed: its projects
;; in the shown tree checked as the poll does, in front or not.
(defun +my/treemacs--in-repo-p (path root)
  "Non-nil if PATH (a project's) is ROOT (a repository's root) or in it."
  (string-prefix-p (file-name-as-directory (expand-file-name root))
                   (file-name-as-directory (expand-file-name path))))

(defun +my/treemacs-git-changed-h (root)
  "ROOT's git folder changed (`+my/git-changed-functions'): its projects in
the shown tree checked, redrawn if their status changed (see above)."
  (dolist (path (+my/treemacs--shown-projects))
    (when (+my/treemacs--in-repo-p path root)
      (+my/treemacs--git-poll-project path))))

(add-hook '+my/git-changed-functions #'+my/treemacs-git-changed-h)

(defun +my/treemacs-git-watch-wanted-p (root)
  "Non-nil while the shown tree has a project in ROOT (a repository's root):
its git folder stays watched (`+my/git-watch-wanted-functions')."
  (seq-some (lambda (path) (+my/treemacs--in-repo-p path root))
            (+my/treemacs--shown-projects)))

(add-hook '+my/git-watch-wanted-functions #'+my/treemacs-git-watch-wanted-p)

(add-hook 'after-revert-hook #'+my/treemacs-git-update-on-save-h)
