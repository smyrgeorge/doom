;;; $DOOMDIR/config/mermaid/notice.el -*- lexical-binding: t; -*-
;; The notice offering the preview. Loaded from config/mermaid.el.

;; PREVIEW NOTICE (see config/mermaid.el)
(defvar-local +my/mermaid-preview--notice-hidden nil
  "Non-nil while the notice is hidden for its preview, on screen: shown again
once the preview is closed (see config/mermaid.el).")

(defun +my/mermaid-preview--notice-show ()
  "The notice offering the preview, in this Mermaid buffer: a file's, where
the preview works."
  (when (and +my/mermaid-preview-notice
             buffer-file-name
             (+my/mermaid-preview-live-p))
    (+my/banner-show
     'mermaid-preview
     "See this diagram rendered next to it, updated as you type (SPC m p)."
     :actions '(("Open preview" . +my/mermaid-preview-show)))))

(defun +my/mermaid-preview-notice-h ()
  "A Mermaid file opened: the notice, unless its preview is on already."
  (unless (bound-and-true-p +my/mermaid-preview-mode)
    (+my/mermaid-preview--notice-show)))

(defun +my/mermaid-preview--notice-hide ()
  "The preview on screen: its notice hidden, until it's closed. One closed by
its ✕ stays closed."
  (when (and (fboundp '+my/banner-shown-p) (+my/banner-shown-p 'mermaid-preview))
    (+my/banner-close 'mermaid-preview)
    (setq +my/mermaid-preview--notice-hidden t)))

(defun +my/mermaid-preview--notice-restore ()
  "The preview closed (off, or its window closed): its notice back, if it
was hidden for it."
  (when +my/mermaid-preview--notice-hidden
    (setq +my/mermaid-preview--notice-hidden nil)
    (+my/mermaid-preview--notice-show)))

(add-hook 'mermaid-mode-hook #'+my/mermaid-preview-notice-h)
