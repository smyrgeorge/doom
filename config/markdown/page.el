;;; $DOOMDIR/config/markdown/page.el -*- lexical-binding: t; -*-
;; The preview's page: pandoc's HTML, updated as you type. Loaded from config/markdown.el.

(defvar-local +md-preview--buffer nil
  "In a Markdown buffer: its preview's buffer (see `+md-preview-page-mode').")

(defvar-local +md-preview--source nil
  "In a preview's buffer: its Markdown buffer.")

(defvar-local +md-preview--timer nil)

(defvar-local +md-preview--line nil)

(defvar-local +md-preview--file nil)

(defconst +md-preview--highlight-js
  "document.querySelectorAll('pre:not(.mermaid) > code').forEach(function(c){
     var l=(c.parentElement.className||'').split(' ')[0];
     if(l && c.className.indexOf('language-')<0) c.classList.add('language-'+l);
     if(window.hljs && !c.dataset.highlighted) hljs.highlightElement(c);
   });")

;; Links to a heading of the page (#install): scrolled there, not followed (the
;; page's <base> is the file's folder: WebKit would go to the folder).
(defconst +md-preview--anchors-js
  "document.addEventListener('click',function(e){
     var a=e.target.closest && e.target.closest('a[href^=\"#\"]'); if(!a) return;
     e.preventDefault();
     var id=decodeURIComponent(a.getAttribute('href').slice(1));
     var t=document.getElementById(id)||document.getElementsByName(id)[0];
     if(t) t.scrollIntoView();
   });")

;; The mouse pointer: Emacs draws its own over the page (see POINTER in
;; config/webkit/input.el), the I-beam over links too, where WebKit would show
;; its hand. So the page says in its title which one it wants under the mouse
;; ("mdp " and JSON, see `+md-preview--watch'): the hand over a link or what
;; the page's style gives one (a details' summary), else the I-beam.
;; A link out of the page clicked (a file, the web): not followed by WebKit,
;; said in the title too (its URL, and a token of the click's own), for Emacs
;; to follow (`+md-preview--follow'). Followed by WebKit, it took the page
;; away, then back (config/webkit/links.el); a file's link hides the preview
;; (the file opens in its pane), and WebKit went back only once the preview
;; showed again: the file, a moment, where the page should be.
(defconst +md-preview--pointer-js
  "(function(){
     var state={cursor:''};
     function say(){document.title='mdp '+JSON.stringify(state);}
     document.addEventListener('mousemove',function(e){
       var t=e.target instanceof Element?e.target:null, next='text';
       if(t && (t.closest('a[href]') || getComputedStyle(t).cursor==='pointer')) next='hand';
       if(next!==state.cursor){state.cursor=next; say();}
     },{passive:true});
     document.addEventListener('click',function(e){
       var a=e.defaultPrevented?null:e.target.closest && e.target.closest('a[href]');
       if(!a) return;
       var url=new URL(a.getAttribute('href'),document.baseURI);
       if(url.protocol==='javascript:') return;
       e.preventDefault();
       state.link=url.href; state.at=Date.now()+'-'+Math.random(); say();
     });
   })();")

;; The cursor's line a third of the way down; also the page's reading place
;; (see READING PLACE in config/webkit/js.el): its view resized (its pane, a
;; pane opening or closing beside it, the view moved to a pane of another
;; size), the page laid out anew, it's put back there. By the page as it's
;; resized, once laid out: Emacs, which sees its pane's size change first,
;; would scroll it before, the page then putting its top back.
(defconst +md-preview--scroll-js
  "window.emacsKeepPlace=(function(line){
     return function(){
       var best=null, bestLine=-1;
       document.querySelectorAll('[data-pos]:not([data-wrapper])').forEach(function(el){
         var m=/^(\\d+):/.exec(el.getAttribute('data-pos')); if(!m) return;
         var l=+m[1]; if(l<=line && l>=bestLine){best=el; bestLine=l;}
       });
       if(best) window.scrollTo(0, best.getBoundingClientRect().top + window.scrollY - window.innerHeight/3);
     };
   })(%d);
   window.emacsKeepPlace();")

