;;; tests/unit/test-commit-message.el -*- lexical-binding: t; -*-
;; config/commit/message.el: the message box under the tree. Real git and
;; Magit in a temp repository: the box shown under the tree in the sidebar's
;; column, with the panel and gone with it (its message kept); Commit (its
;; git run in the background: the commit made, the box emptied, the tree read
;; again); nothing staged, no message; a failing hook (the message kept);
;; Commit and Push (a bare remote; a failing push keeps the commit); the bar:
;; what's staged on its left, its button on its right (dimmed, why on hover,
;; until it can commit; its ↑ half pushing alone while the branch is ahead),
;; Committing…, the commit's hash a moment once done, how a push went.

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
         ;; Its git processes (a push) done first: their buffers go below.
         ;; Done, not just ended: an ended one can still have output to read
         ;; and its sentinel to run (it leaves `process-list' after them),
         ;; and read in a later test, Magit's buffer killed meanwhile, its
         ;; output broke the run ("error in process filter: Selecting
         ;; deleted buffer").
         (+test-wait-for (lambda () (not (seq-some (lambda (p) (and (stringp (car (process-command p)))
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
        (should (equal mode-line-format (+my/commit--message-mode-line)))))))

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
  "Without doom-modeline: the bar, its left then its button aligned right.
With it: its commit-message layout, doom-modeline's bar (the mode lines'
height) and the left, the button on the right."
  (+test-commit-message
    (unless (featurep 'doom-modeline)
      (should (equal (+my/commit--message-mode-line) '(:eval (+my/commit--message-bar))))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (pcase-let ((`(,_ ,left ,space ,button) (+my/commit--message-bar)))
          (should (equal (substring-no-properties left) "1 staged +1 −1"))
          (should (eq (car (get-text-property 0 'display space)) 'space))
          (should (equal (string-trim (substring-no-properties button)) "✓ Commit   ↑")))))
    (require 'doom-modeline)
    (should (equal (+my/commit--message-mode-line) (list "%e" (doom-modeline 'commit-message))))
    (should (equal (cdr (assq 'commit-message doom-modeline--modelines))
                   '((bar commit-status) (commit-buttons))))
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (should (equal (substring-no-properties (doom-modeline-segment--commit-status)) "1 staged +1 −1"))
      (should (equal (string-trim (substring-no-properties (doom-modeline-segment--commit-buttons)))
                     "✓ Commit   ↑")))))

;; ====== THE BAR ======

(defun +test-commit-message-repo ()
  "The changes the tree read last."
  (+my/commit--tree-repo +my/commit--message-root))

(defun +test-commit-message-halves ()
  "The bar's button's halves: ((LABEL ACTION HELP) ...), Commit's first."
  (let ((button (+my/commit--bar-button (+test-commit-message-repo)))
        (pos 0) halves)
    (while (setq pos (text-property-not-all pos (length button) 'help-echo nil button))
      (let ((end (or (next-single-property-change pos 'help-echo button) (length button))))
        (push (list (string-trim (substring-no-properties button pos end))
                    (get-text-property pos '+my/commit-action button)
                    (get-text-property pos 'help-echo button))
              halves)
        (setq pos end)))
    (nreverse halves)))

(defun +test-commit-message-left ()
  "What the bar's left says, the longest of its texts."
  (substring-no-properties (or (car (+my/commit--bar-texts (+test-commit-message-repo))) "")))

(ert-deftest commit-message/the-bar-says-what-is-staged ()
  "Its left: the files staged and their lines; Nothing staged; the
conflicts. The longest that fits beside the button."
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (should (equal (+test-commit-message-left) "1 staged +1 −1"))
      (should (equal (mapcar #'substring-no-properties (+my/commit--bar-texts (+test-commit-message-repo)))
                     '("1 staged +1 −1" "1 staged" "1")))
      ;; Narrow: a shorter one; narrower still, none.
      (let ((button (+my/commit--bar-button (+test-commit-message-repo))))
        (cl-letf (((symbol-function 'window-total-width) (lambda (&rest _) (+ (string-width button) 3 9))))
          (should (equal (substring-no-properties (+my/commit--bar-left button)) "1 staged")))
        (cl-letf (((symbol-function 'window-total-width) (lambda (&rest _) (string-width button))))
          (should (equal (+my/commit--bar-left button) ""))))
      (+test-commit-git "reset" "-q")
      (with-current-buffer (window-buffer (+my/commit--sidebar-window)) (+my/commit-tree-refresh))
      (should (equal (+test-commit-message-left) "Nothing staged")))))

(ert-deftest commit-message/the-button-dimmed-until-it-can-commit ()
  "No message, nothing staged: Commit dimmed (no action), why on hover; the
↑ half too (nothing ahead). A message and something staged: Commit, its ↑
half Commit and Push, their keys on hover."
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (should (equal (+test-commit-message-halves)
                     '(("✓ Commit" nil "Write a message first")
                       ("↑" nil "No upstream yet: Commit and Push asks where"))))
      (insert "Message")
      (should (equal (+test-commit-message-halves)
                     '(("✓ Commit" commit "mouse-1: Commit (C-c C-c)")
                       ("↑" commit-push "mouse-1: Commit and Push (C-c C-p)"))))
      (+test-commit-git "reset" "-q")
      (with-current-buffer (window-buffer (+my/commit--sidebar-window)) (+my/commit-tree-refresh))
      (should (equal (car (+test-commit-message-halves))
                     '("✓ Commit" nil "Nothing staged: stage files with s or their checkboxes"))))))

(ert-deftest commit-message/a-click-on-the-bar ()
  "A click on a half runs its action, from the box; none on a dimmed one."
  (+test-commit-message
    (let ((box (+test-commit-message-box))
          ran)
      (cl-letf (((symbol-function '+my/commit-commit) (lambda () (push 'commit ran)))
                ((symbol-function '+my/commit-commit-and-push) (lambda () (push 'commit-push ran)))
                ((symbol-function '+my/commit-push) (lambda () (push 'push ran))))
        (dolist (action '(commit commit-push push nil))
          (let ((string (propertize " x " '+my/commit-action action)))
            (+my/commit-message-bar-click
             (list 'mouse-1 (list box 'mode-line '(0 . 0) 0 (cons string 1) nil)))
            (should (eq (selected-window) box)))))
      (should (equal ran '(push commit-push commit))))))

(defmacro +test-commit-message-slow-tree (&rest body)
  "BODY with the tree's git slow, as on a loaded machine: each time it's drawn
again, Emacs busy half a second, its timers not run. A commit's or a push's
own redraw, and the one Magit's refresh asks for after it, on a timer: run
with the timers due meanwhile, before anything is drawn."
  (declare (indent 0))
  `(let ((refresh (symbol-function '+my/commit-tree-refresh)))
     (cl-letf (((symbol-function '+my/commit-tree-refresh)
                (lambda (&rest args)
                  (apply refresh args)
                  (let ((end (+ (float-time) 0.5)))
                    (while (< (float-time) end))))))
       ,@body)))

(ert-deftest commit-message/the-bar-while-committing-and-once-done ()
  "Committing…, the spinner turning; done, the commit's hash a moment (from
when the bar says it: the tree's redraws after the commit, however slow,
don't take it), then what's staged again; failed, so a moment."
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (insert "Change b")
      (+test-commit-message-slow-tree
        (let ((+my/commit-done-seconds 0.3))
          (+my/commit-commit)
          (should (string-suffix-p "Committing…" (+test-commit-message-left)))
          (should (timerp +my/commit--spinner-timer))
          ;; Its button dimmed meanwhile.
          (should-not (seq-some #'cadr (+test-commit-message-halves)))
          (+test-wait-for (lambda () (null +my/commit--running)) 20)
          (should (equal (+test-commit-message-left)
                         (format "✓ %s committed" (string-trim (+test-commit-git "rev-parse" "--short" "HEAD")))))
          (+test-wait-for (lambda () (null +my/commit--flash)) 5)
          (should (equal (+test-commit-message-left) "Nothing staged"))
          ;; The spinner stops once nothing runs.
          (+test-wait-for (lambda () (null +my/commit--spinner-timer)) 5)
          (should-not +my/commit--spinner-timer))))))

(ert-deftest commit-message/the-bar-once-a-commit-failed ()
  (+test-commit-message
    (let ((hook (expand-file-name ".git/hooks/pre-commit")))
      (make-directory (file-name-directory hook) t)
      (with-temp-file hook (insert "#!/bin/sh\nexit 1\n"))
      (set-file-modes hook #o755)
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (insert "Blocked"))
      (+test-commit-message-commit)
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (should (equal (+test-commit-message-left) "✗ Commit failed"))))))

(ert-deftest commit-message/the-moment-from-when-the-bar-says-it ()
  "The bar's moment once a commit or a push ended starts when the bar says
it; in a box no window shows (the panel closed meanwhile), at once: not
kept for when the panel opens again."
  (+test-commit-message
    (with-current-buffer (window-buffer (+test-commit-message-box))
      (let ((+my/commit-done-seconds 0.3))
        (+my/commit--flash '("✓ Committed"))
        (should-not (cdr +my/commit--flash))
        (should (equal (+test-commit-message-left) "✓ Committed"))
        (should (timerp (cdr +my/commit--flash)))
        (should (+test-wait-for (lambda () (null +my/commit--flash)) 5))
        (should-not (equal (+test-commit-message-left) "✓ Committed"))))
    (with-temp-buffer
      (+my/commit--flash '("✓ Committed"))
      (should (timerp (cdr +my/commit--flash)))
      (+my/commit--unflash))))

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

;; The box, kept once the panel is closed, isn't a commit Magit has in progress:
;; its c in the status switched the main window to it, and the panel's clean-up
;; then deleted that window.
(ert-deftest commit-message/not-magit-s-commit-in-progress ()
  (+test-commit-message
    (cl-letf (((symbol-function 'treemacs-select-window) #'ignore))
      (+my/commit-quit))
    (should-not (magit-commit-message-buffer))
    (let (menu (shown (window-buffer)))
      (cl-letf (((symbol-function 'transient-setup) (lambda (&rest args) (setq menu (car args)))))
        (call-interactively #'magit-commit))
      (should (eq menu 'magit-commit))
      (should (eq (window-buffer) shown)))))

(ert-deftest commit-message/magit-s-commit-in-progress-still-found ()
  (+test-commit-message
    (let ((root default-directory))
      (with-temp-buffer
        (setq default-directory root)
        (setq-local git-commit-mode t)
        (let ((message (current-buffer)))
          ;; The box ahead of it in the buffers, then behind.
          (dolist (last (list message (window-buffer (+test-commit-message-box))))
            (bury-buffer-internal last)
            (should (eq (magit-commit-message-buffer) message))))))))

(ert-deftest commit-message/in-a-main-window-left-alone ()
  (+test-commit-message
    (let ((box (window-buffer (+test-commit-message-box))))
      (cl-letf (((symbol-function 'treemacs-select-window) #'ignore))
        (+my/commit-quit))
      (let* ((main (selected-window))
             (other (split-window main)))
        (should-not (window-parameter main 'window-side))
        (set-window-buffer main box)
        (+my/commit-follow-soon-h)
        (should (window-live-p main))
        (delete-window other)))))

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
  "Committed, then pushed: the bar says so a moment, from when it says it
(the tree's redraws after the push, however slow, don't take it)."
  (+test-commit-message
    (+test-commit-message-slow-tree
      (let ((remote (+test-commit-message-remote))
            (+my/commit-done-seconds 0.3))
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
        (should-not +my/commit--push-after)
        ;; The push done (its git ended, Magit's log written), the bar says so.
        (with-current-buffer (window-buffer (+test-commit-message-box))
          (should (+test-wait-for (lambda () (null +my/commit--pushing)) 20))
          (should (string-match-p "\\`✓ [0-9a-f]+ pushed" (+test-commit-message-left))))))))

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
      (should (equal (car (+test-commit-message-log)) "Not pushed"))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (+test-wait-for (lambda () (null +my/commit--pushing)) 20)
        (should (equal (+test-commit-message-left) "✗ Push failed"))))))

(ert-deftest commit-message/push-alone-while-ahead ()
  "Nothing to commit, the branch ahead of its upstream: the ↑ half says how
many and pushes them; the bar says where, once done."
  (+test-commit-message
    (let ((remote (+test-commit-message-remote)))
      (+test-commit-git "commit" "-qm" "Ahead")
      (with-current-buffer (window-buffer (+my/commit--sidebar-window)) (+my/commit-tree-refresh))
      (with-current-buffer (window-buffer (+test-commit-message-box))
        (should (equal (cadr (+test-commit-message-halves))
                       '("↑1" push "mouse-1: Push 1 commit to origin/main")))
        (+my/commit-push)
        (should (string-suffix-p "Pushing…" (+test-commit-message-left)))
        (+test-wait-for (lambda () (null +my/commit--pushing)) 20)
        (should (equal (+test-commit-message-remote-head remote)
                       (string-trim (+test-commit-git "rev-parse" "HEAD"))))
        (should (equal (+test-commit-message-left) "✓ Pushed to origin/main"))
        ;; Nothing ahead now: the ↑ half dimmed.
        (should (equal (cadr (+test-commit-message-halves)) '("↑" nil "Nothing to push")))))))

;; ====== THE OPTIONS ======

