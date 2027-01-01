;;; $DOOMDIR/config/treemacs/sticky.el -*- lexical-binding: t; -*-
;; The project's title stays at the sidebar's top while its files scroll.
;; Loaded from config/treemacs.el.
;;
;; The sidebar's header line shows the root line ("doom  main ↑2": name,
;; branch, ↑↓) of the project whose files are at the top, as the tree shows
;; it; with several projects, the one in view. Always there (while
;; `+my/treemacs-sticky-title' is on), at the top too: one that came only once
;; the root line was scrolled out flickered (it went while scrolling, and
;; came back when it stopped), and moved the tree down a line as it came. Its
;; :eval reads the title from the tree each time it's drawn: a new branch,
;; ↑↓, another project in view show at once. A click on it goes to the
;; project's line (the first project's: the top of the tree).
;;
;; The tree's first line, the first project's, is hidden: the title shows it
;; (not twice). Checked after each change to that line (only there: cheap),
;; so it stays hidden however the tree changes (drawn anew for another
;; project, a refresh, the project collapsed or expanded, its branch): a
;; collapse takes its newline away, the expansion's comes back outside the
;; overlay, which would show an empty line. (Not before each redisplay:
;; `pre-redisplay-functions' runs only for the selected window, rarely the
;; sidebar.) The other projects' lines stay: they divide the tree. Hidden only
;; while the project is open: collapsed, its line is all there is to open it
;; from. Nothing goes there: keys that would (↑ or k on the first node, ← or h
;; to a top-level node's parent, gg) land on the first node shown. They left
;; the cursor on the hidden line, nothing highlighted, and a TAB or RET right
;; after collapsed the project, the tree gone but for its title.
;;
;; As the tree: the header line starts at the window's edge, the tree after
;; the left fringe (and margin), so the title starts after a space as wide;
;; and it has the sidebar's background (solaire's, darker than the header
;; line's), no box or lines.
;;
;; A tree's projects are its own workspace's (each workspace has its tree),
;; not the one shown's: the first line of another workspace's tree changes
;; too (its branch, written in every tree: branch.el), and looked up in the
;; workspace shown, its project wasn't found, the line shown again: once its
;; workspace was back, twice, in the title and under it (doom-djc.43).

(defun +my/treemacs--own-projects ()
  "The projects of the treemacs tree in the current buffer: its own
workspace's (`+my/treemacs--tree-workspace'), else the one shown's."
  (ignore-errors
    (treemacs-workspace->projects (or (+my/treemacs--tree-workspace)
                                      (treemacs-current-workspace)))))

(defun +my/treemacs--project-at (start)
  "Where the root line is of the project whose nodes are at START's line (that
root line, or above it), in the current treemacs buffer; nil above every
project."
  (let ((top (save-excursion (goto-char start) (line-beginning-position)))
        (best nil))
    (dolist (project (+my/treemacs--own-projects))
      (when-let* ((pos (ignore-errors (treemacs-project->position project)))
                  ((or (integerp pos)
                       (and (markerp pos) (eq (marker-buffer pos) (current-buffer)))))
                  (bol (save-excursion (goto-char pos) (line-beginning-position)))
                  ((<= bol top))
                  ((or (null best) (> bol best))))
        (setq best bol)))
    best))

