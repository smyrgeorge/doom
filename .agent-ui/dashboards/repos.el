;;; repos.el --- Agent UI dashboard: this config's repositories -*- lexical-binding: t; -*-
;; This config and the agent libraries it develops (agent-ui, agent-workflow,
;; agent-workspace, their working copies in ~/dev): each pulled and pushed
;; (fetched from GitHub, then its commits to push, to pull, its uncommitted
;; files), and its last pipelines on GitHub (each workflow's last run on
;; main), a failed one's jobs and steps and its log's lines saying why. Every
;; minute, git and gh run without waiting, a repository each; a failed run's
;; log read once. The Fix and Sync buttons put a prompt in the project's agent
;; session, to send or not.
(agent-ui-dashboard
 :version 1
 :ui (:type "panel" :id "repos" :title "Repositories: pulled and pushed, their pipelines"
      :children
      ((:type "stats" :id "summary"
        :figures ((:label "In sync" :value "…" :good "none")
                  (:label "Pipelines passing" :value "…" :good "none")
                  (:label "Failed" :value "…" :good "none")))
       (:type "table" :id "sync" :title "Pulled and pushed"
        :columns ("Repository" "Branch" "Synced" "Ahead" "Behind" "Changed" "Note" "")
        :align ("left" "left" "center" "right" "right" "right" "left" "left")
        :key "Repository")
       (:type "table" :id "ci" :title "Last pipelines on GitHub"
        :columns ("Pipeline" "Status" "Commit" "When" "Why" "")
        :key "Pipeline")
       (:type "log" :id "why" :title "Why they failed: their logs" :show 40)))
 :every 60
 :fetch
 ;; What the last fetches said: each repository's sync (a plist), its
 ;; workflows' last runs (alists, gh's), and a failed run's reasons, by its
 ;; id (read once: a run's log doesn't change).
 (let ((sync (make-hash-table :test #'equal))
       (runs (make-hash-table :test #'equal))
       (reasons (make-hash-table :test #'equal)))
   (lambda (dashboard)
     (let ((repos (list (list "doom" default-directory "smyrgeorge/doom")
                        (list "agent-ui" (expand-file-name "~/dev/agent-ui/") "smyrgeorge/agent-ui")
                        (list "agent-workflow" (expand-file-name "~/dev/agent-workflow/")
                              "smyrgeorge/agent-workflow")
                        (list "agent-workspace" (expand-file-name "~/dev/agent-workspace/")
                              "smyrgeorge/agent-workspace")))
           ;; Fetched (never asking for a password: it fails instead), then
           ;; git's status: its branch, ahead and behind its upstream, a line
           ;; per changed file; the upstream's commit.
           (sync-script (concat "cd \"$1\" 2>/dev/null || { echo missing; exit 0; }\n"
                                "export GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND='ssh -o BatchMode=yes'\n"
                                "if ! err=$(git fetch --quiet origin 2>&1); then\n"
                                "  echo \"fetch-error $(printf '%s' \"$err\" | head -n 1)\"\n"
                                "fi\n"
                                "git status --porcelain=v2 --branch\n"
                                "echo \"upstream-sha $(git rev-parse -q --verify '@{u}' 2>/dev/null)\"\n"))
           (runs-script "GH_PAGER=cat exec gh run list -R \"$1\" -b main -L 30 --json databaseId,workflowName,status,conclusion,headSha,createdAt,url")
           ;; A failed run: its failed (or cancelled) jobs and their failed
           ;; steps, what GitHub says of each job (its annotations: "not
           ;; acquired by a runner", a cancelled job's only word), then its
           ;; log's lines saying why (each JOB, a tab, its line).
           (reason-script
            (concat "export GH_PAGER=cat\n"
                    "jobs=$(gh api \"repos/$2/actions/runs/$1/jobs\" --jq '.jobs[]"
                    " | select(.conclusion == \"failure\" or .conclusion == \"timed_out\" or .conclusion == \"cancelled\")"
                    " | \"job\\t\\(.id)\\t\\(.name)\\t\\(.conclusion)\\t\""
                    " + ([.steps[] | select(.conclusion == \"failure\") | .name] | join(\", \"))')\n"
                    "printf '%s\\n' \"$jobs\"\n"
                    "printf '%s\\n' \"$jobs\" | while IFS=\"$(printf '\\t')\" read -r tag id rest; do\n"
                    "  [ \"$tag\" = job ] || continue\n"
                    "  gh api \"repos/$2/check-runs/$id/annotations\" --jq '.[] | select(.annotation_level == \"failure\")"
                    " | \"note\\t'\"$id\"'\\t\" + (.message | gsub(\"\\n\"; \" \"))'\n"
                    "done\n"
                    "echo ---\n"
                    "gh run view \"$1\" -R \"$2\" --log-failed 2>/dev/null"
                    " | awk -F'\\t' '{ job = $1; sub(/^[^\\t]*\\t[^\\t]*\\t/, \"\");"
                    " sub(/^[0-9-]+T[0-9:.]+Z ?/, \"\");"
                    " if ($0 ~ /FAILED  |^ *(Error|ERROR)|error: |✖|exit code [0-9]|make: \\*\\*\\*|### .* with /)"
                    " { print job \"\\t\" $0; if (++n >= 40) exit } }'\n"
                    "exit 0\n")))
       (cl-labels
           ((ago (iso)
              (let ((seconds (float-time (time-subtract nil (date-to-time iso)))))
                (cond ((< seconds 60) "just now")
                      ((< seconds 3600) (format "%d min ago" (floor seconds 60)))
                      ((< seconds 86400) (format "%d h ago" (floor seconds 3600)))
                      (t (format "%d d ago" (floor seconds 86400))))))
            (failed-p (run)
              (member (alist-get 'conclusion run) '("failure" "timed_out" "startup_failure")))
            ;; As the table colours it: success, failed, running, pending.
            (state (run)
              (pcase (alist-get 'status run)
                ("completed" (pcase (alist-get 'conclusion run)
                               ("success" "success")
                               ((or "failure" "startup_failure") "failed")
                               ("timed_out" "failed (timed out)")
                               (conclusion (or conclusion "done"))))
                ("in_progress" "running")
                (_ "pending")))
            (parse-sync (out)
              (let ((ahead 0) (behind 0) (changed 0) branch upstream sha notes)
                (dolist (line (split-string out "\n" t))
                  (cond ((equal line "missing") (push "no working copy" notes))
                        ((string-prefix-p "fetch-error" line)
                         (push (concat "fetch failed: " (string-trim (substring line 11))) notes))
                        ((string-prefix-p "# branch.head " line) (setq branch (substring line 14)))
                        ((string-prefix-p "# branch.upstream " line) (setq upstream (substring line 18)))
                        ((string-match "\\`# branch.ab \\+\\([0-9]+\\) -\\([0-9]+\\)" line)
                         (setq ahead (string-to-number (match-string 1 line))
                               behind (string-to-number (match-string 2 line))))
                        ((string-prefix-p "upstream-sha " line)
                         (setq sha (string-trim (substring line 13))))
                        ((string-prefix-p "#" line))
                        (t (setq changed (1+ changed)))))
                (when (and branch (not upstream)) (push "no upstream" notes))
                (list :branch (or branch "?") :ahead ahead :behind behind :changed changed
                      :sha (and sha (not (string-empty-p sha)) sha)
                      :ok (and upstream (not notes) (= ahead 0) (= behind 0) (= changed 0))
                      :note (string-join (nreverse notes) "; "))))
            ;; Its jobs (cancelled ones said so), then the lines saying why:
            ;; GitHub's word on each job, its log's lines (a line said by
            ;; both once); why in a line: its jobs and failed tests, else its
            ;; first line.
            (parse-reason (out)
              (pcase-let ((`(,head ,log) (split-string out "^---$"))
                          (names (make-hash-table :test #'equal))
                          (jobs nil) (lines nil))
                (dolist (line (split-string (or head "") "\n" t))
                  (pcase (split-string line "\t")
                    (`("job" ,id ,name ,conclusion ,steps)
                     (puthash id name names)
                     (push (concat name (unless (equal conclusion "failure") (format " (%s)" conclusion))
                                   (unless (string-empty-p steps) (concat " › " steps)))
                           jobs))
                    (`("note" ,id . ,message)
                     (push (cons (gethash id names id) (string-trim (string-join message " "))) lines))))
                (dolist (line (split-string (or log "") "\n" t))
                  (pcase (split-string line "\t")
                    (`(,job . ,rest)
                     (push (cons job (string-trim (replace-regexp-in-string
                                                   "\\`[ \t]*##\\[error\\]" "" (string-join rest " "))))
                           lines))))
                (setq lines (seq-uniq (nreverse lines)))
                (let ((tests (seq-uniq
                              (delq nil (mapcar (lambda (line)
                                                  (and (string-match "FAILED +\\(?:[0-9]+/[0-9]+ +\\)?\\([^ ]+\\)"
                                                                     (cdr line))
                                                       (match-string 1 (cdr line))))
                                                lines)))))
                  (list :why (concat (string-join (nreverse jobs) "; ")
                                     (cond (tests (concat ": " (string-join tests ", ")))
                                           (lines (concat (and jobs ": ") (cdr (car lines))))))
                        :lines lines))))
            (render ()
              (let ((sync-rows nil) (ci-rows nil) (why-lines nil)
                    (in-sync 0) (passing 0) (failed 0) (reading 0) (pipelines 0))
                (dolist (repo repos)
                  (let* ((name (car repo))
                         (s (gethash name sync)))
                    (when s
                      (when (plist-get s :ok) (setq in-sync (1+ in-sync)))
                      (push (list name (plist-get s :branch) (if (plist-get s :ok) "✓" "✗")
                                  (plist-get s :ahead) (plist-get s :behind) (plist-get s :changed)
                                  (plist-get s :note)
                                  (unless (plist-get s :ok)
                                    (list :button "Sync"
                                          :prompt (concat "Bring {Repository} in sync with its GitHub repository"
                                                          " (on {Branch}: {Ahead} to push, {Behind} to pull,"
                                                          " {Changed} uncommitted; {Note}). Say what you'll"
                                                          " do before you commit or push."))))
                            sync-rows))
                    (dolist (run (gethash name runs))
                      (let* ((key (format "%s · %s" name (alist-get 'workflowName run)))
                             (sha (alist-get 'headSha run))
                             (reason (gethash (alist-get 'databaseId run) reasons)))
                        (setq pipelines (1+ pipelines))
                        (when (and (failed-p run) (not reason)) (setq reading (1+ reading)))
                        (cond ((failed-p run) (setq failed (1+ failed)))
                              ((equal (alist-get 'conclusion run) "success") (setq passing (1+ passing))))
                        (push (list key (state run)
                                    (concat (substring sha 0 7)
                                            (when (and s (plist-get s :sha) (not (equal sha (plist-get s :sha))))
                                              " (not the last)"))
                                    (ago (alist-get 'createdAt run))
                                    (cond ((not (failed-p run)) nil)
                                          (reason (plist-get reason :why))
                                          (t "…"))
                                    (when (failed-p run)
                                      (list :button "Fix"
                                            :prompt (concat "The {Pipeline} pipeline failed on GitHub ({Why}; its run: "
                                                            (alist-get 'url run) "). Find why, fix it, run all"
                                                            " the tests (melpazoid clean) before you commit, and"
                                                            " push again, until it's green."))))
                              ci-rows)
                        (dolist (line (plist-get reason :lines))
                          (push (list :source key :level "error"
                                      :text (format "%s: %s" (car line) (cdr line)))
                                why-lines))))))
                (agent-ui-dashboard-update dashboard "sync" :rows (nreverse sync-rows))
                (agent-ui-dashboard-update dashboard "ci" :rows (nreverse ci-rows))
                (agent-ui-dashboard-update
                 dashboard "why"
                 :lines (or (nreverse why-lines)
                            (list (list :level "info"
                                        :text (cond ((> reading 0) "Reading the failed runs' logs…")
                                                    ((> failed 0) "Their logs say nothing more: see their runs.")
                                                    (t "No pipeline failed: nothing to say."))))))
                (agent-ui-dashboard-update
                 dashboard "summary"
                 :figures (list (list :label "In sync" :value (format "%d/%d" in-sync (length repos)) :good "none"
                                      :face (if (= in-sync (length repos)) "success" "warning"))
                                (list :label "Pipelines passing" :value (format "%d/%d" passing pipelines)
                                      :good "none" :face (if (= passing pipelines) "success" "warning"))
                                (list :label "Failed" :value failed :good "none"
                                      :face (if (> failed 0) "error" "success")))))))
         (dolist (repo repos)
           (pcase-let ((`(,name ,dir ,slug) repo))
             (agent-ui-dashboard-run
              dashboard (list "sh" "-c" sync-script "sh" dir)
              (lambda (out)
                (puthash name (parse-sync out) sync)
                (render))
              :component "sync" :timeout 90)
             (agent-ui-dashboard-run
              dashboard (list "sh" "-c" runs-script "sh" slug)
              (lambda (list)
                ;; gh lists the newest first: each workflow's first, its last.
                (let ((seen nil) (last nil))
                  (dolist (run (if (listp list) list nil))
                    (unless (member (alist-get 'workflowName run) seen)
                      (push (alist-get 'workflowName run) seen)
                      (push run last)))
                  (setq last (sort last (lambda (a b) (string< (alist-get 'workflowName a)
                                                               (alist-get 'workflowName b)))))
                  (puthash name last runs)
                  (dolist (run last)
                    (let ((id (alist-get 'databaseId run)))
                      (when (and (failed-p run) (not (gethash id reasons)))
                        (agent-ui-dashboard-run
                         dashboard (list "sh" "-c" reason-script "sh" (number-to-string id) slug)
                         (lambda (out)
                           (puthash id (parse-reason out) reasons)
                           (render))
                         :component "why" :timeout 120)))))
                (render))
              :component "ci" :timeout 60))))))))
