;;; $DOOMDIR/config/editor/newline.el -*- lexical-binding: t; -*-
;; A newline a mode adds text after (a list's next marker): no error from
;; Doom's comment continuation.
;; Loaded from config/editor.el.

(defun +my/newline-found-a (&rest _)
  "Non-nil when the character just typed is found before point, as
`electric-indent-post-self-insert-function' needs: it does nothing without
it, but Doom's advice that continues comments did arithmetic on the nil."
  (electric--after-char-pos))

;; Outermost: it runs before Doom's advice, whichever was added first.
(after! electric
  (advice-add 'electric-indent-post-self-insert-function :before-while
              #'+my/newline-found-a '((depth . -100))))
