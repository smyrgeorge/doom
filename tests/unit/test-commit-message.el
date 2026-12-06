;;; tests/unit/test-commit-message.el -*- lexical-binding: t; -*-
;; config/commit/message.el: the message box under the tree. Real git and
;; Magit in a temp repository: the box shown under the tree in the sidebar's
;; column, with the panel and gone with it (its message kept); Commit (its
;; git run in the background: the commit made, the box emptied, the tree read
;; again); nothing staged, no message; a failing hook (the message kept);
;; Commit and Push (a bare remote; a failing push keeps the commit); the bar:
;; its two buttons only, their keys said on hover.

(load (expand-file-name "../helper-commit" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(setq treemacs-persist-file (+test-tmp-file "treemacs/persist")
      treemacs-last-error-persist-file (+test-tmp-file "treemacs/last-error"))

(defmacro +test-commit-message (&rest body)
  "BODY in a temp repository with a.txt changed and b.txt staged, a.txt
shown, the commit panel opened (the tree selected); its buffers killed
after."
  (declare (indent 0))
  `(+test-with-reset
     (+test-commit-with-repo
       (+test-commit-write "a.txt" "a\n")
       (+test-commit-write "b.txt" "b\n")
       (+test-commit-git "add" ".")
       (+test-commit-git "commit" "-qm" "one")
       (+test-commit-write "a.txt" "A\n")
       (+test-commit-write "b.txt" "B\n")
       (+test-commit-git "add" "b.txt")
       (find-file "a.txt")
       (unwind-protect (progn (+my/commit) ,@body)
         ;; Its git processes (a push) ended first: their buffers go below.
         (+test-wait-for (lambda () (not (seq-some (lambda (p) (and (process-live-p p)
                                                                    (stringp (car (process-command p)))
                                                                    (string-match-p "git" (car (process-command p)))))
                                                   (process-list))))
                         20)
         (dolist (buffer (buffer-list))
           (when (or (buffer-local-value '+my/commit-tree-mode buffer)
                     (buffer-local-value '+my/commit-message-mode buffer))
             (kill-buffer buffer)))))))

(defun +test-commit-message-box ()
  "The message box's window."
  (or (+my/commit--message-window) (error "No message box")))

(defun +test-commit-message-commit ()
  "Commit from the box, waiting for its git to end."
  (with-selected-window (+test-commit-message-box)
    (+my/commit-commit)
    (+test-wait-for (lambda () (null +my/commit--running)) 20)))

(defun +test-commit-message-log ()
  "git log's subjects, the latest first."
  (split-string (+test-commit-git "log" "--format=%s") "\n" t))

;; ====== THE BOX ======

(ert-deftest commit-message/under-the-tree ()
  (+test-commit-message
    (let ((tree (+my/commit--sidebar-window))
          (box (+test-commit-message-box)))
      (should (eq (window-parameter box 'window-side) (window-parameter tree 'window-side)))
      (should (> (window-top-line box) (window-top-line tree)))
      (should (= (window-left-column box) (window-left-column tree)))
      (with-current-buffer (window-buffer box)
        (should git-commit-mode)
        (should (equal mode-line-format (+my/commit--message-mode-line)))
        ;; Its two buttons only: their keys said on hover.
        (let ((bar (+my/commit--message-bar)))
          (should (equal (string-trim (substring-no-properties bar)) "Commit    Commit and Push"))
          (should (equal (get-text-property (string-match "Commit " bar) 'help-echo bar)
                         "mouse-1: Commit (C-c C-c)"))
          (should (equal (get-text-property (string-match "Commit and Push" bar) 'help-echo bar)
                         "mouse-1: Commit and Push (C-c C-p)")))))))

(ert-deftest commit-message/its-look ()
  "A placeholder while empty, gone once typed; no current line's highlight;
a thin line over the box (its header line: an image 2 pixels high)."
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (let ((placeholder (lambda () (overlay-get +my/commit--placeholder 'before-string))))
        (should (equal (substring-no-properties (funcall placeholder)) "Commit message"))
        (insert "A")
        (should-not (funcall placeholder))
        (erase-buffer)
        (should (funcall placeholder)))
      (should-not display-line-numbers)
      (should-not (bound-and-true-p display-line-numbers-mode))
      (should-not (bound-and-true-p hl-line-mode))
      (should (local-variable-p 'global-hl-line-mode))
      (should-not global-hl-line-mode)
      ;; The line: an image where images show (not in batch).
      (should (equal header-line-format '(:eval (+my/commit--rule-string))))
      (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t)))
        (should (eq (car-safe (get-text-property 0 'display (+my/commit--rule-string))) 'image)))
      (cl-letf (((symbol-function 'display-images-p) #'ignore))
        (should-not (+my/commit--rule-string))))))

(ert-deftest commit-message/a-mode-line-of-its-own ()
  "Without doom-modeline: the bar of buttons. With it: its commit-message
layout, doom-modeline's bar (the mode lines' height) then the buttons."
  (+test-commit-message
    (unless (featurep 'doom-modeline)
      (should (equal (+my/commit--message-mode-line) '(:eval (+my/commit--message-bar)))))
    (require 'doom-modeline)
    (should (equal (+my/commit--message-mode-line) (list "%e" (doom-modeline 'commit-message))))
    (should (equal (cadr (assq 'commit-message doom-modeline--modelines)) '(bar commit-buttons)))
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (should (equal (string-trim (substring-no-properties (doom-modeline-segment--commit-buttons)))
                     "Commit    Commit and Push")))))

(ert-deftest commit-message/c-in-the-tree-goes-there ()
  (+test-commit-message
    (+my/commit-message-focus)
    (should (eq (selected-window) (+test-commit-message-box)))))

(ert-deftest commit-message/closed-with-the-panel-message-kept ()
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (insert "Draft"))
    (cl-letf (((symbol-function 'treemacs-select-window) #'ignore))
      (+my/commit-quit))
    (should-not (+my/commit--message-window))
    (+my/commit)
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (should (equal (buffer-string) "Draft")))
    ;; Back to the project tree: gone too (treemacs not opened here).
    (cl-letf (((symbol-function 'treemacs-select-window) #'ignore))
      (+my/commit-project-tree))
    (should-not (+my/commit--message-window))))

;; ====== COMMITTING ======

(ert-deftest commit-message/commit ()
  (+test-commit-message
    (progn
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (insert "Change b\n\nWhy it changed."))
      (+test-commit-message-commit)
      (should (equal (car (+test-commit-message-log)) "Change b"))
      (should (equal (string-trim (+test-commit-git "log" "-1" "--format=%B")) "Change b\n\nWhy it changed."))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (should (equal (buffer-string) ""))
        ;; In the history.
        (should (member "Change b\n\nWhy it changed.\n" (ring-elements log-edit-comment-ring))))
      ;; The tree read again: b.txt committed, a.txt still changed.
      (with-current-buffer (window-buffer (+my/commit--sidebar-window))
        (should-not (+my/commit-group-files +my/commit--repo 'staged))
        (should (+my/commit-group-files +my/commit--repo 'unstaged))))))

(ert-deftest commit-message/nothing-staged-no-message ()
  (+test-commit-message
    (with-selected-window (+test-commit-message-box)
      (should-error (+my/commit-commit) :type 'user-error) ; no message
      (insert "Message")
      (+test-commit-git "reset" "-q")
      (should-error (+my/commit-commit) :type 'user-error) ; nothing staged
      (should (equal (buffer-string) "Message")))
    (should (equal (+test-commit-message-log) '("one")))))

(ert-deftest commit-message/a-failing-hook-keeps-the-message ()
  (+test-commit-message
    (let ((hook (expand-file-name ".git/hooks/pre-commit")))
      (make-directory (file-name-directory hook) t)
      (with-temp-file hook (insert "#!/bin/sh\necho 'not today' >&2\nexit 1\n"))
      (set-file-modes hook #o755)
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (insert "Blocked"))
      (+test-commit-message-commit)
      (should (equal (+test-commit-message-log) '("one")))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (should (equal (buffer-string) "Blocked"))))))

;; ====== AMEND, THE HISTORY ======

(ert-deftest commit-message/keys ()
  (dolist (binding '(("C-c C-c" . +my/commit-commit) ("C-c C-p" . +my/commit-commit-and-push)))
    (should (eq (lookup-key +my/commit-message-mode-map (kbd (car binding))) (cdr binding))))
  (should (eq (lookup-key +my/commit-tree-mode-map "c") #'+my/commit-message-focus)))

;; ====== COMMIT AND PUSH ======

(defun +test-commit-message-remote ()
  "A bare repository as origin, main pushed there with its upstream set:
the remote's folder."
  (let ((remote (file-name-as-directory (make-temp-file (+test-tmp-file "commit-remote-") t))))
    (let ((default-directory remote))
      (+test-commit-git "init" "-q" "--bare"))
    (+test-commit-git "remote" "add" "origin" remote)
    (+test-commit-git "push" "-qu" "origin" "main")
    remote))

(defun +test-commit-message-remote-head (remote)
  "REMOTE's main, a hash."
  (let ((default-directory remote))
    (string-trim (+test-commit-git "rev-parse" "main"))))

(ert-deftest commit-message/commit-and-push ()
  (+test-commit-message
    (let ((remote (+test-commit-message-remote)))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (insert "Pushed")
        (+my/commit-commit-and-push)
        (+test-wait-for (lambda () (null +my/commit--running)) 20))
      (should (equal (car (+test-commit-message-log)) "Pushed"))
      (+test-wait-for (lambda () (equal (+test-commit-message-remote-head remote)
                                        (string-trim (+test-commit-git "rev-parse" "HEAD"))))
                      20)
      (should (equal (+test-commit-message-remote-head remote)
                     (string-trim (+test-commit-git "rev-parse" "HEAD"))))
      (should-not +my/commit--push-after))))

(ert-deftest commit-message/a-failing-push-keeps-the-commit ()
  (+test-commit-message
    (let ((remote (+test-commit-message-remote)))
      ;; The remote gone: the push fails.
      (delete-directory remote t)
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (insert "Not pushed")
        (+my/commit-commit-and-push)
        (+test-wait-for (lambda () (null +my/commit--running)) 20))
      ;; Its push run and failed (git's processes ended).
      (+test-wait-for (lambda () (not (seq-some (lambda (p) (and (process-live-p p)
                                                                 (member "push" (process-command p))))
                                                (process-list))))
                      20)
      (should (equal (car (+test-commit-message-log)) "Not pushed")))))

;; ====== THE OPTIONS ======

