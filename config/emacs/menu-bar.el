;;; $DOOMDIR/config/emacs/menu-bar.el -*- lexical-binding: t; -*-
;; The menus left out of the menu bar, `+my/menu-bar-hidden' (config/emacs.el,
;; THE MENU BAR). Loaded from config/emacs.el.

;; A keymap above every other (an emulation one: before the minor modes' and
;; the buffer's own) binds each one's [menu-bar KEY] to `undefined': as the
;; menu bar is made, from the global map up, a map binding a menu's key so
;; drops the menu the maps under it made (as dired drops Edit: the Elisp
;; manual's "Menu Bar"). The modes' keymaps are left as they are: shell.el
;; copies comint's Complete into its own as it loads (an error, were it gone);
;; persp-mode makes its Perspectives again each time it's turned on. Nothing
;; but [menu-bar KEY] keys is bound here. (`menu-bar-keymap', merging the
;; maps, still lists such a menu, its `undefined' after it: the menu bar
;; itself doesn't show it.)
(defvar +my/menu-bar--alist nil
  "In `emulation-mode-map-alists': ((t . KEYMAP)), each menu of
`+my/menu-bar-hidden' bound to `undefined' in KEYMAP.")

(defun +my/menu-bar-hide ()
  "Leave the menus of `+my/menu-bar-hidden' out of the menu bar.
Called again after the list changed, the list as it is now."
  (let ((map (make-sparse-keymap)))
    (dolist (menu +my/menu-bar-hidden)
      (define-key map (vector 'menu-bar menu) #'undefined))
    (setq +my/menu-bar--alist (list (cons t map)))
    (add-to-list 'emulation-mode-map-alists '+my/menu-bar--alist)))

(+my/menu-bar-hide)
