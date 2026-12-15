;;; tests/e2e/test-markdown.el -*- lexical-binding: t; -*-
;; config/markdown.el's live preview in a GUI Emacs: pandoc's HTML in WebKit
;; (config/webkit.el) beside the file, following the cursor and the typing,
;; splits, links, keys, closing.
;; run.sh: slow (~30 s beside the others: started first).

(require 'markdown-mode)
;; The preview's stylesheets (Doom's markdown module sets GitHub's).
(setq markdown-css-paths '("https://cdn.jsdelivr.net/npm/github-markdown-css/github-markdown.min.css"))

(+test-load "config/emacs" "config/banner" "config/webkit" "config/markdown")

;; ====== SETUP ======

(defvar +test-md--doc
  (+test-file "md/doc.md"
              (concat "# First part\n\n"
                      "Jump to [the second part](#second-part), see [the other file](other.md) "
                      "or [the web](https://example.com/page).\n\n"
                      (mapconcat (lambda (i) (format "Paragraph %d of the first part, some words to fill a line." i))
                                 (number-sequence 1 40) "\n\n")
                      "\n\n## Second part\n\n"
                      (mapconcat (lambda (i) (format "Paragraph %d of the second part." i))
                                 (number-sequence 1 40) "\n\n")
                      "\n")))

(defvar +test-md--other (+test-file "md/other.md" "# Other\n\nThe other file.\n"))

;; ====== HELPERS ======

(defun +test-md--source ()
  (get-file-buffer +test-md--doc))

(defun +test-md--preview ()
  (buffer-local-value '+md-preview--buffer (+test-md--source)))

(defun +test-md--windows ()
  (get-buffer-window-list (+test-md--preview) nil t))

(defun +test-md--js (window script)
  (with-current-buffer (window-buffer window)
    (+test-js (+my/webkit-xwidget window) script)))

(defun +test-md--ready (window)
  "WINDOW's view of the preview, once its page shows the Markdown."
  (+test-wait-for
   (lambda ()
     (with-current-buffer (window-buffer window)
       (let ((xwidget (+my/webkit-xwidget window)))
         (and xwidget
              (xwidget-view-lookup xwidget window)
              (> (string-to-number (+test-js xwidget "String(document.querySelectorAll('[data-pos]').length)"))
                 0)
              xwidget))))
   15))

(defun +test-md--scroll-y (window)
  (string-to-number (+test-md--js window "String(Math.round(scrollY))")))

(defun +test-md--has (window text)
  (equal (+test-md--js window (format "String(document.body.innerText.indexOf(%S) >= 0)" text))
         "true"))

(defun +test-md--open ()
  "doc.md in markdown-mode, its preview on (SPC m p), loaded."
  (find-file +test-md--doc)
  (markdown-mode)
  (goto-char (point-min))
  (let ((this-command '+my/markdown-preview-toggle))
    (+my/markdown-preview-toggle))
  (should +md-preview-mode)
  (should (= (length (+test-md--windows)) 1))
  (should (+test-md--ready (car (+test-md--windows)))))

(defmacro +test-md (&rest body)
  "BODY with pandoc there, from one window; the preview and files closed after."
  (declare (indent 0))
  `(progn
     (+test-needs-webkit)
     (unless (executable-find "pandoc")
       (ert-skip "No pandoc"))
     (+test-with-reset
       (setq +test-browsed nil)
       (+test-clear-messages)
       ,@body
       (+test-sleep 0.2))))

;; ====== OPENING ======

(ert-deftest e2e-markdown/opens-beside-the-file ()
  (+test-md
    (let ((source-window (selected-window))
          (width (window-total-width)))
      (+test-md--open)
      (let ((preview-window (car (+test-md--windows))))
        ;; On the right, half the file's window; the cursor stays in the file.
        (should (eq (selected-window) source-window))
        (should (> (car (window-edges preview-window)) (car (window-edges source-window))))
        (should (<= (abs (- (window-total-width preview-window) (/ width 2))) 2))
        (should (equal (buffer-name (+test-md--preview)) "Preview: doc.md"))
        (with-current-buffer (+test-md--preview)
          (should (eq major-mode '+md-preview-page-mode)))
        (should (+test-md--has preview-window "Paragraph 40 of the second part"))
        ;; pandoc's sourcepos, for following the cursor.
        (should (equal (+test-md--js preview-window "document.querySelector('h1').getAttribute('data-pos').split(':')[0]")
                       "1"))))))

(defun +test-md--click-open-preview ()
  "Click the notice's Open preview, as its button does (in the file's buffer)."
  (with-current-buffer (+test-md--source)
    (let ((this-command '+my/markdown-preview-show))
      (funcall (cdr (assoc "Open preview" (nth 2 (assq 'markdown-preview +my/banner--list))))))))

(ert-deftest e2e-markdown/the-notice-s-button-opens-it-the-notice-hides ()
  "Open preview: the preview, loaded; the notice hidden meanwhile. Shown
again (SPC m p's show): still one preview, one pane. Closed (q): the notice
back."
  (+test-md
    (find-file +test-md--doc)
    (markdown-mode)
    (should (assq 'markdown-preview +my/banner--list))
    (+test-md--click-open-preview)
    (should (= (length (+test-md--windows)) 1))
    (should (+test-md--ready (car (+test-md--windows))))
    (should-not (assq 'markdown-preview +my/banner--list))
    (let ((preview (+test-md--preview))
          (windows (window-list)))
      (with-current-buffer (+test-md--source) (+my/markdown-preview-show))
      (+test-sleep 0.2)
      (should (eq (+test-md--preview) preview))
      (should (equal (window-list) windows))
      (should (= (length (+test-md--windows)) 1))
      (with-selected-window (car (+test-md--windows))
        (+my/markdown-preview-quit))
      (should-not (buffer-live-p preview))
      (with-current-buffer (+test-md--source)
        (should (assq 'markdown-preview +my/banner--list))))))

(ert-deftest e2e-markdown/the-notice-s-button-after-the-pane-closed ()
  "The preview's pane closed (the preview still on): Open preview shows it
again, loaded. Killed (q): a new one."
  (+test-md
    (find-file +test-md--doc)
    (markdown-mode)
    (+test-md--click-open-preview)
    (should (+test-md--ready (car (+test-md--windows))))
    (let ((preview (+test-md--preview)))
      (delete-window (car (+test-md--windows)))
      (should-not (+test-md--windows))
      (should (buffer-local-value '+md-preview-mode (+test-md--source)))
      (+test-md--click-open-preview)
      (should (eq (+test-md--preview) preview))
      (should (= (length (+test-md--windows)) 1))
      (should (+test-md--ready (car (+test-md--windows))))
      (should (+test-md--has (car (+test-md--windows)) "Paragraph 40 of the second part")))
    ;; Killed.
    (kill-buffer (+test-md--preview))
    (should-not (buffer-local-value '+md-preview-mode (+test-md--source)))
    (+test-md--click-open-preview)
    (should (= (length (+test-md--windows)) 1))
    (should (+test-md--ready (car (+test-md--windows))))))

(ert-deftest e2e-markdown/the-pane-is-the-page-s-colour ()
  (+test-md
    (let (covers)
      (advice-add '+my/webkit--cover :after
                  (lambda (_window xwidget)
                    (when-let* ((cover (xwidget-get xwidget 'cover)))
                      (push (frame-parameter (car cover) 'background-color) covers)))
                  '((name . +test-md-cover)))
      (unwind-protect (+test-md--open)
        (advice-remove '+my/webkit--cover '+test-md-cover))
      (should (equal covers (list (+md-preview--page-color)))))))

;; ====== FOLLOWING THE FILE ======

(ert-deftest e2e-markdown/follows-the-cursor ()
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (should (= (+test-md--scroll-y preview-window) 0))
      (with-current-buffer (+test-md--source)
        (goto-char (point-min))
        (forward-line 60)
        (+md-preview--post-command-h))
      (should (+test-wait-for (lambda () (> (+test-md--scroll-y preview-window) 500)) 3))
      (with-current-buffer (+test-md--source)
        (goto-char (point-min))
        (+md-preview--post-command-h))
      (should (+test-wait-for (lambda () (= (+test-md--scroll-y preview-window) 0)) 3)))))

(defun +test-md--from-a-third (window line)
  "In WINDOW's view: how far LINE's element (as the scroll finds it) is from
a third of the way down, where the preview puts the cursor's line; in pixels."
  (string-to-number
   (+test-md--js window (format "(function(line){
  var best=null, bestLine=-1;
  document.querySelectorAll('[data-pos]:not([data-wrapper])').forEach(function(el){
    var m=/^(\\d+):/.exec(el.getAttribute('data-pos')); if(!m) return;
    var l=+m[1]; if(l<=line && l>=bestLine){best=el; bestLine=l;}
  });
  return String(best ? Math.round(best.getBoundingClientRect().top - innerHeight/3) : 99999);
})(%d)" line))))

(ert-deftest e2e-markdown/resized-keeps-the-cursor-s-line ()
  "The preview resized to 30, 60, 90 columns (its page laid out anew, the
line moved by screens): the cursor's line a third of the way down again."
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (with-current-buffer (+test-md--source)
        (goto-char (point-min))
        (forward-line 110)
        (+md-preview--post-command-h))
      (should (+test-wait-for (lambda () (< (abs (+test-md--from-a-third preview-window 111)) 30)) 3))
      (dolist (width '(30 60 90))
        (let ((before (+test-md--js preview-window "String(innerWidth)")))
          (window-resize preview-window (- width (window-total-width preview-window)) t)
          (should (= (window-total-width preview-window) width))
          ;; Its view resized, the page laid out anew.
          (should (+test-wait-for
                   (lambda () (not (equal (+test-md--js preview-window "String(innerWidth)") before)))
                   3))
          (should (+test-wait-for
                   (lambda () (< (abs (+test-md--from-a-third preview-window 111)) 30))
                   3)))))))

(ert-deftest e2e-markdown/resized-late-the-page-puts-the-cursor-s-line-back ()
  "Its page resized after Emacs saw its pane's size change (WebKit lays a
loaded machine's pages out late), its scroll elsewhere then (the top it kept
put back): the page, as it's resized, puts the cursor's line a third of the
way down again itself."
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (with-current-buffer (+test-md--source)
        (goto-char (point-min))
        (forward-line 110)
        (+md-preview--post-command-h))
      (should (+test-wait-for (lambda () (< (abs (+test-md--from-a-third preview-window 111)) 30)) 3))
      (+test-md--js preview-window "window.scrollTo(0, 200); String(scrollY)")
      (should (+test-wait-for (lambda () (> (abs (+test-md--from-a-third preview-window 111)) 100)) 3))
      (+test-md--js preview-window "window.dispatchEvent(new Event('resize')); 'resized'")
      (should (+test-wait-for (lambda () (< (abs (+test-md--from-a-third preview-window 111)) 30)) 3)))))

(ert-deftest e2e-markdown/github-alerts-look-as-on-github ()
  "> [!CAUTION] typed in: shown as GitHub shows it (github-markdown-css): a
coloured bar on the left, the title in that colour with its icon."
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (with-current-buffer (+test-md--source)
        (goto-char (point-max))
        (insert "\n> [!CAUTION]\n> Careful there.\n"))
      (should (+test-wait-for (lambda () (+test-md--has preview-window "Careful there")) 5))
      (let ((style (+test-wait-for
                    (lambda ()
                      (let ((style (+test-md--js preview-window "(function(){var a=document.querySelector('.markdown-alert-caution'); if(!a) return ''; var s=getComputedStyle(a), t=getComputedStyle(a.querySelector('.markdown-alert-title')), i=a.querySelector('.markdown-alert-title svg'); return [s.borderLeftStyle, s.borderLeftColor, t.color, i ? i.getBoundingClientRect().width : 0].join('|');})()")))
                        (and (string-prefix-p "solid" style) style)))
                    10)))
        (should style)
        (pcase-let ((`(,_ ,bar ,title ,icon) (split-string style "|")))
          ;; Red, the bar and the title (GitHub's caution colours, a shade
          ;; apart).
          (dolist (colour (list bar title))
            (should (string-match "rgb(\\([0-9]+\\), \\([0-9]+\\), \\([0-9]+\\))" colour))
            (should (> (string-to-number (match-string 1 colour))
                       (+ 100 (string-to-number (match-string 2 colour))))))
          (should (= (string-to-number icon) 16)))))))

