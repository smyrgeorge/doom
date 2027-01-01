;;; $DOOMDIR/config/treemacs/neomacs.el -*- lexical-binding: t; -*-
;; The sidebar in neomacs: its window parameters kept when a layout is put back
;; (config/emacs/neomacs.el). Loaded from config/treemacs.el, in neomacs only
;; (docs/neomacs.md).

;; Its width as last set: lost, the width it came back with, cut to a narrow
;; frame's, was taken for one you chose.
(dolist (parameter '(+my/treemacs-width))
  (add-to-list 'window-persistent-parameters (cons parameter t)))
