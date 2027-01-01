;;; $DOOMDIR/config/commit/neomacs.el -*- lexical-binding: t; -*-
;; The commit panel in neomacs: its window parameters kept when a layout is put back
;; (config/emacs/neomacs.el). Loaded from config/commit.el, in neomacs only
;; (docs/neomacs.md).

;; Its window known as the sidebar's, and the project tree it goes back to.
(dolist (parameter '(+my/sidebar +my/commit-project-buffer))
  (add-to-list 'window-persistent-parameters (cons parameter t)))
