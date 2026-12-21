;;; tests/unit/test-reload.el -*- lexical-binding: t; -*-
;; config/emacs/reload.el: the files a change touched loaded again into the
;; running Emacs (scripts/config-reload.sh's Emacs side). On configs of the
;; test's (a folder each, as `doom-user-dir'), loaded as Doom does, then
;; changed: the changed files loaded in Doom's order, a changed part in its
;; place once, an unchanged one skipped, a new one loaded, one not loaded
;; yet left; an error said, the others loaded; a default changed set again
;; (not one set since, customized, not told; a buffer's own kept; a keymap
;; in place, its evil states' maps kept); a face's spec; a hook or an advice
;; no longer added taken off (not one moved to another changed file); a
;; repeating timer not started twice; evil's state maps bound into
;; themselves taken out (doom-0buf). Then this config's own files loaded
;; twice: their keymaps, hooks, advice, timers and lists as loaded once.

(+test-load "config/emacs/reload")

(defvar +my/features-off nil)           ; config.el's, let-bound here

;; ====== HELPERS ======

(defun +test-rl--write (dir files)
  "FILES ((NAME . TEXT)...) written in DIR, each a lexical-binding file."
  (pcase-dolist (`(,name . ,text) files)
    (let ((file (expand-file-name name dir)))
      (make-directory (file-name-directory file) t)
      (with-temp-file file
        (insert ";;; -*- lexical-binding: t; -*-\n" text "\n")))))

(defun +test-rl--config (files)
  "A config of the test's, FILES in it (`+test-rl--write'), loaded as Doom
loads it: config.el and the files its load!s name. Its folder."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "reload/config-") t))))
    (+test-rl--write dir files)
    (let ((doom-user-dir dir))
      (doom-load (expand-file-name "config.el" dir)))
    dir))

(defun +test-rl--reload (dir changes &optional names)
  "DIR's config changed to CHANGES (`+test-rl--write''s; a name with no
text: gone), then those files (or NAMES) reloaded, as they were before
given: (FAILED LINES...), LINES (KIND TEXT)."
  (let ((old (file-name-as-directory (make-temp-file (+test-tmp-file "reload/old-") t)))
        (report (make-temp-file (+test-tmp-file "reload/report-"))))
    (pcase-dolist (`(,name . ,_) changes)
      (let ((file (expand-file-name name dir)))
        (when (file-exists-p file)
          (make-directory (file-name-directory (expand-file-name name old)) t)
          (copy-file file (expand-file-name name old)))))
    (pcase-dolist (`(,name . ,text) changes)
      (if text
          (+test-rl--write dir (list (cons name text)))
        (delete-file (expand-file-name name dir))))
    (let* ((doom-user-dir dir)
           (failed (+my/reload (or names (mapcar #'car changes)) old report)))
      (cons failed
            (mapcar (lambda (line) (split-string line "\t"))
                    (split-string (with-temp-buffer (insert-file-contents report) (buffer-string)) "\n" t))))))

(defun +test-rl--said (run kind regexp)
  "Non-nil if RUN said a line of KIND matching REGEXP."
  (seq-some (lambda (line) (and (equal (car line) (symbol-name kind)) (string-match-p regexp (cadr line))))
            (cdr run)))

(defvar +test-rl-log nil "What the test configs' files did as they loaded, the latest first.")

;; ====== WHICH, IN WHICH ORDER ======

(ert-deftest reload/files-in-doom-s-order ()
  "The changed files loaded in the order Doom loads them, whatever order
they're given in: an entry before its parts; in it, a changed part in its
place, an unchanged one skipped, a new one loaded. A changed file not
loaded yet (on first use) left, said; each loaded said."
  (setq +test-rl-log nil)
  (let ((dir (+test-rl--config
              '(("config.el" . "(load! \"config/a\")\n;; (load! \"config/c\")\n(load! \"config/b\")")
                ("config/a.el" . "(push 'a +test-rl-log)\n(load! \"a/one\")\n(load! \"a/two\")\n(push 'a-end +test-rl-log)")
                ("config/a/one.el" . "(push 'one +test-rl-log)")
                ("config/a/two.el" . "(push 'two +test-rl-log)")
                ("config/b.el" . "(push 'b +test-rl-log)\n(with-eval-after-load '+test-rl-later (load! \"b/lazy\"))")
                ("config/b/lazy.el" . "(push 'lazy +test-rl-log)")
                ("config/c.el" . "(push 'c +test-rl-log)")))))
    (should (equal (reverse +test-rl-log) '(a one two a-end b)))
    ;; Doom's order: what config.el loads, depth first; one in a comment not.
    (should (equal (mapcar (lambda (file) (file-relative-name file dir)) (+my/reload--order dir))
                   '("config.el" "config/a.el" "config/a/one.el" "config/a/two.el" "config/b.el" "config/b/lazy.el")))
    (setq +test-rl-log nil)
    (let ((run (+test-rl--reload
                dir '(("config/b/lazy.el" . "(push 'lazy-new +test-rl-log)")
                      ("config/a/two.el" . "(push 'two-new +test-rl-log)")
                      ("config/a/three.el" . "(push 'three +test-rl-log)")
                      ("config/a.el" . "(push 'a +test-rl-log)\n(load! \"a/one\")\n(load! \"a/three\")\n(load! \"a/two\")\n(push 'a-end +test-rl-log)")))))
      (should (eql (car run) 0))
      (should (equal (reverse +test-rl-log) '(a three two-new a-end)))
      (should (equal (mapcar (lambda (line) (replace-regexp-in-string " ([0-9.]+ s)" "" (cadr line))) (cdr run))
                     '("config/a.el" "config/a/three.el, new" "config/a/two.el"
                       "config/b/lazy.el: not loaded in your Emacs, its new code loads when first used")))
      (should (equal (mapcar #'car (cdr run)) '("ok" "ok" "ok" "info"))))
    ;; Loaded on first use: its new code.
    (setq +test-rl-log nil)
    (provide '+test-rl-later)
    (should (equal +test-rl-log '(lazy-new)))))

(ert-deftest reload/config-el-and-a-new-entry ()
  "config.el changed: its settings again, a new entry it loads loaded, the
others it loads skipped."
  (setq +test-rl-log nil)
  (let ((dir (+test-rl--config
              '(("config.el" . "(setq +test-rl-setting 1)\n(load! \"config/a\")")
                ("config/a.el" . "(push 'a +test-rl-log)")))))
    (setq +test-rl-log nil)
    (let ((run (+test-rl--reload
                dir '(("config.el" . "(setq +test-rl-setting 2)\n(load! \"config/a\")\n(load! \"config/new\")")
                      ("config/new.el" . "(push 'new +test-rl-log)")))))
      (should (eql (car run) 0))
      (should (eql (bound-and-true-p +test-rl-setting) 2))
      (should (equal +test-rl-log '(new)))
      (should (+test-rl--said run 'ok "\\`config/new\\.el, new")))))

(ert-deftest reload/order-of-this-config ()
  "This config's own order: config.el, its entries in turn, each entry's
parts after it, before the next entry; a part loaded in an after! too."
  (let* ((order (mapcar (lambda (file) (file-relative-name file +test-root))
                        (+my/reload--order +test-root)))
         (at (lambda (name) (seq-position order name))))
    (should (equal (seq-take order 3) '("config.el" "config/emacs.el" "config/emacs/libraries.el")))
    (should (< (funcall at "config/emacs/reload.el") (funcall at "config/tiling.el")))
    (should (< (funcall at "config/commit.el") (funcall at "config/commit/git.el") (funcall at "config/examples.el")))
    (should (< (funcall at "config/telegram.el") (funcall at "config/telegram/chats.el")
               (funcall at "config/telegram/modeline.el") (funcall at "config/email.el")))
    (should (= (length order) (length (delete-dups (copy-sequence order)))))))

;; ====== FEATURES TURNED OFF ======

(ert-deftest reload/a-feature-turned-off ()
  "config.el's (+my/feature! NAME) loads config/NAME, in its place. A
changed file of a feature turned off: not loaded, said; one turned off since
Emacs started (config.el loaded again): loaded until a restart, said; one
turned back on: loaded."
  (setq +test-rl-log nil)
  (let* ((+my/features-optional nil)
         (+my/features-off '(b))
         (dir (+test-rl--config
               '(("config.el" . "(load! \"config/first\")\n(+my/feature! a)\n(+my/feature! b)")
                 ("config/first.el" . "(push 'first +test-rl-log)")
                 ("config/a.el" . "(push 'a +test-rl-log)\n(load! \"a/one\")")
                 ("config/a/one.el" . "(push 'one +test-rl-log)")
                 ("config/b.el" . "(push 'b +test-rl-log)")))))
    (should (equal (reverse +test-rl-log) '(first a one)))
    (should (equal (mapcar (lambda (file) (file-relative-name file dir)) (+my/reload--order dir))
                   '("config.el" "config/first.el" "config/a.el" "config/a/one.el" "config/b.el")))
    ;; b's file changed, b off: not loaded.
    (setq +test-rl-log nil)
    (let ((run (+test-rl--reload dir '(("config/b.el" . "(push 'b-new +test-rl-log)")))))
      (should (eql (car run) 0))
      (should-not +test-rl-log)
      (should (equal (cdr run) '(("info" "config/b.el: b turned off (+my/features-off), not loaded")))))
    ;; a turned off, b on (.local/init.el, config.el loaded again): a stays
    ;; until a restart, said; b loaded.
    (setq +test-rl-log nil
          +my/features-off '(a))
    (let ((run (+test-rl--reload dir '(("config.el" . "(load! \"config/first\")\n(+my/feature! a)\n(+my/feature! b)")))))
      (should (eql (car run) 0))
      (should (equal +test-rl-log '(b-new)))
      (should (+test-rl--said run 'ok "\\`config/b\\.el, new"))
      (should (+test-rl--said run 'restart "\\`turned off (\\+my/features-off), loaded since Emacs started: a; off once it restarts\\'")))))

;; ====== ERRORS ======

(ert-deftest reload/an-error-said-the-rest-loaded ()
  "A file failing: said (its name, the error), counted; the others loaded,
the file loading it too (its forms after it)."
  (setq +test-rl-log nil)
  (let ((dir (+test-rl--config
              '(("config.el" . "(load! \"config/a\")\n(load! \"config/b\")")
                ("config/a.el" . "(push 'a +test-rl-log)\n(load! \"a/one\")\n(load! \"a/two\")\n(push 'a-end +test-rl-log)")
                ("config/a/one.el" . "(push 'one +test-rl-log)")
                ("config/a/two.el" . "(push 'two +test-rl-log)")
                ("config/b.el" . "(push 'b +test-rl-log)")))))
    (setq +test-rl-log nil)
    (let ((run (+test-rl--reload
                dir '(("config/a.el" . "(push 'a2 +test-rl-log)\n(load! \"a/one\")\n(load! \"a/two\")\n(push 'a-end +test-rl-log)")
                      ("config/a/one.el" . "(push 'one +test-rl-log)\n(error \"Broken\\nhere\")")
                      ("config/b.el" . "(push 'b2 +test-rl-log)")))))
      (should (eql (car run) 1))
      (should (equal (reverse +test-rl-log) '(a2 one a-end b2)))
      (should (+test-rl--said run 'fail "\\`config/a/one\\.el: .*Broken here"))
      (should (+test-rl--said run 'ok "\\`config/a\\.el ("))
      (should (+test-rl--said run 'ok "\\`config/b\\.el (")))))

;; ====== AS LOADING IT ONCE ======

(defconst +test-rl--defaults-before "
(defvar +test-rl-same '(1 2))
(defvar +test-rl-changed '(1 2))
(defvar +test-rl-set-since 'old)
(defvar +test-rl-file (expand-file-name \"x\" \"/tmp/\"))
(defvar +test-rl-impure (progn (setq +test-rl-side 1) 1))
(defvar-local +test-rl-local 'old)
(defcustom +test-rl-custom 1 \"x\" :type 'integer :group 'emacs)
(defvar +test-rl-table (make-hash-table))
(defvar +test-rl-map (let ((map (make-sparse-keymap))) (define-key map \"a\" #'ignore) map))
(evil-define-key* 'normal +test-rl-map \"x\" #'ignore)
(defvar +test-rl-after nil)"
  "A file's defaults, before.")

(defconst +test-rl--defaults-after "
(defvar +test-rl-same '(1 2))
(defvar +test-rl-changed '(1 2 3))
(defvar +test-rl-set-since 'new)
(defvar +test-rl-file (expand-file-name \"y\" \"/tmp/\"))
(defvar +test-rl-impure 2)
(defvar-local +test-rl-local 'new)
(defcustom +test-rl-custom 2 \"x\" :type 'integer :group 'emacs)
(defvar +test-rl-table (make-hash-table :test #'equal))
(defvar +test-rl-map (let ((map (make-sparse-keymap))) (define-key map \"b\" #'ignore) map))
(evil-define-key* 'normal +test-rl-map \"x\" #'ignore)
(defvar +test-rl-after +test-rl-changed)"
  "The same file's, after.")

(ert-deftest reload/a-default-changed ()
  "A variable whose default changed: set to its new one while still its
old default (a file name; a buffer-local one's default, a buffer's own
kept; a keymap in place, evil's state map in it kept); kept, said, when
set since, customized, a table of its state, or its old default not told
\(code doing more than give a value: not run)."
  (let ((dir (+test-rl--config `(("config.el" . "(load! \"config/c\")")
                                 ("config/c.el" . ,+test-rl--defaults-before)))))
    (defvar +test-rl-side)
    (setq +test-rl-set-since 'mine
          +test-rl-side nil)
    (customize-set-variable '+test-rl-custom 5)
    (let ((map +test-rl-map)
          (table +test-rl-table)
          (buffer (generate-new-buffer " rl")))
      (with-current-buffer buffer (setq +test-rl-local 'own))
      (let ((run (+test-rl--reload dir `(("config/c.el" . ,+test-rl--defaults-after)))))
        (should (eql (car run) 0))
        (should (equal +test-rl-same '(1 2)))
        (should (equal +test-rl-changed '(1 2 3)))
        (should (equal +test-rl-after '(1 2 3)))
        (should (equal +test-rl-file "/tmp/y"))
        (should (eq (default-value '+test-rl-local) 'new))
        (should (eq (buffer-local-value '+test-rl-local buffer) 'own))
        (should (eq +test-rl-set-since 'mine))
        (should (eql +test-rl-custom 5))
        (should (eq +test-rl-table table))
        (should (eql +test-rl-impure 1))
        (should-not +test-rl-side)            ; its old default not run
        ;; The keymap: the same one, its new keys, evil's state kept.
        (should (eq +test-rl-map map))
        (should (eq (lookup-key map "b") #'ignore))
        (should-not (lookup-key map "a"))
        (should (eq (lookup-key (evil-get-auxiliary-keymap map 'normal) "x") #'ignore))
        ;; +test-rl-after's new default: +test-rl-changed's.
        (should (+test-rl--said run 'info "\\`config/c\\.el: set to its new default: \\+test-rl-after, \\+test-rl-changed, \\+test-rl-file, \\+test-rl-local, \\+test-rl-map\\'"))
        (should (+test-rl--said run 'restart "\\`config/c\\.el: its default changed, kept .*: \\+test-rl-custom, \\+test-rl-impure, \\+test-rl-set-since, \\+test-rl-table\\'")))
      (kill-buffer buffer))))

(ert-deftest reload/a-default-not-reached ()
  "A variable whose default changed, its defvar not reached (an error
before it): as it was, said kept."
  (let ((dir (+test-rl--config '(("config.el" . "(load! \"config/c\")")
                                 ("config/c.el" . "(defvar +test-rl-unreached 1)")))))
    (let ((run (+test-rl--reload dir '(("config/c.el" . "(error \"Before\")\n(defvar +test-rl-unreached 2)")))))
      (should (eql (car run) 1))
      (should (eql +test-rl-unreached 1))
      (should (+test-rl--said run 'restart "kept .*: \\+test-rl-unreached\\'")))))

(ert-deftest reload/a-face-s-spec-changed ()
  "A face whose spec changed: its new spec, as eval-defun gives it; one set
since it was defined kept, said."
  (let ((dir (+test-rl--config
              '(("config.el" . "(load! \"config/f\")")
                ("config/f.el" . "(defface +test-rl-face '((t :foreground \"red\")) \"x\" :group 'emacs)\n(defface +test-rl-face-set '((t :foreground \"red\")) \"x\" :group 'emacs)")))))
    (face-spec-set '+test-rl-face-set '((t :foreground "green")) 'face-override-spec)
    (let ((run (+test-rl--reload
                dir '(("config/f.el" . "(defface +test-rl-face '((t :foreground \"blue\")) \"x\" :group 'emacs)\n(defface +test-rl-face-set '((t :foreground \"blue\")) \"x\" :group 'emacs)")))))
      (should (eql (car run) 0))
      (should (equal (face-attribute '+test-rl-face :foreground) "blue"))
      (should (equal (face-attribute '+test-rl-face-set :foreground) "green"))
      (should (+test-rl--said run 'info "face set to its new spec: \\+test-rl-face\\'"))
      (should (+test-rl--said run 'restart "face spec changed, kept .*: \\+test-rl-face-set\\'")))))

(ert-deftest reload/hooks-and-advice-no-longer-added ()
  "A hook or an advice the file no longer adds: taken off, said; one still
added there once; one moved to another changed file kept."
  (let ((dir (+test-rl--config
              '(("config.el" . "(load! \"config/h\")\n(load! \"config/i\")")
                ("config/h.el" . "(defvar +test-rl-hook nil)
(defun +test-rl-target () 1)
(add-hook '+test-rl-hook #'+test-rl-kept)
(add-hook '+test-rl-hook #'+test-rl-dropped)
(add-hook '+test-rl-hook #'+test-rl-moved)
(add-hook '+test-rl-hook (lambda () 'old))
(advice-add '+test-rl-target :around #'+test-rl-around)
(defadvice! +test-rl-before (&rest _) :before #'+test-rl-target nil)
(defadvice! +test-rl-gone (&rest _) :before '(+test-rl-target) nil)
(add-function :after (symbol-function '+test-rl-target) #'ignore)")
                ("config/i.el" . "")))))
    (let ((run (+test-rl--reload
                dir '(("config/h.el" . "(defvar +test-rl-hook nil)
(defun +test-rl-target () 1)
(add-hook '+test-rl-hook #'+test-rl-kept)
(add-hook '+test-rl-hook (lambda () 'new))
(defadvice! +test-rl-before (&rest _) :before #'+test-rl-target nil)")
                      ("config/i.el" . "(add-hook '+test-rl-hook #'+test-rl-moved)")))))
      (should (eql (car run) 0))
      (should (equal (seq-filter #'symbolp +test-rl-hook) '(+test-rl-moved +test-rl-kept)))
      (should (equal (mapcar #'funcall (seq-remove #'symbolp +test-rl-hook)) '(new)))
      (should (advice-member-p '+test-rl-before '+test-rl-target))
      (should-not (advice-member-p '+test-rl-around '+test-rl-target))
      (should-not (advice-member-p '+test-rl-gone '+test-rl-target))
      (should (+test-rl--said run 'info "\\`config/h\\.el: no longer added, taken off: .*\\+test-rl-dropped from \\+test-rl-hook")))))

(ert-deftest reload/a-timer-not-started-twice ()
  "A repeating timer the file starts as it loads, without stopping the one
before: the earlier stopped, said."
  (let ((dir (+test-rl--config
              '(("config.el" . "(load! \"config/t\")")
                ("config/t.el" . "(run-with-idle-timer 600 t #'+test-rl-tick)")))))
    (unwind-protect
        (let ((run (+test-rl--reload dir '(("config/t.el" . "(run-with-idle-timer 600 t #'+test-rl-tick)\n")))))
          (should (eql (car run) 0))
          (should (= 1 (seq-count (lambda (timer) (eq (timer--function timer) '+test-rl-tick)) timer-idle-list)))
          (should (+test-rl--said run 'info "its timer started again, the one before stopped: \\+test-rl-tick")))
      (cancel-function-timers '+test-rl-tick))))

(ert-deftest reload/evil-s-states-not-nested ()
  "A walk binding a map's keys into its evil states again (doom-0buf's):
evil's state maps it binds into themselves taken out, said."
  (let* ((walk "(defvar +test-rl-walk-map (make-sparse-keymap))
(define-key +test-rl-walk-map \"j\" #'ignore)
(let (bindings)
  (map-keymap-internal (lambda (event binding) (push (cons (vector event) binding) bindings)) +test-rl-walk-map)
  (pcase-dolist (`(,keys . ,binding) bindings)
    (evil-define-key* '(normal motion) +test-rl-walk-map keys binding)))")
         (dir (+test-rl--config `(("config.el" . "(load! \"config/w\")")
                                  ("config/w.el" . ,walk)))))
    (let ((run (+test-rl--reload dir `(("config/w.el" . ,(concat walk "\n"))))))
      (should (eql (car run) 0))
      (dolist (state '(normal-state motion-state))
        (dolist (inner '(normal-state motion-state))
          (should-not (keymapp (lookup-key +test-rl-walk-map (vector state inner))))))
      (should (eq (lookup-key (evil-get-auxiliary-keymap +test-rl-walk-map 'normal) "j") #'ignore))
      (should (+test-rl--said run 'warn "bound into themselves .*\\+test-rl-walk-map (normal-state)")))))

;; ====== KEYS WAITING FOR A RESTART ======

(defconst +test-rl--keys-before "(defvar +test-rl-keys-map (make-sparse-keymap))
(define-key +test-rl-keys-map \"e\" #'+test-rl-startup-command)
(with-eval-after-load '+test-rl-never (load! \"k/lazy\"))"
  "A file binding a key to a command not defined as Emacs starts (a
restart doesn't change it), its part defining another loaded on first use.")

(defconst +test-rl--keys (concat +test-rl--keys-before "
(map! :leader :desc \"Module\" \"o z\" #'+test-rl-module-command)
(define-key +test-rl-keys-map \"a\" #'+test-rl-module-command)
(evil-define-key* 'normal +test-rl-keys-map \"c\" #'+test-rl-module-command)
(define-key +test-rl-keys-map \"d\" #'+test-rl-lazy-command)
(define-key +test-rl-keys-map \"b\" #'ignore)
(define-key +test-rl-keys-map [follow-link] 'mouse-face)")
  "The same file, its keys to a module's command added (a stand-in, not
defined, as a module init.el just turned on: Doom loads modules as Emacs
starts), and to its part's.")

(defun +test-rl--pressed (keys)
  "What pressing KEYS' command says: its user-error's text, or nil."
  (condition-case err
      (progn (call-interactively keys) nil)
    (user-error (cadr err))))

(ert-deftest reload/a-key-to-a-command-not-defined-yet ()
  "A key the reload binds to a command not defined until a restart (a
module's): it says so, naming scripts/restart.sh, not commandp's error;
the leader's (its description kept), another map's, an evil state's; said
under what waits for a restart. Once the command is defined, the key runs
it, and loading the file again (as a restart does) binds the command
itself. Left as they are: a key bound so before the reload (as Emacs
started: a restart doesn't change it), one to a command of the config's
own (its part loaded on first use), to a defined command, to a quoted
symbol (follow-link's mouse-face: no command)."
  (let ((dir (+test-rl--config `(("config.el" . "(load! \"config/k\")")
                                 ("config/k.el" . ,+test-rl--keys-before)
                                 ("config/k/lazy.el" . "(defun +test-rl-lazy-command () (interactive))")))))
    (unwind-protect
        (let* ((run (let ((noninteractive nil)) ; map! binds keys, as +test-load
                      (+test-rl--reload dir `(("config/k.el" . ,+test-rl--keys)))))
               (leader (lookup-key doom-leader-map (kbd "o z")))
               (key (lookup-key +test-rl-keys-map "a"))
               (state (lookup-key (evil-get-auxiliary-keymap +test-rl-keys-map 'normal) "c")))
          (should (eql (car run) 0))
          ;; In the command's place: one of its name, saying it waits.
          (dolist (command (list leader key state))
            (should (commandp command))
            (should-not (eq command '+test-rl-module-command))
            (should (equal (symbol-name command) "+test-rl-module-command")))
          (should (equal (cdr (assq ?z (lookup-key doom-leader-map "o"))) (cons "Module" leader)))
          (should (string-match-p "\\`Module needs a restart of Emacs (\\+test-rl-module-command isn't defined until then): run .*/scripts/restart\\.sh\\'"
                                  (+test-rl--pressed leader)))
          (should (string-match-p "\\`\\+test-rl-module-command needs a restart of Emacs, not defined until then: run .*/scripts/restart\\.sh\\'"
                                  (+test-rl--pressed key)))
          (should (string-match-p "needs a restart" (documentation key)))
          ;; Left as they are.
          (should (eq (lookup-key +test-rl-keys-map "e") '+test-rl-startup-command))
          (should (eq (lookup-key +test-rl-keys-map "d") '+test-rl-lazy-command))
          (should (eq (lookup-key +test-rl-keys-map "b") #'ignore))
          (should (eq (lookup-key +test-rl-keys-map [follow-link]) 'mouse-face))
          ;; Said, each key once, under what waits for a restart.
          (let ((line (seq-find (lambda (line) (equal (car line) "restart")) (cdr run))))
            (should (string-match "\\`keys bound to a command not defined until a restart .*, saying so until then: \\(.*\\)\\'" (cadr line)))
            (should (equal (sort (split-string (match-string 1 (cadr line)) ", ") #'string<)
                           '("<normal-state> c in +test-rl-keys-map (+test-rl-module-command)"
                             "SPC o z (+test-rl-module-command)"
                             "a in +test-rl-keys-map (+test-rl-module-command)"))))
          ;; The command defined (a package loaded): run.
          (defvar +test-rl-ran)
          (setq +test-rl-ran nil)
          (defalias '+test-rl-module-command (lambda () (interactive) (setq +test-rl-ran 'ran)))
          (should-not (+test-rl--pressed key))
          (should (eq +test-rl-ran 'ran))
          ;; Loaded again with it defined, as after a restart: the command itself.
          (let ((again (let ((noninteractive nil))
                         (+test-rl--reload dir `(("config/k.el" . ,(concat +test-rl--keys "\n")))))))
            (should (eql (car again) 0))
            (should (eq (lookup-key doom-leader-map (kbd "o z")) '+test-rl-module-command))
            (should (eq (lookup-key +test-rl-keys-map "a") '+test-rl-module-command))
            (should-not (+test-rl--said again 'restart "keys bound"))))
      (fmakunbound '+test-rl-module-command)
      (define-key doom-leader-map (kbd "o z") nil t))))

;; ====== THIS CONFIG'S FILES, LOADED TWICE ======

(defconst +test-rl--files
  '("config/emacs" "config/tiling" "config/banner" "config/stripe" "config/treemacs" "config/git"
    "config/merge" "config/commit" "config/examples" "config/editor" "config/lsp" "config/agent-shell"
    "config/agent-ui" "config/voice" "config/database" "config/agent-workspace" "config/agent-workflow"
    "config/presence" "config/telegram" "config/email" "config/notify" "config/webkit" "config/markdown"
    "config/mermaid" "config/html" "config/pdf" "config/image" "config/excalidraw" "config/projectile"
    "config/beads" "config/search")
  "This config's entries, as config.el loads them, their parts with them.")

(defun +test-rl--state ()
  "What loading a file again could do twice: each hook's functions, each
keymap's bindings, each function's advice, the timers' functions, each
list's length."
  (let (hooks maps advice lists)
    (mapatoms
     (lambda (symbol)
       (when (and (default-boundp symbol) (not (keywordp symbol)))
         (let ((value (default-value symbol)))
           (cond ((and (consp value) (eq (car value) 'keymap))
                  (push (cons symbol (copy-keymap value)) maps))
                 ((and (string-match-p "-\\(hook\\|functions\\)\\'" (symbol-name symbol)) (proper-list-p value))
                  (push (cons symbol (copy-sequence value)) hooks))
                 ((proper-list-p value)
                  (push (cons symbol (length value)) lists)))))
       (when (and (fboundp symbol) (advice--p (advice--symbol-function symbol)))
         (let (fns)
           (advice-mapc (lambda (fn _) (push fn fns)) symbol)
           (push (cons symbol fns) advice)))))
    (list :hooks hooks :maps maps :advice advice :lists lists
          :timers (sort (mapcar (lambda (timer) (format "%S" (timer--function timer)))
                                (append timer-list timer-idle-list))
                        #'string<))))

(defconst +test-rl--changing
  '(load-history current-load-list values command-history load-path features
    after-load-alist +my/compile--pending +my/gc--counts)
  "What loading anything changes, not work done twice (+my/gc--counts: the
memory counts at the last garbage collection).")

(ert-deftest reload/this-config-s-files-twice ()
  "This config's entries and their parts loaded again, unchanged (as
scripts/config-reload.sh after a merge touching them all): their
keymaps (evil's states' maps), hooks, advice, timers and lists as after
one load."
  (apply #'+test-load +test-rl--files)
  (let* ((files (mapcan (lambda (entry)
                          (let ((dir (expand-file-name entry +test-root)))
                            (cons (concat entry ".el")
                                  (and (file-directory-p dir)
                                       (mapcar (lambda (file) (file-relative-name file +test-root))
                                               (directory-files-recursively dir "\\.el\\'"))))))
                        +test-rl--files))
         (loaded (seq-filter (lambda (file) (+my/reload--loaded-p (expand-file-name file +test-root))) files))
         (before (+test-rl--state))
         (report (make-temp-file (+test-tmp-file "reload/report-")))
         (failed (prog1 (let ((noninteractive nil)) ; map! binds keys, as +test-load
                          (+my/reload files +test-root report))
                   ;; config/emacs/compile.el's pass stopped again, as +test-load does.
                   (+test-load)))
         (after (+test-rl--state)))
    (should (> (length loaded) 20))
    (should (eql failed 0))
    (let ((lines (with-temp-buffer (insert-file-contents report) (buffer-string))))
      (should (= (length loaded) (cl-count-if (lambda (line) (string-prefix-p "ok\t" line))
                                              (split-string lines "\n" t))))
      (should-not (string-match-p "^\\(fail\\|warn\\|restart\\)" lines)))
    (dolist (key '(:hooks :maps :advice :timers))
      (let ((was (plist-get before key))
            (now (plist-get after key)))
        (if (eq key :timers)
            (should (equal now was))
          (pcase-dolist (`(,symbol . ,value) now)
            (let ((old (assq symbol was)))
              (when old
                (unless (equal value (cdr old))
                  (ert-fail (list key symbol (and (eq key :hooks) (list (cdr old) value)))))))))))
    (pcase-dolist (`(,symbol . ,length) (plist-get after :lists))
      (let ((old (assq symbol (plist-get before :lists))))
        (when (and old (not (memq symbol +test-rl--changing)) (> length (cdr old)))
          (ert-fail (list :list symbol (cdr old) length)))))))
