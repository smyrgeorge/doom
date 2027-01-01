;;; $DOOMDIR/config/treemacs/neomacs.el -*- lexical-binding: t; -*-
;; The sidebar in neomacs: nothing highlighted under the mouse, and its window
;; parameters kept when a layout is put back (config/emacs/neomacs.el). Loaded
;; from config/treemacs.el, in neomacs only (docs/neomacs.md).

;; NO HOVER
;; Neomacs clears the highlight under the mouse each time the frame is drawn
;; anew, and finds it again only as the mouse moves: a click, which moves the
;; current line, flashed its row in `highlight''s blue (doom-nwd6). The current
;; line's own highlight (hl-line) shows what was clicked.
;; The rows, those of lsp-treemacs' lists too, take their `mouse-face' from
;; their category, `treemacs-button': without it there, none has any, however
;; the tree is drawn later. Their clicks don't depend on it.
(after! treemacs
  (put 'treemacs-button 'mouse-face nil))

(setq +my/treemacs--sticky-hover nil)

;; A PANE BACK AS IT WAS
;; Its width as last set: lost, the width it came back with, cut to a narrow
;; frame's, was taken for one you chose.
(dolist (parameter '(+my/treemacs-width))
  (add-to-list 'window-persistent-parameters (cons parameter t)))
