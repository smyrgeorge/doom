;;; tests/unit/test-agent-workflow-config.el -*- lexical-binding: t; -*-
;; config/agent-workflow.el: this config's layer over the agent-workflow
;; package (its own tests are the package's, ~/dev/agent-workflow/tests):
;; where its files go, what a session is told (through config/agent-shell/
;; context.el), an agent other than Claude Code's rules answered by
;; config/agent-shell/permissions.el, the issue picker drawn as the issue
;; list (config/beads/look.el), runs beside the agent workspace's crew (but
;; not on an issue its agent holds), the runs' list's keys, the package's
;; mode on; and this config's
;; own workflows (.agent-workflow/: github, leaks, publish, screenshots),
;; their scripts.
;; Beads, its issue tracker: test-agent-workflow-beads.el.

(load (expand-file-name "beads-autoloads" (file-name-directory (locate-library "beads"))) nil t)
(+test-load "config/emacs" "config/tiling" "config/banner" "config/beads"
            "config/agent-shell" "config/agent-ui" "config/agent-workflow")
(require 'agent-workflow-parts)
(require 'beads-faces)
(require 'doom-themes)                  ; doom-blend
(require 'nerd-icons)                   ; the types' icons
;; The picker's crm, loaded before a test stands in for its reading (loaded
;; by the picker inside, it would replace the stand-in).
(require 'crm)

;; ====== ON, AND WHERE ======

(ert-deftest agent-workflow-config/the-package-on ()
  (should (featurep 'agent-workflow))
  (should agent-workflow-mode)
  ;; Its own command, skills and starters: the package's.
  (should (file-executable-p agent-workflow-command))
  (should (file-exists-p agent-workflow-skill))
  (should (file-exists-p agent-workflow-step-skill))
  (should (file-directory-p (expand-file-name "workflows" agent-workflow-starters-directory)))
  ;; cmd/agent-workflow runs it.
  (should (file-executable-p (expand-file-name "cmd/agent-workflow" +test-root))))

(ert-deftest agent-workflow-config/where-its-files-go ()
  (should (equal agent-workflow-projects-file (expand-file-name "agent-workflow-projects.eld" doom-data-dir)))
  ;; Its trust: Agent UI's (config/agent-ui.el).
  (should (equal agent-ui-trust-file (expand-file-name "agent-ui/trusted-dashboards.eld" doom-data-dir))))

;; ====== WHAT THE AGENT IS TOLD ======

(ert-deftest agent-workflow-config/told-through-this-config ()
  "What a session is told: this config's (`+my/agent-shell-context-functions'),
not the package's own system prompt; an agent of the pool's job only once
the pool is loaded, every session where the skill is."
  (should-not agent-workflow-system-prompt)
  (should (memq #'+my/agent-workflow-agent-context +my/agent-shell-context-functions))
  (should (memq #'agent-workflow-skill-context +my/agent-shell-context-functions))
  ;; No agent of the pool starting: nothing.
  (should-not (+my/agent-workflow-agent-context)))

(ert-deftest agent-workflow-config/another-kind-s-rules ()
  "An agent other than Claude Code: its rules (`agent-workflow--rules') its
session's, answered by this config's permissions: done allowed, a denied
command, an edit of .agent-workflow/ refused, there or in the main
checkout; its own files not decided here."
  (should (eq agent-workflow-session-rules-function #'+my/agent-shell-session-rules))
  (let* ((project (file-name-as-directory (+test-tmp-file "awfc-rules/project/")))
         (dir (file-name-as-directory (+test-tmp-file "awfc-rules/worktree/")))
         (rules (agent-workflow--rules '(:tools ("Read") :deny ("Bash(git push:*)")) project))
         (verdict (lambda (kind &rest more)
                    (+my/agent-shell-permission-by-rules
                     rules (append (list (cons :kind kind))
                                   (cl-loop for (key value) on more by #'cddr collect (cons key value)))
                     dir))))
    (with-temp-buffer
      (+my/agent-shell-session-rules rules)
      (should (equal +my/agent-shell-permission-rules rules)))
    (should (eq (funcall verdict "execute" :raw-input `((command . ,(concat agent-workflow-command " done approved \"ok\""))))
                'allow))
    (should (eq (funcall verdict "execute" :raw-input '((command . "git push origin"))) 'reject))
    (should (eq (funcall verdict "read") 'allow))
    (should (eq (funcall verdict "edit" :raw-input `((file_path . ,(expand-file-name ".agent-workflow/workflows/x.yml" dir))))
                'reject))
    (should (eq (funcall verdict "edit" :raw-input `((file_path . ,(expand-file-name ".agent-workflow/scripts/a.sh" project))))
                'reject))
    (should-not (funcall verdict "edit" :raw-input `((file_path . ,(expand-file-name "src/a.el" dir)))))))

;; ====== THE AGENT WORKSPACE ======

(ert-deftest agent-workflow-config/runs-beside-a-crew ()
  "A project whose crew runs: its runs run (the project isn't busy), but
none on an issue one of its agents holds, saying whose."
  (should (memq #'+my/agent-workflow-crew-holds agent-workflow-issue-busy-functions))
  (should-not (memq '+my/agent-workflow-crew-running agent-workflow-project-busy-functions))
  (let ((project (file-name-as-directory (+test-tmp-file "awfc-crew/shop/")))
        (ada (list :name "ada" :issue "shop-1")))
    (cl-letf (((symbol-function 'agent-workspace-agents) (lambda (&optional _) (list ada)))
              ((symbol-function 'agent-workspace-agent-issue) (lambda (agent) (plist-get agent :issue)))
              ((symbol-function 'agent-workspace-agent-name) (lambda (agent) (plist-get agent :name))))
      (provide 'agent-workspace-core)
      (should-not (agent-workflow-project-busy project))
      (should (equal (agent-workflow-issue-busy project "shop-1")
                     "shop-1 is ada's, in the agent-workspace crew of shop: a run would work on it too"))
      (should-not (agent-workflow-issue-busy project "shop-2")))))

;; ====== THE ISSUE PICKER ======

(defun +test-awfc--issue (id title type &rest more)
  "A stand-in open issue ID, as the Beads tracker lists it: a plist, :data
its bd JSON (MORE: bd's other keys, status, priority, labels..., as a
plist)."
  (let ((data (append `((id . ,id) (title . ,title) (issue_type . ,type))
                      (let (alist)
                        (while more
                          (push (cons (intern (substring (symbol-name (pop more)) 1)) (pop more)) alist))
                        (nreverse alist)))))
    (list :id id :title title :type type :status (alist-get 'status data) :labels (alist-get 'labels data)
          :data data)))

(defconst +test-awfc--issues
  (list (+test-awfc--issue "demo-1" "Parser rewrite" "epic" :status "open" :priority 1 :labels '("parser"))
        (+test-awfc--issue "demo-2" "Examples: the screenshots taken again, each as it looks today" "chore"
                           :status "open" :priority 3 :labels '("workflow:quick"))
        (+test-awfc--issue "demo-3" "Crash on an empty file" "bug" :status "in_progress" :priority 0)
        (+test-awfc--issue "demo-4" "Release 2.0" "task" :status "open" :priority 2
                           :dependencies '(((type . "blocks") (depends_on_id . "demo-3")))))
  "Open issues: a title with a comma, an epic, one blocked by another.")

(defun +test-awfc--affixes ()
  "Each candidate's (NAME PREFIX SUFFIX), as the picker draws them, in its order."
  (let ((seen nil)
        (agent-workflow-trackers
         (list (list :detect #'always :issues (lambda (_) +test-awfc--issues)
                     :children (lambda (_ id) (and (equal id "demo-1") '("demo-11" "demo-12")))))))
    (cl-letf (((symbol-function 'completing-read-multiple)
               (lambda (_prompt table &rest _)
                 (let* ((names (all-completions "" table))
                        (metadata (completion-metadata "" table nil)))
                   (setq seen (funcall (completion-metadata-get metadata 'affixation-function) names))
                   (list (car names))))))
      (agent-workflow--read-issues "/tmp/"))
    seen))

(defun +test-awfc--faces (string)
  "The faces in STRING, flattened (inherited ones too, as given)."
  (let (faces)
    (dotimes (i (length string))
      (let ((face (get-text-property i 'face string)))
        (dolist (face (if (and (listp face) (not (keywordp (car face)))) face (list face)))
          (when face (push face faces)))))
    faces))

(ert-deftest agent-workflow-config/picked-as-the-issue-list-draws-them ()
  "Each issue as the list draws it: its status (blocked by an open issue:
⊘1), its priority (P0 a badge), its type's icon before its id and title;
its labels as tags after, an epic said; in bd's order (config/agent-workflow/beads.el)."
  (should (eq agent-workflow-issue-affixes-function #'+my/agent-workflow-issue-affixes))
  (let ((rows (+test-awfc--affixes)))
    (should (equal (mapcar #'car rows)
                   '("demo-1  Parser rewrite"
                     "demo-2  Examples: the screenshots taken again, each as it looks today"
                     "demo-3  Crash on an empty file"
                     "demo-4  Release 2.0")))
    (pcase-let ((`(,_ ,prefix ,suffix) (nth 0 rows)))
      (should (string-match-p "\\`○  P1 " (substring-no-properties prefix)))
      (should (string-match-p "(epic: its issues)" suffix))
      (should (string-match-p " parser \\'" suffix))
      (should (+test-awfc--faces suffix)))
    (pcase-let ((`(,_ ,prefix ,suffix) (nth 1 rows)))
      (should (string-match-p "\\`○  P3 " (substring-no-properties prefix)))
      (should (memq 'shadow (+test-awfc--faces prefix)))
      (should (string-match-p " workflow:quick \\'" suffix)))
    (pcase-let ((`(,_ ,prefix ,suffix) (nth 2 rows)))
      (should (string-match-p "\\`◔  P0 " (substring-no-properties prefix)))
      (should (memq 'beads-status-in-progress (+test-awfc--faces prefix)))
      (should (equal suffix "")))
    (pcase-let ((`(,_ ,prefix ,_) (nth 3 rows)))
      (should (string-match-p "\\`⊘1 P2 " (substring-no-properties prefix)))
      (should (memq 'beads-status-blocked (+test-awfc--faces prefix))))))

(ert-deftest agent-workflow-config/picked-without-the-issue-list ()
  "config/beads/look.el not loaded: the package's own look, its labels after, muted."
  (cl-letf (((symbol-function '+my/beads-format-status) nil))
    (pcase-let ((`(,_ ,prefix ,suffix) (nth 1 (+test-awfc--affixes))))
      (should (equal prefix ""))
      (should (equal (substring-no-properties suffix) "  workflow:quick"))
      (should (memq 'shadow (+test-awfc--faces suffix))))))

;; ====== THE RUNS' LIST ======

(ert-deftest agent-workflow-config/the-runs-list-s-keys ()
  "Vim's keys in the runs' list, once its file is loaded."
  (should (eq (evil-get-auxiliary-keymap agent-workflow-list-mode-map 'normal) (evil-get-auxiliary-keymap agent-workflow-list-mode-map 'normal)))
  (should (eq (lookup-key (evil-get-auxiliary-keymap agent-workflow-list-mode-map 'normal) (kbd "RET"))
              #'agent-workflow-list-open)))

;; ====== THIS CONFIG'S OWN ======

(defun +test-awfc--dir (name)
  "A new, empty folder NAME in the temp folder (its true name)."
  (let ((dir (file-name-as-directory (expand-file-name (concat "awf/" name) +test-tmp))))
    (when (file-exists-p dir) (delete-directory dir t))
    (make-directory dir t)
    (file-name-as-directory (file-truename dir))))

(defun +test-awfc--file (dir name text)
  "A file NAME in DIR holding TEXT: its name."
  (let ((file (expand-file-name name dir)))
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8))
      (with-temp-file file (insert text)))
    file))

(defun +test-awfc--dry-lines (result)
  "All RESULT's lines."
  (apply #'append (plist-get result :waves)))

(ert-deftest agent-workflow-config/this-config-s-samples ()
  "The workflows of this config (.agent-workflow/: github, leaks, publish
\(leaks's then github's jobs), screenshots, their agents ci, leaks and
screenshots) checked, no problem; each walked to its end, its branch
deleted once merged."
  (let ((agent-workflow--definitions-cache (make-hash-table :test #'equal))
        (agent-workflow--workflows-cache (make-hash-table :test #'equal)))
    (should-not (agent-workflow-check-problems +test-root))
    (let ((workflows (agent-workflow-workflows +test-root)))
      (should (equal (mapcar #'car (seq-filter (lambda (w) (eq (plist-get (cdr w) :origin) 'project)) workflows))
                     '("github" "leaks" "publish" "screenshots")))
      (dolist (name '("github" "leaks" "publish" "screenshots"))
        (ert-info (name :prefix "workflow: ")
          (let* ((workflow (cdr (assoc name workflows)))
                 (result (agent-workflow--dry-run workflow :info '(:id "demo-1" :type "task")
                                                 :definitions (agent-workflow-agent-definitions +test-root))))
            (should (equal (plist-get workflow :file)
                           (expand-file-name (format ".agent-workflow/workflows/%s.yml" name) +test-root)))
            (should-not (plist-get workflow :for))
            (should-not (plist-get result :stopped))
            (should (plist-get workflow :ticketless))
            ;; publish: leaks's jobs, then github's, once leaks's last ones end.
            (when (equal name "publish")
              (let ((jobs (plist-get workflow :jobs)))
                (should (equal (mapcar #'car jobs)
                               '("leaks.audit" "leaks.credentials" "leaks.fix" "leaks.history" "leaks.rewrite"
                                 "github.check" "github.all-green")))
                (should (equal (plist-get (cdr (assoc "github.check" jobs)) :needs)
                               '("leaks.credentials" "leaks.rewrite")))))
            (pcase name
              ;; In your checkout: no branch, nothing merged.
              ((or "github" "leaks" "publish")
               (should (plist-get workflow :checkout))
               (should (equal (plist-get result :branch) "none: its commits are on your checkout's branch")))
              ;; No ticket: its merge merged, nothing to close.
              (_
               (should (member "merge: merged (no ticket to close)" (+test-awfc--dry-lines result)))
               (should (equal (plist-get result :branch) "deleted, merged into the main branch"))))))))
    (should (assoc "screenshots" (agent-workflow-agent-definitions +test-root)))
    (should (assoc "ci" (agent-workflow-agent-definitions +test-root)))
    (should (assoc "leaks" (agent-workflow-agent-definitions +test-root)))))

;; github's scripts (check, push, watch): a stand-in gh (its runs and logs from
;; GH_RUNS, GH_PENDING, GH_LOGGED_OUT), a bare origin, a clone of it on main
;; standing in for your checkout and the issue's worktree.

(defun +test-awfc--gh (bin)
  "A stand-in gh in BIN: auth status fails with GH_LOGGED_OUT; run list
prints GH_RUNS (lines ID TAB STATUS TAB CONCLUSION TAB NAME, \\n between),
in_progress the first GH_PENDING times (counted in GH_COUNT); run view
prints a failed job's lines. Its arguments, a line each call, in GH_ARGS."
  (make-directory bin t)
  (let ((gh (expand-file-name "gh" bin)))
    (write-region "#!/bin/bash
[ -n \"$GH_ARGS\" ] && echo \"$*\" >> \"$GH_ARGS\"
case \"$1 $2\" in
  'auth status') [ -z \"$GH_LOGGED_OUT\" ] ;;
  'run list')
    n=$(cat \"$GH_COUNT\" 2>/dev/null || echo 0); echo $((n + 1)) > \"$GH_COUNT\"
    if [ \"$n\" -lt \"${GH_PENDING:-0}\" ]; then printf '1\\tin_progress\\t\\tTests\\n'
    else printf \"$GH_RUNS\"; fi ;;
  'run view') echo \"test-lexer.el: FAILED lexer/escapes\" ;;
  *) exit 3 ;;
esac
" nil gh)
    (set-file-modes gh #o755)
    gh))

(defun +test-awfc--github (name script &rest env)
  "SCRIPT (github-check.sh...) run in a clone on main of a bare origin (a
commit there), named NAME, ENV more of its environment (GH_RUNS ...) and
how it's set up (:ahead a commit origin hasn't, :behind origin one it
hasn't, :off-main, :no-remote, :no-gh, :logged-out; :workflows ((NAME .
TEXT)...) in .github/workflows/ and :message the message of origin's
commit): (EXIT OUTPUT CLONE ORIGIN), CLONE your checkout and its worktree."
  (let* ((dir (+test-awfc--dir name))
         (origin (expand-file-name "origin.git" dir))
         (clone (file-name-as-directory (expand-file-name "clone" dir)))
         (bin (expand-file-name "bin" dir))
         (git (lambda (where &rest args)
                (let ((default-directory where))
                  (apply #'call-process "git" nil nil nil "-c" "user.name=T" "-c" "user.email=t@t" args)))))
    (funcall git dir "init" "-q" "--bare" "-b" "main" origin)
    (funcall git dir "clone" "-q" origin clone)
    (funcall git clone "checkout" "-q" "-b" "main")
    (+test-awfc--file clone "a.el" "one\n")
    (pcase-dolist (`(,name . ,text) (plist-get env :workflows))
      (+test-awfc--file clone (concat ".github/workflows/" name) text))
    (funcall git clone "add" "-A")
    ;; From a file: a message of megabytes isn't an argument (Linux takes
    ;; 128 KB at most in one).
    (+test-awfc--file dir "message" (or (plist-get env :message) "first"))
    (funcall git clone "commit" "-q" "-F" (expand-file-name "message" dir))
    (funcall git clone "push" "-q" "origin" "main")
    (+test-awfc--gh bin)
    (when (plist-get env :ahead)
      (+test-awfc--file clone "b.el" "two\n")
      (funcall git clone "add" "b.el")
      (funcall git clone "commit" "-q" "-m" "second"))
    (when (plist-get env :behind)
      (let ((other (expand-file-name "other" dir)))
        (funcall git dir "clone" "-q" origin other)
        (+test-awfc--file (file-name-as-directory other) "c.el" "theirs\n")
        (funcall git other "add" "c.el")
        (funcall git other "commit" "-q" "-m" "theirs")
        (funcall git other "push" "-q" "origin" "main")))
    (when (plist-get env :off-main)
      (funcall git clone "checkout" "-q" "-b" "other"))
    (when (plist-get env :no-remote)
      (funcall git clone "remote" "remove" "origin"))
    ;; Origin's URL a GitHub one, fetched from the bare origin all the same.
    (when-let* ((url (plist-get env :url)))
      (funcall git clone "remote" "set-url" "origin" url)
      (funcall git clone "config" (format "url.%s.insteadOf" origin) url))
    (with-temp-buffer
      (let* ((default-directory clone)
             (process-environment
              (append (list (concat "PATH=" (if (plist-get env :no-gh)
                                                   ;; Nothing: gh nowhere (the Linux runners have one in /usr/bin).
                                                   (let ((none (expand-file-name "none" dir))) (make-directory none t) none)
                                                 (concat bin ":" (getenv "PATH"))))
                            (concat "MAIN=" clone) "MAIN_BRANCH=main" "GITHUB_POLL=0"
                            (format "GITHUB_APPEAR=%s" (or (plist-get env :appear) 0))
                            (concat "GH_COUNT=" (expand-file-name "count" dir))
                            (concat "GH_ARGS=" (expand-file-name "args" dir))
                            (concat "GH_RUNS=" (or (plist-get env :runs) ""))
                            (format "GH_PENDING=%s" (or (plist-get env :pending) 0))
                            (concat "GH_LOGGED_OUT=" (if (plist-get env :logged-out) "1" "")))
                      process-environment))
             (exit (call-process "bash" nil t nil
                                 (expand-file-name (concat ".agent-workflow/scripts/" script) +test-root))))
        (list exit (string-trim (buffer-string)) clone origin)))))

(defun +test-awfc--origin-main (origin)
  "ORIGIN's main, its commit."
  (let ((default-directory origin))
    (string-trim (shell-command-to-string "git rev-parse main"))))

(ert-deftest agent-workflow-config/github-check-sh ()
  "github-check.sh: no gh, gh logged out, your checkout not on main, no
remote: the run fails (3), its last line why; else 0."
  (pcase-dolist (`(,name ,setup ,why)
                 '(("chk-none" (:no-gh t) "gh (GitHub's command line) isn't installed: brew install gh, then gh auth login")
                   ("chk-out" (:logged-out t) "gh isn't logged in to GitHub: gh auth login")
                   ("chk-off" (:off-main t) "your checkout is on other, not main: check out main, then run it again")
                   ("chk-remote" (:no-remote t) "no remote origin to push to")))
    (ert-info (name :prefix "case: ")
      (pcase-let ((`(,exit ,out) (apply #'+test-awfc--github name "github-check.sh" setup)))
        (should (eql exit 3))
        (should (equal (car (last (split-string out "\n"))) (concat "github-check.sh: " why))))))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "chk-ok" "github-check.sh")))
    (should (eql exit 0))
    (should (string-prefix-p "github-check.sh: gh logged in, your checkout on main, origin: " out))))

(ert-deftest agent-workflow-config/github-push-sh ()
  "github-push.sh: commits origin hasn't, pushed; none, said (0); origin
with commits yours hasn't, or your checkout off main: refused, the run
asks (2)."
  (pcase-let ((`(,exit ,out ,clone ,origin) (+test-awfc--github "push-ahead" "github-push.sh" :ahead t)))
    (should (eql exit 0))
    (should (string-match-p "pushed 1 commit(s): origin/main now" out))
    (should (equal (+test-awfc--origin-main origin)
                   (let ((default-directory clone)) (string-trim (shell-command-to-string "git rev-parse HEAD"))))))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "push-none" "github-push.sh")))
    (should (eql exit 0))
    (should (string-match-p "nothing to push: origin/main has" out)))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "push-refused" "github-push.sh" :ahead t :behind t)))
    (should (eql exit 2))
    (should (string-match-p "refused (origin/main has commits your main hasn't)" out)))
  ;; Your checkout moved off main meanwhile: not pushed.
  (pcase-let ((`(,exit ,out ,clone ,origin) (+test-awfc--github "push-off" "github-push.sh" :ahead t :off-main t)))
    (should (eql exit 2))
    (should (string-match-p "your checkout is on other now, not main" out))
    (should-not (equal (+test-awfc--origin-main origin)
                       (let ((default-directory clone)) (string-trim (shell-command-to-string "git rev-parse HEAD")))))))

(ert-deftest agent-workflow-config/github-watch-sh ()
  "github-watch.sh: origin's main's runs green: 0; one failed: 1, its
failed jobs' lines; still running: watched until done; none at all: 0,
said, if none was to run (no workflow runs on a push, or its message skips
them), else 2, the run asks (none was started: run 4 of the github
workflow went green, nothing checked); cancelled: 2."
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-green" "github-watch.sh"
                                                :runs "7\tcompleted\tsuccess\tTests\n8\tcompleted\tskipped\tLint\n")))
    (should (eql exit 0))
    (should (string-match-p "green: Tests, Lint passed" out)))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-fail" "github-watch.sh"
                                                :runs "8\tcompleted\tfailure\tTests\n9\tcompleted\tsuccess\tLint\n")))
    (should (eql exit 1))
    (should (string-match-p "GitHub Actions failed on main" out))
    (should (string-match-p "== Tests: failure (gh run view 8)" out))
    (should (string-match-p "FAILED lexer/escapes" out))
    (should-not (string-match-p "Lint:" out)))
  ;; Waiting: where they are said, once each time it changes.
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-wait" "github-watch.sh" :pending 2
                                                :runs "10\tcompleted\tsuccess\tTests\n9\tcompleted\tfailure\tLint\n"
                                                :appear 60)))
    (should (eql exit 1))
    (let ((lines (split-string out "\n")))
      (should (string-match-p "\\`[0-9a-f]\\{7\\}: 0 of 1 done · Tests …\\'" (nth 0 lines)))
      (should (string-match-p "\\`[0-9a-f]\\{7\\}: 2 of 2 done · Tests ✓ · Lint ✗\\'" (nth 1 lines)))
      (should (string-prefix-p "GitHub Actions failed on main" (nth 2 lines)))))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-late" "github-watch.sh" :pending 1
                                                :runs "10\tcompleted\tsuccess\tTests\n")))
    (should (eql exit 0))
    (should (string-match-p "green" out)))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-none" "github-watch.sh")))
    (should (eql exit 0))
    (should (string-match-p "no GitHub Actions run for [0-9a-f]\\{7\\} after 0s, and none runs on a push: nothing to check" out)))
  ;; A workflow running on a push (each way YAML says it), none started:
  ;; asked, the workflows named; one on other events only: nothing to check.
  (pcase-dolist (`(,name ,text)
                 '(("watch-expected-block" "name: Tests\non:\n  push:\n    branches: [main]\n  pull_request:\njobs: {}\n")
                   ("watch-expected-flow" "name: Tests\non: [push, pull_request]\njobs: {}\n")
                   ("watch-expected-word" "name: Tests\n\"on\": push\njobs: {}\n")
                   ("watch-expected-list" "name: Tests\non:\n  - pull_request\n  - push\njobs: {}\n")))
    (ert-info (name :prefix "case: ")
      (pcase-let ((`(,exit ,out) (+test-awfc--github name "github-watch.sh"
                                                    :workflows `(("tests.yml" . ,text) ("README.md" . "push:\n")))))
        (should (eql exit 2))
        (should (string-match-p "no GitHub Actions run for [0-9a-f]\\{7\\} after 0s, though tests.yml runs on a push: GitHub didn't start it" out)))))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-other-events" "github-watch.sh"
                                                :workflows '(("nightly.yaml" . "on:\n  schedule:\n    - cron: '0 3 * * *'\n  workflow_dispatch:\njobs: {}\n")))))
    (should (eql exit 0))
    (should (string-match-p "none runs on a push: nothing to check" out)))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-skipped" "github-watch.sh"
                                                :workflows '(("tests.yml" . "on: push\njobs: {}\n"))
                                                :message "Docs only [skip ci]")))
    (should (eql exit 0))
    (should (string-match-p "asks GitHub to skip its Actions (its message): nothing to check" out)))
  ;; doom-4xu: a message or a workflow far longer than a pipe holds, its
  ;; match on its first line: grep -q done before git wrote it all (git
  ;; killed by SIGPIPE), still a match (in a pipe under pipefail it failed:
  ;; the skip missed, the workflow not counted).
  (let ((long (mapconcat #'identity (make-list 20000 (make-string 60 ?x)) "\n")))
    (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-skipped-long" "github-watch.sh"
                                                  :workflows '(("tests.yml" . "on: push\njobs: {}\n"))
                                                  :message (concat "Docs only [skip ci]\n\n" long "\n"))))
      (should (eql exit 0))
      (should (string-match-p "asks GitHub to skip its Actions (its message): nothing to check" out)))
    (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-expected-long" "github-watch.sh"
                                                  :workflows `(("tests.yml" . ,(concat "on: push\njobs: {}\n"
                                                                                       (replace-regexp-in-string
                                                                                        "^" "# " long)
                                                                                       "\n"))))))
      (should (eql exit 2))
      (should (string-match-p "though tests.yml runs on a push: GitHub didn't start it" out))))
  (pcase-let ((`(,exit ,out) (+test-awfc--github "watch-cancel" "github-watch.sh"
                                                :runs "11\tcompleted\tcancelled\tTests\n")))
    (should (eql exit 2))
    (should (string-match-p "was cancelled" out)))
  ;; gh asked about origin's own repository (-R), not its default one.
  (pcase-let ((`(,exit ,_out) (+test-awfc--github "watch-repo" "github-watch.sh" :url "git@github.com:me/doom.git"
                                                 :runs "8\tcompleted\tfailure\tTests\n")))
    (should (eql exit 1))
    (let ((calls (with-temp-buffer
                   (insert-file-contents (expand-file-name "awf/watch-repo/args" +test-tmp))
                   (split-string (buffer-string) "\n" t))))
      (should (string-prefix-p "run list -R github.com/me/doom --commit " (car calls)))
      (should (equal (cadr calls) "run view -R github.com/me/doom 8 --log-failed")))))

;; screenshots's scripts: in a folder standing in for the run's worktree, a
;; stand-in scripts/screenshots.sh (each call a line in ARGS; exit
;; SCREENSHOTS_EXIT), examples/ with merge.el and git.el.

(defun +test-awfc--screenshots (name script &optional listed exit)
  "SCRIPT (screenshots-retake.sh...) run in a stand-in worktree NAME,
LISTED (a text) in its .agent-shell/screenshots-retake, its stand-in
screenshots.sh exiting EXIT (0 by default): (EXIT OUTPUT CALLS LIST),
CALLS its screenshots.sh's calls (\"screenshots.sh ARGS\" each), LIST
whether the list is still there."
  (let* ((dir (+test-awfc--dir name))
         (args (expand-file-name "args" dir))
         (list (expand-file-name ".agent-shell/screenshots-retake" dir)))
    (+test-awfc--file dir "examples/merge.el" ";; merge\n")
    (+test-awfc--file dir "examples/git.el" ";; git\n")
    (set-file-modes (+test-awfc--file dir "scripts/screenshots.sh"
                                      "#!/bin/bash\necho \"screenshots.sh${*:+ $*}\" >> \"$ARGS\"\nexit \"${SCREENSHOTS_EXIT:-0}\"\n")
                    #o755)
    (when listed (+test-awfc--file dir ".agent-shell/screenshots-retake" listed))
    (with-temp-buffer
      (let* ((default-directory dir)
             (process-environment (append (list (concat "ARGS=" args)
                                                (format "SCREENSHOTS_EXIT=%s" (or exit 0)))
                                          process-environment))
             (status (call-process "bash" nil t nil
                                   (expand-file-name (concat ".agent-workflow/scripts/" script) +test-root))))
        (list status (string-trim (buffer-string))
              (and (file-exists-p args)
                   (with-temp-buffer (insert-file-contents args) (split-string (buffer-string) "\n" t)))
              (file-exists-p list))))))

(ert-deftest agent-workflow-config/screenshots-retake-sh ()
  "screenshots-retake.sh: none listed, nothing taken (0); those listed taken
again, the list emptied, the agent told to look at them (1); a name of no
example, nothing taken, the list kept (1); one not captured, the agent told
to fix it (1)."
  (dolist (listed '(nil "" "\n  \n"))
    (pcase-let ((`(,exit ,out ,calls ,list) (+test-awfc--screenshots "retake-none" "screenshots-retake.sh" listed)))
      (should (eql exit 0))
      (should (string-match-p "nothing to take again" out))
      (should-not calls)
      (should-not list)))
  (pcase-let ((`(,exit ,out ,calls ,list)
               (+test-awfc--screenshots "retake-two" "screenshots-retake.sh" "merge\ngit, merge\n")))
    (should (eql exit 1))
    (should (equal calls '("screenshots.sh merge git merge")))
    (should (string-prefix-p "Taken again: merge git merge. Look at each" out))
    (should-not list))
  (pcase-let ((`(,exit ,out ,calls ,list)
               (+test-awfc--screenshots "retake-unknown" "screenshots-retake.sh" "merge ../tests nope\n")))
    (should (eql exit 1))
    (should (string-match-p "no example named \\.\\./tests nope " out))
    (should-not calls)
    (should list))
  (pcase-let ((`(,exit ,out ,calls ,list)
               (+test-awfc--screenshots "retake-failed" "screenshots-retake.sh" "git\n" 1)))
    (should (eql exit 1))
    (should (equal calls '("screenshots.sh git")))
    (should (string-prefix-p "Not every one of git was captured" out))
    (should-not list)))

(ert-deftest agent-workflow-config/screenshots-sh ()
  "screenshots.sh (the capture step): a list left from a round before
emptied; the screenshots taken (0), or not (2: the run asks)."
  (pcase-let ((`(,exit ,_ ,calls ,list) (+test-awfc--screenshots "shots-ok" "screenshots.sh" "merge\n")))
    (should (eql exit 0))
    (should (equal calls '("screenshots.sh")))
    (should-not list))
  (pcase-let ((`(,exit ,out) (+test-awfc--screenshots "shots-failed" "screenshots.sh" nil 1)))
    (should (eql exit 2))
    (should (string-match-p "not every example was captured" out))))

;; leaks's scan (leaks-scan.py): a bare origin, a clone of it on main standing
;; in for your checkout (config.el saying who you are), commits pushed and
;; not, a stand-in notmuch (your other address, someone you mail). Its fake
;; secrets are made as the test runs: none is in this file whole.

(defconst +test-awfc--leaks-token (concat "ghp_" (make-string 36 ?a))
  "A fake GitHub token.")

(defconst +test-awfc--leaks-bot (concat "123456789:" (make-string 35 ?B))
  "A fake Telegram bot's token.")

(defun +test-awfc--notmuch (bin)
  "A stand-in notmuch in BIN: your addresses, one of yours not config.el's;
those you mail: a person, and a service."
  (make-directory bin t)
  (let ((notmuch (expand-file-name "notmuch" bin)))
    (write-region "#!/bin/bash
case \"$1 $2 $3\" in
  'config get user.primary_email') echo jo@mine.dev ;;
  'config get user.other_email') echo jo@acme-corp.gr ;;
  address*) echo '[{\"name\": \"Jane Roe\", \"address\": \"jane@acme-corp.gr\"},
                 {\"name\": \"GitHub Notifications\", \"address\": \"notifications@github.com\"},
                 {\"name\": \"Jo Doe\", \"address\": \"jo@mine.dev\"}]' ;;
  *) exit 1 ;;
esac
" nil notmuch)
    (set-file-modes notmuch #o755)
    notmuch))

(defun +test-awfc--leaks (name &rest setup)
  "leaks-scan.py run in a clone NAME: two commits pushed, then those of
SETUP's :commits ((FILES MESSAGE AUTHOR)...: FILES ((PATH . TEXT)...),
AUTHOR \"NAME <ADDRESS>\" or nil) not; :args its arguments; :pushed its INPUT_PUSHED,
:watch and :allow its leaks-watch and leaks-allow, :notmuch a stand-in
notmuch (else none). (EXIT OUTPUT FINDINGS REPORT): FINDINGS its
findings, (SEVERITY STATE WHERE WHAT VALUE) each; REPORT its report file's
text."
  (let* ((dir (+test-awfc--dir name))
         (origin (expand-file-name "origin.git" dir))
         (clone (file-name-as-directory (expand-file-name "clone" dir)))
         (bin (expand-file-name "bin" dir))
         (git (lambda (&rest args)
                (let ((default-directory clone))
                  (apply #'call-process "git" nil nil nil args))))
         (commit (lambda (files message &optional author)
                   (pcase-dolist (`(,path . ,text) files)
                     (if (stringp text)
                         (+test-awfc--file clone path text)
                       (let ((coding-system-for-write 'binary))
                         (write-region text nil (expand-file-name path clone)))))
                   (funcall git "add" "-A")
                   (apply git "commit" "-q" "-m" message (and author (list (concat "--author=" author)))))))
    (let ((default-directory dir))
      (call-process "git" nil nil nil "init" "-q" "--bare" "-b" "main" origin)
      (call-process "git" nil nil nil "clone" "-q" origin clone))
    (funcall git "checkout" "-q" "-b" "main")
    (funcall git "config" "user.name" "Jo Doe")
    (funcall git "config" "user.email" "jo@mine.dev")
    (funcall commit `(("config.el" . "(setq user-full-name \"Jo Doe\"\n      user-mail-address \"jo@mine.dev\")\n")
                      ("old.el" . ,(format "(setq old-token \"%s\")\n" (concat "ghp_" (make-string 36 ?c)))))
             "First")
    (funcall commit '(("pushed.el" . ";; from far@away.dev\n")) "Second")
    (funcall git "push" "-q" "origin" "main")
    (pcase-dolist (`(,files ,message ,author) (plist-get setup :commits))
      (funcall commit files message author))
    (when (plist-get setup :watch) (+test-awfc--file clone ".agent-shell/leaks-watch" (plist-get setup :watch)))
    (when (plist-get setup :allow) (+test-awfc--file clone ".agent-shell/leaks-allow" (plist-get setup :allow)))
    (when (plist-get setup :notmuch) (+test-awfc--notmuch bin))
    (with-temp-buffer
      (let* ((default-directory clone)
             (process-environment
              (append (list (concat "PATH=" bin ":" (getenv "PATH"))
                            (concat "MAIN=" clone) "MAIN_BRANCH=main"
                            (format "INPUT_PUSHED=%s" (or (plist-get setup :pushed) 0))
                            (if (plist-get setup :notmuch) "LEAKS_NOTMUCH=1" "LEAKS_NOTMUCH=0")
                            "LEAKS_BEADS=0")
                      process-environment))
             (exit (apply #'call-process (expand-file-name ".agent-workflow/scripts/leaks-scan.py" +test-root) nil t nil
                          (plist-get setup :args)))
             (out (buffer-string))
             (report (expand-file-name ".agent-shell/leaks/scan.txt" clone))
             (findings
              (delq nil (mapcar (lambda (line)
                                  (when (string-match "^  \\([a-z]+\\) +[0-9a-f]+ \\(not pushed\\|pushed\\) +\\(.+?\\)  \\(.+?\\): \\(.*\\)$" line)
                                    (mapcar (lambda (i) (match-string i line)) '(1 2 3 4 5))))
                                (split-string out "\n")))))
        (list exit out findings
              (and (file-exists-p report) (with-temp-buffer (insert-file-contents report) (buffer-string))))))))

(defun +test-awfc--finding (findings what &optional where)
  "The first of FINDINGS saying WHAT (at WHERE, a prefix): (SEVERITY STATE
WHERE WHAT VALUE)."
  (seq-find (lambda (f) (and (equal (nth 3 f) what) (or (not where) (string-prefix-p where (nth 2 f)))))
            findings))

(ert-deftest agent-workflow-config/leaks-scan-credentials ()
  "leaks-scan.py: a token of a known shape, a bot's, a password given a
value, a file of credentials, an image: found in the commits not pushed,
each where it is, a secret never printed whole; a placeholder, a name and
a path given to a token aren't; nothing pushed scanned (INPUT_PUSHED 0).
A credential: the run fails at once (3), its last line why."
  (pcase-let ((`(,exit ,out ,findings ,report)
               (+test-awfc--leaks
                "leaks-secrets"
                :commits `(((("a.el" . ,(format "(setq gh \"%s\")\n(setq bot \"%s\")\n"
                                                +test-awfc--leaks-token +test-awfc--leaks-bot))
                             ("b.py" . "password = \"hunter2hunter2\"\n")
                             ("c.el" . "(defvar x-token \"your-token-here\")\n(defvar y-client-secret \"~/Mail/client_secret.json\")\n(getenv \"GITHUB_TOKEN\")\n"))
                            "Keys")
                           (((".authinfo" . "machine x login y\n")
                             ("shot.png" . ,(unibyte-string #x89 ?P ?N ?G 0 0 0 1 2 3)))
                            "Files")))))
    (should (eql exit 3))
    (should (string-match-p "^leaks-scan: 3 credential(s) found: revoke each where it's issued" (car (last (split-string (string-trim out) "\n")))))
    (should (equal (+test-awfc--finding findings "a GitHub token")
                   '("critical" "not pushed" "a.el:1" "a GitHub token" "ghp_…(40 chars)")))
    (should (equal (+test-awfc--finding findings "a Telegram bot token")
                   '("critical" "not pushed" "a.el:2" "a Telegram bot token" "1234…(45 chars)")))
    (should (equal (+test-awfc--finding findings "a password given a value")
                   '("high" "not pushed" "b.py:1" "a password given a value" "hunt…(14 chars)")))
    (should (equal (+test-awfc--finding findings "a file of credentials")
                   '("critical" "not pushed" ".authinfo" "a file of credentials" ".authinfo")))
    (should (equal (car (+test-awfc--finding findings "an image or document, to look at")) "look"))
    ;; Not values: a placeholder, a path, an environment variable's name.
    (should-not (+test-awfc--finding findings "a token given a value"))
    (should-not (+test-awfc--finding findings "a client-secret given a value"))
    ;; Never whole: not printed, not in the report.
    (dolist (secret (list +test-awfc--leaks-token +test-awfc--leaks-bot "hunter2hunter2"))
      (should-not (string-search secret out))
      (should-not (string-search secret report)))
    ;; Nothing pushed scanned: the first commit's token isn't found.
    (should-not (seq-find (lambda (f) (equal (nth 1 f) "pushed")) findings))
    (should (string-match-p "^leaks-scan: 2 commit(s) not pushed (origin/main\\.\\.HEAD), 0 pushed before them" out))
    ;; Critical first.
    (should (equal (car (car findings)) "critical"))
    (should (equal report (substring out 0 (length report))))))

(ert-deftest agent-workflow-config/leaks-scan-personal ()
  "leaks-scan.py: an address not yours, an author not you, a phone number
in a message, a card's number (not a number Luhn's check passes by chance): found; yours (config.el's) and no one's (example.com) not;
with notmuch, your other address and its domain, someone you mail by
name (not a service's); leaks-watch's words found, leaks-allow's dropped;
the pushed ones INPUT_PUSHED says scanned too, said pushed."
  (pcase-let ((`(,exit ,out ,findings)
               (+test-awfc--leaks
                "leaks-personal"
                :pushed 1 :notmuch t
                :watch "# your colleagues\nProject Falcon\n"
                :allow "bob@friends\\.dev\n"
                :commits `(((("d.el" . ,(concat ";; jo@mine.dev, alice@example.com, other@somewhere.dev, bob@friends.dev\n;; Thanks to Jane Roe; GitHub Notifications said so\n;; https://wiki.acme-corp.gr/page, jo@acme-corp.gr\n;; Project Falcon's hosts\n"
                                                    ;; A Visa's number, its check right; then a
                                                    ;; timestamp's, Luhn's check right, no network's.
                                                    ";; paid with " (concat "4532" "0151" "1283" "0366") ", at 1006000000000000006\n")))
                            "Call me: +30 210 1234567")
                           ((("e.el" . ";; theirs\n")) "Theirs" "Other Person <other@corp.dev>")))))
    (should (eql exit 0))
    (should (equal (+test-awfc--finding findings "an address not yours" "d.el")
                   '("medium" "not pushed" "d.el:1" "an address not yours" "other@somewhere.dev")))
    (should (equal (+test-awfc--finding findings "an address not yours" "its author")
                   '("medium" "not pushed" "its author" "an address not yours" "Other Person <other@corp.dev>")))
    (should (equal (+test-awfc--finding findings "a phone number")
                   '("medium" "not pushed" "message:1" "a phone number" "+30 210 1234567")))
    (should (equal (+test-awfc--finding findings "your other address")
                   '("high" "not pushed" "d.el:3" "your other address" "jo@acme-corp.gr")))
    (should (equal (+test-awfc--finding findings "your other address's domain")
                   '("high" "not pushed" "d.el:3" "your other address's domain" "acme-corp.gr")))
    (should (equal (+test-awfc--finding findings "the name of someone you mail")
                   '("medium" "not pushed" "d.el:2" "the name of someone you mail" "Jane Roe")))
    (should (equal (+test-awfc--finding findings "a card's number")
                   '("high" "not pushed" "d.el:5" "a card's number" "4532…(16 chars)")))
    (should (= (seq-count (lambda (f) (equal (nth 3 f) "a card's number")) findings) 1))
    (should (equal (+test-awfc--finding findings "a word you watch (leaks-watch)")
                   '("high" "not pushed" "d.el:4" "a word you watch (leaks-watch)" "Project Falcon")))
    ;; Yours, no one's, allowed, a service's name: none found.
    (dolist (value '("jo@mine.dev" "alice@example.com" "bob@friends.dev" "GitHub Notifications" "Jo Doe"))
      (should-not (seq-find (lambda (f) (equal (nth 4 f) value)) findings)))
    ;; The last pushed one scanned too (its address), said pushed; the one
    ;; before it not (its token).
    (should (equal (+test-awfc--finding findings "an address not yours" "pushed.el")
                   '("medium" "pushed" "pushed.el:1" "an address not yours" "far@away.dev")))
    (should-not (+test-awfc--finding findings "a GitHub token"))
    (should (string-match-p "^leaks-scan: 2 commit(s) not pushed (origin/main\\.\\.HEAD), 1 pushed before them" out))
    (should (string-match-p "1 other address(es) of yours, 1 domain(s), 1 name(s) of people you mail, 1 word(s) of leaks-watch, 1 allowed" out))))

(ert-deftest agent-workflow-config/leaks-scan-nothing ()
  "leaks-scan.py: nothing to scan, none found (0); not in a git
repository, the run fails (3)."
  (pcase-let ((`(,exit ,out ,findings) (+test-awfc--leaks "leaks-nothing")))
    (should (eql exit 0))
    (should-not findings)
    (should (string-match-p "^findings: none$" out)))
  (let ((dir (+test-awfc--dir "leaks-no-git")))
    (with-temp-buffer
      (let ((default-directory dir)
            (process-environment (cons "GIT_CEILING_DIRECTORIES=/" process-environment)))
        (should (eql (call-process (expand-file-name ".agent-workflow/scripts/leaks-scan.py" +test-root) nil t nil) 3))
        (should (string-match-p "^leaks-scan: git rev-parse --show-toplevel failed" (buffer-string)))))))

(ert-deftest agent-workflow-config/leaks-scan-check ()
  "leaks-scan.py --check (after the fix): a finding left in a commit not
pushed, 1, its last line saying what to do; one only in what's pushed (the
last pushed commit, scanned), 0."
  (pcase-let ((`(,exit ,out) (+test-awfc--leaks "leaks-check-left" :args '("--check")
                                                :commits '(((("e.el" . ";; other@somewhere.dev\n")) "Theirs")))))
    (should (eql exit 1))
    (should (string-match-p "^leaks-scan: 1 finding(s) left in what isn't pushed" (car (last (split-string (string-trim out) "\n"))))))
  (pcase-let ((`(,exit ,out ,findings) (+test-awfc--leaks "leaks-check-pushed" :args '("--check") :pushed 1
                                                         :commits '(((("e.el" . ";; nothing\n")) "Plain")))))
    (should (eql exit 0))
    (should (equal (nth 1 (car findings)) "pushed"))
    (should (string-match-p "finding(s), written to" out))))

;; leaks's rewrite (leaks-rewrite.py): a bare origin, a clone on main, a word
;; pushed already (ZORBLAX: in a pushed commit's file, then again in one not
;; pushed) and a name only in commits not pushed (a file and a message).

(defun +test-awfc--rewrite-repo (name)
  "A clone NAME (its origin bare, beside it) with commits pushed and not,
its replace.json making up ZORBLAX and Jane Roe: the clone's folder."
  (let* ((dir (+test-awfc--dir name))
         (origin (expand-file-name "origin.git" dir))
         (clone (file-name-as-directory (expand-file-name "clone" dir))))
    (let ((default-directory dir))
      (call-process "git" nil nil nil "init" "-q" "--bare" "-b" "main" origin)
      (call-process "git" nil nil nil "clone" "-q" origin clone))
    (let ((default-directory clone))
      (dolist (args '(("checkout" "-q" "-b" "main") ("config" "user.name" "Jo Doe")
                      ("config" "user.email" "jo@mine.dev")))
        (apply #'call-process "git" nil nil nil args))
      (pcase-dolist (`(,file ,text ,message ,push)
                     '(("a.el" "one\n" "First") ("a.el" "one\nZORBLAX lives here\n" "Pushed leak")
                       ("z.el" "tail\n" "After the leak" t)
                       ("b.el" "thanks to Jane Roe\n" "Unpushed: a name\n\nJane Roe helped.")
                       ("c.el" "more ZORBLAX\n" "Unpushed: the word again") ("d.el" "plain\n" "Unpushed: nothing")))
        (+test-awfc--file clone file text)
        (call-process "git" nil nil nil "add" "-A")
        (call-process "git" nil nil nil "commit" "-q" "-m" message)
        (when push (call-process "git" nil nil nil "push" "-q" "origin" "main")))
      (call-process "git" nil nil nil "branch" "-q" "-u" "origin/main")
      (+test-awfc--file clone ".git/info/exclude" ".agent-shell/\n")
      (+test-awfc--file clone ".agent-shell/leaks/replace.json"
                        "[{\"old\": \"Jane Roe\", \"new\": \"Clara Novak\"}, {\"old\": \"ZORBLAX\", \"new\": \"MADEUPW\"}]"))
    clone))

(defun +test-awfc--rewrite (clone &rest args)
  "leaks-rewrite.py ARGS run in CLONE: (EXIT OUTPUT)."
  (with-temp-buffer
    (let* ((default-directory clone)
           (process-environment (append (list (concat "MAIN=" clone) "MAIN_BRANCH=main" "LEAKS_NOTMUCH=0"
                                              (concat "PATH=" (expand-file-name "bin" (file-name-directory (directory-file-name clone)))
                                                      ":" (getenv "PATH")))
                                        process-environment))
           (exit (apply #'call-process (expand-file-name ".agent-workflow/scripts/leaks-rewrite.py" +test-root)
                        nil t nil args)))
      (list exit (string-trim (buffer-string))))))

(defun +test-awfc--git-lines (dir &rest args)
  "git ARGS' output in DIR, as lines."
  (let ((default-directory dir))
    (split-string (with-output-to-string (apply #'call-process "git" nil standard-output nil args)) "\n" t)))

(ert-deftest agent-workflow-config/leaks-rewrite-local ()
  "leaks-rewrite.py apply, then local: the replacements in your files; your
commits not pushed rewritten, each changing what it did, on a commit put
first making up what origin's main has (ZORBLAX); no OLD left in them, in
their messages, in your files; who and when kept; your checkout clean; the
commit before kept in refs/backup/leaks/."
  (let* ((clone (+test-awfc--rewrite-repo "rewrite-local"))
         (before (+test-awfc--git-lines clone "log" "--format=%an %ae %ad %cd %s" "origin/main..main"))
         (head (car (+test-awfc--git-lines clone "rev-parse" "HEAD"))))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "apply")))
      (should (eql exit 0))
      (should (string-match-p "3 file(s) changed: a.el, b.el, c.el" out))
      (should (string-match-p "'ZORBLAX' -> 'MADEUPW': pushed commits (origin/main); commits not pushed" out))
      (should (string-match-p "'Jane Roe' -> 'Clara Novak': commits not pushed;" out))
      (should (string-match-p "some are in what's pushed: end with pushed" out)))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
      (should (eql exit 0))
      (should (string-match-p "git: 3 of 3 commit(s) not pushed rewritten, on a commit making up what origin/main has" out)))
    (should (equal (+test-awfc--git-lines clone "log" "--format=%s" "origin/main..main")
                   '("Unpushed: nothing" "Unpushed: the word again" "Unpushed: a name"
                     "Leaks: made up what pushed commits published (the leaks workflow)")))
    ;; Who and when, as before.
    (should (equal (butlast (+test-awfc--git-lines clone "log" "--format=%an %ae %ad %cd %s" "origin/main..main"))
                   before))
    ;; Nowhere: files, messages, what the commits add (the fix commit
    ;; takes ZORBLAX away, the one change of it).
    (should-not (+test-awfc--git-lines clone "grep" "-e" "ZORBLAX" "-e" "Jane Roe" "main"))
    (should-not (+test-awfc--git-lines clone "log" "--format=%h" "-F" "--grep=Jane Roe" "origin/main..main"))
    (should-not (+test-awfc--git-lines clone "log" "--format=%h" "-S" "Jane Roe" "origin/main..main"))
    (should (equal (+test-awfc--git-lines clone "log" "--format=%s" "-S" "ZORBLAX" "origin/main..main")
                   '("Leaks: made up what pushed commits published (the leaks workflow)")))
    ;; Each changing what it did: one file.
    (dolist (commit (+test-awfc--git-lines clone "rev-list" "origin/main..main"))
      (should (= (length (+test-awfc--git-lines clone "show" "--format=" "--name-only" commit)) 1)))
    (should (equal (+test-awfc--git-lines clone "log" "-1" "--format=%B" "main~2") '("Unpushed: a name" "Clara Novak helped.")))
    (should-not (+test-awfc--git-lines clone "status" "--porcelain"))
    (should (equal (+test-awfc--git-lines clone "for-each-ref" "--format=%(objectname)" "refs/backup/leaks/")
                   (list head)))))

(ert-deftest agent-workflow-config/leaks-rewrite-pushed ()
  "leaks-rewrite.py pushed (after local): main rewritten from the first
commit holding one (those before kept), the fix commit dropped, verified,
force-pushed: origin has neither, anywhere."
  (let* ((clone (+test-awfc--rewrite-repo "rewrite-pushed"))
         (origin (expand-file-name "../origin.git" clone))
         (first (car (+test-awfc--git-lines clone "rev-parse" "main~5"))))
    (+test-awfc--rewrite clone "apply")
    (should (eql (car (+test-awfc--rewrite clone "local")) 0))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 0))
      (should (string-match-p "git: 5 commit(s) rewritten from [0-9a-f]+, 1 fix commit(s) dropped" out))
      (should (string-match-p "git: force-pushed: origin/main now " out)))
    (should (equal (+test-awfc--git-lines clone "log" "--format=%s" "main")
                   '("Unpushed: nothing" "Unpushed: the word again" "Unpushed: a name" "After the leak"
                     "Pushed leak" "First")))
    (should (equal (car (+test-awfc--git-lines clone "rev-parse" "main~5")) first))
    (should (equal (+test-awfc--git-lines origin "rev-parse" "main") (+test-awfc--git-lines clone "rev-parse" "main")))
    (dolist (old '("ZORBLAX" "Jane Roe"))
      (should-not (+test-awfc--git-lines origin "log" "--format=%h" "-S" old "main"))
      (should-not (+test-awfc--git-lines origin "log" "--format=%h" "-F" (concat "--grep=" old) "main")))
    (should-not (+test-awfc--git-lines clone "status" "--porcelain"))))

;; Your other branches, after a rewrite of main: each made in a worktree
;; beside the clone (wt-NAME), kept for those checked out there.

(defun +test-awfc--branch (clone name start &optional file text keep)
  "Branch NAME made in CLONE at START, in a worktree beside it (wt-NAME),
FILE holding TEXT committed there if any (\"Mine: FILE\"); the worktree
kept if KEEP: its folder."
  (let ((tree (file-name-as-directory (expand-file-name (concat "../wt-" name) clone))))
    (let ((default-directory clone))
      (call-process "git" nil nil nil "worktree" "add" "-q" "-b" name tree start))
    (when file
      (+test-awfc--file tree file text)
      (let ((default-directory tree))
        (call-process "git" nil nil nil "add" "-A")
        (call-process "git" nil nil nil "commit" "-q" "-m" (concat "Mine: " file))))
    (unless keep
      (let ((default-directory clone))
        (call-process "git" nil nil nil "worktree" "remove" tree)))
    tree))

(defun +test-awfc--rev (dir rev)
  "REV's commit in DIR."
  (car (+test-awfc--git-lines dir "rev-parse" rev)))

(defun +test-awfc--branch-backups (clone)
  "The branches backed up in CLONE: (\"heads/NAME COMMIT\"...), sorted."
  (sort (seq-filter (lambda (line) (string-prefix-p "heads/" line))
                    (+test-awfc--git-lines clone "for-each-ref" "--format=%(refname:lstrip=4) %(objectname)"
                                           "refs/backup/leaks/"))
        #'string<))

(ert-deftest agent-workflow-config/leaks-rewrite-local-branches ()
  "leaks-rewrite.py local, your other branches: one at a rewritten commit
moved to its rewrite, backed up; one with a commit of its own on one, that
commit rebased onto the rewrite, changing what it did; one whose commit
conflicts there, left as it was; those checked out in a clean worktree
moved or rebased there, its files the new commits'; one in a worktree with changes not
committed, left as it was, its changes too; one with none rewritten
untouched. Each said, but the untouched."
  (let* ((clone (+test-awfc--rewrite-repo "rewrite-local-branches"))
         (wt (+test-awfc--branch clone "wt" "main~2" nil nil t))
         (dirty (+test-awfc--branch clone "dirty" "main" nil nil t))
         (wtfeat (+test-awfc--branch clone "wtfeat" "main~2" "f.el" "mine too\n" t))
         tips)
    (+test-awfc--branch clone "rest" "main")
    (+test-awfc--branch clone "feat" "main~1" "e.el" "mine\n")
    (+test-awfc--branch clone "clash" "main~1" "c.el" "more ZORBLAX, mine\n")
    (+test-awfc--branch clone "pushed" "origin/main")
    (+test-awfc--file dirty "d.el" "plain, changed\n")
    (setq tips (mapcar (lambda (b) (cons b (+test-awfc--rev clone b))) '("rest" "feat" "clash" "pushed" "wt" "dirty" "wtfeat")))
    (+test-awfc--rewrite clone "apply")
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
      (should (eql exit 0))
      (should (string-match-p "^leaks-rewrite: git: branch rest: moved to [0-9a-f]\\{7\\} (before: refs/backup/leaks/[0-9-]+/heads/rest)$" out))
      (should (string-match-p "^leaks-rewrite: git: branch feat: its 1 commit(s) rebased onto the rewritten ones (before: " out))
      (should (string-match-p "^leaks-rewrite: git: branch clash skipped: its rebase onto the rewritten commits stopped (CONFLICT [^\n]*c\\.el[^\n]*): left as it was$" out))
      (should (string-match-p (concat "^leaks-rewrite: git: branch wt: moved to [0-9a-f]\\{7\\} in " (regexp-quote (directory-file-name wt)) " (before: ") out))
      (should (string-match-p (concat "^leaks-rewrite: git: branch wtfeat: its 1 commit(s) rebased onto the rewritten ones in " (regexp-quote (directory-file-name wtfeat)) " (before: ") out))
      (should (string-match-p (concat "^leaks-rewrite: git: branch dirty skipped: checked out in " (regexp-quote (directory-file-name dirty)) ", with changes not committed$") out))
      (should-not (string-match-p "branch pushed" out)))
    ;; Moved: at their commits' rewrites, backed up.
    (should (equal (+test-awfc--rev clone "rest") (+test-awfc--rev clone "main")))
    (should (equal (+test-awfc--rev clone "wt") (+test-awfc--rev clone "main~2")))
    (should (equal (+test-awfc--branch-backups clone)
                   (sort (mapcar (lambda (b) (format "heads/%s %s" b (alist-get b tips nil nil #'equal)))
                                 '("rest" "feat" "wt" "wtfeat"))
                         #'string<)))
    ;; Rebased: on their commits' rewrites, their commits changing what they did.
    (should (equal (+test-awfc--rev clone "feat~1") (+test-awfc--rev clone "main~1")))
    (should (equal (+test-awfc--rev clone "wtfeat~1") (+test-awfc--rev clone "main~2")))
    (dolist (b '("feat" "wtfeat"))
      (should (equal (+test-awfc--git-lines clone "show" "--format=%an %ae %ad %s" b)
                     (+test-awfc--git-lines clone "show" "--format=%an %ae %ad %s" (alist-get b tips nil nil #'equal)))))
    ;; Left as they were: the conflict, the worktree with changes (them
    ;; kept), the one with none rewritten.
    (dolist (b '("clash" "dirty" "pushed"))
      (should (equal (+test-awfc--rev clone b) (alist-get b tips nil nil #'equal))))
    (should (equal (+test-awfc--git-lines dirty "status" "--porcelain") '(" M d.el")))
    (should (equal (+test-awfc--git-lines dirty "show" "HEAD:c.el") '("more ZORBLAX")))
    ;; The clean worktrees: their files the new commits', nothing left over.
    (dolist (tree (list wt wtfeat))
      (should-not (+test-awfc--git-lines tree "status" "--porcelain"))
      (should (equal (+test-awfc--git-lines tree "grep" "-h" "-e" "Clara" "-e" "MADEUPW")
                     '("MADEUPW lives here" "thanks to Clara Novak"))))
    (should (equal (+test-awfc--git-lines wtfeat "branch" "--show-current") '("wtfeat")))
    ;; No worktree left from a rebase.
    (should (= (length (+test-awfc--git-lines clone "worktree" "list")) 4))
    (should (equal (+test-awfc--git-lines clone "branch" "--show-current") '("main")))
    (should-not (+test-awfc--git-lines clone "status" "--porcelain"))))

(ert-deftest agent-workflow-config/leaks-rewrite-pushed-branches ()
  "leaks-rewrite.py pushed, your other branches made after local: one at a
rewritten commit moved to its rewrite, one at the fix commit it drops to
the commit before, one with a commit of its own rebased, one checked out in
a clean worktree moved there, one in a worktree with changes left as it
was; one before the first commit holding one untouched."
  (let* ((clone (+test-awfc--rewrite-repo "rewrite-pushed-branches"))
         wt dirty tips)
    (+test-awfc--rewrite clone "apply")
    (should (eql (car (+test-awfc--rewrite clone "local")) 0))
    ;; main: nothing, the word again, a name, the fix, after the leak,
    ;; pushed leak, first.
    (setq wt (+test-awfc--branch clone "wt" "main~5" nil nil t)
          dirty (+test-awfc--branch clone "dirty" "main~1" nil nil t))
    (+test-awfc--branch clone "rest" "main")
    (+test-awfc--branch clone "fixed" "main~3")
    (+test-awfc--branch clone "feat" "main~1" "e.el" "mine\n")
    (+test-awfc--branch clone "first" "main~6")
    (+test-awfc--file dirty "c.el" "more MADEUPW, changed\n")
    (setq tips (mapcar (lambda (b) (cons b (+test-awfc--rev clone b))) '("rest" "fixed" "feat" "first" "wt" "dirty")))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 0))
      (dolist (b '("rest" "fixed" "wt"))
        (should (string-match-p (format "^leaks-rewrite: git: branch %s: moved to [0-9a-f]\\{7\\}" b) out)))
      (should (string-match-p "^leaks-rewrite: git: branch feat: its 1 commit(s) rebased onto the rewritten ones (before: " out))
      (should (string-match-p "^leaks-rewrite: git: branch dirty skipped: checked out in [^\n]*, with changes not committed$" out))
      (should-not (string-match-p "branch first" out))
      (should (string-match-p "git: force-pushed: origin/main now " out)))
    ;; main: nothing, the word again, a name, after the leak, pushed leak, first.
    (should (equal (+test-awfc--rev clone "rest") (+test-awfc--rev clone "main")))
    (should (equal (+test-awfc--rev clone "fixed") (+test-awfc--rev clone "main~3")))
    (should (equal (+test-awfc--rev clone "wt") (+test-awfc--rev clone "main~4")))
    (should (equal (+test-awfc--rev clone "feat~1") (+test-awfc--rev clone "main~1")))
    (should (equal (+test-awfc--git-lines clone "show" "--format=%an %ae %ad %s" "feat")
                   (+test-awfc--git-lines clone "show" "--format=%an %ae %ad %s" (alist-get "feat" tips nil nil #'equal))))
    (dolist (b '("dirty" "first"))
      (should (equal (+test-awfc--rev clone b) (alist-get b tips nil nil #'equal))))
    (should (equal (+test-awfc--branch-backups clone)
                   (sort (mapcar (lambda (b) (format "heads/%s %s" b (alist-get b tips nil nil #'equal)))
                                 '("rest" "fixed" "feat" "wt"))
                         #'string<)))
    (should-not (+test-awfc--git-lines wt "status" "--porcelain"))
    (should (equal (+test-awfc--git-lines wt "show" "HEAD:a.el") '("one" "MADEUPW lives here")))
    (should (equal (+test-awfc--git-lines dirty "status" "--porcelain") '(" M c.el")))
    ;; None of them holds the old history but the one left as it was.
    (should (equal (+test-awfc--git-lines clone "branch" "--format=%(refname:short)" "--contains"
                                          (alist-get "wt" tips nil nil #'equal))
                   '("dirty")))))

(ert-deftest agent-workflow-config/leaks-rewrite-pushed-again ()
  "leaks-rewrite.py pushed stopped between its rewrite and its push (the
push refused, here): run again, it pushes what it rewrote, only if origin
is where its backup saw it (moved meanwhile: 2, nothing pushed)."
  (let* ((clone (+test-awfc--rewrite-repo "rewrite-pushed-again"))
         (origin (expand-file-name "../origin.git" clone))
         (old (car (+test-awfc--git-lines origin "rev-parse" "main")))
         (block (expand-file-name "../block" clone))
         (hook (expand-file-name ".git/hooks/pre-push" clone)))
    (+test-awfc--rewrite clone "apply")
    (should (eql (car (+test-awfc--rewrite clone "local")) 0))
    (+test-awfc--file clone ".git/hooks/pre-push" (format "#!/bin/sh\n[ -f %s ] && exit 1\nexit 0\n"
                                                         (shell-quote-argument block)))
    (set-file-modes hook #o755)
    (write-region "" nil block)
    ;; Rewritten, the push refused: main moved, origin not.
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 2))
      (should (string-match-p "git: 5 commit(s) rewritten from" out)))
    (should (equal (car (+test-awfc--git-lines origin "rev-parse" "main")) old))
    (should-not (+test-awfc--git-lines clone "log" "--format=%h" "-S" "ZORBLAX" "main"))
    (delete-file block)
    ;; origin moved meanwhile: refused. Its commit as a test user: origin has
    ;; none, and git makes none up where the host's name has no domain (a
    ;; Linux container), commit-tree refused and origin left where it was.
    (let ((theirs (car (+test-awfc--git-lines origin "-c" "user.name=T" "-c" "user.email=t@t" "commit-tree"
                                              "-p" old "-m" "Theirs" (concat old "^{tree}")))))
      (let ((default-directory origin))
        (call-process "git" nil nil nil "update-ref" "refs/heads/main" theirs))
      (should (equal (car (+test-awfc--git-lines origin "rev-parse" "main")) theirs)))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 2))
      (should (string-match-p "isn't where the last rewrite found it" out)))
    ;; Back where it was: pushed.
    (let ((default-directory origin)) (call-process "git" nil nil nil "update-ref" "refs/heads/main" old))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 0))
      (should (string-match-p "git: main rewritten already, origin/main not: pushed now" out))
      (should (string-match-p "git: force-pushed: origin/main now " out)))
    (should (equal (+test-awfc--git-lines origin "rev-parse" "main") (+test-awfc--git-lines clone "rev-parse" "main")))
    (should-not (+test-awfc--git-lines origin "log" "--format=%h" "-S" "ZORBLAX" "main"))
    ;; Once more: nothing to do.
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 0))
      (should (string-match-p "git: no commit holds one: nothing to rewrite" out)))))

(ert-deftest agent-workflow-config/leaks-rewrite-refuses ()
  "leaks-rewrite.py: no replace.json, or a new holding its old: 1 (the
agent's to fix); your file changed otherwise than by the replacements: 2,
nothing rewritten."
  (let ((clone (+test-awfc--rewrite-repo "rewrite-refuses")))
    (delete-file (expand-file-name ".agent-shell/leaks/replace.json" clone))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
      (should (eql exit 1))
      (should (string-match-p "no .agent-shell/leaks/replace.json: write the replacements first" out)))
    (+test-awfc--file clone ".agent-shell/leaks/replace.json" "[{\"old\": \"Roe\", \"new\": \"Roes\"}]")
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
      (should (eql exit 1))
      (should (string-match-p "its new holds its old" out)))
    (+test-awfc--file clone ".agent-shell/leaks/replace.json" "[{\"old\": \"Jane Roe\", \"new\": \"Clara Novak\"}]")
    (+test-awfc--file clone "d.el" "plain, and mine\n")
    (let ((head (+test-awfc--git-lines clone "rev-parse" "HEAD")))
      (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
        (should (eql exit 2))
        (should (string-match-p "d.el has changes other than the replacements" out)))
      (should (equal (+test-awfc--git-lines clone "rev-parse" "HEAD") head)))))

;; Beads: a Dolt database of its own (.beads/embeddeddolt/t: issues, and
;; events, a table Dolt ignores), pushed to a folder; a stand-in bd pushing
;; it (bd dolt push --force). Where there's dolt.

(defun +test-awfc--dolt (db &rest args)
  "dolt ARGS in DB: its output; an error if it fails."
  (with-temp-buffer
    (let ((default-directory db))
      (unless (eql (apply #'call-process "dolt" nil t nil args) 0)
        (error "dolt %s: %s" (string-join args " ") (buffer-string)))
      (buffer-string))))

(defun +test-awfc--beads-repo (name)
  "The rewrite's clone NAME, with a Beads database: an issue pushed holding
ZORBLAX, a change not pushed holding Jane Roe, an event (never pushed)
holding ZORBLAX. (CLONE DB REMOTE)."
  (let* ((clone (+test-awfc--rewrite-repo name))
         (db (expand-file-name ".beads/embeddeddolt/t" clone))
         (remote (expand-file-name "../dolt-remote" clone))
         (bin (expand-file-name "../bin" clone)))
    (make-directory db t)
    (make-directory remote t)
    (+test-awfc--file clone ".git/info/exclude" ".agent-shell/\n.beads/\n")
    (+test-awfc--dolt db "init" "--name" "T" "--email" "t@t.example")
    (+test-awfc--dolt db "sql" "-q" "CREATE TABLE issues (id varchar(20) PRIMARY KEY, title varchar(200), description text, notes text); INSERT INTO dolt_ignore VALUES ('events', true); CREATE TABLE events (id int PRIMARY KEY, new_value text)")
    (+test-awfc--dolt db "add" ".")
    (+test-awfc--dolt db "commit" "-m" "schema")
    (+test-awfc--dolt db "sql" "-q" "INSERT INTO issues VALUES ('t-1', 'A title', 'the ZORBLAX host', ''), ('t-2', 'Other', 'plain', '')")
    (+test-awfc--dolt db "add" ".")
    (+test-awfc--dolt db "commit" "-m" "issues")
    (+test-awfc--dolt db "remote" "add" "origin" (concat "file://" remote))
    (+test-awfc--dolt db "push" "origin" "main")
    (+test-awfc--dolt db "sql" "-q" "UPDATE issues SET notes = 'asked Jane Roe' WHERE id = 't-2'; INSERT INTO events VALUES (1, 'was ZORBLAX')")
    (+test-awfc--dolt db "add" ".")
    (+test-awfc--dolt db "commit" "-m" "notes")
    (make-directory bin t)
    (let ((bd (expand-file-name "bd" bin)))
      (write-region (format "#!/bin/sh\n[ \"$1 $2 $3\" = 'dolt push --force' ] || exit 3\n[ -f %s ] && { echo refused >&2; exit 1; }\ncd %s && exec dolt push --force origin main\n"
                            (shell-quote-argument (expand-file-name "../bd-refuses" clone)) (shell-quote-argument db))
                    nil bd)
      (set-file-modes bd #o755))
    (list clone db remote)))

(defun +test-awfc--dolt-count (db query)
  "QUERY's one number in DB."
  (string-to-number (car (last (split-string (+test-awfc--dolt db "sql" "-r" "csv" "-q" query) "\n" t)))))

(ert-deftest agent-workflow-config/leaks-beads ()
  "Beads: the scan finds a word it watches in an issue pushed (now), a
name only in a commit not pushed, not in a table Dolt ignores; --check
fails on them. The rewrite's local step takes the name out of the commit
not pushed and both out of the issues now (the ignored table too), the
pushed history kept; its pushed step rewrites every version and
force-pushes it (Beads first: its push refused, run again, it pushes
what it rewrote, then git's)."
  (skip-unless (executable-find "dolt"))
  (pcase-let* ((`(,clone ,db ,_remote) (+test-awfc--beads-repo "leaks-beads"))
               (scan (lambda (&rest args)
                       (with-temp-buffer
                         (let* ((default-directory clone)
                                (process-environment (append (list (concat "MAIN=" clone) "MAIN_BRANCH=main"
                                                                   "LEAKS_NOTMUCH=0" "INPUT_PUSHED=0")
                                                             process-environment))
                                (exit (apply #'call-process (expand-file-name ".agent-workflow/scripts/leaks-scan.py" +test-root)
                                             nil t nil args)))
                           (list exit (buffer-string)))))))
    (+test-awfc--file clone ".agent-shell/leaks-watch" "ZORBLAX\nJane Roe\n")
    (pcase-let ((`(,exit ,out) (funcall scan)))
      (should (eql exit 0))
      (should (string-match-p "beads: [0-9]+ row(s), [0-9]+ text(s) they have had, every version (.beads/embeddeddolt/t); 1 Dolt commit(s) not pushed (remotes/origin/main..main)" out))
      (should (string-match-p "high      beads pushed      issues t-1 description (now)  a word you watch (leaks-watch): ZORBLAX" out))
      (should (string-match-p "high      beads not pushed  issues t-2 notes (now)  a word you watch (leaks-watch): Jane Roe" out))
      (should-not (string-match-p "events" out)))
    (should (eql (car (funcall scan "--check")) 1))
    ;; local: the name out of the commit not pushed, both out of now.
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "local")))
      (should (eql exit 0))
      (should (string-match-p "Beads: its commits not pushed (1) rewritten" out)))
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM dolt_diff_issues WHERE INSTR(CONCAT_WS(' ', to_description, to_notes), 'Jane Roe') > 0") 0))
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM issues WHERE INSTR(CONCAT_WS(' ', description, notes), 'ZORBLAX') > 0") 0))
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM events WHERE INSTR(new_value, 'ZORBLAX') > 0") 0))
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM issues AS OF 'remotes/origin/main' WHERE INSTR(description, 'ZORBLAX') > 0") 1))
    (should (eql (car (funcall scan "--check")) 0))
    ;; pushed: every version, its push refused (git's not tried).
    (write-region "" nil (expand-file-name "../bd-refuses" clone))
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 2))
      (should (string-match-p "Beads: its history rewritten after [0-9a-v]+; verified" out))
      (should-not (string-match-p "git: " out)))
    (delete-file (expand-file-name "../bd-refuses" clone))
    ;; Again: pushed, then git's.
    (pcase-let ((`(,exit ,out) (+test-awfc--rewrite clone "pushed")))
      (should (eql exit 0))
      (should (string-match-p "Beads: its history rewritten already, remotes/origin/main not: pushed now" out))
      (should (string-match-p "Beads: force-pushed" out))
      (should (string-match-p "git: force-pushed: origin/main now " out)))
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM dolt_diff_issues WHERE INSTR(CONCAT_WS(' ', to_description, to_notes), 'ZORBLAX') > 0") 0))
    (+test-awfc--dolt db "fetch" "origin")
    (should (= (+test-awfc--dolt-count db "SELECT COUNT(*) FROM issues AS OF 'remotes/origin/main' WHERE INSTR(description, 'MADEUPW') > 0") 1))))
