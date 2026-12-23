;;; tests/unit/test-agent-workspace-config.el -*- lexical-binding: t; -*-
;; config/agent-workspace.el: this config's layer over the agent-workspace
;; package (its own tests are the package's, ~/dev/agent-workspace/tests): the
;; package loaded with Emacs but its parts, its mode on; its keys (Doom's
;; leader, in an agent's session, evil's states over the package's own); what
;; a session is told (this config's, not the package's system prompt), its
;; permissions answered by its role's rules; this config's own roles (the
;; lead the package's starter, acting on the unstick monitor's reports, its
;; answer reaching the user in Telegram; the maintainer pushing with
;; lib-push.sh, git push denied it); this project's crew
;; (.agent-workspace/crew.json), read as a fresh clone reads it, the
;; project's keys only; the package's starter monitors this project keeps as
;; they ship, unstick reporting a stalled agent to the lead and
;; restart-long-running starting the lead and the scribe again, fresh; its
;; prune-branches monitor, checked and on a scratch repository, deleting the
;; crew's merged branches only; its leftover-background monitor, checked,
;; asking a looping agent to stop what it left running in the background; a
;; terminal for git init, Beads' issue view and its types' look; what this
;; config asks without loading it (a frame the app's, a tab's avatar); the
;; app's display rule under Doom's popups; Z sleeps, s is evil-snipe's.

(load (expand-file-name "beads-autoloads" (file-name-directory (locate-library "beads"))) nil t)
(+test-load "config/emacs" "config/tiling" "config/banner" "config/beads"
            "config/agent-shell" "config/agent-ui" "config/agent-workspace")
(require 'evil)
(evil-mode 1)

;; ====== LOADED, AND ON ======

(ert-deftest agent-workspace-config/the-package-on-its-parts-later ()
  "The package's main file loaded, its mode on; what this config asks of it
nil while its parts aren't loaded (a session starting, a frame, a tab)."
  (should (featurep 'agent-workspace))
  (should agent-workspace-mode)
  (should (file-executable-p agent-workspace-command))
  (should (file-directory-p agent-workspace--directory))
  (should (file-executable-p (expand-file-name "cmd/agent-workspace" +test-root)))
  ;; Its parts not loaded (the features they provide not there): nothing.
  (let ((features (seq-remove (lambda (feature) (string-prefix-p "agent-workspace-" (symbol-name feature)))
                              features)))
    (should-not (+my/agent-workspace-agent-context))
    (should-not (+my/agent-workspace-frame-p))
    (should-not (+my/agent-workspace-tab-prefix (current-buffer))))
  (should (memq #'+my/agent-workspace-frame-p +my/tiling-left-alone))
  (should (memq #'+my/agent-workspace-tab-prefix +my/tabs-prefix-functions)))

;; Its parts loaded, as the first use loads them.
(require 'agent-workspace-parts)

(ert-deftest agent-workspace-config/what-a-session-is-told ()
  "What a crew's agent is told: through this config's context (every
session, any agent), not the package's own system prompt; nil for any
other session."
  (should-not agent-workspace-system-prompt)
  (should (memq #'+my/agent-workspace-agent-context +my/agent-shell-context-functions))
  (should-not (+my/agent-workspace-agent-context))
  (let ((agent-workspace--starting 'an-agent))
    (cl-letf (((symbol-function 'agent-workspace-agent-context) (lambda () "You are ada.")))
      (should (equal (+my/agent-workspace-agent-context) "You are ada.")))))

(ert-deftest agent-workspace-config/another-kind-s-rules ()
  "An agent other than Claude Code: its role's rules its session's, answered
by this config's permissions (config/agent-shell/permissions.el)."
  (should (eq agent-workspace-session-rules-function #'+my/agent-shell-session-rules))
  (with-temp-buffer
    (+my/agent-shell-session-rules '(:tools ("Read") :deny ("Bash(git push:*)")))
    (should (equal +my/agent-shell-permission-rules '(:tools ("Read") :deny ("Bash(git push:*)"))))))

(ert-deftest agent-workspace-config/this-config-s-functions ()
  "No crew here: a terminal for git init; an issue shown (I) and edited
from the reader (e): Beads' view; an issue's type: as the issue list draws
it, its own table."
  (should (eq agent-workspace-no-crew-function #'+my/agent-workspace-git-init))
  (should (eq agent-workspace-open-issue-function #'+my/agent-ui-open-issue))
  (should (eq agent-workspace-issue-edit-function #'+my/agent-ui-open-issue))
  (should (eq agent-workspace-issue-types +my/beads--types-look)))

(ert-deftest agent-workspace-config/this-config-s-roles ()
  "This config's own roles (.agent-workspace/roles): the maintainer, the
builder and the lead (doom-7nkl.7), the last two replacing the starter's;
none of them left out, no problem."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let ((roles (agent-workspace-roles +test-root)))
          (should (eq (plist-get (alist-get "maintainer" roles nil nil #'equal) :origin) 'project))
          (should (eq (plist-get (alist-get "builder" roles nil nil #'equal) :origin) 'project))
          (should (eq (plist-get (alist-get "builder" roles nil nil #'equal) :replaces) 'starter))
          (let ((lead (alist-get "lead" roles nil nil #'equal)))
            (should lead)
            (should (eq (plist-get lead :origin) 'project))
            (should (eq (plist-get lead :replaces) 'starter))
            (should (plist-get lead :leads)))
          (should-not (agent-workspace-roles-left-out +test-root))
          (should-not (agent-workspace-role-problems +test-root)))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/this-project-s-crew ()
  "This project's crew (.agent-workspace/crew.json, doom-4qbd), read alone,
as on a fresh clone (no local crew.json): a crew, no problem, its agents
each of a role this project has; the project's keys only, as the save
command writes them: no agent's asleep or panels, no monitors or removed,
no layout's selected or open."
  (let* ((file (expand-file-name ".agent-workspace/crew.json" +test-root))
         (data (json-parse-string (with-temp-buffer (insert-file-contents file) (buffer-string))
                                  :object-type 'plist :array-type 'list))
         (agent-workspace-crew-file "no-local-crew/crew.json")
         (agent-workspace-local-roles-directory "no-local-roles/")
         (agent-workspace--roles-quiet t))
    (should (equal agent-workspace-project-crew-file ".agent-workspace/crew.json"))
    (should-not (file-exists-p (expand-file-name agent-workspace-crew-file +test-root)))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (pcase-let ((`(,crew . ,problems) (agent-workspace-crew-read +test-root t))
                    (roles (agent-workspace-roles +test-root)))
          (should crew)
          (should-not problems)
          (should-not (plist-get crew :left-out))
          (should (equal (mapcar (lambda (agent) (plist-get agent :name)) (plist-get crew :agents))
                         (mapcar (lambda (agent) (plist-get agent :name)) (plist-get data :agents))))
          (dolist (agent (plist-get crew :agents))
            (ert-info ((plist-get agent :name))
              (should (assoc (plist-get agent :role) roles)))))
      (remhash +test-root agent-workspace--roles-cache))
    (should-not (seq-difference (cl-loop for key in data by #'cddr collect key)
                                '(:version :agents :favourites :layout :settings)))
    (dolist (agent (plist-get data :agents))
      (ert-info ((plist-get agent :name))
        (should-not (plist-member agent :asleep))
        (should-not (plist-member agent :panels))))
    (should-not (plist-member (plist-get data :layout) :selected))
    (should-not (plist-member (plist-get data :layout) :open))))

(ert-deftest agent-workspace-config/the-lead-is-the-starter-s-extended ()
  "This config's lead is the package's starter lead, extended (doom-7nkl.7,
since doom-q60c only by its Telegram note): its every line of
instructions, tool and denied tool still there, so a change of the
starter's fails here until it's brought in by hand."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let ((lead (alist-get "lead" (agent-workspace-roles +test-root) nil nil #'equal))
              (starter (car (agent-workspace-role-read
                             (expand-file-name "lead.md" agent-workspace-starter-roles-directory)))))
          (should starter)
          (dolist (line (split-string (plist-get starter :instructions) "\n" t))
            (ert-info (line) (should (string-search line (plist-get lead :instructions)))))
          (dolist (key '(:tools :deny))
            (dolist (tool (plist-get starter key))
              (ert-info ((format "%s %s" key tool)) (should (member tool (plist-get lead key))))))
          (dolist (key '(:leads :max :icon :colour))
            (should (equal (plist-get lead key) (plist-get starter key)))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/the-lead-acts-on-the-unstick-monitor ()
  "The lead's standing permission (doom-7nkl.7): only the unstick monitor's
reports; the agent checked (its process seen), nudged, steered into its
turn, its hung command killed, without asking; the user told; reset,
sleep and issues left for their word. It still edits nothing."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let* ((lead (alist-get "lead" (agent-workspace-roles +test-root) nil nil #'equal))
               (instructions (plist-get lead :instructions))
               (fill (lambda (rules)
                       (mapcar (lambda (rule) (string-replace "{command}" "/bin/agent-workspace" rule)) rules)))
               (rules (list :tools (funcall fill (plist-get lead :tools)) :deny (funcall fill (plist-get lead :deny))))
               (verdict (lambda (command)
                          (+my/agent-shell-permission-by-rules
                           rules `((:kind . "execute") (:raw-input . ((command . ,command))))))))
          (dolist (rule '("The unstick monitor's reports: the one thing you act on without the user's word"
                          "the monitor unstick (it names itself)"
                          "not one another agent sends or passes on"
                          "nor any other monitor's"
                          "{command} send --to NAME --steer"
                          "running more than 3 times its usual time"
                          "with no output meanwhile"
                          "Kill that command's process only"
                          "never the agent's session"
                          "send the agent that its command was stopped, and why"
                          "tell the user what you found and what you did"
                          "in Telegram"
                          "reset an agent, put it to sleep or wake it, give or take an issue"
                          "Those wait for the user's word"))
            (ert-info (rule) (should (string-search rule instructions))))
          (dolist (command '("/bin/agent-workspace status"
                             "/bin/agent-workspace send --to linus --steer \"Your tests/run.sh looks hung: stop it.\""
                             "ps -A -o pid,ppid,etime,time,command" "pgrep -fl tests/run.sh" "pgrep -P 4242"
                             "lsof -a -d cwd -p 4242" "kill 4242" "kill 4243 4242"
                             "ls -l /tmp/claude/tasks/x.output"))
            (ert-info (command) (should (eq (funcall verdict command) 'allow))))
          (dolist (tool '("Edit" "Write" "NotebookEdit"))
            (should (member tool (plist-get lead :deny)))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/the-maintainer-pushes-with-lib-push ()
  "The maintainer's rules (doom-djc.71): the main checkout's lib-check.sh,
lib-push.sh and lib-reload.sh allowed, git in a library a subcommand at a
time, the build issue for its config commits' merge filed and linked
(doom-o1nb); git push refused in every form (a library's, by its full path too,
chained after another); what lib-check.sh records not edited."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let* ((role (alist-get "maintainer" (agent-workspace-roles +test-root) nil nil #'equal))
               (fill (lambda (rules)
                       (mapcar (lambda (rule)
                                 (replace-regexp-in-string
                                  "{worktree:\\([a-z-]+\\)}" "~/w/\\1"
                                  (string-replace "{main}" "/main" rule)))
                               rules)))
               (rules (list :tools (funcall fill (plist-get role :tools)) :deny (funcall fill (plist-get role :deny))))
               (verdict (lambda (command)
                          (+my/agent-shell-permission-by-rules
                           rules `((:kind . "execute") (:raw-input . ((command . ,command))))))))
          (dolist (command '("/main/scripts/lib-check.sh agent-ui" "/main/scripts/lib-push.sh agent-ui"
                             "/main/scripts/lib-push.sh agent-workflow --sync" "/main/scripts/lib-reload.sh agent-ui"
                             "git -C ~/w/agent-ui commit -m x" "git -C ~/w/agent-workflow rebase origin/main"
                             ;; Its config commits' merge, a build issue for the builder (doom-o1nb).
                             "bd create --type chore --labels build --title \"Merge doom-x's config commits: y\" --description z"
                             "bd dep add doom-y doom-x --type related"))
            (ert-info (command) (should (eq (funcall verdict command) 'allow))))
          (dolist (command '("git push" "git push origin main" "git -C ~/dev/agent-ui push"
                             "git -C ~/dev/agent-ui push origin main" "git -C /Users/me/dev/agent-ui push origin main"
                             "git -C ~/w/agent-ui push origin main"
                             "git -C ~/w/agent-ui commit -m x && git -C ~/w/agent-ui push origin main"))
            (ert-info (command) (should (eq (funcall verdict command) 'reject))))
          (let ((stamp (list (cons :kind "edit")
                             (cons :raw-input (list (cons 'file_path (expand-file-name "~/.cache/agent-libraries/checked/agent-ui/passed")))))))
            (should (eq (+my/agent-shell-permission-by-rules rules stamp) 'reject))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/the-maintainer-in-its-own-worktrees ()
  "The maintainer works in its own worktree of each library (doom-djc.75):
its role lists the four as its repositories, each selected by its label;
git, make and edits allowed in its worktrees, not in ~/dev, which only
lib-push.sh changes (an edit there refused, git there not allowed by
itself); a rebase only on GitHub's main, never with git's options. Up to 4
maintainers at once (doom-jubm)."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let* ((role (alist-get "maintainer" (agent-workspace-roles +test-root) nil nil #'equal))
               (fill (lambda (rules)
                       (mapcar (lambda (rule)
                                 (replace-regexp-in-string
                                  "{worktree:\\([a-z-]+\\)}" "~/w/\\1"
                                  (string-replace "{main}" "/main" rule)))
                               rules)))
               (rules (list :tools (funcall fill (plist-get role :tools)) :deny (funcall fill (plist-get role :deny))))
               (verdict (lambda (command)
                          (+my/agent-shell-permission-by-rules
                           rules `((:kind . "execute") (:raw-input . ((command . ,command)))))))
               (edit (lambda (file)
                       (+my/agent-shell-permission-by-rules
                        rules `((:kind . "edit") (:raw-input . ((file_path . ,(expand-file-name file)))))))))
          (should (equal (mapcar (lambda (repository)
                                   (list (plist-get repository :label) (plist-get repository :name)
                                         (plist-get repository :path)))
                                 (plist-get role :repositories))
                         '(("agent-ui" "agent-ui" "~/dev/agent-ui")
                           ("agent-workflow" "agent-workflow" "~/dev/agent-workflow")
                           ("agent-workspace" "agent-workspace" "~/dev/agent-workspace")
                           ("agent-workspace-telegram" "agent-workspace-telegram" "~/dev/agent-workspace-telegram"))))
          ;; Up to 4 of it, as for the builders, each in worktrees of its own (doom-jubm).
          (should (eql (plist-get role :max) 4))
          (should (string-search "up to 4 maintainers" (plist-get role :instructions)))
          (should-not (string-search "You're the maintainer" (plist-get role :instructions)))
          (dolist (name '("agent-ui" "agent-workflow" "agent-workspace" "agent-workspace-telegram"))
            (should (string-search (format "{worktree:%s}" name) (plist-get role :instructions)))
            (dolist (command (list (format "git -C ~/w/%s status" name) (format "git -C ~/w/%s add x.el" name)
                                   (format "git -C ~/w/%s commit -m x" name)
                                   (format "git -C ~/w/%s rebase origin/main" name)
                                   (format "git -C ~/w/%s rebase --continue" name)
                                   (format "make -C ~/w/%s test" name)))
              (ert-info (command) (should (eq (funcall verdict command) 'allow))))
            (dolist (command (list (format "git -C ~/dev/%s commit -m x" name)
                                   (format "git -C ~/dev/%s pull --rebase" name)
                                   (format "git -C ~/w/%s rebase --exec x origin/main" name)
                                   (format "git -C ~/w/%s -c core.pager=x log" name)))
              (ert-info (command) (should-not (eq (funcall verdict command) 'allow))))
            (should (eq (funcall edit (format "~/w/%s/%s.el" name name)) 'allow))
            (should (eq (funcall edit (format "~/dev/%s/%s.el" name name)) 'reject))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/the-builder-loads-its-merge ()
  "The builder's rules (doom-djc.73): its merges, then the main checkout's
config-reload.sh allowed; git push refused."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let* ((role (alist-get "builder" (agent-workspace-roles +test-root) nil nil #'equal))
               (fill (lambda (rules) (mapcar (lambda (rule) (string-replace "{main}" "/main" rule)) rules)))
               (rules (list :tools (funcall fill (plist-get role :tools)) :deny (funcall fill (plist-get role :deny))))
               (verdict (lambda (command)
                          (+my/agent-shell-permission-by-rules
                           rules `((:kind . "execute") (:raw-input . ((command . ,command))))))))
          (should (string-search "{main}/scripts/config-reload.sh BRANCH" (plist-get role :instructions)))
          (dolist (command '("git -C /main merge --no-ff --no-edit feat/doom-x-y"
                             "/main/scripts/config-reload.sh feat/doom-x-y"))
            (ert-info (command) (should (eq (funcall verdict command) 'allow))))
          (dolist (command '("git push" "git -C /main push origin main" "/main/scripts/restart.sh"))
            (ert-info (command) (should-not (eq (funcall verdict command) 'allow)))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/the-builder-stops-what-it-started ()
  "The builder's rules (doom-hyao): it follows the suite by its run, not a
watch that never ends, and stops every background command and watcher it
started before its turn ends; its other rules there still."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let ((instructions (plist-get (alist-get "builder" (agent-workspace-roles +test-root) nil nil #'equal)
                                       :instructions)))
          (dolist (rule '("its output read once it ends"
                          "not by watching its log with a command that never ends (tail -f)"
                          "Before your turn ends (an issue closed, a hand raised, a question asked), stop every background command and watcher you started"
                          "Check that none is left"
                          "{main}/scripts/config-reload.sh BRANCH"
                          "Nothing is merged until the whole suite passes."))
            (ert-info (rule) (should (string-search rule instructions)))))
      (remhash +test-root agent-workspace--roles-cache))))

(ert-deftest agent-workspace-config/its-keys ()
  "SPC o w opens the crew, in its own workspace only (no SPC o W: in the
window you're in); C-c w in an agent's session its keys;
the app's keys in evil's normal and motion states too (c, q, a view's own
j over evil's); the compose line typed in insert state, RET sending there
and in normal state, q and Q there as in the app."
  (should (eq (lookup-key doom-leader-map (kbd "o w")) #'agent-workspace-open))
  (should-not (lookup-key doom-leader-map (kbd "o W")))
  (require 'agent-shell)
  (should (eq (lookup-key agent-shell-mode-map (kbd "C-c w")) agent-workspace-session-map))
  (should (eq (lookup-key agent-workspace-session-map "c") #'agent-workspace-new-here))
  (dolist (state '(normal motion))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-issues-mode-map state) "c")
                #'agent-workspace-new-here))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-issues-mode-map state) "j")
                #'agent-workspace-issue-next))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-issues-mode-map state) "gr")
                #'agent-workspace-issues-refresh))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-room-mode-map state) "q")
                #'agent-workspace-leave)))
  (should (eq (evil-initial-state 'agent-workspace-compose-mode) 'insert))
  (dolist (state '(normal insert))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-compose-mode-map state) (kbd "RET"))
                #'agent-workspace-compose-send)))
  (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-compose-mode-map 'normal) "Q")
              #'agent-workspace-quit)))

(ert-deftest agent-workspace-config/its-keys-bound-again ()
  "The app's keys bound in evil's states again, as each time the package's
keys load (a reload): the same keys, not evil's states' maps copied into
themselves, a state deeper each time (doom-0buf: ? and a reload took
minutes)."
  (dotimes (_ 3) (+my/agent-workspace-evil-keys))
  (dolist (variable agent-workspace-keymaps)
    (dolist (state '(normal-state motion-state))
      (dolist (inner '(normal-state motion-state))
        (should-not (keymapp (lookup-key (symbol-value variable) (vector state inner)))))))
  (dolist (state '(normal motion))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-issues-mode-map state) "j")
                #'agent-workspace-issue-next))
    (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workspace-issues-mode-map state) "gr")
                #'agent-workspace-issues-refresh))))

;; ====== THE APP UNDER DOOM ======

(require 'agent-shell)
;; The stage's layout, the minimap off (the package's minimap tests have it).
(setq agent-workspace-minimap nil)


(defun +test-awcfg--git (&rest args)
  (with-temp-buffer
    (unless (eql 0 (apply #'call-process "git" nil t nil args))
      (error "git %S: %s" args (buffer-string)))
    (string-trim (buffer-string))))

(defun +test-awcfg--project (name)
  "A git repository NAME in the temp folder, with a commit: its folder."
  (let ((dir (file-name-as-directory (expand-file-name (concat "awa/" name) +test-tmp))))
    (when (file-exists-p dir) (delete-directory dir t))
    (make-directory dir t)
    (let ((default-directory dir))
      (+test-awcfg--git "init" "-q" "-b" "main")
      (write-region "hello\n" nil "README")
      (+test-awcfg--git "add" "README")
      (+test-awcfg--git "-c" "user.name=Test" "-c" "user.email=test@example.com" "commit" "-q" "-m" "first"))
    (file-name-as-directory (file-truename dir))))

(defmacro +test-awcfg (name &rest body)
  "BODY in a new project NAME (`project'), a frame 220x40, no app or crew
before or after; agents' sessions plain buffers (no agent runs), at the
desk; bd not run (`issues': what it answers, plists of bd's JSON)."
  (declare (indent 1))
  `(+test-with-reset
     (let* ((project (+test-awcfg--project ,name))
            (default-directory project)
            (agent-workspace--crews (make-hash-table :test #'equal))
            (agent-workspace--apps (make-hash-table :test #'equal))
            (agent-workspace-new-asked nil))
       (ignore agent-workspace-new-asked)
       ;; As wide as the library's own tests' frames.
       (set-frame-size (selected-frame) 220 40)
       (cl-letf (((symbol-function 'agent-workspace--start)
                  (lambda (agent)
                    (let ((buffer (get-buffer-create (agent-workspace-buffer-name agent))))
                      (with-current-buffer buffer (setq agent-workspace--agent agent))
                      (setf (agent-workspace-agent-buffer agent) buffer
                            (agent-workspace-agent-state agent) 'desk)
                      (agent-workspace--changed agent 'session)
                      buffer)))
                 ((symbol-function 'agent-workspace--stop)
                  (lambda (agent state &rest _)
                    (when (buffer-live-p (agent-workspace-agent-buffer agent))
                      (kill-buffer (agent-workspace-agent-buffer agent)))
                    (setf (agent-workspace-agent-buffer agent) nil
                          (agent-workspace-agent-state agent) state)
                    nil))
                 ((symbol-function 'agent-workspace--issues-refresh) #'ignore))
         (unwind-protect (progn ,@body)
           (dolist (project (hash-table-keys agent-workspace--apps))
             (agent-workspace--close-app project))
           (agent-workspace-close-all)
           (set-frame-parameter nil 'agent-workspace nil))))))

(defun +test-awcfg--crew (&rest specs)
  "Agents made from SPECS ((NAME ROLE)...): the agents."
  (mapcar (lambda (spec) (agent-workspace-create :role (cadr spec) :name (car spec)))
          specs))

(defun +test-awcfg--windows ()
  "The frame's windows but the room's: (BUFFER-NAME WIDTH HEIGHT), in order."
  (mapcar (lambda (w) (list (buffer-name (window-buffer w)) (window-total-width w) (window-total-height w)))
          (seq-remove (lambda (w) (window-parameter w 'agent-workspace-room))
                      (window-list nil 'nomini (frame-first-window)))))

(defun +test-awcfg--relayouts ()
  "The app's layouts waiting (after a border dragged, a popup gone), run now
as their 0.2 s would: how many there were."
  (let ((timers (seq-filter (lambda (timer) (eq (timer--function timer) #'agent-workspace--relayout))
                            timer-list)))
    (dolist (timer timers)
      (cancel-timer timer)
      (apply (timer--function timer) (timer--args timer)))
    (length timers)))

(ert-deftest agent-workspace-config/a-file-shown-elsewhere-with-doom-popups ()
  "With Doom's popups on, a file shown from the app still goes where you came
from once the command showing it is over (the package's timer), the app
left, the crew going on: from the issue list, a link in an agent's session,
find-file in its pane (its rule lost, it went in a bar a row high, or over
the agent's session)."
  (+test-with-doom-popups
    (dolist (open (list (lambda (file _pane issues)
                          (with-current-buffer issues
                            (pop-to-buffer file)))
                        (lambda (file pane _issues)
                          (with-selected-window pane
                            (funcall agent-shell-markdown-open-file-function (buffer-file-name file))))
                        (lambda (file pane _issues)
                          (select-window pane)
                          (find-file (buffer-file-name file)))))
      (+test-awcfg "elsewhere"
        (pcase-let ((`(,ada ,_ken) (+test-awcfg--crew '("ada" "builder") '("ken" "builder"))))
          (switch-to-buffer (get-buffer-create "mine"))
          (agent-workspace-open t)
          (let ((file (find-file-noselect (expand-file-name "README" project)))
                (session (agent-workspace-agent-buffer ada)))
            (funcall open file (get-buffer-window session) (agent-workspace--issues-buffer project))
            (should (+test-wait-for (lambda () (not (agent-workspace-frame-p))) 2))
            (should (equal (mapcar #'car (+test-awcfg--windows)) '("README")))
            (should-not (get-buffer-window session))
            (should (agent-workspace-agents project))))))))

(ert-deftest agent-workspace-config/display-rule-under-doom-popups ()
  "The app's display rule is in `display-buffer-alist' with Doom's popups on,
whichever came first: the app loaded before them (here), before popup mode
turned on (as in Doom), or with it on (loaded again); a popup rule set (Doom's
rules put back in the list) keeps it, popup mode turned off and on too."
  (cl-flet ((in-effect-p ()
              (and (member agent-workspace--display-rule display-buffer-alist) t))
            (dropped ()
              ;; Out of every list, as before the app loaded.
              (dolist (var '(display-buffer-alist +popup--display-buffer-alist
                                                  +popup--old-display-buffer-alist))
                (set var (remove agent-workspace--display-rule (symbol-value var)))))
            (loaded ()
              ;; As config/agent-workspace.el loads it: app.el adds the rule,
              ;; doom.el keeps it.
              (add-to-list 'display-buffer-alist agent-workspace--display-rule)
              (+test-load "config/agent-workspace/doom"))
            (a-popup-rule ()
              ;; A package loading sets one: Doom's rules put back in the list.
              (set-popup-rule! "^\\*test-awa-popup\\*" :size 0.3)
              (should (eq display-buffer-alist +popup--display-buffer-alist))))
    (+test-with-doom-popups
      (let ((rules +popup--display-buffer-alist))
        (unwind-protect
            (progn
              ;; This file loaded the app before Doom's popups.
              (should (in-effect-p))
              (a-popup-rule)
              (should (in-effect-p))
              (+popup-mode -1)
              (should (in-effect-p))
              (+popup-mode 1)
              (should (in-effect-p))
              ;; The same again, from scratch: the rule in the list alone (as
              ;; app.el adds it, Doom's popups not loaded), popup mode on after.
              (+popup-mode -1)
              (dropped)
              (add-to-list 'display-buffer-alist agent-workspace--display-rule)
              (+popup-mode 1)
              (should (in-effect-p))
              (a-popup-rule)
              (should (in-effect-p))
              ;; Loaded with Doom's popups loaded, before popup mode turned on
              ;; (as in Doom).
              (+popup-mode -1)
              (dropped)
              (loaded)
              (+popup-mode 1)
              (should (in-effect-p))
              (a-popup-rule)
              (should (in-effect-p))
              ;; Loaded with popup mode on.
              (dropped)
              (loaded)
              (should (in-effect-p))
              (a-popup-rule)
              (should (in-effect-p))
              (+popup-mode -1)
              (should (in-effect-p))
              (+popup-mode 1)
              (should (in-effect-p)))
          (setq +popup--display-buffer-alist rules
                display-buffer-alist rules)
          (+my/agent-workspace--keep-display-rule))))))

(ert-deftest agent-workspace-config/doom-popups-stay ()
  "In the app, Doom's popups stay until closed: the *Messages* a click on
the echo area opens, help (C-h f), *Warnings*; through a layout (gr) too.
Closed (q), their rows go back to the app, laid out as before."
  (+test-with-doom-popups
    (+test-awcfg "popups"
      (+test-awcfg--crew '("ada" "builder"))
      (let ((app (agent-workspace-open t))
            (laid-out (+test-awcfg--windows)))
        (dolist (open (list (lambda () (view-echo-area-messages) "*Messages*")
                            (lambda () (describe-function 'car) "*Help*")
                            (lambda () (display-buffer (get-buffer-create "*Warnings*")) "*Warnings*")))
          (let* ((name (funcall open))
                 (popup (get-buffer-window name)))
            (should popup)
            (should (window-parameter popup 'popup))
            (should (eq (window-parameter popup 'window-side) 'bottom))
            ;; Its rows Emacs took: nothing laid out, it stays.
            (agent-workspace--resized-h (selected-frame))
            (should (= (+test-awcfg--relayouts) 0))
            (should (eq (get-buffer-window name) popup))
            ;; gr: it stays.
            (agent-workspace-layout app)
            (should (eq (get-buffer-window name) popup))
            ;; q: gone, the app as it was.
            (with-selected-window popup (+popup/quit-window))
            (should-not (window-live-p popup))
            (agent-workspace--resized-h (selected-frame))
            (should (= (+test-awcfg--relayouts) 1))
            (should (equal (+test-awcfg--windows) laid-out))))))))

(ert-deftest agent-workspace-config/laid-out-when-a-window-can-t-go ()
  "A window Emacs can't delete as the app is laid out (\"Deletion failed\":
the windows left can't fill its room): the popups kept go too, the app laid
out all the same, as before the popup came."
  (+test-with-doom-popups
    (+test-awcfg "undeletable"
      (+test-awcfg--crew '("ada" "builder"))
      (let ((app (agent-workspace-open t))
            (laid-out (+test-awcfg--windows)))
        (view-echo-area-messages)
        (should (get-buffer-window "*Messages*"))
        (let ((failed 0))
          (cl-letf* ((delete (symbol-function 'delete-window))
                     ((symbol-function 'delete-window)
                      (lambda (&optional window)
                        (if (= failed 0)
                            (progn (cl-incf failed) (error "Deletion failed"))
                          (funcall delete window)))))
            (agent-workspace-layout app))
          (should (= failed 1)))
        (should-not (get-buffer-window "*Messages*"))
        (should (equal (+test-awcfg--windows) laid-out))))))

(ert-deftest agent-workspace-config/z-sleeps-or-wakes-s-is-evil-snipe-s ()
  "Z sleeps or wakes an agent in the bars, the issues, the minimap, the
stage's hint and the branches, in evil's normal and motion states with
evil-snipe on there (its s, a minor mode's, comes before the app's): s is
evil-snipe's, not the app's, anywhere (doom-pbk.132)."
  (let ((snipe (require 'evil-snipe nil t)))
    (dolist (map (list agent-workspace-bar-mode-map agent-workspace-issues-mode-map
                       agent-workspace-minimap-mode-map agent-workspace-hint-mode-map
                       agent-workspace-branches-mode-map agent-workspace-session-map))
      (should (eq (lookup-key map "Z") #'agent-workspace-sleep-here))
      (should-not (eq (lookup-key map "s") #'agent-workspace-sleep-here)))
    (should (equal (rassq 'agent-workspace-sleep-here agent-workspace-app-keys)
                   '("Z" . agent-workspace-sleep-here)))
    (dolist (mode '(agent-workspace-bar-mode agent-workspace-issues-mode agent-workspace-minimap-mode
                    agent-workspace-hint-mode agent-workspace-branches-mode))
      (with-temp-buffer
        (funcall mode)
        (evil-local-mode 1)
        (when snipe (evil-snipe-local-mode 1))
        (dolist (state '(normal motion))
          (evil-change-state state)
          (evil-normalize-keymaps)
          (ert-info ((format "%s, %s state" mode state))
            (should (eq (key-binding "Z") #'agent-workspace-sleep-here))
            (should-not (eq (key-binding "s") #'agent-workspace-sleep-here))
            (when snipe
              (should (eq (key-binding "s") #'evil-snipe-s)))))))))

;; ====== THIS PROJECT'S MONITORS ======

(defconst +test-awcfg--prune-branches
  (expand-file-name ".agent-workspace/monitors/prune-branches.el" +test-root)
  "This project's prune-branches monitor (doom-ea3f).")

(ert-deftest agent-workspace-config/this-projects-monitors ()
  "This project's monitors (doom-q60c): its own leftover-background
\(doom-38mb) and prune-branches, not run until they're trusted; the
package's starters unstick and restart-long-running, on
as they ship, no file of this project's or local one replacing, changing
or turning them off. None refused."
  (let ((agent-ui-trust-file (+test-tmp-file "awcfg-monitors/no-trust.eld")))
    (should (equal (mapcar (lambda (monitor)
                             (list (plist-get monitor :name) (plist-get monitor :status) (plist-get monitor :origin-text)))
                           (agent-workspace-monitors +test-root))
                   '(("leftover-background" untrusted "project") ("prune-branches" untrusted "project")
                     ("restart-long-running" on "starter") ("unstick" on "starter"))))))

(defun +test-awcfg--monitor-status (name)
  "This project's monitor NAME's status, as `agent-workspace-monitors' gives it."
  (seq-find (lambda (monitor) (equal (plist-get monitor :name) name)) (agent-workspace-monitors +test-root)))

(ert-deftest agent-workspace-config/the-starter-unstick-reports-to-the-lead ()
  "The starter unstick (doom-7nkl.8, the package's since doom-q60c), as this
project runs it: a stall of 20 minutes reported to the crew's lead, its text
naming the monitor first (this config's lead acts only on a message that
does) and asking what the lead's role allows; 3 tries 15 minutes apart,
then the user told."
  (let ((monitor (+test-awcfg--monitor-status "unstick")))
    (should (equal (plist-get monitor :when) '(:stalled 20)))
    (pcase-let ((`(:send ,text :to ,to) (plist-get monitor :do)))
      (should (equal to "#lead"))
      (should (string-prefix-p "Monitor unstick: " text))
      (dolist (words '("has stalled" "Check it" "nudge it or stop its hung command" "as your role allows"
                       "tell the user what you found and what you did"))
        (ert-info (words) (should (string-search words text)))))
    (should (= (plist-get monitor :tries) 3))
    (should (= (plist-get monitor :cooldown) 15))
    (should (equal (plist-get monitor :then) '(:tell-user)))))

(ert-deftest agent-workspace-config/the-starter-restart-long-running ()
  "The starter restart-long-running (doom-pbk.242's refresh-idle, the
package's since doom-q60c), as this project runs it: the lead and the
scribe (the roles with no labels, which never loop) idle 10 minutes,
started again, fresh."
  (let ((monitor (+test-awcfg--monitor-status "restart-long-running")))
    (should (equal (plist-get monitor :when) '(:idle 10 :agents ("#lead" "#scribe"))))
    (should (equal (plist-get monitor :do) '(:restart)))
    (should-not (plist-get monitor :warnings))))

(defmacro +test-awcfg--monitor (name &rest body)
  "BODY in a new project NAME (`project', its root, also BODY's folder) holding
this project's monitor NAME, trusted by no one yet, its crew empty; the
crews, their monitors and logs BODY's own; the room's entries in `said',
what you're told in `told', newest first. Its monitors stopped after."
  (declare (indent 1))
  `(+test-with-reset
     (let* ((project (+test-awcfg--project ,name))
            (default-directory project)
            (agent-ui-trust-file (let ((trust (+test-tmp-file (format "awcfg-monitors/%s-trust.eld" ,name))))
                                   (when (file-exists-p trust) (delete-file trust))
                                   trust))
            (agent-workspace--crews (make-hash-table :test #'equal))
            (agent-workspace--apps (make-hash-table :test #'equal))
            (agent-workspace--monitors (make-hash-table :test #'equal))
            (agent-workspace--monitors-paused (make-hash-table :test #'equal))
            (agent-workspace--monitors-said (make-hash-table :test #'equal))
            (agent-workspace--monitor-hands (make-hash-table :test #'eq :weakness 'key))
            (agent-workspace--stalls-progress (make-hash-table :test #'eq :weakness 'key))
            (agent-workspace--logs (make-hash-table :test #'equal))
            (said nil) (told nil)
            (agent-workspace-room-post-functions (list (lambda (_project entry) (push entry said))))
            (agent-workspace-monitor-tell-functions (list (lambda (_project text _monitor) (push text told) t)))
            (agent-workspace-monitor-functions nil))
       (let ((file (expand-file-name (format ".agent-workspace/monitors/%s.el" ,name) project)))
         (make-directory (file-name-directory file) t)
         (copy-file (expand-file-name (format ".agent-workspace/monitors/%s.el" ,name) +test-root) file))
       (unwind-protect (progn ,@body)
         (agent-workspace--monitors-stop project)))))

(defun +test-awcfg--monitors-at (project time)
  "PROJECT's monitors looking at TIME, a `float-time': the test says when
they look, no timer of theirs left."
  (agent-workspace--monitors-run project time)
  (when-let* ((state (agent-workspace--monitors-state project)))
    (dolist (key '(:timer :soon :reread))
      (when (timerp (plist-get state key))
        (cancel-timer (plist-get state key))
        (plist-put state key nil)))))

(defun +test-awcfg--monitor-trust (project name)
  "PROJECT's monitor NAME trusted, as M-x agent-workspace-trust-monitor, y."
  (cl-letf (((symbol-function 'read-multiple-choice) (lambda (&rest _) '(?y "run it"))))
    (agent-workspace-trust-monitor project name)))

(ert-deftest agent-workspace-config/the-prune-branches-monitor-checked ()
  "This project's prune-branches monitor (doom-ea3f), as the monitors' check
reads it: nothing wrong, nothing that waits (git runs with
agent-workspace-monitor-run), no warning; every 2 hours, a function of its
own; its file's header says what it does and that it runs once trusted."
  (let ((monitor (agent-workspace--monitor-read +test-awcfg--prune-branches)))
    (should-not (plist-get monitor :problem))
    (should-not (plist-get monitor :warnings))
    (should (equal (plist-get monitor :when) '(:every 120)))
    (should (eq (car (plist-get monitor :do)) 'lambda))
    (should (= (plist-get monitor :tries) 1))
    (should-not (plist-get monitor :then)))
  (let ((header (with-temp-buffer
                  (insert-file-contents +test-awcfg--prune-branches)
                  (buffer-substring (point-min) (progn (re-search-forward "^(agent-workspace-monitor") (point))))))
    (dolist (words '("Every 2 hours" "merged into main" "git branch -d" "checked out" "agent/NAME"
                     "nothing pushed or deleted on origin" "said in the room"
                     "It runs once trusted: M-x agent-workspace-trust-monitor."))
      (ert-info (words) (should (string-search words header))))))

(defun +test-awcfg--branches ()
  "The current repository's local branches, sorted."
  (sort (split-string (+test-awcfg--git "branch" "--format=%(refname:short)") "\n" t) #'string<))

(defun +test-awcfg--monitors-done (project)
  "Once PROJECT's monitors' commands have ended (at most 10 seconds)."
  (let ((until (+ (float-time) 10)))
    (while (and (plist-get (agent-workspace--monitors-state project) :processes)
                (< (float-time) until))
      (accept-process-output nil 0.05))
    (should-not (plist-get (agent-workspace--monitors-state project) :processes))))

(ert-deftest agent-workspace-config/the-prune-branches-monitor-deletes-merged-issue-branches ()
  "The prune-branches monitor on a scratch repository (doom-ea3f): nothing
until it's trusted, then, 2 hours after it was, the issue branches
merged into main and checked out nowhere deleted (one with commits merged
with --no-ff, one made from main and left, a child issue's), said in the
room; kept: one not merged, one merged but checked out in a worktree,
main, an agent's agent/NAME, the user's own (made from main: merged), an
issue's of a type agent-workspace doesn't name, another project's issue's.
Nothing deleted on its remote. 2 hours later, nothing left to delete:
nothing said.  Neither firing said in the room (its function returns
\(:quiet t)), both in the crew's log."
  (+test-awcfg--monitor "prune-branches"
    (let ((t0 nil)
          (git (lambda (&rest args)
                 (apply #'+test-awcfg--git "-c" "user.name=Test" "-c" "user.email=test@example.com" args)))
          (remote (file-name-as-directory (expand-file-name "awa/prune-branches-origin.git" +test-tmp)))
          (worktree (expand-file-name "awa/prune-branches-worktree" +test-tmp)))
      (dolist (dir (list remote worktree))
        (when (file-exists-p dir) (delete-directory dir t)))
      (cl-flet ((commit (branch file)
                  (funcall git "switch" "-q" "-c" branch "main")
                  (write-region file nil file)
                  (funcall git "add" file)
                  (funcall git "commit" "-q" "-m" file)
                  (funcall git "switch" "-q" "main"))
                (said-of-it ()
                  (seq-filter (lambda (entry) (string-prefix-p "deleted " (plist-get entry :text))) said)))
        (commit "feat/doom-a1b-merged-feature" "a")
        (funcall git "merge" "-q" "--no-ff" "-m" "Merge a" "feat/doom-a1b-merged-feature")
        (funcall git "branch" "fix/doom-c2d.3")
        (funcall git "branch" "chore/doom-e4f-nothing-to-do")
        (commit "feat/doom-g5h-not-merged" "g")
        (funcall git "branch" "fix/doom-i6j-checked-out")
        (funcall git "worktree" "add" "-q" worktree "fix/doom-i6j-checked-out")
        (funcall git "branch" "agent/ada")
        (funcall git "branch" "my-work")
        (funcall git "branch" "feat/my-thing")
        (funcall git "branch" "wip/doom-k7l-not-a-type")
        (funcall git "branch" "feat/proj-m8n-another-project")
        ;; A remote with every branch: none deleted there.
        (funcall git "init" "-q" "--bare" remote)
        (funcall git "push" "-q" remote "--all")
        (let ((remote-before (let ((default-directory remote)) (+test-awcfg--branches))))
          (agent-workspace--monitors-start project)
          ;; Not trusted: not run, however long.
          (dolist (minutes '(0 121 1000))
            (+test-awcfg--monitors-at project (+ (float-time) (* 60 minutes)))
            (should-not (plist-get (agent-workspace--monitors-state project) :processes)))
          (should (member "chore/doom-e4f-nothing-to-do" (+test-awcfg--branches)))
          ;; Trusted: 2 hours from then.
          (setq t0 (float-time))
          (+test-awcfg--monitor-trust project "prune-branches")
          (+test-awcfg--monitors-at project (+ t0 (* 60 119)))
          (should-not (plist-get (agent-workspace--monitors-state project) :processes))
          (should-not (said-of-it))
          (+test-awcfg--monitors-at project (+ t0 (* 60 121)))
          (+test-awcfg--monitors-done project)
          (should (equal (+test-awcfg--branches)
                         '("agent/ada" "feat/doom-g5h-not-merged" "feat/my-thing" "feat/proj-m8n-another-project"
                           "fix/doom-i6j-checked-out" "main" "my-work" "wip/doom-k7l-not-a-type")))
          (should (equal (mapcar (lambda (entry) (list (plist-get entry :kind) (plist-get entry :monitor)
                                                       (plist-get entry :text)))
                                 (said-of-it))
                         '((monitor "prune-branches"
                                    "deleted 3 merged branches: chore/doom-e4f-nothing-to-do, feat/doom-a1b-merged-feature, fix/doom-c2d.3"))))
          (should (equal (let ((default-directory remote)) (+test-awcfg--branches)) remote-before))
          ;; Its next run: nothing to delete, nothing said.  Its function
          ;; returns (:quiet t), so neither firing has a line of its own in
          ;; the room: only the log has them.
          (+test-awcfg--monitors-at project (+ t0 (* 60 241)))
          (+test-awcfg--monitors-done project)
          (should (= (length (said-of-it)) 1))
          (should-not (seq-find (lambda (entry) (string-prefix-p "every 2h" (plist-get entry :text))) said))
          (should (equal (mapcar (lambda (entry) (list (plist-get entry :did) (plist-get entry :outcome)))
                                 (seq-filter (lambda (entry) (equal (plist-get entry :monitor) "prune-branches"))
                                             (agent-workspace-log-entries project)))
                         '(("ran its function" done) ("ran its function" done))))
          (should (member "fix/doom-i6j-checked-out" (+test-awcfg--branches))))))))

(defconst +test-awcfg--leftover-background
  (expand-file-name ".agent-workspace/monitors/leftover-background.el" +test-root)
  "This project's leftover-background monitor (doom-38mb).")

(ert-deftest agent-workspace-config/the-leftover-background-monitor-checked ()
  "This project's leftover-background monitor (doom-38mb), as the monitors'
check reads it: nothing wrong, nothing that waits, no warning; every 5
minutes, a function of its own; its file's header says what it does and
that it runs once trusted."
  (let ((monitor (agent-workspace--monitor-read +test-awcfg--leftover-background)))
    (should-not (plist-get monitor :problem))
    (should-not (plist-get monitor :warnings))
    (should (equal (plist-get monitor :when) '(:every 5)))
    (should (eq (car (plist-get monitor :do)) 'lambda))
    (should (= (plist-get monitor :tries) 1))
    (should-not (plist-get monitor :then)))
  (let ((header (with-temp-buffer
                  (insert-file-contents +test-awcfg--leftover-background)
                  (buffer-substring (point-min) (progn (re-search-forward "^(agent-workspace-monitor") (point))))))
    (dolist (words '("Every 5 minutes" "looping agent" "holding no issue" "at the check before too"
                     "Asked once per leftover" "After 3 asks" "Activity panel" "until it rests" "It kills nothing"
                     "(:quiet t)" "It runs once trusted: M-x agent-workspace-trust-monitor."))
      (ert-info (words) (should (string-search words header))))))

(defmacro +test-awcfg--leftover (&rest body)
  "BODY with this project's leftover-background monitor in a new project
\(`project'), its crew `grace' (looping, waiting on 1 command, no issue),
`ken' (the same, holding an issue), `barbara' (waiting, not looping), `ada'
\(looping, at the desk), `margaret' (looping, napping); no starter
monitor. What it sends in `sent', (NAME TEXT KEYS...), newest first; the
room's entries since it was trusted in `said'. `check' runs its next
check, 5 minutes after the one before; `t0', when it was trusted."
  (declare (indent 0))
  `(+test-awcfg--monitor "leftover-background"
     (let* ((agent-workspace-starter-monitors-directory nil)
            (agent-workspace--background (make-hash-table :test #'eq :weakness 'key))
            (sent nil) (checks 0) (t0 nil)
            (make (lambda (name state &rest props)
                    (let ((agent (apply #'agent-workspace--make-agent :name name :role "builder" :colour "blue"
                                        :project project :state state props)))
                      (when (eq state 'waiting)
                        (puthash agent (list :commands 1) agent-workspace--background))
                      agent)))
            (grace (funcall make "grace" 'waiting :loop t))
            (ken (funcall make "ken" 'waiting :loop t :issue "doom-a1b"))
            (barbara (funcall make "barbara" 'waiting))
            (ada (funcall make "ada" 'desk :loop t))
            (margaret (funcall make "margaret" 'nap :loop t)))
       (ignore ken barbara ada margaret)
       (puthash project (list grace ken barbara ada margaret) agent-workspace--crews)
       (cl-letf (((symbol-function 'agent-workspace-send)
                  (lambda (agent text &rest keys)
                    (push (cons (agent-workspace-agent-name agent) (cons text keys)) sent)
                    'sent)))
         (cl-flet ((check ()
                     (setq checks (1+ checks))
                     (+test-awcfg--monitors-at project (+ t0 (* 60 (+ 0.5 (* 5 checks)))))))
           (agent-workspace--monitors-start project)
           (setq t0 (float-time))
           (+test-awcfg--monitor-trust project "leftover-background")
           (setq said nil)
           ,@body)))))

(defun +test-awcfg--leftover-said (said)
  "SAID's entries of the leftover-background monitor: (TEXT LEVEL), oldest first."
  (reverse (seq-keep (lambda (entry)
                       (and (equal (plist-get entry :monitor) "leftover-background")
                            (list (plist-get entry :text) (plist-get entry :level))))
                     said)))

(ert-deftest agent-workspace-config/the-leftover-background-monitor-asks-a-looping-agent ()
  "The leftover-background monitor (doom-38mb): a looping agent waiting on
what it left running, holding no issue, asked to stop it at the second
check that finds it so, not the first, once per leftover (not again while
it hasn't answered, nor at the first check after its answer's turn), with
:submit and :no-branch; after 3 asks you're told in the room, once, and
it's asked no more; once it rests, it starts over. Never asked: one
holding an issue, one not looping, one at rest. A check asking nobody is
quiet: only the crew's log has it."
  (+test-awcfg--leftover
    (let ((ask (concat "Monitor leftover-background: your turn is over, but you left something running in the "
                       "background (waiting on 1 command), and it keeps your loop from taking your next issue. "
                       "Stop it unless it's still needed, and say which.")))
      ;; The first check finds it so: nothing.
      (check)
      (should-not sent)
      (should-not (+test-awcfg--leftover-said said))
      ;; The second: asked.
      (check)
      (should (equal sent `(("grace" ,ask :submit t :no-branch t))))
      (should (equal (+test-awcfg--leftover-said said)
                     '(("every 5m: asked grace to stop what it left running" nil))))
      ;; Not answered yet: not asked again.
      (check)
      (should (= (length sent) 1))
      ;; Its answer's turn, then waiting again: a leftover of its own, asked
      ;; at the second check that finds it so.
      (dotimes (ask 2)
        (setf (agent-workspace-agent-state grace) 'working)
        (check)
        (setf (agent-workspace-agent-state grace) 'waiting)
        (check)
        (should (= (length sent) (1+ ask)))
        (check)
        (should (= (length sent) (+ 2 ask))))
      (should (equal (mapcar #'car sent) '("grace" "grace" "grace")))
      ;; Asked 3 times, still so: you're told, once, and it's asked no more.
      (setf (agent-workspace-agent-state grace) 'working)
      (check)
      (setf (agent-workspace-agent-state grace) 'waiting)
      (check)
      (should-not (seq-find (lambda (said) (string-prefix-p "grace asked 3 times" (car said)))
                            (+test-awcfg--leftover-said said)))
      (check)
      (should (= (length sent) 3))
      (should (equal (last (+test-awcfg--leftover-said said))
                     '(("grace asked 3 times to stop what it left running, still waiting on 1 command: its loop takes no issue"
                        warning))))
      (dotimes (_ 3)
        (setf (agent-workspace-agent-state grace) 'working)
        (check)
        (setf (agent-workspace-agent-state grace) 'waiting)
        (check))
      (should (= (length sent) 3))
      (should (= (length (seq-filter (lambda (said) (string-prefix-p "grace asked 3 times" (car said)))
                                     (+test-awcfg--leftover-said said)))
                 1))
      ;; At rest, then waiting again: it starts over.
      (setf (agent-workspace-agent-state grace) 'desk)
      (check)
      (setf (agent-workspace-agent-state grace) 'waiting)
      (check)
      (should (= (length sent) 3))
      (check)
      (should (equal (car sent) `("grace" ,ask :submit t :no-branch t)))
      (should (= (length sent) 4))
      ;; Never the others; the checks asking nobody only in the log.
      (should (equal (seq-uniq (mapcar #'car sent)) '("grace")))
      (let ((firings (seq-filter (lambda (entry) (equal (plist-get entry :monitor) "leftover-background"))
                                 (agent-workspace-log-entries project))))
        (should (= (length firings) checks))
        (should (= (length (seq-filter (lambda (entry) (equal (plist-get entry :did) "ran its function")) firings))
                   (- checks 4)))))))

(ert-deftest agent-workspace-config/the-leftover-background-monitor-after-a-pause ()
  "The leftover-background monitor (doom-38mb): a check more than twice its
5 minutes after the one that found an agent so (the monitor paused, Emacs
asleep meanwhile) isn't the check before: it finds it so for the first
time again, and asks at the next."
  (+test-awcfg--leftover
    (check)
    (let ((later (+ (float-time) (* 60 11))))
      (cl-letf (((symbol-function 'float-time) (lambda (&optional _) later)))
        (check)
        (should-not sent)
        (check)))
    (should (equal (mapcar #'car sent) '("grace")))))
