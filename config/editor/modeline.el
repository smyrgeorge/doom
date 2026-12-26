;;; $DOOMDIR/config/editor/modeline.el -*- lexical-binding: t; -*-
;; Mode line (doom-modeline) tweaks.
;; Loaded from config/editor.el.

;; MODE LINE
;; A space after the mode line's last item on the right (e.g. flycheck's
;; checkmark), which touched the window's edge. In every layout doom-modeline
;; has (file buffers, magit, treemacs...).
(after! doom-modeline
  (dolist (modeline doom-modeline--modelines)
    (pcase-let ((`(,name ,lhs ,rhs) modeline))
      (when (and rhs (not (equal (car (last rhs)) " ")))
        (doom-modeline-def-modeline name lhs (append rhs '(" ")))))))

;; EACH WINDOW ITS OWN LAYOUT
;; doom-modeline's narrow layout (the buffer's name only, less on the right:
;; `doom-modeline--limited-width-p', in windows of
;; `doom-modeline-window-width-limit' columns or less) is a buffer's, worked
;; out from the selected window's width as windows change: a narrow pane not
;; selected got the wide layout, its path pushing the rest off. Each mode line
;; now works it out for its own window as it's drawn.
;; In the wide layout, a deep project path (Doom's: relative-from-project)
;; pushed the position and the right side off (a Kotlin file's in 100
;; columns). Each mode line now shows the path its window has room for, the
;; rest of the line whole: the path, else its folders cut to their first
;; letter (truncate-with-project: app/s/m/k/c/e/a/AgreementController.kt),
;; else the file's name.
;; Not when the selected window doesn't show the buffer: Emacs works out a
;; window's mode line, to know its height, as Lisp asks for that window's
;; geometry (`pos-visible-in-window-p', `window-text-pixel-size'), another
;; window selected. Measured there, the sides were formatted in the selected
;; window's buffer (the treemacs pane's: doom-modeline's modals segment failed
;; on its evil state, `void-function nil', hundreds of times) and the choice
;; kept on the wrong window. doom-modeline's format is used as it is then.

(defvar-local +my/modeline--names nil
  "The names the mode line can show for the buffer, the longest first:
doom-modeline's (its style's), its folders shortened, the file's name (see
above). Set with doom-modeline's own.")

(defun +my/modeline-names-a (&rest _)
  "After doom-modeline worked out the buffer's name (its style's): the
shorter ones too, in `+my/modeline--names'."
  (setq +my/modeline--names
        (when-let* ((full doom-modeline--buffer-file-name))
          (cons full
                (and buffer-file-name
                     (let (names)
                       (dolist (style '(truncate-with-project file-name))
                         (when-let* ((name (ignore-errors
                                             (save-match-data
                                               (let ((doom-modeline-buffer-file-name-style style))
                                                 (doom-modeline-buffer-file-name))))))
                           (when (< (string-width name) (string-width (or (car names) full)))
                             (push name names))))
                       (nreverse names)))))))

(defun +my/modeline--string-width (string)
  "STRING's width in the mode line: pixels (a terminal's columns)."
  (let ((string (copy-sequence string)))
    (add-face-text-property 0 (length string) 'mode-line t string)
    (doom-modeline-string-pixel-width string)))

;; A layout's format (doom-modeline's) is its left side, a space up to the
;; right side (its width, worked out, in the space's `display'), the right
;; side; each side drawn in the selected window (the one whose mode line is).
;; Its left side is formatted here, once, to measure it, and that text kept
;; in the format in place of its forms: Emacs ran them again to draw it, each
;; segment twice a render (Nyan Cat's too). The right side is formatted again
;; only to choose: its width is in the space's `display'.
(defun +my/modeline--left (format)
  "The text of FORMAT's left side, as drawn (see above)."
  (format-mode-line (car format)))

(defun +my/modeline--right (format)
  "The text of FORMAT's right side, as drawn (see above)."
  (format-mode-line (nth 2 format)))

(defun +my/modeline--verbatim (text)
  "TEXT as a mode line shows it as it is: each % doubled, with its text
properties (a % alone starts a %-construct)."
  (let ((start 0) parts)
    (while-let ((at (string-search "%" text start)))
      (push (substring text start (1+ at)) parts)
      (push (substring text at (1+ at)) parts)
      (setq start (1+ at)))
    (push (substring text start) parts)
    (apply #'concat (nreverse parts))))

(defun +my/modeline--with-left (format left)
  "FORMAT with LEFT, its left side's text, in place of its forms (see above)."
  (cons (+my/modeline--verbatim left) (cdr format)))

(defun +my/modeline--room ()
  "The width the selected window's mode line has, as
`+my/modeline--string-width' counts."
  (- (window-pixel-width) (window-right-divider-width) (window-scroll-bar-width)))

(defun +my/modeline--choose (names shown left right)
  "The first of NAMES the selected window's mode line has room for, its
sides LEFT (showing SHOWN, one of NAMES) and RIGHT; else the last one."
  (let ((room (- (+my/modeline--room) (+my/modeline--string-width right)))
        (others (- (+my/modeline--string-width left) (+my/modeline--string-width shown))))
    (or (seq-find (lambda (name) (<= (+ others (+my/modeline--string-width name)) room)) names)
        (car (last names)))))

;; NARROWER STILL
;; Under ~40 columns doom-modeline's narrow layout was wider than its window:
;; the position and the right side cut at its edge. The right side's segments
;; now go first, from its left (the check, last, kept longest); then the
;; buffer's name is cut with …: the name and the position always shown,
;; nothing past the window's edge. A right side with text whose
;; `+my/modeline-keep' property is t (the Beads list's counts,
;; config/beads/bar.el) stays whole: the name is cut for it.

(defun +my/modeline--space (space old width)
  "SPACE, a layout's (aligning its right side, OLD wide), for a right side
WIDTH wide."
  (propertize " " 'face (get-text-property 0 'face space)
              'display (pcase (get-text-property 0 'display space)
                         (`(space :align-to (- ,edge (,_))) `(space :align-to (- ,edge (,width))))
                         (`(space :align-to (,n)) `(space :align-to (,(+ n (- old width)))))
                         (display display))))

(defun +my/modeline--name-span (left)
  "Where the buffer's name is in LEFT (a mode line's left side, drawn):
\(START . END), or nil."
  (let ((pos 0))
    (while (and pos (not (string-prefix-p "Buffer name" (or (get-text-property pos 'help-echo left) ""))))
      (setq pos (next-single-property-change pos 'help-echo left)))
    (and pos (cons pos (next-single-property-change pos 'help-echo left (length left))))))

(defun +my/modeline--cut (left span length)
  "LEFT with the buffer's name (at SPAN) cut to LENGTH characters and …."
  (concat (substring left 0 (+ (car span) length))
          (apply #'propertize "…" (text-properties-at (car span) left))
          (substring left (cdr span))))

(defun +my/modeline--cut-length (left span room)
  "How many characters of the buffer's name (at SPAN in LEFT) to keep for LEFT,
cut (`+my/modeline--cut'), to be ROOM wide at most: one at least."
  (let ((length (- (cdr span) (car span) 1)))
    (while (and (> length 1)
                (> (+my/modeline--string-width (+my/modeline--cut left span length)) room))
      (cl-decf length))
    length))

(defun +my/modeline--narrower (format left)
  "FORMAT, a narrow layout's, its left side drawn LEFT, that text shown
\(`+my/modeline--with-left'): as it is if it has room in the selected
window; else, its right side to be kept (see above), the name cut for it;
else its right side's segments dropped, else its left side alone, the name
cut. What was chosen is kept for the window while its
width and the sides' are the same (the right side's as doom-modeline worked
it out, in the space's `display')."
  (let* ((rhs (nth 2 format))
         (key (list (current-buffer) (window-pixel-width) (string-width left)
                    (get-text-property 0 'display (nth 1 format))))
         (kept (window-parameter nil '+my/modeline-narrower))
         (choice (if (equal (car kept) key)
                     (cdr kept)
                   (let* ((right (format-mode-line (cons "" rhs)))
                          (room (+my/modeline--room))
                          (left-width (+my/modeline--string-width left))
                          (dropped 0)
                          (segments rhs)
                          (width (+my/modeline--string-width right))
                          (span (+my/modeline--name-span left))
                          (keep (and span (> (+ left-width width) room)
                                     (text-property-any 0 (length right) '+my/modeline-keep t right))))
                     (while (and segments (not keep) (> (+ left-width width) room))
                       (setq segments (cdr segments)
                             dropped (1+ dropped)
                             width (+my/modeline--string-width (format-mode-line (cons "" segments)))))
                     (cdr (set-window-parameter
                           nil '+my/modeline-narrower
                           (cons key
                                 (cond (keep
                                        (list 'name (+my/modeline--cut-length left span (- room width))))
                                       ((zerop dropped) nil)
                                       ((<= (+ left-width width) room)
                                        (list 'drop dropped (+my/modeline--string-width right) width))
                                       (span
                                        (list 'cut (+my/modeline--cut-length left span room)))
                                       (t (list 'cut nil))))))))))
    (pcase choice
      ('nil (+my/modeline--with-left format left))
      (`(name ,length)
       (+my/modeline--with-left
        format (+my/modeline--cut left (+my/modeline--name-span left) length)))
      (`(drop ,dropped ,old ,width)
       (list (+my/modeline--verbatim left) (+my/modeline--space (nth 1 format) old width)
             (nthcdr dropped rhs)))
      (`(cut ,length)
       (let ((span (+my/modeline--name-span left)))
         (list (+my/modeline--verbatim
                (if (and span length) (+my/modeline--cut left span length) left))))))))

(defun +my/modeline-fit-a (fn &rest args)
  "A doom-modeline layout's format (FN with ARGS) for the window whose mode
line is drawn (the selected one then): the narrow layout if it's narrow,
fitted (see NARROWER STILL); in the wide one, the longest name it has room
for with the rest of the line \(see above). Measuring each time took 4
times doom-modeline's own: what was chosen is kept for the window while its
width, the left side's and the right side's are the same. Its left side
as text, formatted once (see above). The selected window showing another
buffer (see above): doom-modeline's format as it is."
  (if (not (eq (window-buffer) (current-buffer)))
      (apply fn args)
    (+my/modeline--fit fn args)))

(defun +my/modeline--fit (fn args)
  "FN's format with ARGS, fitted to the selected window (see
`+my/modeline-fit-a'). The left side formatted with the name the window
showed last, again only if another is chosen."
  (doom-modeline-window-size-change)
  (unless (or +my/modeline--names doom-modeline--limited-width-p)
    (doom-modeline-update-buffer-file-name))
  (let* ((names (and (not doom-modeline--limited-width-p) +my/modeline--names))
         (kept (window-parameter nil '+my/modeline-fit))
         (shown (car (or (member (cdr kept) names) names))))
    (when names
      (setq doom-modeline--buffer-file-name shown))
    (let ((format (apply fn args)))
      (cond
       ((not (and (consp format) (= (length format) 3))) format)
       (doom-modeline--limited-width-p
        (+my/modeline--narrower format (+my/modeline--left format)))
       ((cdr names)
        (let* ((left (+my/modeline--left format))
               ;; The left side's width but the name's.
               (key (list (current-buffer) (window-pixel-width) names
                          (- (string-width left) (string-width shown))
                          (get-text-property 0 'display (nth 1 format)))))
          (unless (equal (car kept) key)
            (let ((name (+my/modeline--choose names shown left (+my/modeline--right format))))
              (set-window-parameter nil '+my/modeline-fit (cons key name))
              (unless (eq name shown)
                (setq doom-modeline--buffer-file-name name
                      left (+my/modeline--left format)))))
          (+my/modeline--with-left format left)))
       (t format)))))

;; WHILE A SCROLL GOES ON
;; Each frame of a wheel or trackpad scroll draws the window's mode line again:
;; doom-modeline's built anew each time (its segments run, the line measured),
;; ~70 KB of garbage a frame: a pause to collect it every few seconds of a
;; fast scroll. Meanwhile a window's mode line is built at most every
;; `+my/modeline-scroll-interval' seconds, as text (`format-mode-line',
;; `+my/modeline--verbatim'), and that text shown between; built once more
;; after the last frame, the scroll's end shown. Not the layout's format
;; kept: its right side is forms Emacs runs at each frame.
(defvar +my/modeline--later nil
  "The timer building again the mode lines kept (see above).")

(defun +my/modeline-scroll-a (fn &rest args)
  "A doom-modeline layout's format (FN with ARGS) for the selected window;
while a scroll goes on, its text, kept (see above): the window's last if
built less than `+my/modeline-scroll-interval' ago, for the same layout,
buffer, width and selected window."
  (if (not (and (eq (window-buffer) (current-buffer)) ; see above
                (fboundp '+my/smooth-scrolling-p) (+my/smooth-scrolling-p)))
      (apply fn args)
    (let ((key (list (current-buffer) (window-pixel-width)
                     (bound-and-true-p doom-modeline--selected-window)))
          (kept (window-parameter nil '+my/modeline-kept)))
      (if-let* (((and kept (eq (nth 0 kept) fn) (equal (nth 1 kept) key)))
                (wait (- (+ (nth 2 kept) +my/modeline-scroll-interval) (float-time)))
                ((> wait 0)))
          (progn
            (unless (timerp +my/modeline--later)
              (setq +my/modeline--later (run-at-time wait nil #'+my/modeline--build-later)))
            (nth 3 kept))
        (let ((text (+my/modeline--verbatim (format-mode-line (apply fn args)))))
          (set-window-parameter nil '+my/modeline-kept (list fn key (float-time) text))
          text)))))

(defun +my/modeline--build-later ()
  "The mode lines kept (`+my/modeline-scroll-a') built again at the next redisplay."
  (setq +my/modeline--later nil)
  (force-mode-line-update t))

(defun +my/modeline-fit-layout-a (name &rest _)
  "After `doom-modeline-def-modeline' NAME: its format fitted to each
window (`+my/modeline-fit-a'), kept while a scroll goes on
\(`+my/modeline-scroll-a', outside it)."
  (let ((format (intern (format "doom-modeline-format--%s" name))))
    (advice-add format :around #'+my/modeline-fit-a)
    (advice-add format :around #'+my/modeline-scroll-a '((depth . -50)))))

(after! doom-modeline
  (advice-add 'doom-modeline-update-buffer-file-name :after #'+my/modeline-names-a)
  (advice-add 'doom-modeline-def-modeline :after #'+my/modeline-fit-layout-a)
  (dolist (modeline doom-modeline--modelines)
    (+my/modeline-fit-layout-a (car modeline))))

;; MATCHES IN IEDIT
;; In iedit (evil-multiedit: M-d, R), doom-modeline's match counter says
;; which occurrence the cursor is on; on none, the closest before it, found
;; with (save-excursion (iedit-prev-occurrence)): no argument, which iedit's
;; code takes for `(< nil 0)' (its docstring says 1). The mode line failed at
;; each redisplay then ("Error during redisplay: (eval
;; (doom-modeline-segment--matches) t) signaled (wrong-type-argument
;; number-or-marker-p nil)"). Called so (only doom-modeline does: a key
;; passes its number), it goes to the start of the closest occurrence before
;; point, quietly: not round to the last (before the first: -), nothing said,
;; iedit's index and wrapping left alone, as a mode line should.

(defvar iedit-occurrences-overlays)

(defun +my/modeline-iedit-prev-a (fn &optional arg)
  "`iedit-prev-occurrence' (FN) with ARG; without one (doom-modeline's
match counter): to the start of the closest occurrence before point,
quietly (see above)."
  (if arg
      (funcall fn arg)
    (when-let* ((starts (delq nil (mapcar (lambda (overlay)
                                            (when-let* ((start (overlay-start overlay)))
                                              (and (< start (point)) start)))
                                          iedit-occurrences-overlays))))
      (goto-char (apply #'max starts)))))

(advice-add 'iedit-prev-occurrence :around #'+my/modeline-iedit-prev-a)

;; AGENT UI'S VIEWS
;; Under a session's Agent UI views (agent-ui-pane.el), doom-modeline's
;; mode line, as tall and coloured as the windows' beside them: Agent UI's
;; own bar was a header line's, shorter (`agent-ui-pane-mode-line', set in
;; config/agent-ui.el). A canvas's layout, wherever it shows (a view, a
;; run's pane, a project dashboard): the main one, with what Agent UI's bar said
;; in place of the major mode (it said Agent UI too): "Agent UI · 2 views"
;; under the leftmost view (its keys, muted, under the rightmost: this config
;; says none); elsewhere the major mode.
(after! doom-modeline
  (doom-modeline-def-segment agent-ui
    "What Agent UI's bar says under this view (`agent-ui-pane-mode-line-text'),
else the major mode."
    (if-let* ((text (and (fboundp 'agent-ui-pane-mode-line-text) (agent-ui-pane-mode-line-text))))
        (let ((sep (doom-modeline-spc)))
          (concat
           (when (car text)
             (concat sep (propertize (car text) 'face (doom-modeline-face 'doom-modeline-buffer-major-mode))))
           (when (cdr text)
             (concat sep (propertize (cdr text) 'face (doom-modeline-face 'shadow))))))
      (doom-modeline-segment--major-mode)))
  (pcase-let ((`(,_ ,lhs ,rhs) (assq 'main doom-modeline--modelines)))
    (doom-modeline-def-modeline 'agent-ui lhs (cl-substitute 'agent-ui 'major-mode rhs)))
  (add-to-list 'doom-modeline-mode-alist '(agent-ui-canvas-mode . agent-ui)))
