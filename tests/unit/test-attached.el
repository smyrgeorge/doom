;;; tests/unit/test-attached.el -*- lexical-binding: t; -*-
;; config/emacs/attached.el: a buffer attached to another's pane (the Markdown
;; and Mermaid previews), beside it in a pane wide enough, else below it;
;; following its source from window to window, on the right side once its
;; pane is resized, closed with its source's window, hidden when its own is
;; closed, out of a window manager's way. Batch Emacs runs no window change
;; functions: each test syncs where redisplay would (`+test-attached--sync').
;; Its frame is 80 columns wide.

(+test-load "config/emacs")

(defmacro +test-attached (&rest body)
  "BODY from one window on *scratch*, no buffer attached; again after."
  (declare (indent 0))
  `(+test-with-reset
     (let ((+my/attached--buffers nil))
       (unwind-protect (progn ,@body)
         (when (timerp +my/attached--resize-timer)
           (cancel-timer +my/attached--resize-timer))
         (setq +my/attached--resize-timer nil)
         (dolist (window (window-list nil 'nomini))
           (set-window-parameter window 'delete-window nil))))))

(defun +test-attached--sync ()
  "What a window change does: the selected frame's attached buffers synced."
  (+my/attached--sync-h (selected-frame)))

(defun +test-attached--show (&optional min-width)
  "A source shown in the selected window, a view attached to it (MIN-WIDTH
columns a side): (SOURCE VIEW CELL)."
  (let ((source (+test-buffer "source.txt" "source"))
        (view (+test-buffer "view" "view")))
    (switch-to-buffer source)
    (list source view (+my/attached-show view source min-width))))

(defun +test-attached--beside-p (host cell)
  "Non-nil if CELL is on HOST's right, the two alone in their pane."
  (and (eq (window-next-sibling host) cell)
       (null (window-next-sibling cell))
       (null (window-prev-sibling host))
       (window-combined-p cell t)))

(defun +test-attached--below-p (host cell)
  "Non-nil if CELL is below HOST, the two alone in their pane."
  (and (eq (window-next-sibling host) cell)
       (null (window-next-sibling cell))
       (null (window-prev-sibling host))
       (window-combined-p cell)))

(defun +test-attached--cell (view)
  "VIEW's attached window in the selected frame (nil: none)."
  (car (+my/attached--cells (selected-frame) view)))

;; ====== SHOWN ======

(ert-deftest attached/beside-a-pane-wide-enough ()
  "80 columns, 30 a side at least: on the source's right, half the pane; the
cursor stays in the source. Attached: not a pane, no tab line, its buffer
only; closing the source's window closes it."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,source ,view ,cell) (+test-attached--show 30)))
      (should (window-live-p cell))
      (should (eq (window-buffer cell) view))
      (should (eq (window-buffer host) source))
      (should (+test-attached--beside-p host cell))
      (should (equal (mapcar #'window-total-width (list host cell)) '(40 40)))
      (should (eq (selected-window) host))
      (should (+my/attached-window-p cell))
      (should-not (+my/attached-window-p host))
      (should (eq (window-parameter cell 'tab-line-format) 'none))
      (should (window-dedicated-p cell))
      (should-not (window-prev-buffers cell))
      (should (eq (window-parameter host 'delete-window) #'+my/attached--delete-host))
      (should (eq (window-parameter cell 'delete-window) #'+my/attached--delete-cell))
      ;; Synced again: as it is.
      (+test-attached--sync)
      (should (eq (+test-attached--cell view) cell)))))

(ert-deftest attached/below-a-narrow-pane ()
  "80 columns, 60 a side at least (a number, or a variable holding it):
below the source, as wide, half its height."
  (defvar +test-attached--min-width)
  (dolist (min-width '(60 +test-attached--min-width))
    (+test-attached
      (let ((+test-attached--min-width 60)
            (host (selected-window))
            (height (window-total-height)))
        (pcase-let ((`(,_ ,_ ,cell) (+test-attached--show min-width)))
          (should (+test-attached--below-p host cell))
          (should (= (window-total-width cell) (window-total-width host) 80))
          (should (<= (abs (- (window-total-height cell) (/ height 2))) 1))
          (should (eq (selected-window) host)))))))

(ert-deftest attached/beside-always-without-a-min-width ()
  (+test-attached
    (let ((host (selected-window)))
      (pcase-let ((`(,_ ,_ ,cell) (+test-attached--show nil)))
        (should (+test-attached--beside-p host cell))))))

(ert-deftest attached/no-room-said ()
  "Its source's window can't be split: not shown, said; still attached (shown
once there's room)."
  (+test-attached
    (+test-clear-messages)
    (cl-letf (((symbol-function 'split-window) (lambda (&rest _) (error "Window too small"))))
      (pcase-let ((`(,_ ,view ,cell) (+test-attached--show 30)))
        (should-not cell)
        (should (memq view +my/attached--buffers))
        (should (= (+test-messages "No room for the preview beside source.txt") 1))))
    (+test-attached--sync)
    (should (+test-attached--cell (get-buffer "view")))))

(ert-deftest attached/not-beside-a-side-panel ()
  "Its source shown only in a side panel (a popup): nowhere."
  (+test-attached
    (let ((source (+test-buffer "source.txt" "source"))
          (view (+test-buffer "view" "view")))
      (select-window (display-buffer-in-side-window source '((side . bottom))))
      (should-not (+my/attached-show view source nil))
      (should-not (+my/attached--cells (selected-frame))))))

;; ====== IT FOLLOWS ITS SOURCE ======

(ert-deftest attached/follows-its-source-not-the-window ()
  "Another buffer in its source's window (a tab): it goes, the pane whole
again; its source back: it's back, its buffer the same."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,source ,view ,_) (+test-attached--show nil))
                 (other (+test-buffer "other.txt" "other")))
      (set-window-buffer host other)
      (+test-attached--sync)
      (should-not (+test-attached--cell view))
      (should (equal (window-list) (list host)))
      (should (buffer-live-p view))
      (should-not (buffer-local-value '+my/attached--hidden view))
      (set-window-buffer host source)
      (+test-attached--sync)
      (let ((cell (+test-attached--cell view)))
        (should (+test-attached--beside-p host cell))
        (should (eq (window-buffer cell) view))))))

(ert-deftest attached/its-source-in-two-panes ()
  "Its source in two panes: beside the one it was shown from; that one
showing another buffer, beside the other."
  (+test-attached
    (let* ((left (selected-window))
           (right (split-window left nil 'right))
           (source (+test-buffer "source.txt" "source"))
           (view (+test-buffer "view" "view")))
      (set-window-buffer left source)
      (set-window-buffer right source)
      (select-window right)
      (+my/attached-show view source nil)
      (should (eq (window-prev-sibling (+test-attached--cell view)) right))
      (+test-attached--sync)
      (should (eq (window-prev-sibling (+test-attached--cell view)) right))
      (set-window-buffer right (+test-buffer "other.txt" "other"))
      (+test-attached--sync)
      (should (eq (window-prev-sibling (+test-attached--cell view)) left))
      (should (= (length (+my/attached--cells (selected-frame))) 1)))))

;; ====== RESIZED ======

(ert-deftest attached/resized-changes-side-once-it-stops ()
  "Its pane narrowed below twice its min width (a pane opened beside it):
beside still, until the resizing stops (`+my/attached-resize-delay'), then
below; widened again, beside again. Selected, its new window is."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,cell) (+test-attached--show 30))
                 (pane (window-parent cell))
                 (left (split-window pane -30 'left)))
      (select-window cell)
      (should (= (window-total-width pane) 50))
      (+test-attached--sync)
      (should (+test-attached--beside-p host cell))
      (should (timerp +my/attached--resize-timer))
      ;; Each change restarts the wait.
      (let ((timer +my/attached--resize-timer))
        (+test-attached--sync)
        (should-not (memq timer timer-list)))
      (+my/attached--resized-now)
      (should-not +my/attached--resize-timer)
      (setq cell (+test-attached--cell view))
      (should (+test-attached--below-p host cell))
      (should (= (window-total-width cell) 50))
      (should (eq (selected-window) cell))
      ;; Wide enough again: beside.
      (delete-window left)
      (+test-attached--sync)
      (should (+test-attached--below-p host cell))
      (+my/attached--resized-now)
      (setq cell (+test-attached--cell view))
      (should (+test-attached--beside-p host cell))
      (should (= (window-total-width (window-parent cell)) 80)))))

(ert-deftest attached/on-its-side-no-wait ()
  "Resized but still on its pane's side: nothing to wait for."
  (+test-attached
    (pcase-let ((`(,_ ,_ ,cell) (+test-attached--show 20)))
      (split-window (window-parent cell) -20 'left)
      (+test-attached--sync)
      (should-not +my/attached--resize-timer))))

;; ====== SPLIT, CLOSED ======

(ert-deftest attached/a-split-keeps-it-with-its-source ()
  "Its source's window split (SPC w v): the new pane beside the pair, it
still beside its source."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,_) (+test-attached--show nil))
                 (new (split-window host nil 'right)))
      (set-window-buffer new (+test-buffer "other.txt" "other"))
      (+test-attached--sync)
      (let ((cell (+test-attached--cell view)))
        (should (+test-attached--beside-p host cell))
        (should-not (eq (window-parent new) (window-parent cell)))
        (should (= (length (window-list)) 3))))))

(ert-deftest attached/closed-with-its-source-s-window ()
  "Its source's window closed (SPC w d, its last tab): it goes with it, still
attached; its source shown again, beside it again."
  (+test-attached
    (let* ((left (selected-window))
           (right (split-window left nil 'right))
           (other (+test-buffer "other.txt" "other")))
      (set-window-buffer right other)
      (pcase-let ((`(,source ,view ,_) (+test-attached--show nil)))
        (delete-window left)
        (should (equal (window-list) (list right)))
        (should (buffer-live-p view))
        (should-not (buffer-local-value '+my/attached--hidden view))
        (set-window-buffer right source)
        (+test-attached--sync)
        (should (+test-attached--beside-p right (+test-attached--cell view)))))))

(ert-deftest attached/the-frame-s-last-window-stays ()
  "Its source's window the frame's last but for it: Emacs's error, it back
beside it."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,_) (+test-attached--show nil)))
      (should-error (delete-window host))
      (should (window-live-p host))
      (should (+test-attached--beside-p host (+test-attached--cell view))))))

(ert-deftest attached/its-own-window-closed-hides-it ()
  "Its window closed (SPC w d in it): hidden (its `+my/attached-hidden-hook'
run in it), not back at the next change; shown again (its command), back.
Taken out by a layout or its source's window closing: not hidden."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,source ,view ,cell) (+test-attached--show nil))
                 (hidden nil))
      (with-current-buffer view
        (add-hook '+my/attached-hidden-hook (lambda () (push (current-buffer) hidden)) nil t))
      (delete-window cell)
      (should (equal hidden (list view)))
      (should (buffer-local-value '+my/attached--hidden view))
      (should (equal (window-list) (list host)))
      (should-not (window-parameter host 'delete-window))
      (+test-attached--sync)
      (should-not (+test-attached--cell view))
      (should (+my/attached-show view source nil))
      (should-not (buffer-local-value '+my/attached--hidden view))
      (should (+test-attached--beside-p host (+test-attached--cell view)))
      (setq hidden nil)
      (+my/attached-around-layout #'ignore)
      (+my/attached-close view)
      (should-not hidden))))

(ert-deftest attached/delete-other-windows-keeps-it ()
  "SPC w o in its source's window: the pane maximized, it beside again."
  (+test-attached
    (let* ((host (selected-window))
           (right (split-window host nil 'right)))
      (set-window-buffer right (+test-buffer "other.txt" "other"))
      (pcase-let ((`(,_ ,view ,_) (+test-attached--show nil)))
        (delete-other-windows host)
        (+test-attached--sync)
        (should (= (length (window-list)) 2))
        (should (+test-attached--beside-p host (+test-attached--cell view)))))))

(ert-deftest attached/alone-in-its-frame-it-shows-its-source ()
  "SPC w o in its window: alone, that window shows its source, itself beside
it again."
  (+test-attached
    (pcase-let ((`(,source ,view ,cell) (+test-attached--show nil)))
      (select-window cell)
      (delete-other-windows)
      (+test-attached--sync)
      (should (eq (window-buffer cell) source))
      (should-not (+my/attached-window-p cell))
      (should-not (window-dedicated-p cell))
      (should (+test-attached--beside-p cell (+test-attached--cell view))))))

(ert-deftest attached/killed-its-window-goes ()
  "Its buffer killed: its window goes, the pane whole; its source's window
closes as any after."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,_) (+test-attached--show nil)))
      (kill-buffer view)
      (should (equal (window-list) (list host)))
      (should-not (window-parameter host 'delete-window))
      (should-not +my/attached--buffers))))

(ert-deftest attached/killed-from-its-window-its-hook-runs-in-it ()
  "Killed while its window is selected: the rest of its `kill-buffer-hook'
runs in it still (deleting the selected window selects another, its buffer
current: a preview's own function ran in its file, the preview left on)."
  (+test-attached
    (pcase-let ((`(,_ ,view ,cell) (+test-attached--show nil))
                (seen nil))
      (with-current-buffer view
        (add-hook 'kill-buffer-hook (lambda () (push (current-buffer) seen)) 90 t))
      (select-window cell)
      (kill-buffer view)
      (should (equal seen (list view))))))

(ert-deftest attached/its-source-killed-its-window-goes ()
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,source ,view ,_) (+test-attached--show nil)))
      (kill-buffer source)
      (+test-attached--sync)
      (should (equal (window-list) (list host)))
      (should (buffer-live-p view)))))

(ert-deftest attached/closed ()
  "No longer attached: its window gone, never back."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,_) (+test-attached--show nil)))
      (+my/attached-close view)
      (should (equal (window-list) (list host)))
      (should-not (memq view +my/attached--buffers))
      (should-not (memq #'+my/attached--killed-h (buffer-local-value 'kill-buffer-hook view)))
      (+test-attached--sync)
      (should (equal (window-list) (list host))))))

(ert-deftest attached/closed-alone-shows-its-source ()
  "Closed while its window is the frame's last: that window shows its source."
  (+test-attached
    (pcase-let ((`(,source ,view ,cell) (+test-attached--show nil)))
      (select-window cell)
      (let ((ignore-window-parameters t)) (delete-other-windows))
      (+my/attached-close view)
      (should (equal (window-list) (list cell)))
      (should (eq (window-buffer cell) source))
      (should-not (+my/attached-window-p cell)))))

;; ====== TOLD ======

(ert-deftest attached/its-windows-changes-told ()
  "Synced inside a window change (Emacs records the windows after it): its
new window told it shows its buffer, the windows it resized told so (their
buffers' own functions), as Emacs would; in place, nothing told."
  (+test-attached
    (let ((source (+test-buffer "source.txt" "source"))
          (view (+test-buffer "view" "view"))
          (told nil))
      (with-current-buffer view
        (add-hook 'window-buffer-change-functions (lambda (window) (push (list 'shown window) told)) nil t))
      (with-current-buffer source
        (add-hook 'window-size-change-functions (lambda (window) (push (list 'resized window) told)) nil t))
      (switch-to-buffer source)
      (let* ((host (selected-window))
             (cell (+my/attached-show view source nil)))
        (should (member (list 'shown cell) told))
        (should (member (list 'resized host) told))
        (setq told nil)
        (+test-attached--sync)
        (should-not told)
        ;; Laid out (a window manager's): the same.
        (+my/attached-around-layout #'ignore)
        (should (member (list 'shown (+test-attached--cell view)) told))))))

;; ====== A WINDOW MANAGER LAYING PANES OUT ======

(ert-deftest attached/out-of-a-layout-s-way ()
  "A layout done with the attached windows out of the way, put back after,
its value; from an attached window: from its source's, it selected again
after."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,cell) (+test-attached--show nil)))
      (select-window cell)
      (should (eq (+my/attached-around-layout
                   (lambda ()
                     (should (equal (window-list) (list host)))
                     (should (eq (selected-window) host))
                     (set-window-buffer (split-window host nil 'below) (+test-buffer "other.txt" "other"))
                     'laid-out))
                  'laid-out))
      (let ((cell (+test-attached--cell view)))
        (should (+test-attached--beside-p host cell))
        (should (eq (selected-window) cell))))))

(ert-deftest attached/a-window-manager-s-pane-it-isn-t ()
  (should (assq '+my/attached window-persistent-parameters))
  (should (eq (alist-get '+my/attached window-persistent-parameters) 'writable))
  (should (memq #'+my/attached--sync-h (default-value 'window-state-change-functions))))

(ert-deftest attached/not-while-the-minibuffer-is-open ()
  "The minibuffer open (its previews show other buffers in panes): left as
it is; synced once it closes."
  (+test-attached
    (pcase-let* ((host (selected-window))
                 (`(,_ ,view ,cell) (+test-attached--show nil)))
      (set-window-buffer host (+test-buffer "other.txt" "other"))
      (cl-letf (((symbol-function 'active-minibuffer-window) (lambda () (minibuffer-window))))
        (+test-attached--sync))
      (should (eq (+test-attached--cell view) cell))
      (+test-attached--sync)
      (should-not (+test-attached--cell view)))))

(ert-deftest attached/another-buffer-in-its-window-a-window-like-any ()
  "An attached window showing a buffer that isn't attached (a workspace's
windows made again, its preview gone): a window like any, its buffer kept."
  (+test-attached
    (let ((window (split-window nil nil 'right))
          (other (+test-buffer "other.txt" "other")))
      (set-window-buffer window other)
      (set-window-parameter window '+my/attached t)
      (set-window-dedicated-p window t)
      (+test-attached--sync)
      (should (window-live-p window))
      (should (eq (window-buffer window) other))
      (should-not (+my/attached-window-p window))
      (should-not (window-dedicated-p window)))))

(ert-deftest attached/always-below-and-fitted ()
  "MIN-WIDTH below: below its source even in a pane wide enough for two;
fitted to its text (`+my/attached-fit'), half the pane at most, at least
the lines asked; fitted again when it's attached anew."
  (+test-attached
    (let* ((source (+test-buffer "source.txt" "source"))
           (view (+test-buffer "view" "one\ntwo\nthree")))
      (switch-to-buffer source)
      (let ((cell (+my/attached-show view source 'below)))
        (should (window-combined-p cell))
        (should (+my/attached-fit view 4))
        (should (<= 4 (window-total-height cell) 7))
        (with-current-buffer view (insert (make-string 200 ?\n)))
        (+my/attached-fit view 4)
        (should (= (window-total-height cell) (/ (window-total-height (window-parent cell)) 2))))
      ;; Its file's tab away and back: attached anew, fitted again.
      (with-current-buffer view (erase-buffer) (insert "one"))
      (switch-to-buffer (+test-buffer "other.txt" "other"))
      (+test-attached--sync)
      (switch-to-buffer source)
      (+test-attached--sync)
      (let ((cell (get-buffer-window view)))
        (should cell)
        (should (<= (window-total-height cell) 6))))))

(ert-deftest attached/own-tab-line ()
  "An attached window has no tab line, but its buffer's own when it asks
\(`+my/attached-tab-line': the results grid's pins)."
  (+test-attached
    (let* ((source (+test-buffer "source.txt" "source"))
           (plain (+test-buffer "plain" "x"))
           (tabbed (+test-buffer "tabbed" "y")))
      (with-current-buffer tabbed (setq-local +my/attached-tab-line t))
      (switch-to-buffer source)
      (should (eq (window-parameter (+my/attached-show plain source 'below) 'tab-line-format) 'none))
      (+my/attached-close plain)
      (should-not (window-parameter (+my/attached-show tabbed source 'below) 'tab-line-format)))))
