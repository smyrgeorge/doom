;;; tests/unit/test-markdown-pdf.el -*- lexical-binding: t; -*-
;; config/markdown/pdf.el: a Markdown file exported to PDF (SPC m e), as its
;; preview shows it: where it goes (beside the file, C-u asked, asked before
;; replacing one), the page printed (light, its print CSS, titled as the
;; file), the job handed to the printing script, the background process
;; (opened once written, a failure or a timeout said, an older PDF kept, the
;; temporary files deleted), what it needs. Node is a stand-in (a shell
;; script writing a PDF, failing or hanging as FAKE_NODE says); pandoc's
;; fragment is faked; Chrome never runs (the e2e test prints a real one).

(require 'markdown-mode)
(+test-load "config/emacs" "config/webkit" "config/markdown")

(defconst +test-mdpdf--node
  "#!/bin/sh
# The stand-in node: node SCRIPT JOB.json (see test-markdown-pdf.el).
job=\"$2\"
[ -n \"$FAKE_NODE_JOB\" ] && cp \"$job\" \"$FAKE_NODE_JOB\"
html=$(sed -n 's/.*\"html\":\"\\([^\"]*\\)\".*/\\1/p' \"$job\")
[ -n \"$FAKE_NODE_PAGE\" ] && cp \"$html\" \"$FAKE_NODE_PAGE\"
case \"$FAKE_NODE\" in
  fail) echo 'Error: Chrome could not start' >&2; exit 1 ;;
  hang) sleep 30 ;;
esac
pdf=$(sed -n 's/.*\"pdf\":\"\\([^\"]*\\)\".*/\\1/p' \"$job\")
printf '%%PDF-1.4 fake\\n' > \"$pdf\"
"
  "The stand-in node (see above).")

(defvar +test-mdpdf--opened nil "The files `find-file-other-window' was asked for.")

(defmacro +test-mdpdf (&rest body)
  "BODY with the stand-in node and pandoc first on the path, mermaid-cli said
to be there, pandoc's fragment faked, files opened recorded, temp files in
the test's folder; from one window, and again after."
  (declare (indent 0))
  `(let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "mdpdf-") t)))
          (bin (expand-file-name "bin" dir))
          (temporary-file-directory (file-name-as-directory (expand-file-name "tmp" dir)))
          (+test-mdpdf--opened nil)
          (+my/markdown-pdf-timeout 20)
          (+my/markdown-pdf-look 'light)
          (+my/markdown-preview-look nil)
          (+my/markdown-preview-notice nil)
          (process-environment (copy-sequence process-environment)))
     (make-directory bin t)
     (make-directory temporary-file-directory t)
     (dolist (tool '("node" "pandoc"))
       (let ((file (expand-file-name tool bin)))
         (with-temp-file file (insert (if (equal tool "node") +test-mdpdf--node "#!/bin/sh\n")))
         (set-file-modes file #o755)))
     (let ((exec-path (cons bin exec-path)))
       (setenv "PATH" (concat bin path-separator (getenv "PATH")))
       (setenv "FAKE_NODE_JOB" (expand-file-name "job.json" dir))
       (setenv "FAKE_NODE_PAGE" (expand-file-name "page.html" dir))
       (cl-letf (((symbol-function '+md-pdf--puppeteer-from) (lambda () "/fake/mermaid-cli/package.json"))
                 ((symbol-function '+md-preview--fragment)
                  (lambda () (format "<p>%s</p>" (buffer-substring-no-properties (point-min) (point-max)))))
                 ((symbol-function 'find-file-other-window) (lambda (file &rest _) (push file +test-mdpdf--opened))))
         (+test-with-reset
           ,@body)))))

(defun +test-mdpdf--file (name content)
  "A Markdown file NAME with CONTENT, visited in markdown-mode; its buffer."
  (let ((buffer (find-file-noselect (+test-file (concat "mdpdf/" name) content))))
    (switch-to-buffer buffer)
    (markdown-mode)
    buffer))

(defun +test-mdpdf--wait (process)
  "PROCESS ended, its sentinel run."
  (with-timeout (10 (error "The export didn't end"))
    (while (process-live-p process)
      (accept-process-output process 0.05)))
  (accept-process-output nil 0.05))

(defun +test-mdpdf--job (dir)
  "The job the stand-in node was given, as an alist."
  (json-parse-string (with-temp-buffer
                       (insert-file-contents (expand-file-name "job.json" dir))
                       (buffer-string))
                     :object-type 'alist))

(defun +test-mdpdf--text (file)
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

;; ====== EXPORTED ======

(ert-deftest markdown-pdf/beside-the-file-then-opened ()
  "SPC m e: FILE.pdf beside the file, written in the background, then opened
\(said); a file's usual mode, not a temporary file's; the temporary files
gone; the buffer exporting no more."
  (+test-mdpdf
    (let ((md (+test-mdpdf--file "doc.md" "# Doc\n")))
      (+test-clear-messages)
      (let ((process (with-current-buffer md (call-interactively #'+my/markdown-export-pdf)))
            (pdf (concat (file-name-sans-extension (buffer-file-name md)) ".pdf")))
        (should (processp process))
        (should (+md-pdf--exporting-p md))
        (should (= (+test-messages "Exporting doc.md to .*doc\\.pdf\\.\\.\\.") 1))
        (+test-mdpdf--wait process)
        (should (file-exists-p pdf))
        (should (string-prefix-p "%PDF" (+test-mdpdf--text pdf)))
        (should (= (file-modes pdf) (logand #o666 (default-file-modes))))
        (should (equal +test-mdpdf--opened (list pdf)))
        (should (= (+test-messages "Exported to .*doc\\.pdf") 1))
        (should-not (+md-pdf--exporting-p md))
        (should-not (buffer-local-value '+md-pdf--process md))
        (let ((job (+test-mdpdf--job dir)))
          (dolist (key '(html pdf))
            (should-not (file-exists-p (alist-get key job)))))
        (should-not (get-buffer " *md-pdf*"))))))

(ert-deftest markdown-pdf/the-job ()
  "What the printing script is given: the page (to print: light, its print
CSS, saying once it's ready, titled as the file), A4, the margins, page
numbers in the footer, the timeout; Chrome's own (no launch options) where
mmdc has none."
  (+test-mdpdf
    (let ((md (+test-mdpdf--file "job.md" "# Job\n")))
      (cl-letf (((symbol-function '+md-pdf--launch) #'ignore))
        (+test-mdpdf--wait (with-current-buffer md (+my/markdown-export-pdf))))
      (let* ((job (+test-mdpdf--job dir))
             ;; The page as the stand-in node got it (deleted once written).
             (page (+test-mdpdf--text (expand-file-name "page.html" dir))))
        (should (equal (alist-get 'from job) "/fake/mermaid-cli/package.json"))
        (should (equal (alist-get 'paper job) "A4"))
        (should (equal (alist-get 'margin job)
                       '((top . "16mm") (bottom . "18mm") (left . "15mm") (right . "15mm"))))
        (should (string-search "class=\"pageNumber\"" (alist-get 'footer job)))
        (should (string-search "class=\"totalPages\"" (alist-get 'footer job)))
        (should (eq (alist-get 'launch job) :null))
        (should (= (alist-get 'timeout job) 20000))
        (should (string-search "<title>job</title>" page))
        (should (string-search "content='light'" page))
        (should (string-search "html{background:#ffffff}" page))
        (should (string-search "@media print" page))
        (should (string-search "window.mdPdfReady" page))
        (should (string-search "<p># Job\n</p>" page))))))

(ert-deftest markdown-pdf/its-look ()
  "Light by default whatever the preview's; dark; or the preview's."
  (+test-mdpdf
    (let ((md (+test-mdpdf--file "look.md" "# Look\n")))
      (with-current-buffer md
        (let ((+my/markdown-preview-look 'dark))
          (should (string-search "content='light'" (+md-pdf--page)))
          (let ((+my/markdown-pdf-look 'preview))
            (should (string-search "content='dark'" (+md-pdf--page)))))
        (let ((+my/markdown-pdf-look 'dark))
          (should (string-search "content='dark'" (+md-pdf--page))))))))

(ert-deftest markdown-pdf/asks-before-replacing ()
  "A PDF there already: asked; no, nothing written (said); yes, replaced."
  (+test-mdpdf
    (let* ((md (+test-mdpdf--file "again.md" "# Again\n"))
           (pdf (concat (file-name-sans-extension (buffer-file-name md)) ".pdf"))
           (asked nil))
      (with-temp-file pdf (insert "old"))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (prompt) (push prompt asked) nil)))
        (should (equal (cadr (should-error (with-current-buffer md (+my/markdown-export-pdf)) :type 'user-error))
                       "Not exported")))
      (should (string-match-p "again\\.pdf exists; replace it\\? " (car asked)))
      (should (equal (+test-mdpdf--text pdf) "old"))
      (should-not (buffer-local-value '+md-pdf--process md))
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) t)))
        (+test-mdpdf--wait (with-current-buffer md (+my/markdown-export-pdf))))
      (should (string-prefix-p "%PDF" (+test-mdpdf--text pdf))))))

(ert-deftest markdown-pdf/c-u-asks-where ()
  "C-u SPC m e: asked where (a folder: FILE.pdf in it; a name without an
extension: .pdf added); a buffer without a file: asked too."
  (+test-mdpdf
    (let* ((md (+test-mdpdf--file "where.md" "# Where\n"))
           (out (file-name-as-directory (expand-file-name "out" dir)))
           (answers (list out (expand-file-name "named" dir))))
      (make-directory out t)
      (cl-letf (((symbol-function 'read-file-name) (lambda (&rest _) (pop answers))))
        (+test-mdpdf--wait (with-current-buffer md (+my/markdown-export-pdf '(4))))
        (should (file-exists-p (expand-file-name "where.pdf" out)))
        (+test-mdpdf--wait (with-current-buffer md (+my/markdown-export-pdf '(4))))
        (should (file-exists-p (expand-file-name "named.pdf" dir)))
        (let ((asked nil))
          (cl-letf (((symbol-function 'read-file-name)
                     (lambda (prompt &rest _) (setq asked prompt) (expand-file-name "scratch.pdf" dir))))
            (with-current-buffer (+test-buffer "scratch.md" "# Scratch\n" #'markdown-mode)
              (+test-mdpdf--wait (+my/markdown-export-pdf))))
          (should (equal asked "Export to PDF: "))
          (should (file-exists-p (expand-file-name "scratch.pdf" dir))))))))

(ert-deftest markdown-pdf/from-its-preview ()
  "e in the preview (the toolbar's Export PDF): its Markdown file's PDF."
  (+test-mdpdf
    (let ((md (+test-mdpdf--file "preview.md" "# Preview\n")))
      (with-temp-buffer
        (setq major-mode '+md-preview-page-mode)
        (setq-local +md-preview--source md)
        (should (eq (+md-pdf--source) md))
        (+test-mdpdf--wait (+my/markdown-export-pdf)))
      (should (file-exists-p (concat (file-name-sans-extension (buffer-file-name md)) ".pdf")))
      ;; Its file gone: said.
      (with-temp-buffer
        (setq major-mode '+md-preview-page-mode)
        (should-error (+md-pdf--source) :type 'user-error)))))

(ert-deftest markdown-pdf/one-at-a-time ()
  "Exporting already: said, not started again."
  (+test-mdpdf
    (setenv "FAKE_NODE" "hang")
    (let* ((md (+test-mdpdf--file "busy.md" "# Busy\n"))
           (process (with-current-buffer md (+my/markdown-export-pdf))))
      (unwind-protect
          (should (string-match-p "busy\\.md is being exported already"
                                  (cadr (should-error (with-current-buffer md (+my/markdown-export-pdf))
                                                      :type 'user-error))))
        (delete-process process)
        (+test-mdpdf--wait process)))))

;; ====== NOT EXPORTED ======

(ert-deftest markdown-pdf/failed-said-an-older-one-kept ()
  "The script failed: its message said; an older PDF as it was; the
temporary files gone; nothing opened."
  (+test-mdpdf
    (setenv "FAKE_NODE" "fail")
    (let* ((md (+test-mdpdf--file "fail.md" "# Fail\n"))
           (pdf (concat (file-name-sans-extension (buffer-file-name md)) ".pdf")))
      (with-temp-file pdf (insert "old"))
      (+test-clear-messages)
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) t)))
        (+test-mdpdf--wait (with-current-buffer md (+my/markdown-export-pdf))))
      (should (= (+test-messages "PDF export failed: Error: Chrome could not start") 1))
      (should (equal (+test-mdpdf--text pdf) "old"))
      (should-not +test-mdpdf--opened)
      (let ((job (+test-mdpdf--job dir)))
        (should-not (file-exists-p (alist-get 'html job)))
        (should-not (file-exists-p (alist-get 'pdf job))))
      (should-not (+md-pdf--exporting-p md)))))

(ert-deftest markdown-pdf/stopped-after-its-timeout ()
  "Not done after `+my/markdown-pdf-timeout': stopped, said."
  (+test-mdpdf
    (setenv "FAKE_NODE" "hang")
    (let ((md (+test-mdpdf--file "slow.md" "# Slow\n"))
          (+my/markdown-pdf-timeout 0.3))
      (+test-clear-messages)
      (let ((process (with-current-buffer md (+my/markdown-export-pdf))))
        (with-timeout (5 (error "Not stopped"))
          (while (process-live-p process) (accept-process-output nil 0.05)))
        (accept-process-output nil 0.05))
      (should (= (+test-messages "PDF export stopped: not done after") 1))
      (should-not (file-exists-p (concat (file-name-sans-extension (buffer-file-name md)) ".pdf")))
      (should-not (+md-pdf--exporting-p md)))))

(ert-deftest markdown-pdf/what-it-needs ()
  "Without pandoc, Node.js or mermaid-cli: said, nothing started."
  (+test-mdpdf
    (let ((md (+test-mdpdf--file "needs.md" "# Needs\n"))
          (executable-find (symbol-function 'executable-find)))
      (pcase-dolist (`(,missing . ,said) '(("pandoc" . "needs pandoc")
                                           ("node" . "needs Node.js")))
        (cl-letf (((symbol-function 'executable-find)
                   (lambda (name &rest args) (unless (equal name missing) (apply executable-find name args)))))
          (should (string-search said (cadr (should-error (with-current-buffer md (+my/markdown-export-pdf))
                                                          :type 'user-error))))))
      (cl-letf (((symbol-function '+md-pdf--puppeteer-from) #'ignore))
        (should (string-search "npm install -g @mermaid-js/mermaid-cli"
                               (cadr (should-error (with-current-buffer md (+my/markdown-export-pdf))
                                                   :type 'user-error)))))
      (should-not (buffer-local-value '+md-pdf--process md)))))

;; ====== CHROME ======

(ert-deftest markdown-pdf/puppeteer-from-mmdc ()
  "mermaid-cli's package.json found from mmdc (a link to its src/cli.js)."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "mdpdf-mmdc-") t)))
         (package (expand-file-name "lib/mermaid-cli/" dir))
         (bin (expand-file-name "bin/" dir)))
    (make-directory (expand-file-name "src" package) t)
    (make-directory bin t)
    (with-temp-file (expand-file-name "package.json" package) (insert "{}"))
    (with-temp-file (expand-file-name "src/cli.js" package) (insert "#!/usr/bin/env node\n"))
    (set-file-modes (expand-file-name "src/cli.js" package) #o755)
    (make-symbolic-link (expand-file-name "src/cli.js" package) (expand-file-name "mmdc" bin))
    (let ((exec-path (list bin))
          (+my/mermaid-mmdc "mmdc"))
      (should (equal (+md-pdf--puppeteer-from)
                     (expand-file-name "package.json" (file-truename package)))))
    (let ((exec-path nil))
      (should-not (+md-pdf--puppeteer-from)))))

(ert-deftest markdown-pdf/chrome-as-mmdc-runs-it ()
  "Another Chrome (mmdc's, on Linux ARM: chromium): its path; as root: no
sandbox; else nothing (puppeteer's own)."
  (cl-letf (((symbol-function '+my/mermaid--chrome) (lambda () "/usr/bin/chromium"))
            ((symbol-function 'user-uid) (lambda () 0)))
    (should (equal (+md-pdf--launch) '((executablePath . "/usr/bin/chromium") (args . ["--no-sandbox"])))))
  (cl-letf (((symbol-function '+my/mermaid--chrome) #'ignore)
            ((symbol-function 'user-uid) (lambda () 501)))
    (should-not (+md-pdf--launch))))

(ert-deftest markdown-pdf/keys ()
  (should (eq (lookup-key +md-preview-page-mode-map [normal-state ?e]) #'+my/markdown-export-pdf))
  (should (eq (lookup-key +md-preview-page-mode-map [normal-state ?d]) #'+my/markdown-preview-toggle-look)))
