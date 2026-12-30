;;; tests/assets.el -*- lexical-binding: t; -*-
;; PDF.js, Excalidraw and mermaid.js downloaded into Doom's data folder
;; (.local/etc), each file's SHA-256 checked, as opening a PDF, a drawing or a
;; Mermaid preview does: the tests that need them (they copy them from there)
;; run instead of skipping. The unit tests need PDF.js alone; the others are
;; downloaded with E2E_TESTS=1, for the end-to-end tests, disabled without it
;; (tests/run.sh).
;; GitHub Actions runs it before the tests (.github/workflows/tests.yml); by
;; hand:
;;
;;   E2E_TESTS=1 emacs --batch -l tests/helper.el -l tests/assets.el
;;
;; DOOM_EMACS_DIR (default ~/.config/emacs) is Doom's folder.

(+test-load "config/emacs" "config/banner" "config/editor" "config/webkit"
            "config/pdf" "config/excalidraw" "config/mermaid")

(let ((etc (expand-file-name ".local/etc/" +test-doom-emacs-dir)))
  (let ((+my/pdf-js-dir (expand-file-name (concat "pdfjs-" +my/pdf-js-version "/") etc)))
    (unless (+my/pdf-js-installed-p)
      (+my/pdf-js-install))
    (princ (format "PDF.js %s: %s\n" +my/pdf-js-version +my/pdf-js-dir)))
  (when (equal (getenv "E2E_TESTS") "1")
    (let ((+my/excalidraw-dir (expand-file-name (concat "excalidraw-" +my/excalidraw-version "/") etc)))
      (unless (+my/excalidraw-installed-p)
        (+my/excalidraw-install))
      (princ (format "Excalidraw %s: %s\n" +my/excalidraw-version +my/excalidraw-dir)))
    (let ((+my/mermaid-js-dir (expand-file-name (concat "mermaid-" +my/mermaid-js-version "/") etc)))
      (unless (+my/mermaid-js-installed-p)
        (+my/mermaid-js-install))
      (princ (format "mermaid.js %s: %s\n" +my/mermaid-js-version +my/mermaid-js-dir)))))
