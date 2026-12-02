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
