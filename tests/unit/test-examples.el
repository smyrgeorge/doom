;;; tests/unit/test-examples.el -*- lexical-binding: t; -*-
;; config/examples.el and examples/: M-x +my/example picks one, M-x
;; +my/example-NAME runs it (loaded then). The merge example: a temp repo in
;; conflict every way the panes handle, opened; deleted once the merge is
;; closed, whatever it saved. Real git, with a temp HOME and global gitconfig
;; (the user's never read).
;; run.sh: slow (~65 s: every example, run).

(let ((build (file-name-directory
              (directory-file-name (file-name-directory (locate-library "magit"))))))
  (dolist (package '("magit" "magit-section"))
    (load (expand-file-name (format "%s/%s-autoloads" package package) build) t t)))

(load (expand-file-name "beads-autoloads" (file-name-directory (locate-library "beads"))) nil t)
(+test-load "config/emacs" "config/banner" "config/tiling" "config/stripe"
            "config/editor" "config/merge" "config/commit" "config/agent-ui" "config/beads" "config/webkit"
            "config/mermaid" "config/agent-shell" "config/database" "config/agent-workspace"
            "config/agent-workflow" "config/presence" "config/notify" "config/telegram" "config/email" "config/examples")
(setq treemacs-persist-file (+test-tmp-file "treemacs/persist")
      treemacs-last-error-persist-file (+test-tmp-file "treemacs/last-error"))
;; Agent UI's parts, loaded with agent-shell or when first used: before a
;; test binds their options (`let'), loaded inside it they'd be lexical.
(require 'agent-ui-parts)
(require 'mermaid-mode)
(require 'so-long)
(require 'tab-line)

(defconst +test-examples--loaded-at-start (featurep 'example-merge)
  "Whether loading the config loaded an example (it mustn't).")

(defmacro +test-examples (&rest body)
  "BODY from one window, git with a temp HOME and global gitconfig; the
merges it left open closed after."
  (declare (indent 0))
  `(+test-with-reset
     (let* ((home (file-name-as-directory (make-temp-file (+test-tmp-file "examples-home-") t)))
            (process-environment
             (append (list (concat "HOME=" home)
                           (concat "GIT_CONFIG_GLOBAL=" home ".gitconfig")
                           "GIT_CONFIG_NOSYSTEM=1" "GIT_TERMINAL_PROMPT=0")
                     process-environment)))
       (with-temp-file (expand-file-name ".gitconfig" home))
       (cl-letf (((symbol-function 'y-or-n-p) (lambda (prompt) (error "Asked: %s" prompt))))
         (unwind-protect (progn ,@body)
           (dolist (buffer (buffer-list))
             (when-let* ((session (buffer-local-value '+my/merge--session buffer)))
               (+my/merge--finish session))))))))

(ert-deftest examples/listed-and-each-a-command ()
  (should (member "merge" (+my/examples)))
  (should (equal +my/examples-dir (expand-file-name "examples/" doom-user-dir)))
  ;; M-x +my/example-merge: loads examples/merge.el when first run, not
  ;; before.
  (should-not +test-examples--loaded-at-start)
  (let ((function (symbol-function '+my/example-merge)))
    (should (or (autoloadp function) (featurep 'example-merge)))
    (when (autoloadp function)
      (should (equal (cadr function) (expand-file-name "merge" +my/examples-dir)))
      (should (nth 3 function))))               ; a command
  (should (commandp #'+my/example))
  (should-error (+my/example "no-such-example") :type 'user-error))

(ert-deftest examples/merge-in-conflict-every-way ()
  (+test-examples
    (let* ((session (+my/example "merge"))
           (chunks (append (+my/merge-chunks session) nil)))
      (should (+my/merge-p session))
      (should (string-prefix-p (file-name-as-directory (file-truename temporary-file-directory))
                               (+my/merge-toplevel session)))
      (should (equal (+my/merge-path session) "orders.py"))
      (should (equal (+my/merge-labels session) '("main" . "feature")))
      ;; A conflict over one word, the same change on both, two the wand
      ;; merges, a change of each side alone, lines added, lines removed.
      (should (equal (mapcar #'+my/merge-chunk-kind chunks)
                     '(conflict same conflict conflict yours theirs theirs yours)))
      (should (equal (mapcar (lambda (chunk) (and (+my/merge-chunk-wand chunk) t)) chunks)
                     '(nil nil t t nil nil nil nil)))
      (should (string-empty-p (+my/merge-chunk-base (nth 5 chunks))))      ; added
      (should (string-empty-p (+my/merge--side-text (nth 7 chunks) 'yours))) ; removed
      ;; Open as Magit's e opens it.
      (should (eq (window-buffer (selected-window)) (+my/merge-result session)))
      (should (= (+test-messages "^Merge example: ") 1)))))

(ert-deftest examples/merge-leaves-nothing ()
  "Closed (Abort, Done, a pane closed): its repository deleted, whatever
was saved."
  (+test-examples
    (let* ((session (+my/example-merge))
           (repo (+my/merge-toplevel session)))
      (should (file-directory-p repo))
      (+my/merge-abort)
      (should-not (file-exists-p repo)))
    (let* ((session (+my/example-merge))
           (repo (+my/merge-toplevel session)))
      (+my/merge-accept-right)
      (+my/merge-done)
      (should-not (file-exists-p repo)))
    (let* ((session (+my/example-merge))
           (repo (+my/merge-toplevel session)))
      (+my/merge--finish session)
      (should-not (file-exists-p repo)))
    ;; Nothing left to watch for.
    (should-not (memq #'+my/example-merge--cleanup +my/merge-finished-functions))))

(ert-deftest examples/other-merges-left-alone ()
  "A merge not the example's: its repository isn't touched."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "other-") t)))
         (+my/example-merge--repos (list "/nowhere/")))
    (+my/example-merge--cleanup (+my/merge--make :toplevel dir))
    (should (file-directory-p dir))))

;; ====== IMAGE ======

(ert-deftest examples/commit-the-panel-on-a-repository ()
  "The commit example: a temp repository with changes of each kind, the
panel in the sidebar's place, Magit's diff of magit.el; magit.el closed,
the repository, the panel and Magit's buffers on it gone."
  (+test-examples
    (+my/example-commit)
    (let* ((diff (window-buffer (selected-window)))
           (tree (window-buffer (+my/commit--sidebar-window)))
           (root (buffer-local-value '+my/commit--root tree)))
      (with-current-buffer diff
        (should (derived-mode-p 'magit-diff-mode))
        (should (equal magit-buffer-diff-files '("config/git/magit.el"))))
      (with-current-buffer tree
        (should (equal (mapcar (lambda (group) (mapcar #'+my/commit-file-path (+my/commit-group-files +my/commit--repo group)))
                               '(staged unstaged untracked))
                       '(("config/git/magit.el" "docs/commit.md")
                         ("config/git/magit.el" "config/merge/panes.el" "old-notes.el")
                         ("config/commit.el")))))
      (should (+my/commit--message-window))
      (kill-buffer (get-file-buffer (expand-file-name "config/git/magit.el" root)))
      (should-not (file-exists-p root))
      (should-not (+my/commit--sidebar-window))
      (should-not (+my/commit--message-window))
      (should-not (buffer-live-p tree))
      (should-not (buffer-live-p diff)))))

(ert-deftest examples/image-a-picture-changed-since-head ()
  "The image example's repository: landscape.png committed, then changed (a
PNG of the same size, other bytes), two smaller pictures beside it; in
images/, always that name."
  (require 'example-image (expand-file-name "examples/image" +test-root))
  (let* ((repo (+my/example-image--repo))
         (default-directory repo)
         (png-size (lambda (bytes)
                     ;; IHDR's width and height, after the signature.
                     (cl-flet ((u32 (at) (+ (ash (aref bytes at) 24) (ash (aref bytes (+ at 1)) 16)
                                            (ash (aref bytes (+ at 2)) 8) (aref bytes (+ at 3)))))
                       (should (equal (substring bytes 0 8) (unibyte-string #x89 ?P ?N ?G 13 10 26 10)))
                       (cons (u32 16) (u32 20)))))
         (read (lambda (file)
                 (with-temp-buffer
                   (set-buffer-multibyte nil)
                   (insert-file-contents-literally file)
                   (buffer-string))))
         (head (with-temp-buffer
                 (set-buffer-multibyte nil)
                 (let ((coding-system-for-read 'binary))
                   (call-process "git" nil t nil "show" "HEAD:landscape.png"))
                 (buffer-string))))
    (unwind-protect
        (progn
          (should (equal (file-name-nondirectory (directory-file-name repo)) "images"))
          (should (equal (funcall png-size head) '(480 . 300)))
          (should (equal (funcall png-size (funcall read "landscape.png")) '(480 . 300)))
          (should-not (equal head (funcall read "landscape.png")))
          (should (equal (funcall png-size (funcall read "night.png")) '(240 . 150)))
          (should (equal (funcall png-size (funcall read "dawn.png")) '(240 . 150)))
          ;; Valid PNGs, as an image tool reads them: macOS's sips, else
          ;; ImageMagick's identify (Linux).
          (with-temp-buffer
            (cond ((executable-find "sips")
                   (should (zerop (call-process "sips" nil t nil "-g" "pixelWidth" "landscape.png")))
                   (should (string-match-p "pixelWidth: 480" (buffer-string))))
                  ((executable-find "identify")
                   (should (zerop (call-process "identify" nil t nil "-format" "%w" "landscape.png")))
                   (should (equal (buffer-string) "480"))))))
      (delete-directory (file-name-directory (directory-file-name repo)) t))))

;; ====== EVERY EXAMPLE ======

(ert-deftest examples/each-one-a-command-a-file-and-a-screenshot-to-be ()
  "Each example listed has its file, its command, its line in
config/examples.el's list and docs/examples.md's table; the docs name the
picker (M-x +my/example) too."
  (should (equal (sort (+my/examples) #'string<)
                 '("agent-ui" "agent-workflow" "agent-workspace" "banner" "commit" "dashboard" "database" "database-explorer" "email" "email-thread" "excalidraw" "image" "issues" "markdown" "merge"
                   "mermaid" "pdf" "stripe" "telegram" "tiling")))
  (let ((listed (with-temp-buffer
                  (insert-file-contents (expand-file-name "config/examples.el" +test-root))
                  (buffer-string)))
        (docs (with-temp-buffer
                (insert-file-contents (expand-file-name "docs/examples.md" +test-root))
                (buffer-string))))
    (should (string-search "`M-x +my/example`" docs))
    (dolist (name (+my/examples))
      (should (fboundp (intern (format "+my/example-%s" name))))
      (should (string-match-p (format "^;;   %s " (regexp-quote name)) listed))
      (should (string-match-p (format "^| `%s` |" (regexp-quote name)) docs)))))

(ert-deftest examples/messages-fit-80-columns ()
  "What each example says in the echo area fits 80 columns (one line in an
80-column frame; they filled 2 or 3 in 100 and 60, the panes squeezed for
a moment): every one of them, its text known from the code."
  (let ((messages (+test-example-messages)))
    (should (>= (length messages) 15))
    (should (equal (sort (delete-dups (mapcar #'car messages)) #'string<)
                   (sort (+my/examples) #'string<)))
    (dolist (message messages)
      (should (equal (list (car message) (cdr message) (and (cdr message) (<= (string-width (cdr message)) 80)))
                     (list (car message) (cdr message) t))))))

(ert-deftest examples/mermaid-a-diagram-to-preview ()
  "The diagram in mermaid-mode; no preview where there's none (batch Emacs:
no GUI), Mermaid's Live Editor said instead; the file gone once closed."
  (+test-with-reset
    (let* ((said nil)
           (buffer (cl-letf (((symbol-function 'message)
                              (lambda (format-string &rest args)
                                (push (apply #'format format-string args) said))))
                     (+my/example-mermaid)))
           (file (buffer-file-name buffer))
           (dir (car (buffer-local-value '+my/example--closing buffer))))
      (with-current-buffer buffer
        (should (eq major-mode 'mermaid-mode))
        (should (string-prefix-p "%% The fruit shop's week" (buffer-string)))
        (should (string-search "flowchart TD" (buffer-string)))
        (should (string-search "subgraph report" (buffer-string)))
        (should-not +my/mermaid-preview-mode))
      (should (eq (window-buffer (selected-window)) buffer))
      (should (seq-some (lambda (line) (string-search "SPC m o opens Mermaid's Live Editor" line))
                        said))
      (kill-buffer buffer)
      (should-not (file-exists-p file))
      (should-not (file-exists-p dir)))))

;; ====== THE HELPERS ======

(ert-deftest examples/folder-deleted-once-its-buffers-are-closed ()
  "The folder goes with the last of the example's buffers; through a change
of mode too; THEN called then."
  (let* ((dir (+my/example-folder "test"))
         (a (find-file-noselect (+my/example-write dir "a.txt" "a\n")))
         (b (find-file-noselect (+my/example-write dir "sub/b.txt" "b\n")))
         (then 0))
    (should (string-match-p "/test-example-" dir))
    (should (equal dir (file-name-as-directory (file-truename dir))))
    (+my/example-delete-when-closed dir (list a b) (lambda () (cl-incf then)))
    (with-current-buffer a (fundamental-mode))     ; a change of mode
    (kill-buffer a)
    (should (file-exists-p dir))
    (should (= then 0))
    (kill-buffer b)
    (should-not (file-exists-p dir))
    (should (= then 1))))

(ert-deftest examples/folder-kept-while-another-of-its-files-is-open ()
  "A buffer replaced by another file of its folder (`find-alternate-file': J
/ K in the image example, which closes it before visiting the other): the
folder kept, the new buffer one of its own; a file opened from the folder
too; deleted with the last of them, THEN called once."
  (+test-with-reset
    (let* ((dir (+my/example-folder "test"))
           (a (+my/example-write dir "a.txt" "a\n"))
           (b (+my/example-write dir "b.txt" "b\n"))
           (c (+my/example-write dir "sub/c.txt" "c\n"))
           (then 0))
      (find-file a)
      (+my/example-delete-when-closed dir (list (current-buffer)) (lambda () (cl-incf then)))
      (find-alternate-file b)
      (should (equal buffer-file-name b))
      (should (equal (buffer-string) "b\n"))
      (+test-sleep 0.1)
      (should (file-exists-p b))
      (should (equal (car +my/example--closing) dir))
      (let ((other (find-file-noselect c)))
        (kill-buffer (get-file-buffer b))
        (should (file-exists-p c))
        (should (= then 0))
        (kill-buffer other))
      (should-not (file-exists-p dir))
      (should (= then 1))
      (should-not (assoc dir +my/example--folders)))))

(ert-deftest examples/folder-of-no-buffers-deleted-at-once ()
  "Given no buffer (none live): nothing to wait for, deleted now."
  (let ((dir (+my/example-folder "test")))
    (+my/example-delete-when-closed dir nil)
    (should-not (file-exists-p dir))
    (should-not (assoc dir +my/example--folders))))

;; ====== RUN FROM ANYWHERE, NOTHING LEFT ======

(ert-deftest examples/run-from-a-side-window ()
  "From a side window (a file tree, a popup): each example opens in the
frame's other window, the side window kept (the merge's panes take the
frame as Magit's e does)."
  (+test-examples
    (dolist (run (append (list #'+my/example-banner #'+my/example-mermaid #'+my/example-tiling
                               #'+my/example-agent-ui #'+my/example-dashboard #'+my/example-merge)
                         (and (executable-find "bd") (list #'+my/example-issues))))
      (+test-reset)
      (let* ((side (display-buffer-in-side-window (get-buffer-create "*side*") '((side . left))))
             (made (progn (select-window side)
                          (funcall run))))
        (should-not (window-parameter (selected-window) 'window-side))
        (if (+my/merge-p made)
            (+my/merge--finish made)
          (should (window-live-p side))
          (should (eq (window-buffer side) (get-buffer "*side*")))
          (should (= (length (window-list nil 'nomini))
                     (1+ (length (seq-filter #'get-buffer-window (ensure-list made))))))
          (mapc #'kill-buffer (ensure-list made)))))))

(ert-deftest examples/failing-partway-leaves-no-folder ()
  "An example failing partway (bd, git, a notice): no NAME-example-* folder
left; one with a file left open, once that's closed."
  (+test-examples
    (let ((temporary-file-directory (file-name-as-directory (make-temp-file (+test-tmp-file "examples-tmp-") t)))
          (executable-find (symbol-function 'executable-find)))
      (cl-flet ((left () (directory-files temporary-file-directory nil "-example-")))
        (require 'example-issues (expand-file-name "issues" +my/examples-dir))
        (require 'example-image (expand-file-name "image" +my/examples-dir))
        (require 'example-banner (expand-file-name "banner" +my/examples-dir))
        ;; bd failing.
        (cl-letf (((symbol-function 'executable-find)
                   (lambda (name &rest args) (if (equal name "bd") "/usr/bin/bd" (apply executable-find name args))))
                  ((symbol-function '+my/example-issues--bd) (lambda (&rest _) (error "bd init: failed"))))
          (should-error (+my/example-issues))
          (should-not (left)))
        ;; git failing.
        (cl-letf (((symbol-function '+my/example-image--git) (lambda (&rest _) 1)))
          (should-error (+my/example-image))
          (should-not (left)))
        ;; Its file open, then a notice failing: the folder goes with the file.
        (cl-letf (((symbol-function '+my/banner-show) (lambda (&rest _) (error "No notices"))))
          (should-error (+my/example-banner))
          (should (equal (length (left)) 1))
          (kill-buffer "catalog.min.json")
          (should-not (left)))))))

;; ====== TILING ======

(ert-deftest examples/tiling-a-project-tall ()
  "A project's four files, tall: the first on the left, the others stacked
on the right, the first selected; gone once closed."
  (+test-examples
    (let* ((buffers (+my/example-tiling))
           (windows (window-list nil 'nomini))
           (dir (car (buffer-local-value '+my/example--closing (car buffers)))))
      (should (equal (mapcar #'buffer-name buffers) '("app.py" "cart.py" "prices.py" "test_cart.py")))
      (should (equal (mapcar (lambda (window) (buffer-name (window-buffer window))) windows)
                     '("app.py" "cart.py" "prices.py" "test_cart.py")))
      (should (eq (selected-window) (car windows)))
      ;; Tall: the main pane the full height on the left, the others one
      ;; above the other on the right, as wide.
      (let ((main (car windows)) (stack (cdr windows)))
        (should (= (window-left-column main) 0))
        (should (= (window-total-height main) (window-total-height (frame-root-window))))
        (should (cl-every (lambda (window) (> (window-left-column window) 0)) stack))
        (should (= (length (seq-uniq (mapcar #'window-left-column stack))) 1))
        (should (equal (mapcar #'window-top-line stack)
                       (sort (mapcar #'window-top-line stack) #'<))))
      ;; Each pane its file's tab only (not the one it opened on).
      (dolist (window windows)
        (with-selected-window window
          (should (equal (+my/tabs-window-buffers) (list (window-buffer window))))))
      (should (string-prefix-p (file-name-as-directory (file-truename temporary-file-directory)) dir))
      (mapc #'kill-buffer buffers)
      (should-not (file-exists-p dir)))))

;; ====== DATABASE ======

(ert-deftest examples/database-a-query-its-rows-a-session ()
  "A SQLite database made with usql: its queries' file in the main pane,
the first query's rows in the grid attached to it, a session on it in a
pane beside it, its own statement answered; everything gone once closed."
  (skip-unless (executable-find "usql"))
  (+test-examples
    (let* ((sql (+my/example-database))
           (dir (car (buffer-local-value '+my/example--closing sql))))
      (should (+test-wait-for (lambda () (+my/example-database-ready)) 20))
      (should (equal (buffer-name sql) "queries.sql"))
      (should (eq (window-buffer (selected-window)) sql))
      (with-current-buffer sql
        (should (equal +my/database-buffer-connection "shop"))
        (let ((grid (+my/database-results-buffer sql)))
          (should (get-buffer-window grid))
          (with-current-buffer grid
            (should (equal (mapcar #'car tabulated-list-format) '("name" "city" "orders" "spent")))
            (should (equal (aref (cadr (car tabulated-list-entries)) 0) "Grace")))))
      (let ((session (seq-find (lambda (b) (string-prefix-p "*usql: shop" (buffer-name b))) (buffer-list))))
        (should (get-buffer-window session))
        (should (string-search "Cherries" (with-current-buffer session (buffer-string))))
        (kill-buffer sql)
        (should (file-exists-p dir))
        (should-not (seq-find (lambda (b) (string-prefix-p "*Results: queries.sql" (buffer-name b))) (buffer-list)))
        (kill-buffer session))
      (should-not (file-exists-p dir)))))

;; ====== TELEGRAM ======

(defvar telega-root-buffer-name)
;; telega loaded before a test's HOME changes: as it loads, it runs ffmpeg in
;; the current folder (~/.config/doom/, not there under the test's HOME).
(require 'telega)

(ert-deftest examples/telegram-offline ()
  "telega on a made-up account (the stand-in): the chat list in a pane, a
crew's group beside it with its agent's raised hand and its buttons; Maya's
message a moment later; closed, the stand-in off and the keyring's step
back; refused while a telega runs."
  (+test-examples
    (unwind-protect
        (progn
          (+my/example-telegram)
          (should (+my/example-telegram-ready))
          (should (get-buffer-window telega-root-buffer-name))
          (let ((chat (window-buffer (selected-window))))
            (with-current-buffer chat
              (should (derived-mode-p 'telega-chat-mode))
              (should (string-search "wants to run npm install" (buffer-string)))
              (should (string-search "Reject" (buffer-string)))
              (should (string-search "Fixed the parser test" (buffer-string)))))
          (should (+test-wait-for (lambda () (equal (plist-get (plist-get (telega-chat-get 201) :last_message) :sender_id)
                                                    '(:@type "messageSenderUser" :user_id 201)))
                                  5))
          (should-not (memq #'+my/telegram--encrypt-database-h telega-ready-hook))
          (should-error (+my/example-telegram) :type 'user-error))
      (when (get-buffer telega-root-buffer-name)
        (let ((kill-buffer-query-functions nil))
          (kill-buffer telega-root-buffer-name)))
      (when (fboundp '+my/telegram-standin--stop)
        (+my/telegram-standin--stop)))
    (should-not +my/telegram-standin--on)
    (should (memq #'+my/telegram--encrypt-database-h telega-ready-hook))))

(ert-deftest examples/telegram-closed-without-a-word ()
  "Closed (its chat list killed), its stand-in server stops without a word:
telega's \"[1]telega-server: hangup\" came a moment later, over what came
next (the next example's words, in the tiling example's screenshot)."
  (+test-examples
    (let ((proc nil)
          (said nil))
      (unwind-protect
          (progn
            (+my/example-telegram)
            (setq proc (telega-server--proc))
            (should (process-live-p proc))
            (cl-letf (((symbol-function 'message)
                       (lambda (format-string &rest args)
                         (when format-string
                           (push (apply #'format-message format-string args) said)))))
              (let ((kill-buffer-query-functions nil))
                (kill-buffer telega-root-buffer-name))
              (should (+test-wait-for (lambda () (not (process-live-p proc))) 5))
              ;; Its sentinel run, had it a word to say.
              (+test-sleep 0.3)))
        (when (fboundp '+my/telegram-standin--stop)
          (+my/telegram-standin--stop)))
      (should-not (seq-find (lambda (line) (string-search "telega-server" line)) said)))))

;; ====== MAIL ======

(defvar notmuch-command)

(defun +test-examples--mail-buffers ()
  "The live buffers of mail (notmuch's modes)."
  (seq-filter (lambda (buffer)
                (with-current-buffer buffer
                  (derived-mode-p 'notmuch-hello-mode 'notmuch-search-mode 'notmuch-tree-mode 'notmuch-show-mode)))
              (buffer-list)))

(defun +test-examples--mail-close ()
  "The mail example closed, as SPC m q does: mail's buffers killed."
  (let ((kill-buffer-query-functions nil))
    (mapc #'kill-buffer (+test-examples--mail-buffers))))

(ert-deftest examples/email-a-made-up-mailbox ()
  "Mail on a made-up mailbox: its panel on the left (the made-up accounts,
none of yours), every account's inbox beside it, newest first, trash and
spam left out; notmuch run on the example's config, never yours; refused
while it's open; syncing off. Closed: your mail's settings back, its folder
gone."
  (skip-unless (executable-find "notmuch"))
  (require 'notmuch)
  (+test-examples
    (let ((folder +my/email-folder)
          (command notmuch-command)
          (every +my/email-sync-every)
          (dir nil))
      (unwind-protect
          (progn
            (+my/example-email)
            (should (+test-wait-for #'+my/example-email-ready 10))
            (setq dir (file-name-directory (directory-file-name (expand-file-name +my/email-folder))))
            (should (string-prefix-p (file-truename temporary-file-directory) (file-truename dir)))
            (should (string-prefix-p dir notmuch-command))
            (should-not +my/email-sync-every)
            (should (equal (mapcar (lambda (account) (plist-get account :address)) (+my/email-accounts))
                           '("sam@lumenlabs.example" "sam@rivera.example")))
            (let ((panel (get-buffer-window "*notmuch-hello*")))
              (should panel)
              (should (eq (window-parameter panel 'window-side) 'left))
              (with-current-buffer "*notmuch-hello*"
                (should (string-search "sam@rivera.example" (buffer-string)))
                (should (string-search "sam@lumenlabs.example" (buffer-string)))))
            (with-current-buffer (window-buffer (selected-window))
              (should (derived-mode-p 'notmuch-search-mode))
              (goto-char (point-min))
              (should (string-search "Design review moved to Thursday"
                                     (buffer-substring (line-beginning-position) (line-end-position))))
              (should (string-search "Your trip to Lisbon" (buffer-string)))
              (should-not (string-search "won a cruise" (buffer-string)))
              (should-not (string-search "free trial" (buffer-string))))
            ;; Its database alone, by its own program: 28 messages, trash
            ;; and spam left out.
            (should (equal (let ((default-directory temporary-file-directory))
                             (car (process-lines notmuch-command "count" "--output=messages" "*")))
                           "26"))
            (should-error (+my/example-email) :type 'user-error))
        (+test-examples--mail-close))
      (should-not (+test-examples--mail-buffers))
      (should (equal +my/email-folder folder))
      (should (equal notmuch-command command))
      (should (equal +my/email-sync-every every))
      (should (and dir (not (file-exists-p dir)))))))

(ert-deftest examples/email-thread ()
  "A thread of the made-up mailbox, opened from its inbox: its three
messages, the replies' originals folded, the agenda attached."
  (skip-unless (executable-find "notmuch"))
  (require 'notmuch)
  (+test-examples
    (unwind-protect
        (progn
          (+my/example-email-thread)
          (should (+test-wait-for #'+my/example-email-thread-ready 10))
          (with-current-buffer (window-buffer (selected-window))
            (should (derived-mode-p 'notmuch-show-mode))
            ;; Each reply's original folded (the name wraps in a batch
            ;; Emacs's narrow window).
            (should (= (how-many "See more from" (point-min) (point-max)) 2))
            (let ((text (replace-regexp-in-string "[[:space:]]+" " " (buffer-string))))
              (should (string-search "Thursday works" text))
              (should (string-search "agenda.pdf" text)))))
      (+test-examples--mail-close))
    (should-not (+test-examples--mail-buffers))))

;; ====== NOTICES ======

(ert-deftest examples/banner-a-notice-of-each-kind ()
  "A file of very long lines: shown plain, the config's notice (a warning)
with its actions; an info and an error notice; gone once closed."
  (+test-examples
    (let* ((buffer (+my/example-banner))
           (dir (car (buffer-local-value '+my/example--closing buffer))))
      (with-current-buffer buffer
        (should (derived-mode-p 'so-long-mode))
        (should (> (cadr (buffer-line-statistics)) 10000))
        (should (equal (mapcar (lambda (notice) (list (car notice) (nth 3 notice))) +my/banner--list)
                       '((long-lines warning) (example-info info) (example-error error))))
        ;; Its actions: another notice; close them all.
        (funcall (cdr (assoc "Another one" (nth 2 (assq 'example-info +my/banner--list)))))
        (should (= (length +my/banner--list) 4))
        (funcall (cdr (assoc "Close them all" (nth 2 (assq 'example-error +my/banner--list)))))
        (should-not +my/banner--list))
      (kill-buffer buffer)
      (should-not (file-exists-p dir)))))

;; ====== ISSUES ======

(ert-deftest examples/issues-a-project-s-list ()
  "A project tracked with bd (the real one; skipped without it): its list,
the epics' issues under them, tags, a blocked one, the closed ones hidden
and said; its folder gone once the list is closed."
  (unless (executable-find "bd")
    (ert-skip "No bd (scripts/tools.sh installs it)"))
  (+test-examples
    (let* ((buffer (+my/example-issues))
           (dir (car (buffer-local-value '+my/example--closing buffer))))
      (should (string-prefix-p (file-name-as-directory (file-truename temporary-file-directory)) dir))
      (with-current-buffer buffer
        (should (derived-mode-p 'beads-list-mode))
        (should (eq (window-buffer) buffer))
        (should (one-window-p))
        (let ((text (buffer-substring-no-properties (point-min) (point-max))))
          (should (= (length (split-string text "\n" t)) 12))
          (should (string-match-p "Parser rewrite 1/4 +parser" text))
          (should (string-match-p "└ Parser: recover from syntax errors" text))
          (should (string-match-p "⊘1 .*Release 2.0" text))
          (should (string-match-p "Crash on an empty file +crash +parser" text)))
        (should (equal (mapcar (lambda (notice) (nth 1 notice)) +my/banner--list)
                       '("3 closed issues hidden."))))
      (kill-buffer buffer)
      (should-not (file-exists-p dir)))))

;; ====== THE ERROR STRIPE ======

(ert-deftest examples/stripe-errors-warnings-and-changes ()
  "inventory.el in a repository, changed since its commit: flycheck finds
warnings through the file and an error at its end (the byte compiler: the
file trusted while it's open), diff-hl the changes; TODO comments; the strip
on; the repository and the trust gone once closed."
  (+test-examples
    (let* ((trusted trusted-content)
           (buffer (+my/example-stripe))
           (folder (car (buffer-local-value '+my/example--closing buffer)))
           (repo (expand-file-name "stripe-example/" folder)))
      ;; Always that name (the mode line shows it), in a new temp folder.
      (should (equal (buffer-local-value 'default-directory buffer) repo))
      (should (member repo trusted-content))
      (should (+test-wait-for #'+my/example-stripe-ready 60))
      (with-current-buffer buffer
        (should (bound-and-true-p +my/stripe-mode))
        (should (equal (mapcar (lambda (error) (list (flycheck-error-line error) (flycheck-error-level error)))
                               (seq-sort-by #'flycheck-error-line #'< flycheck-current-errors))
                       '((31 warning) (178 warning) (183 warning) (250 warning) (279 error))))
        ;; A TODO, a HACK and a FIXME comment.
        (should (equal (mapcar (lambda (line)
                                 (save-excursion
                                   (goto-char (point-min))
                                   (forward-line (1- line))
                                   (and (looking-at ";; \\([A-Z]+\\):") (match-string 1))))
                               (+my/stripe--todo-lines))
                       '("TODO" "HACK" "FIXME")))
        ;; Changed, removed and added lines.
        (let ((kinds (seq-uniq (mapcar (lambda (ov) (overlay-get ov 'diff-hl-hunk-type))
                                       (seq-filter (lambda (ov) (overlay-get ov 'diff-hl-hunk))
                                                   (overlays-in (point-min) (point-max)))))))
          (should (seq-set-equal-p kinds '(change delete insert)))))
      (kill-buffer buffer)
      (should-not (file-exists-p folder))
      (should (equal trusted-content trusted)))))

;; ====== THE DRAWING ======

(ert-deftest examples/excalidraw-drawing-each-element-its-own ()
  "The drawing's JSON: elements not deleted, each with its own colours (not
the last one's: the template's cells were shared), labels in their boxes."
  (require 'example-excalidraw (expand-file-name "excalidraw" +my/examples-dir))
  (let* ((drawing (json-parse-string (+my/example-excalidraw--drawing)
                                     :object-type 'alist :false-object nil :null-object nil))
         (elements (append (alist-get 'elements drawing) nil))
         (get (lambda (id key) (alist-get key (seq-find (lambda (e) (equal (alist-get 'id e) id)) elements)))))
    (should (> (length elements) 10))
    (should-not (seq-some (lambda (e) (alist-get 'isDeleted e)) elements))
    (should (equal (funcall get "title" 'strokeColor) "#1e1e1e"))
    (should (equal (funcall get "save" 'strokeColor) "#e03131"))
    (should (equal (funcall get "file" 'backgroundColor) "#a5d8ff"))
    (should (equal (funcall get "webkit" 'backgroundColor) "#b2f2bb"))
    (should (equal (funcall get "file" 'fillStyle) "hachure"))
    (should (equal (funcall get "you" 'fillStyle) "solid"))
    (should (equal (funcall get "file-label" 'containerId) "file"))
    (should (equal (funcall get "note" 'strokeColor) "#1e1e1e"))))

;; ====== AGENT UI ======

(ert-deftest examples/agent-ui-a-session-and-its-views ()
  "An agent-shell session with the stand-in agent, alone in the frame, asked
to release; its Agent UI played out under it as it runs: its canvas (the
release's steps, the build done, the chart), its tests (one failed), its
question; the agent's answer in the conversation; the folder gone once the
session is closed."
  (+test-examples
    (let* ((agent-ui-focus-questions nil)
           (session (+my/example-agent-ui))
           (dir (car (buffer-local-value '+my/example--closing session)))
           (name (agent-ui-session-name session)))
      (should (eq (window-buffer (selected-window)) session))
      (should (= (length (window-list nil 'nomini)) 1))
      (should (+test-wait-for #'+my/example-agent-ui-ready 40))
      (let ((canvas (get-buffer (agent-ui-canvas-buffer-name name)))
            (tests (get-buffer (agent-ui-canvas-buffer-name (agent-ui-sub-canvas name "tests"))))
            (ask (get-buffer (agent-ui-canvas-buffer-name (agent-ui-sub-canvas name "ask")))))
        ;; The session's: its own, its others by name.
        (should (equal (agent-ui-session-canvases session) (list canvas tests ask)))
        (should (equal (mapcar (lambda (e) (plist-get e :id)) (agent-ui-components :canvas canvas))
                       '("plan" "build" "times")))
        (should (equal (mapcar (lambda (e) (plist-get e :id)) (agent-ui-components :canvas tests))
                       '("summary" "tests")))
        (should (equal (mapcar (lambda (e) (plist-get e :id)) (agent-ui-components :canvas ask)) '("next")))
        (dolist (view (list canvas tests ask))
          (with-current-buffer view (agent-ui--flush)))
        (let ((text (with-current-buffer canvas (buffer-substring-no-properties (point-min) (point-max)))))
          ;; Each step its time: the build's given, the tests' timed.
          (should (string-match-p "✗ Run the tests\\(\n\\)? +[0-9]+s +5 passed" text))
          (should (string-match-p "✓ Build +29s" text))
          (should (string-match-p "◆ Publish +[0-9]+s +asks you" text))
          (should (string-match-p "12/12  100%  ✓[ \n]built" text))
          (should (string-match-p "● this machine  ● CI" text))
          (should-not (string-match-p "⚠" text)))
        (with-current-buffer tests
          (should (string-match-p " checker │ failed │ 0.7s" (buffer-string)))
          (should-not (string-search "running" (buffer-string))))
        (with-current-buffer ask
          (should (string-search "How do I go on?" (buffer-string))))
        ;; Its views under the conversation, its own first.
        (agent-ui--pane-sync)
        (should (equal (mapcar #'window-buffer (agent-ui--pane-cells (selected-frame))) (list canvas ask tests))))
      ;; The agent's tool calls and answer in the conversation.
      (with-current-buffer session
        (should (string-search "make test" (buffer-string)))
        (should (string-search "but checker fails" (buffer-string))))
      (kill-buffer session)
      (should-not (file-exists-p dir)))))

(ert-deftest examples/dashboard-the-cpu-filled ()
  "This config's cpu dashboard, in a project of its own, alone in the frame,
filled by its code (not asked: this config's own); its folder gone once
it's closed."
  (+test-examples
    (let* ((canvas (+my/example-dashboard))
           (dir (car (buffer-local-value '+my/example--closing canvas))))
      (should (equal (buffer-name canvas) "Agent UI: cpu (service)"))
      (should (eq (window-buffer (selected-window)) canvas))
      (should (= (length (window-list)) 1))
      (should (+test-wait-for (lambda () (plist-get (agent-ui-get "processes" :canvas canvas) :rows)) 10))
      (should (numberp (plist-get (agent-ui-get "cpu" :canvas canvas) :value)))
      (should-not (agent-ui-dashboards--error (buffer-local-value 'agent-ui-dashboards--state canvas)))
      (kill-buffer canvas)
      (should-not (file-exists-p dir)))))

(ert-deftest examples/agent-ui-stops-when-closed ()
  "The session closed as its canvases play out: they stop, gone with it."
  (+test-examples
    (let* ((session (+my/example-agent-ui))
           (canvas (agent-ui-canvas-buffer-name (agent-ui-session-name session))))
      (should (+test-wait-for (lambda () (timerp +my/example-agent-ui--timer)) 20))
      (should (get-buffer canvas))
      (kill-buffer session)
      (should-not +my/example-agent-ui--timer)
      (should-not (get-buffer canvas)))))

(ert-deftest examples/agent-workflow-a-run-s-pane ()
  "A run's pane in the frame's two windows (its top; its live boxes down),
drawn from its journal: its tiles, its
branch with its commits and the file not committed, its flow, its jobs, its
Log; its live boxes moving on (the e2e script's output, docs's agent's
actions); q closes it, its script and timer stopped, its folder gone."
  (+test-examples
    (let* ((pane (+my/example-agent-workflow))
           (dir (car (buffer-local-value '+my/example--closing pane))))
      (should (equal (buffer-name pane) "Agent UI: demo-1 · feature"))
      (should (eq (window-buffer (selected-window)) pane))
      ;; Beside its top, the same pane from its live boxes down.
      (should (equal (mapcar #'window-buffer (window-list)) (list pane pane)))
      (should (> (window-start (next-window)) (window-start (selected-window))))
      (should (+test-wait-for #'+my/example-agent-workflow-ready 20))
      (let ((header (agent-ui-get "run" :canvas pane)))
        (should (equal (plist-get header :title) "Lexer: strings with escapes")))
      ;; Its branch a box titled with it, its jobs' too (how many done).
      (should (equal (plist-get (agent-ui-get "branch" :canvas pane) :title) "⎇ feat/demo-1-lexer-escapes"))
      (should (equal (plist-get (agent-ui-get "commits" :canvas pane) :caption) "2 commits"))
      (should (equal (plist-get (agent-ui-get "jobs-box" :canvas pane :section "run") :title) "Jobs · 1 of 5 done"))
      (should (member "↻ test unit failed · its agent fixes it"
                      (mapcar #'+test-examples--log-line
                              (plist-get (agent-ui-get "log" :canvas pane :section "log") :lines))))
      (should (equal (plist-get (agent-ui-get "now-test" :canvas pane :section "run") :label) "e2e"))
      (should (equal (mapcar (lambda (key) (plist-get (agent-ui-get "now-docs" :canvas pane :section "run") key))
                             '(:label :detail))
                     '("agent docs" "Opus 5.5 · high effort · step 1 (write)")))
      (should (timerp +my/example-agent-workflow--timer))
      (kill-buffer pane)
      (should-not +my/example-agent-workflow--timer)
      (should-not (get-process "example-e2e"))
      (should-not (file-exists-p dir)))))

(defun +test-examples--log-line (line)
  "LINE of a run's Log as words: MARK JOB TEXT."
  (let ((text (plist-get line :text)))
    (concat (plist-get line :mark) " " (or (plist-get line :source) "·") " "
            (if (stringp text) text (mapconcat (lambda (piece) (if (stringp piece) piece (plist-get piece :text))) text "")))))

(ert-deftest examples/agent-workspace-a-crew-offline ()
  "Three stand-in agents in their crew's app, each in its worktree, the
builders on their issue's branch (TYPE/ID-words), the investigator (it can't
edit) on agent/sam: ada working on demo-1, sam's hand raised, ken done; its issues each with its type, two under their epic's heading (with
bd); Q closes it, every agent exiting, and the folder goes; your windows as
they were (doom-51z.16)."
  (+test-examples
    (set-frame-size (selected-frame) 220 40)
    (delete-other-windows)
    (switch-to-buffer (get-buffer-create "*yours*"))
    (set-window-buffer (split-window-right) (get-buffer-create "*yours, right*"))
    (let* ((app (+my/example-agent-workspace))
           (project (agent-workspace--app-project app)))
      (should (equal (mapcar #'agent-workspace-agent-name (agent-workspace-agents project)) '("ada" "sam" "ken")))
      (should (+test-wait-for #'+my/example-agent-workspace-ready 30))
      (dolist (agent (agent-workspace-agents project))
        (should (file-directory-p (agent-workspace-agent-worktree agent))))
      (should (equal (agent-workspace-agent-issue (car (agent-workspace-agents project))) "demo-1"))
      (should (equal (mapcar #'agent-workspace-agent-branch (agent-workspace-agents project))
                     '("feat/demo-1-strings-escapes" "agent/sam" "feat/demo-6-tokens-numbers")))
      ;; Its issues: the builders' ready ones under their epic's heading,
      ;; their ids without the project's prefix (7 for demo-7).
      (when (executable-find "bd")
        (should (+test-wait-for
                 (lambda ()
                   (string-match-p "e 7 Error recovery +2 *\n +b 2 Parser: recover"
                                   (with-current-buffer (agent-workspace--issues-buffer project)
                                     (buffer-substring-no-properties (point-min) (point-max)))))
                 30)))
      ;; Its minimap: ada reading and editing the lexer, sam asking.
      (should (+test-wait-for (lambda () (equal (plist-get (agent-workspace-activity (car (agent-workspace-agents project)))
                                                           :location)
                                                '("src/lexer.el" . 12)))
                              10))
      ;; In the minute sam asked, which may not be the last one by now: the
      ;; waits above (bd, ada's edit) can take it past a minute's end.
      (should (seq-some (lambda (kinds) (memq 'asked kinds))
                        (agent-workspace-activity-lane (cadr (agent-workspace-agents project)))))
      (should (string-search "wants to run npm install"
                             (with-current-buffer (agent-workspace--room-buffer project) (buffer-string))))
      (with-current-buffer (agent-workspace--issues-buffer project)
        (agent-workspace-quit))
      (should-not (agent-workspace-agents project))
      (should (equal (mapcar (lambda (window) (buffer-name (window-buffer window))) (window-list nil 'nomini))
                     '("*yours*" "*yours, right*")))
      (should (+test-wait-for (lambda () (not (file-exists-p project))) 10)))))
