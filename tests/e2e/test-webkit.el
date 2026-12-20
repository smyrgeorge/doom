;;; tests/e2e/test-webkit.el -*- lexical-binding: t; -*-
;; config/webkit.el in a GUI Emacs, with real WebKit views: a page per window,
;; splits, spare and kept views, links out, JavaScript, the title read, copy,
;; scrolling, the reading place kept as a pane is resized, closing.
;; run.sh: slow (~30 s beside the others: started first).

(+test-load "config/emacs" "config/webkit")

;; ====== A TEST PAGE ======

(defconst +test-webkit--html
  "<!doctype html><html><head><meta charset=\"utf-8\"><title>loading</title>
<style>body{margin:0;background:#123456;color:#eee;font:16px sans-serif}</style></head>
<body><p id=\"text\">Some text to select</p>
<p><a id=\"web\" href=\"https://example.com/x\">web</a>
<a id=\"file\" href=\"other.html\">file</a>
<a id=\"anchor\" href=\"#bottom\">anchor</a></p>
<div style=\"height:3000px\"></div><p id=\"bottom\">bottom</p>
<script>
function say(){ document.title = 'tp ' + JSON.stringify({y: Math.round(scrollY), w: innerWidth}); }
addEventListener('scroll', say); addEventListener('resize', say); say();
</script></body></html>")

(defvar +test-webkit--page
  (progn (+test-file "page/other.html" "<p>other</p>")
         (+test-file "page/index.html" +test-webkit--html)))

(defvar +test-webkit--watched nil
  "(WINDOW . STATE) the watch function was called with, the latest first.")

(defvar +test-webkit--loaded nil
  "The xwidgets whose page loaded, the latest first.")

(defvar +test-webkit--long
  (+test-file "page/long.html"
              (concat "<!doctype html><html><head><meta charset=\"utf-8\"><title>tp {\"long\":1}</title>"
                      "<style>body{margin:0 1em;font:16px sans-serif}</style></head><body>"
                      (mapconcat (lambda (n)
                                   (format "<p id=\"p%d\">%d. %s</p>" n n
                                           (string-join (make-list (+ 30 (% (* n 7) 40)) "Words to read") " ")))
                                 (number-sequence 1 120) "")
                      "</body></html>"))
  "A long text page: 120 paragraphs of text (p1...), to reflow.")

(defvar +test-webkit--file nil
  "The test page's file (nil: `+test-webkit--page').")

(defun +test-webkit--url (_window)
  (+my/webkit-file-url (or +test-webkit--file +test-webkit--page)))

(defun +test-webkit--watch (window xwidget)
  (push (cons window (+my/webkit-title-json xwidget "tp ")) +test-webkit--watched))

(defun +test-webkit--on-load (xwidget)
  (push xwidget +test-webkit--loaded))

(define-derived-mode +test-webkit-mode +my/webkit-mode "TestPage"
  "A test page in WebKit (config/webkit.el)."
  (setq-local +my/webkit-url-function #'+test-webkit--url
              +my/webkit-watch-function #'+test-webkit--watch
              +my/webkit-background "#123456")
  (add-hook '+my/webkit-load-functions #'+test-webkit--on-load nil t))

;; ====== HELPERS ======

(defun +test-webkit--open ()
  "The test page, in the selected window, loaded."
  (let ((buffer (get-buffer-create "*test page*")))
    (switch-to-buffer buffer)
    (unless (derived-mode-p '+test-webkit-mode)
      (+test-webkit-mode))
    (should (+test-webkit--loaded-in (selected-window)))
    buffer))

(defun +test-webkit--state (xwidget)
  (+my/webkit-title-json xwidget "tp "))

(defun +test-webkit--loaded-in (window &optional timeout)
  "WINDOW's view, once drawn there with its page loaded (its title said)."
  (+test-wait-for
   (lambda ()
     (with-current-buffer (window-buffer window)
       (let ((xwidget (+my/webkit-xwidget window)))
         (and xwidget
              (xwidget-view-lookup xwidget window)
              (+test-webkit--state xwidget)
              xwidget))))
   (or timeout 10)))

(defun +test-webkit--views (&optional buffer)
  (length (buffer-local-value '+my/webkit--views (or buffer (get-buffer "*test page*")))))

(defun +test-webkit--settle ()
  "Wait for the closed windows' views to go (a second after windows change)."
  (+test-sleep 1.4))

(defmacro +test-webkit (&rest body)
  "BODY from one window, the test page's buffer killed after (its views
closed)."
  (declare (indent 0))
  `(progn
     (+test-needs-webkit)
     (+test-with-reset
     (setq +test-webkit--watched nil
           +test-webkit--loaded nil
           +test-browsed nil)
     (+test-clear-messages)
     ,@body
     ;; Nothing left pending in WebKit when the views close.
     (+test-sleep 0.2))))

(defun +test-webkit--shares ()
  (+test-messages "share an xwidget"))

;; ====== VIEWS ======

(ert-deftest e2e-webkit/a-view-loads-in-the-window ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (should (equal (xwidget-size-request xwidget)
                     (list (xwidget-window-inside-pixel-width (selected-window))
                           (xwidget-window-inside-pixel-height (selected-window)))))
      (should (= (+test-webkit--views) 1))
      ;; The cover is gone once loaded.
      (should (+test-wait-for (lambda () (= (+test-visible-frames) 1)) 3))
      (should (memq xwidget +test-webkit--loaded)))))

(ert-deftest e2e-webkit/the-cover-has-the-page-colour ()
  (+test-webkit
    (let ((colours nil))
      (advice-add '+my/webkit--cover :after
                  (lambda (_window xwidget)
                    (when-let* ((cover (xwidget-get xwidget 'cover)))
                      (push (frame-parameter (car cover) 'background-color) colours)))
                  '((name . +test-cover)))
      (unwind-protect (+test-webkit--open)
        (advice-remove '+my/webkit--cover '+test-cover))
      (should (equal colours '("#123456"))))))

(defconst +test-webkit--slow-html
  "<!doctype html><html><head><title>slow</title><style>body{background:#123456}</style></head>
<body><p>slow</p><script>var t = Date.now(); while (Date.now() - t < 1500) {}</script></body></html>"
  "A page taking 1.5 s to load.")

(define-derived-mode +test-webkit-slow-mode +test-webkit-mode "SlowPage"
  "A test page loading slowly."
  (setq-local +my/webkit-url-function
              (lambda (_window)
                (+my/webkit-file-url (+test-file "page/slow.html" +test-webkit--slow-html)))))

(defun +test-webkit--frame-edges (frame)
  "FRAME's text area's edges, in its parent's."
  (let ((position (frame-position frame)))
    (list (car position) (cdr position)
          (+ (car position) (frame-text-width frame)) (+ (cdr position) (frame-text-height frame)))))

(ert-deftest e2e-webkit/the-cover-follows-its-pane-while-loading ()
  "Split while the page loads: its cover over the pane's text area as it is
now, the new neighbour not covered."
  (+test-webkit
    (let ((buffer (get-buffer-create "*slow page*"))
          (window (selected-window)))
      (switch-to-buffer buffer)
      (+test-webkit-slow-mode)
      (let ((cover (+test-wait-for
                    (lambda () (with-current-buffer buffer
                                 (when-let* ((xwidget (+my/webkit-xwidget window)))
                                   (car (xwidget-get xwidget 'cover)))))
                    3)))
        (should cover)
        (should (equal (+test-webkit--frame-edges cover) (window-inside-pixel-edges window)))
        (let ((right (split-window window nil 'right)))
          (set-window-buffer right "*scratch*")
          (should (+test-wait-for (lambda () (equal (+test-webkit--frame-edges cover)
                                                    (window-inside-pixel-edges window)))
                                  1))
          ;; Still loading, the neighbour uncovered.
          (should (frame-live-p cover))
          (should (<= (nth 2 (+test-webkit--frame-edges cover)) (car (window-inside-pixel-edges right)))))))))

(ert-deftest e2e-webkit/split-gives-each-window-its-own-view ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right))
           (a (+test-webkit--loaded-in left))
           (b (+test-webkit--loaded-in right)))
      (should a)
      (should b)
      (should-not (eq a b))
      (should (= (+test-webkit--views) 2))
      (should (= (+test-webkit--shares) 0))
      ;; Each as big as its window.
      (dolist (pair (list (cons left a) (cons right b)))
        (should (equal (xwidget-size-request (cdr pair))
                       (list (xwidget-window-inside-pixel-width (car pair))
                             (xwidget-window-inside-pixel-height (car pair)))))))))

(ert-deftest e2e-webkit/views-scroll-apart ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right))
           (a (+test-webkit--loaded-in left))
           (b (+test-webkit--loaded-in right)))
      (with-current-buffer "*test page*"
        (+my/webkit-execute "window.scrollTo(0, 500)" a))
      (should (+test-wait-for (lambda () (eql (plist-get (+test-webkit--state a) :y) 500)) 3))
      (should (eql (plist-get (+test-webkit--state b) :y) 0))
      ;; The selected window's view by default, all of them with t.
      (select-window right)
      (with-current-buffer "*test page*"
        (+my/webkit-execute "window.scrollTo(0, 200)"))
      (should (+test-wait-for (lambda () (eql (plist-get (+test-webkit--state b) :y) 200)) 3))
      (should (eql (plist-get (+test-webkit--state a) :y) 500))
      (with-current-buffer "*test page*"
        (+my/webkit-execute "window.scrollTo(0, 100)" t))
      (should (+test-wait-for (lambda () (and (eql (plist-get (+test-webkit--state a) :y) 100)
                                              (eql (plist-get (+test-webkit--state b) :y) 100)))
                              3)))))

(ert-deftest e2e-webkit/a-closed-window-s-view-goes-a-second-later ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right)))
      (should (+test-webkit--loaded-in right))
      (delete-window right)
      (+test-webkit--settle)
      (should (= (+test-webkit--views) 1))
      ;; The one left is as wide as the window again.
      (let ((xwidget (+my/webkit-xwidget left)))
        (should (+test-wait-for
                 (lambda () (equal (xwidget-size-request xwidget)
                                   (list (xwidget-window-inside-pixel-width left)
                                         (xwidget-window-inside-pixel-height left))))
                 3))))))

(ert-deftest e2e-webkit/a-deleted-frame-s-view-goes-a-second-later ()
  "A frame showing the page deleted: its view closed a second later, no
other window changing meanwhile."
  (+test-webkit
    (+test-webkit--open)
    (let ((frame (make-frame `((left . ,(frame-parameter nil 'left)) (top . ,(frame-parameter nil 'top))
                               (width . 60) (height . 15) (z-group . above)))))
      (unwind-protect
          (progn
            (set-window-buffer (frame-root-window frame) "*test page*")
            (should (+test-webkit--loaded-in (frame-root-window frame)))
            (should (= (+test-webkit--views) 2))
            ;; The tidying its making asked for, done.
            (should (+test-wait-for (lambda () (not +my/webkit--tidy-timer)) 3))
            (should (= (+test-webkit--views) 2))
            (delete-frame frame t)
            (+test-sleep 1.5)
            (should (= (+test-webkit--views) 1))
            (should (+my/webkit-xwidget (frame-root-window (selected-frame)))))
        (when (frame-live-p frame)
          (delete-frame frame t))))))

