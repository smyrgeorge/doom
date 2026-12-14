;;; tests/e2e/test-restart.el -*- lexical-binding: t; -*-
;; config/emacs/restart.el in a GUI Emacs, with persp-mode's workspaces as
;; Doom has them and the tab line: two frames, each its workspace, its
;; panes and their tabs, written as Emacs restarts (the quit stood in for);
;; this Emacs then as one just started (the second frame, the files and the
;; workspaces gone, the first frame resized) and the session read back:
;; both frames where they were, their size, each in its workspace, its
;; panes, each pane's tabs in their order, the tab shown, point.

(+test-load "config/emacs" "config/editor")
(require 'tab-line)
(global-tab-line-mode 1)
(require 'persp-mode)
(setq persp-auto-resume-time -1
      persp-auto-save-opt 0
      persp-save-dir (+test-tmp-file "persp/"))
(persp-mode 1)

;; ====== HELPERS ======

(defun +test-restart--files (&rest names)
  "Files NAMES (in a new folder) visited: their buffers, their tab line on."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "restart-") t))))
    (mapcar (lambda (name)
              (with-temp-file (expand-file-name name dir) (insert name "\nsecond line\n"))
              (with-current-buffer (find-file-noselect (expand-file-name name dir))
                (tab-line-mode 1)
                (current-buffer)))
            names)))

(defun +test-restart--show (persp &rest buffers)
  "BUFFERS shown in the selected window one after the other, each one of
workspace PERSP's (as Doom adds it), the frame drawn after each."
  (dolist (buffer buffers)
    (switch-to-buffer buffer)
    (persp-add-buffer buffer (persp-get-by-name persp) nil nil)
    (redisplay t)))

(defun +test-restart--tabs (window)
  "WINDOW's tabs, as its tab line has them: their names."
  (with-selected-window window
    (redisplay t)
    (mapcar #'buffer-name (+my/tabs-window-buffers))))

(defun +test-restart--frames ()
  "The frames, but child frames (notices...)."
  (seq-remove (lambda (frame) (frame-parameter frame 'parent-frame)) (frame-list)))

;; ====== TESTS ======

(ert-deftest e2e-restart/frames-workspaces-panes-and-tabs-back ()
  "Two frames, each its workspace: the first a pane of three tabs (the
second shown, point on its second line), the second two panes. Written,
then this Emacs as one started again (the second frame gone, the first
smaller, the files and workspaces gone): read back, both frames where
and as big as they were, each in its workspace, its panes, their tabs in
their order, the tab shown, point."
  (let* ((first (selected-frame))
         (+my/restart-file (expand-file-name "session.eld" (make-temp-file (+test-tmp-file "restart-session-") t)))
         (+my/restart--state nil)
         (+my/restart--quit-function #'ignore)
         (second nil)
         (made nil))
    (+test-e2e-frame-reset)
    (delete-other-windows)
    (unwind-protect
        (pcase-let ((`(,a1 ,a2 ,a3 ,b1 ,b2) (+test-restart--files "a1.txt" "a2.txt" "a3.txt" "b1.txt" "b2.txt")))
          (persp-add-new "ws-a")
          (persp-frame-switch "ws-a")
          (+test-restart--show "ws-a" a1 a2 a3 a2)
          (forward-line 1)
          (setq second (make-frame `((left . ,(car (frame-position first)))
                                     (top . ,(cdr (frame-position first)))
                                     (width . 70) (height . 18) (z-group . above))))
          (+test-wait-for (lambda () (frame-visible-p second)) 5)
          (with-selected-frame second
            (persp-add-new "ws-b")
            (persp-frame-switch "ws-b" second)
            (+test-restart--show "ws-b" b1)
            (let ((right (split-window nil nil 'right)))
              (with-selected-window right (+test-restart--show "ws-b" b2))))
          (let ((first-size (cons (frame-text-width first) (frame-text-height first)))
                (second-size (cons (frame-text-width second) (frame-text-height second)))
                (second-position (frame-position second))
                (first-tabs (+test-restart--tabs (frame-root-window first))))
            (should (equal first-tabs '("a1.txt" "a2.txt" "a3.txt")))
            ;; The selected frame is the one Emacs starts with (the new one
            ;; took the focus).
            (select-frame first)
            (should (eq (+my/restart "e2e") 'quitting))
            ;; As Emacs starts again: one frame, nothing open.
            (delete-frame second t)
            (setq second nil)
            (let ((kill-buffer-query-functions nil))
              (mapc #'kill-buffer (list a1 a2 a3 b1 b2)))
            (persp-frame-switch persp-nil-name first)
            (persp-kill "ws-a" t)
            (persp-kill "ws-b" t)
            (delete-other-windows)
            (set-frame-size first 60 15)
            (setq +my/restart--state nil)
            (+my/restart-restore)
            (redisplay t)
            (let ((frames (+test-restart--frames)))
              (should (= (length frames) 2))
              (setq made (car (delq first (copy-sequence frames)))))
            ;; The first frame: its size, its workspace, its pane's tabs.
            (+test-wait-for (lambda () (equal (cons (frame-text-width first) (frame-text-height first)) first-size)) 5)
            (should (equal (cons (frame-text-width first) (frame-text-height first)) first-size))
            (should (equal (safe-persp-name (get-frame-persp first)) "ws-a"))
            (should (= (length (window-list first 'nomini)) 1))
            (should (equal (buffer-name (window-buffer (frame-root-window first))) "a2.txt"))
            (should (equal (+test-restart--tabs (frame-root-window first)) first-tabs))
            (should (= (with-selected-window (frame-root-window first) (line-number-at-pos (window-point))) 2))
            ;; The second: where it was, its size, its workspace, its panes.
            (+test-wait-for (lambda () (equal (frame-position made) second-position)) 5)
            (should (equal (frame-position made) second-position))
            (should (equal (cons (frame-text-width made) (frame-text-height made)) second-size))
            (should (equal (safe-persp-name (get-frame-persp made)) "ws-b"))
            (should (equal (mapcar (lambda (window) (buffer-name (window-buffer window)))
                                   (window-list made 'nomini (frame-first-window made)))
                           '("b1.txt" "b2.txt")))))
      (dolist (frame (list second made))
        (when (frame-live-p frame) (delete-frame frame t)))
      (select-frame first)
      (persp-frame-switch persp-nil-name first)
      (dolist (name (persp-names))
        (unless (equal name persp-nil-name) (persp-kill name t)))
      (delete-other-windows))))
