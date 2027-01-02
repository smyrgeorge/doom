;;; $DOOMDIR/config/markdown/preview.el -*- lexical-binding: t; -*-
;; The preview's pane and its mode. Loaded from config/markdown.el.

;; THE PREVIEW'S PANE
;; A WebKit page (config/webkit.el) in the page's colour (also its cover while
;; a view loads: its stylesheet comes from a CDN), each new view written anew
;; from the Markdown as it is, then scrolled to the cursor's line.
(defun +md-preview--url (_window)
  "The page a new view of the preview loads (see VIEWS in config/webkit/views.el),
written anew: the Markdown as it is now."
  (let ((src +md-preview--source))
    (when (buffer-live-p src)
      (with-current-buffer src
        (let ((page (+md-preview--page (+md-preview--fragment))))
          (with-temp-file +md-preview--file
            (insert page)))
        (+my/webkit-file-url +md-preview--file)))))

(defun +md-preview--loaded (xwidget)
  "XWIDGET's page has loaded: the Markdown as it is now (back from a link,
WebKit loads the page's file again, as it was written), at the cursor's
line."
  (let ((src +md-preview--source))
    (when (buffer-live-p src)
      (+my/webkit-execute (with-current-buffer src (+md-preview--update-script))
                          xwidget))))

(defun +md-preview--follow (url)
  "A link out of the preview, to URL: a file opens in Emacs, in the Markdown
file's pane (else beside the preview); anything else in the browser."
  (if (not (string-prefix-p "file:" url))
      (browse-url url)
    (let ((file (+my/webkit-url-file url))
          (window (and (buffer-live-p +md-preview--source)
                       (get-buffer-window +md-preview--source))))
      (if (not window)
          (find-file-other-window file)
        (select-window window)
        (find-file file)))))

