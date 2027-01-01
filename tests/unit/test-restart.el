;;; tests/unit/test-restart.el -*- lexical-binding: t; -*-
;; config/emacs/restart.el: what's open written before Emacs restarts, and
;; brought back as it starts again (scripts/restart.sh's Emacs side). Real
;; persp-mode (Doom's workspaces), its own save folder; the quit stood in
;; for; crews (agent-workspace) stood in for. What's lost said first: a file
;; not saved, a new buffer with text stop it; a window whose buffer doesn't
;; come back shows the tab before it that does; a session that doesn't read
;; back isn't written, one that can't be read is moved aside. (Batch Emacs
;; makes no second frame: tests/e2e/test-restart.el's.)

(+test-load "config/emacs" "config/editor")
(require 'persp-mode)

;; ====== HELPERS ======

(defvar +test-restart--quits 0
  "How many times the restart's quit was called.")

(defmacro +test-restart (&rest body)
  "BODY from one window, persp-mode on (nothing saved by itself), the
session file in a folder of its own, the quit counted, nothing restarting;
the buffers and workspaces made gone after."
  (declare (indent 0))
  `(+test-with-reset
     (let* ((before (buffer-list))
            (persp-auto-save-opt 0)
            (persp-auto-resume-time -1)
            (persp-save-dir (file-name-as-directory (make-temp-file (+test-tmp-file "restart-persp-") t)))
            (+my/restart-file (expand-file-name "session.eld" (make-temp-file (+test-tmp-file "restart-") t)))
            (+my/restart--state nil)
            (+my/restart--quit-function (lambda () (setq +test-restart--quits (1+ +test-restart--quits)))))
       (setq +test-restart--quits 0)
       (persp-mode 1)
       (unwind-protect (progn ,@body)
         (persp-mode -1)
         (let ((kill-buffer-query-functions nil))
           (dolist (buffer (buffer-list))
             (unless (memq buffer before)
               (with-current-buffer buffer (set-buffer-modified-p nil))
               (kill-buffer buffer))))))))

(defun +test-restart--files (&rest specs)
  "Files of SPECS (NAME TEXT), in a new folder, visited: their buffers."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "restart-files-") t))))
    (mapcar (lambda (spec)
              (let ((file (expand-file-name (car spec) dir)))
                (with-temp-file file (insert (cadr spec)))
                (find-file-noselect file)))
            specs)))

(defun +test-restart--lines (fn &rest args)
  "FN called with ARGS and a report file: the report's lines."
  (let ((report (make-temp-file (+test-tmp-file "restart-report-"))))
    (apply fn (append args (list report)))
    (split-string (with-temp-buffer (insert-file-contents report) (buffer-string)) "\n" t)))

(defun +test-restart--fresh ()
  "This Emacs as it starts again: the file buffers and workspaces gone,
one window, no restart under way."
  (let ((kill-buffer-query-functions nil))
    (dolist (buffer (buffer-list))
      (when (or (buffer-file-name buffer) (with-current-buffer buffer (derived-mode-p 'dired-mode)))
        (kill-buffer buffer))))
  (dolist (name (persp-names))
    (unless (equal name persp-nil-name) (persp-kill name)))
  (persp-add-new "main")
  (persp-frame-switch "main")
  (delete-other-windows)
  (setq +my/restart--state nil))

;; ====== WHAT WOULD BE LOST ======

(ert-deftest restart/unsaved-buffers ()
  "A file not saved, a new buffer (SPC b N) with text in it, one that asks
to be saved with changes: lost by a restart. A saved file, an empty new
buffer, a scratch buffer: not."
  (+test-restart
    (pcase-let ((`(,saved ,changed) (+test-restart--files '("saved.txt" "a\n") '("changed.txt" "b\n")))
                (new (get-buffer-create "*new*"))
                (empty (get-buffer-create "*new empty*"))
                (offer (get-buffer-create "offers")))
      (with-current-buffer changed (insert "x"))
      (with-current-buffer new (setq-local +my/tabs--new-buffer t) (insert "my notes"))
      (with-current-buffer empty (setq-local +my/tabs--new-buffer t))
      (with-current-buffer offer (setq-local buffer-offer-save t) (insert "keep me"))
      (with-current-buffer "*scratch*" (insert "scribble"))
      (let ((unsaved (+my/restart-unsaved)))
        (should (memq changed unsaved))
        (should (memq new unsaved))
        (should (memq offer unsaved))
        (should-not (memq saved unsaved))
        (should-not (memq empty unsaved))
        (should-not (memq (get-buffer "*scratch*") unsaved))))))

