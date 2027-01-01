;;; $DOOMDIR/config/database/neomacs.el -*- lexical-binding: t; -*-
;; The results grid in neomacs. Loaded from config/database.el, in neomacs
;; only (docs/neomacs.md).

(defvar +my/attached--fit)
(defvar +my/neomacs-attached-drawn-hook)
(declare-function +my/database-results--min-lines "results")

;; A GRID WITH PINS
;; The lines its window gets at least count its tab, header and mode lines
;; (`+my/database-results--decorations'), whose heights neomacs knows only once
;; they're drawn: counted again then, before the grid is fitted again
;; (config/emacs/neomacs.el).
(defun +my/neomacs-database-drawn-h ()
  "The grid's fewest lines, from the heights its window was drawn with."
  (when (derived-mode-p '+my/database-results-mode)
    (setq +my/attached--fit (+my/database-results--min-lines))))

(add-hook '+my/neomacs-attached-drawn-hook #'+my/neomacs-database-drawn-h)
