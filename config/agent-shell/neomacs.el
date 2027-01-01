;;; $DOOMDIR/config/agent-shell/neomacs.el -*- lexical-binding: t; -*-
;; An agent session's header in neomacs: in the editor's font. Loaded from
;; config/agent-shell.el, in neomacs only (docs/neomacs.md).

;; THE HEADER'S SEPARATORS
;; agent-shell draws a session's header as an SVG, a ➤ between its parts. The
;; font may have no ➤ (JetBrains Mono has none): Emacs takes that character
;; alone from another font, neomacs the whole line, in a proportional one
;; (doom-3q01). A › instead, which the font has. In the image as it's drawn,
;; before agent-shell keeps it, so each new header (another model, another mode)
;; has it. The separators alone: a ➤ in a name stays.
(defun +my/agent-shell-header-separators-a (header)
  "HEADER, a session's header as agent-shell draws it, the ➤ between the parts
of its image a › (see above). One without an image as it is."
  (when-let* (((stringp header))
              (start (text-property-not-all 0 (length header) 'display nil header))
              (image (get-text-property start 'display header))
              ((eq (car-safe image) 'image))
              (data (plist-get (cdr image) :data)))
    ;; svg.el writes it as a character reference.
    (setf (plist-get (cdr image) :data)
          (replace-regexp-in-string ">\\(?:➤\\|&#10148;\\)</tspan>" ">&#8250;</tspan>" data t t)))
  header)

(advice-add 'agent-shell--render-header-model-uncached :filter-return #'+my/agent-shell-header-separators-a)
