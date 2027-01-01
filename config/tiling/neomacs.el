;;; $DOOMDIR/config/tiling/neomacs.el -*- lexical-binding: t; -*-
;; Tiling in neomacs: its window parameters kept when a layout is put back
;; (config/emacs/neomacs.el). Loaded from config/tiling.el, in neomacs only
;; (docs/neomacs.md).

;; The main pane, and a resized pane's share of the stack.
(dolist (parameter '(+my/tiling-main +my/tiling-share))
  (add-to-list 'window-persistent-parameters (cons parameter t)))