(ert-deftest restart/unsaved-nothing-done ()
  "A buffer it would lose: `unsaved', said by name, no session written,
no quit."
  (+test-restart
    (pcase-let ((`(,changed) (+test-restart--files '("changed.txt" "b\n"))))
      (with-current-buffer changed (insert "x"))
      (let* ((report (make-temp-file (+test-tmp-file "restart-report-")))
             (result (+my/restart "t1" report))
             (lines (split-string (with-temp-buffer (insert-file-contents report) (buffer-string)) "\n" t)))
        (should (eq result 'unsaved))
        (should (seq-find (lambda (line) (string-match-p "\\`unsaved\tchanged\\.txt (" line)) lines))
        (should-not (file-exists-p +my/restart-file))
        (should (= +test-restart--quits 0))
        (should (eq (+my/restart-state "t1") 'none))))))

(ert-deftest restart/what-comes-back-said ()
  "Its check: the frames, the workspaces, the files and folders; what
doesn't come back by its mode; nothing written."
  (+test-restart
    (persp-add-new "work")
    (persp-frame-switch "work")
    (+test-restart--files '("one.txt" "1\n") '("two.txt" "2\n"))
    (dired-noselect +test-tmp)
    ;; Real, as Doom's terminals are.
    (with-current-buffer (get-buffer-create "shell here")
      (special-mode)
      (setq-local doom-real-buffer-p t))
    (let ((lines (+test-restart--lines #'+my/restart-check)))
      (should (member "ok\t1 frame, 1 workspace: work" lines))
      (should (seq-find (lambda (line) (string-prefix-p "ok\t2 files, 1 folder" line)) lines))
      (should (member "warn\tnot brought back: shell here (special)" lines))
      (should-not (file-exists-p +my/restart-file)))))

;; ====== WRITTEN, AND BACK ======

(ert-deftest restart/its-session-and-back ()
  "Two workspaces, each its files; the frame in the second, two panes, a
file's tab behind another, point moved: written, Emacs quits (once); as
it starts again, read back: the files open where point was, the
workspaces with their buffers, the frame in its workspace, its panes and
their tabs; the session moved aside, what came back said."
  (+test-restart
    (pcase-let ((`(,a ,b ,c) (+test-restart--files '("a.txt" "alpha\nbeta\n") '("b.txt" "bee\n")
                                                   '("c.txt" "sea\nsea two\n"))))
      ;; Each buffer shown in its workspace one of its, as Doom adds it
      ;; (`+workspaces-add-current-buffer-h').
      (persp-add-new "one")
      (persp-frame-switch "one")
      (switch-to-buffer a)
      (persp-add-buffer a (persp-get-by-name "one") nil nil)
      (persp-add-new "two")
      (persp-frame-switch "two")
      (switch-to-buffer b)
      (switch-to-buffer c)
      (persp-add-buffer b (persp-get-by-name "two") nil nil)
      (persp-add-buffer c (persp-get-by-name "two") nil nil)
      (goto-char (point-max))
      (let ((right (split-window nil nil 'right)))
        (set-window-buffer right b))
      (with-current-buffer a (goto-char 7))
      (let ((result (+my/restart "t2")))
        (should (eq result 'quitting))
        (should (file-exists-p +my/restart-file))
        (should (eq (+my/restart-state "t2") 'leaving))
        (should (eq (+my/restart-state "another") 'none))
        (+test-wait-for (lambda () (= +test-restart--quits 1)) 2))
      (+test-restart--fresh)
      (should-not (get-file-buffer (buffer-file-name a)))
      (should (eq (+my/restart-state "t2") 'restoring))
      (let ((lines (+my/restart-restore)))
        (should (seq-find (lambda (line) (member line '("ok\t1 frame back, 2 workspaces: one, two"
                                                        "ok\t1 frame back, 2 workspaces: two, one")))
                          lines))
        (should (member "ok\t3 files open again" lines))
        (should (eq (+my/restart-state "t2") 'restored))
        (should (equal (+test-restart--lines #'+my/restart-state "t2") lines)))
      (should-not (file-exists-p +my/restart-file))
      (should (file-exists-p (concat +my/restart-file ".last")))
      (let ((a (get-buffer "a.txt")) (b (get-buffer "b.txt")) (c (get-buffer "c.txt")))
        (should (and a b c))
        (should (= (with-current-buffer a (point)) 7))
        (should (equal (sort (remove persp-nil-name (persp-names)) #'string<) '("one" "two")))
        (should (persp-contain-buffer-p a (persp-get-by-name "one")))
        (should (persp-contain-buffer-p c (persp-get-by-name "two")))
        (should-not (persp-get-by-name "main" *persp-hash* nil))
        (should (equal (safe-persp-name (get-current-persp)) "two"))
        (should (equal (mapcar #'window-buffer (window-list nil 'nomini (frame-first-window))) (list c b)))
        (let ((left (frame-first-window)))
          (should (= (window-point left) (with-current-buffer c (point-max))))
          ;; Its tab before: b.
          (should (assq b (window-prev-buffers left))))))))

(ert-deftest restart/a-window-whose-buffer-doesnt-come-back ()
  "A pane showing what doesn't come back (a terminal) shows the file of its
tabs before it; one with no such tab goes."
  (+test-restart
    (pcase-let ((`(,a ,b) (+test-restart--files '("a.txt" "a\n") '("b.txt" "b\n")))
                (term (get-buffer-create "my terminal"))
                (other (get-buffer-create "my other terminal")))
      (persp-add-new "w")
      (persp-frame-switch "w")
      (switch-to-buffer a)
      (switch-to-buffer term)
      (let ((right (split-window nil nil 'right)))
        (with-selected-window right
          (switch-to-buffer b)
          (let ((below (split-window nil nil 'below)))
            (set-window-buffer below other)
            (set-window-prev-buffers below nil))))
      (should (= (length (window-list)) 3))
      (+my/restart "t3")
      (+test-restart--fresh)
      ;; Gone with the Emacs that had them.
      (kill-buffer term)
      (kill-buffer other)
      (+my/restart-restore)
      (should (equal (mapcar (lambda (window) (buffer-name (window-buffer window)))
                             (window-list nil 'nomini (frame-first-window)))
                     '("a.txt" "b.txt"))))))

(ert-deftest restart/clean-state ()
  "A window state: a leaf's buffer not among those coming back, its first
tab before that is takes its place, with its start and point; its tabs
only those; in a combination too."
  (let* ((leaf '(leaf (pixel-width . 10)
                      (buffer "term" (selected . t) (start . 1) (point . 9) (dedicated))
                      (prev-buffers ("gone" 1 2) ("a.txt" 3 40) ("b.txt" 1 5))
                      (next-buffers ("gone" 1 1))))
         (state (list '((min-height . 4)) 'hc '(pixel-width . 20) leaf
                      '(leaf (buffer "c.txt" (start . 1) (point . 2)) (prev-buffers ("x" 1 1)))))
         (clean (+my/restart--clean-state state '("a.txt" "b.txt" "c.txt"))))
    (should (equal (car clean) '((min-height . 4))))
    (should (equal (nth 3 clean)
                   '(leaf (pixel-width . 10)
                          (buffer "a.txt" (selected . t) (start . 3) (point . 40) (dedicated))
                          (prev-buffers ("b.txt" 1 5))
                          (next-buffers))))
    (should (equal (nth 4 clean) '(leaf (buffer "c.txt" (start . 1) (point . 2)) (prev-buffers))))
    ;; None of its tabs come back: as it is.
    (should (equal (cadr (assq 'buffer (cdr (+my/restart--clean-leaf leaf '("c.txt")))))
                   "term"))))

(ert-deftest restart/readable ()
  "What's written reads back: a buffer, a marker, a window as nil; a
string without its properties; dotted lists, vectors."
  (with-temp-buffer
    (let ((object (list (current-buffer) (point-marker) (selected-window)
                        (propertize "text" 'face 'bold) '(a . b) (vector 1 (current-buffer)) 'symbol 1.5)))
      (should (equal (+my/restart--readable object)
                     (list nil nil nil "text" '(a . b) [1 nil] 'symbol 1.5)))
      (should-not (text-properties-at 0 (nth 3 (+my/restart--readable object)))))))

(ert-deftest restart/a-session-that-doesnt-read-back-isnt-written ()
  "A session that wouldn't read back as it is: an error, nothing written,
nothing quits."
  (+test-restart
    (should-error (+my/restart--write (list :x (make-marker)) +my/restart-file))
    (should-not (file-exists-p +my/restart-file))))

(ert-deftest restart/a-broken-session-moved-aside ()
  "A session file that can't be read: moved aside, said, not read again."
  (+test-restart
    (make-directory (file-name-directory +my/restart-file) t)
    (with-temp-file +my/restart-file (insert "(:version 1 :token \"t4\" :buffers ("))
    (let ((lines (+my/restart-restore)))
      (should (string-prefix-p "warn\tthe session not brought back" (car lines))))
    (should-not (file-exists-p +my/restart-file))
    (should (file-exists-p (concat +my/restart-file ".last")))
    (should (eq (+my/restart-state) 'restored))))

(ert-deftest restart/a-file-gone-since ()
  "A file deleted while Emacs restarted: said, the others back."
  (+test-restart
    (pcase-let ((`(,a ,b) (+test-restart--files '("a.txt" "a\n") '("b.txt" "b\n"))))
      (switch-to-buffer a)
      (let ((gone (buffer-file-name b)))
        (+my/restart "t5")
        (+test-restart--fresh)
        (delete-file gone)
        (let ((lines (+my/restart-restore)))
          (should (member "ok\t1 file open again" lines))
          (should (member (concat "warn\tno longer there: " (abbreviate-file-name gone)) lines))
          ;; Not an empty buffer by its name (persp-mode's).
          (should-not (get-buffer "b.txt")))))))

(ert-deftest restart/the-sidebar-opens-again-with-its-workspace ()
  "A workspace whose windows showed the sidebar: its note that the sidebar
opened once (config/treemacs/follow.el) not kept, so it opens again with
its first project file; one that didn't show it keeps it (closed by you)."
  (+test-restart
    (pcase-let ((`(,a) (+test-restart--files '("a.txt" "a\n"))))
      (persp-add-new "shown")
      (persp-add-new "closed")
      (set-persp-parameter '+my/treemacs-opened t (persp-get-by-name "shown"))
      (set-persp-parameter '+my/treemacs-opened t (persp-get-by-name "closed"))
      (persp-frame-switch "closed")
      (switch-to-buffer a)
      (persp-frame-switch "shown")
      (switch-to-buffer a)
      (let ((left (split-window nil nil 'left)))
        (set-window-buffer left (get-buffer-create " *Treemacs-Buffer-Perspective shown")))
      (+my/restart "t6")
      (+test-restart--fresh)
      (+my/restart-restore)
      (should-not (persp-parameter '+my/treemacs-opened (persp-get-by-name "shown")))
      (should (persp-parameter '+my/treemacs-opened (persp-get-by-name "closed"))))))

;; ====== CREWS ======

(defvar +test-restart--opened nil
  "Where the crew stood in for was opened: (DIRECTORY FRAME)...")

(defmacro +test-restart--with-crew (states &rest body)
  "BODY with a crew stood in for: project /p/crew/, its agents ada and
grace in STATES (ada's issue i-1), its workspace \"crew · crew\";
`agent-workspace-open' noting where it opened (`+test-restart--opened')."
  (declare (indent 1))
  `(let ((+test-restart--opened nil))
     (cl-letf* (((symbol-function 'agent-workspace-crews) (lambda () '("/p/crew/")))
                ((symbol-function 'agent-workspace-workspace-name) (lambda (_) "crew · crew"))
                ((symbol-function 'agent-workspace-agents)
                 (lambda (_) (list (list "ada" "builder" (nth 0 ,states) "i-1")
                                   (list "grace" "tester" (nth 1 ,states) nil))))
                ((symbol-function 'agent-workspace-agent-name) #'car)
                ((symbol-function 'agent-workspace-role-text) #'cadr)
                ((symbol-function 'agent-workspace-agent-state) (lambda (agent) (nth 2 agent)))
                ((symbol-function 'agent-workspace-agent-issue) (lambda (agent) (nth 3 agent)))
                ((symbol-function 'agent-workspace-buffer-agent)
                 (lambda (&optional buffer) (equal (buffer-name buffer) "ada · builder")))
                ((symbol-function 'agent-workspace-open)
                 (lambda (&rest _) (push (list default-directory (selected-frame)) +test-restart--opened)
                   (unless (persp-get-by-name "crew · crew" *persp-hash* nil)
                     (persp-add-new "crew · crew"))
                   (persp-frame-switch "crew · crew"))))
       ,@body)))

(ert-deftest restart/a-crew-said-and-opened-again ()
  "A crew: said to start again from its crew.json, each agent fresh; one
at work, its turn said to stop, a hand raised, its question; its
sessions not among what's lost; its workspace not written (its app lays
it out), its app opened again in its frame, in its project."
  (+test-restart
    (+test-restart--with-crew '(working hand)
      (persp-add-new "crew · crew")
      (persp-frame-switch "crew · crew")
      (with-current-buffer (get-buffer-create "ada · builder") (special-mode))
      (switch-to-buffer "ada · builder")
      (let ((lines (+test-restart--lines #'+my/restart-check)))
        (should (seq-find (lambda (line) (string-match-p "\\`info\tthe crew of crew (ada, grace): started again from its crew.json, each agent fresh" line))
                          lines))
        (should (member "warn\tada is working on i-1: that turn stops" lines))
        (should (member "warn\tgrace has a hand raised: its question goes" lines))
        (should-not (seq-find (lambda (line) (string-match-p "ada · builder" line)) lines)))
      (+my/restart "t7")
      (let ((session (+my/restart--read +my/restart-file)))
        (should-not (seq-find (lambda (entry) (equal (cadr entry) "crew · crew")) (plist-get session :persps)))
        (should (equal (plist-get (car (plist-get session :frames)) :crew) "/p/crew/"))
        (should-not (plist-get (car (plist-get session :frames)) :windows)))
      (+test-restart--fresh)
      (let ((lines (+my/restart-restore)))
        (should (member "ok\tthe crew of crew opened: its agents start from its crew.json" lines)))
      (should (equal +test-restart--opened (list (list "/p/crew/" (selected-frame))))))))

(ert-deftest restart/a-crew-s-workers ()
  "A crew's agents, each with its role in words: a worker with an issue its
role, one with none worker."
  (+test-restart--with-crew '(working desk)
    (cl-letf (((symbol-function 'agent-workspace-agents)
               (lambda (_) '(("ada" "builder" working "i-1") ("bob" nil desk nil))))
              ((symbol-function 'agent-workspace-role-text) (lambda (agent) (or (cadr agent) "worker"))))
      (should (equal (+my/restart--crews)
                     '(("/p/crew/" "crew · crew" (("ada" "builder" working "i-1") ("bob" "worker" desk nil)))))))))

;; ====== AS EMACS STARTS ======

(ert-deftest restart/brought-back-as-emacs-starts ()
  "In `window-setup-hook': with a session left, it's brought back once
Emacs is up; without one, nothing."
  (should (memq #'+my/restart-resume-h window-setup-hook))
  (+test-restart
    (let ((restored 0))
      (cl-letf (((symbol-function '+my/restart-restore) (lambda (&rest _) (setq restored (1+ restored)))))
        (let ((noninteractive nil)) (+my/restart-resume-h))
        (+test-sleep 0.1)
        (should (= restored 0))
        (make-directory (file-name-directory +my/restart-file) t)
        (with-temp-file +my/restart-file (insert "()"))
        (let ((noninteractive nil)) (+my/restart-resume-h))
        (+test-wait-for (lambda () (= restored 1)) 2)))))

(ert-deftest restart/its-program-noted-as-emacs-starts ()
  "In `emacs-startup-hook': the program, its links followed, in a file
beside the session's, its folder made; the one started last stays. Not by
a batch Emacs. A file it can't write: no error, as Emacs starts."
  (should (memq #'+my/restart-note-program-h emacs-startup-hook))
  (should (equal +my/restart-program-file
                 (expand-file-name "restart-program" (file-name-directory +my/restart-file))))
  (let* ((dir (file-name-as-directory (file-truename (make-temp-file (+test-tmp-file "restart-program-") t))))
         (+my/restart-program-file (expand-file-name "etc/restart-program" dir))
         (noted (lambda ()
                  (with-temp-buffer (insert-file-contents +my/restart-program-file) (buffer-string))))
         (invocation-directory (expand-file-name "bin/" dir))
         (invocation-name "neomacs")
         (app (expand-file-name "neomacs.app/Contents/MacOS/neomacs" dir)))
    (make-directory (file-name-directory app) t)
    (make-directory invocation-directory)
    (with-temp-file app)
    (make-symbolic-link app (expand-file-name "neomacs" invocation-directory))
    (let ((noninteractive t)) (+my/restart-note-program-h))
    (should-not (file-exists-p +my/restart-program-file))
    (let ((noninteractive nil)) (+my/restart-note-program-h))
    (should (equal (funcall noted) app))
    (let ((noninteractive nil) (invocation-name "emacs")) (+my/restart-note-program-h))
    (should (equal (funcall noted) (expand-file-name "bin/emacs" dir)))
    (let ((noninteractive nil)
          (debug-on-error nil)
          (+my/restart-program-file (expand-file-name "etc/restart-program/under-a-file" dir)))
      (+my/restart-note-program-h))))
