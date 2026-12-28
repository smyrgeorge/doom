;;; tests/unit/test-agent-workspace-flow.el -*- lexical-binding: t; -*-
;; This project's flow build (.agent-workspace/flows/build.yml), what comes
;; once the reviewer approved (doom-agga): the file as it is, followed by
;; agent-workspace's coordinator in a throwaway project, with the real bd,
;; git and Agent workflow's merge, and no agent. The three commands it names
;; are stand-ins there, each writing its step, issue and branch down:
;; scripts/flow-publish.sh and scripts/flow-load.sh (their own tests:
;; test-lib-scripts.el, test-config-reload-script.el) and tests/run.sh, the
;; suite. A change of this config, of a library alone, of both; a step
;; failing, its issue back to the builders with why.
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
\(and the README it sees), and fails when told to (NAME.fails)."
  (format "#!/bin/sh
echo \"%s ${AGENT_WORKSPACE_ISSUE:--} ${AGENT_WORKSPACE_BRANCH:--} $(cat README)\" >>\"$FLOW_TEST/log\"
[ ! -e \"$FLOW_TEST/%s.fails\" ] || { echo \"%s says no\"; exit 1; }
" name name name))

(defmacro +test-awflow (&rest body)
  "BODY in a throwaway project, `project', with this project's flows and
roles, the libraries' working copies in `libs' (agent-ui alone there), a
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
              (agent-workspace--questions nil)
              (agent-workspace-question-functions nil))
         (make-directory project t)
         (make-directory out t)
         (+test-awflow--repository (concat libs "agent-ui"))
         (+test-bd-init "--quiet" "--prefix" "t")
         (+test-awflow--run "git" "checkout" "-q" "-B" "main")
         (+test-git-user)
         (copy-directory (expand-file-name ".agent-workspace/flows" +test-root) ".agent-workspace/flows" nil t t)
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

(defun +test-awflow--went (project id)
  "The coordinator's steps in PROJECT done, till issue ID is closed, or at a
role's step again, or the user is asked: its status, its assignee and its
labels."
  (agent-workspace--steps-soon project)
  (should (+test-wait-for
           ;; Not looking for steps, doing none, and no look to come.
           (lambda () (not (seq-some (lambda (key) (agent-workspace--steps-get project key)) '(:look :works :timer))))
           90))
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