(ert-deftest e2e-webkit/a-layout-rebuilt-each-pane-keeps-its-place ()
  "The same layout made anew (new windows, as tiling's arrange makes them):
each pane keeps its own view and scroll place, the right one looked at
last."
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right))
           (a (+test-webkit--loaded-in left))
           (b (+test-webkit--loaded-in right)))
      (with-current-buffer "*test page*"
        (+my/webkit-execute "window.scrollTo(0, 500)" a)
        (+my/webkit-execute "window.scrollTo(0, 1500)" b))
      (should (+test-wait-for (lambda () (and (eql (plist-get (+test-webkit--state a) :y) 500)
                                              (eql (plist-get (+test-webkit--state b) :y) 1500)))
                              3))
      (select-window right)
      (+test-sleep 0.3)
      (window-state-put (window-state-get (frame-root-window) t) (frame-root-window))
      (let ((windows (window-list nil 'nomini (frame-first-window))))
        (should (= (length windows) 2))
        (should-not (memq left windows))
        (should (+test-wait-for
                 (lambda () (with-current-buffer "*test page*"
                              (seq-every-p #'+my/webkit-xwidget windows)))
                 3))
        (with-current-buffer "*test page*"
          (should (eq (+my/webkit-xwidget (car windows)) a))
          (should (eq (+my/webkit-xwidget (cadr windows)) b)))
        (should (eql (plist-get (+test-webkit--state a) :y) 500))
        (should (eql (plist-get (+test-webkit--state b) :y) 1500))
        (should (= (+test-webkit--views) 2))))))

(ert-deftest e2e-webkit/a-tab-away-and-back-keeps-the-view ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (with-current-buffer "*test page*"
        (+my/webkit-execute "window.scrollTo(0, 700)"))
      (should (+test-wait-for (lambda () (eql (plist-get (+test-webkit--state xwidget) :y) 700)) 3))
      (switch-to-buffer "*scratch*")
      (+test-sleep 0.3)
      (switch-to-buffer "*test page*")
      (should (eq (+test-webkit--loaded-in (selected-window)) xwidget))
      (should (eql (plist-get (+test-webkit--state xwidget) :y) 700))
      (+test-webkit--settle)
      (should (= (+test-webkit--views) 1)))))

(ert-deftest e2e-webkit/a-window-takes-a-spare-view ()
  "A window showing another buffer gives its view to a window that needs one."
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right))
           (a (+test-webkit--loaded-in left)))
      (should (+test-webkit--loaded-in right))
      (with-selected-window left (switch-to-buffer "*scratch*"))
      (let ((below (with-selected-window right (split-window-below))))
        (should (eq (+test-webkit--loaded-in below) a))
        (should (= (+test-webkit--views) 2))
        (should (= (+test-webkit--shares) 0))))))

