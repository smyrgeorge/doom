;;; tests/unit/test-agent-shell-beads.el -*- lexical-binding: t; -*-
;; config/agent-shell/beads.el: a project's Beads issues in its Claude Code
;; sessions. What Claude is told (in a project with .beads/ only, Beads' guide
;; after), the issues open in Emacs refreshed after Claude's bd commands, an
;; issue into the prompt (C-c C-i in agent-shell, from a picker drawing them as
;; the issue list does, grouped; C-c C-a on an issue). No
;; agent: agent-shell's prompt and subscriptions are stubbed; bd is the real
;; one where it's needed (skipped without it), in a temp git repo with a temp
;; HOME.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(require 'evil)
(load (expand-file-name "beads-autoloads" (file-name-directory (locate-library "beads"))) nil t)
(+test-load "config/emacs/childframe" "config/banner" "config/webkit" "config/excalidraw"
            "config/agent-shell" "config/beads")
(require 'agent-shell)
(require 'beads)
(require 'beads-detail)

;; ====== HELPERS ======

(defun +test-asb--dir (&optional beads)
  "A new folder, by its true name; with a .beads/ folder if BEADS."
  (let ((dir (file-name-as-directory (file-truename (make-temp-file (+test-tmp-file "asb-") t)))))
    (when beads
      (make-directory (expand-file-name ".beads" dir)))
    dir))

(defun +test-asb--run (program &rest args)
  (with-temp-buffer
    (unless (zerop (apply #'call-process program nil t nil args))
      (error "%s %s: %s" program (string-join args " ") (buffer-string)))
    (buffer-string)))

(defmacro +test-asb-with-bd (&rest body)
  "BODY in a new git repo tracking its issues with bd (`default-directory',
also `root'), with a temp HOME; skipped without bd."
  (declare (indent 0))
  `(progn
     (unless (executable-find "bd")
       (ert-skip "No bd (scripts/tools.sh installs it)"))
     (let* ((home (+test-asb--dir))
            (root (+test-asb--dir))
            (process-environment
             (append (list (concat "HOME=" home)
                           (concat "GIT_CONFIG_GLOBAL=" home ".gitconfig")
                           "GIT_CONFIG_NOSYSTEM=1"
                           (concat "XDG_CONFIG_HOME=" home ".config")
                           "BD_ACTOR=Tester")
                     process-environment))
            (default-directory root))
       (with-temp-file (expand-file-name ".gitconfig" home)
         (insert "[user]\n\tname = Tester\n\temail = tester@example.invalid\n"
                 "[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n"))
       (+test-asb--run "git" "init" "-q")
       ;; As SPC o i inits (`+my/beads-init-command'): no files for agents
       ;; (a plain bd init adds Claude Code's SessionStart hook running bd
       ;; prime: Beads' guide then comes from there, see guide-once).
       (+test-bd-init "--quiet" "--skip-agents" "--prefix" "t")
       (cl-letf (((symbol-function 'agent-shell-cwd) (lambda () root)))
         ,@body))))

(defun +test-asb--shell (dir)
  "A buffer standing for an agent-shell in DIR (its mode only, no agent)."
  (let ((buffer (generate-new-buffer "*test agent-shell*")))
    (with-current-buffer buffer
      (setq-local major-mode 'agent-shell-mode)
      (setq default-directory dir))
    buffer))

;; ====== KEYS ======

(ert-deftest agent-shell-beads/keys ()
  "C-c C-i (SPC m i) in agent-shell; C-c C-a (SPC m a) on an issue."
  (should (eq (lookup-key agent-shell-mode-map (kbd "C-c C-i")) #'+my/agent-shell-beads-insert))
  (should (eq (lookup-key (evil-get-auxiliary-keymap agent-shell-mode-map 'normal) (kbd "SPC m i"))
              #'+my/agent-shell-beads-insert))
  (dolist (map (list beads-list-mode-map beads-detail-mode-map beads-detail-vui-mode-map))
    (should (eq (lookup-key map (kbd "C-c C-a")) #'+my/agent-shell-beads-send)))
  (should (eq (lookup-key (evil-get-auxiliary-keymap beads-list-mode-map 'normal) (kbd "SPC m a"))
              #'+my/agent-shell-beads-send))
  ;; Theirs stay: agent-shell's C-c C-c, the list's menu.
  (should (eq (lookup-key agent-shell-mode-map (kbd "C-c C-c")) #'agent-shell-interrupt))
  (should (eq (lookup-key beads-list-mode-map (kbd "C-c m")) #'beads-menu))
  (should (commandp #'+my/agent-shell-beads-insert))
  (should (commandp #'+my/agent-shell-beads-send)))

;; ====== WHAT CLAUDE IS TOLD ======

(ert-deftest agent-shell-beads/context-only-where-beads-is ()
  (let ((plain (+test-asb--dir)))
    (cl-letf (((symbol-function 'agent-shell-cwd) (lambda () plain)))
      (should-not (+my/agent-shell-beads-context))))
  (should (memq #'+my/agent-shell-beads-context +my/agent-shell-context-functions))
  ;; After the theme's line.
  (should (eq (car +my/agent-shell-context-functions) #'+my/agent-shell-theme-context)))

(ert-deftest agent-shell-beads/context-with-beads-guide ()
  (+test-asb-with-bd
    (let ((text (+my/agent-shell-beads-context)))
      (should (string-prefix-p +my/agent-shell-beads-context text))
      ;; bd prime's guide after it.
      (should (string-match-p "bd ready" text))
      (should (> (length text) (+ (length +my/agent-shell-beads-context) 500))))
    (let ((+my/agent-shell-beads-prime nil))
      (should (equal (+my/agent-shell-beads-context) +my/agent-shell-beads-context)))))

(ert-deftest agent-shell-beads/guide-once ()
  "A project whose Claude Code settings run bd prime as a session starts (a
SessionStart hook, as this config's own) gets the paragraph alone: the
guide comes from there; read from the project's settings, its local ones,
the user's (doom-zoa). Claude Code's only: another agent gets the guide."
  ;; This config's own.
  (should (+my/agent-shell-beads--primed-p +test-root))
  (+test-asb-with-bd
    (let* ((process-environment (cons (concat "CLAUDE_CONFIG_DIR=" (+test-asb--dir))
                                      process-environment))
           (hook (concat "{\"hooks\":{\"SessionStart\":[{\"matcher\":\"\",\"hooks\":"
                         "[{\"type\":\"command\",\"command\":\"bd prime --hook-json\"}]}]}}"))
           (project (expand-file-name ".claude/settings.json" root))
           (others (concat "{\"hooks\":{\"SessionStart\":[{\"hooks\":[{\"type\":\"command\","
                           "\"command\":\"echo hi\"}]}],\"Stop\":[{\"hooks\":"
                           "[{\"type\":\"command\",\"command\":\"bd prime\"}]}]},"
                           "\"permissions\":{\"allow\":[],\"deny\":null}}")))
      ;; No settings: the guide.
      (should-not (+my/agent-shell-beads--primed-p root))
      (should (> (length (+my/agent-shell-beads-context))
                 (+ (length +my/agent-shell-beads-context) 500)))
      ;; Other hooks, bd prime at another moment: the guide still.
      (make-directory (file-name-directory project))
      (with-temp-file project (insert others))
      (should-not (+my/agent-shell-beads--primed-p root))
      ;; Run as a session starts, from any of the three: the paragraph alone.
      (dolist (file (list project
                          (expand-file-name ".claude/settings.local.json" root)
                          (expand-file-name "settings.json" (getenv "CLAUDE_CONFIG_DIR"))))
        (let ((before (and (file-exists-p file)
                           (with-temp-buffer (insert-file-contents file) (buffer-string)))))
          (with-temp-file file (insert hook))
          (should (+my/agent-shell-beads--primed-p root))
          (should (equal (+my/agent-shell-beads-context) +my/agent-shell-beads-context))
          (if before
              (with-temp-file file (insert before))
            (delete-file file))))
      ;; Another agent reads none of them: the guide, primed or not.
      (with-temp-file project (insert hook))
      (let ((+my/agent-shell-context-config '((:identifier . codex))))
        (should (> (length (+my/agent-shell-beads-context))
                   (+ (length +my/agent-shell-beads-context) 500))))
      (let ((+my/agent-shell-context-config '((:identifier . claude-code))))
        (should (equal (+my/agent-shell-beads-context) +my/agent-shell-beads-context)))
      (with-temp-file project (insert others))
      (should-not (+my/agent-shell-beads--primed-p root))
      ;; Settings that aren't JSON: as none.
      (with-temp-file (expand-file-name ".claude/settings.local.json" root)
        (insert "{not json"))
      (should-not (+my/agent-shell-beads--primed-p root)))))

(ert-deftest agent-shell-beads/a-crew-s-agent-s-guide ()
  "scripts/beads-prime.sh, this config's SessionStart hook: bd prime outside a
crew; in one, a guide without bd's claim and close, the memories after it.
An agent that reads no such settings is given the same (doom-ezai)."
  (let ((script (expand-file-name "scripts/beads-prime.sh" +test-root))
        (moves "--claim\\|bd close\\|bd unclaim\\|--assignee\\|bd defer"))
    (should (string-search "/scripts/beads-prime.sh"
                           (with-temp-buffer
                             (insert-file-contents (expand-file-name ".claude/settings.json" +test-root))
                             (buffer-string))))
    (+test-asb-with-bd
      (+test-asb--run "bd" "remember" "--key" "a-fact" "The lexer is slow")
      (let ((run (lambda (name &rest args)
                   (let ((process-environment (cons (concat "AGENT_WORKSPACE_AGENT" (and name (concat "=" name)))
                                                    process-environment)))
                     (apply #'+test-asb--run script args)))))
        (let ((outside (funcall run nil)))
          (should (string-match-p "bd close" outside))
          (should (string-search "The lexer is slow" outside)))
        ;; Its arguments go to bd prime.
        (should (string-prefix-p "{" (funcall run nil "--hook-json")))
        (let ((crew (funcall run "ada" "--hook-json")))
          (should (string-prefix-p "# Beads, in a crew" crew))
          (should-not (string-match-p moves crew))
          (should (string-search "agent-workspace finish" crew))
          (should (string-search "The lexer is slow" crew))))
      (let ((+my/agent-shell-context-config '((:identifier . codex))))
        (cl-letf (((symbol-function '+my/agent-workspace-agent-context) (lambda () "You are ada.")))
          (let ((text (+my/agent-shell-beads-context)))
            (should (string-search "# Beads, in a crew" text))
            (should-not (string-match-p moves text))))
        (cl-letf (((symbol-function '+my/agent-workspace-agent-context) #'ignore))
          (should (string-match-p "bd close" (+my/agent-shell-beads-context))))))))

(ert-deftest agent-shell-beads/context-in-the-system-prompt ()
  "A session started in the project: what it's told has it, after the
editor's text."
  (+test-asb-with-bd
    (let ((text (+my/agent-shell-context-text)))
      (should (string-prefix-p +my/agent-shell-context text))
      (should (string-match-p (regexp-quote +my/agent-shell-beads-context) text)))))

(ert-deftest agent-shell-beads/context-text-is-clean ()
  (should-not (string-match-p "  \\|\\\\\n\\| $" +my/agent-shell-beads-context))
  (should (string-match-p "bd show ID" +my/agent-shell-beads-context))
  (should (string-match-p "Never run bd edit" +my/agent-shell-beads-context)))

;; ====== EMACS FOLLOWS CLAUDE'S CHANGES ======

(ert-deftest agent-shell-beads/bd-commands-recognised ()
  (dolist (command '("bd list" "bd" "bd close t-1 --reason done" "cd x && bd ready --json"
                     "true; bd show t-2" "(bd ready)" "echo $(bd q New)" "x | bd create --stdin"
                     ;; Wrapped by a shell, as agent-shell writes an argv
                     ;; (doom-djc.30).
                     "bash -lc \"bd list --json\"" "sh -c 'bd ready'" "bash -lc \"bd\""))
    (should (string-match-p +my/agent-shell-beads--command-regexp command)))
  (dolist (command '("ls" "abd list" "./bdx" "git log -- bd.el" "rg bdtest" "echo \"bdx\"" "grep 'bd\\.el'"))
    (should-not (string-match-p +my/agent-shell-beads--command-regexp command))))

(defun +test-asb--event (status command)
  `((:event . tool-call-update)
    (:data . ((:tool-call-id . "1")
              (:tool-call . ((:status . ,status) (:command . ,command)))))))

(ert-deftest agent-shell-beads/a-bd-command-done-refreshes-soon ()
  (let (scheduled (+my/agent-shell-beads--refresh-timers (make-hash-table :test #'equal)))
    (cl-letf (((symbol-function 'run-at-time)
               (lambda (_time _repeat fn &rest args) (push (cons fn args) scheduled) 'timer))
              ((symbol-function 'timerp) (lambda (x) (eq x 'timer)))
              ((symbol-function 'cancel-timer) (lambda (_) (pop scheduled))))
      ;; Running, or not bd: nothing.
      (+my/agent-shell-beads--tool-call "/p/" (+test-asb--event "in_progress" "bd close t-1"))
      (+my/agent-shell-beads--tool-call "/p/" (+test-asb--event "completed" "ls"))
      (+my/agent-shell-beads--tool-call "/p/" (+test-asb--event "completed" nil))
      (should-not scheduled)
      ;; Done (or failed): once, for a burst.
      (+my/agent-shell-beads--tool-call "/p/" (+test-asb--event "completed" "bd close t-1"))
      (+my/agent-shell-beads--tool-call "/p/" (+test-asb--event "failed" "bd update t-2 --claim"))
      (should (equal scheduled '((+my/agent-shell-beads-refresh "/p/")))))))

;; doom-o5t.12
(ert-deftest agent-shell-beads/each-project-refreshed-once-for-its-burst ()
  "bd commands in two projects' sessions within 0.3 s: both projects'
issues refreshed (one timer for all refreshed the last one's only); a burst
in one, once."
  (let ((+my/agent-shell-beads--refresh-timers (make-hash-table :test #'equal))
        refreshed)
    (cl-letf (((symbol-function '+my/agent-shell-beads--buffers)
               (lambda (root) (push root refreshed) nil)))
      (+my/agent-shell-beads--tool-call "/a/proj-one/" (+test-asb--event "completed" "bd close x-1"))
      (+my/agent-shell-beads--tool-call "/b/proj-two/" (+test-asb--event "completed" "bd list"))
      (+my/agent-shell-beads--tool-call "/b/proj-two/" (+test-asb--event "completed" "bd ready"))
      (let ((end (+ (float-time) 1)))
        (while (< (float-time) end)
          (accept-process-output nil 0.05))))
    (should (equal (sort refreshed #'string<) '("/a/proj-one/" "/b/proj-two/")))
    (should (zerop (hash-table-count +my/agent-shell-beads--refresh-timers)))))

(ert-deftest agent-shell-beads/refresh-the-project-s-issues-only ()
  (let* ((here (+test-asb--dir t))
         (there (+test-asb--dir t))
         refreshed
         (mine (generate-new-buffer "*Beads: here*"))
         (mine-detail (generate-new-buffer "*Beads Detail: here*"))
         (theirs (generate-new-buffer "*Beads: there*")))
    (unwind-protect
        (progn
          (with-current-buffer mine (beads-list-mode) (setq default-directory here))
          (with-current-buffer mine-detail (beads-detail-mode) (setq default-directory (concat here "sub/")))
          (with-current-buffer theirs (beads-list-mode) (setq default-directory there))
          ;; In the background (config/beads/refresh.el).
          (cl-letf (((symbol-function '+my/beads-refresh-async)
                     (lambda (buffer &optional silent) (when silent (push buffer refreshed)))))
            (+my/agent-shell-beads-refresh here))
          (should (equal (sort (mapcar #'buffer-name refreshed) #'string<)
                         (list (buffer-name mine-detail) (buffer-name mine)))))
      (mapc #'kill-buffer (list mine mine-detail theirs)))))

(ert-deftest agent-shell-beads/a-refresh-error-stays-quiet ()
  "A list that can't refresh (bd failing): the others still are."
  (let* ((here (+test-asb--dir t))
         (a (generate-new-buffer "*Beads: a*"))
         (b (generate-new-buffer "*Beads: b*"))
         refreshed)
    (unwind-protect
        (progn
          (dolist (buffer (list a b))
            (with-current-buffer buffer (beads-list-mode) (setq default-directory here)))
          (cl-letf (((symbol-function '+my/beads-refresh-async)
                     (lambda (buffer &optional _silent)
                       (if (eq buffer a) (error "bd failed") (push buffer refreshed)))))
            (+my/agent-shell-beads-refresh here))
          (should (equal refreshed (list b))))
      (mapc #'kill-buffer (list a b)))))

(ert-deftest agent-shell-beads/sessions-watch-where-beads-is ()
  (should (memq #'+my/agent-shell-beads--watch-h agent-shell-mode-hook))
  (let (subscribed)
    (cl-letf (((symbol-function 'agent-shell-subscribe-to)
               (lambda (&rest args) (push args subscribed))))
      (let ((shell (+test-asb--shell (+test-asb--dir))))
        (with-current-buffer shell
          (cl-letf (((symbol-function 'agent-shell-cwd) (lambda () default-directory)))
            (+my/agent-shell-beads--watch-h)))
        (kill-buffer shell))
      (should-not subscribed)
      (let ((shell (+test-asb--shell (+test-asb--dir t))))
        (with-current-buffer shell
          (cl-letf (((symbol-function 'agent-shell-cwd) (lambda () default-directory)))
            (+my/agent-shell-beads--watch-h)))
        (should (eq (plist-get (car subscribed) :shell-buffer) shell))
        (should (eq (plist-get (car subscribed) :event) 'tool-call-update))
        (kill-buffer shell)))))

;; ====== AN ISSUE INTO THE PROMPT ======

(defun +test-asb--offered (table)
  "What TABLE (a completion table) offers, in its order: (GROUP-TITLE
CANDIDATE) each."
  (let ((group (alist-get 'group-function (cdr (funcall table "" nil 'metadata)))))
    (mapcar (lambda (candidate) (list (funcall group candidate nil) candidate))
            (all-completions "" table))))

(ert-deftest agent-shell-beads/insert-picks-an-open-issue-ready-first ()
  "The open issues, grouped: Ready (nothing open blocking it), In progress,
Blocked; each id and title; the one picked into the prompt."
  (+test-asb-with-bd
    (let* ((blocked (alist-get 'id (beads-client-create "Blocked one" :priority 0)))
           (blocker (alist-get 'id (beads-client-create "Blocker" :priority 3)))
           (started (alist-get 'id (beads-client-create "Started" :priority 1)))
           (closed (alist-get 'id (beads-client-create "Done already")))
           (shell (+test-asb--shell root))
           offered inserted)
      (beads-client-request "dep_add" `((from_id . ,blocked) (to_id . ,blocker)))
      (beads-client-update started :status "in_progress")
      (beads-client-close closed "done")
      (unwind-protect
          (cl-letf (((symbol-function 'completing-read)
                     (lambda (_prompt table &rest _)
                       (setq offered (+test-asb--offered table))
                       (cadr (car offered))))
                    ((symbol-function 'agent-shell-insert)
                     (lambda (&rest args) (push args inserted))))
            (with-current-buffer shell
              (+my/agent-shell-beads-insert))
            (should (equal (mapcar #'car offered) '("Ready" "In progress" "Blocked")))
            (should (string-match-p (format "\\`%s +Blocker\\'" (regexp-quote blocker)) (cadr (nth 0 offered))))
            (should (string-prefix-p started (cadr (nth 1 offered))))
            (should (string-prefix-p blocked (cadr (nth 2 offered))))
            (should (equal (plist-get (car inserted) :text) (format "Beads issue %s: Blocker" blocker)))
            (should (eq (plist-get (car inserted) :shell-buffer) shell)))
        (kill-buffer shell)))))

(defconst +test-asb--issues
  '(((id . "t-1") (title . "Parser rewrite") (status . "open") (priority . 1) (issue_type . "epic")
     (labels . ["parser"]))
    ((id . "t-1.1") (title . "Precedence climbing") (status . "closed") (priority . 2) (issue_type . "task")
     (parent . "t-1"))
    ((id . "t-1.2") (title . "Recover from syntax errors") (status . "in_progress") (priority . 1)
     (issue_type . "feature") (parent . "t-1") (assignee . "ada"))
    ((id . "t-2") (title . "Crash on an empty file") (status . "open") (priority . 0) (issue_type . "bug")
     (labels . ["crash" "parser"]))
    ((id . "t-3") (title . "Release 2.0") (status . "open") (priority . 2) (issue_type . "task")
     (dependencies . (((type . "blocks") (depends_on_id . "t-2")))))
    ((id . "t-4") (title . "Typo in --help") (status . "deferred") (priority . 3) (issue_type . "chore")))
  "Issues as bd lists them: an epic with two issues (one closed), a P0 bug,
one it blocks, a deferred one.")

(ert-deftest agent-shell-beads/the-picker-s-rows ()
  "Each open issue as the issue list draws it: its status icon (blocked: by
how many), priority badge and type, its id a column; after its title an
epic's progress, its labels as tags, who has it. Grouped, P0 first in each."
  (let* ((picker (+my/agent-shell-beads--picker +test-asb--issues))
         (rows (plist-get picker :rows))
         (row (lambda (id) (seq-find (lambda (row) (equal (alist-get 'id (nth 1 row)) id)) rows))))
    (should (equal (mapcar (lambda (row) (alist-get 'id (nth 1 row))) rows)
                   '("t-2" "t-1" "t-1.2" "t-3" "t-4")))
    (should (equal (mapcar (lambda (row) (nth 2 row)) rows) '(ready ready in_progress blocked deferred)))
    ;; The ids a column, the title after.
    (should (equal (car (funcall row "t-2")) "t-2    Crash on an empty file"))
    (should (equal (car (funcall row "t-1.2")) "t-1.2  Recover from syntax errors"))
    ;; Status, priority, type: the list's own.
    (should (string-prefix-p "○" (nth 3 (funcall row "t-2"))))
    (should (string-match-p " P0 " (nth 3 (funcall row "t-2"))))
    (should (string-prefix-p "◔" (nth 3 (funcall row "t-1.2"))))
    (should (string-prefix-p "⊘1" (nth 3 (funcall row "t-3"))))
    (should (string-prefix-p "◇" (nth 3 (funcall row "t-4"))))
    ;; The prefixes as wide as each other: the ids line up.
    (should (= (length (seq-uniq (mapcar (lambda (row) (string-width (nth 3 row))) rows))) 1))
    ;; After the title: an epic's progress, the labels, who has it.
    (should (equal (substring-no-properties (nth 4 (funcall row "t-1"))) "1/2  parser "))
    (should (equal (substring-no-properties (nth 4 (funcall row "t-2"))) " crash   parser "))
    (should (equal (substring-no-properties (nth 4 (funcall row "t-1.2"))) "ada"))
    (should (eq (get-text-property 0 'face (nth 4 (funcall row "t-1.2"))) 'shadow))
    (should (equal (nth 4 (funcall row "t-3")) ""))))

(ert-deftest agent-shell-beads/the-picker-s-rows-fit ()
  "A row as wide as the minibuffer: a long title cut with … so its tags show;
the title left under 20 columns, the tags dropped first. Its group found
from the text cut too."
  (let* ((picker (+my/agent-shell-beads--picker +test-asb--issues))
         (candidate "t-2    Crash on an empty file")
         (fits (lambda (width) (+my/agent-shell-beads--fit picker candidate width)))
         (table (+my/agent-shell-beads--table picker))
         (group (alist-get 'group-function (cdr (funcall table "" nil 'metadata)))))
    ;; Room for all of it.
    (pcase-let ((`(,text ,prefix ,suffix) (funcall fits 120)))
      (should (equal text candidate))
      (should (equal (substring-no-properties suffix) "   crash   parser "))
      (should (string-prefix-p "○" prefix)))
    ;; Narrower (the widths from its row's: its type a word in a terminal,
    ;; an icon in a graphic frame): the title cut, the tags kept, the row
    ;; its width.
    (pcase-let* ((`(,_ ,prefix ,suffix) (funcall fits 200))
                 (around (+ (string-width prefix) (string-width suffix) (length "t-2    "))))
      (pcase-let ((`(,text ,_ ,kept) (funcall fits (+ around 21))))
        (should (string-suffix-p "…" text))
        (should (equal kept suffix))
        (should (= (+ (string-width prefix) (string-width text) (string-width kept)) (+ around 21)))
        (should (equal (funcall group text nil) "Ready")))
      ;; The title would be left under 20 columns: the tags dropped, the
      ;; title whole again.
      (pcase-let ((`(,text ,_ ,kept) (funcall fits (+ around 19))))
        (should (equal kept ""))
        (should (equal text candidate)))
      ;; Narrower still: the title cut, the row its width.
      (pcase-let ((`(,text ,_ ,kept) (funcall fits (+ (string-width prefix) 20))))
        (should (equal kept ""))
        (should (string-suffix-p "…" text))
        (should (= (+ (string-width prefix) (string-width text)) (+ (string-width prefix) 20)))))))

(ert-deftest agent-shell-beads/insert-says-why-not ()
  (should-error (with-temp-buffer (+my/agent-shell-beads-insert)) :type 'user-error)
  (let ((shell (+test-asb--shell (+test-asb--dir))))
    (unwind-protect
        (with-current-buffer shell
          (cl-letf (((symbol-function 'agent-shell-cwd) (lambda () default-directory)))
            (let ((err (should-error (+my/agent-shell-beads-insert) :type 'user-error)))
              (should (string-match-p "bd init" (cadr err))))))
      (kill-buffer shell))))

(ert-deftest agent-shell-beads/send-the-issue-at-point ()
  (let ((shell (+test-asb--shell (+test-asb--dir t)))
        inserted)
    (unwind-protect
        (cl-letf (((symbol-function 'agent-shell--shell-buffer) (lambda (&rest _) shell))
                  ((symbol-function 'agent-shell-insert) (lambda (&rest args) (push args inserted))))
          ;; The list: the issue at point.
          (with-temp-buffer
            (beads-list-mode)
            (cl-letf (((symbol-function 'beads-list--get-issue-at-point)
                       (lambda () '((id . "t-7") (title . "Fix it")))))
              (+my/agent-shell-beads-send)))
          (should (equal (car inserted) (list :text "Beads issue t-7: Fix it" :shell-buffer shell)))
          ;; An issue's buffer: the issue shown.
          (with-temp-buffer
            (beads-detail-mode)
            (setq-local beads-detail--current-issue '((id . "t-8") (title . "Shown")))
            (+my/agent-shell-beads-send))
          (should (equal (plist-get (car inserted) :text) "Beads issue t-8: Shown")))
      (kill-buffer shell))))

(ert-deftest agent-shell-beads/send-says-why-not ()
  ;; No issue there.
  (with-temp-buffer
    (beads-list-mode)
    (cl-letf (((symbol-function 'beads-list--get-issue-at-point) #'ignore))
      (should-error (+my/agent-shell-beads-send) :type 'user-error)))
  ;; No session in the project.
  (with-temp-buffer
    (beads-list-mode)
    (cl-letf (((symbol-function 'beads-list--get-issue-at-point) (lambda () '((id . "t-1") (title . "T"))))
              ((symbol-function 'agent-shell--shell-buffer) #'ignore))
      (let ((err (should-error (+my/agent-shell-beads-send) :type 'user-error)))
        (should (string-match-p "SPC o c" (cadr err)))))))
