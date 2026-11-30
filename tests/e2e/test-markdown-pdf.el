;;; tests/e2e/test-markdown-pdf.el -*- lexical-binding: t; -*-
;; config/markdown/pdf.el for real: a Markdown file with a Mermaid diagram,
;; code, a table and math exported to PDF (SPC m e) by mermaid-cli's
;; puppeteer and its headless Chrome, with pandoc: written beside the file,
;; its diagram drawn, page numbers, an outline from its headings, tagged.
;; Skipped without pandoc, Node.js or mermaid-cli; its text read with
;; pdftotext and pdfinfo (poppler) where they are.

(require 'markdown-mode)
;; The page's stylesheets (Doom's markdown module sets GitHub's).
(setq markdown-css-paths '("https://cdn.jsdelivr.net/npm/github-markdown-css/github-markdown.min.css"
                           "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/styles/github.min.css"))
(+test-load "config/emacs" "config/banner" "config/webkit" "config/markdown" "config/mermaid")

;; mermaid.js: Doom's, copied into the temp data folder (else jsdelivr's).
(defvar +test-mdpdf--js (+test-mermaid-js-dir))

(defconst +test-mdpdf--doc
  "# Fruit shop

A small shop's tools: its **inventory** and the *prices*.

## The week

```mermaid
flowchart TD
    A[Monday delivery] --> B{In stock?}
    B -->|yes| C[Shelves]
    B -->|no| D[Order]
```

## The code

```python
for line in weekly(\"2026-W45\"):
    print(line)
```

| Fruit | Price |
|---|---:|
| Apples | 2.40 |

$$E = mc^2$$
"
  "The exported file.")

(defun +test-mdpdf--program (name)
  (executable-find name))

(ert-deftest e2e-markdown-pdf/a-file-with-a-diagram ()
  "SPC m e: FILE.pdf beside the file, in the background, its diagram drawn
\(its labels in the text), its code and table, page numbers, an outline,
tagged; opened once written."
  (unless (and (executable-find "pandoc") (executable-find "node") (+md-pdf--puppeteer-from))
    (ert-skip "No pandoc, Node.js or mermaid-cli"))
  (+test-with-reset
    (let* ((file (+test-file "mdpdf/shop.md" +test-mdpdf--doc))
           (pdf (concat (file-name-sans-extension file) ".pdf"))
           (opened nil))
      (when (file-exists-p pdf) (delete-file pdf))
      (find-file file)
      (markdown-mode)
      (cl-letf (((symbol-function 'find-file-other-window) (lambda (f &rest _) (push f opened))))
        (let ((process (+my/markdown-export-pdf)))
          (should (process-live-p process))
          ;; Emacs not waiting: back at once.
          (should (+md-pdf--exporting-p))
          (should (+test-wait-for (lambda () (not (process-live-p process))) 90))
          (should (+test-wait-for (lambda () (file-exists-p pdf)) 5))))
      (should (equal opened (list pdf)))
      (should (string-prefix-p "%PDF" (with-temp-buffer
                                        (set-buffer-multibyte nil)
                                        (insert-file-contents-literally pdf nil 0 8)
                                        (buffer-string))))
      (let ((bytes (with-temp-buffer
                     (set-buffer-multibyte nil)
                     (insert-file-contents-literally pdf)
                     (buffer-string))))
        ;; The outline, from the headings.
        (should (string-search "/Outlines" bytes)))
      (when (+test-mdpdf--program "pdftotext")
        (let ((text (with-temp-buffer
                      (call-process "pdftotext" nil t nil "-layout" pdf "-")
                      (buffer-string))))
          (should (string-search "Fruit shop" text))
          ;; The diagram drawn: its labels are text, not its source.
          (should (string-search "Monday delivery" text))
          (should (string-search "In stock?" text))
          (should-not (string-search "flowchart TD" text))
          (should (string-search "print(line)" text))
          (should (string-search "Apples" text))
          ;; Page numbers.
          (should (string-match-p "1 */ *[0-9]" text))))
      (when (+test-mdpdf--program "pdfinfo")
        (let ((info (with-temp-buffer
                      (call-process "pdfinfo" nil t nil pdf)
                      (buffer-string))))
          (should (string-match-p "^Title: +shop$" info))
          (should (string-match-p "^Tagged: +yes$" info))
          ;; A4.
          (should (string-match-p "^Page size: +595\\.[0-9]* x 841\\.[0-9]* pts (A4)" info)))))))
