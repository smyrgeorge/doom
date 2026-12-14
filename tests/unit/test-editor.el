;;; tests/unit/test-editor.el -*- lexical-binding: t; -*-
;; config/editor.el: SPC c ~ (case styles), rainbow brackets, the right margin,
;; the current line and the selection across wrapped rows, highlighting after
;; the first display.

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it

;; What Doom's indent-guides module sets on macOS; its config runs before this
;; config's `after!' blocks, as here.
(with-eval-after-load 'indent-bars
  (setq indent-bars-prefer-character t))

(+test-load "config/editor")

;; ====== HELPERS ======

(defmacro +test-editor--visiting (name content &rest body)
  "BODY in a buffer visiting NAME (in the temp folder) with CONTENT, killed
after. No version control (nothing runs git)."
  (declare (indent 2))
  `(let* ((vc-handled-backends nil)
          (file (+test-file ,name ,content))
          (buffer (find-file-noselect file)))
     (unwind-protect
         (with-current-buffer buffer ,@body)
       (when (buffer-live-p buffer)
         (let ((kill-buffer-query-functions nil))
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer))))))

(defmacro +test-editor--with-advice (symbol how fn &rest body)
  "BODY with FN advised (HOW) innermost on SYMBOL: under the config's advice."
  (declare (indent 3))
  `(let ((advice ,fn))
     (advice-add ,symbol ,how advice '((depth . 100)))
     (unwind-protect (progn ,@body)
       (advice-remove ,symbol advice))))

(defun +test-editor--prefixed-lines (n &optional prefix)
  "N lines \"line I\", each with PREFIX (default two spaces) as its wrap and
line prefix (as Doom's word wrap puts them)."
  (let ((prefix (or prefix "  ")))
    (mapconcat (lambda (i)
                 (propertize (format "line %d\n" i)
                             'wrap-prefix prefix 'line-prefix prefix))
               (number-sequence 1 n) "")))

(defun +test-editor--face-has (face prop)
  "Non-nil if FACE (a face, a list of faces or attributes) includes PROP."
  (or (eq face prop) (and (listp face) (memq prop face))))

;; ====== KEYS ======

(ert-deftest editor/key-case-cycle-on-leader ()
  (should (eq (lookup-key doom-leader-map (kbd "c ~")) #'string-inflection-all-cycle))
  ;; Autoloaded (`:commands'): string-inflection loads on first use.
  (should (fboundp 'string-inflection-all-cycle))
  (should (commandp 'string-inflection-all-cycle)))

;; ====== CASE STYLE (SPC c ~) ======

(ert-deftest editor/case-cycle-order ()
  "snake_case → UPPER_CASE → PascalCase → camelCase → kebab-case, and on
round to snake_case again."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "case.el" "foo_bar" #'emacs-lisp-mode))
    (let ((cmd (lookup-key doom-leader-map (kbd "c ~")))
          (seen nil))
      (dotimes (_ 4)
        (goto-char (point-min))
        (call-interactively cmd)
        (push (buffer-string) seen))
      (should (equal (nreverse seen) '("FOO_BAR" "FooBar" "fooBar" "foo-bar")))
      ;; Back to the start eventually (string-inflection adds Foo_Bar).
      (let ((n 0))
        (while (and (< n 4) (not (equal (buffer-string) "foo_bar")))
          (goto-char (point-min))
          (call-interactively cmd)
          (cl-incf n))
        (should (equal (buffer-string) "foo_bar"))))))

(ert-deftest editor/case-cycle-word-at-point-only ()
  (+test-with-reset
    (switch-to-buffer (+test-buffer "case2.el" "(setq my_var other_var)" #'emacs-lisp-mode))
    (search-forward "my_")
    (call-interactively (lookup-key doom-leader-map (kbd "c ~")))
    (should (equal (buffer-string) "(setq MY_VAR other_var)"))))

;; ====== INDENT GUIDES ======

(ert-deftest editor/indent-guides-as-solid-bitmaps ()
  ;; Doom's characters (macOS) undone: stipples, solid.
  (require 'indent-bars)
  (should-not indent-bars-prefer-character)
  (should (equal indent-bars-pattern ".")))

;; ====== RAINBOW BRACKETS ======

(ert-deftest editor/rainbow-in-code-only ()
  (should (memq 'rainbow-delimiters-mode prog-mode-hook))
  (with-temp-buffer
    (emacs-lisp-mode)
    (should (bound-and-true-p rainbow-delimiters-mode)))
  (with-temp-buffer
    (text-mode)
    (should-not (bound-and-true-p rainbow-delimiters-mode))))

(ert-deftest editor/rainbow-colours-by-depth ()
  "(), [] and {} get a colour per nesting depth, matching pairs alike."
  (with-temp-buffer
    (js-mode)
    (should (bound-and-true-p rainbow-delimiters-mode))
    (insert "f(a, [b, {c: (d)}]);")
    (font-lock-mode 1)
    (font-lock-ensure)
    (cl-flet ((depth-at (char)
                (goto-char (point-min))
                (search-forward char)
                (let ((face (get-text-property (match-beginning 0) 'face)))
                  (cl-loop for depth from 1 to 9
                           when (+test-editor--face-has
                                 face (intern (format "rainbow-delimiters-depth-%d-face" depth)))
                           return depth))))
      (should (eql (depth-at "(") 1))
      (should (eql (depth-at "[") 2))
      (should (eql (depth-at "{") 3))
      (should (eql (depth-at "(d") 4))
      (should (eql (depth-at ")") 4))
      (should (eql (depth-at "}") 3))
      (should (eql (depth-at "]") 2))
      (should (eql (depth-at ");") 1)))))

;; ====== RIGHT MARGIN ======

(ert-deftest editor/right-margin-hooks ()
  (dolist (hook '(prog-mode-hook text-mode-hook conf-mode-hook))
    (should (memq #'+my/right-margin-h (symbol-value hook)))))

(ert-deftest editor/right-margin-in-files-of-code-text-config ()
  (+test-editor--visiting "margin/code.el" "(foo)\n"
    (should (derived-mode-p 'prog-mode))
    (should display-fill-column-indicator-mode)
    ;; At `fill-column' (the default column: t).
    (should (eq display-fill-column-indicator-column t)))
  (+test-editor--visiting "margin/notes.txt" "text\n"
    (should (derived-mode-p 'text-mode))
    (should display-fill-column-indicator-mode))
  (+test-editor--visiting "margin/app.conf" "a = b\n"
    (should (derived-mode-p 'conf-mode))
    (should display-fill-column-indicator-mode)))

(ert-deftest editor/right-margin-not-without-a-file ()
  (with-temp-buffer
    (emacs-lisp-mode)
    (should-not display-fill-column-indicator-mode))
  (with-temp-buffer
    (text-mode)
    (should-not display-fill-column-indicator-mode)))

(ert-deftest editor/right-margin-not-in-other-modes ()
  "A file in neither a code, text nor configuration mode gets no line."
  (+test-editor--visiting "margin/data.zzunknown" "data\n"
    (should (eq major-mode 'fundamental-mode))
    (should-not display-fill-column-indicator-mode)))

(ert-deftest editor/right-margin-editorconfig-hook-registered ()
  (require 'editorconfig)
  (should (memq #'+my/right-margin-editorconfig-h editorconfig-after-apply-functions)))

(ert-deftest editor/right-margin-editorconfig-off ()
  "max_line_length = off (any case) removes the line; a number or nothing
keeps it."
  (require 'editorconfig)
  (cl-flet ((after (value)
              (with-temp-buffer
                (display-fill-column-indicator-mode 1)
                (let ((props (make-hash-table)))
                  (when value (puthash 'max_line_length value props))
                  (+my/right-margin-editorconfig-h props))
                display-fill-column-indicator-mode)))
    (should-not (after "off"))
    (should-not (after "OFF"))
    (should-not (after "Off"))
    (should (after "100"))
    (should (after nil))
    (should (after "offf"))
    (should (after 'off))))

(ert-deftest editor/right-margin-editorconfig-real-files ()
  "A project's .editorconfig moves the line (max_line_length 100: fill-column
100, which the line follows) or removes it (off)."
  (require 'editorconfig)
  (let ((editorconfig-get-properties-function #'editorconfig-core-get-properties-hash)
        (was editorconfig-mode))
    (+test-file "ec/.editorconfig"
                "root = true\n\n[*.el]\nmax_line_length = 100\n\n[*.txt]\nmax_line_length = off\n")
    (editorconfig-mode 1)
    (unwind-protect
        (progn
          (+test-editor--visiting "ec/code.el" "(foo)\n"
            (should (= fill-column 100))
            (should display-fill-column-indicator-mode))
          (+test-editor--visiting "ec/notes.txt" "text\n"
            (should-not display-fill-column-indicator-mode)))
      (editorconfig-mode (if was 1 -1)))))

(ert-deftest editor/right-margin-faint-as-line-numbers ()
  "The line is coloured like the line numbers, again when the theme changes."
  (let ((ln (face-attribute 'line-number :foreground))
        (fci (face-attribute 'fill-column-indicator :foreground)))
    (unwind-protect
        (progn
          (set-face-attribute 'line-number nil :foreground "#123456")
          (+my/right-margin-face-h)
          (should (equal (face-attribute 'fill-column-indicator :foreground) "#123456"))
          (should (memq #'+my/right-margin-face-h doom-load-theme-hook))
          (set-face-attribute 'line-number nil :foreground "#abcdef")
          (run-hooks 'doom-load-theme-hook)
          (should (equal (face-attribute 'fill-column-indicator :foreground) "#abcdef")))
      (set-face-attribute 'line-number nil :foreground ln)
      (set-face-attribute 'fill-column-indicator nil :foreground fci))))

(defun +test-editor--margin-remaps ()
  "The current buffer's remaps of the right margin's line."
  (alist-get 'fill-column-indicator face-remapping-alist))

(ert-deftest editor/right-margin-as-the-indent-bars ()
  "Where indent-bars draws bitmaps: the line a space in its bitmap face, in
its own colour (the face it's merged with); turned off, the │ again. Batch
Emacs draws no bitmaps: indent-bars' state set as in a GUI."
  (should (memq #'+my/right-margin-bitmap-h indent-bars-mode-hook))
  (unless (facep 'indent-bars-face) (make-face 'indent-bars-face))
  (with-temp-buffer
    (let ((indent-bars-mode t))
      (setq-local indent-bars--no-stipple nil)
      (+my/right-margin-bitmap-h)
      (should (eq display-fill-column-indicator-character ?\s))
      (should (local-variable-p 'display-fill-column-indicator-character))
      (should (member '(:inherit indent-bars-face) (+test-editor--margin-remaps)))
      ;; Again (indent-bars turned on twice): one remap.
      (+my/right-margin-bitmap-h)
      (should (= (cl-count '(:inherit indent-bars-face) (+test-editor--margin-remaps)
                           :test #'equal)
                 1))
      (setq indent-bars-mode nil)
      (+my/right-margin-bitmap-h)
      (should-not (local-variable-p 'display-fill-column-indicator-character))
      (should-not (member '(:inherit indent-bars-face) (+test-editor--margin-remaps))))))

(ert-deftest editor/right-margin-a-character-without-bitmaps ()
  "Bars drawn as characters (a terminal), or no bars: the │, no remap."
  (unless (facep 'indent-bars-face) (make-face 'indent-bars-face))
  (with-temp-buffer
    (let ((indent-bars-mode t))
      (setq-local indent-bars--no-stipple t)
      (+my/right-margin-bitmap-h)
      (should-not (local-variable-p 'display-fill-column-indicator-character))
      (should-not (+test-editor--margin-remaps)))))

;; ====== CURRENT LINE ACROSS WRAPPED ROWS ======

(ert-deftest editor/prefix-copy-in-face ()
  (should-not (+my/hl-line--prefix nil 'hl-line))
  (let* ((prefix (propertize "  " 'face 'bold))
         (copy (+my/hl-line--prefix prefix 'hl-line)))
    (should (equal copy "  "))
    (should-not (eq copy prefix))
    (should (+test-editor--face-has (get-text-property 0 'face copy) 'hl-line))
    (should (+test-editor--face-has (get-text-property 1 'face copy) 'hl-line))
    ;; The text's own prefix is left as it was.
    (should (eq (get-text-property 0 'face prefix) 'bold)))
  ;; A display spec, e.g. (space :width 4).
  (let ((copy (+my/hl-line--prefix '(space :width 4) 'region)))
    (should (equal copy " "))
    (should (equal (get-text-property 0 'display copy) '(space :width 4)))
    (should (eq (get-text-property 0 'face copy) 'region))))

(ert-deftest editor/hl-line-prefixes-ignores-non-overlays ()
  (should-not (+my/hl-line-prefixes nil))
  (should-not (+my/hl-line-prefixes 'not-an-overlay))
  (with-temp-buffer
    (insert "text\n")
    (let ((ov (make-overlay 1 3)))
      (delete-overlay ov)
      (should-not (+my/hl-line-prefixes ov)))))

(ert-deftest editor/hl-line-prefixes-from-text ()
  (with-temp-buffer
    (insert (+test-editor--prefixed-lines 3 "    "))
    (goto-char (point-min))
    (forward-line 1)
    (let ((ov (make-overlay (line-beginning-position) (line-beginning-position 2))))
      (overlay-put ov 'face 'hl-line)
      (+my/hl-line-prefixes ov)
      (should (equal (overlay-get ov 'wrap-prefix) "    "))
      (should (equal (overlay-get ov 'line-prefix) "    "))
      (should (+test-editor--face-has (get-text-property 0 'face (overlay-get ov 'wrap-prefix))
                                      'hl-line))
      (should (+test-editor--face-has (get-text-property 0 'face (overlay-get ov 'line-prefix))
                                      'hl-line)))))

(ert-deftest editor/hl-line-prefixes-from-buffer-variables ()
  "Without text properties, the buffer's `wrap-prefix' / `line-prefix'."
  (with-temp-buffer
    (insert "one\ntwo\n")
    (setq-local wrap-prefix "  ")
    (setq-local line-prefix '(space :width 2))
    (let ((ov (make-overlay 1 5)))
      (overlay-put ov 'face 'hl-line)
      (+my/hl-line-prefixes ov)
      (should (equal (overlay-get ov 'wrap-prefix) "  "))
      (should (equal (get-text-property 0 'display (overlay-get ov 'line-prefix))
                     '(space :width 2))))))

(ert-deftest editor/hl-line-prefixes-no-prefix-no-change ()
  (with-temp-buffer
    (insert "plain\nlines\n")
    (let ((ov (make-overlay 1 7)))
      (overlay-put ov 'face 'hl-line)
      (+my/hl-line-prefixes ov)
      (should-not (overlay-get ov 'wrap-prefix))
      (should-not (overlay-get ov 'line-prefix)))))

(ert-deftest editor/hl-line-prefixes-only-whole-lines ()
  "A highlight over part of the line (Doom's dashboard menu item) keeps its
look: no prefixes."
  (with-temp-buffer
    (insert (+test-editor--prefixed-lines 2))
    (let ((ov (make-overlay 1 4)))
      (overlay-put ov 'face 'hl-line)
      (+my/hl-line-prefixes ov)
      (should-not (overlay-get ov 'wrap-prefix))
      (should-not (overlay-get ov 'line-prefix)))))

(ert-deftest editor/hl-line-prefixes-cached ()
  "Done again only when the line, its prefixes or the face changed."
  (with-temp-buffer
    (insert (+test-editor--prefixed-lines 3))
    (let ((ov (make-overlay 1 8)))
      (overlay-put ov 'face 'hl-line)
      (+my/hl-line-prefixes ov)
      (overlay-put ov 'wrap-prefix "marker")
      (+my/hl-line-prefixes ov)                         ; nothing changed
      (should (equal (overlay-get ov 'wrap-prefix) "marker"))
      (overlay-put ov 'face 'region)                    ; the face changed
      (+my/hl-line-prefixes ov)
      (should (equal (overlay-get ov 'wrap-prefix) "  "))
      (should (+test-editor--face-has (get-text-property 0 'face (overlay-get ov 'wrap-prefix))
                                      'region))
      (overlay-put ov 'wrap-prefix "marker")
      (move-overlay ov 8 15)                            ; another line
      (+my/hl-line-prefixes ov)
      (should (equal (overlay-get ov 'wrap-prefix) "  ")))))

(ert-deftest editor/hl-line-advice-installed ()
  (should (advice-member-p '+my/hl-line-move-prefixes-a 'hl-line-move))
  (should (advice-member-p '+my/hl-line-window-prefixes-a 'global-hl-line-window-redisplay)))

(ert-deftest editor/hl-line-mode-overlay-gets-prefixes ()
  "hl-line's overlay (moved by `hl-line-move') carries the line's prefixes."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "hl" (+test-editor--prefixed-lines 5)))
    (unwind-protect
        (progn
          (hl-line-mode 1)
          (forward-line 2)
          (hl-line-highlight)
          (let ((wrap (overlay-get hl-line-overlay 'wrap-prefix)))
            (should (equal wrap "  "))
            (should (+test-editor--face-has (get-text-property 0 'face wrap) hl-line-face))))
      (hl-line-mode -1))))

(ert-deftest editor/global-hl-line-window-overlay-gets-prefixes ()
  "With `global-hl-line-sticky-flag' `window' (Doom's), the overlay kept in
the window parameter carries them too."
  (require 'hl-line)
  (+test-with-reset
    (switch-to-buffer (+test-buffer "ghl" (+test-editor--prefixed-lines 5)))
    (forward-line 1)
    (let ((global-hl-line-buffers t))
      (global-hl-line-window-redisplay (selected-window))
      (let ((ov (window-parameter (selected-window) 'hl-line-overlay)))
        (unwind-protect
            (progn
              (should (overlayp ov))
              (should (equal (overlay-get ov 'wrap-prefix) "  "))
              (should (+test-editor--face-has
                       (get-text-property 0 'face (overlay-get ov 'wrap-prefix))
                       (overlay-get ov 'face))))
          (when (overlayp ov) (delete-overlay ov))
          (set-window-parameter (selected-window) 'hl-line-overlay nil))))))

;; ====== SELECTION ACROSS WRAPPED ROWS ======

(defmacro +test-editor--with-selection (content &rest body)
  "BODY in the selected window on a buffer with CONTENT, the region usable."
  (declare (indent 1))
  `(+test-with-reset
     (switch-to-buffer (+test-buffer "sel" ,content))
     (evil-emacs-state)
     (let ((transient-mark-mode t)
           (highlight-nonselected-windows nil))
       (unwind-protect (progn ,@body)
         (deactivate-mark)
         (redisplay--update-region-highlight (selected-window))
         (set-window-parameter (selected-window) '+my/region-prefixes-key nil)))))

(defun +test-editor--select (beg end)
  "Select BEG..END, as redisplay then highlights it."
  (goto-char end)
  (set-mark beg)
  (activate-mark)
  (redisplay--update-region-highlight (selected-window)))

(defun +test-editor--region-overlays ()
  (window-parameter (selected-window) '+my/region-prefixes))

(ert-deftest editor/region-prefix-advice-installed ()
  (should (advice-member-p '+my/region-prefixes-a 'redisplay--update-region-highlight)))

(ert-deftest editor/region-prefixes-one-per-selected-line ()
  (+test-editor--with-selection (+test-editor--prefixed-lines 6)
    (let* ((beg (save-excursion (goto-char (point-min)) (forward-line 1) (+ (point) 2)))
           (end (save-excursion (goto-char (point-min)) (forward-line 3) (+ (point) 3))))
      (+test-editor--select beg end)
      (let ((ovs (sort (copy-sequence (+test-editor--region-overlays))
                       (lambda (a b) (< (overlay-start a) (overlay-start b))))))
        (should (= (length ovs) 3))
        ;; Over its part of the selection: from the selection's start on the
        ;; first line, to its end on the last.
        (should (= (overlay-start (nth 0 ovs)) beg))
        (should (= (overlay-end (nth 2 ovs)) end))
        (should (= (overlay-start (nth 1 ovs))
                   (save-excursion (goto-char beg) (line-beginning-position 2))))
        (dolist (ov ovs)
          (should (eq (overlay-get ov 'window) (selected-window)))
          (should (equal (overlay-get ov 'priority) '(nil . 110)))
          (should (equal (overlay-get ov 'wrap-prefix) "  "))
          (should (+test-editor--face-has (get-text-property 0 'face (overlay-get ov 'wrap-prefix))
                                          'region))
          (should (+test-editor--face-has (get-text-property 0 'face (overlay-get ov 'line-prefix))
                                          'region)))))))

(ert-deftest editor/region-prefixes-skip-lines-without-prefixes ()
  (+test-editor--with-selection (concat "plain one\n" (+test-editor--prefixed-lines 1) "plain two\n")
    (+test-editor--select (point-min) (point-max))
    (let ((ovs (+test-editor--region-overlays)))
      (should (= (length ovs) 1))
      (should (= (overlay-start (car ovs)) (save-excursion (goto-char (point-min))
                                                           (line-beginning-position 2)))))))

(ert-deftest editor/region-prefixes-from-buffer-variables ()
  (+test-editor--with-selection "one\ntwo\nthree\n"
    (setq-local wrap-prefix "   ")
    (+test-editor--select (point-min) (point-max))
    (should (= (length (+test-editor--region-overlays)) 3))
    (should (equal (overlay-get (car (+test-editor--region-overlays)) 'wrap-prefix) "   "))))

(ert-deftest editor/region-prefixes-removed-with-the-selection ()
  (+test-editor--with-selection (+test-editor--prefixed-lines 4)
    (+test-editor--select (point-min) (point-max))
    (let ((ovs (+test-editor--region-overlays)))
      (should (= (length ovs) 4))
      (deactivate-mark)
      (redisplay--update-region-highlight (selected-window))
      (should-not (+test-editor--region-overlays))
      (dolist (ov ovs) (should-not (overlay-buffer ov))))))

(ert-deftest editor/region-prefixes-empty-selection ()
  (+test-editor--with-selection (+test-editor--prefixed-lines 4)
    (+test-editor--select 3 3)
    (should-not (+test-editor--region-overlays))))

(ert-deftest editor/region-prefixes-cached-and-reused ()
  "Redone only when the selection, scroll or text changed; the overlays are
reused, never piling up."
  (+test-editor--with-selection (+test-editor--prefixed-lines 8)
    (+test-editor--select (point-min) (save-excursion (goto-char (point-min))
                                                      (forward-line 3) (point)))
    (let ((ovs (+test-editor--region-overlays)))
      (should (= (length ovs) 3))
      (redisplay--update-region-highlight (selected-window))  ; same: kept
      (should (eq (+test-editor--region-overlays) ovs))
      ;; Grown by a line: the same overlays, plus one.
      (+test-editor--select (point-min) (save-excursion (goto-char (point-min))
                                                        (forward-line 4) (point)))
      (let ((new (+test-editor--region-overlays)))
        (should (= (length new) 4))
        (dolist (ov ovs) (should (memq ov new))))
      ;; The text changed (word wrap adds prefixes as lines are shown).
      (let ((before (+test-editor--region-overlays)))
        (save-excursion
          (goto-char (point-max))
          (insert "x"))
        (+my/region-prefixes (selected-window))
        (should (= (length (+test-editor--region-overlays)) 4))
        (should-not (eq (+test-editor--region-overlays) before)))
      ;; Only the overlays in use exist in the buffer.
      (should (= (length (seq-filter (lambda (ov) (overlay-get ov 'priority))
                                     (overlays-in (point-min) (point-max))))
                 ;; The region's own overlay, and ours.
                 (1+ (length (+test-editor--region-overlays))))))))

(ert-deftest editor/region-prefixes-only-on-screen ()
  "A selection longer than the window: no further than the screen."
  (+test-editor--with-selection (+test-editor--prefixed-lines 200)
    (set-window-start (selected-window) (point-min))
    (+test-editor--select (point-min) (point-max))
    (should (= (length (+test-editor--region-overlays))
               (window-body-height (selected-window))))))

(ert-deftest editor/region-prefixes-from-the-window-start ()
  "A selection starting above the screen: from the first line shown."
  (+test-editor--with-selection (+test-editor--prefixed-lines 200)
    (let ((start (save-excursion (goto-char (point-min)) (forward-line 50) (point))))
      (+test-editor--select (point-min) (save-excursion (goto-char start) (forward-line 5) (point)))
      (set-window-start (selected-window) start)
      (+my/region-prefixes (selected-window))
      (let ((ovs (+test-editor--region-overlays)))
        (should (= (length ovs) 5))
        (should (= (apply #'min (mapcar #'overlay-start ovs)) start))))))

(ert-deftest editor/region-prefixes-other-buffer-region-ignored ()
  "The window's region overlay in another buffer: nothing done."
  (+test-editor--with-selection (+test-editor--prefixed-lines 4)
    (let ((other (+test-buffer "other" (+test-editor--prefixed-lines 4)))
          (ov nil))
      (with-current-buffer other
        (setq ov (make-overlay 1 20)))
      (overlay-put ov 'face 'region)
      (set-window-parameter (selected-window) 'internal-region-overlay ov)
      (+my/region-prefixes (selected-window))
      (should-not (+test-editor--region-overlays))
      (set-window-parameter (selected-window) 'internal-region-overlay nil)
      (delete-overlay ov))))

(ert-deftest editor/region-prefixes-dead-window ()
  (+test-with-reset
    (let ((window (split-window)))
      (delete-window window)
      (should-not (+my/region-prefixes-a window)))))

;; ====== HIGHLIGHTING AFTER THE FIRST DISPLAY ======

(ert-deftest editor/defer-hook-first-on-find-file ()
  "On `find-file-hook' before saveplace (which measures the screen)."
  (require 'saveplace)
  (should (memq #'+my/defer-fontification-h find-file-hook))
  (should (= (alist-get #'+my/defer-fontification-h
                       (default-value (get 'find-file-hook 'hook--depth-alist)))
             -90))
  (let ((find-file-hook (default-value 'find-file-hook)))
    (add-hook 'find-file-hook #'save-place-find-file-hook t)
    (add-hook 'find-file-hook #'ignore)
    (should (< (seq-position find-file-hook #'+my/defer-fontification-h)
               (seq-position find-file-hook #'save-place-find-file-hook)))
    (should (< (seq-position find-file-hook #'+my/defer-fontification-h)
               (seq-position find-file-hook #'ignore)))))

(ert-deftest editor/defer-only-new-files-with-jit-lock ()
  ;; Highlighting on demand (jit-lock), not shown yet: wait for the display.
  (with-temp-buffer
    (setq-local jit-lock-mode t)
    (+my/defer-fontification-h)
    (should +my/defer-fontification)
    (should (memq #'+my/defer-fontification-shown-h pre-redisplay-functions))
    (should-not (memq #'+my/defer-fontification-shown-h
                      (default-value 'pre-redisplay-functions))))
  ;; No jit-lock: nothing to defer.
  (with-temp-buffer
    (setq-local jit-lock-mode nil)
    (+my/defer-fontification-h)
    (should-not +my/defer-fontification)
    (should-not (memq #'+my/defer-fontification-shown-h pre-redisplay-functions)))
  ;; Shown already (a file changed on disk, reverted): not deferred.
  (+test-with-reset
    (switch-to-buffer (+test-buffer "shown"))
    (setq-local jit-lock-mode t)
    (+my/defer-fontification-h)
    (should-not +my/defer-fontification)
    (should-not (memq #'+my/defer-fontification-shown-h pre-redisplay-functions))))

(ert-deftest editor/defer-on-opening-a-file ()
  "Opening a file (jit-lock on) defers its highlighting until it's shown."
  (let ((on (lambda () (setq-local jit-lock-mode t))))
    (add-hook 'find-file-hook on -95)
    (unwind-protect
        (+test-editor--visiting "defer/a.el" "(foo)\n"
          (should +my/defer-fontification)
          (should (memq #'+my/defer-fontification-shown-h pre-redisplay-functions)))
      (remove-hook 'find-file-hook on))))

(ert-deftest editor/defer-jit-lock-marks-and-waits ()
  "While deferred, jit-lock only marks the chunk as done, for now; the buffer
stays unmodified and nothing is highlighted."
  (with-temp-buffer
    (insert (make-string 2000 ?x))
    (set-buffer-modified-p nil)
    (setq-local jit-lock-mode t)
    (setq +my/defer-fontification t)
    (let ((ran 0)
          (jit-lock-chunk-size 100))
      (+test-editor--with-advice 'jit-lock-function :override (lambda (_) (cl-incf ran))
        (jit-lock-function 11))
      (should (= ran 0))
      (should-not (buffer-modified-p))
      (should-not (get-text-property 10 'fontified))
      (should (eq (get-text-property 11 'fontified) 'defer))
      (should (eq (get-text-property 110 'fontified) 'defer))
      (should-not (get-text-property 111 'fontified)))))

(ert-deftest editor/defer-jit-lock-stops-at-fontified-text ()
  (with-temp-buffer
    (insert (make-string 300 ?x))
    (put-text-property 50 300 'fontified t)
    (setq +my/defer-fontification t)
    (let ((jit-lock-chunk-size 500))
      (+test-editor--with-advice 'jit-lock-function :override #'ignore
        (jit-lock-function 1)))
    (should (eq (get-text-property 1 'fontified) 'defer))
    (should (eq (get-text-property 49 'fontified) 'defer))
    (should (eq (get-text-property 50 'fontified) t))))

(ert-deftest editor/defer-jit-lock-at-buffer-end ()
  (with-temp-buffer
    (insert "short")
    (setq +my/defer-fontification t)
    (+test-editor--with-advice 'jit-lock-function :override #'ignore
      (jit-lock-function 1))
    (should (eq (get-text-property 1 'fontified) 'defer))
    (should (eq (get-text-property 5 'fontified) 'defer))))

(ert-deftest editor/defer-jit-lock-normal-otherwise ()
  (with-temp-buffer
    (insert "text")
    (let ((ran nil))
      (+test-editor--with-advice 'jit-lock-function :override (lambda (start) (push start ran))
        (jit-lock-function 2))
      (should (equal ran '(2)))
      (should-not (get-text-property 2 'fontified)))))

(ert-deftest editor/defer-ends-right-after-the-first-display ()
  "A window draws it, plain: highlighted right after, on a timer (not an idle
one: opening a file can wait for input before anything was displayed)."
  (with-temp-buffer
    (insert "some code")
    (setq-local jit-lock-mode t)
    (+my/defer-fontification-h)
    (put-text-property (point-min) (point-max) 'fontified 'defer)
    (let ((scheduled nil)
          (refontified nil))
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (time repeat fn &rest args)
                   (push (list time repeat fn args) scheduled)))
                ((symbol-function 'run-with-idle-timer)
                 (lambda (&rest _) (error "Not an idle timer"))))
        (run-hook-with-args 'pre-redisplay-functions (selected-window)))
      ;; Once: the hook is gone.
      (should-not (memq #'+my/defer-fontification-shown-h pre-redisplay-functions))
      (should (= (length scheduled) 1))
      (pcase-let ((`(,time ,repeat ,fn ,_) (car scheduled)))
        (should (eql time 0))
        (should-not repeat)
        (should +my/defer-fontification)                ; until the timer runs
        (cl-letf* ((real (symbol-function 'jit-lock-refontify))
                   ((symbol-function 'jit-lock-refontify)
                    (lambda (&rest args) (setq refontified t) (apply real args))))
          (funcall fn))
        (should-not +my/defer-fontification)
        (should refontified)
        (should-not (get-text-property 1 'fontified))))))

(ert-deftest editor/defer-timer-buffer-killed ()
  "The buffer killed before the timer ran: nothing done, no error."
  (let ((buffer (generate-new-buffer "defer-killed"))
        (scheduled nil))
    (with-current-buffer buffer
      (setq-local jit-lock-mode t)
      (+my/defer-fontification-h)
      (cl-letf (((symbol-function 'run-at-time)
                 (lambda (_time _repeat fn &rest _) (setq scheduled fn))))
        (+my/defer-fontification-shown-h (selected-window))))
    (kill-buffer buffer)
    (cl-letf (((symbol-function 'jit-lock-refontify) (lambda (&rest _) (error "Not called"))))
      (funcall scheduled))))

(ert-deftest editor/defer-real-timer-runs ()
  "With the real timer: highlighted once timers run."
  (with-temp-buffer
    (insert "text")
    (setq-local jit-lock-mode t)
    (+my/defer-fontification-h)
    (put-text-property (point-min) (point-max) 'fontified 'defer)
    (+my/defer-fontification-shown-h (selected-window))
    (let ((end (+ (float-time) 2)))
      (while (and +my/defer-fontification (< (float-time) end))
        (accept-process-output nil 0.01)))
    (should-not +my/defer-fontification)
    (should-not (get-text-property 1 'fontified))))

;; ====== COLOURED AHEAD OF A SCROLL ======

(defmacro +test-editor--colouring (&rest body)
  "BODY in a file of code (5000 characters, nothing coloured) shown in the
only window, jit-lock on, its colouring recorded in `coloured' ((START
. END)... the latest first) instead of done."
  (declare (indent 0))
  `(+test-editor--colouring-text (make-string 5000 ?x) ,@body))

(defmacro +test-editor--colouring-text (content &rest body)
  "`+test-editor--colouring', the file's text CONTENT."
  (declare (indent 1))
  `(+test-with-reset
     (+test-editor--visiting "ahead.el" ,content
       (switch-to-buffer (current-buffer))
       (delete-other-windows)
       (let ((coloured nil))
         (setq-local jit-lock-mode t)
         (setq-local jit-lock-functions
                     (list (lambda (start end) (push (cons start end) coloured))))
         (with-silent-modifications
           (remove-text-properties (point-min) (point-max) '(fontified nil)))
         ,@body))))

(ert-deftest editor/fontify-ahead-on-idle ()
  (should (timerp +my/fontify-ahead--timer))
  (should (eq (timer--function +my/fontify-ahead--timer) #'+my/fontify-ahead))
  (should (timer--idle-delay +my/fontify-ahead--timer))   ; an idle timer
  (should (time-equal-p (timer--time +my/fontify-ahead--timer) +my/fontify-ahead-idle))
  (should (timer--repeat-delay +my/fontify-ahead--timer)))

(ert-deftest editor/fontify-ahead-colours-the-files-shown-whole ()
  (+test-editor--colouring
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (+my/fontify-ahead))
    (should-not (text-property-not-all (point-min) (point-max) 'fontified t))
    (should (>= (length coloured) (/ 5000 jit-lock-chunk-size)))))

(ert-deftest editor/fontify-ahead-from-the-window-s-end ()
  "From the end of the window to the end of the file, then from its start."
  (+test-editor--colouring
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (should (+my/fontify-ahead-buffer 3001)))
    (setq coloured (nreverse coloured))
    (should (= (car (car coloured)) 3001))
    (should (= (cdr (car (last coloured))) 3001))
    (should-not (text-property-not-all (point-min) (point-max) 'fontified t))))

(ert-deftest editor/fontify-ahead-stops-at-a-key ()
  "Input arriving: stops after the piece it's colouring, goes on next time."
  (+test-editor--colouring
    (cl-letf (((symbol-function 'input-pending-p) (lambda () coloured)))
      (should-not (+my/fontify-ahead-buffer (point-min))))
    (should (= (length coloured) 1))
    (should (text-property-any (point-min) (point-max) 'fontified nil))
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (should (+my/fontify-ahead-buffer (point-min))))))

(ert-deftest editor/fontify-ahead-stops-if-nothing-coloured ()
  "A piece left uncoloured: stops there, not again and again."
  (+test-editor--colouring
    (cl-letf (((symbol-function 'input-pending-p) #'ignore)
              ((symbol-function 'jit-lock-fontify-now) (lambda (&rest _) (push 'tried coloured))))
      (should-not (+my/fontify-ahead-buffer (point-min))))
    (should (equal coloured '(tried)))))

(ert-deftest editor/fontify-ahead-only-files-of-code-text-config ()
  (+test-editor--colouring
    (should (+my/fontify-ahead-p (current-buffer)))
    (let ((+my/fontify-ahead-max-size 4999))
      (should-not (+my/fontify-ahead-p (current-buffer))))
    (setq-local +my/defer-fontification t)
    (should-not (+my/fontify-ahead-p (current-buffer)))
    (setq-local +my/defer-fontification nil)
    (setq-local jit-lock-mode nil)
    (should-not (+my/fontify-ahead-p (current-buffer)))
    (setq-local jit-lock-mode t)
    (setq-local so-long-minor-mode t)
    (should-not (+my/fontify-ahead-p (current-buffer))))
  (with-temp-buffer
    (emacs-lisp-mode)
    (setq-local jit-lock-mode t)
    (should-not (+my/fontify-ahead-p (current-buffer)))))   ; no file

;; Once edited, around the windows only: from the end of each window to a few
;; screens past it, then as many before its start.

(defun +test-editor--lines-text (n)
  "N lines \"line I\"."
  (mapconcat (lambda (i) (format "line %d\n" i)) (number-sequence 1 n) ""))

(defun +test-editor--line-position (line)
  "The position of LINE's start (from 1)."
  (save-excursion (goto-char (point-min)) (forward-line (1- line)) (point)))

(defun +test-editor--uncolour ()
  "Nothing coloured, as an edit at the file's start leaves it (jit-lock's
contextual pass)."
  (with-silent-modifications
    (remove-text-properties (point-min) (point-max) '(fontified nil))))

(ert-deftest editor/fontify-ahead-whole-until-edited ()
  "Coloured whole until its text is edited: uncoloured again meanwhile (a
theme changed), whole again; once edited, even back as it was, not whole."
  (+test-editor--colouring
    (should (+my/fontify-ahead-whole-p))
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (+my/fontify-ahead))
    (with-silent-modifications
      (remove-text-properties (point-min) (point-max) '(fontified nil)))
    (should (+my/fontify-ahead-whole-p))
    (goto-char (point-max))
    (insert "y")
    (should-not (+my/fontify-ahead-whole-p))
    (delete-char -1)
    (should-not (+my/fontify-ahead-whole-p))))

(ert-deftest editor/fontify-ahead-once-edited-around-the-window ()
  "An edit uncolours the file from there to its end: coloured again from the
window's end to `+my/fontify-ahead-screens' screens past it, then as many
before its start, not to the end of the file (2 MB at most, at each pause in
typing)."
  (+test-editor--colouring-text (+test-editor--lines-text 3000)
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (+my/fontify-ahead)                       ; not edited: whole
      (should-not (text-property-not-all (point-min) (point-max) 'fontified t))
      (goto-char (point-min))
      (insert ";")
      (+test-editor--uncolour)
      (setq coloured nil)
      (let* ((screens (* +my/fontify-ahead-screens (window-body-height)))
             (start (+test-editor--line-position 1001))
             (end (+test-editor--line-position (+ 1001 (window-body-height))))
             (after (+test-editor--line-position (+ 1001 (window-body-height) screens)))
             (before (+test-editor--line-position (- 1001 screens))))
        (set-window-start nil start)
        ;; A batch Emacs doesn't redisplay: its window ends at the buffer's.
        (cl-letf (((symbol-function 'window-end) (lambda (&rest _) end)))
          (+my/fontify-ahead))
        (setq coloured (nreverse coloured))
        (should (= (car (car coloured)) end))  ; from the window's end
        (should (= (cdr (car (last coloured))) start))
        (should-not (text-property-not-all end after 'fontified t))
        (should-not (text-property-not-all before start 'fontified t))
        ;; Not the window (redisplay colours it), nor the rest of the file.
        (should-not (text-property-any start end 'fontified t))
        (should-not (text-property-any after (point-max) 'fontified t))
        (should-not (text-property-any (point-min) before 'fontified t))))))

(ert-deftest editor/fontify-ahead-once-edited-each-window ()
  "Two windows show the edited file, in different places: around each."
  (+test-editor--colouring-text (+test-editor--lines-text 3000)
    (cl-letf (((symbol-function 'input-pending-p) #'ignore))
      (+my/fontify-ahead)
      (goto-char (point-min))
      (insert ";")
      (+test-editor--uncolour)
      (let* ((top (selected-window))
             (bottom (split-window-below))
             (top-end (+test-editor--line-position (+ 501 (window-body-height top))))
             (bottom-end (+test-editor--line-position (+ 2001 (window-body-height bottom)))))
        (set-window-start top (+test-editor--line-position 501))
        (set-window-start bottom (+test-editor--line-position 2001))
        (cl-letf (((symbol-function 'window-end)
                   (lambda (&optional window _) (if (eq window bottom) bottom-end top-end))))
          (+my/fontify-ahead))
        (should (get-text-property top-end 'fontified))
        (should (get-text-property bottom-end 'fontified))
        (should-not (get-text-property (+test-editor--line-position 1500) 'fontified))
        (should-not (get-text-property (1- (point-max)) 'fontified))))))

;; ====== EMACS LISP PACKAGES CHECKED ======

(ert-deftest editor/package-lint-installable-only-with-package-el-s-index ()
  "Doom installs with straight: package.el knows no package, and
package-lint's \"not installable\" is skipped then (each dependency was);
with its archives' index, checked as before."
  (require 'package-lint)
  (let ((not-installable
         (lambda ()
           (with-temp-buffer
             (insert ";;; x.el --- X  -*- lexical-binding: t; -*-\n"
                     ";; Package-Requires: ((emacs \"29.1\") (no-such-package \"1.0\"))\n"
                     ";;; Code:\n(provide 'x)\n;;; x.el ends here\n")
             (emacs-lisp-mode)
             (seq-filter (lambda (problem) (string-match-p "not installable" (nth 3 problem)))
                         (package-lint-buffer))))))
    (let ((package-archive-contents nil)
          (package-alist nil))
      (should-not (funcall not-installable)))
    (let ((package-archive-contents '((other . [(1 0) nil "Other." tar nil])))
          (package-alist nil))
      (should (funcall not-installable)))))