(ert-deftest e2e-webkit/the-last-view-stays-for-the-next-window ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((right (split-window-right))
           (_ (+test-webkit--loaded-in right))
           (latest nil))
      (select-window right)
      (+test-sleep 0.3)                   ; the watch sees it looked at
      (setq latest (+my/webkit-xwidget right))
      (delete-other-windows)
      (switch-to-buffer "*scratch*")
      (+test-webkit--settle)
      (should (= (+test-webkit--views) 1))
      (with-current-buffer "*test page*"
        (should (eq (+my/webkit-xwidget) latest)))
      (switch-to-buffer "*test page*")
      (should (eq (+test-webkit--loaded-in (selected-window)) latest))
      (should (= (+test-webkit--shares) 0)))))

(ert-deftest e2e-webkit/no-view-in-a-child-frame ()
  "A child frame showing the page (a cover is one) gets no view of it."
  (+test-webkit
    (+test-webkit--open)
    (let ((child (with-current-buffer "*test page*"
                   (+my/childframe-make (selected-frame) "test"))))
      (unwind-protect
          (progn
            (set-window-dedicated-p (frame-root-window child) nil)
            (set-window-buffer (frame-root-window child) "*test page*")
            (make-frame-visible child)
            (+test-sleep 0.6)
            (should (= (+test-webkit--views) 1))
            (should-not (+my/webkit--view (frame-root-window child))))
        (delete-frame child t)))))

