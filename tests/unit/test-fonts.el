;;; tests/unit/test-fonts.el -*- lexical-binding: t; -*-
;; config/emacs/fonts.el: the main font first for each language it has
;; letters for, once Doom has set the fonts. A batch Emacs has no fonts: a
;; stand-in font has Greek and Cyrillic letters and a symbol; what's set in
;; the fontset recorded.

(+test-load "config/emacs")

(defvar doom-font)

(defun +test-fonts--has (char)
  "Whether the stand-in font has CHAR: Latin's basic letters, Greek and
Cyrillic, and the arrows (a symbol)."
  (or (<= ?A char ?z)
      (<= #x0370 char #x03FF)
      (<= #x0400 char #x04FF)
      (<= #x2190 char #x21FF)))

(defmacro +test-fonts--with (font &rest body)
  "BODY with FONT found for the main font's family (nil: none), its fontset
calls in `set'."
  (declare (indent 1))
  `(let ((set nil)
         (doom-font (font-spec :family "JetBrains Mono")))
     (cl-letf (((symbol-function 'find-font) (lambda (&rest _) ,font))
               ((symbol-function 'font-has-char-p) (lambda (_font char &rest _) (+test-fonts--has char)))
               ((symbol-function 'set-fontset-font)
                (lambda (fontset script spec &optional frame add)
                  (push (list fontset script (format "%s" (font-get spec :family)) frame add) set))))
       ,@body)))

(ert-deftest fonts/its-languages-first ()
  "Greek and Cyrillic in the main font, first; a script it lacks (Arabic)
and the symbols (Doom's) left alone."
  (+test-fonts--with 'jetbrains
    (+my/fonts-languages-h)
    (should (equal (sort (mapcar #'cadr set) #'string<) '(cyrillic greek)))
    (dolist (call set)
      (should (equal (cdr (cdr call)) '("JetBrains Mono" nil prepend)))
      (should (eq (car call) t)))))

(ert-deftest fonts/a-vector-one-of-them ()
  "A script's letters as a list: each of them; as a vector: one."
  (cl-letf (((symbol-function 'font-has-char-p) (lambda (_font char &rest _) (+test-fonts--has char))))
    (should (+my/fonts-script-p 'f '(#x3A9 #x3B1)))
    (should-not (+my/fonts-script-p 'f '(#x3A9 #x0627)))
    (should (+my/fonts-script-p 'f [#x0627 #x3B1]))
    (should-not (+my/fonts-script-p 'f [#x0627 #x05D0]))))

(ert-deftest fonts/without-doom-font-the-default-face-s ()
  "`doom-font' unbound (this config without Doom's core: the end-to-end
tests) or not a font spec: the default face's family; none named, nothing."
  (should-not (boundp 'doom-font))
  (cl-letf (((symbol-function 'face-attribute) (lambda (&rest _) "JetBrains Mono")))
    (should (equal (+my/fonts-family) "JetBrains Mono")))
  (cl-letf (((symbol-function 'face-attribute) (lambda (&rest _) 'unspecified)))
    (should-not (+my/fonts-family))
    (+my/fonts-languages-h))
  (let ((doom-font "JetBrains Mono-13"))
    (cl-letf (((symbol-function 'face-attribute) (lambda (&rest _) "Menlo")))
      (should (equal (+my/fonts-family) "Menlo")))))

(ert-deftest fonts/no-font-nothing-set ()
  "The main font not found (a terminal, a daemon without frames): nothing."
  (+test-fonts--with nil
    (+my/fonts-languages-h)
    (should-not set)))

(ert-deftest fonts/run-once-the-fonts-are-set ()
  (should (memq #'+my/fonts-languages-h after-setting-font-hook))
  (should (memq 'symbol +my/fonts-not-languages))
  (should (memq 'emoji +my/fonts-not-languages)))

;; NO FONT A PIXEL HIGH: heights under `+my/fonts-min-height' (a share of the
;; default face's) raised, the faces' as they're set, the thin rules' in text.

(defmacro +test-fonts--min-height (&rest body)
  "BODY with the default face 130 (1/10 pt) high: the smallest absolute
height 39."
  `(let ((+my/fonts-min-height 0.3))
     (cl-letf (((symbol-function '+my/fonts--min-absolute) (lambda () 39)))
       ,@body)))

(ert-deftest fonts/min-height-raised ()
  "A relative height under the share, or an absolute one under the default
face's share, raised; others, and what isn't a number, as they are; none
with the share nil."
  (+test-fonts--min-height
    (should (equal (+my/fonts--raised 0.1) 0.3))
    (should (equal (+my/fonts--raised 0.5) 0.5))
    (should (equal (+my/fonts--raised 1) 39))
    (should (equal (+my/fonts--raised 120) 120))
    (should (equal (+my/fonts--raised 'unspecified) 'unspecified))
    (let ((+my/fonts-min-height nil))
      (should (equal (+my/fonts--raised 0.1) 0.1)))))

(ert-deftest fonts/min-height-unknown-default-absolute-kept ()
  "The default face's height unknown (a terminal's, 1): absolute heights
kept, relative ones raised."
  (let ((+my/fonts-min-height 0.3))
    (cl-letf (((symbol-function 'face-attribute) (lambda (&rest _) 1)))
      (should-not (+my/fonts--min-absolute))
      (should (equal (+my/fonts--raised 1) 1))
      (should (equal (+my/fonts--raised 0.1) 0.3)))))

(ert-deftest fonts/min-height-faces-as-set ()
  "A face set 0.1 high (a defface, a theme) gets the smallest; the default
face's height as given; the other attributes kept."
  (should (advice-member-p #'+my/fonts-min-height-a 'set-face-attribute))
  (+test-fonts--min-height
    (should (equal (+my/fonts-min-height-a '(f nil :height 0.1 :background "red"))
                   '(f nil :height 0.3 :background "red")))
    (let ((args (list 'f nil :background "red")))
      (should (eq (+my/fonts-min-height-a args) args)))
    (let ((args (list 'default nil :height 1)))
      (should (eq (+my/fonts-min-height-a args) args)))
    (let ((face (make-symbol "+test-fonts-thin")))
      (make-face face)
      (set-face-attribute face nil :height 0.1)
      (should (equal (face-attribute face :height) 0.3)))))

(ert-deftest fonts/min-height-in-a-string ()
  "Text's faces: attributes, or a list of faces and attributes, raised in a
copy (the string, maybe a package's constant, untouched); a string needing
none is itself."
  (+test-fonts--min-height
    (let* ((rule (concat "a" (propertize "\n" 'face '(:inherit shadow :height 0.01))
                         (propertize "b" 'face '(bold (:height 1)))
                         (propertize "c" 'face '(foreground-color . "red"))))
           (raised (+my/fonts--raise-string rule)))
      (should-not (eq raised rule))
      (should (equal (get-text-property 1 'face raised) '(:inherit shadow :height 0.3)))
      (should (equal (get-text-property 2 'face raised) '(bold (:height 39))))
      (should (equal (get-text-property 3 'face raised) '(foreground-color . "red")))
      (should (equal (get-text-property 1 'face rule) '(:inherit shadow :height 0.01))))
    (let ((plain (propertize "x" 'face '(:height 0.5))))
      (should (eq (+my/fonts--raise-string plain) plain)))))

(ert-deftest fonts/min-height-in-a-buffer ()
  "A buffer's text and its overlays' strings raised (lsp-ui's documentation
pop-up, its imenu), the buffer read-only and left unmodified."
  (+test-fonts--min-height
    (with-temp-buffer
      (insert "Header" (propertize "\n" 'face '(:height 0.1)) "body\n")
      (let ((overlay (make-overlay 1 1)))
        (overlay-put overlay 'after-string (propertize "\n" 'face '(:height 1)))
        (set-buffer-modified-p nil)
        (setq buffer-read-only t)
        (+my/fonts-raise-buffer)
        (should (equal (get-text-property 7 'face) '(:height 0.3)))
        (should (equal (get-text-property 0 'face (overlay-get overlay 'after-string))
                       '(:height 39)))
        (should-not (buffer-modified-p))))))

(ert-deftest fonts/min-height-thin-rules-advised ()
  (should (advice-member-p #'+my/fonts-raise-doc-a 'lsp-ui-doc--handle-hr-lines))
  (should (advice-member-p #'+my/fonts-raise-imenu-a 'lsp-ui-imenu--refresh-content))
  (should (advice-member-p #'+my/fonts-raise-diagnostics-a 'lsp-ui-flycheck-list--update)))