;; PRINTED (a PDF, markdown/pdf.el): the page's margins the paper's; nothing
;; cut in two at a page's end (a code block, a table, a diagram, an image, an
;; alert, a quote), a heading kept with what follows it; what's too wide (code,
;; a table, a diagram) wrapped or shrunk to the page, not cut off; the
;; backgrounds printed (code blocks, alerts, a dark page).
(defconst +md-preview--print-css
  "@media print{
html,body{-webkit-print-color-adjust:exact;print-color-adjust:exact}
body.markdown-body{padding:0}
pre,table,img,svg,blockquote,.markdown-alert,.mermaid-diagram,figure,tr,li{break-inside:avoid}
h1,h2,h3,h4,h5,h6{break-after:avoid;break-inside:avoid}
h1::after,h2::after,h3::after,h4::after,h5::after,h6::after{content:'';display:block;height:6em;margin-bottom:-6em}
.markdown-body pre,.markdown-body pre code{white-space:pre-wrap;word-break:break-word;overflow:visible}
.markdown-body table{display:table;width:auto;max-width:100%;overflow:visible}
.markdown-body td,.markdown-body th{word-break:break-word}
.mermaid-diagram{overflow:visible}
.mermaid-diagram svg{min-width:0 !important;max-width:100% !important;height:auto}
img{max-width:100% !important}}"
  "The printed page's CSS (see above).")

;; Printed once ready: its diagrams drawn (no <pre class=mermaid> left: each
;; replaced by its drawing, or its error), its fonts and images loaded.
(defconst +md-preview--pdf-ready-js
  "window.mdPdfReady=function(){
     if(document.querySelector('pre.mermaid')) return false;
     if(document.fonts && document.fonts.status!=='loaded') return false;
     return Array.prototype.every.call(document.images,function(i){return i.complete;});
   };"
  "The printed page's readiness, asked by markdown/pdf.mjs (see above).")

(defconst +md-preview--alerts-filter
  (expand-file-name "alerts.lua" (file-name-directory (or load-file-name buffer-file-name)))
  "The pandoc filter that gives GitHub's alerts (> [!NOTE]...) GitHub's look.")

(defvar +md-preview--pandoc-args nil
  "The pandoc arguments that differ by its version, once known (see
`+md-preview--version-args').")

(defun +md-preview--pandoc-version ()
  "The installed pandoc's version (\"3.13\"), or nil."
  (with-temp-buffer
    (and (eql 0 (ignore-errors (call-process "pandoc" nil t nil "--version")))
         (progn (goto-char (point-min))
                (and (re-search-forward "\\`pandoc[^ \n]* \\([0-9.]+\\)" nil t)
                     (match-string 1))))))