(defun +md-preview--watch (window xwidget)
  "WINDOW shows XWIDGET's view of the preview: the mouse pointer its page
wants (see `+md-preview--pointer-js'), the hand over a link; a link clicked
there followed, once (after this watch: following changes the windows)."
  (when-let* ((state (+my/webkit-title-json xwidget "mdp ")))
    (+my/webkit-pointer window (if (equal (plist-get state :cursor) "hand") 'hand 'text))
    (when-let* ((at (plist-get state :at))
                (url (plist-get state :link))
                ((not (equal at (xwidget-get xwidget '+md-preview-link-at)))))
      (xwidget-put xwidget '+md-preview-link-at at)
      (let ((preview (current-buffer)))
        (run-at-time 0 nil (lambda ()
                             (when (buffer-live-p preview)
                               (with-current-buffer preview
                                 (+md-preview--follow url)))))))))

(defvar +md-preview-mode)               ; below
(declare-function +md-preview--notice-hide "notice")
(declare-function +md-preview--notice-restore "notice")

(defvar +md-preview--quiet nil
  "Non-nil while the preview goes with its Markdown buffer (killed, its mode
set again): its notice not shown again.")

(defun +md-preview--hidden-h ()
  "The preview's window closed (SPC w d in it): hidden, still on; its file's
notice back (config/emacs/attached.el's `+my/attached-hidden-hook')."
  (let ((src +md-preview--source))
    (when (buffer-live-p src)
      (with-current-buffer src
        (+md-preview--notice-restore)))))

(defun +md-preview--closed-h ()
  "The preview's pane closed (q, its tab's ✕...): its Markdown buffer's
preview off."
  (let ((preview (current-buffer))
        (src +md-preview--source))
    (when (buffer-live-p src)
      (with-current-buffer src
        (when (and +md-preview-mode (eq +md-preview--buffer preview))
          (setq +md-preview--buffer nil)  ; it's going already
          (+md-preview-mode -1))))))

(define-derived-mode +md-preview-page-mode +my/webkit-mode "Preview"
  "A Markdown buffer's live preview, in WebKit (see `+md-preview-mode').

\\{+md-preview-page-mode-map}"
  (setq-local +my/webkit-url-function #'+md-preview--url
              +my/webkit-background #'+md-preview--page-color
              +my/webkit-link-function #'+md-preview--follow
              +my/webkit-watch-function #'+md-preview--watch
              +my/webkit-own-pointer t)
  (add-hook '+my/webkit-load-functions #'+md-preview--loaded nil t)
  (add-hook '+my/attached-hidden-hook #'+md-preview--hidden-h nil t)
  ;; Its toolbar (markdown/toolbar.el).
  (when +my/markdown-preview-toolbar
    (setq-local header-line-format '(:eval (+md-preview--toolbar))))
  ;; What the views don't cover, in the page's colour.
  (+md-preview--paint-background)
  (add-hook 'kill-buffer-hook #'+md-preview--closed-h nil t))

(defun +md-preview--display (preview)
  "Show PREVIEW in its Markdown file's pane (config/emacs/attached.el): on
its right when the pane is wide enough for both
\(`+my/markdown-preview-min-width' columns each), else below it. The cursor
stays in the Markdown buffer: the preview follows it."
  (let* ((source (buffer-local-value '+md-preview--source preview))
         (window (+my/attached-show preview source '+my/markdown-preview-min-width)))
    ;; On screen: its notice hidden until it's closed.
    (when window
      (with-current-buffer source
        (+md-preview--notice-hide)))
    window))

(defun +md-preview--kill (preview)
  "PREVIEW killed: its window in its file's pane closes, its room back to
the file; a pane it was switched to (not its file's) shows what it showed
before, or closes if made for it. SPC m p and q close it so, the same."
  (+my/attached-close preview)
  (let ((kill-buffer-quit-windows t)
        (kill-buffer-query-functions nil))
    (kill-buffer preview)))

(defun +my/markdown-preview-quit ()
  "q in the preview: closed, as SPC m p in its file closes it."
  (interactive)
  (+md-preview--kill (current-buffer)))

(defun +md-preview--off-h ()
  "The Markdown buffer killed, or its mode set again (its variables, this mode's
too, gone): its preview goes too, its notice not shown again."
  (let ((+md-preview--quiet t))
    (+md-preview-mode -1)))

(define-minor-mode +md-preview-mode
  "Live, cursor-following markdown preview in WebKit, in the file's pane."
  :lighter " MdPrev"
  (if +md-preview-mode
      (let ((src (current-buffer))
            (preview (generate-new-buffer (format "Preview: %s" (buffer-name)))))
        (setq +md-preview--file (make-temp-file "md-preview-" nil ".html")
              +md-preview--buffer preview)
        (with-current-buffer preview
          (+md-preview-page-mode)
          (setq +md-preview--source src))
        (+md-preview--display preview)
        (add-hook 'after-change-functions #'+md-preview--after-change-h nil t)
        (add-hook 'post-command-hook #'+md-preview--post-command-h nil t)
        (add-hook 'kill-buffer-hook #'+md-preview--off-h nil t)
        (add-hook 'change-major-mode-hook #'+md-preview--off-h nil t))
    (remove-hook 'after-change-functions #'+md-preview--after-change-h t)
    (remove-hook 'post-command-hook #'+md-preview--post-command-h t)
    (remove-hook 'kill-buffer-hook #'+md-preview--off-h t)
    (remove-hook 'change-major-mode-hook #'+md-preview--off-h t)
    (when (timerp +md-preview--timer) (cancel-timer +md-preview--timer))
    (when (+md-preview--live-p)
      (let ((preview +md-preview--buffer))
        (setq +md-preview--buffer nil)
        (+md-preview--kill preview)))
    (when (and +md-preview--file (file-exists-p +md-preview--file))
      (delete-file +md-preview--file))
    (setq +md-preview--file nil +md-preview--line nil)
    ;; Closed: its notice back, if it was hidden for it.
    (unless +md-preview--quiet
      (+md-preview--notice-restore))))

(defun +my/markdown-preview-live-p ()
  "Non-nil if the live preview works here (GUI, xwidgets, pandoc)."
  (and (+my/webkit-p) (executable-find "pandoc")))

(defun +md-preview--shown-p ()
  "Non-nil while this Markdown buffer's preview is open and on screen."
  (and (+md-preview--live-p) (get-buffer-window +md-preview--buffer t)))

(defun +my/markdown-preview-show ()
  "The live preview, on screen: opened if off, shown again if its window was
closed (it stays on), else nothing (eww in a terminal)."
  (interactive)
  (cond ((not (+my/markdown-preview-live-p))
         (unless (bound-and-true-p markdown-live-preview-mode)
           (markdown-live-preview-mode 1)))
        ((not +md-preview-mode) (+md-preview-mode 1))
        ((not (+md-preview--live-p))      ; its buffer gone: anew
         (+md-preview-mode -1)
         (+md-preview-mode 1))
        ((not (+md-preview--shown-p))
         (+md-preview--display +md-preview--buffer))))

(defun +my/markdown-preview-toggle ()
  "SPC m p: live preview in Emacs (WebKit in GUI, eww in a terminal): closed
if on screen, else shown (`+my/markdown-preview-show')."
  (interactive)
  (cond ((not (+my/markdown-preview-live-p))
         (markdown-live-preview-mode 'toggle))
        ((+md-preview--shown-p) (+md-preview-mode -1))
        (t (+my/markdown-preview-show))))
