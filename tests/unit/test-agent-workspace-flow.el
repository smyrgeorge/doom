;;; tests/unit/test-agent-workspace-flow.el -*- lexical-binding: t; -*-
;; This project's flow build (.agent-workspace/flows/build.yml), what comes
;; once the reviewer approved (doom-agga): the file as it is, followed by
;; agent-workspace's coordinator in a throwaway project, with the real bd,
;; git and Agent workflow's merge, and no agent. The three commands it names
;; are stand-ins there, each writing its step, issue and branch down:
;; scripts/flow-publish.sh and scripts/flow-load.sh (their own tests:
;; test-lib-scripts.el, test-config-reload-script.el) and tests/run.sh, the
;; suite. A change of this config, of a library alone, of both; a step
;; failing, its issue back to the builders with why. Several at once, by
;; what this project's crew.json says the tests read: which steps run beside
;; which, a stand-in held meanwhile, and what one that waits waits for.
;; Several that wait together, published and merged as one.
;; run.sh: split 3

(load (expand-file-name "beads-autoloads" (file-name-directory (locate-library "beads"))) nil t)
(+test-load "config/emacs" "config/tiling" "config/banner" "config/beads"
            "config/agent-shell" "config/agent-ui" "config/agent-workflow" "config/agent-workspace")
