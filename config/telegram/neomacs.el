;;; $DOOMDIR/config/telegram/neomacs.el -*- lexical-binding: t; -*-
;; Telegram in neomacs. Loaded from config/telegram.el, in neomacs only
;; (docs/neomacs.md).

(require 'dom)

;; THE INITIALS IN AN AVATAR
;; telega draws them (a chat without a picture) in the font `monospace', which
;; neomacs takes for Courier: in the default font's family instead, set through
;; the function telega calls on an avatar once it's drawn.
(defun +my/neomacs-telegram-avatar-args (args)
  "ARGS of `telega-avatar--create-image', its text in the default font's family.
The function they have for the drawn avatar, if any, is called after."
  (pcase-let ((`(,sender ,file ,cheight ,then) args))
    (list sender file cheight
          (lambda (svg circle)
            (let ((family (face-attribute 'default :family nil t)))
              (when (stringp family)
                (dolist (text (dom-by-tag svg 'text))
                  (dom-set-attribute text 'font-family family))))
            (when then (funcall then svg circle))))))

(advice-add 'telega-avatar--create-image :filter-args #'+my/neomacs-telegram-avatar-args)
