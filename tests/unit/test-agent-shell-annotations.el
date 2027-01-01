;;; tests/unit/test-agent-shell-annotations.el -*- lexical-binding: t; -*-
;; config/agent-shell.el's COMMENTS FOR THE AGENT: agent-shell's annotations,
;; their keys (SPC o n), typed with Evil in a file and in a Magit diff, and
;; the comments reaching a session's prompt, from SPC o c and SPC o n s. No
;; agent: sessions are stand-ins at their prompt.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(require 'evil)

;; Magit's autoloads, as Doom loads them.
(let ((build (file-name-directory
              (directory-file-name (file-name-directory (locate-library "magit"))))))
  (dolist (package '("magit" "magit-section" "magit-delta" "magit-todos"))
    (load (expand-file-name (format "%s/%s-autoloads" package package) build) t t)))

(+test-load "config/git" "config/agent-shell")

(defconst +test-annotations--keys
  '(("o n n" agent-shell-annotate "Comment / edit the comment")
    ("o n s" agent-shell-annotation-submit-all "Send them all")
    ("o n d" agent-shell-annotation-delete "Delete the one here")
    ("o n D" agent-shell-annotation-clear-all "Delete them all")
    ("o n ]" agent-shell-annotation-next "Next comment")
    ("o n [" agent-shell-annotation-previous "Previous comment"))
  "(KEY COMMAND LABEL): each key after SPC.")

(defconst +test-annotations--at-startup
  (cons (featurep 'agent-shell)
        (mapcar (lambda (key) (commandp (nth 1 key))) +test-annotations--keys))
  "Whether agent-shell was loaded, and each key's command callable, before
anything loaded agent-shell.")

(require 'agent-shell)
(require 'magit)

;; ====== HELPERS ======

(defun +test-annotations--session (id)
  "A stand-in session at its empty prompt, its session's id ID (nil: not
chosen yet, as SPC o c starts one)."
  (let ((buffer (+test-buffer "Claude")))
    (with-current-buffer buffer
      (setq-local major-mode 'agent-shell-mode)
      (setq-local agent-shell-session-strategy 'prompt)
      (setq-local agent-shell--state (list (cons :session (list (cons :id id)))
                                          (cons :event-subscriptions nil)))
      (insert (propertize "Some output\n" 'field 'output) "Claude> ")
      (setq-local comint-last-prompt (cons (copy-marker (- (point) 8)) (copy-marker (point)))))
    buffer))

(defun +test-annotations--prompt (session)
  "What SESSION's prompt holds."
  (with-current-buffer session
    (buffer-substring-no-properties (cdr comint-last-prompt) (point-max))))

(defun +test-annotations--type (keys)
  "Type KEYS in the selected window's buffer, in Evil's normal state, SPC the
leader key as in Doom."
  (evil-local-mode 1)
  (evil-normal-state)
  (dolist (state '(normal visual))
    (evil-local-set-key state (kbd "SPC") doom-leader-map))
  (execute-kbd-macro (kbd keys)))

(defun +test-annotations--comments ()
  "The buffer's comments: (TEXT . COMMENT) each, by position."
  (mapcar (lambda (item) (cons (map-elt item :text) (map-elt item :comment)))
          (agent-shell-annotation--buffer-items)))

(defmacro +test-annotations--in (dir session &rest body)
  "BODY with SESSION the project's session, and the one a start gives, DIR its
folder. `comments' are what's typed when a comment is asked for, in order;
`asked' the yes or no questions, each answered with `answer'; `submitted'
the prompts submitted."
  (declare (indent 2))
  `(let ((comments nil) (asked nil) (answer t) (submitted nil)
         (agent-shell-context-sources '(annotations files region)) ; config.el's
         (agent-shell-preferred-agent-config 'claude-code)
         (agent-shell-prefer-viewport-interaction nil)
         (agent-shell-display-action '(display-buffer-same-window))
         (native-comp-enable-subr-trampolines nil))
     (ignore comments answer)
     (cl-letf (((symbol-function 'read-string) (lambda (&rest _) (pop comments)))
               ((symbol-function 'y-or-n-p) (lambda (prompt) (push prompt asked) answer))
               ((symbol-function 'agent-shell-cwd) (lambda () ,dir))
               ((symbol-function 'agent-shell--start) (lambda (&rest _) ,session))
               ((symbol-function 'agent-shell--shell-buffer) (lambda (&rest _) ,session))
               ((symbol-function 'shell-maker-busy) #'ignore)
               ((symbol-function 'shell-maker-submit)
                (lambda (&rest _) (push (+test-annotations--prompt (current-buffer)) submitted))))
       ,@body)))

(defmacro +test-annotations--with-file (&rest body)
  "BODY in code.el, a file of `dir' with four lines, in the selected window."
  (declare (indent 0))
  `(+test-with-reset
     (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "ann-") t)))
            (file (expand-file-name "code.el" dir)))
       (with-temp-file file (insert "(one)\n(two)\n(three)\n(four)\n"))
       (switch-to-buffer (find-file-noselect file))
       (goto-char (point-min))
       ,@body)))

;; ====== KEYS ======

(ert-deftest agent-shell-annotations/keys ()
  "SPC o n: a key each, described for which-key."
  (pcase-dolist (`(,key ,command ,label) +test-annotations--keys)
    (should (eq (lookup-key doom-leader-map (kbd key)) command))
    (let ((prefix (lookup-key doom-leader-map (kbd "o n"))))
      (should (equal (alist-get (aref (kbd key) 2) (cdr prefix)) (cons label command))))))

(defun +test-annotations--block-keys (block)
  "The keys BLOCK, a `map!' form of a prefix, binds under it: its own, its
prefixes', those of its `:when's (whether they're enabled or not)."
  (mapcan (lambda (item)
            (pcase item
              (`(,(or :prefix :prefix-map) (,key . ,_) . ,_) (list key))
              (`(:when ,_ . ,rest) (+test-annotations--block-keys rest))
              ((pred stringp) (list item))))
          (copy-sequence block)))

(ert-deftest agent-shell-annotations/keys-hide-no-other ()
  "SPC o n is free: neither Doom's own leader keys nor another file of this
config's bind it."
  (let ((bindings (locate-file "modules/config/default/+evil-bindings.el"
                               (list +test-doom-emacs-dir
                                     (expand-file-name "sources/doom+" +test-doom-emacs-dir)))))
    (should bindings)
    (with-temp-buffer
      (insert-file-contents bindings)
      (emacs-lisp-mode)
      (goto-char (point-min))
      (re-search-forward "(:prefix-map (\"o\" \\. \"open\")")
      (goto-char (match-beginning 0))
      (let ((keys (+test-annotations--block-keys (cddr (read (current-buffer))))))
        ;; Read right: a key, a prefix, one of a `:when'.
        (dolist (key '("A" "a" "D")) (should (member key keys)))
        (should-not (member "n" keys)))))
  (let (files)
    (dolist (file (cons (expand-file-name "config.el" +test-root)
                        (directory-files-recursively (expand-file-name "config" +test-root) "\\.el\\'")))
      (with-temp-buffer
        (insert-file-contents file)
        (when (re-search-forward "\"o n[\" ]" nil t)
          (push (file-relative-name file +test-root) files))))
    (should (equal files '("config/agent-shell.el")))))

(ert-deftest agent-shell-annotations/keys-before-agent-shell-loads ()
  "Every key is a command before agent-shell loads, which the config leaves
to its first use."
  (should-not (car +test-annotations--at-startup))
  (should (seq-every-p #'identity (cdr +test-annotations--at-startup))))

;; ====== IN A FILE ======

(ert-deftest agent-shell-annotations/in-a-file ()
  "Typed in a file: a comment on the line, on the lines selected (V), the one
at point edited; next and previous; one deleted, then all."
  (+test-annotations--with-file
    (+test-annotations--in dir nil
      (setq comments '("First" "Both"))
      (+test-annotations--type "SPC o n n")
      (+test-annotations--type "j V j SPC o n n")
      (should (equal (+test-annotations--comments)
                     '(("(one)" . "First") ("(two)\n(three)" . "Both"))))
      (should (evil-normal-state-p))
      ;; Moving.
      (goto-char (point-min))
      (+test-annotations--type "SPC o n ]")
      (should (= (line-number-at-pos) 2))
      (should-error (+test-annotations--type "SPC o n ]") :type 'user-error)
      (+test-annotations--type "SPC o n [")
      (should (= (line-number-at-pos) 1))
      ;; Edited, not added.
      (setq comments '("Changed"))
      (+test-annotations--type "SPC o n n")
      (should (equal (+test-annotations--comments)
                     '(("(one)" . "Changed") ("(two)\n(three)" . "Both"))))
      (+test-annotations--type "SPC o n d")
      (should (equal (+test-annotations--comments) '(("(two)\n(three)" . "Both"))))
      (+test-annotations--type "SPC o n D")
      (should-not (+test-annotations--comments))
      (should (= (length asked) 2))
      ;; The file itself is as it was.
      (should-not (buffer-modified-p)))))

;; ====== TO THE PROMPT ======

(ert-deftest agent-shell-annotations/spc-o-c-offers-them ()
  "SPC o c from a buffer with comments offers them: in the new session's
prompt, not sent, no blank line before them (config/agent-shell/prompt.el),
and gone from the buffer."
  (+test-annotations--with-file
    (let ((session (+test-annotations--session nil)))
      (+test-annotations--in dir session
        (setq comments '("First" "Both"))
        (+test-annotations--type "SPC o n n")
        (+test-annotations--type "j V j SPC o n n")
        (let ((buffer (current-buffer)))
          (+test-annotations--type "SPC o c")
          (should (equal asked '("Send 2 comments? ")))
          (should (equal (+test-annotations--prompt session)
                         "code.el:1\n\n> (one)\n\nFirst\n\ncode.el:2-3\n\n> (two)\n> (three)\n\nBoth"))
          (should-not submitted)
          (with-current-buffer buffer
            (should-not (+test-annotations--comments))
            (should-not agent-shell-annotation-mode)))))))

(ert-deftest agent-shell-annotations/spc-o-c-refused-or-none ()
  "SPC o c from a buffer without comments asks nothing and puts nothing in
the prompt; offered and refused, they stay in the buffer."
  (+test-annotations--with-file
    (let ((session (+test-annotations--session nil)))
      (+test-annotations--in dir session
        (+test-annotations--type "SPC o c")
        (should-not asked)
        (should (equal (+test-annotations--prompt session) ""))
        (setq comments '("First") answer nil)
        (+test-annotations--type "SPC o n n")
        (+test-annotations--type "SPC o c")
        (should (equal asked '("Send 1 comment? ")))
        (should (equal (+test-annotations--prompt session) ""))
        (should (equal (+test-annotations--comments) '(("(one)" . "First"))))))))

(ert-deftest agent-shell-annotations/sent-to-the-project-s-session ()
  "SPC o n s submits them to the project's session; with something typed in
its prompt, they're added to it, not submitted. Gone from the buffer."
  (dolist (typed '("" "Look at"))
    (+test-annotations--with-file
      (let ((session (+test-annotations--session "s-1"))
            (buffer (current-buffer)))
        (with-current-buffer session (goto-char (point-max)) (insert typed))
        (+test-annotations--in dir session
          (setq comments '("First"))
          (+test-annotations--type "SPC o n n")
          (+test-annotations--type "SPC o n s")
          (should (string-prefix-p typed (+test-annotations--prompt session)))
          (should (string-suffix-p "code.el:1\n\n> (one)\n\nFirst" (+test-annotations--prompt session)))
          (should (equal submitted (and (equal typed "")
                                        (list "code.el:1\n\n> (one)\n\nFirst"))))
          (with-current-buffer buffer
            (should-not (+test-annotations--comments))))))))

;; ====== IN A MAGIT DIFF ======

(ert-deftest agent-shell-annotations/in-a-magit-diff ()
  "Typed in a Magit diff: comments on an added and a removed line, kept when
it's refreshed, sent with the file's lines."
  (+test-annotations--with-file
    (let* ((home (file-name-as-directory (make-temp-file (+test-tmp-file "ann-home-") t)))
           (process-environment
            (append (list (concat "HOME=" home) (concat "GIT_CONFIG_GLOBAL=" home ".gitconfig")
                          "GIT_CONFIG_NOSYSTEM=1" "GIT_TERMINAL_PROMPT=0" "TERM=dumb")
                    process-environment))
           (default-directory dir)
           (magit-display-buffer-function #'magit-display-buffer-same-window-except-diff-v1)
           (session (+test-annotations--session nil)))
      (with-temp-file (expand-file-name ".gitconfig" home)
        (insert "[user]\n\tname = Tester\n\temail = tester@example.invalid\n"))
      (dolist (args '(("init" "-q") ("add" ".") ("commit" "-qm" "x")))
        (should (zerop (apply #'call-process "git" nil nil nil args))))
      (with-temp-file file (insert "(one)\n(2)\n(three)\n(four)\n"))
      (magit-diff-unstaged)
      (switch-to-buffer (magit-get-mode-buffer 'magit-diff-mode))
      (+test-annotations--in dir session
        (setq comments '("Why gone?" "Why this?"))
        (goto-char (point-min))
        (re-search-forward "^-(two)")
        (+test-annotations--type "SPC o n n")
        (+test-annotations--type "j SPC o n n")
        (magit-refresh-buffer)
        (should (equal (+test-annotations--comments)
                       '(("-(two)" . "Why gone?") ("+(2)" . "Why this?"))))
        (should-not (seq-some #'agent-shell-annotation--stale-p agent-shell-annotation--items))
        (let ((buffer (current-buffer)))
          (+test-annotations--type "SPC o c")
          (should (equal (+test-annotations--prompt session)
                         (concat "code.el:2\n\n> -(two)\n\nWhy gone?\n\n"
                                 "code.el:2\n\n> +(2)\n\nWhy this?")))
          (with-current-buffer buffer
            (should-not (+test-annotations--comments))))))))

;;; test-agent-shell-annotations.el ends here
