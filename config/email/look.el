;;; $DOOMDIR/config/email/look.el -*- lexical-binding: t; -*-
;; How mail looks: its panel, its tabs, its mode line, its lists and threads.
;; Loaded from config/email.el.

(declare-function notmuch-search-show-thread "notmuch" (&optional elide-toggle))
(declare-function notmuch-search "notmuch" (&optional query oldest-first hide-excluded target-thread target-line no-display))
(declare-function notmuch-search-buffer-title "notmuch" (query &optional type))
(declare-function widget-button-click "wid-edit" (event))
(declare-function notmuch-hello-update "notmuch-hello" ())
(declare-function notmuch-hello-query-counts "notmuch-hello" (query-list &rest options))
(declare-function notmuch-hello-generate-tag-alist "notmuch-hello" (&optional hide-tags))
(declare-function notmuch-hello-nice-number "notmuch-hello" (n))
(declare-function notmuch-mua-new-mail "notmuch-mua" (&optional prompt-for-sender))
(declare-function notmuch-sanitize "notmuch-lib" (str))
(declare-function widget-create "wid-edit" (type &rest args))
(declare-function widget-insert "wid-edit" (&rest args))
(defvar notmuch-hello-logo)

;; THE PANEL (notmuch's first page, Doom's popup on the left)
;; Its sections (`notmuch-hello-sections'), top to bottom: notmuch's logo
;; (its black in the theme's text colour, its envelope in the accent colour),
;; Mail and how many messages, a Write button; every account's searches, then
;; each account's under its address (one account: its searches alone), a row
;; each, the whole row a button: an icon, the search's name, its count on the
;; right (unread's in the accent colour); Search; your Gmail labels, folded
;; under Labels (a click unfolds them); at the panel's bottom, whatever its
;; height (see THE KEYS AT THE BOTTOM), a sync's progress or when the last one
;; was (config/email/progress.el), a line, then the keys of normal state.
(defun +my/email--icon (name &optional face)
  "The nerd icon NAME (in FACE), or nothing without nerd-icons."
  (if (fboundp 'nerd-icons-mdicon)
      (if face (nerd-icons-mdicon name :face face) (nerd-icons-mdicon name))
    ""))

(defun +my/email--center (width)
  "A space up to where something WIDTH pixels wide is centered in its window."
  (propertize " " 'display `(space :align-to (- center (,(/ width 2))))))

(defun +my/email--centered (string)
  "STRING centered in its window, whatever its width."
  (concat (+my/email--center (string-pixel-width string)) string))

