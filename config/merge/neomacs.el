;;; $DOOMDIR/config/merge/neomacs.el -*- lexical-binding: t; -*-
;; A merge in neomacs: its window parameters kept when a layout is put back
;; (config/emacs/neomacs.el). Loaded from config/merge.el, in neomacs only
;; (docs/neomacs.md).

;; Its panes kept whole. All three together: closing a merge puts back the
;; layout before it, which clears them.
(dolist (parameter '(window-atom delete-other-windows +my/merge-view))
  (add-to-list 'window-persistent-parameters (cons parameter t)))
