;;; $DOOMDIR/config/emacs/fonts.el -*- lexical-binding: t; -*-
;; Each language's letters the main font has, drawn in it; no font a pixel
;; high (config/emacs.el, FONTS). Loaded from config/emacs.el.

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

;; NO FONT A PIXEL HIGH (config/emacs.el, FONTS)
(defun +my/fonts--min-absolute ()
  "The smallest absolute :height (1/10 pt) a face gets: `+my/fonts-min-height'
of the default face's; nil while that isn't known (a terminal's, 1)."
  (let ((default (face-attribute 'default :height t)))
    (unless (and (integerp default) (> default 10))
      (setq default (face-attribute 'default :height)))
    (and +my/fonts-min-height (integerp default) (> default 10)
         (round (* +my/fonts-min-height default)))))

(defun +my/fonts--raised (height)
  "HEIGHT, a face's :height, raised to the smallest a face gets if under it."
  (cond ((and (floatp height) +my/fonts-min-height (< height +my/fonts-min-height))
         (float +my/fonts-min-height))
        ((integerp height)
         (let ((min (+my/fonts--min-absolute)))
           (if (and min (< height min)) min height)))
        (t height)))

(defun +my/fonts--raise-plist (plist)
  "PLIST, face attributes, with its :height raised (a copy); PLIST itself if
it needn't be."
  (let* ((cell (plist-member plist :height))
         (height (cadr cell))
         (raised (and cell (+my/fonts--raised height))))
    (if (and cell (not (equal raised height)))
        (plist-put (copy-sequence plist) :height raised)
      plist)))

(defun +my/fonts--raise-face (face)
  "FACE, a `face' property's value (a face, attributes, or a list of them),
with the attributes' heights raised; FACE itself (`eq') if none needed it."
  (cond ((not (consp face)) face)
        ((keywordp (car face)) (+my/fonts--raise-plist face))
        ((not (proper-list-p face)) face)     ; (foreground-color . COLOR)
        (t (let* ((changed nil)
                  (raised (mapcar (lambda (each)
                                    (let ((new (+my/fonts--raise-face each)))
                                      (unless (eq new each) (setq changed t))
                                      new))
                                  face)))
             (if changed raised face)))))

(defun +my/fonts--raise-string (string)
  "STRING, or a copy of it with its faces' heights raised if one needed it."
  (let ((copy nil) (pos 0) (end (length string)))
    (while (< pos end)
      (let* ((next (next-single-property-change pos 'face string end))
             (face (get-text-property pos 'face string))
             (raised (+my/fonts--raise-face face)))
        (unless (eq raised face)
          (unless copy (setq copy (copy-sequence string)))
          (put-text-property pos next 'face raised copy))
        (setq pos next)))
    (or copy string)))

(defun +my/fonts-raise-buffer ()
  "The current buffer's faces' heights raised, its text's and its overlays'
strings' (see NO FONT A PIXEL HIGH)."
  (with-silent-modifications
    (save-restriction
      (widen)
      (let ((pos (point-min)))
        (while (< pos (point-max))
          (let* ((next (next-single-property-change pos 'face nil (point-max)))
                 (face (get-text-property pos 'face))
                 (raised (+my/fonts--raise-face face)))
            (unless (eq raised face)
              (put-text-property pos next 'face raised))
            (setq pos next))))
      (dolist (overlay (overlays-in (point-min) (point-max)))
        (dolist (property '(before-string after-string))
          (let ((string (overlay-get overlay property)))
            (when (stringp string)
              (let ((raised (+my/fonts--raise-string string)))
                (unless (eq raised string)
                  (overlay-put overlay property raised))))))))))

(defun +my/fonts-min-height-a (args)
  "`set-face-attribute''s ARGS (FACE FRAME . ATTRIBUTES) with a :height
under the smallest raised (see NO FONT A PIXEL HIGH); the default face's,
the others' measure, as given."
  (pcase-let ((`(,face ,frame . ,attributes) args))
    (let ((raised (if (eq face 'default) attributes (+my/fonts--raise-plist attributes))))
      (if (eq raised attributes) args `(,face ,frame ,@raised)))))

(advice-add 'set-face-attribute :filter-args #'+my/fonts-min-height-a)

(defun +my/fonts-raise-faces ()
  "The faces defined before this file (Emacs's own `separator-line') with
their heights raised: those set later are as they're set."
  (dolist (face (face-list))
    (unless (eq face 'default)
      (dolist (frame (cons t (frame-list)))
        (let ((height (face-attribute face :height frame)))
          (unless (equal (+my/fonts--raised height) height)
            (set-face-attribute face frame :height height)))))))

(+my/fonts-raise-faces)

;; The thin rules drawn with a height of their own, as they're made.
(defvar lsp-ui-imenu-buffer-name)
(defvar embark--hline)

(defadvice! +my/fonts-raise-doc-a (&rest _)
  "lsp-ui's documentation pop-up: its blank lines and rules (0.1-0.5), as
it's drawn, in its buffer (the last step drawing them)."
  :after #'lsp-ui-doc--handle-hr-lines
  (+my/fonts-raise-buffer))

(defadvice! +my/fonts-raise-imenu-a (&rest _)
  "lsp-ui's imenu: its blank lines (0.1 pt), its overlays' strings."
  :after #'lsp-ui-imenu--refresh-content
  (when-let* ((buffer (get-buffer lsp-ui-imenu-buffer-name)))
    (with-current-buffer buffer (+my/fonts-raise-buffer))))

(defadvice! +my/fonts-raise-diagnostics-a (&rest _)
  "lsp-ui's list of diagnostics: its blank lines (0.2), in its buffer."
  :after #'lsp-ui-flycheck-list--update
  (+my/fonts-raise-buffer))

(after! embark
  ;; The rule between a collect buffer's entries of several lines (0.01).
  (setq embark--hline (+my/fonts--raise-string embark--hline)))