(require 'agent-workspace-parts)
(require 'agent-workflow-parts)
(require 'agent-ui-dashboards)

(defun +test-awflow--run (program &rest args)
  "PROGRAM's output with ARGS in `default-directory' (an error if it failed)."
  (with-temp-buffer
    (unless (eql 0 (apply #'call-process program nil t nil args))
      (error "%s %S: %s" program args (buffer-string)))
    (string-trim (buffer-string))))

(defun +test-awflow--write (file text &optional executable)
  "FILE, in `default-directory', with TEXT."
  (make-directory (file-name-directory (expand-file-name file)) t)
  (write-region text nil file nil 'silent)
  (when executable (set-file-modes file #o755)))

(defun +test-awflow--repository (dir)
  "DIR a git repository on main with a commit."
  (make-directory dir t)
  (let ((default-directory (file-name-as-directory dir)))
    (+test-awflow--run "git" "init" "-q" "-b" "main")
    (+test-git-user)
    (+test-awflow--write "README" "hello\n")
    (+test-awflow--run "git" "add" "-A")
    (+test-awflow--run "git" "commit" "-q" "-m" "First")))

(defun +test-awflow--branch (dir branch file text)
  "BRANCH of the repository DIR, from main, with FILE changed to TEXT."
  (let ((default-directory (file-name-as-directory dir)))
    (+test-awflow--run "git" "checkout" "-q" "-b" branch)
    (+test-awflow--write file text)
    (+test-awflow--run "git" "add" "-A")
    (+test-awflow--run "git" "commit" "-q" "-m" (concat "Change " file))
    (+test-awflow--run "git" "checkout" "-q" "main")))

(defun +test-awflow--stand-in (name)
  "A stand-in for the command NAME: it writes its step, issue and branch down
\(of several issues, their ids and branches, a + between; and the README it
sees), then waits while told to (NAME.ISSUE.waits), and fails when told
to (NAME.fails)."
  (format "#!/bin/sh
case $AGENT_WORKSPACE_BATCH in *'
'*)
  AGENT_WORKSPACE_ISSUE=$(printf '%%s\\n' \"$AGENT_WORKSPACE_BATCH\" | cut -d' ' -f1 | paste -sd+ -)
  AGENT_WORKSPACE_BRANCH=$(printf '%%s\\n' \"$AGENT_WORKSPACE_BATCH\" | cut -d' ' -f2 | paste -sd+ -) ;;
esac
echo \"%s ${AGENT_WORKSPACE_ISSUE:--} ${AGENT_WORKSPACE_BRANCH:--} $(cat README)\" >>\"$FLOW_TEST/log\"
while [ -e \"$FLOW_TEST/%s.${AGENT_WORKSPACE_ISSUE:--}.waits\" ]; do sleep 0.05; done
[ ! -e \"$FLOW_TEST/%s.fails\" ] || { echo \"%s says no\"; exit 1; }
" name name name name))

(defmacro +test-awflow (&rest body)
  "BODY in a throwaway project, `project', with this project's flows and
roles, its committed crew.json, the libraries' working copies in `libs', a
builder in its crew, and what's written down in `out'."
  (declare (indent 0))
  `(progn
     (unless (executable-find "bd") (ert-skip "No bd (scripts/tools.sh installs it)"))
     (+test-with-reset
       (let* ((base (file-name-as-directory (file-truename (make-temp-file (+test-tmp-file "awflow-") t))))
              (project (concat base "config/"))
              (libs (concat base "dev/"))
              (out (concat base "out/"))
              (default-directory project)
              (process-environment (append (list (concat "FLOW_TEST=" (directory-file-name out)) "BD_ACTOR=Tester")
                                           process-environment))
              (agent-ui-trust-file (concat base "trusted.eld"))
              (agent-workspace-local-roles-directory "no-local-roles/")
              (agent-workspace--roles-quiet t)
              (agent-workspace--crews (make-hash-table :test #'equal))
              (agent-workspace--steps (make-hash-table :test #'equal))
              (agent-workspace--crew-settings (make-hash-table :test #'equal))
              (agent-workspace--crew-project-settings (make-hash-table :test #'equal))
              (agent-workspace--questions nil)
              (agent-workspace-question-functions nil))
         (make-directory project t)
         (make-directory out t)
         (dolist (name '("agent-ui" "agent-workflow" "agent-workspace" "agent-workspace-remote"))
           (+test-awflow--repository (concat libs name)))
         (+test-bd-init "--quiet" "--prefix" "t")
         (+test-awflow--run "git" "checkout" "-q" "-B" "main")
         (+test-git-user)
         (copy-directory (expand-file-name ".agent-workspace/flows" +test-root) ".agent-workspace/flows" nil t t)
         (copy-file (expand-file-name ".agent-workspace/crew.json" +test-root) ".agent-workspace/crew.json")
         ;; The roles' libraries: the throwaway ones.
         (dolist (file (directory-files (expand-file-name ".agent-workspace/roles" +test-root) t "\\.md\\'"))
           (+test-awflow--write (concat ".agent-workspace/roles/" (file-name-nondirectory file))
                                (string-replace "~/dev/" libs (with-temp-buffer (insert-file-contents file)
                                                                                (buffer-string)))))
         (+test-awflow--write "README" "hello\n")
         (dolist (script '(("scripts/flow-publish.sh" . "publish") ("tests/run.sh" . "suite") ("scripts/flow-load.sh" . "load")))
           (+test-awflow--write (car script) (+test-awflow--stand-in (cdr script)) t))
         (+test-awflow--run "git" "add" "-A")
         (+test-awflow--run "git" "commit" "-q" "-m" "First")
         ;; The user's yes to what the flow's file runs.
         (agent-ui-dashboard-trust (expand-file-name ".agent-workspace/flows/build.yml"))
         (puthash project
                  (list (agent-workspace--make-agent :name "ken" :role "builder" :project project :state 'desk))
                  agent-workspace--crews)
         (cl-letf (((symbol-function 'agent-workspace-live-p) (lambda (_) t))
                   ((symbol-function 'agent-workspace--changed) #'ignore))
           (unwind-protect (progn ,@body)
             (agent-workspace--steps-closing-h project)))))))

(defun +test-awflow--approved (title &rest labels)
  "An issue TITLE with LABELS, just approved: at publish. Its id."
  (+test-awflow--run "bd" "create" "--silent" "--type" "feature" "--title" title
                     "--labels" (string-join (append '("flow:build" "step:publish") labels) ",")))

(defun +test-awflow--issue (id)
  "Issue ID now, bd's."
  (car (json-parse-string (+test-awflow--run "bd" "show" id "--json") :object-type 'alist :array-type 'list)))

;; What the coordinator does is read in Emacs, never asked of bd in a wait: a
;; bd show each time round kept Emacs waiting, and took the CPU and the
;; database from the coordinator's own bd. On a busy machine its steps took
;; twice as long, and a minute wasn't enough (doom-h81e).
(defun +test-awflow--settled-p (project &rest ids)
  "Non-nil if the coordinator does nothing in PROJECT, and will do nothing
by itself: no look under way or to come, and no step but those of IDS."
  (not (or (agent-workspace--steps-get project :look)
           (agent-workspace--steps-get project :timer)
           (seq-remove (lambda (work) (member (plist-get work :id) ids)) (agent-workspace--steps-get project :works)))))

(defun +test-awflow--went (project id)
  "The coordinator's steps in PROJECT done, till issue ID is closed, or at a
role's step again, or the user is asked: its status, its assignee and its
labels."
  (agent-workspace--steps-soon project)
  (should (+test-wait-for (lambda () (+test-awflow--settled-p project)) 90))
  (should-not (mapcar (lambda (question) (plist-get question :text)) (agent-workspace-questions project)))
  (let ((issue (+test-awflow--issue id)))
    (list (alist-get 'status issue) (or (alist-get 'assignee issue) "")
          (sort (copy-sequence (alist-get 'labels issue)) #'string<))))

(defun +test-awflow--log (out)
  "What the commands wrote down in OUT, a line each."
  (when (file-exists-p (concat out "log"))
    (with-temp-buffer
      (insert-file-contents (concat out "log"))
      (split-string (buffer-string) "\n" t))))

(ert-deftest agent-workspace-flow/a-change-of-this-config ()
  "Approved, changing this config alone: published (nothing to), merged once
the suite passes on the merge, loaded after it, closed; no agent."
  (+test-awflow
    (let* ((id (+test-awflow--approved "Louder bell"))
           (branch (format "feat/%s-louder-bell" id)))
      (+test-awflow--branch project branch "README" "ding\n")
      (should (equal (car (+test-awflow--went project id)) "closed"))
      (should (equal (+test-awflow--log out)
                     (list (format "publish %s %s hello" id branch)
                           ;; On the merge, before main has it.
                           "suite - - ding"
                           (format "load %s %s ding" id branch))))
      (should (string-search branch (+test-awflow--run "git" "log" "-1" "--merges" "--format=%s" "main"))))))

(ert-deftest agent-workspace-flow/a-change-of-a-library-alone ()
  "Approved, changing a library alone: published by its branch there, with
nothing to merge (no suite run), closed; no agent."
  (+test-awflow
    (let* ((id (+test-awflow--approved "Round corners" "agent-ui"))
           (branch (format "feat/%s-round-corners" id)))
      (+test-awflow--branch (concat libs "agent-ui") branch "README" "round\n")
      (should (equal (car (+test-awflow--went project id)) "closed"))
      (should (equal (+test-awflow--log out)
                     (list (format "publish %s %s hello" id branch) (format "load %s %s hello" id branch))))
      (should (equal (+test-awflow--run "git" "log" "--format=%s" "--merges" "main") "")))))

(ert-deftest agent-workspace-flow/a-step-that-fails ()
  "A change of both, each step failing in turn: back at build, open and
nobody's, the library's label kept, why in its notes, and nothing after it
done; the library is published before the merge is tried."
  (+test-awflow
    (let* ((id (+test-awflow--approved "Both" "agent-ui"))
           (branch (format "feat/%s-both" id))
           (steps '("publish" "suite" "load")))
      (+test-awflow--branch (concat libs "agent-ui") branch "README" "round\n")
      (+test-awflow--branch project branch "README" "ding\n")
      (dolist (step steps)
        (ert-info (step)
          (dolist (file (directory-files out t "\\.fails\\'\\|\\`log\\'")) (delete-file file))
          (+test-awflow--write (format "%s%s.fails" out step) "")
          (should (equal (+test-awflow--went project id) '("open" "" ("agent-ui" "build" "flow:build"))))
          (should (equal (mapcar (lambda (line) (car (split-string line))) (+test-awflow--log out))
                         (seq-take steps (1+ (seq-position steps step)))))
          (should (string-search (concat step " says no") (alist-get 'notes (+test-awflow--issue id))))
          ;; Merged only once the suite passed.
          (should (equal (string-empty-p (+test-awflow--run "git" "log" "--format=%s" "--merges" "main"))
                         (not (equal step "load"))))
          ;; Built and approved again.
          (+test-awflow--run "bd" "update" id "--remove-label" "build" "--add-label" "step:publish")))
      ;; Mended: what's merged already passes, with no suite.
      (dolist (file (directory-files out t "\\.fails\\'\\|\\`log\\'")) (delete-file file))
      (should (equal (car (+test-awflow--went project id)) "closed"))
      (should (equal (mapcar (lambda (line) (car (split-string line))) (+test-awflow--log out)) '("publish" "load"))))))

;; ====== SEVERAL AT ONCE ======

(defun +test-awflow--change (repository title &rest labels)
  "An approved issue TITLE with LABELS, its branch in REPOSITORY changing its
README (nil: it has none). Its id."
  (let ((id (apply #'+test-awflow--approved title labels)))
    (when repository
      (+test-awflow--branch repository (format "feat/%s-%s" id (downcase title)) "README" (concat title "\n")))
    id))

(defun +test-awflow--hold (out step id)
  "ID's command at STEP waits, once started, till `+test-awflow--go'."
  (write-region "" nil (format "%s%s.%s.waits" out step id) nil 'silent))

(defun +test-awflow--go (out step id)
  "ID's command at STEP goes on."
  (delete-file (format "%s%s.%s.waits" out step id)))

(defun +test-awflow--started (out step)
  "The issues whose command at STEP started, sorted, as written down in OUT."
  (sort (cl-loop for line in (+test-awflow--log out)
                 for (name id) = (split-string line)
                 when (equal name step) collect id)
        #'string<))

(defun +test-awflow--closed-p (id)
  "Non-nil if issue ID is closed."
  (equal (alist-get 'status (+test-awflow--issue id)) "closed"))

(defun +test-awflow--waits (project)
  "What the flow's pane says PROJECT's issues wait for: (ID STEP AFTER) each."
  (cl-flet ((issues (command)
              (mapcar #'agent-workspace--issue
                      (json-parse-string (+test-awflow--run "bd" command "--json") :object-type 'alist :array-type 'list))))
    (cl-letf (((symbol-function 'agent-workspace-issues-data)
               (lambda (_) (list :doing (issues "list") :ready (issues "ready")))))
      (mapcar (lambda (wait) (list (plist-get (plist-get wait :issue) :id) (plist-get wait :job) (plist-get wait :after)))
              (agent-workspace-steps-waiting project)))))

(defun +test-awflow--until (what test)
  "Wait for TEST to be non-nil; WHAT it is."
  (ert-info (what) (should (+test-wait-for test 60))))

(ert-deftest agent-workspace-flow/publishes-of-unrelated-libraries-at-once ()
  "agent-workflow's publish and agent-workspace's go at once. A second of
agent-workflow waits for the first, agent-workspace-remote's for
agent-workspace's, which it's built on, each said. An issue with no change
passes every step beside them."
  (+test-awflow
    (let* ((flow (+test-awflow--change (concat libs "agent-workflow") "Flow" "agent-workflow"))
           (space (+test-awflow--change (concat libs "agent-workspace") "Space" "agent-workspace")))
      (dolist (id (list flow space)) (+test-awflow--hold out "publish" id))
      (agent-workspace--steps-soon project)
      (+test-awflow--until "both publish"
                           (lambda () (equal (+test-awflow--started out "publish") (sort (list flow space) #'string<))))
      (let ((again (+test-awflow--change (concat libs "agent-workflow") "Again" "agent-workflow"))
            (remote (+test-awflow--change (concat libs "agent-workspace-remote") "Remote" "agent-workspace-remote"))
            (none (+test-awflow--change nil "None")))
        (agent-workspace--steps-soon project)
        (+test-awflow--until "nothing to do" (lambda () (+test-awflow--settled-p project flow space)))
        (should (+test-awflow--closed-p none))
        (let ((waits (+test-awflow--waits project)))
          (should (equal (assoc again waits) (list again "publish" (list flow))))
          (should (equal (assoc remote waits) (list remote "publish" (list space)))))
        (should (equal (+test-awflow--started out "publish") (sort (list flow space none) #'string<)))
        (+test-awflow--go out "publish" space)
        (+test-awflow--until "agent-workspace-remote after agent-workspace"
                             (lambda () (+test-awflow--settled-p project flow)))
        (should (+test-awflow--closed-p remote))
        (should-not (member again (+test-awflow--started out "publish")))
        (+test-awflow--go out "publish" flow)
        (should (equal (car (+test-awflow--went project again)) "closed"))
        (dolist (id (list flow space)) (should (+test-awflow--closed-p id)))))))

(ert-deftest agent-workspace-flow/no-library-changes-under-a-merge-s-suite ()
  "A merge's suite going: a library's publish waits for it, said, and an
issue with nothing to merge passes its merge. The suite passed, the
library is published."
  (+test-awflow
    (let ((merge (+test-awflow--change project "Merge")))
      ;; The suite isn't told its issue.
      (+test-awflow--hold out "suite" "-")
      (agent-workspace--steps-soon project)
      (+test-awflow--until "the suite" (lambda () (+test-awflow--started out "suite")))
      (let ((panel (+test-awflow--change (concat libs "agent-ui") "Corners" "agent-ui"))
            (none (+test-awflow--change nil "None")))
        (agent-workspace--steps-soon project)
        ;; It would load a checkout that the merge is about to change.
        (+test-awflow--until "nothing to merge" (lambda () (+test-awflow--settled-p project merge)))
        (let ((waits (+test-awflow--waits project)))
          (should (equal (assoc none waits) (list none "load" (list merge))))
          (should (equal (assoc panel waits) (list panel "publish" (list merge)))))
        (should-not (member panel (+test-awflow--started out "publish")))
        (+test-awflow--go out "suite" "-")
        (should (equal (car (+test-awflow--went project panel)) "closed"))
        (dolist (id (list merge none)) (should (+test-awflow--closed-p id)))))))

(ert-deftest agent-workspace-flow/several-go-together ()
  "Two issues of a library, approved while it's published for another: one
publish for both. Two of this config: one suite on both, a merge and a load
each. All closed."
  (+test-awflow
    (let ((first (+test-awflow--change (concat libs "agent-ui") "First" "agent-ui")))
      (+test-awflow--hold out "publish" first)
      (agent-workspace--steps-soon project)
      (+test-awflow--until "the first's" (lambda () (+test-awflow--started out "publish")))
      (let ((library (list (+test-awflow--change (concat libs "agent-ui") "Second" "agent-ui")
                           (+test-awflow--change (concat libs "agent-ui") "Third" "agent-ui"))))
        (+test-awflow--go out "publish" first)
        (+test-awflow--went project (car library))
        (dolist (id (cons first library)) (should (+test-awflow--closed-p id)))
        (should (equal (length (+test-awflow--started out "publish")) 2))
        (should (equal (sort (split-string (car (remove first (+test-awflow--started out "publish"))) "+") #'string<)
                       (sort (copy-sequence library) #'string<))))
      (delete-file (concat out "log"))
      ;; Past publish already: they wait at merge together.
      (let ((ids (mapcar (lambda (title)
                           (let ((id (+test-awflow--run "bd" "create" "--silent" "--type" "feature" "--title" title
                                                        "--labels" "flow:build,step:merge")))
                             (+test-awflow--branch project (format "feat/%s-%s" id (downcase title)) title "x\n")
                             id))
                         '("Bell" "Horn"))))
        (+test-awflow--went project (car ids))
        (dolist (id ids) (should (+test-awflow--closed-p id)))
        (should (equal (length (+test-awflow--started out "suite")) 1))
        (should (equal (+test-awflow--started out "load") (sort (copy-sequence ids) #'string<)))
        (should (length= (split-string (+test-awflow--run "git" "log" "--format=%h" "--merges" "main") "\n" t) 2))
        (dolist (file '("Bell" "Horn")) (should (file-exists-p (concat project file))))))))