(defun +my/email--logo ()
  "notmuch's logo in the theme's colours, four lines tall, or nil (no SVG,
or no images: a terminal). A colour the theme doesn't give: the logo's
own."
  (when-let* ((file (plist-get (cdr-safe notmuch-hello-logo) :file))
              ((display-images-p))
              ((image-type-available-p 'svg))
              ((file-readable-p file)))
    (let ((text (or (face-foreground 'default nil t) "#000"))
          (accent (or (face-foreground 'link nil t) "#fff")))
      (create-image (replace-regexp-in-string
                     "#\\(000\\|fff\\)\\>"
                     (lambda (color) (if (equal color "#000") text accent))
                     (with-temp-buffer (insert-file-contents file) (buffer-string))
                     t t)
                    'svg t :height (* 4 (frame-char-height)) :ascent 'center))))

(defun +my/email--count-messages ()
  "How many messages there are, every account's."
  (string-to-number
   (or (car (ignore-errors (process-lines notmuch-command "count" "--output=messages" "*")))
       "0")))

(defun +my/email--hello-header ()
  "The panel's top: notmuch's logo, Mail and how many messages, Write."
  (widget-insert "\n")
  (when-let* ((logo (+my/email--logo)))
    (widget-insert (+my/email--center (car (image-size logo t))))
    (insert-image logo "notmuch")
    (widget-insert "\n\n"))
  (widget-insert (+my/email--centered (propertize "Mail" 'face '+my/email-title)) "\n"
                 (+my/email--centered
                  (propertize (format "%s messages"
                                      (notmuch-hello-nice-number (+my/email--count-messages)))
                              'face 'shadow))
                 "\n\n")
  (let ((write (concat (+my/email--icon "nf-md-email_plus_outline") "  Write")))
    (widget-insert (+my/email--center (string-pixel-width
                                       (propertize write 'face '+my/email-button))))
    (let ((widget-push-button-prefix "") (widget-push-button-suffix ""))
      (widget-create 'push-button
                     :notify (lambda (&rest _) (notmuch-mua-new-mail))
                     :button-face '+my/email-button :mouse-face '+my/email-button
                     :pressed-face '+my/email-button
                     :keymap +my/email-button-map :help-echo "Write a new message"
                     write))
    (widget-insert "\n")))

;; A CLICK ON A BUTTON (a row, Write) presses it: evil's mouse-1 (normal
;; state's) came first, only moving the cursor there, and widgets' own
;; (`widget-button-click', in notmuch's keys) never ran. A button's keymap
;; comes before evil's. Pressed, it looks as it does under the pointer:
;; widgets' pressed face (red) stayed until its action returned (Write's
;; question for the sender answered, a search run).
(defvar +my/email-button-map
  (let ((map (make-sparse-keymap)))
    (define-key map [down-mouse-1] #'widget-button-click)
    map)
  "Keys on the panel's buttons: a click presses them.")

;; A SEARCH'S ROW: its list's tab focused when it's open, else its search run
;; (the list opened in the main area, a tab there).
(defun +my/email--open-search (query)
  "QUERY's list: focused if it's open, else searched."
  (let ((buffer (get-buffer (notmuch-search-buffer-title query))))
    (cond ((not buffer) (notmuch-search query))
          ((get-buffer-window buffer) (select-window (get-buffer-window buffer)))
          (t (pop-to-buffer buffer)))))

(defface +my/email-row '((t))
  "A row of the panel: its text's own faces (no button's).")

(defun +my/email--row (icon name count action &optional count-face)
  "A row of the panel, a button calling ACTION: ICON, NAME, then COUNT (a
number, or nil) on the right, in COUNT-FACE (default: shadow). Highlighted
under the pointer with a column of room on either side, inside the
window's: the column before it not the button's (it was, the highlight at
the window's left edge, a column short of its right)."
  (let* ((count (if count (notmuch-hello-nice-number count) ""))
         (row (concat " " icon "  " name
                      (propertize " " 'display `(space :align-to (- right ,(+ 2 (string-width count)))))
                      (propertize count 'face (or count-face 'shadow))
                      " "))
         (widget-push-button-prefix "")
         (widget-push-button-suffix ""))
    (widget-insert " ")
    (widget-create 'push-button
                   :notify (lambda (&rest _) (funcall action))
                   :button-face '+my/email-row :mouse-face '+my/email-hover
                   :pressed-face '+my/email-hover
                   :keymap +my/email-button-map
                   row)
    (widget-insert "\n")))

(defun +my/email--heading (icon title)
  "A heading of the panel: ICON (nerd-icons' name) and TITLE."
  (widget-insert "  " (+my/email--icon icon '+my/email-heading)
                 "  " (propertize title 'face '+my/email-heading) "\n"))

(defun +my/email--search-rows (searches)
  "A row each of SEARCHES (notmuch's saved searches), with its count."
  (dolist (search (notmuch-hello-query-counts searches :show-empty-searches t))
    (let ((name (plist-get search :name))
          (query (plist-get search :query))
          (count (plist-get search :count)))
      (+my/email--row (+my/email--icon (or (cdr (assoc name +my/email-search-icons)) "nf-md-magnify"))
                      (upcase-initials name) count
                      (lambda () (+my/email--open-search query))
                      (and (equal name "unread") (> count 0) '+my/email-unread)))))

(defun +my/email--account-searches (account)
  "ACCOUNT's searches (`+my/email-account-searches'), on its mail only."
  (mapcar (lambda (search)
            (list :name (plist-get search :name)
                  :query (+my/email--account-query account (plist-get search :query))))
          +my/email-account-searches))

(defun +my/email--hello-searches ()
  "Every account's searches, then each account's under its address."
  (let ((accounts (+my/email-accounts)))
    (+my/email--heading "nf-md-email_multiple_outline" (if (cdr accounts) "All accounts" "Mail"))
    (+my/email--search-rows (copy-tree +my/email-searches))
    (when (cdr accounts)
      (dolist (account accounts)
        (widget-insert "\n")
        (+my/email--heading "nf-md-account_circle_outline" (plist-get account :name))
        (+my/email--search-rows (+my/email--account-searches account))))))

(defvar +my/email--labels-shown nil
  "Non-nil: the panel's labels unfolded.")

(defun +my/email--hello-labels ()
  "Search, then your Gmail labels (tags but notmuch's and Gmail's own) under
Labels, folded."
  (+my/email--row (+my/email--icon "nf-md-magnify") "Search…" nil
                  (lambda () (call-interactively #'notmuch-search)))
  (when-let* ((labels (notmuch-hello-query-counts
                       (mapcar (lambda (label) (list :name (car label) :query (cdr label)))
                               (notmuch-hello-generate-tag-alist +my/email-hidden-tags)))))
    (+my/email--row (+my/email--icon (if +my/email--labels-shown "nf-md-chevron_down" "nf-md-chevron_right"))
                    "Labels" nil
                    (lambda ()
                      (setq +my/email--labels-shown (not +my/email--labels-shown))
                      (notmuch-hello-update)))
    (when +my/email--labels-shown
      (dolist (label labels)
        (let ((query (plist-get label :query)))
          (+my/email--row (+my/email--icon "nf-md-label_outline") (plist-get label :name)
                          (plist-get label :count) (lambda () (+my/email--open-search query))))))))

(defun +my/email--key (key what)
  "KEY and WHAT it does, as the panel's footer shows them."
  (concat (propertize key 'face 'help-key-binding) " " (propertize what 'face 'shadow)))

(defun +my/email--hello-keys ()
  "The keys of the panel (`+my/email-panel-keys'), under a line and some
space, after the empty line that puts them at its bottom and the sync's
block. The line short of
the panel's right edge: there, without a fringe, Emacs marks a line cut with
a $. The cursor never on the empty line or the line (see THE KEYS AT THE
BOTTOM)."
  (let ((skipped '(cursor-intangible t front-sticky (cursor-intangible)
                   rear-nonsticky (cursor-intangible))))
    (widget-insert (apply #'propertize "\n" '+my/email-fill t skipped))
    ;; A sync's progress, or when the last one was (config/email/progress.el).
    (when-let* ((sync (+my/email--sync-block)))
      (widget-insert sync))
    (widget-insert (apply #'propertize "  " skipped)
                   (apply #'propertize " " 'display '(space :align-to (- right 2))
                          'face '+my/email-rule skipped)
                   ;; The space between the line and the keys.
                   (apply #'propertize "\n" 'line-spacing 0.6 skipped)))
  (dolist (line +my/email-panel-keys)
    (widget-insert "  " (+my/email--key (car (car line)) (cdr (car line))))
    (when-let* ((second (cadr line)))
      (widget-insert (propertize " " 'display '(space :align-to 22))
                     (+my/email--key (car second) (cdr second))))
    (widget-insert "\n")))

(defconst +my/email-hello-sections
  '(+my/email--hello-header +my/email--hello-searches +my/email--hello-labels
    +my/email--hello-keys)
  "The panel's sections (`notmuch-hello-sections').")

;; THE KEYS AT THE BOTTOM
;; The empty line above the keys made as tall as puts them at the panel's
;; bottom (its newline's line-height), once the panel's drawn, and when its
;; window changes size. Taller than its window (the labels unfolded): one
;; line, the panel scrolls. The cursor never on it, nor on the line under it
;; (cursor-intangible): a box cursor is as tall as its line, a tall bar there.
(defun +my/email--panel-fit (&optional window)
  "The empty line above the panel's keys as tall as puts them at WINDOW's
bottom (default: the panel's window)."
  (let ((window (or window (get-buffer-window "*notmuch-hello*"))))
    (when (window-live-p window)
      (with-current-buffer (window-buffer window)
        (when-let* ((fill (text-property-any (point-min) (point-max) '+my/email-fill t)))
          (with-silent-modifications
            (let ((inhibit-read-only t)
                  (line (default-line-height)))
              (remove-text-properties fill (1+ fill) '(line-height nil))
              (let ((room (- (window-body-height window t)
                             (cdr (window-text-pixel-size window (point-min) (point-max)))
                             ;; The empty line after the keys.
                             line)))
                (when (> room 0)
                  (put-text-property fill (1+ fill) 'line-height (+ line room)))))))))))

(add-hook 'notmuch-hello-refresh-hook #'+my/email--panel-fit)

(defun +my/email-panel-h ()
  "Mail's panel: its keys kept at its bottom (see above), the cursor kept
off the space above them, no tab line."
  (add-hook 'window-size-change-functions #'+my/email--panel-fit nil t)
  (cursor-intangible-mode +1)
  (when (bound-and-true-p tab-line-mode)
    (tab-line-mode -1)))

(add-hook 'notmuch-hello-mode-hook #'+my/email-panel-h)

(after! tab-line
  (add-to-list 'tab-line-exclude-modes 'notmuch-hello-mode))

(defun +my/email-panel-stay ()
  "q in mail's panel: it stays; SPC m q quits mail."
  (interactive)
  (message "Mail's panel stays: SPC m q quits mail"))

;; TABS
;; A mail buffer's tab: Inbox, Inbox · smyrgeorge (an account's: its
;; address's name), a search's query, a thread's subject, Mail (the panel),
;; Sync; not notmuch's buffer names (*notmuch-saved-search-ADDRESS inbox*).
(defun +my/email--shorten (string)
  "STRING, cut to 32 characters."
  (truncate-string-to-width string 32 nil nil "…"))

(defun +my/email-tab-label (buffer)
  "BUFFER's tab label if it's mail's (see above), else nil."
  (let ((name (buffer-name buffer)))
    (cond ((string-match "\\`\\*notmuch-saved-search-\\(.*\\)\\*\\'" name)
           (let ((search (match-string 1 name)))
             (if (string-match "\\`\\([^ @]+\\)@[^ ]+ \\(.+\\)\\'" search)
                 (format "%s · %s" (upcase-initials (match-string 2 search)) (match-string 1 search))
               (upcase-initials search))))
          ((string-match "\\`\\*notmuch-\\(?:search\\|tree\\)-\\(.*\\)\\*\\'" name)
           (+my/email--shorten (match-string 1 name)))
          ((string-match "\\`\\*subject:\\(.*\\)\\*\\'" name)
           (+my/email--shorten (match-string 1 name)))
          ((equal name "*notmuch-hello*") "Mail")
          ((equal name "*email: sync*") "Sync")
          ((string-match "\\`\\*email: \\(.*\\)\\*\\'" name)
           (format "Adding %s" (match-string 1 name))))))

(add-hook '+my/tabs-label-functions #'+my/email-tab-label)

;; THE MODE LINE (Doom hides it in mail; the panel left without one)
;; doom-modeline's bar and evil state, then where you are (Mail, Mail › Inbox,
;; Mail › ADDRESS › Unread, Mail › a search's query, Mail › thread); on the
;; right a run of lieer's going on (a sync, an account being added).
(defun +my/email--where ()
  "Where you are in mail, for its mode line: a list of names."
  (let ((name (buffer-name)))
    (cond ((derived-mode-p 'notmuch-hello-mode) nil)
          ((derived-mode-p 'notmuch-show-mode) '("thread"))
          ((string-match "\\`\\*notmuch-saved-search-\\(.*\\)\\*\\'" name)
           (let ((search (match-string 1 name)))
             (if (string-match "\\`\\([^ ]+@[^ ]+\\) \\(.+\\)\\'" search)
                 (list (match-string 1 search) (upcase-initials (match-string 2 search)))
               (list (upcase-initials search)))))
          ((string-match "\\`\\*notmuch-\\(?:search\\|tree\\)-\\(.*\\)\\*\\'" name)
           (list (match-string 1 name))))))

(defun +my/email--mode-line-where ()
  "Mail › ... for the mode line."
  (let ((parts (+my/email--where)))
    (concat " "
            (mapconcat #'identity
                       (cons (propertize "Mail" 'face 'doom-modeline-buffer-major-mode)
                             (append (mapcar (lambda (part) (propertize part 'face 'shadow)) (butlast parts))
                                     (mapcar (lambda (part) (propertize part 'face 'doom-modeline-buffer-file))
                                             (last parts))))
                       (propertize " › " 'face 'shadow))
            " ")))

(defun +my/email--mode-line-activity ()
  "A run of lieer's going on, for the mode line: \"syncing\", \"adding NAME\"."
  (when-let* ((running (+my/email--running)))
    (let ((name (string-remove-suffix "*" (string-remove-prefix "*email: " (buffer-name running)))))
      (propertize (if (equal name "sync") " syncing " (format " adding %s " name))
                  'face 'doom-modeline-info))))

(after! doom-modeline
  (doom-modeline-def-segment email-where
    "Where you are in mail (config/email/look.el)."
    (+my/email--mode-line-where))
  (doom-modeline-def-segment email-activity
    "A run of lieer's going on (config/email/look.el)."
    (+my/email--mode-line-activity))
  (doom-modeline-def-modeline 'email '(bar modals email-where) '(email-activity)))

(defun +my/email-mode-line-h ()
  "Mail's lists and threads: the mode line back (Doom hides it),
doom-modeline's mail layout."
  (when (bound-and-true-p mode-line-invisible-mode)
    (mode-line-invisible-mode -1))
  (when (fboundp 'doom-modeline-set-modeline)
    (doom-modeline-set-modeline 'email)))

;; In place of Doom's hiding it (its notmuch config, as notmuch loads).
(after! notmuch
  (dolist (hook '(notmuch-search-mode-hook notmuch-tree-mode-hook notmuch-show-mode-hook))
    (remove-hook hook #'mode-line-invisible-mode)
    (add-hook hook #'+my/email-mode-line-h)))

;; THE LISTS
;; A relative date, the authors, the subject, a thread's count when it has
;; more than one message, its tags. Only the subject is a link: a click on it
;; opens the thread, highlighted under the pointer (notmuch made the whole
;; line one; config/email.el unbinds it). Tags: notmuch's and Gmail's own
;; hidden (unread is bold already), an attachment and a star as icons, your
;; labels as small boxed labels.
(defvar +my/email-subject-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'+my/email-open-thread-at-mouse)
    (define-key map [mouse-2] #'+my/email-open-thread-at-mouse)
    map)
  "Keys on a list's subject: a click opens its thread.")

(defun +my/email-open-thread-at-mouse (event)
  "Open the thread whose subject was clicked (EVENT)."
  (interactive "e")
  (mouse-set-point event)
  (notmuch-search-show-thread))

(defun +my/email--subject-field (format-string result)
  "RESULT's subject (`notmuch-search-result-format'): a link to its thread,
the rest of FORMAT-STRING's text not."
  (let* ((subject (notmuch-sanitize (or (plist-get result :subject) "")))
         (text (format format-string subject)))
    (add-face-text-property 0 (length text) 'notmuch-search-subject t text)
    (add-text-properties 0 (min (length subject) (length text))
                         (list 'mouse-face '+my/email-hover 'keymap +my/email-subject-map
                               'pointer 'hand)
                         text)
    text))

(defun +my/email--count-field (format-string result)
  "The count of RESULT's thread (`notmuch-search-result-format'), shown only
when it has more than one message."
  (let ((total (plist-get result :total)))
    (format format-string
            (if (and total (> total 1))
                (propertize (format "%d" total) 'face 'notmuch-search-count)
              ""))))

(defun +my/email--tag-icon (tag icon &optional face)
  "TAG shown as the nerd icon ICON (in FACE); the tag itself without icons."
  (if (and tag (fboundp 'nerd-icons-mdicon))
      (propertize (nerd-icons-mdicon icon :face (or face 'shadow)) '+my/email-icon t)
    tag))

(defun +my/email--tag-label (tag)
  "TAG shown as a small boxed label, unless hidden or an icon already."
  (if (or (null tag) (string-empty-p tag) (get-text-property 0 '+my/email-icon tag))
      tag
    (propertize (concat " " tag " ") 'face '+my/email-label)))

(defun +my/email-tag-formats ()
  "`notmuch-tag-formats': each tag's look (see THE LISTS above)."
  (append (mapcar (lambda (tag) (list tag nil)) +my/email-quiet-tags)
          '(("attachment" (+my/email--tag-icon tag "nf-md-paperclip"))
            ("flagged" (+my/email--tag-icon tag "nf-md-star" 'warning))
            (".*" (+my/email--tag-label tag)))))

;; THREADS
;; In the main area, in the list's place (q back to it), not Doom's popup
;; under it: config/email.el.
