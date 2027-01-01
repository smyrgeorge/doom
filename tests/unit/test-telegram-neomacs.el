;;; tests/unit/test-telegram-neomacs.el -*- lexical-binding: t; -*-
;; config/telegram/neomacs.el (docs/neomacs.md), loaded here as in neomacs, on
;; the stand-in Telegram (tests/helper-telegram.el): the initials in an avatar
;; in the default font's family, drawn by telega's own function.

(let ((+my/neomacs-p nil))
  (+test-load "config/telegram"))
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(declare-function telega-avatar--create-image "telega-media")

(defvar +test-telegram-neomacs--in-emacs (advice--p (advice--symbol-function 'telega-avatar--create-image))
  "Whether the config changes telega's avatars in Emacs.")

(+test-load "config/telegram/neomacs")

(defun +test-telegram-neomacs--avatar (&rest args)
  "The SVG of Alice's avatar, who has no picture, as text; ARGS as
`telega-avatar--create-image' has them after its file."
  (plist-get (cdr (apply #'telega-avatar--create-image (telega-chat-get 101) nil args)) :data))

(defmacro +test-telegram-neomacs--with-family (family &rest body)
  "BODY with telega started, the default font's family FAMILY."
  (declare (indent 1))
  `(+test-telegram-with
     (+test-telega-start)
     (let ((attribute (symbol-function 'face-attribute)))
       (cl-letf (((symbol-function 'face-attribute)
                  (lambda (face name &rest rest)
                    (if (and (eq face 'default) (eq name :family))
                        ,family
                      (apply attribute face name rest)))))
         ,@body))))

(ert-deftest telegram-neomacs/initials-in-the-default-font ()
  "An avatar of any height: its initials in the default font's family, the
rest of it as telega draws it."
  (should-not +test-telegram-neomacs--in-emacs)
  (+test-telegram-neomacs--with-family "JetBrains Mono"
    (dolist (height '(nil 1 2 3))
      (let ((ours (+test-telegram-neomacs--avatar height))
            (telega-s (unwind-protect
                          (progn (advice-remove 'telega-avatar--create-image #'+my/neomacs-telegram-avatar-args)
                                 (+test-telegram-neomacs--avatar height))
                        (advice-add 'telega-avatar--create-image :filter-args #'+my/neomacs-telegram-avatar-args))))
        (should (string-match-p "<text[^>]* font-family=\"JetBrains Mono\"[^>]*> *A" ours))
        (should (string-search "font-family=\"monospace\"" telega-s))
        (should (equal ours (string-replace "\"monospace\"" "\"JetBrains Mono\"" telega-s)))))))

(ert-deftest telegram-neomacs/what-draws-on-an-avatar-still-does ()
  "telega's own function for the drawn avatar (a patron's, a speaker's
outline): called once, with its circle."
  (+test-telegram-neomacs--with-family "JetBrains Mono"
    (let (calls)
      (+test-telegram-neomacs--avatar 2 (lambda (svg circle) (push (list (car svg) (length circle)) calls)))
      (should (equal calls '((svg 3)))))))

(ert-deftest telegram-neomacs/no-family-left-as-it-is ()
  "A default face with no family: telega's own."
  (+test-telegram-neomacs--with-family 'unspecified
    (should (string-search "font-family=\"monospace\"" (+test-telegram-neomacs--avatar)))))