(ert-deftest e2e-markdown/updates-as-you-type ()
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (with-current-buffer (+test-md--source)
        (goto-char (point-max))
        (insert "\nTYPED just now\n"))
      ;; After 0.3 s without typing.
      (should (+test-wait-for (lambda () (+test-md--has preview-window "TYPED just now")) 5))
      ;; Swapped in, not reloaded: the same page.
      (should (equal (+test-md--js preview-window "location.href")
                     (+my/webkit-file-url (buffer-local-value '+md-preview--file (+test-md--source))))))))

;; ====== A NARROW PANE ======

(ert-deftest e2e-markdown/a-narrow-pane-fits-the-page ()
  "At 25 columns: a formula wider than the pane scrolls in its own box (the
page doesn't), inline math as it was; the text has most of the width, a list
item five levels deep still 40 px. At the usual width, the padding as ever."
  (+test-md
    (let ((md (find-file (+test-file "md/narrow.md"
                                     (concat "# Narrow\n\nInline $x^2$ math.\n\n"
                                             "$$\n\\sum_{i=1}^{n} \\frac{a_i + b_i + c_i + d_i + e_i + f_i}"
                                             "{x_i^2 + y_i^2 + z_i^2 + w_i^2} = \\int_0^\\infty e^{-t^2} dt\n$$\n\n"
                                             "- one\n  - two\n    - three\n      - four\n"
                                             "        - five words in the fifth level\n")))))
      (markdown-mode)
      (let ((this-command '+my/markdown-preview-toggle))
        (+my/markdown-preview-toggle))
      (let* ((window (get-buffer-window (buffer-local-value '+md-preview--buffer md)))
             (js (lambda (script) (+test-md--js window script))))
        (should (+test-md--ready window))
        (should (+test-wait-for (lambda () (equal (funcall js "getComputedStyle(document.body).paddingLeft") "28px")) 5))
        ;; 25 columns of text (a scroll bar besides, in emacs -Q).
        (window-resize window (- 25 (window-body-width window)) t)
        (should (= (window-body-width window) 25))
        (should (+test-wait-for
                 (lambda () (<= (string-to-number (funcall js "String(innerWidth)")) (+ (window-body-width window t) 2)))
                 3))
        (should (+test-wait-for (lambda () (equal (funcall js "getComputedStyle(document.body).paddingLeft") "10px")) 3))
        ;; The formula: wider than the pane, scrolled in its box.
        (should (<= (string-to-number (funcall js "String(document.documentElement.scrollWidth)"))
                    (string-to-number (funcall js "String(innerWidth)"))))
        (should (equal (funcall js "(function(b){ return String(b.scrollWidth > b.clientWidth); })(document.querySelector('math[display=block]').parentElement)")
                       "true"))
        ;; Its start shown (not cut on the left), its end scrolled to.
        (should (equal (funcall js "(function(m){ return String(m.querySelector('semantics > *').getBoundingClientRect().left >= m.parentElement.getBoundingClientRect().left - 1); })(document.querySelector('math[display=block]'))")
                       "true"))
        (should (equal (funcall js "(function(b){ b.scrollLeft = 50; return String(b.scrollLeft > 0); })(document.querySelector('math[display=block]').parentElement)")
                       "true"))
        (should-not (equal (funcall js "getComputedStyle(document.querySelector('math[display=inline]')).display") "block"))
        ;; The text's width; the list's deepest item.
        (should (>= (string-to-number
                     (funcall js "(function(s){ return String(document.body.clientWidth - parseFloat(s.paddingLeft) - parseFloat(s.paddingRight)); })(getComputedStyle(document.body))"))
                    150))
        (should (>= (string-to-number
                     (funcall js "String(Math.min.apply(null, [...document.querySelectorAll('li')].map(l => l.getBoundingClientRect().width)))"))
                    40))
        (should (equal (funcall js "String(document.querySelectorAll('ul ul ul ul ul li').length)") "1"))))))

;; ====== LIGHT OR DARK ======

(ert-deftest e2e-markdown/light-or-dark-from-the-toolbar ()
  "The toolbar's Dark (beside a light theme: this Emacs's): the page dark at
once, its place kept; again: light, the theme's again."
  (+test-md
    (let ((+my/markdown-preview-look nil))
      (+test-md--open)
      (let* ((window (car (+test-md--windows)))
             (background (lambda () (+test-md--js window "getComputedStyle(document.body).backgroundColor")))
             (click (lambda (help)
                      (let* ((toolbar (with-selected-window window
                                        (eval (cadr (buffer-local-value 'header-line-format (+test-md--preview))) t)))
                             (pos (seq-find (lambda (i) (string-prefix-p help (or (get-text-property i 'help-echo toolbar) "")))
                                            (number-sequence 0 (1- (length toolbar))))))
                        (funcall (lookup-key (get-text-property pos 'local-map toolbar) [header-line mouse-1])
                                 (list 'mouse-1 (list window 'header-line '(0 . 0) 0)))))))
        (should (eq (+md-preview--theme-mode) 'light))
        (should (+test-wait-for (lambda () (equal (funcall background) "rgb(255, 255, 255)")) 10))
        (funcall click "Dark page")
        (should (eq +my/markdown-preview-look 'dark))
        (should (+test-wait-for (lambda () (equal (funcall background) "rgb(13, 17, 23)")) 10))
        (should (+test-md--has window "Paragraph 40 of the second part"))
        (funcall click "Dark page")
        (should-not +my/markdown-preview-look)
        (should (+test-wait-for (lambda () (equal (funcall background) "rgb(255, 255, 255)")) 10))))))

;; ====== SPLITS ======

(ert-deftest e2e-markdown/split-both-panes-show-it ()
  "The preview's window split: the new pane shows the page too (a view of
its own, at the cursor's line), the preview still in its file's pane;
typing reaches both; the new pane closed, its view goes, the preview
stays, beside its file again."
  (+test-md
    (+test-md--open)
    (with-current-buffer (+test-md--source)
      (goto-char (point-min))
      (forward-line 60)
      (+md-preview--post-command-h))
    (with-selected-window (car (+test-md--windows))
      (split-window-below))
    ;; The window change: the preview beside its file again.
    (should (+test-wait-for (lambda ()
                              (redisplay t)
                              (and (= (length (+test-md--windows)) 2)
                                   (seq-find #'+my/attached-window-p (+test-md--windows))))
                            3))
    (let* ((attached (seq-find #'+my/attached-window-p (+test-md--windows)))
           (other (seq-find (lambda (window) (not (+my/attached-window-p window))) (+test-md--windows))))
      (should (eq (window-buffer (window-prev-sibling attached)) (+test-md--source)))
      (should (+test-md--ready attached))
      (should (+test-md--ready other))
      (should (= (+test-messages "share an xwidget") 0))
      ;; The new view at the cursor's line too.
      (should (+test-wait-for (lambda () (> (+test-md--scroll-y other) 500)) 3))
      ;; Typing reaches both.
      (with-current-buffer (+test-md--source)
        (goto-char (point-max))
        (insert "\nBOTH panes\n")
        (+md-preview--update (current-buffer)))
      (should (+test-wait-for (lambda () (and (+test-md--has attached "BOTH panes")
                                              (+test-md--has other "BOTH panes")))
                              5))
      ;; One closed: its view goes (a second after, later on a busy runner),
      ;; the preview stays.
      (delete-window other)
      (let ((views (lambda () (buffer-local-value '+my/webkit--views (+test-md--preview)))))
        (unless (+test-wait-for (lambda () (= (length (funcall views)) 1)) 5)
          (ert-fail (list "the closed pane's view stayed" :views (funcall views)
                          :windows (+test-md--windows) :tidy +my/webkit--tidy-timer))))
      (should +md-preview-mode)
      ;; Below its file in the half the split left it, beside it again in
      ;; the whole pane, once the resizing stops, showing the page.
      (should (+test-wait-for (lambda ()
                                (redisplay t)
                                (let ((window (car (+test-md--windows))))
                                  (and window (window-combined-p window t))))
                              3))
      (should (+test-md--ready (car (+test-md--windows))))
      (should (+test-md--has (car (+test-md--windows)) "BOTH panes")))))

;; ====== LINKS ======

(defun +test-md--click (window selector)
  (+test-md--js window (format "document.querySelector(%S).click(); 'ok'" selector)))

(ert-deftest e2e-markdown/a-heading-link-scrolls-there ()
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (+test-md--click preview-window "a[href=\"#second-part\"]")
      (should (+test-wait-for (lambda () (> (+test-md--scroll-y preview-window) 1000)) 3))
      (+test-sleep 0.3)
      (should-not +test-browsed)
      (should (string-suffix-p ".html" (+test-md--js preview-window "location.href"))))))

(defmacro +test-md--never-left (&rest body)
  "BODY, then WebKit never having left the preview's page for a link: the
page said it, Emacs followed it (doom-tpkp: WebKit followed it, then went
back, a file's link only once the preview, hidden meanwhile, showed again)."
  (declare (indent 0))
  `(let ((left 0))
     (cl-letf* ((link-out (symbol-function '+my/webkit--link-out))
                ((symbol-function '+my/webkit--link-out)
                 (lambda (&rest args) (cl-incf left) (apply link-out args))))
       ,@body)
     (should (= left 0))))

(ert-deftest e2e-markdown/a-file-link-opens-in-the-file-s-pane ()
  "A link to a file: opened in the Markdown file's pane, a tab over it, the
preview hidden with its file (still on); the Markdown file's tab back, the
preview back, its page doc.md's at once. WebKit never left it."
  (+test-md
    (+test-md--never-left
      (let ((source-window (selected-window)))
        (+test-md--open)
        (let ((preview-window (car (+test-md--windows))))
          (+test-md--click preview-window "a[href=\"other.md\"]")
          (should (+test-wait-for (lambda () (get-file-buffer +test-md--other)) 5))
          (should (eq (window-buffer source-window) (get-file-buffer +test-md--other)))
          (should (eq (selected-window) source-window))
          (should (+test-wait-for (lambda () (redisplay t) (null (+test-md--windows))) 3))
          (should (buffer-local-value '+md-preview-mode (+test-md--source)))
          (should-not +test-browsed)
          ;; Back to doc.md: the preview back, on its page, showing doc.md.
          (switch-to-buffer (+test-md--source))
          (should (+test-wait-for (lambda () (redisplay t) (+test-md--windows)) 3))
          (setq preview-window (car (+test-md--windows)))
          (should (eq (window-prev-sibling preview-window) source-window))
          (should (+test-md--ready preview-window))
          (should (string-suffix-p ".html" (+test-md--js preview-window "location.href")))
          (should (+test-md--has preview-window "Paragraph 40 of the second part")))))))

(ert-deftest e2e-markdown/a-web-link-opens-in-the-browser ()
  "A web link: opened in the browser; the preview stays on its page, with the
Markdown as it is now. WebKit never left it."
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (with-current-buffer (+test-md--source)
        (goto-char (point-max))
        (insert "\nTYPED before the link\n")
        (+md-preview--update (current-buffer)))
      (should (+test-wait-for (lambda () (+test-md--has preview-window "TYPED before the link")) 5))
      (+test-md--never-left
        (+test-md--click preview-window "a[href^=\"https\"]")
        (should (+test-wait-for (lambda () +test-browsed) 5))
        (should (equal +test-browsed '("https://example.com/page")))
        (+test-sleep 0.5)
        (should (+test-md--ready preview-window))
        (should (string-suffix-p ".html" (+test-md--js preview-window "location.href")))
        (should (+test-md--has preview-window "TYPED before the link"))))))

(ert-deftest e2e-markdown/the-hand-over-a-link ()
  "The mouse over a link: Emacs shows the hand (it drew its I-beam over the
whole page, links too); over the text, the I-beam again."
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows))))
      (cl-flet ((hover (selector)
                  (+test-md--js preview-window
                                (format "document.querySelector(%S).dispatchEvent(new MouseEvent('mousemove',{bubbles:true})); 'ok'"
                                        selector))
                  (cl-letf (((symbol-function 'mouse-pixel-position)
                             (lambda () (cons (window-frame preview-window) (cons 1 1))))
                            ((symbol-function 'window-at-x-y) (lambda (&rest _) preview-window)))
                    (+my/webkit--watch))
                  (with-current-buffer (+test-md--preview)
                    (get-text-property (point-min) 'pointer))))
        (should (eq (hover "a[href^=\"https\"]") 'hand))
        (should (eq (hover "p") 'text))
        (should (eq (hover "a[href=\"other.md\"]") 'hand))))))

;; ====== KEYS ======

(ert-deftest e2e-markdown/keys-in-the-preview ()
  (+test-md
    (+test-md--open)
    (let ((preview-window (car (+test-md--windows)))
          (kill-ring nil))
      (select-window preview-window)
      (should (eq (key-binding "j") #'+my/webkit-scroll-down))
      (execute-kbd-macro "jj")
      (should (+test-wait-for (lambda () (= (+test-md--scroll-y preview-window) (* 2 +my/webkit-scroll-step))) 3))
      (execute-kbd-macro "G")
      (should (+test-wait-for (lambda () (> (+test-md--scroll-y preview-window) 2000)) 3))
      (execute-kbd-macro "gg")
      (should (+test-wait-for (lambda () (= (+test-md--scroll-y preview-window) 0)) 3))
      ;; y copies the page's selection.
      (+test-md--js preview-window "var r = document.createRange(); r.selectNodeContents(document.querySelector('h1'));
var s = getSelection(); s.removeAllRanges(); s.addRange(r); 'ok'")
      (execute-kbd-macro "y")
      (should (+test-wait-for (lambda () kill-ring) 3))
      (should (equal (string-trim (car kill-ring)) "First part")))))

;; ====== CLOSING ======

(ert-deftest e2e-markdown/q-in-the-preview-turns-it-off ()
  (+test-md
    (+test-md--open)
    (let ((file (buffer-local-value '+md-preview--file (+test-md--source)))
          (preview (+test-md--preview)))
      (should (file-exists-p file))
      (select-window (car (+test-md--windows)))
      (+test-sleep 0.2)
      (execute-kbd-macro "q")
      (should-not (buffer-live-p preview))
      ;; Its pane closed, as SPC m p closes it.
      (should (equal (mapcar #'window-buffer (window-list)) (list (+test-md--source))))
      (with-current-buffer (+test-md--source)
        (should-not +md-preview-mode)
        (should-not +md-preview--file))
      (should-not (file-exists-p file)))))

(ert-deftest e2e-markdown/spc-m-p-again-closes-it ()
  (+test-md
    (+test-md--open)
    (let ((preview (+test-md--preview))
          (file (buffer-local-value '+md-preview--file (+test-md--source))))
      (+test-sleep 0.2)
      (+my/markdown-preview-toggle)
      (should-not +md-preview-mode)
      (should-not (buffer-live-p preview))
      (should-not (file-exists-p file))
      (should (= (length (window-list)) 1))
      ;; And again: a new preview.
      (let ((this-command '+my/markdown-preview-toggle))
        (+my/markdown-preview-toggle))
      (should (+test-md--ready (car (+test-md--windows)))))))

(ert-deftest e2e-markdown/closing-the-file-closes-the-preview ()
  (+test-md
    (+test-md--open)
    (let ((preview (+test-md--preview))
          (file (buffer-local-value '+md-preview--file (+test-md--source))))
      (+test-sleep 0.2)
      (kill-buffer (+test-md--source))
      (should-not (buffer-live-p preview))
      (should-not (file-exists-p file)))))

(ert-deftest e2e-markdown/off-while-its-page-loads ()
  "Turned off at once: nothing left (no view, no cover, no file), no crash."
  (+test-md
    (find-file +test-md--doc)
    (markdown-mode)
    ;; The notice closed (its ✕; it stays with the preview): its frame
    ;; isn't the cover counted below.
    (+my/banner-close 'markdown-preview)
    (let ((this-command '+my/markdown-preview-toggle))
      (+my/markdown-preview-toggle))
    (let ((preview (+test-md--preview))
          (file +md-preview--file))
      (+test-sleep 0.15)                  ; the view made, loading
      (+my/markdown-preview-toggle)
      (should-not (buffer-live-p preview))
      (should-not (file-exists-p file))
      (+test-sleep 2.2)                   ; past the cover's 2 s
      (should (= (+test-visible-frames) 1)))))

;; ====== THE THEME ======

(defun +test-md--theme-loaded (mode)
  "A theme of MODE (dark or light) loaded, as Doom runs its hook: from
`enable-theme-functions', in a temp buffer."
  (cl-letf* ((frame-parameter (symbol-function 'frame-parameter))
             ((symbol-function 'frame-parameter)
              (lambda (frame parameter)
                (if (eq parameter 'background-mode)
                    mode
                  (funcall frame-parameter frame parameter)))))
    (with-temp-buffer
      (run-hooks 'doom-load-theme-hook))))

(ert-deftest e2e-markdown/a-theme-change-repaints-the-page ()
  "A dark theme, then a light one: the open page follows each (its scheme,
its background, GitHub's stylesheets), as does the pane around it."
  (+test-md
    (+test-md--open)
    (let ((window (car (+test-md--windows))))
      (+test-md--theme-loaded 'dark)
      (should (+test-wait-for
               (lambda ()
                 (equal (+test-md--js window "getComputedStyle(document.documentElement).backgroundColor")
                        "rgb(13, 17, 23)"))
               3))
      (should (equal (+test-md--js window "document.getElementById('md-scheme').content") "dark"))
      (should (equal (+test-md--js window "(function(){var l=[...document.querySelectorAll('link[id^=md-css]')];return String(l.some(x => /github-markdown-dark/.test(x.href)) && l.every(x => !/-light/.test(x.href)))})()")
                     "true"))
      (+test-md--theme-loaded 'light)
      (should (+test-wait-for
               (lambda ()
                 (equal (+test-md--js window "getComputedStyle(document.documentElement).backgroundColor")
                        "rgb(255, 255, 255)"))
               3))
      (should (equal (+test-md--js window "document.getElementById('md-scheme').content") "light"))
      (should (equal (+test-md--js window "(function(){var l=[...document.querySelectorAll('link[id^=md-css]')];return String(l.some(x => /github-markdown-light/.test(x.href)) && l.every(x => !/-dark/.test(x.href)))})()")
                     "true"))
      (with-current-buffer (+test-md--preview)
        (let ((remaps (seq-filter (lambda (spec) (and (consp spec) (plist-member spec :background)))
                                  (alist-get 'default face-remapping-alist))))
          (should (equal (mapcar (lambda (spec) (plist-get spec :background)) remaps) '("#ffffff"))))))))