(ert-deftest e2e-webkit/killing-the-buffer-closes-its-views ()
  "Killing the buffer closes its views: one with an answer from its page on
its way (asked here) once it has come (see `+test-views-gone')."
  (+test-webkit
    (+test-webkit--open)
    (let ((right (split-window-right)))
      (should (+test-webkit--loaded-in right))
      (let ((xwidgets (with-current-buffer "*test page*" (+my/webkit-xwidgets))))
        (should (= (length xwidgets) 2))
        (should (+my/webkit-ask "document.title" #'ignore (car xwidgets)))
        (kill-buffer "*test page*")
        (should (+test-views-gone xwidgets))
        (should (= (+test-visible-frames) 1))))))

(ert-deftest e2e-webkit/another-mode-closes-the-views ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (with-current-buffer "*test page*"
        (fundamental-mode)
        (should-not +my/webkit--views)
        (should-not (get-text-property (point-min) 'display)))
      (should (+test-views-gone (list xwidget))))))

;; ====== LINKS OUT ======

(defun +test-webkit--click (xwidget id)
  (with-current-buffer "*test page*"
    (+my/webkit-execute (format "document.getElementById('%s').click()" id) xwidget)))

(ert-deftest e2e-webkit/a-web-link-goes-to-the-browser ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (+test-webkit--click xwidget "web")
      (should (+test-wait-for (lambda () +test-browsed) 5))
      (should (equal +test-browsed '("https://example.com/x")))
      ;; The view stays on (or comes back to) the page.
      (should (+test-wait-for
               (lambda () (string-suffix-p "index.html" (or (xwidget-webkit-uri xwidget) "")))
               5))
      (should (+test-webkit--loaded-in (selected-window))))))

(ert-deftest e2e-webkit/a-link-to-another-file-goes-out-too ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (+test-webkit--click xwidget "file")
      (should (+test-wait-for (lambda () +test-browsed) 5))
      (should (string-suffix-p "/page/other.html" (car +test-browsed)))
      (should (equal (+my/webkit-url-file (car +test-browsed))
                     (expand-file-name "page/other.html" +test-tmp)))
      (should (+test-wait-for
               (lambda () (string-suffix-p "index.html" (or (xwidget-webkit-uri xwidget) "")))
               5)))))

(ert-deftest e2e-webkit/an-anchor-in-the-page-stays ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (+test-webkit--click xwidget "anchor")
      (should (+test-wait-for (lambda () (> (or (plist-get (+test-webkit--state xwidget) :y) 0) 0)) 3))
      (+test-sleep 0.3)
      (should-not +test-browsed))))

(ert-deftest e2e-webkit/the-same-link-twice-opens-once ()
  "WebKit may report a link's load twice: the browser gets it once."
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window))))
      (+test-webkit--click xwidget "web")
      (should (+test-wait-for (lambda () +test-browsed) 5))
      (should (+test-webkit--loaded-in (selected-window)))
      (+test-webkit--click xwidget "web")
      (+test-sleep 1)
      (should (equal +test-browsed '("https://example.com/x"))))))

;; ====== WATCHING, JAVASCRIPT ======

(ert-deftest e2e-webkit/the-watch-sees-each-window-s-page ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right)))
      (should (+test-webkit--loaded-in right))
      (setq +test-webkit--watched nil)
      (+test-sleep 0.5)
      (let ((windows (delete-dups (mapcar #'car +test-webkit--watched))))
        (should (memq left windows))
        (should (memq right windows)))
      ;; Each with its own page's state (its width).
      (let ((left-state (cdr (assq left +test-webkit--watched)))
            (right-state (cdr (assq right +test-webkit--watched))))
        (should (natnump (plist-get left-state :w)))
        (should (natnump (plist-get right-state :w)))))))

(ert-deftest e2e-webkit/the-latest-looked-at-comes-first ()
  (+test-webkit
    (+test-webkit--open)
    (let* ((left (selected-window))
           (right (split-window-right)))
      (should (+test-webkit--loaded-in right))
      (select-window right)
      (+test-sleep 0.3)
      (with-current-buffer "*test page*"
        (should (eq (overlay-get (car +my/webkit--views) 'window) right)))
      (select-window left)
      (+test-sleep 0.3)
      (with-current-buffer "*test page*"
        (should (eq (overlay-get (car +my/webkit--views) 'window) left))))))

(ert-deftest e2e-webkit/copy-takes-the-page-s-selection ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window)))
          (kill-ring nil))
      (should (equal (+test-js xwidget "var r = document.createRange();
r.selectNodeContents(document.getElementById('text'));
var s = getSelection(); s.removeAllRanges(); s.addRange(r); String(s)")
                     "Some text to select"))
      (with-current-buffer "*test page*"
        (should (+my/webkit-copy)))
      (should (+test-wait-for (lambda () kill-ring) 3))
      (should (equal (car kill-ring) "Some text to select")))))

(ert-deftest e2e-webkit/copy-without-a-selection-says-so ()
  (+test-webkit
    (+test-webkit--open)
    (let ((kill-ring nil))
      (with-current-buffer "*test page*"
        (+my/webkit-copy))
      (should (+test-wait-for (lambda () (> (+test-messages "No text selected") 0)) 3))
      (should-not kill-ring))))

(ert-deftest e2e-webkit/scroll-commands ()
  (+test-webkit
    (+test-webkit--open)
    (let ((xwidget (+my/webkit-xwidget (selected-window)))
          (y (lambda (xw) (plist-get (+test-webkit--state xw) :y))))
      (with-current-buffer "*test page*"
        (+my/webkit-scroll-down 2))
      (should (+test-wait-for (lambda () (eql (funcall y xwidget) (* 2 +my/webkit-scroll-step))) 3))
      (with-current-buffer "*test page*"
        (+my/webkit-scroll-up))
      (should (+test-wait-for (lambda () (eql (funcall y xwidget) +my/webkit-scroll-step)) 3))
      (with-current-buffer "*test page*"
        (+my/webkit-bottom))
      (should (+test-wait-for (lambda () (> (funcall y xwidget) 2000)) 3))
      (with-current-buffer "*test page*"
        (+my/webkit-top))
      (should (+test-wait-for (lambda () (eql (funcall y xwidget) 0)) 3))
      (with-current-buffer "*test page*"
        (+my/webkit-half-screen-down))
      (should (+test-wait-for (lambda () (> (funcall y xwidget) 100)) 3)))))

(defconst +test-webkit--top-js
  "(() => { const p = [...document.querySelectorAll('p')].find((p) => p.getBoundingClientRect().bottom > 0);
  const box = p.getBoundingClientRect();
  return JSON.stringify({id: p.id, part: -box.top / box.height, y: scrollY, w: innerWidth}); })()"
  "The paragraph at the page's top, how far into it the top is (0: its top).")

(defun +test-webkit--top (xwidget)
  (json-parse-string (+test-js xwidget +test-webkit--top-js) :object-type 'plist))

(defun +test-webkit--scrolled (xwidget script id)
  "XWIDGET's page scrolled by SCRIPT, once its reading place has taken it in:
the paragraph ID kept (nil: at the very top, none). WebKit tells a page it's
scrolled when it next draws it, a moment after in the tests' frame (the app
not in front, its frame off the screen): a resize first would put back the
place before."
  (+test-js xwidget script)
  (should (+test-wait-for
           (lambda () (equal (+test-js xwidget "String((emacsPlace.anchor() || {}).id || '')") (or id "")))
           5)))

(defun +test-webkit--resized (xwidget width &optional id)
  "XWIDGET's page once WIDTH pixels wide, laid out and scrolled: with ID, once
that paragraph is at its top (a page is told it's resized when WebKit next
draws it), else a moment after."
  (should (+test-wait-for (lambda () (= (plist-get (+test-webkit--top xwidget) :w) width)) 5))
  (if id
      (+test-wait-for (lambda () (equal (plist-get (+test-webkit--top xwidget) :id) id)) 5)
    (+test-sleep 0.3)))

(ert-deftest e2e-webkit/the-reading-place-kept-as-the-pane-is-resized ()
  "A long text page, a paragraph at its top (or 40% of one), the pane narrowed
to 40 columns and widened again: the same paragraph at its top each time (its
text laid out anew, the scroll in pixels other); at the very top, the top."
  (+test-webkit
    (let ((+test-webkit--file +test-webkit--long))
      (+test-webkit--open)
      (let* ((pane (selected-window))
             (wide (window-body-width pane t))
             (xwidget (+my/webkit-xwidget pane)))
        (pcase-dolist (`(,id ,part) '(("p60" 0) ("p30" 0.4)))
          (+test-webkit--scrolled xwidget (format "(() => { const p = document.getElementById('%s');
  scrollTo(0, p.offsetTop + %s * p.offsetHeight); return 'ok'; })()" id part)
                                  id)
          (let ((y (plist-get (+test-webkit--top xwidget) :y)))
            (should (equal (plist-get (+test-webkit--top xwidget) :id) id))
            (let ((other (split-window pane 40 'right)))
              (+test-webkit--resized xwidget (window-body-width pane t) id)
              (let ((top (+test-webkit--top xwidget)))
                (should (equal (list id (plist-get top :id)) (list id id)))
                ;; Laid out anew: the place in pixels is another.
                (should (> (plist-get top :y) (* 1.5 y)))
                (should (< (abs (- (plist-get top :part) part)) 0.1)))
              (delete-window other))
            (+test-webkit--resized xwidget wide id)
            (let ((top (+test-webkit--top xwidget)))
              (should (equal (list id (plist-get top :id)) (list id id)))
              (should (< (abs (- (plist-get top :part) part)) 0.1)))))
        ;; At the very top: the top.
        (+test-webkit--scrolled xwidget "(() => { scrollTo(0, 0); return 'ok'; })()" nil)
        (let ((other (split-window pane 40 'right)))
          (+test-webkit--resized xwidget (window-body-width pane t))
          (should (eql (plist-get (+test-webkit--top xwidget) :y) 0))
          (delete-window other))))))

(ert-deftest e2e-webkit/the-reading-place-kept-when-scrolled-before-resized ()
  "The pane widened back from 40 columns, a paragraph at its top: its scroll in
pixels past the page's end, WebKit clamps it, and says that scroll before it
says the resize (as it does under load). The same paragraph at its top: the
place is put back at that scroll, not taken. The resize is held back from the
page's place here (a listener before it stopping it), then let through."
  (+test-webkit
    (let ((+test-webkit--file +test-webkit--long))
      (+test-webkit--open)
      (let* ((pane (selected-window))
             (wide (window-body-width pane t))
             (xwidget (+my/webkit-xwidget pane)))
        (+test-webkit--scrolled xwidget "(() => { const p = document.getElementById('p60');
  scrollTo(0, p.offsetTop); return 'ok'; })()" "p60")
        (let ((other (split-window pane 40 'right)))
          (+test-webkit--resized xwidget (window-body-width pane t) "p60")
          (should (equal (plist-get (+test-webkit--top xwidget) :id) "p60"))
          (+test-js xwidget (format "(() => {
  window.held = 0; window.clamped = false;
  window.hold = (event) => { held++; event.stopImmediatePropagation(); };
  addEventListener('resize', hold, true);
  addEventListener('scroll', () => { if (innerWidth === %d) clamped = true; });
  return 'ok'; })()" wide))
          (delete-window other))
        ;; Its resize held back, and its scroll clamped as it's laid out anew.
        (should (+test-wait-for (lambda () (equal (+test-js xwidget "String(held > 0 && clamped)") "true")) 5))
        (+test-js xwidget "(() => { removeEventListener('resize', hold, true);
  dispatchEvent(new Event('resize')); return 'ok'; })()")
        (+test-webkit--resized xwidget wide "p60")
        (let ((top (+test-webkit--top xwidget)))
          (should (equal (list "p60" (plist-get top :id)) '("p60" "p60")))
          (should (< (abs (plist-get top :part)) 0.1)))))))

(ert-deftest e2e-webkit/point-stays-at-the-start ()
  (+test-webkit
    (+test-webkit--open)
    (with-current-buffer "*test page*"
      (should (= (point) (point-min)))
      (should (= (window-start) (point-min)))
      (should buffer-read-only))))
