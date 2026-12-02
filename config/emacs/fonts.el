;;; $DOOMDIR/config/emacs/fonts.el -*- lexical-binding: t; -*-
;; Each language's letters the main font has, drawn in it (config/emacs.el,
;; FONTS). Loaded from config/emacs.el.

(defun +my/fonts-script-p (font chars)
  "Non-nil if FONT has CHARS, a script's in `script-representative-chars':
a list, each of them; a vector, one of them."
  (if (vectorp chars)
      (seq-some (lambda (char) (font-has-char-p font char)) chars)
    (seq-every-p (lambda (char) (font-has-char-p font char)) chars)))

(defun +my/fonts-languages (font)
  "The scripts FONT has letters for, but `+my/fonts-not-languages'."
  (cl-loop for (script . chars) in script-representative-chars
           unless (memq script +my/fonts-not-languages)
           when (+my/fonts-script-p font chars)
           collect script))

(defun +my/fonts-family ()
  "The main font's family: `doom-font''s, else the default face's; nil if
neither names one. `doom-font' may be unbound: this config loaded without
Doom's core (its end-to-end tests)."
  (let ((font (bound-and-true-p doom-font)))
    (if (fontp font 'font-spec)
        (font-get font :family)
      (let ((family (face-attribute 'default :family)))
        (and (stringp family) family)))))

(defun +my/fonts-languages-h ()
  "The main font first for each language it has letters for (see FONTS in
config/emacs.el). In `after-setting-font-hook': once Doom has set the
fonts, and again on `doom/reload-font'."
  (when-let* ((family (+my/fonts-family))
              (font (find-font (font-spec :family family))))
    (dolist (script (+my/fonts-languages font))
      (set-fontset-font t script (font-spec :family family) nil 'prepend))))

(add-hook 'after-setting-font-hook #'+my/fonts-languages-h)
