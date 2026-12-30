;;; tests/linux/grammars.el -*- lexical-binding: t; -*-
;; The Tree-sitter grammars the tests need, built into the folder given
;; (tests/linux/Dockerfile): Doom's data folder, mounted, has the Mac's, which
;; Linux can't load. Each at the commit its mode in this Emacs asks for;
;; Kotlin's mode is a package, its commit is here (tag 0.3.8).
;;
;;   emacs --batch -Q -l tests/linux/grammars.el FOLDER

(require 'treesit)

(dolist (mode '(python json-ts-mode markdown-ts-mode dockerfile-ts-mode yaml-ts-mode))
  (require mode))
(add-to-list 'treesit-language-source-alist
             '(kotlin "https://github.com/fwcd/tree-sitter-kotlin"
                      :commit "e1a2d5ad1f61f5740677183cd4125bb071cd2f30"))

(let ((folder (pop command-line-args-left)))
  (dolist (grammar '(python json markdown markdown-inline dockerfile yaml kotlin))
    (treesit-install-language-grammar grammar folder)
    ;; Built, but for a newer Tree-sitter: said here, not as tests skipped.
    (let* ((treesit-extra-load-path (list folder))
           (answer (treesit-language-available-p grammar t)))
      (unless (car answer)
        (error "The %s grammar doesn't load: %S" grammar (cdr answer))))))