(defvar +my/treemacs-sticky-map
  (let ((map (make-sparse-keymap)))
    (define-key map [header-line mouse-1] #'+my/treemacs-sticky-goto)
    map)
  "Keys on the sticky title: a click goes to the project's line.")

(defvar +my/treemacs--sticky-hover 'highlight
  "The title's face under the mouse (nil: none, as in neomacs: neomacs.el).")

(defvar-local +my/treemacs--sticky-last nil
  "(TITLE . WHOLE): the title last shown and, if it was cut, the whole of it;
kept while the tree has none to show (drawn anew), not once it has no
projects.")

(defun +my/treemacs--sticky-indent (window)
  "A space as wide as WINDOW's left fringe and margin (see above)."
  (propertize " " 'display
              `(space :width (,(+ (or (car (window-fringes window)) 0)
                                  (* (or (car (window-margins window)) 0)
                                     (frame-char-width (window-frame window))))))))

;; A title wider than the sidebar's text is cut, but in its name: an
;; ellipsis ends what fits of it, and the branch and ↑↓ after it stay. The
;; header line cut it at the window's edge, silently (the tree's line shows
;; that it's cut, the header line not), so a long name hid the branch;
;; hovering shows it whole.
(defvar-local +my/treemacs--sticky-fit nil
  "((TEXT ROOM) . FIT): the last root line TEXT fitted in ROOM pixels.")

(defun +my/treemacs--sticky-width (string)
  "STRING's width in pixels in the header line."
  (let ((string (copy-sequence string)))
    (add-face-text-property 0 (length string) 'header-line t string)
    (string-pixel-width string)))

(defun +my/treemacs--sticky-cut (line room)
  "LINE (a root line) at most ROOM pixels wide: the name cut short with an
ellipsis, what follows it (the branch, ↑↓) kept; LINE itself if it fits."
  (if (<= (+my/treemacs--sticky-width line) room)
      line
    (let* ((beg (if (get-text-property 0 'button line)
                    0
                  (or (next-single-property-change 0 'button line) 0)))
           (end (or (next-single-property-change beg 'button line) (length line)))
           (cut (lambda (n)
                  (concat (substring line 0 (+ beg n))
                          (propertize (truncate-string-ellipsis)
                                      'face (get-text-property beg 'face line))
                          (substring line end))))
           (low 0)
           (high (- end beg)))
      ;; The most of the name that fits.
      (while (< low high)
        (let ((mid (/ (+ low high 1) 2)))
          (if (<= (+my/treemacs--sticky-width (funcall cut mid)) room)
              (setq low mid)
            (setq high (1- mid)))))
      (funcall cut low))))

(defun +my/treemacs--sticky-fitted (line window)
  "LINE (a root line) fitted in WINDOW's text width (see above)."
  (let ((key (list line (window-body-width window t))))
    (unless (equal (car +my/treemacs--sticky-fit) key)
      (setq +my/treemacs--sticky-fit (cons key (+my/treemacs--sticky-cut line (cadr key)))))
    (cdr +my/treemacs--sticky-fit)))

(defun +my/treemacs--sticky-title ()
  "The sticky header line: the root line of the project at the window's top,
as the tree shows it (see above)."
  (let* ((window (selected-window))
         (bol (ignore-errors (+my/treemacs--project-at (window-start window)))))
    (cond
     (bol
      (let* ((line (buffer-substring bol (save-excursion (goto-char bol) (line-end-position))))
             (title (+my/treemacs--sticky-fitted line window)))
        (setq +my/treemacs--sticky-last
              (cons (propertize (string-replace "%" "%%" title) 'mouse-face +my/treemacs--sticky-hover)
                    (unless (string= title line) (string-trim (substring-no-properties line)))))))
     ;; No projects (the last one removed): no title.
     ((null (+my/treemacs--own-projects))
      (setq +my/treemacs--sticky-last nil)))
    (propertize (concat (+my/treemacs--sticky-indent window) (or (car +my/treemacs--sticky-last) ""))
                'local-map +my/treemacs-sticky-map
                'help-echo (concat (when (cdr +my/treemacs--sticky-last)
                                     (concat (cdr +my/treemacs--sticky-last) "\n"))
                                   "mouse-1: go to the project"))))

(defun +my/treemacs-sticky-goto (event)
  "Go to the line of the project whose title was clicked (EVENT)."
  (interactive "e")
  (let ((window (posn-window (event-start event))))
    (when (window-live-p window)
      (select-window window)
      (when-let* ((bol (+my/treemacs--project-at (window-start window))))
        (if (= bol (point-min))
            ;; Hidden: on its first node, the tree from the top.
            (goto-char (+my/treemacs--hidden-end))
          (goto-char bol))
        (ignore-errors (treemacs--evade-image))
        (set-window-start window bol)))))

(defvar-local +my/treemacs--hidden-root nil
  "The overlay hiding the tree's first line (see above).")

(defun +my/treemacs--hidden-end ()
  "Where the tree's first line, if hidden, ends: else its start."
  (if (and (overlayp +my/treemacs--hidden-root) (overlay-buffer +my/treemacs--hidden-root))
      (overlay-end +my/treemacs--hidden-root)
    (point-min)))

(defun +my/treemacs--hide-top-root (&rest _)
  "Hide the tree's first line if it's an open project's (the title shows it),
with its newline; else nothing hidden. Moved only when it changed."
  (let ((end (and +my/treemacs-sticky-title
                  (eql (ignore-errors (+my/treemacs--project-at (point-min))) (point-min))
                  (eq (ignore-errors (save-excursion
                                       (goto-char (point-min))
                                       (treemacs-button-get (treemacs-current-button) :state)))
                      'root-node-open)
                  (save-excursion (goto-char (point-min)) (min (point-max) (line-beginning-position 2))))))
    (cond
     (end
      (unless (overlayp +my/treemacs--hidden-root)
        (add-to-invisibility-spec '+my/treemacs-title)
        (setq +my/treemacs--hidden-root (make-overlay (point-min) end nil nil nil))
        (overlay-put +my/treemacs--hidden-root 'invisible '+my/treemacs-title))
      (unless (and (eq (overlay-buffer +my/treemacs--hidden-root) (current-buffer))
                   (= (overlay-start +my/treemacs--hidden-root) (point-min))
                   (= (overlay-end +my/treemacs--hidden-root) end))
        (move-overlay +my/treemacs--hidden-root (point-min) end (current-buffer))))
     ((overlayp +my/treemacs--hidden-root)
      (delete-overlay +my/treemacs--hidden-root)
      (setq +my/treemacs--hidden-root nil)))))

(defun +my/treemacs--hide-after-change-h (beg _end _length)
  "After a change in the tree's first line (or its newline): hide it again."
  (when (<= beg (1+ (save-excursion (goto-char (point-min)) (line-end-position))))
    (+my/treemacs--hide-top-root)))

(defun +my/treemacs--off-hidden-root-h ()
  "Point on the hidden first line: onto the first node shown (see above)."
  (when (and (overlayp +my/treemacs--hidden-root)
             (overlay-buffer +my/treemacs--hidden-root)
             (< (point) (overlay-end +my/treemacs--hidden-root)))
    (goto-char (overlay-end +my/treemacs--hidden-root))
    (ignore-errors (treemacs--evade-image))))

(defun +my/treemacs--background ()
  "The sidebar's background as shown: its default face's remapping's (solaire's),
else the default face's."
  (or (seq-some (lambda (spec)
                  (cond ((facep spec) (face-background spec nil nil))
                        ((and (consp spec) (keywordp (car spec))) (plist-get spec :background))))
                (let ((remap (alist-get 'default face-remapping-alist)))
                  (if (listp remap) remap (list remap))))
      (face-background 'default nil t)))

(defvar-local +my/treemacs--sticky-remaps nil
  "The header line's faces remapped in the sidebar (their cookies).")

(defun +my/treemacs--sticky-faces ()
  "The header line in the sidebar's background, without box or lines."
  (mapc #'face-remap-remove-relative +my/treemacs--sticky-remaps)
  (setq +my/treemacs--sticky-remaps
        (when +my/treemacs-sticky-title
          (let ((spec (list :background (+my/treemacs--background)
                            :box nil :overline nil :underline nil)))
            (mapcar (lambda (face) (face-remap-add-relative face spec))
                    '(header-line header-line-active header-line-inactive))))))

(defun +my/treemacs-sticky-h ()
  "The sticky title in the sidebar (not in lsp-treemacs' lists), if on."
  (when (+my/treemacs--sidebar-p)
    (setq-local header-line-format
                (and +my/treemacs-sticky-title '(:eval (+my/treemacs--sticky-title))))
    (setq +my/treemacs--sticky-fit nil)   ; measured anew (a new theme's fonts)
    (+my/treemacs--sticky-faces)
    (remove-hook 'pre-redisplay-functions #'+my/treemacs--hide-top-root t)
    (add-hook 'after-change-functions #'+my/treemacs--hide-after-change-h nil t)
    ;; Before a key's command (the tree drawn anew leaves the cursor at its
    ;; top), and after it, before what it went to is selected (selection.el).
    (add-hook 'pre-command-hook #'+my/treemacs--off-hidden-root-h -10 t)
    (add-hook 'post-command-hook #'+my/treemacs--off-hidden-root-h -60 t)
    (+my/treemacs--hide-top-root)))

;; Late: after solaire's remapping of the sidebar's faces, whose background
;; it takes.
(add-hook 'treemacs-mode-hook #'+my/treemacs-sticky-h 90)

(defun +my/treemacs-sticky-all-h (&rest _)
  "The sticky title in every sidebar again (a new theme: its background)."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'treemacs-mode)
        (+my/treemacs-sticky-h)))))

(add-hook 'doom-load-theme-hook #'+my/treemacs-sticky-all-h 90)

;; Treemacs' buffers made before this was loaded (reloading the config); an
;; earlier version's window parameter gone.
(when (featurep 'treemacs)
  (+my/treemacs-sticky-all-h)
  (dolist (window (window-list-1 nil 'nomini t))
    (when (and (window-parameter window 'header-line-format)
               (with-current-buffer (window-buffer window) (derived-mode-p 'treemacs-mode)))
      (set-window-parameter window 'header-line-format nil))))
