;;; $DOOMDIR/config/email/reading.el -*- lexical-binding: t; -*-
;; Reading a message: its HTML, dark or light; the toolbar. Loaded from
;; config/email.el.

(declare-function notmuch-show-get-message-properties "notmuch-show" ())
(declare-function notmuch-show-refresh-view "notmuch-show" (&optional reset-state))
(declare-function notmuch-show-mapc "notmuch-show" (function))
(declare-function notmuch-show-message-extent "notmuch-show" ())
(declare-function notmuch-show-message-visible "notmuch-show" (props visible-p))
(declare-function notmuch-show-clean-address "notmuch-show" (address))
(declare-function notmuch-show-mime-type "notmuch-show" (part))
(declare-function notmuch-match-content-type "notmuch-lib" (t1 t2))
(declare-function notmuch-tag-format-tags "notmuch-tag" (tags orig-tags &optional face))
(declare-function notmuch-get-bodypart-text "notmuch-lib" (msg part process-crypto &optional cache))
(defvar notmuch-show-process-crypto)
(defvar shr-use-colors)

;; DARK OR LIGHT
;; A message's HTML (shr draws it) follows the theme's look (dark beside a
;; dark theme), until Dark (the toolbar) turns every message dark or light,
;; for the session. Dark: the theme's colours, the message's own left out
;; (on a dark page, its white blocks and dark text didn't read). Light: the
;; message's own colours, on a white page (`+my/email-light-page'), shr
;; keeping a colour readable against that page, not the theme's.
(defvar +my/email--light nil
  "Non-nil while a message's HTML is drawn light.")

