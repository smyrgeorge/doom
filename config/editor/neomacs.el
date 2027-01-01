;;; $DOOMDIR/config/editor/neomacs.el -*- lexical-binding: t; -*-
;; Scrolling in neomacs: its own, by pixels, instead of ultra-scroll, its glide
;; and good-scroll (glide.el). Loaded from config/editor.el, in neomacs only
;; (docs/neomacs.md).

;; ITS OWN SCROLLING
;; Neomacs scrolls Emacs's built-in way (`pixel-scroll-precision') fast;
;; ultra-scroll, the glide and good-scroll ran in Lisp at each step, without
;; native compilation there, and the trackpad lagged. Doom's smooth-scroll module
;; starts them with the first key and the first file: taken off those hooks.
;; The module stays on in init.el: both programs share one Doom build.
;; (Neomacs can even move the text before any Lisp runs, but only with nothing
;; unknown on `pre-command-hook', where Evil and others are, and this command
;; not advised, as it is below: not here.)
(remove-hook 'doom-first-input-hook #'ultra-scroll-mode)
(remove-hook 'doom-first-file-hook #'ultra-scroll-mode)
(remove-hook 'doom-first-input-hook #'good-scroll-mode)

(pixel-scroll-precision-mode 1)

(defadvice! +my/smooth-pixel-scroll-a (fn event)
  "The step's time noted, before it scrolls (`+my/smooth-scrolling-p'); over
the minibuffer, handled there (see THE MINIBUFFER in smooth.el)."
  :around #'pixel-scroll-precision
  (unless (+my/smooth--minibuffer-wheel event)
    (setq +my/smooth--pixel-last (float-time))
    (funcall fn event)))
