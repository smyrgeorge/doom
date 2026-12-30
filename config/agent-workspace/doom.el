;;; $DOOMDIR/config/agent-workspace/doom.el -*- lexical-binding: t; -*-
;; What ties the agent workspace (its package) to this config: its keys in
;; evil's states, what this config asks of it without loading it, {branch:NAME}
;; in its roles, a terminal offered to start git, the theme's colours on its
;; steps' badges, the app's display rule kept under Doom's popups. Loaded from config/agent-workspace.el.

(defvar +popup--display-buffer-alist)
(defvar agent-workspace--display-rule)
(defvar agent-workspace-keymaps)
(defvar agent-workspace-role-placeholders)
(defvar agent-workspace-compose-mode-map)
(declare-function agent-workspace-agent-context "agent-workspace-session")
(declare-function agent-workspace-keymap-bindings "agent-workspace-app-keys")
(declare-function agent-workspace-frame-p "agent-workspace-app")
(declare-function agent-workspace-tab-prefix "agent-workspace-worktree-names")
(declare-function agent-workspace-role "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")

;; ITS KEYS IN EVIL'S STATES
;; The package binds the app's keys in its views' maps
;; (`agent-workspace-keymaps'), Emacs's state; here the same in evil's normal
;; and motion states, over evil's own (c, q, j, k: not evil's change, its
;; macro recorded, its lines). The compose line, typed in insert state: RET
;; sends and M-p/M-n its history there too, TAB completes; in normal state q
;; leaves, Q closes. Once its keys are bound (the rest of it loaded) and evil
;; is; again each time they're bound (the package reloaded; another package's
;; pane added since, agent-workspace-remote's Machines and its H: the hook): a
;; map's keys without evil's states' maps in it, which bound again would nest
;; a state deeper each time.
(defun +my/agent-workspace-evil-keys ()
  "The app's keys in evil's normal and motion states too (see above)."
  (dolist (variable agent-workspace-keymaps)
    (unless (eq variable 'agent-workspace-compose-mode-map)
      (let ((map (symbol-value variable)))
        (pcase-dolist (`(,keys . ,command) (agent-workspace-keymap-bindings map))
          (evil-define-key* '(normal motion) map keys command)))))
  (evil-set-initial-state 'agent-workspace-compose-mode 'insert)
  (evil-define-key* '(normal insert) agent-workspace-compose-mode-map
    (kbd "RET") #'agent-workspace-compose-send
    (kbd "M-p") #'agent-workspace-compose-previous
    (kbd "M-n") #'agent-workspace-compose-next)
  (evil-define-key* 'insert agent-workspace-compose-mode-map (kbd "TAB") #'completion-at-point)
  ;; As in the app's other buffers, not evil's last macro run.
  (evil-define-key* 'normal agent-workspace-compose-mode-map
    "q" #'agent-workspace-leave
    "Q" #'agent-workspace-quit))

(after! (evil agent-workspace-app-keys)
  (+my/agent-workspace-evil-keys)
  (add-hook 'agent-workspace-keys-bound-hook #'+my/agent-workspace-evil-keys))

;; THE STEPS' BADGES in the theme's own colours: Emacs has no face for its
;; orange, violet or teal, so the package's own stand in elsewhere. Its yellow
;; and green are the theme's already.
(defun +my/agent-workspace-step-faces-h ()
  "The issue list's badges in the theme's orange, violet and teal."
  (when (fboundp 'doom-color)
    (pcase-dolist (`(,face . ,name) '((agent-workspace-step-orange . orange)
                                      (agent-workspace-step-violet . violet)
                                      (agent-workspace-step-to-do . teal)))
      (when-let* (((facep face))
                  (colour (doom-color name))
                  ((stringp colour))
                  ((string-prefix-p "#" colour)))
        (set-face-attribute face nil :foreground colour)))))

(after! agent-workspace-app-look
  (+my/agent-workspace-step-faces-h))
;; The package draws the list again after it.
(add-hook 'doom-load-theme-hook #'+my/agent-workspace-step-faces-h)

;; ASKED WITHOUT LOADING IT
;; Its parts load the first time it's used (SPC o w, cmd/agent-workspace):
;; what this config asks of it all the time (every session starting, every
;; window change, every tab drawn) is nil until then, not loading it.
(defun +my/agent-workspace-agent-context ()
  "What a crew's agent starting is told (`agent-workspace-agent-context');
nil for any other session, the workspace not loaded (no crew then)."
  (and (featurep 'agent-workspace-session) (agent-workspace-agent-context)))

(defun +my/agent-workspace-frame-p (&optional frame)
  "Non-nil if FRAME (the selected one) shows a crew's app
\(`agent-workspace-frame-p'); nil, the workspace not loaded."
  (and (featurep 'agent-workspace-app) (agent-workspace-frame-p frame)))

(defun +my/agent-workspace-tab-prefix (buffer)
  "BUFFER's tab's avatar, if it visits a file of an agent's worktree
\(`agent-workspace-tab-prefix'); nil, the workspace not loaded."
  (and (featurep 'agent-workspace-worktree-names) (agent-workspace-tab-prefix buffer)))

;; WHAT ITS ROLES MAY NAME
;; {branch:NAME} in a role (its tools, deny, instructions): the branch the
;; working copy of its repository NAME is on, as its session starts. The
;; agent libraries' builder rebases its branch on it without asking
;; (.agent-workspace/roles/builder.md), the rule naming that one branch: no *,
;; which would allow git's --exec.
(defun +my/agent-workspace-repository-branch (agent name)
  "The branch the working copy of AGENT's role's repository NAME is on.
nil if its role lists no repository NAME, or it's on none (a detached HEAD,
not a repository). Read from its .git/HEAD, git not run."
  (when-let* ((repository (seq-find (lambda (one) (equal (plist-get one :name) name))
                                    (plist-get (agent-workspace-role agent) :repositories)))
              (head (expand-file-name ".git/HEAD" (expand-file-name (plist-get repository :path)
                                                                    (agent-workspace-agent-project agent))))
              ((file-readable-p head)))
    (with-temp-buffer
      (insert-file-contents head)
      (and (looking-at "ref: refs/heads/\\(.+\\)$")
           (match-string 1)))))

(after! agent-workspace-session
  (setf (alist-get "branch:" agent-workspace-role-placeholders nil nil #'equal)
        #'+my/agent-workspace-repository-branch))

;; NO CREW HERE: a terminal offered, git init (or the first commit) typed in it.
(defun +my/agent-workspace-git-init (dir reason)
  "Offer a terminal in DIR with git init typed: its project can have no crew
for REASON."
  (if (not (y-or-n-p (format "No crew in %s: %s. Open a terminal with `git init' to run? "
                             (abbreviate-file-name dir) reason)))
      (message "No crew without git: run `git init' (and a first commit) in %s" (abbreviate-file-name dir))
    (unless (fboundp 'ghostel-new)
      (user-error "No terminal (ghostel): run `git init' in %s" (abbreviate-file-name dir)))
    (let* ((default-directory dir)
           (buffer (ghostel-new)))
      (when (fboundp '+my/beads--type-when-ready)
        (+my/beads--type-when-ready buffer (if (string-prefix-p "no commit" reason)
                                               "git add -A && git commit -m 'First commit'"
                                             "git init")))
      (message "Run it (RET), then SPC o w again")
      buffer)))

;; THE APP'S DISPLAY RULE UNDER DOOM'S POPUPS
;; A file shown from the app goes where you came from: a rule of
;; `display-buffer-alist' (`agent-workspace--display-rule', added there by
;; `agent-workspace-mode' once the rest of it loads). Doom's popup mode,
;; turned on, sets that list aside for its own rules
;; (`+popup--display-buffer-alist'), put there again each time a popup rule is
;; set (`set-popup-rule!', as a package loads); turned off, it puts back the
;; list it set aside. So the rule is in Doom's rules too, and put in the list
;; again each time popup mode turns on or off: in effect whichever came first,
;; the app or Doom's popups. (Lost, a file opened from the app opened among
;; its windows: over the agent's session in its pane, or in a bar a row high.)
(defun +my/agent-workspace--keep-display-rule ()
  "The app's display rule (`agent-workspace--display-rule') in
`display-buffer-alist', and in Doom's popup rules once they're loaded; nothing
before the workspace is loaded. In `+popup-mode-hook'."
  (when (boundp 'agent-workspace--display-rule)
    (add-to-list 'display-buffer-alist agent-workspace--display-rule)
    (when (boundp '+popup--display-buffer-alist)
      (add-to-list '+popup--display-buffer-alist agent-workspace--display-rule))))

(after! agent-workspace-app
  (+my/agent-workspace--keep-display-rule))
(add-hook '+popup-mode-hook #'+my/agent-workspace--keep-display-rule)