(defun +my/email-dark-p ()
  "Non-nil if a message's HTML is drawn dark (see above)."
  (pcase +my/email-look
    ('dark t)
    ('light nil)
    (_ (eq (frame-parameter nil 'background-mode) 'dark))))

(defun +my/email--html-a (fn &rest args)
  "Around notmuch's text/html part: drawn dark or light (see above)."
  ;; Loaded first: its options bound below, not unbound once it's loaded.
  (require 'shr)
  (let ((start (point))
        (dark (+my/email-dark-p)))
    (prog1 (let ((shr-use-colors (not dark))
                 (+my/email--light (not dark)))
             (apply fn args))
      (unless dark
        ;; Under the message's own colours (appended: they come first).
        (add-face-text-property start (point)
                                `(:background ,(car +my/email-light-page)
                                  :foreground ,(cdr +my/email-light-page) :extend t)
                                t)))))

(advice-add 'notmuch-show-insert-part-text/html :around #'+my/email--html-a)

(defun +my/email--light-colors-a (fn fg bg)
  "Around `shr-color-check': drawn light, a colour the message leaves out is
the white page's, not the theme's (shr fixes the other against it)."
  (if +my/email--light
      (funcall fn (or fg (cdr +my/email-light-page)) (or bg (car +my/email-light-page)))
    (funcall fn fg bg)))

(advice-add 'shr-color-check :around #'+my/email--light-colors-a)

(defun +my/email-toggle-dark ()
  "Every message's HTML dark or light, for the session (see above)."
  (interactive)
  (setq +my/email-look (if (+my/email-dark-p) 'light 'dark))
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (derived-mode-p 'notmuch-show-mode)
        (notmuch-show-refresh-view)))))

;; THE TOOLBAR
;; A thread's header line, as the Markdown preview's and the images' (an
;; icon and a label, the header line's colours, the hand over them): Reply,
;; Reply all, Forward on its left, each on the message the cursor's in; how
;; it's shown on its right: Dark (the PDF viewer's crescent, lit while dark),
;; Browser. The subject's with the message's headers, above To and Date
;; (config/email.el). In a narrow window, icons only.
(defconst +my/email--tools
  '((reply     "nf-md-reply"                      "Reply"     "↩")
    (reply-all "nf-md-reply_all"                  "Reply all" "⇇")
    (forward   "nf-md-share"                      "Forward"   "↪")
    (browser   "nf-cod-link_external"             "Browser"   "↗"))
  "(NAME NERD-ICON LABEL TEXT): a button's icon and label; TEXT its icon
where Nerd icons aren't loaded.")

(defconst +my/email--dark-svg
  "<svg xmlns=\"http://www.w3.org/2000/svg\" viewBox=\"0 0 16 16\" width=\"16\" height=\"16\" fill=\"none\" stroke=\"%s\" stroke-width=\"1.4\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"M13.5 9.5A6 6 0 0 1 6.5 2.5a6 6 0 1 0 7 7z\"/></svg>"
  "The PDF viewer's crescent (config/pdf/pdf.js), its colour to `format'.")

(defun +my/email--tool-icon (name &optional short)
  "Button NAME's icon and label (`+my/email--tools'); SHORT, its icon alone."
  (pcase-let* ((`(,_ ,icon ,label ,text) (assq name +my/email--tools))
               (glyph (or (and (fboundp 'nerd-icons-mdicon)
                               (ignore-errors
                                 (if (string-prefix-p "nf-md-" icon)
                                     (nerd-icons-mdicon icon)
                                   (nerd-icons-codicon icon))))
                          text)))
    (if short glyph (concat glyph " " label))))

(defvar +my/email--click-maps (make-hash-table :test #'eq)
  "A keymap per command clicked in the toolbar.")

(defun +my/email--click-map (command)
  "The keymap of a button running COMMAND, in the window clicked."
  (or (gethash command +my/email--click-maps)
      (puthash command
               (let ((map (make-sparse-keymap)))
                 ;; Not the header line's own: dragging it.
                 (define-key map [header-line down-mouse-1] #'ignore)
                 (define-key map [header-line mouse-1]
                             (lambda (event)
                               (interactive "e")
                               (let ((window (posn-window (event-start event))))
                                 (when (window-live-p window)
                                   (select-window window))
                                 (call-interactively command))))
                 map)
               +my/email--click-maps)))

(defun +my/email--tool (text help command &optional state)
  "A button showing TEXT, running COMMAND when clicked, HELP its tooltip.
STATE: on (lit), off (can't be used here: no click) or nil."
  (let ((text (concat " " text " ")))
    (add-face-text-property 0 (length text)
                            (pcase state
                              ('on '+my/email-toolbar-on)
                              ('off '+my/email-toolbar-off)
                              (_ '+my/email-toolbar-button))
                            t text)
    (if (eq state 'off)
        (propertize text 'help-echo help)
      (propertize text
                  ;; Its own (a new list): buttons side by side aren't
                  ;; highlighted as one.
                  'mouse-face (list 'header-line-highlight)
                  'pointer 'hand
                  'help-echo help
                  'local-map (+my/email--click-map command)))))

(defun +my/email--dark-icon ()
  "Dark's icon: the crescent, in the accent colour while dark, else the
toolbar's; Nerd's moon where SVG can't be drawn."
  (let ((colour (face-foreground (if (+my/email-dark-p) '+my/email-toolbar-on '+my/email-toolbar-button)
                                 nil t)))
    (if (and colour (display-images-p) (image-type-available-p 'svg))
        (propertize " " 'display (create-image (format +my/email--dark-svg colour) 'svg t :ascent 'center))
      (or (ignore-errors (nerd-icons-mdicon "nf-md-weather_night")) "☾"))))

(defun +my/email--html-part (part)
  "PART's first text/html part (PART a message's, or a list of them), or nil."
  (cond ((null part) nil)
        ((and (consp part) (not (keywordp (car part))))
         (seq-some #'+my/email--html-part part))
        ((equal (plist-get part :content-type) "text/html") part)
        ((consp (plist-get part :content))
         (+my/email--html-part (plist-get part :content)))))

(defun +my/email--toolbar-buttons (short)
  "The toolbar's buttons (see above), (LEFT . RIGHT); SHORT, icons only."
  (let* ((message (ignore-errors (notmuch-show-get-message-properties)))
         (html (+my/email--html-part (plist-get message :body))))
    (cons (concat (+my/email--tool (+my/email--tool-icon 'reply short) "Reply to the sender"
                                   #'notmuch-show-reply-sender)
                  (+my/email--tool (+my/email--tool-icon 'reply-all short) "Reply to everyone"
                                   #'notmuch-show-reply)
                  (+my/email--tool (+my/email--tool-icon 'forward short) "Forward"
                                   #'notmuch-show-forward-message))
          (concat (+my/email--tool (+my/email--dark-icon) (if (+my/email-dark-p) "Light" "Dark")
                                   #'+my/email-toggle-dark (and (+my/email-dark-p) 'on))
                  (+my/email--tool (+my/email--tool-icon 'browser short)
                                   (if html "The message's HTML in your browser" "No HTML in this message")
                                   #'+my/email-open-in-browser (unless html 'off))))))

(defun +my/email-toolbar ()
  "A thread's header line: its toolbar (see above), its right part at the
window's right edge."
  (pcase-let* ((`(,left . ,right) (+my/email--toolbar-buttons nil))
               (`(,left . ,right) (if (> (+ (string-width left) (string-width right) 4) (window-width))
                                      (+my/email--toolbar-buttons t)
                                    (cons left right))))
    (concat left
            (propertize " " 'display `(space :align-to (- right (,(+ (string-pixel-width right) 4)))))
            right)))

(defun +my/email-toolbar-format (_subject)
  "A thread's header line (`notmuch-show-header-line', config/email.el): the
toolbar, not its subject."
  '(:eval (+my/email-toolbar)))

;; A MESSAGE'S HEADERS
;; From: first, as the headers under it (Subject, To, Cc, Date), then Tags:
;; every tag but notmuch's own (`+my/email-message-quiet-tags'), inbox and
;; important too (the lists leave those out), a star and a paperclip as
;; icons, the others small labels; the line hidden when none's left. In place of notmuch's first line (who, the
;; date again, its tags in brackets), which notmuch writes again when a tag
;; changes: Tags: written again then too. Folded, a message shows its From:.
(defvar +my/email--tags nil
  "The tags of the message whose headers are being written: (TAGS
. ORIGINAL-TAGS).")

(defun +my/email--headerline-a (message _depth tags &optional original-tags)
  "In place of `notmuch-show-insert-headerline': From: (see above)."
  (let ((from (notmuch-sanitize (notmuch-show-clean-address
                                 (plist-get (plist-get message :headers) :From)))))
    ;; A right-to-left name: the line left-to-right still (notmuch's way).
    (when (string-match "\\cR" from)
      (insert (propertize (string ?\x200e) 'invisible t)))
    (insert (propertize "From:" 'face 'message-header-name) " "
            (propertize from 'face 'notmuch-message-summary-face) "\n")
    (setq +my/email--tags (cons tags (or original-tags tags)))))

(advice-add 'notmuch-show-insert-headerline :override #'+my/email--headerline-a)

(defun +my/email--tag-chip (tag)
  "TAG on a message's Tags: line: a star, a paperclip, else a small label."
  (pcase tag
    ("flagged" (+my/email--tag-icon tag "nf-md-star" 'warning))
    ("attachment" (+my/email--tag-icon tag "nf-md-paperclip"))
    (_ (+my/email--tag-label tag))))

(defun +my/email--tags-line (tags _original-tags)
  "Tags: each of TAGS but `+my/email-message-quiet-tags' (see above); hidden
when none's left."
  (let ((shown (mapconcat #'+my/email--tag-chip
                          (seq-remove (lambda (tag) (member tag +my/email-message-quiet-tags)) tags)
                          " ")))
    (propertize (concat (propertize "Tags:" 'face 'message-header-name) " " shown "\n")
                '+my/email-tags t
                'invisible (string-empty-p shown))))

(defun +my/email--headers-a (fn headers)
  "Around `notmuch-show-insert-headers': Tags: after them (see above)."
  (funcall fn headers)
  (when +my/email--tags
    (insert (+my/email--tags-line (car +my/email--tags) (cdr +my/email--tags)))))

(advice-add 'notmuch-show-insert-headers :around #'+my/email--headers-a)

(defun +my/email--update-tags-a (&rest _)
  "After notmuch wrote a message's From: again (its tags changed): its Tags:
too."
  (when +my/email--tags
    (save-excursion
      (pcase-let* ((`(,top . ,bottom) (notmuch-show-message-extent))
                   (start (text-property-any top bottom '+my/email-tags t)))
        (when start
          (let ((inhibit-read-only t)
                (length (- (next-single-property-change start '+my/email-tags nil bottom) start)))
            (goto-char start)
            (insert (+my/email--tags-line (car +my/email--tags) (cdr +my/email--tags)))
            (delete-region (point) (+ (point) length))))))))

(advice-add 'notmuch-show-update-tags :after #'+my/email--update-tags-a)

;; A MESSAGE'S PARTS
;; notmuch's [ TYPE ] line before each part only where it's of use (a click
;; on it folds the part, or unfolds it): an attachment (opened or saved), a
;; part folded (the plain text), a message's HTML (its first HTML part: Apple
;; Mail splits its HTML around attachments, a line a piece). Not a message's
;; structure ([ multipart/alternative ]), the plain text shown, nor an image
;; its HTML shows (a logo in a signature: an image with a content-id, not an
;; attachment).
(defvar +my/email--html-button nil
  "Non-nil once the message being drawn has its HTML's [ text/html ] line.")

(defun +my/email-part-button-p (part hide)
  "Whether PART (HIDE: folded) gets notmuch's [ TYPE ] line (see above);
`notmuch-show-insert-header-p-function'."
  (let ((type (notmuch-show-mime-type part)))
    (cond ((notmuch-match-content-type type "multipart/*") nil)
          ((and (plist-get part :content-id)
                (string-prefix-p "image/" type)
                (not (equal (plist-get part :content-disposition) "attachment")))
           nil)
          (hide t)
          ((equal type "text/html")
           (unless +my/email--html-button
             (setq +my/email--html-button t)))
          ((notmuch-match-content-type type "text/*") nil)
          (t t))))

(defun +my/email--lazy-part-a (_part-args button)
  "After notmuch drew a folded part, unfolding it: it ends with a line break,
inside it (folded again, hidden with it). notmuch takes the one after it
away: a part ending without one (most do, MIME's last line break the
boundary's) had the next part's line on its last."
  (when-let* ((overlay (button-get button 'overlay)))
    (let ((end (overlay-end overlay)))
      (unless (eq (char-before end) ?\n)
        (let ((inhibit-read-only t))
          (save-excursion
            (goto-char end)
            (insert "\n"))
          (move-overlay overlay (overlay-start overlay) (1+ end)))))
    ;; Nor the gap after its card folded with it.
    (+my/email--off-the-gap overlay)))

(advice-add 'notmuch-show-lazy-part :after #'+my/email--lazy-part-a)

(defun +my/email--html-button-a (fn &rest args)
  "Around `notmuch-show-insert-msg': its first HTML part a [ text/html ]
line (see above)."
  (let ((+my/email--html-button nil))
    (apply fn args)))

(advice-add 'notmuch-show-insert-msg :around #'+my/email--html-button-a)

;; A THREAD: EVERY MESSAGE, EACH A CARD
;; Every message open, the thread shown from its first: notmuch opened only
;; those its list matched (from the inbox, your replies, tagged sent, not
;; inbox, were one line each), and began at the first of those. Each message
;; a card: a background a shade off the page's from its first line to its
;; last (wrapped lines too), its headers (From to Tags) a shade more, a
;; column of each line's shade on its left; a gap of the page's between
;; cards, a column of it on their right; no left fringe (with the page's
;; column it was a grey bar down the left), no indenting by depth (a
;; back-and-forth was a staircase). The gap is a card's last line break, in
;; the page's colours, the line before it ended by a line break of the
;; card's: a line's left column is drawn from the text it starts with, and a
;; gap drawn at the next card's first line took that line's. Under what a
;; message colours itself (the HTML drawn light, its own colours): those come
;; first. Text notmuch adds later (a part unfolded, a tag changed) joins its
;; card.
(defvar-local +my/email--carding nil
  "Non-nil once a thread's cards are drawn: text added later joins them.")

(defun +my/email--shade (amount)
  "The page's background AMOUNT (0 to 1) of the way to its text's colour,
or nil (colours unknown: a terminal's own)."
  (require 'color)
  (let ((page (ignore-errors (color-name-to-rgb (face-background 'default nil t))))
        (text (ignore-errors (color-name-to-rgb (face-foreground 'default nil t)))))
    (when (and page text)
      (apply #'color-rgb-to-hex
             (append (cl-mapcar (lambda (a b) (+ a (* amount (- b a)))) page text) '(2))))))

(defun +my/email--card-faces ()
  "The cards' faces: (PAGE CARD FIRST-LINE), plists; nil where the colours
are unknown (no cards drawn, the gaps kept)."
  (let ((card (+my/email--shade +my/email-card-shade)))
    (when card
      (list `(:background ,(face-background 'default nil t) :extend t)
            `(:background ,card :extend t)
            `(:background ,(+my/email--shade (* 2 +my/email-card-shade)) :extend t)))))

(defun +my/email--add-face (start end face)
  "FACE under the text from START to END's own, where it isn't already
\(text added in pieces had it once a piece)."
  (let ((pos start))
    (while (< pos end)
      (let ((next (next-single-property-change pos 'face nil end))
            (old (get-text-property pos 'face)))
        (unless (or (equal old face)
                    (and (consp old) (not (keywordp (car old))) (member face old)))
          (add-face-text-property pos next face t))
        (setq pos next)))))

(defun +my/email--card-text (start end &optional faces)
  "The text from START to END in its message's card (see above), FACES
`+my/email--card-faces'."
  (pcase-let* ((`(,_page ,card ,first) (or faces (+my/email--card-faces)))
               (`(,top . ,bottom) (save-excursion (goto-char start) (notmuch-show-message-extent)))
               ;; Its headers, From to Tags (see A MESSAGE'S HEADERS).
               (tags (text-property-any top (min bottom (point-max)) '+my/email-tags t))
               (first-end (save-excursion (goto-char (or tags top))
                                          (min (point-max) (1+ (line-end-position))))))
    (when card
      (let ((band (propertize " " 'face first))
            (body (propertize " " 'face card)))
        (with-silent-modifications
          (when (< start first-end)
            (+my/email--add-face start (min end first-end) first)
            (put-text-property start (min end first-end) 'line-prefix band)
            (put-text-property start (min end first-end) 'wrap-prefix band))
          (when (> end first-end)
            (+my/email--add-face (max start first-end) end card)
            (put-text-property (max start first-end) end 'line-prefix body)
            (put-text-property (max start first-end) end 'wrap-prefix body))
          ;; A quoted original unfolded (config/email/quotes.el): a bar in
          ;; the accent colour down its left.
          (let ((bar (concat body
                             (propertize "▎" 'face (append (list :foreground (face-foreground 'link nil t))
                                                           card))
                             body))
                (pos start))
            (while (setq pos (text-property-not-all pos end '+my/email-quoted nil))
              (let ((stop (next-single-property-change pos '+my/email-quoted nil end)))
                (put-text-property pos stop 'line-prefix bar)
                (put-text-property pos stop 'wrap-prefix bar)
                (setq pos stop)))))))))

(defun +my/email--part-overlays (start end)
  "The overlays notmuch folds parts with (each its [ TYPE ] button's), of the
buttons from START to END."
  (let ((button (next-button start t))
        overlays)
    (while (and button (< (button-start button) end))
      (when-let* ((overlay (button-get button 'overlay)))
        (push overlay overlays))
      (setq button (next-button (button-end button))))
    overlays))

(defun +my/email--off-the-gap (overlay)
  "OVERLAY, a part's fold, ending before the gap it reached (the part last
in its message): folded, the gap went with it."
  (when-let* ((gap (seq-find (lambda (other) (overlay-get other '+my/email-gap))
                             (overlays-in (overlay-start overlay) (overlay-end overlay))))
              ((< (overlay-start overlay) (overlay-start gap) (overlay-end overlay))))
    (move-overlay overlay (overlay-start overlay) (overlay-start gap))))

(defun +my/email--card-gap (top end faces)
  "The gap after the card from TOP to END (see above), FACES
`+my/email--card-faces'; the parts folding it with them ending before it."
  (when (eq (char-before end) ?\n)
    (pcase-let ((`(,page ,card ,_first) faces)
                (newline (1- end)))
      (with-silent-modifications
        (put-text-property newline end 'face page)
        (put-text-property newline end 'line-prefix "")
        (put-text-property newline end 'wrap-prefix ""))
      (let ((gap (make-overlay newline newline)))
        (overlay-put gap '+my/email-gap t)
        (overlay-put gap 'before-string (propertize "\n" 'face card)))
      (mapc #'+my/email--off-the-gap (+my/email--part-overlays top end)))))

(defun +my/email--cards ()
  "A thread's messages, every one open, each a card (see above)."
  (when (derived-mode-p 'notmuch-show-mode)
    (let ((faces (+my/email--card-faces))
          (inhibit-read-only t)
          extents)
      (remove-overlays (point-min) (point-max) '+my/email-gap t)
      (notmuch-show-mapc
       (lambda ()
         (let ((extent (notmuch-show-message-extent)))
           (notmuch-show-message-visible (notmuch-show-get-message-properties) t)
           (+my/email--card-text (car extent) (cdr extent) faces)
           (push extent extents))))
      (when faces
        (dolist (extent (cdr extents))     ; each but the last
          (+my/email--card-gap (car extent) (cdr extent) faces))
        (setq-local left-fringe-width 0))
      (setq-local right-margin-width 1)
      (dolist (window (get-buffer-window-list nil nil t))
        (set-window-margins window (car (window-margins window)) 1)
        (when faces
          (set-window-fringes window 0 (cadr (window-fringes window)))))
      ;; Text added later joins its card: from here, each build, not once as
      ;; the mode starts (a buffer opened before kept none).
      (add-hook 'after-change-functions #'+my/email--card-change-h nil t)
      (setq +my/email--carding t))))

(add-hook 'notmuch-show-hook #'+my/email--cards)

;; Who sent it (From:'s name) in the theme's text colour, bold: the theme's
;; notmuch-message-summary-face (doom-one's #3f444a, for a page with no card)
;; barely showed on the card's shade. From the theme, on every change.
(defun +my/email-summary-face-h ()
  "Who sent a message readable on its card (see above)."
  (when (facep 'notmuch-message-summary-face)
    (let ((text (face-foreground 'default nil t)))
      (when (and (stringp text) (string-prefix-p "#" text))
        (set-face-attribute 'notmuch-message-summary-face nil
                            :foreground text :weight 'bold)))))

(after! notmuch (+my/email-summary-face-h))
(add-hook 'doom-load-theme-hook #'+my/email-summary-face-h)

(defun +my/email--card-change-h (start end _length)
  "Text notmuch added to a thread after its cards: in its card. Widened: a
part unfolded is inserted narrowed to itself (its message's start, where
its extent is found, out of reach)."
  (when (and +my/email--carding (< start end))
    (save-restriction
      (widen)
      (when (save-excursion (goto-char start) (ignore-errors (notmuch-show-message-extent)))
        (+my/email--card-text start end)))))

(defun +my/email--rebuild-a (fn &rest args)
  "Around notmuch's (re)building of a thread: no card per piece of text it
inserts; the cards drawn once it's done (`notmuch-show-hook')."
  (setq +my/email--carding nil)
  (apply fn args))

(advice-add 'notmuch-show--build-buffer :around #'+my/email--rebuild-a)

;; A THREAD, ONCE
;; A thread opened again (from its list, a search, the panel): its buffer
;; shown, not another (notmuch named it *subject:...*<2>), in the window
;; showing it, else the one with it as a tab, else where it was opened. Its
;; tab kept (Doom counts mail's buffers as real ones): q (notmuch's), s-w or
;; a middle click on its tab kills it.
(defun +my/email--thread-buffer (thread)
  "The buffer showing THREAD (a thread: query), or nil."
  (seq-find (lambda (buffer)
              (with-current-buffer buffer
                (and (derived-mode-p 'notmuch-show-mode)
                     (equal (bound-and-true-p notmuch-show-thread-id) thread))))
            (buffer-list)))

(defun +my/email--thread-once-a (fn thread &rest args)
  "Around `notmuch-show': THREAD already open, its buffer shown (see above);
a message alone (id:, notmuch's tree view) as it was."
  (if-let* (((string-prefix-p "thread:" thread))
            (buffer (+my/email--thread-buffer thread)))
      (let ((window (or (get-buffer-window buffer)
                        (seq-find (lambda (window)
                                    (memq buffer (window-parameter window 'tab-line-buffers)))
                                  (window-list nil 'nomini)))))
        (if window
            (progn (select-window window)
                   (switch-to-buffer buffer nil t))
          (pop-to-buffer-same-window buffer))
        buffer)
    (apply fn thread args)))

(advice-add 'notmuch-show :around #'+my/email--thread-once-a)

(defvar +my/email--browser-files nil
  "The files the browser was given (a message's HTML), deleted as Emacs
exits.")

(defun +my/email--browser-files-delete-h ()
  "The files given to the browser, deleted."
  (dolist (file +my/email--browser-files)
    (ignore-errors (delete-file file))))

(add-hook 'kill-emacs-hook #'+my/email--browser-files-delete-h)

(defun +my/email-open-in-browser ()
  "The message's HTML in the browser: a file of its own, readable by you
only, deleted as Emacs exits. The browser loads what it links to (remote
images too), which Emacs doesn't."
  (interactive)
  (let* ((message (notmuch-show-get-message-properties))
         (part (or (+my/email--html-part (plist-get message :body))
                   (user-error "Email: this message has no HTML")))
         (file (make-temp-file "email-" nil ".html")))
    (let ((coding-system-for-write 'utf-8))
      (with-temp-file file
        (insert "<meta charset=\"utf-8\">\n"
                (notmuch-get-bodypart-text message part notmuch-show-process-crypto))))
    (push file +my/email--browser-files)
    (browse-url-of-file file)))
