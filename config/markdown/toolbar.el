;;; $DOOMDIR/config/markdown/toolbar.el -*- lexical-binding: t; -*-
;; The live preview's toolbar, in its header line. Loaded from
;; config/markdown.el.

;; TOOLBAR (see config/markdown.el)
;; Buttons as the images' toolbar's (config/image/toolbar.el): an icon and a
;; label, the header line's colours, the hand over them. A click runs its
;; command in the preview's window, the window selected before staying so.
;; Dark is the PDF viewer's button (config/pdf/pdf.js): its crescent alone,
;; in the accent colour while the page is dark.
(defconst +md-preview--toolbar-buttons
  '((dark    "nf-md-weather_night"       nil          "☾")
    (browser "nf-cod-link_external"      "Browser"    "↗")
    (pdf     "nf-md-file_pdf_box"        "Export PDF" "⇩")
    (close   "nf-cod-close"              nil          "✕"))
  "(NAME NERD-ICON LABEL TEXT): a button's icon and label; TEXT its icon
where Nerd icons aren't loaded.")

(defconst +md-preview--dark-svg
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 16 16\" width=\"16\" height=\"16\" fill=\"none\" stroke=\"%s\" stroke-width=\"1.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M13.5 9.5A6 6 0 0 1 6.5 2.5a6 6 0 1 0 7 7z\"/></svg>"
  "The PDF viewer's Dark icon (config/pdf/pdf.js), its colour to `format'.")

(defun +md-preview--dark-icon (on)
  "The Dark button's icon: the PDF viewer's crescent, in the accent colour if
ON (the page dark), else the toolbar's text colour; where SVG can't be drawn
\(a terminal), Nerd's moon."
  (let ((colour (face-foreground (if on '+md-preview-toolbar-on '+md-preview-toolbar-button) nil t)))
    (if (and colour (display-images-p) (image-type-available-p 'svg))
        (propertize " " 'display (create-image (format +md-preview--dark-svg colour) 'svg t :ascent 'center))
      (+md-preview--toolbar-icon 'dark))))

(defun +md-preview--toolbar-icon (name &optional short)
  "Button NAME's icon and label (`+md-preview--toolbar-buttons'); SHORT, its
icon alone."
  (pcase-let* ((`(,_ ,icon ,label ,text) (assq name +md-preview--toolbar-buttons))
               (glyph (or (and (fboundp 'nerd-icons-codicon)
                               (ignore-errors
                                 (funcall (if (string-prefix-p "nf-md-" icon)
                                              #'nerd-icons-mdicon
                                            #'nerd-icons-codicon)
                                          icon)))
                          text)))
    (if (and label (not short)) (concat glyph " " label) glyph)))

(defvar +md-preview--click-maps (make-hash-table :test #'eq)
  "A keymap per command clicked in the toolbar.")

(defun +md-preview--click-map (command)
  "The keymap of a button running COMMAND (see above)."
  (or (gethash command +md-preview--click-maps)
      (puthash command
               (let ((map (make-sparse-keymap)))
                 ;; Not the header line's own: dragging it.
                 (define-key map [header-line down-mouse-1] #'ignore)
                 (define-key map [header-line mouse-1]
                             (lambda (event)
                               (interactive "e")
                               (let ((window (posn-window (event-start event))))
                                 (if (window-live-p window)
                                     (with-selected-window window
                                       (call-interactively command))
                                   (call-interactively command)))))
                 map)
               +md-preview--click-maps)))

(defun +md-preview--toolbar-button (name help command &optional state short label)
  "Button NAME running COMMAND when clicked, HELP its tooltip. STATE: on (the
look chosen), off (can't be used now: no click) or nil. SHORT: its icon
alone. LABEL: its text instead of its icon and label."
  (let ((text (concat " " (or label (+md-preview--toolbar-icon name short)) " ")))
    (add-face-text-property 0 (length text)
                            (pcase state
                              ('on '+md-preview-toolbar-on)
                              ('off '+md-preview-toolbar-off)
                              (_ '+md-preview-toolbar-button))
                            t text)
    (if (eq state 'off)
        (propertize text 'help-echo help)
      (propertize text
                  ;; Its own (a new list): buttons side by side aren't
                  ;; highlighted as one.
                  'mouse-face (list 'header-line-highlight)
                  'pointer 'hand
                  'help-echo help
                  'local-map (+md-preview--click-map command)))))

(defun +md-preview--toolbar-parts (short)
  "The toolbar's two sides, (LEFT . RIGHT); SHORT, its buttons' icons only."
  (let* ((look (+md-preview--mode))
         (source +md-preview--source)
         (exporting (and (buffer-live-p source) (+md-pdf--exporting-p source))))
    (cons (concat " "
                  (+md-preview--toolbar-button 'dark "Dark page, every preview's (d)"
                                               #'+my/markdown-preview-toggle-look
                                               (and (eq look 'dark) 'on) short
                                               (+md-preview--dark-icon (eq look 'dark)))
                  (propertize " │ " 'face '+md-preview-toolbar-off)
                  (+md-preview--toolbar-button 'browser "Open the page in the browser (SPC m P)"
                                               #'+md-preview--toolbar-browser nil short)
                  (if exporting
                      (+md-preview--toolbar-button 'pdf "Exporting to PDF" #'ignore 'off short
                                                   (if short "…" "Exporting…"))
                    (+md-preview--toolbar-button 'pdf "Export to PDF, beside the file (e, SPC m e)"
                                                 #'+my/markdown-export-pdf nil short)))
          (+md-preview--toolbar-button 'close "Close the preview (q, SPC m p)"
                                       #'+my/markdown-preview-quit))))

(defun +md-preview--toolbar-browser ()
  "The toolbar's Browser: the preview's file in the browser (SPC m P)."
  (interactive)
  (with-current-buffer (+md-pdf--source)
    (+my/markdown-preview-browser)))

(defvar-local +md-preview--toolbar-cache nil
  "(KEY . TEXT): the toolbar last made, and what it was made from.")

(defun +md-preview--toolbar ()
  "The toolbar (see TOOLBAR in config/markdown.el): the look and the
actions on the left, ✕ on the right; icons only where its labels don't
fit. Made again only when what it shows changes."
  (let* ((source +md-preview--source)
         (key (list (window-body-width nil t) (+md-preview--mode)
                    (and (buffer-live-p source) (+md-pdf--exporting-p source))
                    (and (fboundp 'nerd-icons-codicon) t)
                    ;; The Dark icon's colours: the theme's.
                    (face-foreground '+md-preview-toolbar-on nil t)
                    (face-foreground '+md-preview-toolbar-button nil t))))
    (unless (equal (car +md-preview--toolbar-cache) key)
      (setq +md-preview--toolbar-cache (cons key (+md-preview--make-toolbar))))
    (cdr +md-preview--toolbar-cache)))

(defun +md-preview--make-toolbar ()
  (pcase-let* ((width (window-body-width nil t))
               (`(,left . ,right)
                (let ((full (+md-preview--toolbar-parts nil)))
                  (if (<= (+ (string-pixel-width (car full)) (string-pixel-width (cdr full))) width)
                      full
                    (+md-preview--toolbar-parts t)))))
    (concat left
            (propertize " " 'display `(space :align-to (- right (,(string-pixel-width right)))))
            right)))
