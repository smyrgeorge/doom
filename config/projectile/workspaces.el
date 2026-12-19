;;; $DOOMDIR/config/projectile/workspaces.el -*- lexical-binding: t; -*-
;; Each workspace remembers its project, and keeps the buffers shown in it;
;; one deleted goes back to the other's main window; saved without its window
;; history's message. Loaded from config/projectile.el.

;; WORKSPACES REMEMBER THEIR PROJECT
;; What an empty workspace shows is Doom's dashboard, shared by the
;; workspaces, which moves to each one's last project as you switch
;; (`last-project-root'). But leaving a workspace recorded the project of
;; whatever it showed, the dashboard too, still in the previous workspace's
;; project: a workspace whose files were all closed took on another's, and
;; there SPC SPC listed the other project's files and the sidebar followed it.
;; Only files in a project count now, recorded as they're shown (one outside
;; any project recorded none: the workspace's project forgotten); a workspace
;; made for a project (SPC p p) stays in it, one without a file yet starts in
;; ~, never in another's.
(defun +my/workspace-shown-file ()
  "The file buffer the selected window shows, if any. Not the current buffer:
Doom's hook on buffer switches runs in whatever buffer is current, and right
after switching workspace that could still be the previous one's file, whose
project then got recorded as the new workspace's."
  (when-let* (((bound-and-true-p persp-mode))
              ((get-current-persp))
              (buffer (window-buffer)))
    (with-current-buffer buffer
      (and buffer-file-name
           (not (file-remote-p default-directory))
           buffer))))

(defun +my/workspace-record-project-h ()
  "Record the project of the file shown as the current workspace's."
  (when-let* ((buffer (+my/workspace-shown-file))
              (root (with-current-buffer buffer (doom-project-root))))
    (set-persp-parameter 'last-project-root root (get-current-persp))))

(add-hook 'doom-switch-buffer-hook #'+my/workspace-record-project-h)

(defadvice! +my/workspace-record-files-only-a (fn &optional persp &rest args)
  "Leaving a workspace, record its project only from the file it shows, when
that one is in a project (see above). Not when one is made (PERSP): what's
shown is still the previous workspace's."
  :around #'+dashboard--persp-record-project-h
  (unless (and persp (persp-p persp))
    (when-let* ((buffer (+my/workspace-shown-file)))
      (with-current-buffer buffer
        (when (doom-project-root)
          (apply fn persp args))))))

(defun +my/workspace-project ()
  "The current workspace's project (see above), or nil without workspaces."
  (when (and (bound-and-true-p persp-mode) (get-current-persp))
    (file-name-as-directory
     (expand-file-name (or (persp-parameter '+workspace-project)
                           (persp-parameter 'last-project-root)
                           "~")))))

(defadvice! +my/workspace-own-project-a (&rest _)
  "Entering a workspace, put the dashboard in its project (see above)."
  :override #'+dashboard--persp-detect-project-h
  (when-let* ((project (+my/workspace-project)))
    (+dashboard-update-pwd-h project)))

;; The dashboard's reload also sets its folder, after the above, from the last
;; file visited in any workspace (`+dashboard-pwd-policy' `last-project'):
;; switching with SPC TAB 1, 2... put it back in the previous workspace's
;; project. That's the current workspace's project too now.
(defadvice! +my/workspace-dashboard-pwd-a (fn)
  :around #'+dashboard--pwd
  (or (+my/workspace-project) (funcall fn)))

