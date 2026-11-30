;;; $DOOMDIR/config/markdown/pdf.el -*- lexical-binding: t; -*-
;; A Markdown file exported to PDF, as its preview shows it. Loaded from
;; config/markdown.el.

;; EXPORT TO PDF (see config/markdown.el)
;; The page the preview shows (markdown/page.el), to print: GitHub's look, in
;; `+my/markdown-pdf-look', its diagrams drawn as it loads. Printed by
;; markdown/pdf.mjs with mermaid-cli's puppeteer and its headless Chrome (what
;; draws Mermaid files: nothing else to install), in a process of its own:
;; Emacs never waits. Written to a temporary file first, then moved where it
;; goes: a failed export leaves an older PDF as it was.

(defconst +md-pdf--script
  (expand-file-name "pdf.mjs" (file-name-directory (or load-file-name buffer-file-name)))
  "The script printing a page to a PDF (see above).")

(defconst +md-pdf--footer
  "<div style=\"width:100%;font:9px -apple-system,'Segoe UI',Helvetica,Arial,sans-serif;color:#8b949e;text-align:center\"><span class=\"pageNumber\"></span> / <span class=\"totalPages\"></span></div>"
  "The footer of each page: its number, of how many.")

(defconst +md-pdf--margin
  '((top . "16mm") (bottom . "18mm") (left . "15mm") (right . "15mm"))
  "The pages' margins (the footer in the bottom one).")

(defvar-local +md-pdf--process nil
  "In a Markdown buffer: its PDF being written, a process.")

(defun +md-pdf--source ()
  "The Markdown buffer to export: this one, or the preview's."
  (let ((buffer (if (derived-mode-p '+md-preview-page-mode) +md-preview--source (current-buffer))))
    (unless (buffer-live-p buffer)
      (user-error "Its Markdown buffer is gone"))
    buffer))

(defun +md-pdf--exporting-p (&optional buffer)
  "Non-nil while BUFFER's (this Markdown buffer's) PDF is being written."
  (process-live-p (buffer-local-value '+md-pdf--process (or buffer (current-buffer)))))

(defun +md-pdf--puppeteer-from ()
  "mermaid-cli's package.json, whose puppeteer prints (see above); nil
without mermaid-cli."
  (when-let* ((mmdc (executable-find (if (boundp '+my/mermaid-mmdc) +my/mermaid-mmdc "mmdc")))
              (root (locate-dominating-file (file-truename mmdc) "package.json")))
    (expand-file-name "package.json" root)))

(defun +md-pdf--launch ()
  "Puppeteer's launch options where mmdc has some (`+my/mermaid--chrome':
