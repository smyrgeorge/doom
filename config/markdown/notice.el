;;; $DOOMDIR/config/markdown/notice.el -*- lexical-binding: t; -*-
;; The notice offering the preview. Loaded from config/markdown.el.

;; PREVIEW NOTICE (see config/markdown.el)
(defvar-local +md-preview--notice-hidden nil
  "Non-nil while the notice is hidden for its preview, on screen: shown again
once the preview is closed (see config/markdown.el).")

(defun +md-preview--notice-show ()
  "The notice offering the live preview, in this Markdown buffer: a file's,
where the live preview works."
  (when (and +my/markdown-preview-notice
             buffer-file-name
             (+my/markdown-preview-live-p))
    (+my/banner-show
     'markdown-preview
     "See this file rendered next to it, updated as you type (SPC m p)."
     :actions '(("Open preview" . +my/markdown-preview-show)))))

(defun +my/markdown-preview-notice-h ()
  "A Markdown file opened: the notice, unless its preview is on already."
  (unless (bound-and-true-p +md-preview-mode)
    (+md-preview--notice-show)))

(defun +md-preview--notice-hide ()
  "The preview on screen: its notice hidden, until it's closed. One closed by
its ✕ stays closed."
  (when (and (fboundp '+my/banner-shown-p) (+my/banner-shown-p 'markdown-preview))
    (+my/banner-close 'markdown-preview)
    (setq +md-preview--notice-hidden t)))

(defun +md-preview--notice-restore ()
  "The preview closed (off, or its window closed): its notice back, if it
was hidden for it."
  (when +md-preview--notice-hidden
    (setq +md-preview--notice-hidden nil)
    (+md-preview--notice-show)))

(add-hook 'markdown-mode-hook #'+my/markdown-preview-notice-h)

(add-hook 'markdown-ts-mode-hook #'+my/markdown-preview-notice-h)
