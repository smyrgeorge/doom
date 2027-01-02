;;; tests/unit/test-markdown.el -*- lexical-binding: t; -*-
;; config/markdown.el: the live Markdown preview in WebKit (on config/webkit.el):
;; pandoc's fragment (source lines kept), the page, its colours, updates as you
;; type, scrolling to the cursor's line, the preview's pane and mode (opened
;; beside the file, closed with it, its temp file deleted), links, the notice
;; offering it, marksman's false link warnings, keys.
;; Batch Emacs has no GUI: WebKit is faked (`+test-md--with-fakes') and the
;; live preview made to work (`+my/webkit-p' t) where a test needs it. pandoc
;; runs for real in the fragment's tests (skipped without it); elsewhere the
;; fragment is faked, as the Markdown's text. Notices (config/banner.el) are
;; recorded, links out go to `+test-browsed' (tests/helper.el).

(require 'xwidget)                      ; before faking its functions
(require 'json)
(require 'markdown-mode)
;; lsp-mode as Doom has it: built for plists, and Doom says so at startup.
(setenv "LSP_USE_PLISTS" "1")
(require 'lsp-mode)
(+test-load "config/emacs" "config/webkit" "config/markdown")

;; ====== FAKE WEBKIT ======

(cl-defstruct (+test-md--xw (:constructor +test-md--xw-new) (:copier nil))
  "A fake WebKit view."
  buffer props uri title killed)

;; macOS's light or dark setting (an NS Emacs's variable): let-bound below,
;; it must be special on Linux too, where Emacs doesn't define it.
(defvar ns-system-appearance)

(defvar +test-md--made nil "The fake views made, oldest first.")
(defvar +test-md--scripts nil "(XWIDGET SCRIPT CALLBACK) run, oldest first.")
(defvar +test-md--notices nil "(show ID TEXT ACTIONS BUFFER) or (close ID BUFFER), latest first.")

(defmacro +test-md--with-fakes (&rest body)
  "BODY with WebKit's functions faked, notices recorded."
  (declare (indent 0))
  `(let ((+test-md--made nil)
         (+test-md--scripts nil)
         (+test-md--notices nil))
     (cl-letf (((symbol-function 'make-xwidget)
                (lambda (_type _title _width _height &optional _arguments buffer _related)
                  (let ((xw (+test-md--xw-new :buffer buffer)))
                    (setq +test-md--made (append +test-md--made (list xw)))
                    xw)))
               ((symbol-function 'xwidget-put)
                (lambda (xw property value)
                  (setf (+test-md--xw-props xw) (plist-put (+test-md--xw-props xw) property value))
                  value))
               ((symbol-function 'xwidget-get)
                (lambda (xw property) (plist-get (+test-md--xw-props xw) property)))
               ((symbol-function 'xwidget-live-p) #'+test-md--xw-p)
               ((symbol-function 'kill-xwidget) (lambda (xw) (setf (+test-md--xw-killed xw) t)))
               ((symbol-function 'xwidget-buffer) #'+test-md--xw-buffer)
               ((symbol-function 'set-xwidget-buffer)
                (lambda (xw buffer) (setf (+test-md--xw-buffer xw) buffer)))
               ((symbol-function 'set-xwidget-query-on-exit-flag) #'ignore)
               ((symbol-function 'xwidget-webkit-goto-uri)
                (lambda (xw uri) (setf (+test-md--xw-uri xw) uri)))
               ((symbol-function 'xwidget-webkit-uri) #'+test-md--xw-uri)
               ((symbol-function 'xwidget-webkit-title) #'+test-md--xw-title)
               ((symbol-function 'xwidget-webkit-execute-script)
                (lambda (xw script &optional callback)
                  (setq +test-md--scripts (append +test-md--scripts (list (list xw script callback))))))
               ((symbol-function 'xwidget-webkit-adjust-size-to-window) #'ignore)
               ((symbol-function 'xwidget-window-inside-pixel-width) (lambda (_window) 700))
               ((symbol-function 'xwidget-window-inside-pixel-height) (lambda (_window) 500))
               ((symbol-function 'xwidget-webkit-stop-loading) #'ignore)
               ((symbol-function 'xwidget-webkit-goto-history) #'ignore)
               ((symbol-function 'xwidget-webkit-callback) #'ignore)
               ((symbol-function '+my/banner-show)
                (lambda (id text &rest args)
                  (push (list 'show id text (plist-get args :actions) (current-buffer)) +test-md--notices)))
               ((symbol-function '+my/banner-close)
                (lambda (&optional id) (push (list 'close id (current-buffer)) +test-md--notices)))
               ;; Shown: shown last, not closed since (in this buffer).
               ((symbol-function '+my/banner-shown-p)
                (lambda (id)
                  (let ((buffer (current-buffer)))
                    (eq 'show (car (seq-find (lambda (n) (and (eq (nth 1 n) id) (eq (car (last n)) buffer)))
                                             +test-md--notices)))))))
       ,@body)))

;; ====== TIMERS ======

(defun +test-md--timers (function)
  (seq-filter (lambda (timer) (eq (timer--function timer) function))
              (append timer-list timer-idle-list)))

(defun +test-md--fire (function)
  "Run the pending timers calling FUNCTION now, once; return how many."
  (let ((timers (+test-md--timers function)))
    (mapc #'cancel-timer timers)
    (dolist (timer timers)
      (apply (timer--function timer) (timer--args timer)))
    (length timers)))

(defun +test-md--cancel-timers ()
  (dolist (timer (append timer-list timer-idle-list))
    (let ((function (timer--function timer)))
      (when (and (symbolp function)
                 (string-match-p "\\`\\+\\(my/webkit\\|md-\\)" (symbol-name function)))
        (cancel-timer timer)))))

;; ====== A MARKDOWN FILE AND ITS PREVIEW ======

(defun +test-md--fragment ()
  "The fake pandoc: the buffer's text in a paragraph."
  (format "<p>%s</p>" (buffer-substring-no-properties (point-min) (point-max))))

(defmacro +test-md (&rest body)
  "BODY with WebKit faked, the live preview working (`+my/webkit-p' t, pandoc
faked), temp files in the test's folder, as from a command (new windows
would get focus: config/emacs/window.el); from one window on *scratch*, and
again after."
  (declare (indent 0))
  `(+test-md--with-fakes
     (let ((temporary-file-directory
            (file-name-as-directory (make-temp-file (expand-file-name "tmp" (+test-tmp-file "dirs/")) t)))
           (+my/webkit--watch-timer nil)
           (+my/webkit--tidy-timer nil)
           (+test-browsed nil)
           (+my/markdown-preview-notice t)
           (+my/focus-new-windows t)
           (this-command 'test))
       (cl-letf (((symbol-function '+my/webkit-p) (lambda () t))
                 ((symbol-function '+md-preview--fragment) #'+test-md--fragment))
         (unwind-protect
             (+test-with-reset
               (setq +test-md--made nil +test-md--scripts nil +test-md--notices nil)
               ,@body)
           (+test-md--cancel-timers))))))

(defun +test-md--file (name content)
  "A Markdown file NAME (in the temp folder) with CONTENT, visited in the
selected window, in markdown-mode; its buffer."
  (let ((buffer (find-file-noselect (+test-file (concat "md/" name) content))))
    (switch-to-buffer buffer)
    (unless (derived-mode-p 'markdown-mode) (markdown-mode))
    buffer))

(defun +test-md--redisplay ()
  "What redisplay would do: each window showing a WebKit page gets its view."
  (dolist (window (window-list nil 'nomini))
    (when (with-current-buffer (window-buffer window) (derived-mode-p '+my/webkit-mode))
      (+my/webkit--shown-h window)))
  (+test-md--fire #'+my/webkit--start))

(defun +test-md--open-preview (&optional buffer)
  "Turn BUFFER's (default: current) preview on, its views started; the preview's buffer."
  (with-current-buffer (or buffer (current-buffer))
    (+md-preview-mode 1)
    (+test-md--redisplay)
    +md-preview--buffer))

(defun +test-md--xws (preview)
  (with-current-buffer preview (+my/webkit-xwidgets)))

(defun +test-md--text (file)
  (with-temp-buffer (insert-file-contents file) (buffer-string)))

(defun +test-md--needs-pandoc ()
  (unless (executable-find "pandoc") (ert-skip "No pandoc")))

(defun +test-md--needs-new-pandoc ()
  "Skip unless pandoc is 3.8 or newer: older ones (Debian's, Ubuntu's) write
other markup (a paragraph's lines on a <div> around it, a task's box,
GitHub's alerts as quotes), which the preview shows as well."
  (+test-md--needs-pandoc)
  (let ((version (+md-preview--pandoc-version)))
    (unless (and version (version<= "3.8" version))
      (ert-skip (format "pandoc %s writes older markup" version)))))

;; ====== PANDOC ======

(defun +test-md--pandoc (markdown)
  "MARKDOWN's fragment, by pandoc (its input's temp file in the test's folder)."
  (let ((temporary-file-directory (+test-tmp-file "pandoc/")))
    (with-temp-buffer
      (insert markdown)
      (+md-preview--fragment))))

(ert-deftest markdown/github-alerts-in-github-s-markup ()
  "> [!NOTE] and the others: GitHub's markup (github-markdown-css styles it: a
coloured bar, the kind's icon and title), its source lines kept, its text
escaped; a plain quote stays one."
  (+test-md--needs-new-pandoc)
  (should (file-exists-p +md-preview--alerts-filter))
  (let ((html (+test-md--pandoc (concat "> [!CAUTION]\n> Salt & pepper.\n\n"
                                        "> [!NOTE]\n> n\n\n> [!TIP]\n> t\n\n"
                                        "> [!IMPORTANT]\n> i\n\n> [!WARNING]\n> w\n\n"
                                        "> Just a quote.\n"))))
    (should (string-match-p "<div class=\"markdown-alert markdown-alert-caution\" data-pos=\"1:1-" html))
    (dolist (kind '("note" "tip" "important" "warning"))
      (should (string-match-p (format "<div class=\"markdown-alert markdown-alert-%s\"" kind) html)))
    (should (string-match-p "<p class=\"markdown-alert-title\"><svg class=\"octicon[^\"]*\"[^>]*><path d=\"M[^\"]+\"></path></svg>Caution</p>" html))
    (with-temp-buffer
      (insert html)
      (should (= (how-many "class=\"markdown-alert-title\"" (point-min) (point-max)) 5)))
    ;; Its text, as any paragraph's (escaped).
    (should (string-match-p "Salt" html))
    (should (string-match-p "&amp;" html))
    (should-not (string-match-p "<div class=\"title\">" html))
    (should (string-match-p "<blockquote data-pos=" html))))

(ert-deftest markdown/fragment-tags-elements-with-their-source-lines ()
  (+test-md--needs-new-pandoc)
  (let ((html (+test-md--pandoc "# Title\n\nPara one\nstill para\n\n- item\n\n| a | b |\n|---|---|\n| 1 | 2 |\n")))
    (should (string-match-p "<h1 data-pos=\"1:1-[0-9:]+\" id=\"title\">" html))
    (should (string-match-p "<p data-pos=\"3:1-" html))
    (should (string-match-p "<ul data-pos=\"6:1-" html))
    (should (string-match-p "<table data-pos=\"" html))
    ;; Inline wrappers marked: the scroll script skips them.
    (should (string-match-p "data-wrapper=\"1\"" html))
    ;; A fragment, not a page.
    (should-not (string-match-p "<html\\|<body\\|<head" html))))

(ert-deftest markdown/fragment-of-the-buffer-as-it-is ()
  "Unsaved changes rendered: the buffer, not its file."
  (+test-md--needs-pandoc)
  (with-current-buffer (find-file-noselect (+test-file "md/unsaved.md" "# On disk\n"))
    (erase-buffer)
    (insert "# In the buffer\n")
    (let ((html (let ((temporary-file-directory (+test-tmp-file "pandoc/")))
                  (+md-preview--fragment))))
      (should (string-search "id=\"in-the-buffer\"" html))
      (should-not (string-search "disk" html)))
    (set-buffer-modified-p nil)
    (kill-buffer)))

(ert-deftest markdown/fragment-keeps-unicode ()
  (+test-md--needs-pandoc)
  (let ((html (+test-md--pandoc "# Héllo ü文 ✓\n\nΚαλημέρα\n")))
    (should (string-search ">Héllo</span>" html))
    (should (string-search ">ü文</span>" html))
    (should (string-search "Καλημέρα" html))))

(ert-deftest markdown/fragment-leaves-code-to-highlight-js ()
  (+test-md--needs-pandoc)
  (let ((html (+test-md--pandoc "```python\nprint(1)\n```\n")))
    (should (string-match-p "<pre class=\"python\" data-pos=\"1:1-[0-9:]+\"><code>print(1)</code></pre>" html))
    (should-not (string-search "sourceCode" html))))

(ert-deftest markdown/fragment-math-as-mathml ()
  "Math as MathML, its display said, as the page's style selects it
\(math[display=block]): among its attributes, in any order (pandoc 3.15
writes xmlns first)."
  (+test-md--needs-pandoc)
  (let ((html (+test-md--pandoc "Inline $x^2$ and\n\n$$\\int_0^1 x\\,dx$$\n")))
    (should (string-match-p "<math\\(?: [^>]*\\)? display=\"inline\"" html))
    (should (string-match-p "<math\\(?: [^>]*\\)? display=\"block\"" html))))

(ert-deftest markdown/fragment-is-gfm ()
  (+test-md--needs-pandoc)
  (let ((html (+test-md--pandoc "~~gone~~ https://example.com\n\n- [x] done\n")))
    (should (string-search "<del>" html))
    (should (string-search "<a href=\"https://example.com\"" html))
    (should (string-search "done" html))
    ;; A task, done (older pandoc: a checkbox).
    (let ((version (+md-preview--pandoc-version)))
      (when (version<= "3.8" version)
        (should (string-search "<li>☒ " html))))))

(ert-deftest markdown/pandoc-arguments-by-version ()
  "No highlighting of pandoc's own, math as MathML: the arguments each pandoc
takes."
  (dolist (case '(("3.13" "--syntax-highlighting=none") ("3.8" "--syntax-highlighting=none")
                  ("3.1.11.1" "--no-highlight" "--mathml") ("2.17.1.1" "--no-highlight" "--mathml")
                  (nil "--no-highlight" "--mathml")))
    (let ((+md-preview--pandoc-args nil))
      (cl-letf (((symbol-function '+md-preview--pandoc-version) (lambda () (car case))))
        (should (equal (+md-preview--version-args) (cdr case)))
        ;; Asked once.
        (cl-letf (((symbol-function '+md-preview--pandoc-version) (lambda () (error "Asked again"))))
          (should (equal (+md-preview--version-args) (cdr case))))))))

(ert-deftest markdown/pandoc-version-read ()
  (+test-md--needs-pandoc)
  (should (string-match-p "\\`[0-9]+\\.[0-9.]+\\'" (+md-preview--pandoc-version))))

(ert-deftest markdown/fragment-of-nothing ()
  (+test-md--needs-pandoc)
  (should (string-blank-p (+test-md--pandoc ""))))

;; ====== THE PAGE ======

(defmacro +test-md--with-theme (mode &rest body)
  "BODY with the theme MODE (`dark' or `light': the frame's background-mode)."
  (declare (indent 1))
  `(cl-letf* ((frame-parameter-fn (symbol-function 'frame-parameter))
              ((symbol-function 'frame-parameter)
               (lambda (frame parameter)
                 (if (eq parameter 'background-mode) ,mode (funcall frame-parameter-fn frame parameter)))))
     ,@body))

(ert-deftest markdown/page ()
  (+test-md--with-theme 'dark
  (with-temp-buffer
    (rename-buffer "notes.md" t)
    (setq buffer-file-name "/tmp/docs/notes.md")
    (let* ((markdown-css-paths '("https://cdn.example/github-markdown.css"
                                 "https://cdn.example/highlightjs/github.min.css"))
           (page (+md-preview--page "<p data-pos=\"1:1-2:1\">Hi</p>")))
      (should (string-prefix-p "<!doctype html><html><head><meta charset='utf-8'>" page))
      (should (string-suffix-p "</head><body class='markdown-body'><p data-pos=\"1:1-2:1\">Hi</p></body></html>" page))
      (dolist (part (list "<meta id='md-scheme' name='color-scheme' content='dark'>"
                          "<style id='md-background'>html{background:#0d1117}</style>"
                          (format "<title>Preview: %s</title>" (buffer-name))
                          ;; GitHub's stylesheets, dark as the theme is.
                          "<link id='md-css-1' rel='stylesheet' href='https://cdn.example/github-markdown-dark.css'>"
                          "<link id='md-css-2' rel='stylesheet' href='https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/styles/github-dark.min.css'>"
                          "body.markdown-body{box-sizing:border-box;max-width:none;width:100%;margin:0;"
                          ;; A formula scrolled in its box; a narrow pane's
                          ;; padding and lists.
                          "span:has(> math[display=block]),p:has(> math[display=block]){display:block;overflow-x:auto;}"
                          "@media (max-width:480px){body.markdown-body{padding:12px 10px;}"
                          "<script src='https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/highlight.min.js'></script>"
                          +md-preview--anchors-js
                          (concat "document.addEventListener('DOMContentLoaded',function(){"
                                  +md-preview--highlight-js "});")))
        (should (string-search part page)))
      ;; The light-only highlight.js theme of Doom's paths left out.
      (should-not (string-search "cdn.example/highlightjs" page))
      ;; Nothing follows the OS's setting.
      (should-not (string-search "prefers-color-scheme" page)))
    (setq buffer-file-name nil))))

(ert-deftest markdown/page-says-the-pointer-it-wants ()
  "The preview's page says in its title the pointer it wants (Emacs draws its
own: the I-beam over links too); the browser's page doesn't (it shows its
hand itself, and the title is its tab's). The preview's watch sets it: the
hand over a link, else the I-beam; nothing before the page has said."
  (with-temp-buffer
    (rename-buffer "notes.md" t)
    (should (string-search +md-preview--pointer-js (+md-preview--page "")))
    (should-not (string-search +md-preview--pointer-js (+md-preview--page "" t))))
  (let ((said nil) (shapes nil))
    (cl-letf (((symbol-function '+my/webkit-title-json)
               (lambda (_xwidget prefix) (should (equal prefix "mdp ")) said))
              ((symbol-function '+my/webkit-pointer)
               (lambda (window shape) (should (eq window 'w)) (push shape shapes))))
      (+md-preview--watch 'w 'xw)
      (should-not shapes)
      (dolist (cursor '("hand" "text" "other"))
        (setq said (list :cursor cursor))
        (+md-preview--watch 'w 'xw)))
    (should (equal (nreverse shapes) '(hand text text)))))

(ert-deftest markdown/page-says-a-link-clicked ()
  "A link out of the preview's page clicked: not followed by WebKit (a file's
hid the preview, and WebKit showed the file where the page should be until
it showed again), said in the title, its URL and the click's token. The
watch follows it once a click, after the watch: the same click seen again
isn't followed again, the next one is (doom-tpkp)."
  (should (string-search "e.preventDefault();\n       state.link=url.href" +md-preview--pointer-js))
  (let ((said nil) (props nil) (followed nil))
    (cl-letf (((symbol-function '+my/webkit-title-json) (lambda (&rest _) said))
              ((symbol-function '+my/webkit-pointer) #'ignore)
              ((symbol-function 'xwidget-get) (lambda (_xwidget key) (plist-get props key)))
              ((symbol-function 'xwidget-put)
               (lambda (_xwidget key value) (setq props (plist-put props key value))))
              ((symbol-function '+md-preview--follow)
               (lambda (url) (push (cons (buffer-name) url) followed))))
      (with-temp-buffer
        (rename-buffer "Preview: notes.md" t)
        (let ((preview (buffer-name))
              (each nil))
          (dolist (state (list (list :cursor "hand")
                               (list :cursor "hand" :link "file:///p/other.md" :at "1")
                               (list :cursor "text" :link "file:///p/other.md" :at "1")
                               (list :cursor "hand" :link "file:///p/other.md" :at "2")
                               (list :cursor "hand" :link "https://example.com/" :at "3")))
            (setq said state followed nil)
            (+md-preview--watch 'w 'xw)
            (should-not followed)
            (accept-process-output nil 0.01)
            (push followed each))
          (should (equal (nreverse each)
                         `(nil
                           ((,preview . "file:///p/other.md"))
                           nil
                           ((,preview . "file:///p/other.md"))
                           ((,preview . "https://example.com/"))))))))))

(defun +test-md--base (page)
  "The folder PAGE's <base> says relative links are in."
  (should (string-match "<base href=\\(?:\"\\([^\"]*\\)\"\\|'\\([^']*\\)'\\)>" page))
  (let* ((href (or (match-string 1 page) (match-string 2 page)))
         (url (url-generic-parse-url href)))
    (should (equal (url-type url) "file"))
    (should-not (url-target url))
    (+my/webkit-url-file href)))

(ert-deftest markdown/page-base-is-the-files-folder ()
  "Relative links and images: from the Markdown file's folder."
  (with-temp-buffer
    (setq buffer-file-name "/tmp/docs/notes.md")
    (should (equal (+test-md--base (+md-preview--page "")) "/tmp/docs/"))
    (setq buffer-file-name nil)
    (let ((default-directory "/tmp/scratch/"))
      (should (equal (+test-md--base (+md-preview--page "")) "/tmp/scratch/")))))

(ert-deftest markdown/page-base-of-an-odd-folder ()
  "A folder named C# (or with a quote, a space, a %): still its folder."
  (with-temp-buffer
    (dolist (dir '("/tmp/C#/" "/tmp/it's here/" "/tmp/100%/ü/" "/tmp/a\"b/"))
      (setq buffer-file-name (concat dir "README.md"))
      (should (equal (+test-md--base (+md-preview--page "")) dir)))
    (setq buffer-file-name nil)))

(ert-deftest markdown/page-colour ()
  "GitHub's background, dark or light as the theme is, whatever the OS's
setting (macOS's dark beside a light theme: light)."
  (should (equal (+md-preview--page-color 'light) "#ffffff"))
  (should (equal (+md-preview--page-color 'dark) "#0d1117"))
  (let ((ns-system-appearance 'dark))
    (+test-md--with-theme 'light
      (should (eq (+md-preview--mode) 'light))
      (should (equal (+md-preview--page-color) "#ffffff"))))
  (let ((ns-system-appearance 'light))
    (+test-md--with-theme 'dark
      (should (eq (+md-preview--mode) 'dark))
      (should (equal (+md-preview--page-color) "#0d1117")))))

(ert-deftest markdown/stylesheets-dark-or-light ()
  "Doom's github-markdown-css (its auto one, or minified) in the theme's
variant; highlight.js's GitHub theme in it too."
  (let ((markdown-css-paths '("https://cdn.example/github-markdown-css/github-markdown.min.css"
                              "https://cdn.example/highlightjs/github.min.css")))
    (should (equal (+md-preview--stylesheets 'dark)
                   '("https://cdn.example/github-markdown-css/github-markdown-dark.min.css"
                     "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/styles/github-dark.min.css")))
    (should (equal (+md-preview--stylesheets 'light)
                   '("https://cdn.example/github-markdown-css/github-markdown-light.min.css"
                     "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/styles/github.min.css"))))
  (let ((markdown-css-paths '("https://cdn.example/github-markdown-light.css")))
    (should (equal (car (+md-preview--stylesheets 'dark)) "https://cdn.example/github-markdown-dark.css"))))

(ert-deftest markdown/theme-change-repaints-open-previews ()
  "A theme changed (doom-load-theme-hook): each open preview's views get its
look (scheme, background, stylesheets), not reloaded; the pane too."
  (should (memq '+md-preview-theme-h doom-load-theme-hook))
  (+test-md
    (let* ((md (+test-md--file "theme.md" "# Theme\n"))
           (preview (+test-md--open-preview md)))
      (+test-md--redisplay)
      (setq +test-md--scripts nil)
      (+test-md--with-theme 'light
        ;; As Doom runs it: from a temporary buffer (Doom's stylesheet set).
        (let ((markdown-css-paths '("https://cdn.example/github-markdown.min.css")))
          (with-temp-buffer (+md-preview-theme-h))))
      (should (equal (mapcar #'car +test-md--scripts) (+test-md--xws preview)))
      (let ((script (cadr (car +test-md--scripts))))
        (should (string-search "getElementById('md-scheme').content=\"light\"" script))
        (should (string-search "html{background:#ffffff}" script))
        (should (string-search "github-markdown-light" script))
        (should-not (string-search "location.reload" script)))
      (with-current-buffer preview
        ;; Its pane's background remapped to the page's (one remap, the new).
        (let ((remaps (seq-filter (lambda (spec) (and (consp spec) (plist-member spec :background)))
                                  (alist-get 'default face-remapping-alist))))
          (should (equal (mapcar (lambda (spec) (plist-get spec :background)) remaps) '("#ffffff"))))))))

(ert-deftest markdown/update-script-swaps-the-content ()
  (with-temp-buffer
    (insert "line 1\nline 2\nline 3 \"quoted\" ü </script>\n")
    (goto-char (point-min))
    (forward-line 2)
    (cl-letf (((symbol-function '+md-preview--fragment) #'+test-md--fragment))
      (let ((script (+md-preview--update-script)))
        (should (string-match "\\`document\\.body\\.innerHTML=\\(\".*\"\\);" script))
        (should (equal (json-parse-string (match-string 1 script)) (+test-md--fragment)))
        ;; Highlighted again, then scrolled to the cursor's line.
        (should (string-search +md-preview--highlight-js script))
        (should (string-suffix-p (format +md-preview--scroll-js 3) script))))))

;; ====== THE PREVIEW ======

(ert-deftest markdown/preview-opens-beside-the-file ()
  "In a pane wide enough for both (80 columns, 40 a side): on the file's
right, half its pane, in it (config/emacs/attached.el): not a pane of its own,
no tab line."
  (+test-md
    (let* ((+my/markdown-preview-min-width 40)
           (md (+test-md--file "README.md" "# Read me\n"))
           (window (selected-window))
           (width (window-total-width window))
           (preview (with-current-buffer md (+md-preview-mode 1) +md-preview--buffer))
           (pane (get-buffer-window preview)))
      (should (equal (buffer-name preview) "Preview: README.md"))
      (should pane)
      ;; Right of the file, half its window's width; the cursor stays in it.
      (should (> (window-left-column pane) (window-left-column window)))
      (should (= (window-top-line pane) (window-top-line window)))
      (should (<= (abs (- (window-total-width pane) (/ width 2))) 1))
      (should (+my/attached-window-p pane))
      (should (eq (window-parameter pane 'tab-line-format) 'none))
      (should (eq (buffer-local-value '+my/attached--source preview) md))
      (run-hooks 'post-command-hook)
      (should (eq (selected-window) window))
      (should (eq (current-buffer) md))
      (with-current-buffer preview
        (should (eq major-mode '+md-preview-page-mode))
        (should (eq +md-preview--source md)))
      (with-current-buffer md
        (should +md-preview-mode)
        (should (string-match-p "\\`md-preview-.*\\.html\\'" (file-name-nondirectory +md-preview--file)))
        (should (string-prefix-p temporary-file-directory +md-preview--file))
        (should (file-exists-p +md-preview--file))
        (should (memq #'+md-preview--after-change-h after-change-functions))
        (should (memq #'+md-preview--post-command-h post-command-hook))
        (should (memq #'+md-preview--off-h kill-buffer-hook))
        (should (memq #'+md-preview--off-h change-major-mode-hook))))))

(ert-deftest markdown/preview-below-a-narrow-pane ()
  "In a pane narrower than twice `+my/markdown-preview-min-width' (80
columns, 60 a side by default; a pane of 18 beside another): below the
file, as wide, half its height; no other pane's buffer changed. Off: the
file's pane whole again."
  (should (= (default-value '+my/markdown-preview-min-width) 60))
  (+test-md
    (let* ((md (+test-md--file "narrow.md" "# Narrow\n"))
           (window (selected-window))
           (height (window-total-height window))
           (pane (get-buffer-window (with-current-buffer md (+md-preview-mode 1) +md-preview--buffer))))
      (should (eq (window-next-sibling window) pane))
      (should (window-combined-p pane))
      (should (= (window-total-width pane) 80))
      (should (<= (abs (- (window-total-height pane) (/ height 2))) 1))
      (should (eq (selected-window) window))
      (with-current-buffer md (+md-preview-mode -1))
      (should (equal (window-list) (list window)))))
  (+test-md
    (let* ((wide (selected-window))
           (narrow (split-window wide -18 'right))
           (other (+test-buffer "other.txt" "other")))
      (set-window-buffer wide other)
      (select-window narrow)
      (let* ((md (+test-md--file "narrow.md" "# Narrow\n"))
             (pane (get-buffer-window (with-current-buffer md (+md-preview-mode 1) +md-preview--buffer))))
        (should (eq (window-next-sibling narrow) pane))
        (should (window-combined-p pane))
        (should (= (window-total-width pane) 18))
        (should (eq (window-buffer wide) other))
        (should (eq (selected-window) narrow))
        (with-current-buffer md (+md-preview-mode -1))
        (should (equal (window-list nil nil wide) (list wide narrow)))
        (should (eq (window-buffer wide) other))))))

(ert-deftest markdown/preview-without-room-not-shown ()
  "The file's pane can't be split: not shown (no pane taken over), said so;
the preview stays on."
  (+test-md
    (let* ((wide (selected-window))
           (narrow (split-window wide -18 'right))
           (other (+test-buffer "other.txt" "other"))
           (md (progn (select-window narrow) (+test-md--file "room.md" "# Room\n"))))
      (set-window-buffer wide other)
      (+test-clear-messages)
      (cl-letf (((symbol-function 'split-window) (lambda (&rest _) (error "Window too small"))))
        (with-current-buffer md (+md-preview-mode 1)))
      (should (equal (mapcar #'window-buffer (window-list nil nil wide)) (list other md)))
      (should (buffer-local-value '+md-preview-mode md))
      (should (= (+test-messages "No room for the preview") 1)))))

(ert-deftest markdown/preview-halves-a-pane-wide-enough ()
  "From 80 and 40 columns (the frame's, half of it; 20 a side at least): the
file's pane halved, the preview on its right; another pane as it was."
  (+test-md
    (let ((+my/markdown-preview-min-width 20)
          (md (+test-md--file "eighty.md" "# Eighty\n")))
      (should (= (window-total-width) 80))
      (with-current-buffer md (+md-preview-mode 1))
      (should (equal (mapcar #'window-total-width (window-list nil nil (get-buffer-window md))) '(40 40)))
      (with-current-buffer md (+md-preview-mode -1))))
  (+test-md
    (let* ((+my/markdown-preview-min-width 20)
           (left (selected-window))
           (right (split-window left 40 'right))
           (other (+test-buffer "other.txt" "other")))
      (set-window-buffer right other)
      (let ((md (+test-md--file "forty.md" "# Forty\n")))
        (with-current-buffer md (+md-preview-mode 1))
        (let ((pane (get-buffer-window (buffer-local-value '+md-preview--buffer md))))
          (should (equal (window-list nil nil left) (list left pane right)))
          (should (equal (mapcar #'window-total-width (list left pane right)) '(20 20 40)))
          (should (eq (window-buffer right) other)))))))

(ert-deftest markdown/preview-follows-its-file ()
  "Another tab in the file's pane: the preview goes, still on, its page's
view kept; the file's tab back: the preview back, the same view (no
reload)."
  (+test-md
    (let* ((md (+test-md--file "follows.md" "# Follows\n"))
           (window (selected-window))
           (preview (+test-md--open-preview md)))
      (should (= (length +test-md--made) 1))
      (set-window-buffer window (+test-buffer "other.txt" "other"))
      (+my/attached--sync-h (selected-frame))
      (should-not (get-buffer-window preview))
      (should (buffer-local-value '+md-preview-mode md))
      (should (buffer-live-p preview))
      (set-window-buffer window md)
      (+my/attached--sync-h (selected-frame))
      (should (eq (window-prev-sibling (get-buffer-window preview)) window))
      (+test-md--redisplay)
      (should (= (length +test-md--made) 1))
      (should-not (+test-md--xw-killed (car +test-md--made))))))

(ert-deftest markdown/new-windows-would-take-focus ()
  "Control for the test above: here, a command's new window is selected (once
the command ends: config/emacs/window.el)."
  (+test-md
    (let ((window (selected-window)))
      (display-buffer (+test-buffer "other") '(display-buffer-in-direction (direction . right)))
      (run-hooks 'post-command-hook)
      (should-not (eq (selected-window) window)))))

(ert-deftest markdown/preview-page-is-the-markdown-as-it-is ()
  (+test-md
    (let* ((md (+test-md--file "page.md" "# Saved\n"))
           (file nil))
      (with-current-buffer md (insert "Typed "))       ; not saved
      (let* ((preview (+test-md--open-preview md))
             (xw (car (+test-md--xws preview))))
        (setq file (buffer-local-value '+md-preview--file md))
        (should (= (length +test-md--made) 1))
        (should (eq (+test-md--xw-buffer xw) preview))
        (should (equal (+test-md--xw-uri xw) (+my/webkit-file-url file)))
        (let ((html (+test-md--text file)))
          (should (string-search "<p>Typed # Saved\n</p>" html))
          (should (string-search "<title>Preview: page.md</title>" html)))
        ;; Its colour: the cover's, and around the views.
        (with-current-buffer preview
          (should (equal (+my/webkit--background) (+md-preview--page-color)))
          (should (member (list :background (+md-preview--page-color))
                          (alist-get 'default face-remapping-alist))))))))

(ert-deftest markdown/preview-follows-typing ()
  "Updates ≈0.3 s after typing stops, in each pane of the preview, without
reloading."
  (+test-md
    (let* ((md (+test-md--file "typing.md" "# Typing\n"))
           (preview (+test-md--open-preview md)))
      (+test-md--redisplay)
      (let ((pane (get-buffer-window preview)))
        (set-window-buffer (split-window pane nil 'below) preview))
      (+test-md--redisplay)
      (should (= (length (+test-md--xws preview)) 2))
      (setq +test-md--scripts nil)
      (with-current-buffer md
        (goto-char (point-max))
        (insert "More")
        (insert " text")
        (let ((timers (+test-md--timers #'+md-preview--update)))
          (should (= (length timers) 1))                 ; the last edit's
          (should (memq (car timers) timer-idle-list))
          (should (equal (timer--args (car timers)) (list md)))
          ;; 0.3 s of idleness.
          (should (< (abs (- (float-time (timer--time (car timers))) 0.3)) 0.01))))
      (should-not +test-md--scripts)                   ; not while typing
      (+test-md--fire #'+md-preview--update)
      (should (= (length +test-md--scripts) 2))
      (should (seq-set-equal-p (mapcar #'car +test-md--scripts) (+test-md--xws preview)))
      (dolist (run +test-md--scripts)
        (should (string-prefix-p "document.body.innerHTML=\"<p># Typing\\nMore text</p>\";" (cadr run)))))))

(ert-deftest markdown/preview-scrolls-to-the-cursors-line ()
  (+test-md
    (let* ((md (+test-md--file "scroll.md" "a\nb\nc\nd\ne\n"))
           (preview (+test-md--open-preview md)))
      (with-current-buffer md
        (goto-char (point-min))
        (forward-line 2)
        (setq +test-md--scripts nil)
        (+md-preview--post-command-h)
        (should (equal (mapcar #'cadr +test-md--scripts)
                       (list (concat (format +md-preview--scroll-js 3) "\n;void 0"))))
        ;; The same line: nothing.
        (+md-preview--post-command-h)
        (should (= (length +test-md--scripts) 1))
        (forward-line 2)
        (+md-preview--post-command-h)
        (should (equal (cadr (car (last +test-md--scripts)))
                       (concat (format +md-preview--scroll-js 5) "\n;void 0")))
        (should (eq (caar +test-md--scripts) (car (+test-md--xws preview))))))))

(ert-deftest markdown/preview-the-cursors-line-is-its-pages-place ()
  "The cursor's line is its page's reading place (window.emacsKeepPlace, see
READING PLACE in config/webkit/js.el), set as it's scrolled there: put back by
the page as it's resized, once laid out, not by Emacs as its pane's size
changes (it would scroll the page before, the page then putting its top
back). Seen run: e2e-markdown/resized-keeps-the-cursor-s-line."
  (+test-md
    (let* ((md (+test-md--file "resized.md" "a\nb\nc\nd\ne\n"))
           (preview (+test-md--open-preview md))
           (scroll (format +md-preview--scroll-js 4)))
      ;; Its watch only sets the pointer (the hand over a link), never scrolls.
      (with-current-buffer preview
        (should +my/webkit-own-pointer)
        (should (eq +my/webkit-watch-function #'+md-preview--watch)))
      (should (string-prefix-p "window.emacsKeepPlace=" scroll))
      (should (string-suffix-p "window.emacsKeepPlace();" scroll))
      (should (string-match-p "})(4);" scroll))
      (should (string-match-p (regexp-quote "if (typeof window.emacsKeepPlace === 'function') return window.emacsKeepPlace();")
                              +my/webkit--place-js)))))

(ert-deftest markdown/preview-loaded-shows-the-markdown-as-it-is ()
  "Back from a link, WebKit loads the page's file as it was written: the
Markdown as it is now, at the cursor's line, in that view."
  (+test-md
    (let* ((md (+test-md--file "loaded.md" "one\ntwo\n"))
           (preview (+test-md--open-preview md))
           (pane (get-buffer-window preview)))
      (set-window-buffer (split-window pane nil 'below) preview)
      (+test-md--redisplay)
      (let ((xw (car (+test-md--xws preview))))
        (with-current-buffer preview
          (should (memq #'+md-preview--loaded +my/webkit-load-functions)))
        (with-current-buffer md (insert "new "))
        (setq +test-md--scripts nil)
        (let ((last-input-event (list 'xwidget-event 'load-changed xw "load-finished")))
          (+my/webkit--callback xw 'load-changed))
        ;; After the reading place's script (config/webkit/js.el), every
        ;; page's.
        (should (equal (mapcar #'car +test-md--scripts) (list xw xw)))
        (should (string-prefix-p +my/webkit--place-js (cadr (car +test-md--scripts))))
        (should (string-prefix-p "document.body.innerHTML=\"<p>new one\\ntwo\\n</p>\";"
                                 (cadr (cadr +test-md--scripts))))))))

(ert-deftest markdown/preview-off-closes-its-pane ()
  (+test-md
    (let* ((md (+test-md--file "off.md" "# Off\n"))
           (window (selected-window))
           (preview (+test-md--open-preview md))
           (file (buffer-local-value '+md-preview--file md)))
      (with-current-buffer md
        (insert "x")                                   ; an update pending
        (+md-preview-mode -1)
        (should-not +md-preview--buffer)
        (should-not +md-preview--file)
        (should-not +md-preview--line)
        (should-not (memq #'+md-preview--after-change-h after-change-functions))
        (should-not (memq #'+md-preview--post-command-h post-command-hook))
        (should-not (memq #'+md-preview--off-h kill-buffer-hook))
        (should-not (memq #'+md-preview--off-h change-major-mode-hook)))
      (should-not (buffer-live-p preview))
      (should-not (file-exists-p file))
      (should-not (+test-md--timers #'+md-preview--update))
      (should (equal (window-list) (list window)))
      (should (eq (window-buffer window) md))
      (should (seq-every-p #'+test-md--xw-killed +test-md--made)))))

(ert-deftest markdown/preview-toggled-by-spc-m-p ()
  (+test-md
    (let ((md (+test-md--file "toggle.md" "# Toggle\n")))
      (with-current-buffer md
        (call-interactively #'+my/markdown-preview-toggle)
        (should +md-preview-mode)
        (should (buffer-live-p +md-preview--buffer))
        (call-interactively #'+my/markdown-preview-toggle)
        (should-not +md-preview-mode)
        (should-not (get-buffer "Preview: toggle.md"))))))

(ert-deftest markdown/preview-falls-back-to-eww-in-a-terminal ()
  (+test-md
    (let ((md (+test-md--file "terminal.md" "# Terminal\n"))
          (toggled nil))
      (cl-letf (((symbol-function '+my/webkit-p) #'ignore)
                ((symbol-function 'markdown-live-preview-mode)
                 (lambda (&optional arg) (push (list arg (current-buffer)) toggled))))
        (with-current-buffer md
          (+my/markdown-preview-toggle)))
      (should (equal toggled (list (list 'toggle md))))
      (should-not (buffer-local-value '+md-preview-mode md)))))

(ert-deftest markdown/live-p-needs-webkit-and-pandoc ()
  (+test-md
    (cl-letf (((symbol-function 'executable-find)
               (lambda (name &rest _) (and (equal name "pandoc") "/usr/bin/pandoc"))))
      (should (+my/markdown-preview-live-p))
      (cl-letf (((symbol-function '+my/webkit-p) #'ignore))
        (should-not (+my/markdown-preview-live-p))))
    (cl-letf (((symbol-function 'executable-find) #'ignore))
      (should-not (+my/markdown-preview-live-p))))
  ;; Batch: no GUI.
  (should-not (+my/markdown-preview-live-p)))

(ert-deftest markdown/closing-the-file-closes-the-preview ()
  (+test-md
    (let* ((md (+test-md--file "closing.md" "# Closing\n"))
           (preview (+test-md--open-preview md))
           (file (buffer-local-value '+md-preview--file md)))
      (kill-buffer md)
      (should-not (buffer-live-p preview))
      (should-not (file-exists-p file))
      (should (= (length (window-list)) 1)))))

(ert-deftest markdown/closing-the-preview-turns-it-off ()
  "q (SPC b k) in the preview, or it killed: the Markdown buffer's preview
is off, its temp file gone; SPC m p opens it again. q closes its window, as
SPC m p does."
  (dolist (close '(quit kill))
    (+test-md
      (let* ((md (+test-md--file "q.md" "# Q\n"))
             (preview (+test-md--open-preview md))
             (file (buffer-local-value '+md-preview--file md)))
        (with-selected-window (get-buffer-window preview)
          (if (eq close 'kill)
              (kill-buffer preview)
            (should (eq (key-binding "q") #'+my/markdown-preview-quit))
            ;; SPC b k too (Doom's would only hide it).
            (should (eq (command-remapping 'kill-current-buffer) #'+my/markdown-preview-quit))
            (call-interactively #'+my/markdown-preview-quit)))
        (should-not (buffer-live-p preview))
        (when (eq close 'quit)
          (should (equal (mapcar #'window-buffer (window-list)) (list md))))
        (with-current-buffer md
          (should-not +md-preview-mode)
          (should-not +md-preview--buffer)
          (should-not (memq #'+md-preview--after-change-h after-change-functions)))
        (should-not (file-exists-p file))
        (should (buffer-live-p md))
        (with-current-buffer md
          (+md-preview-mode 1)
          (should (buffer-live-p +md-preview--buffer)))))))

(ert-deftest markdown/closing-the-preview-gives-back-a-pane-it-took ()
  "The preview shown in another pane (its buffer switched to it): closed (SPC
m p, q), that pane shows what it showed before, not deleted."
  (dolist (close '(toggle quit))
    (+test-md
      (let* ((md (+test-md--file "took.md" "# Took\n"))
             (preview (+test-md--open-preview md))
             (other (+test-buffer "other.txt" "other"))
             (left (get-buffer-window md))
             (right (split-window left nil 'below)))
        (set-window-buffer right other)
        (delete-window (get-buffer-window preview))
        (set-window-buffer right preview)
        (+test-md--redisplay)
        (if (eq close 'toggle)
            (with-current-buffer md (+my/markdown-preview-toggle))
          (with-selected-window right (+my/markdown-preview-quit)))
        (should-not (buffer-live-p preview))
        (should (window-live-p right))
        (should (eq (window-buffer right) other))
        (should (eq (window-buffer left) md))))))

(ert-deftest markdown/preview-alone-in-its-frame-off ()
  "The preview's pane the frame's only window: it shows another buffer once
the preview is gone."
  (+test-md
    (let* ((md (+test-md--file "alone.md" "# Alone\n"))
           (preview (+test-md--open-preview md)))
      (select-window (get-buffer-window preview))
      (delete-other-windows)
      (with-current-buffer md (+md-preview-mode -1))
      (should-not (buffer-live-p preview))
      (should (= (length (window-list)) 1))
      (should (buffer-live-p (window-buffer (selected-window)))))))

(ert-deftest markdown/another-major-mode-closes-the-preview ()
  "The Markdown buffer's mode set again (`normal-mode', a revert): its preview
doesn't stay behind, unconnected, its temp file left."
  (+test-md
    (let* ((md (+test-md--file "remode.md" "# Remode\n"))
           (preview (+test-md--open-preview md))
           (file (buffer-local-value '+md-preview--file md)))
      (with-current-buffer md (markdown-mode))
      (should (or (and (buffer-local-value '+md-preview-mode md)
                       (eq (buffer-local-value '+md-preview--buffer md) preview)
                       (buffer-live-p preview))
                  (and (not (buffer-live-p preview))
                       (not (file-exists-p file))))))))

(ert-deftest markdown/two-files-two-previews ()
  (+test-md
    (let* ((a (+test-md--file "a.md" "# A\n"))
           (pa (+test-md--open-preview a))
           (b (progn (select-window (get-buffer-window a)) (+test-md--file "b.md" "# B\n")))
           (pb (+test-md--open-preview b)))
      (should-not (eq pa pb))
      (should (eq (buffer-local-value '+md-preview--source pa) a))
      (should (eq (buffer-local-value '+md-preview--source pb) b))
      (kill-buffer b)
      (should-not (buffer-live-p pb))
      (should (buffer-live-p pa)))))

;; ====== LINKS ======

(ert-deftest markdown/links-out-open-in-the-browser ()
  (+test-md
    (let* ((md (+test-md--file "links.md" "[x](https://example.com)\n"))
           (preview (+test-md--open-preview md)))
      (with-current-buffer preview
        (+md-preview--follow "https://example.com/a?b=c")
        (+md-preview--follow "mailto:me@example.com"))
      (should (equal +test-browsed '("mailto:me@example.com" "https://example.com/a?b=c"))))))

(ert-deftest markdown/link-to-a-file-opens-in-the-markdown-files-pane ()
  (+test-md
    (let* ((md (+test-md--file "from.md" "[to](odd dir/to ü #1.md)\n"))
           (window (get-buffer-window md))
           (target (file-truename (+test-file "md/odd dir/to ü #1.md" "# To\n")))
           (preview (+test-md--open-preview md))
           (pane (get-buffer-window preview)))
      (with-current-buffer preview
        (select-window pane)
        (+md-preview--follow (concat (+my/webkit-file-url target) "#install")))
      (should (eq (selected-window) window))
      (should (equal (buffer-file-name (window-buffer window)) target))
      (should (eq (window-buffer pane) preview))       ; the preview stays
      (should-not +test-browsed))))

(ert-deftest markdown/link-to-a-file-without-the-markdown-files-pane ()
  (+test-md
    (let* ((md (+test-md--file "hidden.md" "# Hidden\n"))
           (target (file-truename (+test-file "md/target.md" "# Target\n")))
           (preview (+test-md--open-preview md))
           (pane (get-buffer-window preview)))
      (select-window pane)
      (delete-other-windows)                            ; the file not shown
      (with-current-buffer preview
        (+md-preview--follow (+my/webkit-file-url target)))
      ;; Beside the preview.
      (should (equal (buffer-file-name (window-buffer (selected-window))) target))
      (should (eq (window-buffer pane) preview))
      (should (= (length (window-list)) 2)))))

(ert-deftest markdown/link-clicked-in-the-preview ()
  "WebKit following a link out of the page (to another Markdown file): it
opens in Emacs, WebKit stays on the page."
  (+test-md
    (let* ((md (+test-md--file "click.md" "[next](next.md)\n"))
           (window (get-buffer-window md))
           (next (file-truename (+test-file "md/next.md" "# Next\n")))
           (preview (+test-md--open-preview md))
           (xw (car (+test-md--xws preview))))
      (with-current-buffer preview
        (should (eq +my/webkit-link-function #'+md-preview--follow)))
      (setf (+test-md--xw-uri xw) (+my/webkit-file-url next))
      (let ((last-input-event (list 'xwidget-event 'load-changed xw "load-started")))
        (+my/webkit--callback xw 'load-changed))
      (should (equal (buffer-file-name (window-buffer window)) next))
      ;; A heading of the page itself (#install) isn't a link out.
      (should-not (+my/webkit--elsewhere-p xw (concat (xwidget-get xw 'home) "#install"))))))

;; ====== THE NOTICE ======

(ert-deftest markdown/notice-offers-the-preview ()
  (should (eq (default-value '+my/markdown-preview-notice) t))
  (should (memq #'+my/markdown-preview-notice-h markdown-mode-hook))
  (should (memq #'+my/markdown-preview-notice-h markdown-ts-mode-hook))
  (should-not (seq-filter (lambda (f) (and (symbolp f) (string-match-p "notice" (symbol-name f))))
                         (default-value '+md-preview-mode-hook)))
  (+test-md
    (let ((md (+test-md--file "notice.md" "# Notice\n")))
      (should (equal +test-md--notices
                     (list (list 'show 'markdown-preview
                                 "See this file rendered next to it, updated as you type (SPC m p)."
                                 '(("Open preview" . +my/markdown-preview-show))
                                 md)))))))

(ert-deftest markdown/notice-only-where-the-preview-works ()
  (+test-md
    (let ((+my/markdown-preview-notice nil))
      (+test-md--file "no-notice.md" "x\n"))
    (with-current-buffer (+test-buffer "no file.md")
      (markdown-mode))
    (cl-letf (((symbol-function '+my/webkit-p) #'ignore))
      (+test-md--file "terminal-notice.md" "x\n"))
    (should-not +test-md--notices)
    ;; Its preview on already.
    (let ((md (+test-md--file "on.md" "x\n")))
      (+test-md--open-preview md)
      (setq +test-md--notices nil)
      (with-current-buffer md (+my/markdown-preview-notice-h))
      (should-not (seq-find (lambda (n) (eq (car n) 'show)) +test-md--notices)))))

(defun +test-md--notice-events (md)
  "The notice's shows and closes in MD, oldest first: (show close...)."
  (mapcar #'car (reverse (seq-filter (lambda (n) (and (eq (nth 1 n) 'markdown-preview) (eq (car (last n)) md)))
                                     +test-md--notices))))

(ert-deftest markdown/notice-hidden-while-the-preview-is-shown ()
  "Opened (its button, SPC m p): the notice hidden; closed (SPC m p, q): back."
  (dolist (close '(toggle quit))
    (+test-md
      (let ((md (+test-md--file "hidden.md" "# Hidden\n")))
        (should (equal (+test-md--notice-events md) '(show)))
        (with-current-buffer md (+my/markdown-preview-show))
        (should (equal (+test-md--notice-events md) '(show close)))
        (if (eq close 'toggle)
            (with-current-buffer md (+my/markdown-preview-toggle))
          (with-selected-window (get-buffer-window (buffer-local-value '+md-preview--buffer md))
            (+my/markdown-preview-quit)))
        (should (equal (+test-md--notice-events md) '(show close show)))
        (should (equal (nth 3 (car +test-md--notices)) '(("Open preview" . +my/markdown-preview-show))))))))

(ert-deftest markdown/notice-back-when-the-preview-s-window-closes ()
  "The preview's window closed (SPC w d in it: hidden, still on): the notice
back, its Open preview showing it again (the notice hidden again)."
  (+test-md
    (let* ((md (+test-md--file "window.md" "# Window\n"))
           (preview (+test-md--open-preview md)))
      (delete-window (get-buffer-window preview))
      (should (buffer-local-value '+md-preview-mode md))
      (should (equal (+test-md--notice-events md) '(show close show)))
      (with-current-buffer md
        (funcall (cdr (assoc "Open preview" (nth 3 (car +test-md--notices))))))
      (should (get-buffer-window preview))
      (should (equal (+test-md--notice-events md) '(show close show close))))))

(ert-deftest markdown/notice-dismissed-stays-gone ()
  "The notice closed by its ✕: the preview opened and closed, it isn't back."
  (+test-md
    (let ((md (+test-md--file "dismissed.md" "# Dismissed\n")))
      (with-current-buffer md (+my/banner-close 'markdown-preview))
      (with-current-buffer md (+my/markdown-preview-show))
      (with-current-buffer md (+md-preview-mode -1))
      (should (equal (+test-md--notice-events md) '(show close))))))

(ert-deftest markdown/notice-not-back-for-a-file-closing ()
  "The Markdown buffer killed with its preview shown: its notice not shown
again on its way out."
  (+test-md
    (let ((md (+test-md--file "closing-notice.md" "# Closing\n")))
      (with-current-buffer md (+my/markdown-preview-show))
      (setq +test-md--notices nil)
      (kill-buffer md)
      (should-not (seq-find (lambda (n) (eq (car n) 'show)) +test-md--notices)))))

(defun +test-md--preview-windows (md)
  (get-buffer-window-list (buffer-local-value '+md-preview--buffer md) nil t))

(ert-deftest markdown/open-preview-twice-opens-it-once ()
  "The notice's Open preview clicked twice: one preview, in one pane."
  (+test-md
    (let ((md (+test-md--file "twice.md" "# Twice\n")))
      (with-current-buffer md
        (+my/markdown-preview-show)
        (+test-md--redisplay)
        (let ((preview +md-preview--buffer)
              (windows (window-list)))
          (+my/markdown-preview-show)
          (+test-md--redisplay)
          (should +md-preview-mode)
          (should (eq +md-preview--buffer preview))
          (should (equal (window-list) windows))
          (should (= (length (+test-md--preview-windows md)) 1))
          (should (= (length (seq-filter (lambda (b) (string-prefix-p "Preview: twice.md" (buffer-name b)))
                                         (buffer-list)))
                     1)))))))

(ert-deftest markdown/open-preview-after-its-pane-closed ()
  "Its window closed (SPC w d in it), the preview stays on, hidden (not back
at the next window change): Open preview (and SPC m p) shows it again, not
off."
  (+test-md
    (let* ((md (+test-md--file "closed.md" "# Closed\n"))
           (preview (+test-md--open-preview md)))
      (delete-window (get-buffer-window preview))
      (+my/attached--sync-h (selected-frame))
      (should-not (get-buffer-window preview))
      (with-current-buffer md
        (should +md-preview-mode)
        (should-not (+md-preview--shown-p))
        (+my/markdown-preview-show)
        (+test-md--redisplay)
        (should (eq +md-preview--buffer preview))
        (should (= (length (+test-md--preview-windows md)) 1))
        (should (eq (selected-window) (get-buffer-window md))))
      ;; SPC m p: shown again too.
      (delete-window (get-buffer-window preview))
      (with-current-buffer md
        (+my/markdown-preview-toggle)
        (should +md-preview-mode)
        (should (= (length (+test-md--preview-windows md)) 1))
        ;; On screen: SPC m p closes it.
        (+my/markdown-preview-toggle)
        (should-not +md-preview-mode)
        (should-not (buffer-live-p preview))))))

(ert-deftest markdown/open-preview-after-it-was-killed ()
  "Its buffer killed (q in it): Open preview opens a new one."
  (+test-md
    (let* ((md (+test-md--file "killed.md" "# Killed\n"))
           (preview (+test-md--open-preview md)))
      (kill-buffer preview)
      (with-current-buffer md
        (should-not +md-preview-mode)
        (+my/markdown-preview-show)
        (+test-md--redisplay)
        (should +md-preview-mode)
        (should (buffer-live-p +md-preview--buffer))
        (should-not (eq +md-preview--buffer preview))
        (should (= (length (+test-md--preview-windows md)) 1))))))

(ert-deftest markdown/open-preview-in-a-terminal ()
  "Without the live preview (a terminal): markdown-mode's, turned on, not
toggled off by a second click."
  (+test-md
    (let ((md (+test-md--file "eww.md" "# Eww\n"))
          (calls nil))
      (cl-letf (((symbol-function '+my/webkit-p) #'ignore)
                ((symbol-function 'markdown-live-preview-mode)
                 (lambda (&optional arg) (push arg calls) (setq-local markdown-live-preview-mode t))))
        (with-current-buffer md
          (+my/markdown-preview-show)
          (+my/markdown-preview-show)))
      (should (equal calls '(1))))))

;; ====== THE PREVIEW'S PANE ======

(ert-deftest markdown/preview-page-mode ()
  (+test-md
    (let ((preview (+test-md--open-preview (+test-md--file "mode.md" "# Mode\n"))))
      (with-current-buffer preview
        (should (derived-mode-p '+my/webkit-mode))
        (should (eq +my/webkit-url-function #'+md-preview--url))
        (should (eq +my/webkit-background #'+md-preview--page-color))
        (should (eq +my/webkit-link-function #'+md-preview--follow))
        (should (memq #'+md-preview--closed-h kill-buffer-hook))
        (should (eq (current-local-map) +md-preview-page-mode-map))
        (should (eq evil-state 'normal))))
    (should (eq (evil-initial-state '+md-preview-page-mode) 'normal))))

(ert-deftest markdown/preview-url-of-a-closed-markdown-buffer ()
  (+test-md
    (with-temp-buffer
      (setq-local +md-preview--source (let ((b (+test-buffer "gone.md"))) (kill-buffer b) b))
      (should-not (+md-preview--url (selected-window)))
      (should-not (+md-preview--loaded (+test-md--xw-new)))
      (should-not +test-md--scripts))))

(ert-deftest markdown/run-and-update-without-a-preview ()
  (+test-md
    (let ((md (+test-md--file "none.md" "# None\n")))
      (with-current-buffer md
        (+md-preview--run "x()")
        (+md-preview--scroll)
        (+md-preview--update md)
        (+md-preview--post-command-h))
      (let ((dead (+test-buffer "dead")))
        (kill-buffer dead)
        (+md-preview--update dead))
      (should-not +test-md--scripts))))

;; ====== MARKSMAN ======

(defun +test-md--diagnostics (server messages)
  "What `lsp-diagnostic-filter' leaves of MESSAGES for a document in md/links/
(SERVER's diagnostics), their messages."
  (let* ((dir (file-name-as-directory (+test-tmp-file "md/links/")))
         (params (lsp-make-publish-diagnostics-params
                  :uri (lsp--path-to-uri (expand-file-name "doc.md" dir))
                  :diagnostics (vconcat (mapcar (lambda (message) (lsp-make-diagnostic :message message))
                                                messages)))))
    (cl-letf (((symbol-function 'lsp--workspace-server-id) (lambda (_workspace) server)))
      (let ((result (funcall lsp-diagnostic-filter params 'workspace)))
        (should (vectorp (lsp:publish-diagnostics-params-diagnostics result)))
        (append (mapcar #'lsp:diagnostic-message (lsp:publish-diagnostics-params-diagnostics result)) nil)))))

(ert-deftest markdown/marksman-false-link-warnings-dropped ()
  (should (eq lsp-diagnostic-filter #'+md--drop-false-link-warnings))
  (+test-file "md/links/other.md" "# One\n# Two\n")
  (+test-file "md/links/sub/my file.md" "x")
  (+test-file "md/links/ignored.md" "x")
  (+test-file "md/links/ü文.md" "x")
  (+test-file "md/links/README.md" "x")
  (let ((kept (+test-md--diagnostics
               'marksman
               '("Ambiguous link to document 'other.md'"            ; a file: dropped
                 "Ambiguous link to document 'missing.md'"
                 "Link to non-existent document 'ignored.md'"       ; git ignores it
                 "Link to non-existent document 'missing.md'"
                 "Link to non-existent document 'sub/my%20file.md#a-heading'"
                 "Link to non-existent document 'ü文.md'"
                 "Link to non-existent document '%C3%BC%E6%96%87.md'"
                 "Ambiguous link to document 'README'"              ; [[README]]: really ambiguous
                 "Link to non-existent document 'sub'"              ; a folder
                 "Unused link definition"
                 "Ambiguous link to document 'other.md' (and more)"))))
    (should (equal kept '("Ambiguous link to document 'missing.md'"
                          "Link to non-existent document 'missing.md'"
                          "Ambiguous link to document 'README'"
                          "Link to non-existent document 'sub'"
                          "Unused link definition"
                          "Ambiguous link to document 'other.md' (and more)")))))

(ert-deftest markdown/other-servers-diagnostics-kept ()
  (+test-file "md/links/other.md" "x")
  (should (equal (+test-md--diagnostics 'ltex '("Ambiguous link to document 'other.md'"))
                 '("Ambiguous link to document 'other.md'"))))

;; ====== KEYS ======

(defun +test-md--key (map state key)
  (lookup-key (evil-get-auxiliary-keymap map state) (kbd key)))

(ert-deftest markdown/keys ()
  (should (eq (+test-md--key markdown-mode-map 'normal "SPC m p") #'+my/markdown-preview-toggle))
  (should (eq (+test-md--key markdown-mode-map 'normal "SPC m P") #'+my/markdown-preview-browser))
  (should (eq (+test-md--key markdown-mode-map 'normal "SPC m e") #'+my/markdown-export-pdf))
  (when (require 'markdown-ts-mode nil t)
    (should (eq (+test-md--key markdown-ts-mode-map 'normal "SPC m p") #'+my/markdown-preview-toggle))
    (should (eq (+test-md--key markdown-ts-mode-map 'normal "SPC m P") #'+my/markdown-preview-browser))
    (should (eq (+test-md--key markdown-ts-mode-map 'normal "SPC m e") #'+my/markdown-export-pdf)))
  ;; In the preview: export, light or dark; SPC b k closes it, as q.
  (dolist (state '(normal motion))
    (should (eq (+test-md--key +md-preview-page-mode-map state "e") #'+my/markdown-export-pdf))
    (should (eq (+test-md--key +md-preview-page-mode-map state "d") #'+my/markdown-preview-toggle-look)))
  (should (eq (lookup-key +md-preview-page-mode-map [remap kill-current-buffer]) #'+my/markdown-preview-quit))
  ;; The preview's pane: a WebKit page's keys.
  (pcase-dolist (`(,key . ,command)
                 '(("j" . +my/webkit-scroll-down) ("k" . +my/webkit-scroll-up)
                   ("<down>" . +my/webkit-scroll-down) ("<up>" . +my/webkit-scroll-up)
                   ("C-d" . +my/webkit-half-screen-down) ("C-u" . +my/webkit-half-screen-up)
                   ("C-f" . +my/webkit-screen-down) ("C-b" . +my/webkit-screen-up)
                   ("<next>" . +my/webkit-screen-down) ("<prior>" . +my/webkit-screen-up)
                   ("gg" . +my/webkit-top) ("G" . +my/webkit-bottom)
                   ("<home>" . +my/webkit-top) ("<end>" . +my/webkit-bottom)
                   ("y" . +my/webkit-copy) ("q" . +my/markdown-preview-quit)))
    (dolist (state '(normal motion))
      (should (eq (+test-md--key +md-preview-page-mode-map state key) command))))
  (should (eq (lookup-key +md-preview-page-mode-map (kbd "s-c")) #'+my/webkit-copy))
  (should (eq (lookup-key +md-preview-page-mode-map "q") #'+my/markdown-preview-quit))
  (should (eq (lookup-key +md-preview-page-mode-map [down-mouse-1]) #'+my/webkit-mouse-select))
  (should (eq (+test-md--key +md-preview-page-mode-map 'visual "<drag-mouse-1>") #'ignore)))

;; ====== LIGHT OR DARK ======

(ert-deftest markdown/look-chosen-for-every-preview ()
  "Dark toggled off beside a dark theme (d, the toolbar's Dark): every open
preview light at once (its look swapped in place, not reloaded: its
stylesheets, background, colour scheme, its pane's background), new ones
too; toggled again: dark, following the theme (nil)."
  (+test-md
    (let ((+my/markdown-preview-look nil))
      (cl-letf (((symbol-function '+md-preview--theme-mode) (lambda () 'dark)))
        (let* ((a (+test-md--open-preview (+test-md--file "look-a.md" "# A\n")))
               (b (progn (select-window (get-buffer-window (buffer-local-value '+md-preview--source a)))
                         (+test-md--open-preview (+test-md--file "look-b.md" "# B\n")))))
          (should (eq (+md-preview--mode) 'dark))
          (setq +test-md--scripts nil)
          (call-interactively #'+my/markdown-preview-toggle-look)
          (should (eq +my/markdown-preview-look 'light))
          (should (eq (+md-preview--mode) 'light))
          (dolist (preview (list a b))
            (should (seq-find (lambda (script)
                                (and (eq (+test-md--xw-buffer (car script)) preview)
                                     (string-search "document.getElementById('md-scheme').content=\"light\"" (cadr script))))
                              +test-md--scripts))
            (with-current-buffer preview
              (should (member (list :background "#ffffff") (alist-get 'default face-remapping-alist)))))
          (should (= (length +test-md--made) 2))
          (with-current-buffer (buffer-local-value '+md-preview--source a)
            (should (string-search "content='light'" (+md-preview--page "<p>x</p>"))))
          ;; Dark again: the theme's, followed again.
          (call-interactively #'+my/markdown-preview-toggle-look)
          (should-not +my/markdown-preview-look)
          (should (eq (+md-preview--mode) 'dark))
          ;; Chosen outright.
          (+my/markdown-preview-set-look 'light)
          (should (eq +my/markdown-preview-look 'light))
          (+my/markdown-preview-set-look 'dark)
          (should-not +my/markdown-preview-look))))))

;; ====== THE TOOLBAR ======

(defun +test-md--toolbar (preview)
  "PREVIEW's toolbar as its window shows it (its header line's :eval; a
batch Emacs formats no header line)."
  (with-selected-window (get-buffer-window preview)
    (eval (cadr (buffer-local-value 'header-line-format preview)) t)))

(defun +test-md--button (toolbar help)
  "The position in TOOLBAR of the button whose tooltip starts with HELP."
  (let ((pos 0) found)
    (while (and (not found) (< pos (length toolbar)))
      (let ((echo (get-text-property pos 'help-echo toolbar)))
        (if (and (stringp echo) (string-prefix-p help echo))
            (setq found pos)
          (setq pos (or (next-single-property-change pos 'help-echo toolbar) (length toolbar))))))
    found))

(defun +test-md--click (toolbar help window)
  "Click TOOLBAR's button whose tooltip starts with HELP, in WINDOW."
  (let* ((map (get-text-property (+test-md--button toolbar help) 'local-map toolbar))
         (command (lookup-key map [header-line mouse-1])))
    (funcall command (list 'mouse-1 (list window 'header-line '(0 . 0) 0)))))

(ert-deftest markdown/toolbar-in-the-preview-s-header-line ()
  "The preview's header line: Dark (the PDF viewer's button: its icon alone,
on while the page is dark), Browser, Export PDF, ✕ at its right; the hand
and a tooltip over each. Off (`+my/markdown-preview-toolbar' nil): none."
  (+test-md
    (let* ((+my/markdown-preview-look nil)
           (md (+test-md--file "toolbar.md" "# Toolbar\n"))
           (preview (+test-md--open-preview md))
           (toolbar (+test-md--toolbar preview)))
      (with-current-buffer preview
        (should (equal header-line-format '(:eval (+md-preview--toolbar)))))
      (dolist (label '("Browser" "Export PDF"))
        (should (string-search label toolbar)))
      (should-not (string-search "Dark" toolbar))
      (let ((dark (+test-md--button toolbar "Dark page")))
        (should (eq (and (memq '+md-preview-toolbar-on (ensure-list (get-text-property dark 'face toolbar))) t)
                    (eq (+md-preview--mode) 'dark))))
      (dolist (help '("Dark page" "Open the page in the browser" "Export to PDF" "Close the preview"))
        (let ((pos (+test-md--button toolbar help)))
          (should pos)
          (should (eq (get-text-property pos 'pointer toolbar) 'hand))))
      ;; ✕ last, at the right.
      (should (> (+test-md--button toolbar "Close the preview") (+test-md--button toolbar "Export to PDF")))))
  (+test-md
    (let ((+my/markdown-preview-toolbar nil))
      (with-current-buffer (+test-md--open-preview (+test-md--file "no-toolbar.md" "# No\n"))
        (should-not header-line-format)))))

(ert-deftest markdown/toolbar-clicked ()
  "A button clicked: its command run for the preview, the window selected
before staying so; ✕ closes it."
  (+test-md
    (let* ((+my/markdown-preview-look nil)
           (md (+test-md--file "clicked.md" "# Clicked\n"))
           (window (selected-window))
           (preview (+test-md--open-preview md))
           (pane (get-buffer-window preview))
           (exported nil)
           (browsed nil))
      (cl-letf (((symbol-function '+md-preview--theme-mode) (lambda () 'dark))
                ((symbol-function '+my/markdown-export-pdf)
                 (lambda (&rest _) (interactive) (push (list (current-buffer) (selected-window)) exported)))
                ((symbol-function '+my/markdown-preview-browser)
                 (lambda () (interactive) (push (current-buffer) browsed))))
        (let ((toolbar (+test-md--toolbar preview)))
          (should (memq '+md-preview-toolbar-on
                        (ensure-list (get-text-property (+test-md--button toolbar "Dark page") 'face toolbar)))))
        (+test-md--click (+test-md--toolbar preview) "Dark page" pane)
        (should (eq +my/markdown-preview-look 'light))
        (should (eq (selected-window) window))
        ;; Made again: Dark off now.
        (let ((toolbar (+test-md--toolbar preview)))
          (should-not (memq '+md-preview-toolbar-on
                            (ensure-list (get-text-property (+test-md--button toolbar "Dark page") 'face toolbar)))))
        (+test-md--click (+test-md--toolbar preview) "Export to PDF" pane)
        (should (equal exported (list (list preview pane))))
        (+test-md--click (+test-md--toolbar preview) "Open the page in the browser" pane)
        (should (equal browsed (list md)))
        (should (eq (selected-window) window))
        (+test-md--click (+test-md--toolbar preview) "Close the preview" pane)
        (should-not (buffer-live-p preview))
        (should-not (buffer-local-value '+md-preview-mode md))
        (should (equal (window-list) (list window)))))))

(ert-deftest markdown/toolbar-while-exporting-and-narrow ()
  "Exporting: Export PDF says so, not to be clicked; a pane too narrow for
its labels: its icons only."
  (+test-md
    (let* ((md (+test-md--file "busy-toolbar.md" "# Busy\n"))
           (preview (+test-md--open-preview md)))
      (cl-letf (((symbol-function '+md-pdf--exporting-p) (lambda (&rest _) t)))
        (let* ((toolbar (+test-md--toolbar preview))
               (pos (+test-md--button toolbar "Exporting to PDF")))
          (should (string-search "Exporting…" toolbar))
          (should-not (string-search "Export PDF" toolbar))
          (should-not (get-text-property pos 'local-map toolbar))))
      (cl-letf (((symbol-function 'window-body-width) (lambda (&rest _) 10)))
        (let ((toolbar (+test-md--toolbar preview)))
          (should (+test-md--button toolbar "Dark page"))
          (dolist (label '("Browser" "Export PDF"))
            (should-not (string-search label toolbar))))))))

(ert-deftest markdown/toolbar-s-dark-the-pdf-viewer-s ()
  "Dark's icon: the PDF viewer's crescent (config/pdf/pdf.js), drawn in the
accent colour while the page is dark, the text's else; Nerd's moon where SVG
can't be drawn."
  (let ((pdf-js (with-temp-buffer
                  (insert-file-contents (expand-file-name "config/pdf/pdf.js" +test-root))
                  (buffer-string))))
    (should (string-match "dark: svg('<path d=\"\\([^\"]+\\)\"" pdf-js))
    (should (string-search (format "<path d=\"%s\"/>" (match-string 1 pdf-js)) +md-preview--dark-svg)))
  (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t))
            ((symbol-function 'image-type-available-p) (lambda (&rest _) t))
            ((symbol-function 'face-foreground)
             (lambda (face &rest _) (if (eq face '+md-preview-toolbar-on) "#51afef" "#bbc2cf"))))
    (let ((on (get-text-property 0 'display (+md-preview--dark-icon t)))
          (off (get-text-property 0 'display (+md-preview--dark-icon nil))))
      (should (eq (image-property on :type) 'svg))
      (should (string-search "stroke=\"#51afef\"" (image-property on :data)))
      (should (string-search "stroke=\"#bbc2cf\"" (image-property off :data)))))
  (cl-letf (((symbol-function 'display-images-p) #'ignore))
    (should (equal (substring-no-properties (+md-preview--dark-icon t))
                   (substring-no-properties (+md-preview--toolbar-icon 'dark))))))

;; ====== REFLOWED ON SCREEN ======
;; config/markdown/reflow.el: a paragraph's lines shown as one, wrapped at the
;; pane's edge (a file filled at 120 in a narrower pane wrapped raggedly).
;; Batch Emacs draws nothing: its jit-lock function is called by hand.

(require 'treesit)                      ; Doom's grammars' folder, then (tests/helper.el)

(defconst +test-md--reflow-sample
  (concat "# Title\n\nA paragraph that is\nhard wrapped here.\n\n"
          "1. An item that\n   goes on.\n2. Next item\n\n"
          "> A quote\n> goes on.\n\n"
          "```\ncode\nmore\n```\n\n"
          "| a | b |\n|---|---|\n| 1 | 2 |\n\n"
          "Hard  \nbreak and\\\nslash\n\nSetext\nheading\n======\n")
  "Markdown with every kind of line break.")

(defmacro +test-md--reflow (text &rest body)
  "BODY in a markdown-ts-mode buffer of TEXT, its lines wrapping, unmodified."
  (declare (indent 1))
  `(progn
     (skip-unless (and (treesit-language-available-p 'markdown) (treesit-language-available-p 'markdown-inline)))
     (require 'markdown-ts-mode)
     (with-temp-buffer
       (insert ,text)
       (markdown-ts-mode)
       (setq-local word-wrap t truncate-lines nil)
       (set-buffer-modified-p nil)
       ,@body)))

(defun +test-md--joined ()
  "The line breaks shown as a space: (BEFORE . JOINED), BEFORE the six
characters before each."
  (+md-reflow--fontify (point-min) (point-max))
  (let ((pos (point-min)) joined)
    (while (setq pos (text-property-any pos (point-max) '+md-reflow t))
      (let ((stop (text-property-not-all pos (point-max) '+md-reflow t)))
        (should (equal (get-text-property pos 'display) " "))
        (push (cons (buffer-substring-no-properties (max 1 (- pos 6)) pos)
                    (buffer-substring-no-properties pos stop))
              joined)
        (setq pos stop)))
    (nreverse joined)))

(ert-deftest markdown/reflow-a-paragraphs-lines-joined ()
  "Inside a paragraph (a list item's, a quote's): each line break with the
next line's indentation and \"> \" shown as a space. Not a hard break (two
spaces, a backslash), a code block, a table, a heading, between items or
paragraphs. The buffer unmodified."
  (should (eq (default-value '+my/markdown-reflow) t))
  (+test-md--reflow +test-md--reflow-sample
    (should +md-reflow-mode)
    (should (equal (+test-md--joined)
                   '(("hat is" . "\n") ("m that" . "\n   ") (" quote" . "\n> "))))
    (should-not (buffer-modified-p))))

(ert-deftest markdown/reflow-only-while-lines-wrap ()
  "Lines truncated (not wrapping): nothing joined (a paragraph would be one
long line); wrapping again: joined."
  (+test-md--reflow "One\ntwo\n"
    (setq-local truncate-lines t)
    (should-not (+test-md--joined))
    (setq-local truncate-lines nil)
    (should (equal (+test-md--joined) '(("One" . "\n"))))))

(ert-deftest markdown/reflow-follows-edits ()
  "A paragraph split by a blank line: its break there no longer joined."
  (+test-md--reflow "One\ntwo\nthree\n"
    (should (= (length (+test-md--joined)) 2))
    (goto-char (point-min))
    (search-forward "two")
    (insert "\n")
    (should (equal (+test-md--joined) '(("One" . "\n"))))))

(ert-deftest markdown/reflow-off ()
  "+my/markdown-reflow nil: not turned on; turned off: nothing joined left."
  (let ((+my/markdown-reflow nil))
    (+test-md--reflow "One\ntwo\n"
      (should-not +md-reflow-mode)))
  (+test-md--reflow "One\ntwo\n"
    (+test-md--joined)
    (+md-reflow-mode -1)
    (should-not (text-property-any (point-min) (point-max) '+md-reflow t))
    (should-not (get-text-property 4 'display))))

(defun +test-md--reflow-left (&optional object)
  "Where this part's properties are left in OBJECT (a string; default: the
buffer): positions with `+md-reflow' or a display of \" \"."
  (let ((end (if object (length object) (point-max)))
        (pos (if object 0 (point-min)))
        left)
    (while (< pos end)
      (when (or (get-text-property pos '+md-reflow object)
                (equal (get-text-property pos 'display object) " "))
        (push pos left))
      (setq pos (1+ pos)))
    (nreverse left)))

(ert-deftest markdown/reflow-copied-text-keeps-its-line-breaks ()
  "Copied (M-w, evil's y, by words or lines) and yanked (C-y, evil's p) into
a text-mode buffer: its line breaks, not spaces. Yanked back into the
Markdown: joined again."
  (+test-md--reflow "One\ntwo\n"
    (should (equal (+test-md--joined) '(("One" . "\n"))))
    (let ((kill-ring nil)
          (source (current-buffer)))
      (kill-ring-save (point-min) (point-max))
      (should-not (+test-md--reflow-left (car kill-ring)))
      ;; The buffer still reflowed.
      (should (equal (+test-md--reflow-left) '(4)))
      (with-temp-buffer
        (text-mode)
        (yank)
        (should (equal (buffer-string) "One\ntwo\n"))
        (should-not (+test-md--reflow-left))
        ;; evil: by lines (yy p, inserted as is), by words.
        (erase-buffer)
        (with-current-buffer source (evil-yank (point-min) (point-max) 'line))
        (should-not (+test-md--reflow-left (car kill-ring)))
        (evil-paste-after 1)
        (should (string-search "One\ntwo" (buffer-string)))
        (should-not (+test-md--reflow-left))
        (erase-buffer)
        (with-current-buffer source (evil-yank 1 8 'exclusive))
        (evil-paste-after 1)
        (should (equal (buffer-string) "One\ntwo"))
        (should-not (+test-md--reflow-left)))
      ;; Back into the Markdown: a paragraph of its own, joined as any.
      (goto-char (point-max))
      (insert "\n")
      (yank)
      (should (equal (+test-md--joined) '(("One" . "\n") ("o\n\nOne" . "\n")))))))

(ert-deftest markdown/reflow-cleared-by-another-major-mode ()
  "text-mode, fundamental-mode: no line break left joined (jit-lock, which
would clear them, gone with markdown-ts-mode). markdown-ts-mode again:
joined again."
  (+test-md--reflow "One\ntwo\n"
    (dolist (mode '(text-mode fundamental-mode))
      (markdown-ts-mode)
      (setq-local word-wrap t truncate-lines nil)
      (should (equal (+test-md--joined) '(("One" . "\n"))))
      (funcall mode)
      (should-not +md-reflow-mode)
      (should-not (+test-md--reflow-left))
      (should-not (buffer-modified-p)))
    (markdown-ts-mode)
    (setq-local word-wrap t truncate-lines nil)
    (should +md-reflow-mode)
    (should (equal (+test-md--joined) '(("One" . "\n"))))))