;; SPC SPC IN THE WORKSPACE'S PROJECT
;; SPC SPC (and SPC p f) listed the project of the buffer you were in: the
;; nearest folder above its file with a .git. In a workspace made for a
;; project (SPC p p), a file of a repository inside it (shop-workspace's
;; shop/, nido's sites/caliche-info/) listed that repository's files, and a
;; file in no project (a library's, opened from the language server) its
;; folder's. Now they list the workspace's project, whatever file you're in,
;; as the sidebar shows it (config/treemacs/follow.el). SPC p's other
;; commands (compile, test...), SPC s p and the language servers still take
;; the file's own repository; a command that names its project (SPC f p:
;; this config's files) and a file's own `projectile-project-root' still win.
(defun +my/workspace-own-project ()
  "The project the current workspace was made for (SPC p p), if it has one
and it's there: a directory name; nil otherwise, or without workspaces."
  (when-let* (((bound-and-true-p persp-mode))
              (persp (get-current-persp))
              (root (persp-parameter '+workspace-project persp))
              ((file-directory-p root)))
    (file-name-as-directory (expand-file-name root))))

(defadvice! +my/workspace-find-file-in-its-project-a (fn &rest args)
  "As SPC SPC, in a workspace made for a project: that project's files (see
above)."
  :around #'projectile-find-file
  (if-let* (((eq this-command 'projectile-find-file))
            ((not (bound-and-true-p projectile-project-root)))
            (root (+my/workspace-own-project)))
      (let ((default-directory root))
        (apply fn args))
    (apply fn args)))

;; WORKSPACES KEEP WHAT'S SHOWN IN THEM
;; Doom adds a buffer to the current workspace once a window shows it
;; (`+workspaces-add-current-buffer-h'), but takes the current buffer for it:
;; the one just shown only after a command. One shown later, from a timer or
;; a process's callback (an agent's session once picked: agent-shell shows
;; it after its prompt; SPC o C), finds the previous buffer current again:
;; Doom added that one, or nothing (its hook skipped when that was the
;; window's), and the buffer shown joined no workspace (persp-mode's hidden
;; "none"): shown, but not the workspace's, so not kept as a tab, nor listed
;; by SPC b b, nor gone back to. Now a real buffer newly shown in any window
;; of the frame joins its workspace, whoever showed it and when (Doom's filter:
;; its unreal buffers don't).
(defun +my/workspace--add-shown (frame old-buffer)
  "Add to FRAME's workspace the real buffers its windows show that aren't
what (OLD-BUFFER WINDOW) says they showed."
  (when-let* (((bound-and-true-p persp-mode))
              (persp (get-current-persp frame)))
    (dolist (window (window-list frame 'nomini))
      (let ((buffer (window-buffer window)))
        (unless (or (eq buffer (funcall old-buffer window))
                    (persp-contain-buffer-p buffer persp)
                    (persp-buffer-filtered-out-p
                     (or (buffer-base-buffer buffer) buffer)
                     persp-add-buffer-on-after-change-major-mode-filter-functions))
          (persp-add-buffer buffer persp nil nil))))))

(defun +my/workspace-add-shown-buffers-h (frame)
  "For `window-buffer-change-functions': the real buffers FRAME's windows now
show, and didn't, added to its workspace (see above); none while a prompt is
open (see below)."
  (unless (active-minibuffer-window)
    (+my/workspace--add-shown frame #'window-old-buffer)))

(add-hook 'window-buffer-change-functions #'+my/workspace-add-shown-buffers-h)

;; While a prompt is open, what the windows show may be a preview (SPC b b,
;; SPC SPC, C-x 4 b's in another window): none joins then. A buffer previewed
;; in another window joined, even with the prompt cancelled. Once the command
;; that prompted is done, what the windows show then, and didn't as its
;; prompt opened, joins: what was picked.
(defvar +my/workspace--before-prompt nil
  "The frame and its windows' buffers as the outermost prompt opened:
\(FRAME (WINDOW . BUFFER)...), until the command that prompted is done.")

(defun +my/workspace-prompt-opened-h ()
  "For `minibuffer-setup-hook': note what the windows show (see above), as
the first of a command's prompts opens."
  (when (and (= (minibuffer-depth) 1) (not +my/workspace--before-prompt))
    (setq +my/workspace--before-prompt
          (cons (selected-frame)
                (mapcar (lambda (window) (cons window (window-buffer window)))
                        (window-list nil 'nomini))))))

(add-hook 'minibuffer-setup-hook #'+my/workspace-prompt-opened-h)

(defun +my/workspace-prompt-closed-h ()
  "For `minibuffer-exit-hook': once the command is done, add what's shown
(see above)."
  (when (= (minibuffer-depth) 1)
    (add-hook 'post-command-hook #'+my/workspace-after-prompt-h)))

(add-hook 'minibuffer-exit-hook #'+my/workspace-prompt-closed-h)

(defun +my/workspace-after-prompt-h ()
  "Run once after a command that prompted: the real buffers the windows show,
and didn't as its prompt opened, added to the workspace (see above)."
  ;; Not yet if the command opened another prompt.
  (unless (active-minibuffer-window)
    (remove-hook 'post-command-hook #'+my/workspace-after-prompt-h)
    (when-let* ((before (prog1 +my/workspace--before-prompt
                          (setq +my/workspace--before-prompt nil)))
                ((frame-live-p (car before))))
      (+my/workspace--add-shown (car before)
                                (lambda (window) (alist-get window (cdr before)))))))

;; DELETING A WORKSPACE, BACK IN THE OTHER'S MAIN WINDOW
;; Deleting the current workspace (SPC TAB d; SPC m q deletes mail's
;; *notmuch* one) switches to the one before, then puts Doom's dashboard in
;; its selected window if that shows no real buffer. One left with a side
;; window selected (the sidebar, the crew under it) got it there: the
;; dashboard took the crew's place, or a window beside its file. Back there
;; now, its main window is selected first, the one used last that isn't a
;; side window: Doom finds its file, and the side windows keep their buffers.
;; A workspace's windows come back new, none used yet: which one that was is
;; noted as it's left. As Doom's switch starts: a new workspace (mail's) is
;; made with the windows deleted and put back, used anew, before persp-mode
;; says the other is left; as persp-mode says so for a switch not Doom's (a
;; crew's workspace, agent-workspace).
(defun +my/workspace--main-windows ()
  "The selected frame's windows that aren't side windows, in order."
  (seq-remove (lambda (window) (window-parameter window 'window-side))
              (window-list nil 'nomini (frame-first-window))))

(defun +my/workspace--note-main-window ()
  "Note which of the current workspace's main windows was used last, as its
place among them (see above): the workspace, or nil without one."
  (when-let* ((persp (get-current-persp))
              (windows (+my/workspace--main-windows)))
    (set-persp-parameter '+my/main-window
                         (cl-position (apply #'max (mapcar #'window-use-time windows))
                                      windows :key #'window-use-time)
                         persp)
    persp))

(defvar +my/workspace--noted nil
  "The workspace `+workspace-switch' leaves, its main window noted.")

(defadvice! +my/workspace-note-main-window-a (fn &rest args)
  :around #'+workspace-switch
  (let ((+my/workspace--noted (+my/workspace--note-main-window)))
    (apply fn args)))

(defun +my/workspace-note-main-window-h (type)
  "For `persp-before-deactivate-functions': the selected frame's workspace
left (TYPE `frame'), its main window used last noted, unless Doom's switch
did (see above)."
  (when (and (eq type 'frame)
             (not (and +my/workspace--noted (eq (get-current-persp) +my/workspace--noted))))
    (+my/workspace--note-main-window)))

(add-hook 'persp-before-deactivate-functions #'+my/workspace-note-main-window-h)

(defvar +my/workspace--deleting nil
  "Non-nil while `+workspace/kill' deletes a workspace (see above).")

(defadvice! +my/workspace-deleting-a (fn &rest args)
  :around #'+workspace/kill
  (let ((+my/workspace--deleting t))
    (apply fn args)))

(defadvice! +my/workspace-back-in-its-main-window-a (&rest _)
  "Back in a workspace as another is deleted, in one of its side windows:
in its main window used last instead (see above)."
  :after #'+workspace-switch
  (when (and +my/workspace--deleting (window-parameter nil 'window-side))
    (when-let* ((windows (+my/workspace--main-windows)))
      (select-window (or (nth (or (persp-parameter '+my/main-window) 0) windows)
                         (car windows))))))

;; WORKSPACES SAVED WITHOUT THEIR WINDOW HISTORY'S MESSAGE
;; Quitting Emacs saves the workspaces to a file (persp-mode), and leaves out
;; a parameter of one that can't be written there, saying so with its whole
;; value. Doom keeps each workspace's window history (winner-mode's) in one,
;; `winner-ring': frames and window configurations, which never can be. Its
;; message, once per workspace, was 5000 characters, mostly nil (its ring's
;; empty slots), and filled the echo area before "Really quit Emacs?". It's
;; left out without one now (put back after: a quit you say no to keeps it);
;; another parameter that can't be saved is still said.
(defadvice! +my/workspace-save-without-winner-ring-a (fn persp)
  "PERSP's parameters for its file, without its window history (see above)."
  :around #'persp-parameters-to-savelist
  (let ((ring (assq 'winner-ring (safe-persp-parameters persp))))
    (if (not ring)
        (funcall fn persp)
      (delete-persp-parameter 'winner-ring persp)
      (unwind-protect (funcall fn persp)
        (set-persp-parameter 'winner-ring (cdr ring) persp)))))
