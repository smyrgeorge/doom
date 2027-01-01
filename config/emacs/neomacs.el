;;; $DOOMDIR/config/emacs/neomacs.el -*- lexical-binding: t; -*-
;; Windows in neomacs: their parameters kept when a layout is put back, the
;; closed ones known, an attached pane fitted once drawn. Loaded from
;; config/emacs.el, in neomacs only (docs/neomacs.md).

;; A PANE BACK AS IT WAS
;; A layout put back (`set-window-configuration': winner's undo,
;; `save-window-excursion', an arrangement that fails halfway) brings back the
;; panes closed since. In Emacs such a pane has all the parameters it had;
;; in neomacs only those in `window-persistent-parameters': `q' no longer
;; closed its pane, a panel's size was no longer preserved. Those that must
;; outlive it are listed: here Emacs's own, a feature's in its neomacs.el.
;; `t', not `writable': a layout kept as text (a workspace's, its file) leaves
;; them out, as in Emacs; some hold buffers or windows, which text can't.
;; A pane not closed gets the layout's values too, with its sizes and buffer.
;; Not listed, on purpose: a window's overlays (hl-line's, the region's: it
;; gets new ones, see deleted.el), what's only kept to draw faster, and an
;; attached pane's (set again from `+my/attached': attached.el).
(dolist (parameter '(;; The tabs' order: tab-line lists it too, once loaded.
                     tab-line-buffers
                     ;; What `q' does in the window (`-prev': reused for another
                     ;; buffer since); its size preserved.
                     quit-restore quit-restore-prev window-preserved-size
                     ;; A panel passed over by C-x o, left by C-x 1.
                     no-other-window no-delete-other-windows))
  (add-to-list 'window-persistent-parameters (cons parameter t)))

;; CLOSED WINDOWS
;; deleted.el cleans up after the closed windows, which Emacs lists in
;; `window-dead-windows-table': neomacs has it, always empty, so their overlays
;; stayed (doom-2kqi). Here the windows seen open are noted each time it looks
;; (as windows change), and those no longer open are the closed ones. One is
;; given once, then forgotten: neomacs doesn't let go of a closed window, weak
;; table or not. Brought back by a layout, it's noted again.
(defvar +my/neomacs--windows (make-hash-table :test 'eq :weakness 'key)
  "The windows seen open, the minibuffers' too.")

(defun +my/neomacs-dead-windows ()
  "The windows closed since the last call; those open now noted."
  (let (closed)
    (maphash (lambda (window _)
               (unless (window-live-p window)
                 (push window closed)))
             +my/neomacs--windows)
    (dolist (window closed)
      (remhash window +my/neomacs--windows))
    (dolist (frame (frame-list))
      (dolist (window (window-list frame t))
        (puthash window t +my/neomacs--windows)))
    closed))

(setq +my/deleted--windows-function #'+my/neomacs-dead-windows)

;; A PANE FITTED ONCE DRAWN
;; An attached pane fitted to its text (attached.el: the results grid) is
;; fitted before it's first drawn. Until then neomacs counts its tab, header
;; and mode lines as a line of text each; taller once drawn (a bar, an icon in
;; them), they cut its last row. So it's fitted again, once, when it's drawn;
;; not later: a height you give it stays.
(defvar +my/neomacs-attached-drawn-hook nil
  "Run in an attached buffer once its window is drawn, before it's fitted
again: a feature that gave `+my/attached-fit' a height counted from its
lines' counts it again.")

(defvar +my/neomacs--refits nil
  "The attached windows to fit again once drawn.")

(defun +my/neomacs--refit (cell)
  "CELL, an attached window fitted before it was drawn: drawn, then fitted
again, if it's still there, showing the same buffer."
  (let ((buffer (and (window-live-p cell) (window-buffer cell))))
    (unwind-protect
        (when buffer
          (redisplay t)
          (when (and (window-live-p cell)
                     (+my/attached-window-p cell)
                     (eq (window-buffer cell) buffer))
            (with-current-buffer buffer
              (run-hooks '+my/neomacs-attached-drawn-hook))
            ;; CELL still in the list: this fit asks for no other.
            (+my/attached--fit-cell cell)))
      (setq +my/neomacs--refits (delq cell +my/neomacs--refits)))))

(defadvice! +my/neomacs-attached-fit-a (cell)
  "CELL, if it was fitted, to be fitted again once it's drawn."
  :filter-return #'+my/attached--fit-cell
  (when (and cell (not (memq cell +my/neomacs--refits)))
    (push cell +my/neomacs--refits)
    (run-at-time 0 nil #'+my/neomacs--refit cell))
  cell)
