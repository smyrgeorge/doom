;;; $DOOMDIR/config/email/look.el -*- lexical-binding: t; -*-
;; How mail looks: its panel, its mode line, its lists and threads.
;; Loaded from config/email.el.

;; THE PANEL (notmuch's first page, Doom's popup on the left)
;; Its sections (`notmuch-hello-sections'): a header ("Mail · N messages",
;; no logo), every account's searches then each account's under its address
;; (one account: its searches alone), the search field, your Gmail labels
;; folded under "Labels", the keys that work in normal state. No recent
;; searches.
(defun +my/email--hello-header ()
  "The panel's top: Mail, and how many messages."
  (let ((count (string-to-number
                (or (car (ignore-errors (process-lines notmuch-command "count" "--output=messages" "*")))
                    "0"))))
    (widget-insert " " (propertize "Mail" 'face '+my/email-title)
                   (propertize (format "  ·  %s messages" (notmuch-hello-nice-number count))
                               'face 'shadow)
                   "\n")))

(defun +my/email--account-searches (account)
  "ACCOUNT's searches (`+my/email-account-searches'), on its mail only."
  (mapcar (lambda (search)
            (list :name (plist-get search :name)
                  :query (+my/email--account-query account (plist-get search :query))))
          +my/email-account-searches))

(defun +my/email--hello-searches ()
  "Every account's searches, then each account's under its address."
  (let ((accounts (+my/email-accounts)))
    (notmuch-hello-insert-searches (if (cdr accounts) "All accounts" "Mail")
                                   (copy-tree +my/email-searches)
                                   :show-empty-searches t)
    (when (cdr accounts)
      (dolist (account accounts)
        (widget-insert "\n")
        (notmuch-hello-insert-searches (plist-get account :name)
                                       (+my/email--account-searches account)
                                       :show-empty-searches t)))))

(defun +my/email--hello-labels ()
  "Your Gmail labels (tags but notmuch's and Gmail's own), folded."
  (notmuch-hello-insert-tags-section "Labels" :initially-hidden t
                                     :hide-tags +my/email-hidden-tags))

(defun +my/email--key (key what)
  "KEY and WHAT it does, as the panel's footer shows them."
  (concat (propertize key 'face 'help-key-binding) " " (propertize what 'face 'shadow)))

(defun +my/email--hello-keys ()
  "The keys of the panel, in normal state."
  (widget-insert
   (mapconcat (lambda (line)
                (concat " " (mapconcat (lambda (pair) (+my/email--key (car pair) (cdr pair))) line "  ")))
              '((("RET" . "open") ("J" . "jump") ("s" . "search"))
                (("C" . "write") ("=" . "refresh") ("?" . "help"))
                (("SPC m u" . "sync") ("q" . "close")))
              "\n")
   "\n"))

(defconst +my/email-hello-sections
  '(+my/email--hello-header +my/email--hello-searches notmuch-hello-insert-search
    +my/email--hello-labels +my/email--hello-keys)
  "The panel's sections (`notmuch-hello-sections').")

;; THE MODE LINE (Doom hides it in mail)
;; doom-modeline's bar and evil state, then where you are (Mail, Mail › inbox,
;; Mail › ADDRESS › unread, Mail › a search's query, Mail › thread); on the
;; right a run of lieer's going on (a sync, an account being added).
(defun +my/email--where ()
  "Where you are in mail, for its mode line: a list of names."
  (let ((name (buffer-name)))
    (cond ((derived-mode-p 'notmuch-hello-mode) nil)
          ((derived-mode-p 'notmuch-show-mode) '("thread"))
          ((string-match "\\`\\*notmuch-saved-search-\\(.*\\)\\*\\'" name)
           (let ((search (match-string 1 name)))
             (if (string-match "\\`\\([^ ]+@[^ ]+\\) \\(.+\\)\\'" search)
                 (list (match-string 1 search) (match-string 2 search))
               (list search))))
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
  "Mail's buffers: the mode line back (Doom hides it), doom-modeline's mail
layout."
  (when (bound-and-true-p mode-line-invisible-mode)
    (mode-line-invisible-mode -1))
  (when (fboundp 'doom-modeline-set-modeline)
    (doom-modeline-set-modeline 'email)))

;; In place of Doom's hiding it (its notmuch config, as notmuch loads).
(after! notmuch
  (dolist (hook '(notmuch-hello-mode-hook notmuch-search-mode-hook notmuch-tree-mode-hook
                  notmuch-show-mode-hook))
    (remove-hook hook #'mode-line-invisible-mode)
    (add-hook hook #'+my/email-mode-line-h)))

;; THE LISTS
;; A relative date, the authors, the subject, a thread's count when it has
;; more than one message, its tags. Tags: notmuch's and Gmail's own hidden
;; (unread is bold already), an attachment and a star as icons, your labels as
;; small boxed labels.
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