(defun +md-preview--version-args ()
  "Pandoc's arguments for no highlighting of its own and math as MathML:
since pandoc 3.8, --syntax-highlighting=none (MathML is its default there,
--no-highlight and --mathml only warn); before (Debian's and Ubuntu's
pandoc, where the new one is an error), --no-highlight and --mathml."
  (or +md-preview--pandoc-args
      (setq +md-preview--pandoc-args
            (let ((version (+md-preview--pandoc-version)))
              (if (and version (version<= "3.8" version))
                  '("--syntax-highlighting=none")
                '("--no-highlight" "--mathml"))))))

(defun +md-preview--fragment ()
  "Render the current buffer to an HTML fragment with pandoc (source lines kept).
Math becomes MathML (rendered natively by WebKit); code is left for highlight.js;
GitHub's alerts get GitHub's markup (`+md-preview--alerts-filter')."
  (let ((src (current-buffer)))
    (with-temp-buffer
      (insert-buffer-substring src)
      (apply #'call-process-region (point-min) (point-max) "pandoc" t '(t nil) nil
             "-f" "gfm+sourcepos" "-t" "html5"
             (append (+md-preview--version-args)
                     (list "-L" +md-preview--alerts-filter)))
      (buffer-string))))

(defun +md-preview--page (fragment &optional browser)
  "Wrap FRAGMENT in a page styled like Doom's markdown preview (GitHub look).
BROWSER non-nil: for the browser (SPC m P, markdown/browser.el), its diagrams
drawn as it loads (in Emacs, the update script draws them); `pdf': to print
\(markdown/pdf.el), its print CSS, saying once it's ready, titled as the
file."
  (concat
   "<!doctype html><html><head><meta charset='utf-8'>"
   ;; Dark or light as the theme is (not the OS: `+md-preview--mode'). The
   ;; whole page in its background, also before the stylesheet arrives (a
   ;; CDN; not WebKit's white) and below the text (the stylesheet colours only
   ;; the body, as tall as the text).
   (format "<meta id='md-scheme' name='color-scheme' content='%s'>" (+md-preview--mode))
   (format "<style id='md-background'>html{background:%s}</style>" (+md-preview--page-color))
   ;; Encoded: a folder named C# would otherwise end at its #.
   (format "<base href=\"%s\">"
           (+my/webkit-file-url (file-name-directory (or buffer-file-name default-directory))))
   (if (eq browser 'pdf)
       (format "<title>%s</title>"
               (xml-escape-string (file-name-base (or buffer-file-name (buffer-name)))))
     (format "<title>Preview: %s</title>" (buffer-name)))
   "<meta name='viewport' content='width=device-width, initial-scale=1'>"
   ;; GitHub's stylesheets, their dark or light variant (the theme's).
   (let ((n 0))
     (mapconcat (lambda (css)
                  (format "<link id='md-css-%d' rel='stylesheet' href='%s'>" (cl-incf n) css))
                (+md-preview--stylesheets)
                ""))
   ;; As wide as the pane. (GitHub's stylesheet sets `.markdown-body''s margin,
   ;; which beat a plain `body' rule: the text stayed in a 740 px column on the
   ;; left, empty space on the right.) A formula too wide for it scrolls
   ;; sideways in its own box, as tables and code do, not the page: the
   ;; element around it (WebKit doesn't scroll a <math>). In a narrow pane
   ;; (480 px, about 68 columns, or less), less padding, lists nested less
   ;; deep: at 25 columns the text had 106 of 179 px, a list's fourth level
   ;; none.
   (concat "<style>body.markdown-body{box-sizing:border-box;max-width:none;width:100%;margin:0;padding:24px 28px;}"
           "span:has(> math[display=block]),p:has(> math[display=block]){display:block;overflow-x:auto;}"
           "@media (max-width:480px){body.markdown-body{padding:12px 10px;}"
           ".markdown-body ul,.markdown-body ol{padding-left:1.2em;}}</style>")
   (if (eq browser 'pdf)
       (concat "<style>" +md-preview--print-css "</style>"
               "<script>" +md-preview--pdf-ready-js "</script>")
     "")
   "<script src='https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/highlight.min.js'></script>"
   "<script>" +md-preview--anchors-js
   ;; Not in the browser: it shows its hand itself (and the title is its tab's).
   (unless browser +md-preview--pointer-js)
   "document.addEventListener('DOMContentLoaded',function(){"
   +md-preview--highlight-js "});</script>"
   ;; ```mermaid blocks as diagrams (markdown/mermaid.el).
   (+md-preview--mermaid-head browser)
   "</head><body class='markdown-body'>" fragment "</body></html>"))

(defun +md-preview--live-p ()
  "Non-nil while this Markdown buffer's preview is open."
  (buffer-live-p +md-preview--buffer))

(defun +md-preview--run (script)
  "Run SCRIPT in the preview, in each of its views (one per window showing it,
config/webkit.el)."
  (when (+md-preview--live-p)
    (with-current-buffer +md-preview--buffer
      (+my/webkit-execute script t))))

(defun +md-preview--scroll ()
  (+md-preview--run (format +md-preview--scroll-js (line-number-at-pos))))

(defun +md-preview--update-script ()
  "JavaScript showing the Markdown as it is now, at the cursor's line, in a
page as it was (swapping its content, not reloading it)."
  (concat "document.body.innerHTML=" (json-encode (+md-preview--fragment)) ";"
          +md-preview--highlight-js
          (+md-preview--mermaid-draw-script)
          (format +md-preview--scroll-js (line-number-at-pos))))

(defun +md-preview--update (buf)
  (when (buffer-live-p buf)
    (with-current-buffer buf
      (when (+md-preview--live-p)
        (+md-preview--run (+md-preview--update-script))))))

(defun +md-preview--after-change-h (&rest _)
  (when (timerp +md-preview--timer) (cancel-timer +md-preview--timer))
  (setq +md-preview--timer
        (run-with-idle-timer 0.3 nil #'+md-preview--update (current-buffer))))

(defun +md-preview--post-command-h ()
  (let ((line (line-number-at-pos)))
    (unless (eql line +md-preview--line)
      (setq +md-preview--line line)
      (+md-preview--scroll))))

(defun +md-preview--theme-mode ()
  "The theme's look, `dark' or `light' (its background), not the OS's."
  (if (eq (frame-parameter nil 'background-mode) 'light) 'light 'dark))

(defun +md-preview--mode ()
  "The preview's look, `dark' or `light': the one chosen
\(`+my/markdown-preview-look', the toolbar's Dark), else the
theme's: beside a light theme, a light page."
  (or +my/markdown-preview-look (+md-preview--theme-mode)))

(defun +md-preview--page-color (&optional mode)
  "The preview page's background: GitHub's dark or light one, the theme's
(MODE: `dark' or `light' to choose)."
  (pcase (or mode (+md-preview--mode))
    ('light "#ffffff")
    (_ "#0d1117")))

(defun +md-preview--stylesheets (&optional mode)
  "GitHub's stylesheets (Doom's `markdown-css-paths'), their MODE variant
(default: the theme's): github-markdown-css's and highlight.js's, which
otherwise follow the OS (one) or are light only (the other)."
  (let ((mode (or mode (+md-preview--mode))))
    (append
     (mapcar (lambda (css)
               (replace-regexp-in-string
                "/github-markdown\\(?:-light\\|-dark\\)?\\(\\.min\\)?\\.css\\'"
                (format "/github-markdown-%s\\1.css" mode) css t))
             (seq-remove (lambda (css) (string-match-p "highlightjs" css)) markdown-css-paths))
     (list (format "https://cdn.jsdelivr.net/gh/highlightjs/cdn-release/build/styles/%s.min.css"
                   (if (eq mode 'light) "github" "github-dark"))))))

;; THE THEME, CHANGED
;; An open preview takes the theme's look at once (SPC h t, its previews too):
;; its stylesheets, background and colour scheme swapped, not reloaded (its
;; place kept). So does each one when it's turned dark or light (LIGHT OR DARK
;; below).
(defun +md-preview--theme-script ()
  "JavaScript giving a page the theme's look now (see above)."
  (let ((n 0))
    (concat
     (format "document.getElementById('md-scheme').content=%S;" (symbol-name (+md-preview--mode)))
     (format "document.getElementById('md-background').textContent='html{background:%s}';"
             (+md-preview--page-color))
     (mapconcat (lambda (css)
                  (format "var l=document.getElementById('md-css-%d');if(l)l.href=%S;" (cl-incf n) css))
                (+md-preview--stylesheets)
                "")
     (+md-preview--mermaid-theme-script))))

(defvar-local +md-preview--background-cookie nil
  "The preview pane's background remap (`face-remap-add-relative').")

(defun +md-preview--paint-background ()
  "The preview pane's background, what its views don't cover: the page's."
  (when +md-preview--background-cookie
    (face-remap-remove-relative +md-preview--background-cookie))
  (setq +md-preview--background-cookie
        (face-remap-add-relative 'default :background (+md-preview--page-color))))

(defun +md-preview-theme-h ()
  "The theme changed: each preview in its look (see above)."
  (dolist (buffer (buffer-list))
    (when (eq (buffer-local-value 'major-mode buffer) '+md-preview-page-mode)
      (with-current-buffer buffer
        (+md-preview--paint-background)
        (+my/webkit-execute (+md-preview--theme-script) t)))))

(add-hook 'doom-load-theme-hook #'+md-preview-theme-h)

;; LIGHT OR DARK (see config/markdown.el)
;; Chosen for every preview, for the session: the theme's look again is
;; following the theme (another theme, its look).
(defun +my/markdown-preview-set-look (look)
  "The previews' look: LOOK, `light' or `dark' (the theme's: following it).
Each open preview takes it at once (see THE THEME, CHANGED)."
  (setq +my/markdown-preview-look (unless (eq look (+md-preview--theme-mode)) look))
  (+md-preview-theme-h)
  (force-mode-line-update t))

(defun +my/markdown-preview-toggle-look ()
  "d in the preview (its toolbar's Dark): the previews light if dark, else
dark."
  (interactive)
  (+my/markdown-preview-set-look (if (eq (+md-preview--mode) 'light) 'dark 'light)))
