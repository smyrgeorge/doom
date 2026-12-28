;;; tests/unit/test-agent-workspace-config.el -*- lexical-binding: t; -*-
;; config/agent-workspace.el: this config's layer over the agent-workspace
;; package (its own tests are the package's, ~/dev/agent-workspace/tests): the
;; package loaded with Emacs but its parts, its mode on; its keys (Doom's
;; leader, in an agent's session, evil's states over the package's own); what
;; a session is told (this config's, not the package's system prompt), its
;; permissions answered by its role's rules; this config's own roles (the
;; lead the package's starter, acting on the stuck-on-issue monitor's
;; reports, its answer reaching the user in Telegram; the builder, building
;; this config and the agent libraries, neither merging nor pushing; the
;; reviewer only reviewing, editing nothing; merging, pushing and loading denied
;; both; the investigator the package's starter, filing each fix as an issue
;; of its own; the planner completing a rough issue for a builder at the
;; build flow's step plan; its issues moved by the flows alone, no role with
;; hands-to or returns-to); this project's crew
;; (.agent-workspace/crew.json), read as a fresh clone reads it, the
;; project's keys only: the lead alone, scaling on; its flows
;; (.agent-workspace/flows), their parts matching the commands its roles run
;; (what's approved done by them for real: test-agent-workspace-flow.el);
;; the package's starter monitors this project keeps as
;; they ship, stuck-on-issue reporting a stalled agent to the lead,
;; idle-too-long starting the lead and the scribe again, fresh, and
;; stuck-on-leftover asking a looping agent to stop what it left running
;; in the background (its tests the package's); its merged-branches monitor,
;; checked and on a scratch repository, deleting the crew's merged branches
;; only; its beads-too-big monitor, checked and with a bd of the test's,
;; cleaning up a big Beads database while nobody works; a terminal for git
;; init, Beads' issue view and its types' look; what this config asks
;; without loading it (a frame the app's, a tab's avatar); the app's display
;; rule under Doom's popups; Z sleeps, s is evil-snipe's.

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

(defconst +test-awcfg--libraries '("agent-ui" "agent-workflow" "agent-workspace" "agent-workspace-telegram")
  "The agent libraries: each its label, and its folder in ~/dev.")

(defun +test-awcfg--role (name)
  "This project's role NAME, read afresh, no local one over it."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect (alist-get name (agent-workspace-roles +test-root) nil nil #'equal)
      (remhash +test-root agent-workspace--roles-cache))))

(defun +test-awcfg--rules (role)
  "ROLE's rules, its placeholders filled in: the main checkout /main, its
branch main, the agent ken of the project doom, its worktrees of the
libraries in ~/w, their working copies on feat/big."
  (cl-flet ((fill (rules)
              (mapcar (lambda (rule)
                        (setq rule (replace-regexp-in-string "{worktree:\\([a-z-]+\\)}" "~/w/\\1" rule))
                        (setq rule (replace-regexp-in-string "{branch:[a-z-]+}" "feat/big" rule))
                        (pcase-dolist (`(,word . ,value) '(("{main}" . "/main") ("{main-branch}" . "main")
                                                           ("{project}" . "doom") ("{name}" . "ken")))
                          (setq rule (string-replace word value rule)))
                        rule)
                      rules)))
    (list :tools (fill (plist-get role :tools)) :deny (fill (plist-get role :deny)))))

(defun +test-awcfg--command (rules command)
  "What RULES answer to COMMAND: allow, reject or nil (asked)."
  (+my/agent-shell-permission-by-rules
   rules `((:kind . "execute") (:raw-input . ((command . ,command))))))

(defun +test-awcfg--edit (rules file)
  "What RULES answer to an edit of FILE: allow, reject or nil (asked)."
  (+my/agent-shell-permission-by-rules
   rules `((:kind . "edit") (:raw-input . ((file_path . ,(expand-file-name file)))))))

(ert-deftest agent-workspace-config/this-config-s-roles ()
  "This config's own roles (.agent-workspace/roles): the builder, the
reviewer (doom-4iwn) and the lead (doom-7nkl.7), each replacing the
starter's; none of them left out, no problem; no maintainer. No label two
roles', the agent libraries' none's: they stay on an issue as it goes from
the builder to the reviewer."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (let ((roles (agent-workspace-roles +test-root)))
          (should-not (assoc "maintainer" roles))
          (dolist (name '("builder" "reviewer"))
            (ert-info (name)
              (should (eq (plist-get (alist-get name roles nil nil #'equal) :origin) 'project))
              (should (eq (plist-get (alist-get name roles nil nil #'equal) :replaces) 'starter))))
          (should (equal (plist-get (alist-get "builder" roles nil nil #'equal) :labels) '("build")))
          (should (equal (plist-get (alist-get "reviewer" roles nil nil #'equal) :labels) '("review")))
          (let ((labels (cl-loop for (_ . role) in roles append (plist-get role :labels))))
            (should (equal labels (seq-uniq labels)))
            (should-not (seq-intersection labels +test-awcfg--libraries)))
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
              (should (assoc (plist-get agent :role) roles))))
          ;; The lead alone, scaling adding the others (doom-9hif.6).
          (should (equal (mapcar (lambda (agent)
                                   (list (plist-get agent :name) (plist-get agent :role)
                                         (eq (plist-get agent :loop) t)))
                                 (plist-get data :agents))
                         '(("ada" "lead" nil))))
          (should (equal (plist-get (plist-get data :settings) :scaling)
                         '(:enabled t :add_after_minutes 5 :down_to_one_after_minutes 10
                           :down_to_zero_after_minutes 30
                           :roles (:builder (:max 3 :add_after_minutes 2))))))
      (remhash +test-root agent-workspace--roles-cache))
    (should-not (seq-difference (cl-loop for key in data by #'cddr collect key)
                                '(:version :agents :favourites :layout :settings)))
    (dolist (agent (plist-get data :agents))
      (ert-info ((plist-get agent :name))
        (should-not (plist-member agent :asleep))
        (should-not (plist-member agent :panels))))
    (should-not (plist-member (plist-get data :layout) :selected))
    (should-not (plist-member (plist-get data :layout) :open))))

(ert-deftest agent-workspace-config/this-project-s-scaling ()
  "Scaling is on for this project (doom-9hif.6), read as on a fresh clone
\(no local crew.json): its own waiting times (doom-jyl5), the builder's own
max and wait for one more (doom-729d), the other options at their defaults,
and no warning."
  (let ((agent-workspace-crew-file "no-local-crew/crew.json")
        (agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t)
        ;; Read afresh, and nothing of it kept for the other tests.
        (agent-workspace--crew-settings (make-hash-table :test #'equal))
        (agent-workspace--crew-project-settings (make-hash-table :test #'equal))
        (agent-workspace--scaling-said (make-hash-table :test #'equal))
        (warnings nil))
    (remhash +test-root agent-workspace--roles-cache)
    (unwind-protect
        (cl-letf (((symbol-function 'display-warning)
                   (lambda (_type message &rest _) (push message warnings))))
          (should (equal (agent-workspace-scaling-options +test-root)
                         '(:enabled t :add-after-minutes 5 :down-to-one-after-minutes 10
                           :down-to-zero-after-minutes 30 :max-per-role 3 :max-agents 8
                           :max-test-suites 2 :exclude-roles nil
                           :roles (("builder" :max 3 :add-after-minutes 2)))))
          (should-not warnings))
      (remhash +test-root agent-workspace--roles-cache))))

(defconst +test-awcfg--starter-lines-out
  '(("lead" "e23ec9cb" "- When the user asks to move the crew to flows")
    ("investigator" "964c59bb" "Write what you found into the issue")
    ("planner" "0c551e44" "You're a planner:" "- Read it (bd show ID --json)" "- Plan its children:" "- Their order:"
     "- Show the user the plan" "- Once they agree: file each child" "- Then tell the user what you filed"))
  "The starters' lines this project's roles leave out or reword (doom-nzud).
Each (ROLE HASH START...): how each line starts, and the start of the SHA-1
of them all, a line each.  They say how an issue moves without a flow.")

(ert-deftest agent-workspace-config/the-starters-extended ()
  "This config's lead (doom-7nkl.7, since doom-q60c only by its Telegram
note), investigator (doom-ui3c, an investigation's several fixes) and
planner (doom-p0rl, the build flow's step plan) come from the package's
starters: every tool and denied tool still there, and every line of
instructions but those of `+test-awcfg--starter-lines-out', themselves
unchanged in the starter, so a change of a starter's fails here until it's
brought in by hand."
  (pcase-dolist (`(,name ,hash . ,out) +test-awcfg--starter-lines-out)
    (ert-info (name)
      (let ((role (+test-awcfg--role name))
            (starter (car (agent-workspace-role-read
                           (expand-file-name (concat name ".md") agent-workspace-starter-roles-directory)))))
        (should starter)
        (should (eq (plist-get role :origin) 'project))
        (let* ((lines (split-string (plist-get starter :instructions) "\n" t))
               (left (seq-filter (lambda (line) (seq-some (lambda (start) (string-prefix-p start line)) out)) lines)))
          (should (length= left (length out)))
          (should (equal (substring (sha1 (string-join left "\n")) 0 8) hash))
          (dolist (line (seq-difference lines left))
            (ert-info (line) (should (string-search line (plist-get role :instructions))))))
        (dolist (key '(:tools :deny))
          (dolist (tool (plist-get starter key))
            (ert-info ((format "%s %s" key tool)) (should (member tool (plist-get role key))))))
        (dolist (key '(:labels :leads :icon :colour))
          (should (equal (plist-get role key) (plist-get starter key))))))))

(ert-deftest agent-workspace-config/the-lead-acts-on-the-stuck-on-issue-monitor ()
  "The lead's standing permission (doom-7nkl.7): only the stuck-on-issue
monitor's reports; the agent checked (its process seen), nudged, steered
into its turn, its hung command killed, without asking; the user told; reset,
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
          (dolist (rule '("The stuck-on-issue monitor's reports: the one thing you act on without the user's word"
                          "the monitor stuck-on-issue (it names itself)"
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

(ert-deftest agent-workspace-config/none-but-the-lead-moves-issues-with-bd ()
  "None of this project's roles but the lead is told to claim, close, label
or assign an issue with bd, which agent-workspace denies them (doom-ezai):
a library's label is put on by the repository command."
  (dolist (file (directory-files (expand-file-name ".agent-workspace/roles" +test-root) t "\\.md\\'"))
    (ert-info (file)
      (let ((role (car (agent-workspace-role-read file))))
        (should role)
        (unless (plist-get role :leads)
          (should-not (string-match-p
                       "claim it\\|bd \\(?:close\\|reopen\\|assign\\|label\\)\\|--\\(?:claim\\|add-label\\|remove-label\\|set-labels\\|assignee\\)"
                       (plist-get role :instructions)))))))
  (dolist (name '("builder" "planner"))
    (should (string-search "{command} repository NAME" (plist-get (+test-awcfg--role name) :instructions)))))

(ert-deftest agent-workspace-config/no-limit-on-a-role-s-agents ()
  "None of this project's roles has a max: as many agents of each as you
add (doom-1pq5)."
  (dolist (file (directory-files (expand-file-name ".agent-workspace/roles" +test-root) t "\\.md\\'"))
    (ert-info (file)
      (let ((role (car (agent-workspace-role-read file))))
        (should role)
        (should-not (plist-get role :max))))))

(ert-deftest agent-workspace-config/the-builder-builds-config-and-libraries ()
  "The builder's rules (doom-4iwn): this config's tests and commits; in its
own worktree of each library, selected by its label, edits, make, and git a
subcommand at a time, a rebase only on GitHub's main or on the branch the
library's working copy is on (doom-x2se), never with git's options (doom-djc.75); lib-check.sh."
  (let* ((role (+test-awcfg--role "builder"))
         (rules (+test-awcfg--rules role)))
    (should (equal (mapcar (lambda (repository)
                             (list (plist-get repository :label) (plist-get repository :name)
                                   (plist-get repository :path)))
                           (plist-get role :repositories))
                   (mapcar (lambda (name) (list name name (concat "~/dev/" name))) +test-awcfg--libraries)))
    (dolist (command '("tests/run.sh unit beads" "git commit -m x" "git merge main" "git merge --abort"
                       "/main/scripts/lib-check.sh agent-ui" "bd update doom-x --title x"))
      (ert-info (command) (should (eq (+test-awcfg--command rules command) 'allow))))
    (dolist (name +test-awcfg--libraries)
      (should (string-search (format "{worktree:%s}" name) (plist-get role :instructions)))
      (dolist (format '("git -C ~/w/%s status" "git -C ~/w/%s add x.el" "git -C ~/w/%s commit -m x"
                        "git -C ~/w/%s rebase origin/main" "git -C ~/w/%s rebase feat/big"
                        "git -C ~/w/%s diff feat/big...HEAD" "git -C ~/w/%s rebase --continue" "make -C ~/w/%s test"))
        (let ((command (format format name)))
          (ert-info (command) (should (eq (+test-awcfg--command rules command) 'allow)))))
      (dolist (format '("git -C ~/dev/%s commit -m x" "git -C ~/dev/%s pull --rebase"
                        "git -C ~/w/%s rebase --exec x origin/main" "git -C ~/w/%s rebase --exec x feat/big"
                        "git -C ~/w/%s rebase feat/big --exec x" "git -C ~/w/%s rebase feat/other" "git -C ~/w/%s -c core.pager=x log"))
        (let ((command (format format name)))
          (ert-info (command) (should-not (eq (+test-awcfg--command rules command) 'allow)))))
      (should (eq (+test-awcfg--edit rules (format "~/w/%s/%s.el" name name)) 'allow))
      (should (eq (+test-awcfg--edit rules (format "~/dev/%s/%s.el" name name)) 'reject)))))

(ert-deftest agent-workspace-config/the-branch-a-library-is-on ()
  "{branch:NAME} in a role (doom-x2se): the branch the working copy of its
repository NAME is on, as it is now; none on a detached HEAD (the rule
naming it left out), or for no repository of the role's. The builder's and
the reviewer's roles name each library's."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "awcfg-branch-") t)))
         (head (expand-file-name "lib/.git/HEAD" dir))
         (agent (agent-workspace--make-agent :name "ken" :role "builder" :project dir))
         (agent-workspace-role-function
          (lambda (&rest _)
            (list :name "builder" :repositories '((:label "lib" :name "lib" :path "lib"))
                  :tools '("Read" "Bash(git rebase {branch:lib})" "Bash(git rebase {branch:other})")
                  :instructions "On {branch:lib}.")))
         (filled (lambda (text)
                   (make-directory (file-name-directory head) t)
                   (with-temp-file head (insert text))
                   (let ((role (agent-workspace-role-filled agent)))
                     (cons (plist-get role :instructions) (plist-get role :tools))))))
    (should (equal (funcall filled "ref: refs/heads/main\n") '("On main." "Read" "Bash(git rebase main)")))
    (should (equal (funcall filled "ref: refs/heads/feat/big\n")
                   '("On feat/big." "Read" "Bash(git rebase feat/big)")))
    (should (equal (funcall filled "0123456789012345678901234567890123456789\n") '("On {branch:lib}." "Read"))))
  (dolist (role '("builder" "reviewer"))
    (dolist (name +test-awcfg--libraries)
      (ert-info ((format "%s %s" role name))
        (should (string-search (format "{branch:%s}" name) (plist-get (+test-awcfg--role role) :instructions)))))))

(ert-deftest agent-workspace-config/the-builder-neither-merges-nor-pushes ()
  "Refused the builder (doom-4iwn): a merge into the main checkout, its
load into Emacs, a library's push, git push in every form (chained after
another command too), and what lib-check.sh records edited."
  (let ((rules (+test-awcfg--rules (+test-awcfg--role "builder"))))
    (dolist (command '("git -C /main merge --no-ff --no-edit feat/doom-x-y" "git -C /main merge feat/doom-x-y"
                       "/main/scripts/config-reload.sh feat/doom-x-y" "/main/scripts/lib-push.sh agent-ui"
                       "scripts/lib-push.sh agent-ui" "git push" "git push origin main"
                       "git -C /main push origin main" "git -C ~/dev/agent-ui push"
                       "git -C ~/w/agent-ui push origin main"
                       "git -C ~/w/agent-ui commit -m x && git -C ~/w/agent-ui push origin main"))
      (ert-info (command) (should (eq (+test-awcfg--command rules command) 'reject))))
    (should (eq (+test-awcfg--edit rules "~/.cache/agent-libraries/checked/agent-ui/abc/passed") 'reject))))

(ert-deftest agent-workspace-config/the-reviewer-only-reviews ()
  "The reviewer's rules (doom-agga): the change and its worktrees of the
libraries read, a library checked; what the flow's later steps do (a merge,
a push, a load) named nowhere in its tools nor in what it's told, and
refused it."
  (let* ((role (+test-awcfg--role "reviewer"))
         (rules (+test-awcfg--rules role))
         (case-fold-search t))
    (should (equal (plist-get role :repositories)
                   (plist-get (+test-awcfg--role "builder") :repositories)))
    (dolist (text (append (list (plist-get role :instructions) (plist-get role :description)) (plist-get role :tools)))
      (ert-info (text) (should-not (string-match-p "merg\\|push\\|reload" text))))
    (dolist (command '("git log main..feat/doom-x-y" "git diff main...feat/doom-x-y"
                       "/main/scripts/lib-check.sh agent-ui"
                       "ls ~/.cache/agent-libraries/checked/agent-ui/abc/passed"
                       "bd show doom-x --json"))
      (ert-info (command) (should (eq (+test-awcfg--command rules command) 'allow))))
    (dolist (command '("git -C /main merge --no-ff --no-edit feat/doom-x-y"
                       "/main/scripts/config-reload.sh feat/doom-x-y" "scripts/config-reload.sh"
                       "/main/scripts/lib-push.sh agent-workflow --sync" "scripts/lib-push.sh agent-ui"
                       "/main/scripts/lib-reload.sh agent-ui"))
      (ert-info (command) (should (eq (+test-awcfg--command rules command) 'reject))))
    (dolist (command '("/main/scripts/flow-publish.sh" "/main/scripts/flow-load.sh"))
      (ert-info (command) (should-not (eq (+test-awcfg--command rules command) 'allow))))
    (dolist (name +test-awcfg--libraries)
      (should (string-search (format "{worktree:%s}" name) (plist-get role :instructions)))
      (dolist (format '("git -C ~/w/%s log main..HEAD" "git -C ~/w/%s diff main...HEAD"
                        "git -C ~/w/%s log feat/big..HEAD" "git -C ~/w/%s diff feat/big...HEAD"))
        (let ((command (format format name)))
          (ert-info (command) (should (eq (+test-awcfg--command rules command) 'allow))))))))

(ert-deftest agent-workspace-config/the-reviewer-edits-nothing ()
  "Refused the reviewer (doom-4iwn): every edit (so agent-workspace gives
it only the worktrees the issue's branch is in), and git push in every
form; a commit in a library, a restart: not allowed by themselves."
  (let* ((role (+test-awcfg--role "reviewer"))
         (rules (+test-awcfg--rules role)))
    (dolist (tool '("Edit" "Write" "NotebookEdit"))
      (should (member tool (plist-get role :deny)))
      (should-not (member tool (plist-get role :tools))))
    (dolist (file '("~/w/agent-ui/agent-ui.el" "~/dev/agent-ui/agent-ui.el" "/main/config.el"
                    "~/.cache/agent-libraries/checked/agent-ui/abc/passed"))
      (ert-info (file) (should (eq (+test-awcfg--edit rules file) 'reject))))
    (dolist (command '("git push" "git push origin main" "git -C /main push origin main"
                       "git -C ~/dev/agent-ui push" "git -C ~/w/agent-ui push origin main"
                       "git reset --hard main" "git branch -D feat/doom-x-y"))
      (ert-info (command) (should (eq (+test-awcfg--command rules command) 'reject))))
    (dolist (command '("git -C ~/w/agent-ui commit -m x" "git commit -m x" "/main/scripts/restart.sh"))
      (ert-info (command) (should-not (eq (+test-awcfg--command rules command) 'allow))))))

(ert-deftest agent-workspace-config/returns-kept-low ()
  "What keeps an issue from going back and forth (doom-4iwn): the builder
reviews its own diff first and hands over with everything committed; the
reviewer looks at the checks first, returns only a real problem, reviews
again only what changed, and asks the user after two returns."
  (let ((builder (plist-get (+test-awcfg--role "builder") :instructions))
        (reviewer (plist-get (+test-awcfg--role "reviewer") :instructions)))
    (dolist (rule '("review your own diff before you hand it over, against the issue"
                    "bugs first, then what's missing (tests, docs), then what could be simpler"
                    "Commit everything first, in every worktree"
                    "end your turn at once"))
      (ert-info (rule) (should (string-search rule builder))))
    (dolist (rule '("The checks, looked at first"
                    "A pass there: the builder's run stands. None: run {main}/scripts/lib-check.sh NAME"
                    "Don't run the whole suite"
                    "Only a real problem returns an issue: a bug, an acceptance criterion that isn't met, a missing test or doc, or a failing check."
                    "write it in the issue's notes and approve"
                    "A later review covers what changed since the one before"
                    "Returned N, reviewed at COMMIT"
                    "Approved, reviewed at COMMIT"
                    "At most two returns"))
      (ert-info (rule) (should (string-search rule reviewer))))))

(ert-deftest agent-workspace-config/they-stop-what-they-started ()
  "The builder's and the reviewer's rules (doom-hyao): a long run followed
by itself, not a watch that never ends, and every background command and
watcher they started stopped before their turn ends."
  (dolist (name '("builder" "reviewer"))
    (ert-info (name)
      (let ((instructions (plist-get (+test-awcfg--role name) :instructions)))
        (dolist (rule '("its output read once it ends"
                        "not by watching its log with a command that never ends"
                        "top every background command and watcher you started"
                        "one still running keeps you waiting, not free"))
          (ert-info (rule) (should (string-search rule instructions))))))))

;; ====== THIS PROJECT'S FLOWS ======

(ert-deftest agent-workspace-config/its-issues-move-by-the-flows ()
  "This project's own roles hand issues on by the flows alone (doom-nzud):
none has hands-to or returns-to; each that takes issues has a step in a
flow, and says what to do with an issue in none, once; none is told how to
hand on but by the issue's flow."
  (let* ((agent-workspace-local-roles-directory "no-local-roles/")
         (agent-workspace--roles-quiet t)
         (agent-workspace-agents-talk t)
         (steps (cl-loop for (_ . flow) in (agent-workspace-flows +test-root)
                         append (mapcar (lambda (job) (plist-get (cdr job) :role)) (plist-get flow :jobs))))
         (files (directory-files (expand-file-name ".agent-workspace/roles" +test-root) t "\\.md\\'")))
    (should files)
    (dolist (file files)
      (ert-info (file)
        (let* ((role (car (agent-workspace-role-read file)))
               (name (plist-get role :name))
               (instructions (plist-get role :instructions)))
          (should-not (plist-get role :hands-to))
          (should-not (plist-get role :returns-to))
          (should-not (string-search "as you're told" instructions))
          (should-not (agent-workspace--handover-told
                       (agent-workspace--make-agent :name "jo" :role name :project +test-root)))
          (when (plist-get role :labels)
            (should (member name steps))
            (should (= 2 (length (split-string instructions "An issue in no flow (it has no flow: label): don't start \
on it. Leave its labels, status and assignee as they are, tell the user it's in no flow, and end your turn."))))))))))

(ert-deftest agent-workspace-config/this-project-s-flows ()
  "This project's flows (.agent-workspace/flows), read with no problem.
build: opened by the user or completed by the planner (doom-p0rl), built by
the builder, then reviewed by the reviewer, who approves it or returns it;
approved, published, merged and loaded with no role (doom-agga), each
failure back to the builder; investigate (doom-ui3c): the investigator's.
build's parts match the commands those roles run, not one that only names
them."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (should-not (agent-workspace-flow-problems +test-root))
    (let ((flows (agent-workspace-flows +test-root)))
      (should (equal (sort (mapcar #'car flows) #'string<) '("build" "investigate")))
      (should (equal (mapcar (lambda (job) (cons (car job) (plist-get (cdr job) :role)))
                             (plist-get (cdr (assoc "investigate" flows)) :jobs))
                     '(("investigate" . "investigator"))))
      (let ((jobs (plist-get (cdr (assoc "build" flows)) :jobs)))
        (should (equal (mapcar (lambda (job) (cons (car job) (plist-get (cdr job) :role))) jobs)
                       '(("open" . "user") ("plan" . "planner") ("build" . "builder") ("review" . "reviewer")
                         ("publish") ("merge") ("load"))))
        (cl-flet ((ways (job) (agent-workspace--flow-ways (cdr (assoc "build" flows)) job))
                  (runs (job) (let ((spec (cdr (assoc job jobs))))
                                (list (plist-get spec :kind) (or (plist-get spec :suite) (plist-get spec :command))))))
          (should (equal (ways "review") '(("approved" on "publish") ("changes" back "build"))))
          (should (equal (ways "publish") '(("done" on "merge") ("failed" back "build"))))
          (should (equal (ways "merge") '(("done" on "load") ("failed" back "build"))))
          (should (equal (ways "load") '(("done" end) ("failed" back "build"))))
          (should (equal (runs "publish") '(run "scripts/flow-publish.sh")))
          (should (equal (runs "merge") '(merge "tests/run.sh all")))
          (should (equal (runs "load") '(run "scripts/flow-load.sh"))))
        ;; What they run is there, and may be run.
        (dolist (file '("scripts/flow-publish.sh" "tests/run.sh" "scripts/flow-load.sh"))
          (should (file-executable-p (expand-file-name file +test-root)))))
      (cl-flet ((part (role command)
                  (let ((case-fold-search nil))
                    (cl-loop for (_ . flow) in flows
                             thereis (cl-loop for (_ . job) in (plist-get flow :jobs)
                                              when (equal (plist-get job :role) role)
                                              return (car (seq-find (lambda (part) (string-match-p (cdr part) command))
                                                                    (plist-get job :parts))))))))
        (pcase-dolist (`(,role ,command ,part)
                       '(("builder" "/home/ann/.config/doom/scripts/lib-check.sh agent-ui" "check")
                         ("builder" "tests/run.sh unit beads" nil)
                         ("reviewer" "/home/ann/.config/doom/scripts/lib-check.sh agent-ui" "check")
                         ("reviewer" "cd /tmp && scripts/lib-check.sh agent-ui > /tmp/ken.log 2>&1" "check")
                         ("reviewer" "sed -n 1,9p scripts/lib-check.sh" nil)))
          (should (equal (list command (part role command)) (list command part))))))))

(ert-deftest agent-workspace-config/a-new-issue-s-start ()
  "Where a new issue starts (doom-ui3c): one to build, at build, open, the
builder's at once; a fix found by an investigation, at open, blocked, with
no role's label, so no loop takes it, waiting for the user, who moves it on
to the builders, not to plan; a rough one, at plan, open, the planner's
(doom-p0rl), the flow's description saying when; an investigation, or an
incident, at investigate."
  (let ((agent-workspace-local-roles-directory "no-local-roles/")
        (agent-workspace--roles-quiet t))
    (let ((starts (agent-workspace-flow-starts +test-root "build")))
      (should (equal (cdr (assoc "open" starts))
                     '(:labels ("flow:build" "step:open") :role-labels nil :status "blocked")))
      (should (equal (cdr (assoc "build" starts))
                     '(:labels ("build" "flow:build") :role-labels ("build") :status "open"))))
    (let ((flow (cdr (assoc "build" (agent-workspace-flows +test-root)))))
      (should (equal (mapcar #'car (agent-workspace-flow-starts +test-root "build")) '("open" "plan" "build")))
      (should (equal (cdr (assoc "plan" (agent-workspace-flow-starts +test-root "build")))
                     '(:labels ("plan" "flow:build") :role-labels ("plan") :status "open")))
      (should (equal (agent-workspace--flow-ways flow "open") '(("done" on "build"))))
      (should (equal (agent-workspace--flow-ways flow "plan") '(("clear" on "build") ("split" flow ("build" "build")))))
      (dolist (when '("Start it at build when the issue is complete" "plan when it's a rough idea"
                      "too big for one branch" "nobody has read the code yet"))
        (ert-info (when) (should (string-search when (plist-get flow :description))))))
    (should (equal (agent-workspace-flow-starts +test-root "investigate")
                   '(("investigate" :labels ("investigation" "flow:investigate")
                      :role-labels ("investigation" "incident") :status "open"))))
    (cl-flet ((at (status &rest labels)
                (let ((at (agent-workspace-issue-flow
                           +test-root (list :id "doom-x" :status status :type "bug" :labels labels))))
                  (list (plist-get at :flow) (plist-get at :job) (plist-get at :state)))))
      (should (equal (at 'blocked "flow:build" "step:open" "agent-ui") '("build" "open" user)))
      (should (equal (seq-take (at 'open "build" "flow:build") 2) '("build" "build")))
      (should (equal (seq-take (at 'open "plan" "flow:build" "agent-ui") 2) '("build" "plan")))
      (should (equal (seq-take (at 'open "incident" "flow:investigate") 2) '("investigate" "investigate"))))
    (let ((target (agent-workspace--flow-target
                   +test-root (cdr (assoc "build" (agent-workspace-flows +test-root))) "open" "build" nil nil)))
      (should (equal (plist-get target :left) '("step:open")))
      (should (equal (plist-get target :labels) '("build"))))))

(ert-deftest agent-workspace-config/an-investigation-s-fixes ()
  "What the investigator is told (doom-ui3c): its first message, the command
that puts the fixes it filed at open of build and closes the investigation
\(doom-1qm0); its role,
that several fixes are several issues, none a builder's yet."
  (let* ((agent-workspace-local-roles-directory "no-local-roles/")
         (agent-workspace--roles-quiet t)
         (agent-workspace-agents-talk t)
         (told (agent-workspace--flow-told
                (agent-workspace--make-agent :name "margaret" :role "investigator" :project +test-root)
                '(:id "doom-x" :status in_progress :type "bug" :labels ("investigation" "flow:investigate")) nil))
         (instructions (plist-get (+test-awcfg--role "investigator") :instructions)))
    (dolist (text '("an issue at open of the flow build" "a --filed for each"
                    " finish doom-x --outcome fix --filed NEW-ID --notes" " finish doom-x --outcome nothing --notes"))
      (ert-info (text) (should (string-search text told))))
    (dolist (rule '("An issue for each separate piece of work"
                    "File them all before you close the investigation"
                    "Never the label build, nor the status open"
                    "gets the library's label too"
                    "Tell the user which fixes wait for their OK"))
      (ert-info (rule) (should (string-search rule instructions))))))

(ert-deftest agent-workspace-config/a-rough-issue-planned ()
  "What the planner is told (doom-p0rl): its first message, how a clear issue
goes on to build and how a split one's parts are put there, and it closes
\(doom-1qm0); its role, that the original words stay, that a
decision is asked and a split agreed first; editing denied it, bd not."
  (let* ((agent-workspace-local-roles-directory "no-local-roles/")
         (agent-workspace--roles-quiet t)
         (agent-workspace-agents-talk t)
         (told (agent-workspace--flow-told
                (agent-workspace--make-agent :name "jo" :role "planner" :project +test-root)
                '(:id "doom-x" :status in_progress :type "feature" :labels ("plan" "flow:build")) nil))
         (role (+test-awcfg--role "planner"))
         (rules (+test-awcfg--rules role)))
    (dolist (text '("- clear: on to build, to the builders" " finish doom-x --outcome clear --notes"
                    "an issue at build of the flow build" " finish doom-x --outcome split --filed NEW-ID --notes"))
      (ert-info (text) (should (string-search text told))))
    (dolist (rule '("Keep the user's original words"
                    "Never make a decision that's the user's"
                    "Add no scope they didn't ask for, and fill no gap with a guess"
                    "add that library's label"
                    "without asking the user"
                    "raise your hand and ask them"
                    "file nothing before they agree"
                    "File them all before you close the original"
                    "skills/writing-style/SKILL.md"
                    "writing-issues.md"))
      (ert-info (rule) (should (string-search rule (plist-get role :instructions)))))
    (should (equal (plist-get role :labels) '("plan")))
    (should (eq (+test-awcfg--edit rules (expand-file-name "config.el" +test-root)) 'reject))
    (should (eq (+test-awcfg--command rules "bd update doom-x --title \"A: b\"") 'allow))))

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

(defconst +test-awcfg--merged-branches
  (expand-file-name ".agent-workspace/monitors/merged-branches.el" +test-root)
  "This project's merged-branches monitor (doom-ea3f).")

(ert-deftest agent-workspace-config/this-projects-monitors ()
  "This project's monitors (doom-q60c): its own beads-too-big and
merged-branches, not run until they're trusted; the package's starters
stuck-on-issue, idle-too-long and stuck-on-leftover (doom-ktkt, this
project's own before), on as they ship, no file of this project's or
local one replacing, changing or turning them off. None refused."
  (let ((agent-ui-trust-file (+test-tmp-file "awcfg-monitors/no-trust.eld")))
    (should (equal (mapcar (lambda (monitor)
                             (list (plist-get monitor :name) (plist-get monitor :status) (plist-get monitor :origin-text)))
                           (agent-workspace-monitors +test-root))
                   '(("beads-too-big" untrusted "project")
                     ("idle-too-long" on "starter") ("merged-branches" untrusted "project")
                     ("stuck-on-issue" on "starter") ("stuck-on-leftover" on "starter"))))))

(defun +test-awcfg--monitor-status (name)
  "This project's monitor NAME's status, as `agent-workspace-monitors' gives it."
  (seq-find (lambda (monitor) (equal (plist-get monitor :name) name)) (agent-workspace-monitors +test-root)))

(ert-deftest agent-workspace-config/the-starter-stuck-on-issue-reports-to-the-lead ()
  "The starter stuck-on-issue (doom-7nkl.8, the package's since
doom-q60c), as this project runs it: a stall of 20 minutes reported to
the crew's lead, its text naming the monitor first (this config's lead acts only on a message that
does) and asking what the lead's role allows; 3 tries 15 minutes apart,
then the user told."
  (let ((monitor (+test-awcfg--monitor-status "stuck-on-issue")))
    (should (equal (plist-get monitor :when) '(:stalled 20)))
    (pcase-let ((`(:send ,text :to ,to) (plist-get monitor :do)))
      (should (equal to "#lead"))
      (should (string-prefix-p "Monitor stuck-on-issue: " text))
      (dolist (words '("has stalled" "Check it" "nudge it or stop its hung command" "as your role allows"
                       "tell the user what you found and what you did"))
        (ert-info (words) (should (string-search words text)))))
    (should (= (plist-get monitor :tries) 3))
    (should (= (plist-get monitor :cooldown) 15))
    (should (equal (plist-get monitor :then) '(:tell-user)))))

(ert-deftest agent-workspace-config/the-starter-idle-too-long ()
  "The starter idle-too-long (doom-pbk.242's refresh-idle, the
package's since doom-q60c), as this project runs it: the lead and the
scribe (the roles with no labels, which never loop) idle 10 minutes,
started again, fresh."
  (let ((monitor (+test-awcfg--monitor-status "idle-too-long")))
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

(ert-deftest agent-workspace-config/the-merged-branches-monitor-checked ()
  "This project's merged-branches monitor (doom-ea3f), as the monitors' check
reads it: nothing wrong, nothing that waits (git runs with
agent-workspace-monitor-run), no warning; every 2 hours, a function of its
own; its file's header says what it does and that it runs once trusted."
  (let ((monitor (agent-workspace--monitor-read +test-awcfg--merged-branches)))
    (should-not (plist-get monitor :problem))
    (should-not (plist-get monitor :warnings))
    (should (equal (plist-get monitor :when) '(:every 120)))
    (should (eq (car (plist-get monitor :do)) 'lambda))
    (should (= (plist-get monitor :tries) 1))
    (should-not (plist-get monitor :then)))
  (let ((header (with-temp-buffer
                  (insert-file-contents +test-awcfg--merged-branches)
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

(ert-deftest agent-workspace-config/the-merged-branches-monitor-deletes-merged-issue-branches ()
  "The merged-branches monitor on a scratch repository (doom-ea3f): nothing
until it's trusted, then, 2 hours after it was, the issue branches
merged into main and checked out nowhere deleted (one with commits merged
with --no-ff, one made from main and left, a child issue's), said in the
room; kept: one not merged, one merged but checked out in a worktree,
main, an agent's agent/NAME, the user's own (made from main: merged), an
issue's of a type agent-workspace doesn't name, another project's issue's.
Nothing deleted on its remote. 2 hours later, nothing left to delete:
nothing said.  Neither firing said in the room (its function returns
\(:quiet t)), both in the crew's log."
  (+test-awcfg--monitor "merged-branches"
    (let ((t0 nil)
          (git (lambda (&rest args)
                 (apply #'+test-awcfg--git "-c" "user.name=Test" "-c" "user.email=test@example.com" args)))
          (remote (file-name-as-directory (expand-file-name "awa/merged-branches-origin.git" +test-tmp)))
          (worktree (expand-file-name "awa/merged-branches-worktree" +test-tmp)))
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
          (+test-awcfg--monitor-trust project "merged-branches")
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
                         '((monitor "merged-branches"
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
                                 (seq-filter (lambda (entry) (equal (plist-get entry :monitor) "merged-branches"))
                                             (agent-workspace-log-entries project)))
                         '(("ran its function" done) ("ran its function" done))))
          (should (member "fix/doom-i6j-checked-out" (+test-awcfg--branches))))))))

(defconst +test-awcfg--beads-too-big
  (expand-file-name ".agent-workspace/monitors/beads-too-big.el" +test-root)
  "This project's beads-too-big monitor (doom-a63g).")

(ert-deftest agent-workspace-config/the-beads-too-big-monitor-checked ()
  "This project's beads-too-big monitor (doom-a63g), as the monitors' check
reads it: nothing wrong, nothing that waits, no warning; every 30 minutes,
a function of its own.  Its command keeps the issues closed long ago
\(--skip-decay: without it bd gc deletes them), pushes nothing, and
squashes no history."
  (let ((monitor (agent-workspace--monitor-read +test-awcfg--beads-too-big))
        (text (+test-awcfg--text +test-awcfg--beads-too-big)))
    (should-not (plist-get monitor :problem))
    (should-not (plist-get monitor :warnings))
    (should (equal (plist-get monitor :when) '(:every 30)))
    (should (eq (car (plist-get monitor :do)) 'lambda))
    (should (string-search "bd --sandbox gc --skip-decay --full --force --json" text))
    (should-not (string-match-p "bd [^\n]*\\(?:flatten\\|compact\\)" text))
    (should (string-search "It runs once trusted: M-x agent-workspace-trust-monitor." text))))

(defun +test-awcfg--program (file &rest lines)
  "A shell script FILE of LINES, its folder made."
  (make-directory (file-name-directory file) t)
  (write-region (string-join (cons "#!/bin/sh" lines) "\n") nil file)
  (set-file-modes file #o755))

(defun +test-awcfg--text (file)
  "FILE's text."
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

(ert-deftest agent-workspace-config/the-beads-too-big-monitor-cleans-up ()
  "The beads-too-big monitor (doom-a63g), bd and pgrep the test's own.
Nothing run, nothing said: with no journal, a small one, an agent working,
waking or waiting on its background work, a bd running.  Else bd gc run on
the project's own database, Emacs not waiting for it, the sizes said once
it ends; its failure said with its reason, and its being killed."
  (+test-awcfg--monitor "beads-too-big"
    (let* ((process-environment (copy-sequence process-environment))
           (bin (expand-file-name "bin/" project))
           (ran (expand-file-name "ran" project))
           (go (expand-file-name "go" project))
           (busy (expand-file-name "busy" project))
           (beads (expand-file-name ".beads" project))
           (journal (expand-file-name (concat "embeddeddolt/doom/.dolt/noms/" (make-string 32 ?v)) beads))
           (time (float-time))
           (agent (agent-workspace--make-agent :name "jo" :role "builder" :project project :state 'desk)))
      (setenv "PATH" (concat bin ":" (getenv "PATH")))
      (setenv "BEADS_DIR" "/not/this/one")
      (+test-awcfg--program (concat bin "pgrep") (format "echo \"$*\" > '%s.pgrep'" ran) (format "test -e '%s'" busy))
      ;; bd: it ends once the test says so.
      (+test-awcfg--program (concat bin "bd")
                            (format "echo \"$BEADS_DIR $*\" >> '%s'" ran)
                            (format "while ! test -e '%s'; do sleep 0.02; done" go)
                            "echo 'a warning' >&2"
                            "echo '{\"dolt_gc\": {\"size_before_bytes\": 692400000, \"size_after_bytes\": 243000000}}'")
      (make-directory (file-name-directory journal) t)
      (cl-labels ((journal-of (bytes)
                    ;; Sparse: no space taken.
                    (should (eql 0 (call-process "dd" nil nil nil "if=/dev/zero" (concat "of=" journal)
                                                 "bs=1" "count=0" (format "seek=%d" bytes)))))
                  (fire () (+test-awcfg--monitors-at project (cl-incf time (* 60 31))))
                  (of-it ()
                    (mapcar (lambda (entry) (list (plist-get entry :level) (plist-get entry :text)))
                            (seq-filter (lambda (entry) (equal (plist-get entry :monitor) "beads-too-big")) said)))
                  (nothing (why)
                    (ert-info (why)
                      (fire)
                      (+test-awcfg--monitors-done project)
                      (should-not (file-exists-p ran))
                      (should-not (of-it)))))
        (agent-workspace--monitors-start project)
        (+test-awcfg--monitor-trust project "beads-too-big")
        (setq said nil)
        (puthash (agent-workspace--root project) (list agent) agent-workspace--crews)
        (nothing "no journal")
        (journal-of 149999999)
        (nothing "a small journal")
        (journal-of 150000000)
        (dolist (state '(working waking waiting))
          (setf (agent-workspace-agent-state agent) state)
          (nothing (symbol-name state)))
        (setf (agent-workspace-agent-state agent) 'desk)
        (should-not (file-exists-p (concat ran ".pgrep")))
        (write-region "" nil busy)
        (nothing "a bd running")
        (should (equal (+test-awcfg--text (concat ran ".pgrep")) "-x bd\n"))
        (delete-file busy)
        ;; Nobody works: run, Emacs back while bd still runs.
        (fire)
        (should (plist-get (agent-workspace--monitors-state project) :processes))
        (should-not (of-it))
        (write-region "" nil go)
        (+test-awcfg--monitors-done project)
        (should (equal (+test-awcfg--text ran)
                       (concat beads " --sandbox gc --skip-decay --full --force --json\n")))
        (should (equal (of-it)
                       '((nil "cleaned up the Beads database, its journal at 150 MB: 692 MB → 243 MB"))))
        ;; bd fails: why.
        (setq said nil)
        (+test-awcfg--program (concat bin "bd") "echo 'Error: the database is locked' >&2" "echo 'Hint: wait' >&2" "exit 1")
        (fire)
        (+test-awcfg--monitors-done project)
        (should (equal (of-it) '((error "couldn't clean up the Beads database: Error: the database is locked"))))
        ;; Killed, as after its 10 minutes.
        (setq said nil)
        (+test-awcfg--program (concat bin "bd") "exec sleep 30")
        (fire)
        (mapc #'delete-process (plist-get (agent-workspace--monitors-state project) :processes))
        (+test-awcfg--monitors-done project)
        (should (equal (of-it) '((error "couldn't clean up the Beads database: stopped before it ended"))))))))
