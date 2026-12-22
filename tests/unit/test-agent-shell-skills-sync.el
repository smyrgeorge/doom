;;; tests/unit/test-agent-shell-skills-sync.el -*- lexical-binding: t; -*-
;; config/agent-shell/skills-sync.el: the skill repositories of the manifest
;; (.agent-skills/skills.eld, then .local/skills.eld, merged by name)
;; cloned and pulled, fast-forward only, in the background; a summary
;; listing each one's new commits, the ones cloned, the ones that failed;
;; the skills read again. And cmd/skills sync, the
;; same from a shell, in a batch Emacs of its own. Real git, on temp
;; repositories ("remotes" cloned by path), a temp global gitconfig; never
;; the user's Emacs (cmd/skills's emacsclient a stub).

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(+test-load "config/agent-shell")
(require 'agent-shell)

(defconst +test-sks--script (expand-file-name "cmd/skills" +test-root))

(defun +test-sks--git (dir &rest args)
  "git ARGS in DIR, its output; an error if it fails."
  (let ((default-directory (file-name-as-directory dir)))
    (with-temp-buffer
      (unless (zerop (apply #'call-process "git" nil t nil args))
        (error "git %s: %s" (string-join args " ") (buffer-string)))
      (string-trim (buffer-string)))))

(defun +test-sks--commit (repo message &optional files)
  "A commit in REPO, MESSAGE its message, FILES (each (PATH . TEXT)) its
change (else a line added to a file of its own)."
  (pcase-dolist (`(,path . ,text) (or files `(("log.txt" . ,(concat message "\n")))))
    (let ((file (expand-file-name path repo)))
      (make-directory (file-name-directory file) t)
      (with-temp-buffer
        (when (file-exists-p file) (insert-file-contents file))
        (goto-char (point-max))
        (insert text)
        (write-region nil nil file nil 'silent))))
  (+test-sks--git repo "add" "-A")
  (+test-sks--git repo "commit" "-qm" message))

(defun +test-sks--skill-md (name)
  (format "---\nname: %s\ndescription: The %s skill.\n---\n" name name))

(defmacro +test-sks--with-remotes (&rest body)
  "BODY with git set up (a temp global gitconfig, no prompt), `remote' a
skill repository to clone (main: a skill, tdd; dev: one more, dev-only),
`skills-dir' the skill repositories' folder (empty but for a manifest
written with `+test-sks--manifest'), `local-manifest' your manifest
\(.local/skills.eld, missing until `+test-sks--local-manifest' writes it;
cmd/skills's SKILLS_LOCAL), nothing read, no sync running."
  (declare (indent 0))
  `(let* ((tmp (file-name-as-directory (file-truename (make-temp-file "skills-sync-" t))))
          (remote (expand-file-name "remote" tmp))
          (skills-dir (file-name-as-directory (expand-file-name "dot-skills" tmp)))
          (local-manifest (expand-file-name "dot-local/skills.eld" tmp))
          (process-environment
           (append (list (concat "GIT_CONFIG_GLOBAL=" tmp "gitconfig")
                         "GIT_CONFIG_NOSYSTEM=1" "GIT_TERMINAL_PROMPT=0"
                         (concat "SKILLS_LOCAL=" local-manifest))
                   process-environment))
          (+my/agent-shell-skill-repositories-directory skills-dir)
          (+my/agent-shell-skill-repositories-local-manifest local-manifest)
          (+my/agent-shell-skills-directory (expand-file-name "no-skills/" tmp))
          (+my/agent-shell--skills-cache nil)
          (+my/agent-shell--skills-syncing nil))
     (ignore remote)
     (make-directory (file-name-directory local-manifest))
     (with-temp-file (concat tmp "gitconfig")
       (insert "[user]\n\tname = Tester\n\temail = tester@example.invalid\n"
               "[init]\n\tdefaultBranch = main\n[commit]\n\tgpgsign = false\n"))
     (make-directory remote)
     (make-directory skills-dir)
     (+test-sks--git remote "init" "-q")
     (+test-sks--commit remote "Add tdd" `(("skills/eng/tdd/SKILL.md" . ,(+test-sks--skill-md "tdd"))))
     (+test-sks--git remote "checkout" "-qb" "dev")
     (+test-sks--commit remote "Add dev-only" `(("skills/eng/dev-only/SKILL.md" . ,(+test-sks--skill-md "dev-only"))))
     (+test-sks--git remote "checkout" "-q" "main")
     (unwind-protect (progn ,@body)
       (delete-directory tmp t))))

(defun +test-sks--manifest (text)
  "The manifest of the skill repositories, TEXT."
  (with-temp-file (expand-file-name "skills.eld" +my/agent-shell-skill-repositories-directory)
    (insert text)))

(defun +test-sks--local-manifest (text)
  "Your manifest of skill repositories, .local/skills.eld, TEXT."
  (with-temp-file +my/agent-shell-skill-repositories-local-manifest
    (insert text)))

(defun +test-sks--sync ()
  "A sync, waited for (60 s at most): how each repository went."
  (let (done)
    (+my/agent-shell--skills-sync-start (lambda (results) (setq done (list results))))
    (with-timeout (60 (error "The sync didn't end in 60 s"))
      (while (not done) (accept-process-output nil 0.05)))
    (car done)))

(defun +test-sks--how (results)
  "RESULTS, each (NAME STATUS COMMITS ERROR?), ERROR? whether it has one."
  (mapcar (lambda (result)
            (list (plist-get result :name) (plist-get result :status)
                  (mapcar (lambda (commit) (replace-regexp-in-string "\\`[0-9a-f]+ " "" commit))
                          (plist-get result :commits))
                  (and (plist-get result :error) t)))
          results))

(ert-deftest agent-shell-skills-sync/clones-the-missing ()
  "The manifest's repositories missing: cloned, on their :branch if they
have one, the commit each is at said. One that can't be (a wrong :url, no
:url, a name that isn't a folder's): failed, saying why, nothing made
outside the folder."
  (+test-sks--with-remotes
    (+test-sks--manifest (format "((acme :url %S)
 (devy :url %S :branch \"dev\" :prefix \"dv-\")
 (gone :url %S)
 (nourl :prefix \"x-\")
 (\"../evil\" :url %S))" remote remote (expand-file-name "no-such-repo" tmp) remote))
    (let ((results (+test-sks--sync)))
      (should (equal (+test-sks--how results)
                     '(("acme" cloned ("Add tdd") nil)
                       ("devy" cloned ("Add dev-only") nil)
                       ("gone" failed nil t)
                       ("nourl" failed nil t)
                       ("../evil" failed nil t))))
      (should (string-match-p "No :url" (plist-get (nth 3 results) :error)))
      (should (string-match-p "isn't a folder's name" (plist-get (nth 4 results) :error))))
    (should (equal (+test-sks--git (expand-file-name "devy" skills-dir) "rev-parse" "--abbrev-ref" "HEAD") "dev"))
    (should (equal (+test-sks--git (expand-file-name "acme" skills-dir) "rev-parse" "--abbrev-ref" "HEAD") "main"))
    (should-not (file-exists-p (expand-file-name "evil" tmp)))
    (should-not (file-exists-p (expand-file-name "gone" skills-dir)))
    (should-not +my/agent-shell--skills-syncing)))

(ert-deftest agent-shell-skills-sync/pulls-fast-forward-only ()
  "Repositories there: pulled, their new commits listed (newest first), one
with none up to date; one that can't fast-forward (a commit of its own)
failed, left as it was."
  (+test-sks--with-remotes
    (+test-sks--manifest (format "((acme :url %S) (same :url %S) (diverged :url %S))" remote remote remote))
    (should (equal (mapcar (lambda (r) (plist-get r :status)) (+test-sks--sync)) '(cloned cloned cloned)))
    (let* ((diverged (expand-file-name "diverged" skills-dir))
           (local (progn (+test-sks--commit diverged "A commit of its own")
                         (+test-sks--git diverged "rev-parse" "HEAD"))))
      (+test-sks--commit remote "Add grilling" `(("skills/pro/grilling/SKILL.md" . ,(+test-sks--skill-md "grilling"))))
      (+test-sks--commit remote "Fix tdd" `(("skills/eng/tdd/SKILL.md" . "More.\n")))
      (+test-sks--git (expand-file-name "same" skills-dir) "pull" "-q")
      (let ((results (+test-sks--sync)))
        (should (equal (+test-sks--how results)
                       '(("acme" updated ("Fix tdd" "Add grilling") nil)
                         ("same" current nil nil)
                         ("diverged" failed nil t))))
        (should (string-match-p "fast-forward" (plist-get (nth 2 results) :error))))
      (should (equal (+test-sks--git diverged "rev-parse" "HEAD") local))
      (should (file-exists-p (expand-file-name "acme/skills/pro/grilling/SKILL.md" skills-dir))))))

(ert-deftest agent-shell-skills-sync/summary ()
  "The summary: how many went how, then each repository: the commit a
cloned one is at, an updated one's new commits (each), the error of one
that failed; where there were new commits, to read them before using
their skills."
  (let ((+my/agent-shell-skill-repositories-directory "/x/.agent-skills/")
        (+my/agent-shell-skill-repositories-local-manifest "/x/.local/skills.eld"))
    (should (equal (+my/agent-shell--skills-sync-summary
                    '((:name "acme" :status cloned :commits ("aaa1111 First"))
                      (:name "more" :status updated :commits ("bbb2222 Second" "ccc3333 Third"))
                      (:name "one" :status updated :commits ("ddd4444 Fourth"))
                      (:name "same" :status current :commits nil)
                      (:name "gone" :status failed :error "fatal: Not possible to fast-forward, aborting.\nhint: x")))
                   "Skill repositories (/x/.agent-skills/): 1 cloned, 2 with new commits, 1 up to date, 1 failed.

acme: cloned, at aaa1111 First

more: 2 new commits
  bbb2222 Second
  ccc3333 Third

one: 1 new commit
  ddd4444 Fourth

same: up to date

gone: failed, left as it was
  fatal: Not possible to fast-forward, aborting.
  hint: x

New commits bring new instructions to your agents: read them before you use their skills (git -C /x/.agent-skills/NAME show COMMIT).
"))
    (should (equal (+my/agent-shell--skills-sync-summary '((:name "same" :status current)))
                   "Skill repositories (/x/.agent-skills/): 1 up to date.\n\nsame: up to date\n"))
    (should (equal (+my/agent-shell--skills-sync-summary nil)
                   "No skill repositories to sync: /x/.agent-skills/skills.eld and /x/.local/skills.eld list none.\n"))
    (let ((+my/agent-shell-skill-repositories-local-manifest nil))
      (should (equal (+my/agent-shell--skills-sync-summary nil)
                     "No skill repositories to sync: /x/.agent-skills/skills.eld lists none.\n")))))

(ert-deftest agent-shell-skills-sync/local-manifest ()
  "The sync reads .local/skills.eld too, merged by name: one of its entries
with a new name cloned into .agent-skills/NAME/, its skills in the / menu;
one replacing a committed entry cloned on its :branch, its :prefix and
:exclude the ones used; the committed entries it doesn't name synced as
they are. A .local/skills.eld that can't be read: an error, nothing
started."
  (+test-sks--with-remotes
    (+test-sks--manifest (format "((acme :url %S :prefix \"committed-\") (keep :url %S))" remote remote))
    (+test-sks--local-manifest
     (format "((acme :url %S :branch \"dev\" :prefix \"ac-\" :exclude (\"eng/tdd/\")) (mine :url %S))"
             remote remote))
    (should (equal (+test-sks--how (+test-sks--sync))
                   '(("acme" cloned ("Add dev-only") nil)
                     ("keep" cloned ("Add tdd") nil)
                     ("mine" cloned ("Add tdd") nil))))
    (should (equal (+test-sks--git (expand-file-name "acme" skills-dir) "rev-parse" "--abbrev-ref" "HEAD") "dev"))
    (should (file-exists-p (expand-file-name "mine/skills/eng/tdd/SKILL.md" skills-dir)))
    (should (equal (mapcar #'+my/agent-shell--skill-command (+my/agent-shell-skills))
                   '("ac-dev-only" "keep-tdd" "mine-tdd")))
    (+test-sks--local-manifest "((acme :url")
    (should (string-match-p "skills\\.eld: " (cadr (should-error (+test-sks--sync)))))
    (should-not +my/agent-shell--skills-syncing)))

(ert-deftest agent-shell-skills-sync/in-the-background-then-read-again ()
  "M-x +my/agent-shell-skills-sync: back at once, the sync running (another
refused meanwhile); once done, the skills read again (a skill a pull
brought, in a folder already there, in the menu) and the summary shown."
  (+test-sks--with-remotes
    (+test-sks--manifest (format "((acme :url %S))" remote))
    (+test-sks--sync)
    (should (equal (mapcar #'+my/agent-shell--skill-command (+my/agent-shell-skills)) '("acme-tdd")))
    (+test-sks--commit remote "Add grilling" `(("skills/eng/grilling/SKILL.md" . ,(+test-sks--skill-md "grilling"))))
    (save-window-excursion
      (+my/agent-shell-skills-sync)
      (should +my/agent-shell--skills-syncing)
      (should-error (+my/agent-shell-skills-sync) :type 'user-error)
      (with-timeout (60 (error "The sync didn't end in 60 s"))
        (while +my/agent-shell--skills-syncing (accept-process-output nil 0.05)))
      (should (equal (mapcar #'+my/agent-shell--skill-command (+my/agent-shell-skills))
                     '("acme-grilling" "acme-tdd")))
      (let ((buffer (get-buffer "*skill repositories*")))
        (should (get-buffer-window buffer))
        (with-current-buffer buffer
          (should (derived-mode-p 'special-mode))
          (should (string-match-p "\nacme: 1 new commit\n  [0-9a-f]+ Add grilling\n" (buffer-string))))
        (kill-buffer buffer)))))

(ert-deftest agent-shell-skills-sync/no-manifest ()
  "No manifest: nothing to sync, said so; a manifest that can't be read:
an error, nothing started."
  (+test-sks--with-remotes
    (should (equal (+test-sks--sync) nil))
    (+test-sks--manifest "((acme :url")
    (should-error (+test-sks--sync))
    (should-not +my/agent-shell--skills-syncing)))

(ert-deftest agent-shell-skills-sync/one-that-signals-fails-alone ()
  "A repository whose sync signals (its folder can't be made): failed,
saying why; the others synced, and the sync ends."
  (+test-sks--with-remotes
    (+test-sks--manifest (format "((acme :url %S) (broken :url %S))" remote remote))
    (cl-letf* ((sync (symbol-function '+my/agent-shell--skills-sync-repository))
               ((symbol-function '+my/agent-shell--skills-sync-repository)
                (lambda (name properties callback)
                  (if (equal name "broken")
                      (error "Can't make its folder")
                    (funcall sync name properties callback)))))
      (should (equal (+test-sks--how (+test-sks--sync))
                     '(("acme" cloned ("Add tdd") nil)
                       ("broken" failed nil t)))))
    (should-not +my/agent-shell--skills-syncing)))

;; ====== cmd/skills ======

(defun +test-sks--run (stub &rest args)
  "cmd/skills with ARGS, its Emacs this one's binary, its emacsclient STUB
\(a script noting its arguments): (STATUS STDOUT STDERR)."
  (let ((process-environment
         (append (list (concat "EMACS=" (expand-file-name invocation-name invocation-directory))
                       (concat "EMACSCLIENT=" stub))
                 process-environment))
        (err (make-temp-file "skills-stderr-")))
    (unwind-protect
        (with-temp-buffer
          (let ((status (apply #'call-process +test-sks--script nil (list t err) nil args)))
            (list status (buffer-string)
                  (with-temp-buffer (insert-file-contents err) (buffer-string)))))
      (delete-file err))))

(defun +test-sks--stub (tmp)
  "An emacsclient that notes its arguments in TMP's emacsclient.log: its
path."
  (let ((stub (expand-file-name "emacsclient" tmp)))
    (with-temp-file stub
      (insert "#!/bin/sh\nprintf '%s\\n' \"$@\" >>\"$(dirname \"$0\")/emacsclient.log\"\n"))
    (set-file-modes stub #o755)
    stub))

(ert-deftest agent-shell-skills-sync/cmd-skills-sync ()
  "cmd/skills sync (SKILLS_DIR the repositories' folder, SKILLS_LOCAL your
manifest): the repositories of both manifests synced, merged by name, the
summary printed, exit status 0, or 1 when one failed; then the running
Emacs told to read the skills again."
  (+test-sks--with-remotes
    (let ((stub (+test-sks--stub tmp))
          (process-environment (cons (concat "SKILLS_DIR=" skills-dir) process-environment)))
      (+test-sks--manifest (format "((acme :url %S))" remote))
      (+test-sks--local-manifest (format "((mine :url %S))" remote))
      (pcase-let ((`(,status ,out ,_err) (+test-sks--run stub "sync")))
        (should (equal status 0))
        (should (string-match-p "\\`Skill repositories (.*): 2 cloned\\.\n\nacme: cloned, at [0-9a-f]+ Add tdd\n\nmine: cloned, at [0-9a-f]+ Add tdd\n" out)))
      (should (file-exists-p (expand-file-name "acme/skills/eng/tdd/SKILL.md" skills-dir)))
      (should (file-exists-p (expand-file-name "mine/skills/eng/tdd/SKILL.md" skills-dir)))
      (should (string-match-p (regexp-quote "--alternate-editor=false")
                              (with-temp-buffer
                                (insert-file-contents (expand-file-name "emacsclient.log" tmp))
                                (buffer-string))))
      (should (string-match-p (regexp-quote "(+my/agent-shell-skills-refresh t)")
                              (with-temp-buffer
                                (insert-file-contents (expand-file-name "emacsclient.log" tmp))
                                (buffer-string))))
      (+test-sks--commit remote "Add grilling")
      (+test-sks--manifest (format "((acme :url %S) (gone :url %S))" remote (expand-file-name "nope" tmp)))
      (pcase-let ((`(,status ,out ,_err) (+test-sks--run stub "sync")))
        (should (equal status 1))
        (should (string-match-p "\nacme: 1 new commit\n  [0-9a-f]+ Add grilling\n" out))
        (should (string-match-p "\ngone: failed, left as it was\n" out))))
    (should-not (file-exists-p (expand-file-name "~/.emacs.d")))))

(ert-deftest agent-shell-skills-sync/cmd-skills-from-a-worktree ()
  "cmd/skills sync run from a worktree (an agent's): the main checkout's
.agent-skills/ synced, not the worktree's, with the main checkout's
.local/skills.eld: its entry with a committed one's name replacing it (its
:branch the one cloned), one with a new name cloned too."
  (+test-sks--with-remotes
    (let* ((main (expand-file-name "main" tmp))
           (worktree (expand-file-name "worktree" tmp))
           (stub (+test-sks--stub tmp))
           ;; No SKILLS_LOCAL: its default.
           (process-environment (cons "SKILLS_LOCAL" process-environment)))
      (make-directory main)
      (+test-sks--git main "init" "-q")
      (dolist (file '("cmd/skills" "config/agent-shell/skills.el" "config/agent-shell/skills-sync.el"))
        (make-directory (file-name-directory (expand-file-name file main)) t)
        (copy-file (expand-file-name file +test-root) (expand-file-name file main)))
      (+test-sks--commit main "The config" `((".agent-skills/skills.eld" . ,(format "((acme :url %S))" remote))))
      (+test-sks--git main "worktree" "add" "-q" worktree)
      (make-directory (expand-file-name ".local" main))
      (with-temp-file (expand-file-name ".local/skills.eld" main)
        (insert (format "((acme :url %S :branch \"dev\") (mine :url %S))" remote remote)))
      (pcase-let ((`(,status ,out ,err) (let ((+test-sks--script (expand-file-name "cmd/skills" worktree)))
                                          (+test-sks--run stub "sync"))))
        (ert-info (err)
          (should (equal status 0))
          (should (string-match-p (regexp-quote (abbreviate-file-name (expand-file-name ".agent-skills/" main))) out))))
      (should (file-exists-p (expand-file-name ".agent-skills/acme/skills/eng/dev-only/SKILL.md" main)))
      (should (file-exists-p (expand-file-name ".agent-skills/mine/skills/eng/tdd/SKILL.md" main)))
      (should-not (file-exists-p (expand-file-name ".agent-skills/acme" worktree)))
      (should-not (file-exists-p (expand-file-name ".agent-skills/mine" worktree))))))

(ert-deftest agent-shell-skills-sync/cmd-skills-wrong-uses ()
  "No command, another than sync, or sync with arguments: exit status 2,
saying how it's used; --help: its usage."
  (+test-sks--with-remotes
    (let ((stub (+test-sks--stub tmp))
          (process-environment (cons (concat "SKILLS_DIR=" skills-dir) process-environment)))
      (dolist (args '(() ("nope") ("sync" "more")))
        (ert-info ((format "%S" args))
          (should (equal (car (apply #'+test-sks--run stub args)) 2))))
      (pcase-let ((`(,status ,out ,_err) (+test-sks--run stub "--help")))
        (should (equal status 0))
        (should (string-prefix-p "cmd/skills: " out))
        (should (string-match-p "cmd/skills sync" out)))
      (should-not (file-exists-p (expand-file-name "emacsclient.log" tmp))))))