another Chrome; as root, no sandbox), an alist; nil else."
  (append (when-let* ((chrome (and (fboundp '+my/mermaid--chrome) (+my/mermaid--chrome))))
            (list (cons 'executablePath chrome)))
          (when (zerop (user-uid))
            (list (cons 'args ["--no-sandbox"])))))

(defun +md-pdf--check ()
  "Say what exporting needs and isn't there: pandoc, Node.js, mermaid-cli.
Its package.json (`+md-pdf--puppeteer-from') if all are."
  (cond ((not (executable-find "pandoc"))
         (user-error "Exporting a PDF needs pandoc (scripts/tools.sh installs it)"))
        ((not (executable-find "node"))
         (user-error "Exporting a PDF needs Node.js (scripts/tools.sh installs it)"))
        ((+md-pdf--puppeteer-from))
        (t (user-error "Exporting a PDF needs mermaid-cli's headless Chrome: npm install -g @mermaid-js/mermaid-cli (scripts/tools.sh)"))))

(defun +md-pdf--file (ask)
  "Where this buffer's PDF goes: beside its file, FILE.pdf; ASK (C-u), or
not a file's, asked (a folder: the default name in it). One there already:
asked before it's replaced."
  (let* ((default (concat (file-name-sans-extension
                           (or buffer-file-name (expand-file-name (buffer-name) default-directory)))
                          ".pdf"))
         (file (if (or ask (not buffer-file-name))
                   (read-file-name "Export to PDF: " (file-name-directory default) nil nil
                                   (file-name-nondirectory default))
                 default)))
    (setq file (expand-file-name file))
    (when (or (file-directory-p file) (directory-name-p file))
      (setq file (expand-file-name (file-name-nondirectory default) file)))
    (unless (file-name-extension file)
      (setq file (concat file ".pdf")))
    (when (and (file-exists-p file)
               (not (y-or-n-p (format "%s exists; replace it? " (abbreviate-file-name file)))))
      (user-error "Not exported"))
    file))

(defun +md-pdf--page ()
  "This Markdown buffer's page, to print (see above)."
  (let ((+my/markdown-preview-look (if (eq +my/markdown-pdf-look 'preview)
                                       +my/markdown-preview-look
                                     +my/markdown-pdf-look)))
    (+md-preview--page (+md-preview--fragment) 'pdf)))

(defun +my/markdown-export-pdf (&optional ask)
  "SPC m e (e in the preview, its toolbar's Export PDF): this Markdown file
as a PDF, as its preview shows it, beside it (FILE.pdf; C-u: asked where),
in the background; opened once written (see EXPORT TO PDF in
config/markdown.el)."
  (interactive "P")
  (with-current-buffer (+md-pdf--source)
    (when (+md-pdf--exporting-p)
      (user-error "%s is being exported already" (buffer-name)))
    (let* ((from (+md-pdf--check))
           (pdf (+md-pdf--file ask)))
      (+md-pdf--start pdf from))))

(defun +md-pdf--start (pdf from)
  "Write this Markdown buffer's PDF to PDF, in a process, mermaid-cli's
package.json FROM (see above)."
  (let* ((source (current-buffer))
         (html (make-temp-file "md-pdf-" nil ".html"))
         (part (make-temp-file "md-pdf-" nil ".pdf"))
         (job (make-temp-file "md-pdf-" nil ".json"))
         (output (generate-new-buffer " *md-pdf*")))
    (let ((coding-system-for-write 'utf-8-unix))
      (write-region (+md-pdf--page) nil html nil 'silent)
      (write-region (json-serialize
                     `((html . ,html) (pdf . ,part) (from . ,from)
                       (paper . ,+my/markdown-pdf-paper)
                       (margin . ,+md-pdf--margin)
                       (footer . ,+md-pdf--footer)
                       (launch . ,(or (+md-pdf--launch) :null))
                       (timeout . ,(* 1000 +my/markdown-pdf-timeout))
                       (wait . 15000)))
                    nil job nil 'silent))
    (let ((process (make-process
                    :name "md-pdf"
                    :buffer output
                    :command (list "node" +md-pdf--script job)
                    :connection-type 'pipe
                    :noquery t
                    :sentinel #'+md-pdf--sentinel)))
      (process-put process 'source source)
      (process-put process 'pdf pdf)
      (process-put process 'temp (list html part job))
      (process-put process 'timer (run-at-time +my/markdown-pdf-timeout nil #'+md-pdf--timeout process))
      (setq +md-pdf--process process)
      (force-mode-line-update t)
      (message "Exporting %s to %s..." (buffer-name) (abbreviate-file-name pdf))
      process)))

(defun +md-pdf--timeout (process)
  "PROCESS still printing after `+my/markdown-pdf-timeout': stopped, said."
  (when (process-live-p process)
    (process-put process 'timed-out t)
    (delete-process process)))

(defun +md-pdf--reason (process)
  "Why PROCESS failed: its last line of output, else its exit status."
  (let ((text (and (buffer-live-p (process-buffer process))
                   (with-current-buffer (process-buffer process)
                     (string-trim (buffer-string))))))
    (if (and text (not (string-empty-p text)))
        (car (last (split-string text "\n" t)))
      (format "exit %s" (process-exit-status process)))))

(defun +md-pdf--sentinel (process _event)
  "PROCESS ended: its PDF moved where it goes and opened, or why not said;
its temporary files deleted."
  (unless (process-live-p process)
    (let ((source (process-get process 'source))
          (pdf (process-get process 'pdf))
          (part (nth 1 (process-get process 'temp))))
      (when (timerp (process-get process 'timer))
        (cancel-timer (process-get process 'timer)))
      (unwind-protect
          (cond ((process-get process 'timed-out)
                 (message "PDF export stopped: not done after %d s" +my/markdown-pdf-timeout))
                ((and (eq (process-status process) 'exit) (zerop (process-exit-status process))
                      (file-exists-p part) (> (file-attribute-size (file-attributes part)) 0))
                 (make-directory (file-name-directory pdf) t)
                 (rename-file part pdf t)
                 ;; As any file written (a temporary file is its owner's only).
                 (set-file-modes pdf (logand #o666 (default-file-modes)))
                 (message "Exported to %s" (abbreviate-file-name pdf))
                 (+md-pdf--open pdf))
                (t (message "PDF export failed: %s" (+md-pdf--reason process))))
        (dolist (file (process-get process 'temp))
          (when (file-exists-p file) (delete-file file)))
        (when (buffer-live-p (process-buffer process))
          (kill-buffer (process-buffer process)))
        (when (buffer-live-p source)
          (with-current-buffer source
            (when (eq +md-pdf--process process)
              (setq +md-pdf--process nil))))
        (force-mode-line-update t)))))

(defun +md-pdf--open (pdf)
  "PDF, just written, opened in the PDF viewer (config/pdf.el); shown
already, it shows the new one by itself (a file changed on disk)."
  (let ((buffer (get-file-buffer pdf)))
    (unless (and buffer (get-buffer-window buffer t))
      (find-file-other-window pdf))))
