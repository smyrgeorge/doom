;;; $DOOMDIR/config/emacs/neomacs.el -*- lexical-binding: t; -*-
;; Window parameters in neomacs: kept when a layout is put back. Loaded from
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
