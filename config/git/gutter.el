;;; $DOOMDIR/config/git/gutter.el -*- lexical-binding: t; -*-
;; The git gutter (diff-hl) and the stripe's changes following git's
;; changes made outside Emacs: a commit, git add, a checkout (see GIT
;; OUTSIDE EMACS in config/git.el). Loaded from config/git.el.

(declare-function diff-hl-update "diff-hl")
(defvar diff-hl-mode)

;; ====== THE WATCHES ======

(defvar +my/git-gutter--watches (make-hash-table :test #'equal)
  "A repository's git folder -> its file-notify watch.")

(defvar +my/git-gutter--timers (make-hash-table :test #'equal)
  "A repository's root -> the timer of its refresh to come.")

(defvar-local +my/git-gutter--stale nil
  "Non-nil in a buffer whose repository changed while it wasn't shown: its
gutter refreshed once it is.")

(defconst +my/git-gutter--files '("index" "HEAD" "ORIG_HEAD" "packed-refs")
  "The files of a git folder whose change can change a file's diff: the
index (a commit, git add, reset, a checkout write it), the branch.")

(defun +my/git-gutter--git-dir (root)
  "ROOT's git folder: ROOT/.git, or a worktree's (its .git file says where)."
  (let ((git (expand-file-name ".git" root)))
    (cond ((file-directory-p git) (file-name-as-directory git))
          ((file-regular-p git)
           (with-temp-buffer
             (insert-file-contents git)
             (when (re-search-forward "^gitdir: *\\(.+\\)$" nil t)
               (let ((dir (expand-file-name (string-trim (match-string 1)) root)))
                 (and (file-directory-p dir) (file-name-as-directory dir)))))))))

(defun +my/git-gutter--root (file)
  "FILE's repository root (a directory name), or nil: not in one, remote."
  (unless (file-remote-p file)
    (when-let* ((root (locate-dominating-file file ".git")))
      (file-name-as-directory (expand-file-name root)))))

(defun +my/git-gutter--buffers (root)
  "The live file buffers in ROOT with diff-hl on."
  (seq-filter (lambda (buffer)
                (and (buffer-local-value 'diff-hl-mode buffer)
                     (buffer-file-name buffer)
                     (string-prefix-p root (expand-file-name (buffer-file-name buffer)))))
              (buffer-list)))

(defun +my/git-watch (root)
  "ROOT's (a repository's root) git folder watched, once: its buffers'
gutters refreshed and `+my/git-changed-functions' told when it changes."
  (when-let* ((root (file-name-as-directory (expand-file-name root)))
              ((not (file-remote-p root)))
              (git (+my/git-gutter--git-dir root))
              ((not (gethash git +my/git-gutter--watches))))
    (condition-case err
        (puthash git (file-notify-add-watch
                      git '(change)
                      (lambda (event) (+my/git-gutter--changed root git event)))
                 +my/git-gutter--watches)
      (file-notify-error (message "Git gutter: %s not watched: %s" git (error-message-string err))))))

(defun +my/git-gutter-watch-h ()
  "diff-hl on in a file of a git repository: its git folder watched (once a
repository), its gutter refreshed when it changes (see above)."
  (when-let* (((bound-and-true-p diff-hl-mode))
              (file buffer-file-name)
              (root (+my/git-gutter--root file)))
    (+my/git-watch root)))

(defun +my/git-gutter--unwatch (git)
  "GIT's (a git folder's) watch removed."
  (when-let* ((watch (gethash git +my/git-gutter--watches)))
    (ignore-errors (file-notify-rm-watch watch))
    (remhash git +my/git-gutter--watches)))

(defun +my/git-gutter--changed (root git event)
  "EVENT in GIT (ROOT's git folder): a file there that changes diffs
changed, ROOT's buffers refreshed soon (once for a burst: a commit writes
several); the watch gone, forgotten."
  (pcase-let ((`(,_ ,action ,file . ,rest) event))
    (cond
     ((eq action 'stopped) (remhash git +my/git-gutter--watches))
     ((seq-some (lambda (name) (member (file-name-nondirectory name) +my/git-gutter--files))
                (delq nil (list file (car rest))))
      (when-let* ((timer (gethash root +my/git-gutter--timers)))
        (cancel-timer timer))
      (puthash root (run-with-timer 0.3 nil #'+my/git-gutter-refresh root git) +my/git-gutter--timers)))))

;; ====== THE REFRESH ======

(defun +my/git-gutter--refresh-buffer (buffer)
  "BUFFER's git state read again (its mode line's branch and state too),
its gutter redrawn."
  (with-current-buffer buffer
    (setq +my/git-gutter--stale nil)
    (ignore-errors (vc-refresh-state))
    (when (bound-and-true-p diff-hl-mode)
      (diff-hl-update))))

(defun +my/git-gutter-refresh (root &optional git)
  "ROOT's file buffers, its git changed: those shown refreshed now, the
others once shown (not each one's git run now). A buffer with unsaved
changes left alone: its gutter follows its text. None left, and none of
`+my/git-watch-wanted-functions' wanting it: GIT's watch removed. Then
`+my/git-changed-functions' told."
  (remhash root +my/git-gutter--timers)
  (let ((buffers (+my/git-gutter--buffers root)))
    (if (null buffers)
        (when (and git (not (run-hook-with-args-until-success '+my/git-watch-wanted-functions root)))
          (+my/git-gutter--unwatch git))
      (dolist (buffer buffers)
        (unless (buffer-modified-p buffer)
          (if (get-buffer-window buffer t)
              (+my/git-gutter--refresh-buffer buffer)
            (with-current-buffer buffer (setq +my/git-gutter--stale t)))))))
  (run-hook-with-args '+my/git-changed-functions root))

(defun +my/git-gutter-shown-h (frame)
  "A window of FRAME shows another buffer (a workspace switched to, a
buffer opened): a stale one refreshed (see above)."
  (dolist (window (window-list frame 'nomini))
    (let ((buffer (window-buffer window)))
      (when (buffer-local-value '+my/git-gutter--stale buffer)
        (+my/git-gutter--refresh-buffer buffer)))))

(add-hook 'diff-hl-mode-hook #'+my/git-gutter-watch-h)
(add-hook 'window-buffer-change-functions #'+my/git-gutter-shown-h)

;; Loaded again (or after diff-hl): the buffers it's on in, watched.
(dolist (buffer (buffer-list))
  (when (buffer-local-value 'buffer-file-name buffer)
    (with-current-buffer buffer (+my/git-gutter-watch-h))))
