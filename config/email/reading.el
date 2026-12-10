;;; $DOOMDIR/config/email/reading.el -*- lexical-binding: t; -*-
;; Reading a message: its HTML, dark or light; the toolbar. Loaded from
;; config/email.el.

(declare-function notmuch-show-get-message-properties "notmuch-show" ())
(declare-function notmuch-show-get-tags "notmuch-show" ())
(declare-function notmuch-show-tag "notmuch-show" (tag-changes))
(declare-function notmuch-show-tag-all "notmuch-show" (tag-changes))
(declare-function notmuch-show-next-thread "notmuch-show" (&optional show previous))
(declare-function notmuch-show-refresh-view "notmuch-show" (&optional reset-state))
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
;; Reply all, Forward │ Star (lit while starred), Archive, Delete │ Dark (the
;; PDF viewer's crescent, lit while dark), Browser. The subject's with the
;; message's headers, above To and Date (config/email.el). Each on
;; the message the cursor's in; Archive and Delete the whole thread, as
;; Gmail's, back to its list. In a narrow window, icons only.
(defconst +my/email--tools
  '((reply     "nf-md-reply"                      "Reply"     "↩")
    (reply-all "nf-md-reply_all"                  "Reply all" "⇇")
    (forward   "nf-md-share"                      "Forward"   "↪")
    (star      "nf-md-star_outline"               "Star"      "☆")
    (starred   "nf-md-star"                       "Star"      "★")
    (archive   "nf-md-archive_arrow_down_outline" "Archive"   "⇩")
    (trash     "nf-md-delete_outline"             "Delete"    "✕")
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
  "The toolbar's buttons (see above); SHORT, icons only."
  (let* ((message (ignore-errors (notmuch-show-get-message-properties)))
         (starred (member "flagged" (plist-get message :tags)))
         (html (+my/email--html-part (plist-get message :body)))
         (separator (propertize " │ " 'face '+my/email-toolbar-off)))
    (concat (+my/email--tool (+my/email--tool-icon 'reply short) "Reply to the sender"
                             #'notmuch-show-reply-sender)
            (+my/email--tool (+my/email--tool-icon 'reply-all short) "Reply to everyone"
                             #'notmuch-show-reply)
            (+my/email--tool (+my/email--tool-icon 'forward short) "Forward" #'notmuch-show-forward-message)
            separator
            (+my/email--tool (+my/email--tool-icon (if starred 'starred 'star) short)
                             (if starred "Unstar" "Star") #'+my/email-toggle-star (and starred 'on))
            (+my/email--tool (+my/email--tool-icon 'archive short) "Archive the thread, back to the list"
                             #'notmuch-show-archive-thread-then-exit)
            (+my/email--tool (+my/email--tool-icon 'trash short) "The thread to the trash, back to the list"
                             #'+my/email-trash-thread)
            separator
            (+my/email--tool (+my/email--dark-icon) (if (+my/email-dark-p) "Light" "Dark")
                             #'+my/email-toggle-dark (and (+my/email-dark-p) 'on))
            (+my/email--tool (+my/email--tool-icon 'browser short)
                             (if html "The message's HTML in your browser" "No HTML in this message")
                             #'+my/email-open-in-browser (unless html 'off)))))

(defun +my/email-toolbar ()
  "A thread's header line: its toolbar (see above)."
  (let ((full (+my/email--toolbar-buttons nil)))
    (if (> (string-width full) (- (window-width) 2))
        (+my/email--toolbar-buttons t)
      full)))

(defun +my/email-toolbar-format (_subject)
  "A thread's header line (`notmuch-show-header-line', config/email.el): the
toolbar, not its subject."
  '(:eval (+my/email-toolbar)))

;; ITS COMMANDS
(defun +my/email-toggle-star ()
  "The message starred, or not (Gmail's star: the flagged tag)."
  (interactive)
  (notmuch-show-tag (if (member "flagged" (notmuch-show-get-tags)) '("-flagged") '("+flagged"))))

(defun +my/email-trash-thread ()
  "The thread to Gmail's trash (tagged trash, out of the inbox), back to its
list."
  (interactive)
  (notmuch-show-tag-all '("+trash" "-inbox"))
  (notmuch-show-next-thread)
  (message "Email: moved to the trash"))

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
