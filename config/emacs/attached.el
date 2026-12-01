;;; $DOOMDIR/config/emacs/attached.el -*- lexical-binding: t; -*-
;; A buffer attached to another's pane: a preview beside its file, or below
;; it. Loaded from config/emacs.el.

;; ATTACHED
;; A preview (the Markdown and Mermaid ones) is part of its file's pane, as
;; the image diff (SPC m g) is of its image's: a window split from the one
;; showing the file, on its right when the pane is wide enough for two (each
;; side at least the preview's MIN-WIDTH columns, `+my/attached-show'), else
;; below it, each half the pane; one that's always below (MIN-WIDTH `below':
;; the results grid, under its .sql file) can be made shorter than half
;; (`+my/attached-fit'). It isn't a pane of its own: a window manager
;; skips it (`+my/attached-window-p') and lays the panes out with it out of
;; the way (`+my/attached-around-layout'); it has no tab line. At each window
;; change it's put where it should be (synced):
;; - It follows its file, not a window: another tab in the pane (the file no
;;   longer shown), it goes; the file's tab back, it's back (a WebKit page
;;   keeps its view meanwhile: no reload). The file in two panes: in the one
;;   it was shown from, else the first.
;; - Its pane resized (a pane beside it closed, the sidebar, the frame, a
;;   border dragged): beside or below again as the pane's width allows, once
;;   the resizing stops (`+my/attached-resize-delay').
;; - Its pane split (SPC w v in the file, in the preview): the new pane
;;   beside the pair, the preview kept with its file.
;; - The file's window closed (SPC w d, its last tab): it goes with it. SPC w
;;   o in the file keeps it: the pane maximized.
;; - Its own window closed (SPC w d in it): hidden, still on
;;   (`+my/attached-hidden-hook' runs in it); its command (SPC m p) shows it
;;   again. Left alone in its frame (SPC w o in it): that
;;   window shows the file, the preview beside it again.
;; Not while the minibuffer is open (its previews show other buffers in panes
;; for a moment: synced once it closes), nor in child frames, side panels (a
;; popup) or a layout kept whole (a merge's).

(defvar +my/attached-resize-delay 0.2
  "Seconds after its pane was resized that an attached buffer goes beside
or below again (see ATTACHED).")

(defvar +my/attached-hidden-hook nil
  "Run in an attached buffer whose window was closed by the user (SPC w d in
it): hidden, still attached (see ATTACHED). Buffer-local: the buffer's own.")

(defvar +my/attached--buffers nil
  "The attached buffers (the dead ones forgotten as they're seen).")

(defvar-local +my/attached--source nil
  "In an attached buffer: the buffer whose pane it's attached to.")

(defvar-local +my/attached--min-width nil
  "In an attached buffer: the fewest columns each side gets beside: a
number, a variable holding one, nil (beside always), or `below' (below
always).")

(defvar-local +my/attached-tab-line nil
  "In an attached buffer: non-nil if its window shows its own tab line
\(its `tab-line-format': the results grid's pins), where attached windows
have none.")

(defvar-local +my/attached--fit nil
  "In an attached buffer always below its source: the fewest lines its
window gets, fitted to its text (`+my/attached-fit'); nil: half the pane.")

(defvar-local +my/attached--hidden nil
  "In an attached buffer: non-nil while its window was closed (see
ATTACHED).")

(defvar-local +my/attached--host nil
  "In an attached buffer: the window it was shown from, its pane's while it
shows its source.")

(defvar +my/attached--syncing nil
  "Non-nil while the attached buffers' windows are put in place: a window
deleted then isn't one closed by the user.")

(defvar +my/attached--flip nil
  "Non-nil while syncing once the resizing stopped: an attached buffer
beside its source in a pane now too narrow (below it in one now wide
enough) goes below (beside).")

(defvar +my/attached--resize-timer nil)

;; Known again when a workspace's windows are made anew (persp-mode keeps
;; them writable).
(add-to-list 'window-persistent-parameters '(+my/attached . writable))

;; ====== THE WINDOWS ======

(defun +my/attached-window-p (window)
  "Non-nil if WINDOW shows an attached buffer in its source's pane (see
ATTACHED). To a window manager it isn't a pane."
  (and (window-live-p window) (window-parameter window '+my/attached) t))

(defun +my/attached--live ()
  "The attached buffers alive (the dead ones forgotten)."
  (setq +my/attached--buffers (seq-filter #'buffer-live-p +my/attached--buffers)))

(defun +my/attached--p (buffer)
  "Non-nil if BUFFER is attached, its source alive."
  (and (buffer-live-p buffer)
       (memq buffer +my/attached--buffers)
       (buffer-live-p (buffer-local-value '+my/attached--source buffer))))

(defun +my/attached--windows (frame)
  "FRAME's windows, in order: top to bottom, left to right."
  (window-list frame 'nomini (frame-first-window frame)))

(defun +my/attached--cells (frame &optional buffer)
  "FRAME's attached windows (BUFFER's only), in order."
  (seq-filter (lambda (window)
                (and (+my/attached-window-p window)
                     (or (null buffer) (eq (window-buffer window) buffer))))
              (+my/attached--windows frame)))

(defun +my/attached--host-p (window)
  "Non-nil if WINDOW may have an attached buffer beside it: a frame's own
\(not a child frame's), not a side panel, nor a layout kept whole's, nor
attached itself."
  (and (window-live-p window)
       (not (window-minibuffer-p window))
       (not (+my/attached-window-p window))
       (not (window-parameter window 'window-side))
       (not (window-parameter window 'window-atom))
       (not (frame-parent (window-frame window)))))

(defun +my/attached--host (buffer frame)
  "The window of FRAME BUFFER goes beside: its source's, the one it was
shown from first, else the first; nil if none, or BUFFER is hidden."
  (with-current-buffer buffer
    (unless +my/attached--hidden
      (let* ((source +my/attached--source)
             (host-p (lambda (window)
                       (and (eq (window-buffer window) source) (+my/attached--host-p window))))
             (from +my/attached--host))
        (if (and (window-live-p from) (eq (window-frame from) frame) (funcall host-p from))
            from
          (let ((host (seq-find host-p (+my/attached--windows frame))))
            ;; The window it was shown from gone: this one now.
            (when (and host (not (window-live-p from)))
              (setq +my/attached--host host))
            host))))))

(defun +my/attached--in-place-p (cell host)
  "Non-nil if CELL is beside or below HOST, the two alone in their pane."
  (and (eq (window-next-sibling host) cell)
       (null (window-prev-sibling host))
       (null (window-next-sibling cell))))

(defun +my/attached--beside-p (buffer columns)
  "Non-nil if BUFFER goes beside its source in a pane COLUMNS wide (else
below it): each side at least its MIN-WIDTH; never if that's `below'."
  (let ((least (buffer-local-value '+my/attached--min-width buffer)))
    (unless (eq least 'below)
      (when (and least (symbolp least))
        (setq least (and (boundp least) (symbol-value least))))
      (>= columns (* 2 (or least 0))))))

(defun +my/attached--decorate (host cell)
  "CELL, beside or below HOST, attached: not a pane, no tab line, closing it
hides it; closing HOST closes it too (see ATTACHED)."
  (set-window-parameter cell '+my/attached t)
  (set-window-parameter cell '+my/attached-host host)
  (set-window-parameter cell 'delete-window #'+my/attached--delete-cell)
  ;; No tab line, but a buffer's own (`+my/attached-tab-line').
  (set-window-parameter cell 'tab-line-format
                        (unless (buffer-local-value '+my/attached-tab-line (window-buffer cell)) 'none))
  (set-window-dedicated-p cell t)
  (unless (window-parameter host 'delete-window)
    (set-window-parameter host 'delete-window #'+my/attached--delete-host)))

(defun +my/attached--attach (host buffer)
  "BUFFER in a window split from HOST, half its pane: on its right if the
pane is wide enough, else below it (see ATTACHED). The window, or nil
without room."
  (let* ((beside (+my/attached--beside-p buffer (window-total-width host)))
         (size (/ (if beside (window-total-width host) (window-total-height host)) 2))
         (cell (condition-case nil
                   ;; A parent of their own: the two alone in their pane.
                   (let ((window-combination-limit t)
                         (ignore-window-parameters t))
                     (split-window host (- size) (if beside 'right 'below)))
                 (error nil))))
    (when cell
      (set-window-buffer cell buffer)
      (set-window-prev-buffers cell nil)
      (set-window-next-buffers cell nil)
      (+my/attached--decorate host cell)
      (unless beside (+my/attached--fit-cell cell))
      cell)))

(defun +my/attached--unmark (cell)
  "CELL, an attached window, made a window like any, showing what it shows."
  (set-window-dedicated-p cell nil)
  (dolist (parameter '(+my/attached +my/attached-host delete-window tab-line-format))
    (set-window-parameter cell parameter nil)))

(defun +my/attached--release (cell)
  "CELL, an attached window that can't go (its frame's last), made a window
like any, showing the source of the buffer it showed (alive)."
  (let* ((buffer (window-buffer cell))
         (source (and (buffer-live-p buffer) (buffer-local-value '+my/attached--source buffer))))
    (+my/attached--unmark cell)
    (when (buffer-live-p source)
      (set-window-buffer cell source))))

(defun +my/attached--unhost (cell)
  "The window CELL is attached beside no longer closing it too."
  (let ((host (window-parameter cell '+my/attached-host)))
    (when (and (window-live-p host)
               (eq (window-parameter host 'delete-window) #'+my/attached--delete-host))
      (set-window-parameter host 'delete-window nil))))

(defun +my/attached--remove (cell)
  "CELL, an attached window, deleted: its room back to its pane. Its frame's
last window, or one that can't go: released instead (`+my/attached--release').
Non-nil if deleted."
  (+my/attached--unhost cell)
  (if (condition-case nil
          (let ((ignore-window-parameters t))
            (delete-window cell)
            t)
        (error nil))
      t
    (+my/attached--release cell)
    nil))

(defun +my/attached--delete-cell (cell)
  "`delete-window' on CELL, an attached window (its parameter): its buffer
hidden, still attached (see ATTACHED); CELL deleted as any window (the
frame's last: Emacs's error)."
  (let ((buffer (window-buffer cell))
        (hide (not +my/attached--syncing)))
    (when hide
      (with-current-buffer buffer (setq +my/attached--hidden t)))
    (condition-case err
        (let ((ignore-window-parameters t)
              (host (window-parameter cell '+my/attached-host)))
          (delete-window cell)
          (when (and (window-live-p host)
                     (eq (window-parameter host 'delete-window) #'+my/attached--delete-host))
            (set-window-parameter host 'delete-window nil)))
      (error
       (when (and hide (buffer-live-p buffer))
         (with-current-buffer buffer (setq +my/attached--hidden nil)))
       (signal (car err) (cdr err))))
    (when (and hide (buffer-live-p buffer))
      (with-current-buffer buffer
        (run-hooks '+my/attached-hidden-hook)))))

(defun +my/attached--delete-host (host)
  "`delete-window' on HOST, a window with a buffer attached beside it (its
parameter): that buffer's window deleted first, then HOST as any window
\(the frame's last: Emacs's error, the attached buffer back beside it)."
  (let ((+my/attached--syncing t))
    (dolist (cell (+my/attached--cells (window-frame host)))
      (when (eq (window-parameter cell '+my/attached-host) host)
        (+my/attached--remove cell))))
  (set-window-parameter host 'delete-window nil)
  (condition-case err
      (delete-window host)
    (error
     (when (window-live-p host)
       (+my/attached-sync (window-frame host)))
     (signal (car err) (cdr err)))))

;; ====== TOLD ======
;; Emacs records each window's buffer and size once its window change
;; functions have run, the sync below among them: the windows it makes were
;; never seen showing their buffer (a WebKit page's view never started: the
;; preview blank), those it resizes never seen resized (the page kept its
;; size). So they're told here, as Emacs tells them: the functions of the
;; buffer a new (or resized) window shows, with that window; then the default
;; size ones, with the frame (as tiling tells its layouts:
;; config/tiling/panes.el). Changed by a command instead, its next redisplay
;; tells them again: these functions don't mind.

(defun +my/attached--state (frame)
  "FRAME's windows, each with its buffer and sizes in pixels: total and text
area."
  (mapcar (lambda (window)
            (list window (window-buffer window)
                  (window-pixel-width window) (window-pixel-height window)
                  (window-body-width window t) (window-body-height window t)))
          (window-list frame 'nomini)))

(defun +my/attached--run-local (hook window)
  "The functions of HOOK of WINDOW's buffer's own, with WINDOW (an error
said, not raised, as Emacs's are)."
  (with-current-buffer (window-buffer window)
    (when (local-variable-p hook)
      (dolist (fn (symbol-value hook))
        (when (and (not (eq fn t)) (window-live-p window))
          (with-demoted-errors "Attached, told: %S"
            (funcall fn window)))))))

(defun +my/attached--tell (frame before)
  "FRAME's windows new, showing another buffer or resized since BEFORE
\(`+my/attached--state') told so (see TOLD)."
  (let ((changed nil))
    (save-current-buffer
      (dolist (state (+my/attached--state frame))
        (unless (member state before)
          (let ((window (car state))
                (old (assq (car state) before)))
            (setq changed t)
            (unless (and old (eq (nth 1 old) (nth 1 state)))
              (+my/attached--run-local 'window-buffer-change-functions window))
            (when (window-live-p window)
              (+my/attached--run-local 'window-size-change-functions window)))))
      (when changed
        (dolist (fn (default-value 'window-size-change-functions))
          (when (frame-live-p frame)
            (with-demoted-errors "Attached, told: %S"
              (funcall fn frame))))))))

;; ====== SYNCED ======

(defun +my/attached--keeping-selection (frame change)
  "CHANGE, a function of no argument, run; an attached window selected in
FRAME and made again (beside, then below), its new one selected after."
  (let* ((selected (frame-selected-window frame))
         (buffer (and (+my/attached-window-p selected) (window-buffer selected))))
    (prog1 (funcall change)
      (when (and buffer (not (window-live-p selected)))
        (when-let* ((cell (car (+my/attached--cells frame buffer))))
          (if (eq frame (selected-frame))
              (select-window cell 'norecord)
            (set-frame-selected-window frame cell 'norecord)))))))

(defun +my/attached--sync-buffer (buffer frame)
  "BUFFER's window in FRAME where it should be (see ATTACHED). Non-nil if
it's in place but on the wrong side for its pane's width now (it changes
side once the resizing stops: `+my/attached--flip')."
  (let* ((host (+my/attached--host buffer frame))
         (cells (+my/attached--cells frame buffer))
         (cell (and host (seq-find (lambda (cell) (+my/attached--in-place-p cell host)) cells)))
         (resized nil))
    (dolist (other (remq cell cells))
      ;; Its frame's last window: now its source's, the pane to attach to.
      (unless (+my/attached--remove other)
        (setq host (+my/attached--host buffer frame))))
    (cond ((not host))
          ((not cell) (+my/attached--attach host buffer))
          ((eq (and (window-combined-p cell t) t)
               (and (+my/attached--beside-p buffer (window-total-width (window-parent cell))) t))
           (+my/attached--decorate host cell))
          (+my/attached--flip
           (+my/attached--remove cell)
           (+my/attached--attach host buffer))
          (t (+my/attached--decorate host cell)
             (setq resized t)))
    resized))

(defun +my/attached--sync-frame (frame)
  "FRAME's attached buffers where they should be (see `+my/attached-sync')."
  (let ((resized nil))
    (dolist (cell (+my/attached--cells frame))
      (let ((buffer (window-buffer cell)))
        (cond ((+my/attached--p buffer))
              ;; Its source gone: it goes.
              ((memq buffer +my/attached--buffers) (+my/attached--remove cell))
              ;; Another buffer in it (a workspace's windows made again, the
              ;; buffer it showed gone): a window like any.
              (t (+my/attached--unmark cell)))))
    (dolist (buffer (+my/attached--live))
      (when (and (+my/attached--p buffer) (+my/attached--sync-buffer buffer frame))
        (setq resized t)))
    (when resized
      (+my/attached--resize-soon))))

(defun +my/attached-sync (&optional frame)
  "FRAME's (the selected one's) attached buffers where they should be (see
ATTACHED): beside or below their source's window, or gone."
  (let ((frame (or frame (selected-frame))))
    (when (and (not +my/attached--syncing)
               (frame-live-p frame)
               (not (frame-parent frame)))
      (let ((before (+my/attached--state frame)))
        (let ((+my/attached--syncing t))
          (save-current-buffer
            (+my/attached--keeping-selection
             frame (lambda () (+my/attached--sync-frame frame)))))
        (when (frame-live-p frame)
          (+my/attached--tell frame before))))))

(defun +my/attached--resize-soon ()
  "The attached buffers on the wrong side of their resized pane: on the
right one `+my/attached-resize-delay' after the last change."
  (when (timerp +my/attached--resize-timer)
    (cancel-timer +my/attached--resize-timer))
  (setq +my/attached--resize-timer
        (run-at-time +my/attached-resize-delay nil #'+my/attached--resized-now)))

(defun +my/attached--resized-now ()
  "The resizing stopped: each attached buffer on its pane's side (see
ATTACHED). Not while the minibuffer is open: once it closes, a window
change."
  (setq +my/attached--resize-timer nil)
  (unless (active-minibuffer-window)
    (let ((+my/attached--flip t))
      (dolist (frame (frame-list))
        (with-demoted-errors "Attached, resized: %S"
          (+my/attached-sync frame))))))

(defun +my/attached--sync-h (frame)
  "A window change in FRAME (`window-state-change-functions'): its attached
buffers synced; not while the minibuffer is open (see ATTACHED). Nothing
attached, nor any window marked so (a workspace's made again): nothing to
do."
  (when (and (not (active-minibuffer-window))
             (or (+my/attached--live) (+my/attached--cells frame)))
    (with-demoted-errors "Attached: %S"
      (+my/attached-sync frame))))

(add-hook 'window-state-change-functions #'+my/attached--sync-h)

;; ====== A WINDOW MANAGER LAYING PANES OUT ======

(defun +my/attached-around-layout (layout)
  "A window manager's around function for LAYOUT: done with the attached
windows out of the way, put back after; its value. From an attached
window: from its source's, the attached one selected again after."
  (let* ((frame (selected-frame))
         (from (selected-window))
         (buffer (and (+my/attached-window-p from) (window-buffer from)))
         (host (and buffer (window-parameter from '+my/attached-host))))
    (when (window-live-p host)
      (select-window host 'norecord))
    (let ((+my/attached--syncing t))
      (dolist (cell (+my/attached--cells frame))
        (+my/attached--remove cell)))
    (unwind-protect
        (let ((+my/attached--syncing t))
          (funcall layout))
      (when (frame-live-p frame)
        ;; Its own changes told (see TOLD): the layout's are the window
        ;; manager's to tell (tiling's are).
        (+my/attached-sync frame)
        (when-let* ((cell (and buffer (car (+my/attached--cells frame buffer)))))
          (when (eq (window-parameter cell '+my/attached-host) (selected-window))
            (select-window cell)))))))

;; ====== SHOWN, CLOSED ======

(defun +my/attached--killed-h ()
  "An attached buffer killed: its windows in panes go first (Emacs would
show another buffer in them)."
  (+my/attached-close (current-buffer)))

(defun +my/attached-show (buffer source &optional min-width)
  "BUFFER attached to SOURCE's pane and shown (see ATTACHED): beside the
selected window if it shows SOURCE; hidden, shown again. MIN-WIDTH: the
fewest columns each side gets beside (a number, or a variable holding one;
nil: beside always; `below': below always). Its window; nil (said) if
there's no room for it, or SOURCE isn't shown."
  (with-current-buffer buffer
    (setq +my/attached--source source
          +my/attached--min-width min-width
          +my/attached--hidden nil)
    (when (eq (window-buffer) source)
      (setq +my/attached--host (selected-window)))
    (add-hook 'kill-buffer-hook #'+my/attached--killed-h nil t))
  (cl-pushnew buffer +my/attached--buffers)
  (+my/attached-sync)
  (or (car (+my/attached--cells (selected-frame) buffer))
      (progn (message "No room for the preview beside %s: widen its pane" (buffer-name source))
             nil)))

(defun +my/attached-fit (buffer &optional min-lines)
  "BUFFER, attached below its source, as tall as its text (at most half
its pane, at least MIN-LINES), now and each time it's attached again (its
file's tab back). Its window, or nil if it isn't shown below."
  (with-current-buffer buffer
    (setq +my/attached--fit (or min-lines window-min-height)))
  (when-let* ((cell (car (+my/attached--cells (selected-frame) buffer))))
    (+my/attached--fit-cell cell)))

(defun +my/attached--fit-cell (cell)
  "CELL, an attached window below its source, its buffer's height (see
`+my/attached-fit'); CELL, or nil if it isn't below."
  (when-let* (((window-combined-p cell))
              (parent (window-parent cell))
              (least (buffer-local-value '+my/attached--fit (window-buffer cell))))
    (let ((ignore-window-parameters t))
      (fit-window-to-buffer cell (/ (window-total-height parent) 2) least))
    cell))

(defun +my/attached-close (buffer)
  "BUFFER no longer attached: its windows in panes deleted, their room back
to their panes (a frame's last window shows its source instead)."
  (setq +my/attached--buffers (delq buffer +my/attached--buffers))
  (when (buffer-live-p buffer)
    (with-current-buffer buffer
      (remove-hook 'kill-buffer-hook #'+my/attached--killed-h t)))
  ;; The current buffer kept: a selected window deleted selects another, its
  ;; buffer current (in `kill-buffer-hook', the next functions ran in it).
  (save-current-buffer
    (let ((+my/attached--syncing t))
      (dolist (frame (frame-list))
        (dolist (cell (+my/attached--cells frame buffer))
          (+my/attached--remove cell))))))
