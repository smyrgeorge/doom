;;; $DOOMDIR/examples/email.el -*- lexical-binding: t; -*-
;; Example: mail (config/email.el, docs/email.md). M-x +my/example-email makes
;; a made-up mailbox in the temp folder: Sam Rivera's two accounts (at
;; rivera.example and lumenlabs.example, reserved names no one owns), as lieer
;; leaves them, and their mail (threads, replies, attachments, stars, Gmail
;; labels, a draft, trash and spam), indexed by notmuch with a config of its
;; own. Nothing of yours is read: not ~/Mail, not ~/.notmuch-config (notmuch
;; is run with the example's config while it's open). It opens mail as SPC o
;; e does: its panel on the left, every account's inbox beside it. Try:
;; click a subject (or RET) for its thread, a search in the panel, Labels,
;; Dark and Browser in a thread's toolbar. Syncing is off: the accounts are
;; made up. Refused while your own mail is open. Closing its panel (or SPC m
;; q) ends it: your mail's settings back, its folder deleted.
;; examples/email-thread.el opens a thread of it.

(declare-function notmuch-hello "notmuch-hello" (&optional no-display))
(declare-function notmuch-search "notmuch" (&optional query oldest-first hide-excluded target-thread target-line no-display))
(defvar notmuch-command)
(defvar notmuch-saved-searches)

;; ====== THE MAILBOX ======

(defconst +my/example-email--me '("Sam Rivera" . "sam@rivera.example")
  "Whose mail it is: the personal account's address.")

(defconst +my/example-email--work "sam@lumenlabs.example"
  "The work account's address.")

(defconst +my/example-email--pdf
  "%PDF-1.4
1 0 obj <</Type /Catalog /Pages 2 0 R>> endobj
2 0 obj <</Type /Pages /Kids [3 0 R] /Count 1>> endobj
3 0 obj <</Type /Page /Parent 2 0 R /MediaBox [0 0 300 200]>> endobj
trailer <</Root 1 0 R>>
%%EOF
"
  "An attachment's PDF: a blank page.")

(defconst +my/example-email--threads
  `((:account work :subject "Design review moved to Thursday" :labels ("Work")
     :messages
     ((:from ("Maya Chen" . "maya@lumenlabs.example") :to ("sam@lumenlabs.example" "tomas@lumenlabs.example")
       :ago 320
       :text "The design review for the new upload flow moves to Thursday at 14:00, room Kepler.\n\n- Sam: the upload screens, start to finish\n- Tomás: the API changes behind them\n\nMaya"
       :html "<p>The design review for the <b>new upload flow</b> moves to <b>Thursday at 14:00</b>, room Kepler.</p><ul><li>Sam: the upload screens, start to finish</li><li>Tomás: the API changes behind them</li></ul><p>Maya</p>")
      (:from me :to ("maya@lumenlabs.example") :ago 250 :quote t
       :text "Thursday works. I'll bring the upload flow on my laptop, with the retry screens."
       :html "<p>Thursday works. I'll bring the upload flow on my laptop, with the retry screens.</p>")
      (:from ("Maya Chen" . "maya@lumenlabs.example") :to ("sam@lumenlabs.example") :ago 12 :unread t :quote t
       :text "Great. The agenda's attached: Tomás goes first, then you.\n\nMaya"
       :html "<p>Great. The agenda's attached: Tomás goes first, then you.</p><p>Maya</p>"
       :attach (("agenda.pdf" "application/pdf")))))
    (:account personal :subject "Dinner on Sunday" :labels ("Family")
     :messages
     ((:from ("Elena Rivera" . "elena@rivera.example") :ago 25 :unread t
       :text "Are you two free on Sunday? I'm making the lemon chicken again. Seven o'clock?\n\nMum")))
    (:account personal :subject "Your trip to Lisbon: boarding passes" :labels ("Travel") :flagged t
     :messages
     ((:from ("Northpeak Air" . "trips@northpeak.example") :ago 50 :unread t
       :text "Your boarding passes for NP 214, Friday 19 December, are attached.\n\nBoarding closes 30 minutes before departure."
       :html "<h2>You're all set for Lisbon</h2><p>Your boarding passes for <b>NP 214</b>, Friday 19 December, are attached.</p><p>Boarding closes 30 minutes before departure.</p>"
       :attach (("boarding-passes.pdf" "application/pdf")))))
    (:account work :subject "Q1 planning: comments welcome" :labels ("Work") :flagged t
     :messages
     ((:from ("Priya Natarajan" . "priya@lumenlabs.example") :ago 140
       :text "The Q1 planning doc is ready for comments. Please add yours by Friday.\n\nPriya")
      (:from ("Tomás Ruiz" . "tomas@lumenlabs.example") :ago 75 :unread t :quote t
       :text "Added mine under Atlas. The search work could slip to Q2.\n\nTomás")))
    (:account work :subject "[lumen/atlas] Fix flaky upload test (#482)" :labels ("Atlas")
     :messages
     ((:from ("GitForge" . "notifications@gitforge.example") :ago 200
       :text "Sam opened a pull request: Fix flaky upload test.\n\nThe retry test waited a fixed second; it now waits for the upload's event.")
      (:from ("GitForge" . "notifications@gitforge.example") :ago 130
       :text "Tomás approved these changes.")
      (:from ("GitForge" . "notifications@gitforge.example") :ago 95
       :text "Merged #482 into main.")))
    (:account personal :subject "Saturday hike?"
     :messages
     ((:from ("Daniel Okafor" . "daniel@okafor.example") :ago 2900
       :text "Up for the ridge trail on Saturday? The forecast looks dry.\n\nDaniel")
      (:from me :to ("daniel@okafor.example") :ago 2840 :quote t
       :text "Yes! Early start? I can drive.\n\nSam")
      (:from ("Daniel Okafor" . "daniel@okafor.example") :ago 1500 :quote t
       :text "Eight at the bakery, then. I'll bring coffee.")
      (:from ("Daniel Okafor" . "daniel@okafor.example") :ago 180 :unread t
       :text "Leo's coming too, he has room for the bikes.")))
    (:account personal :subject "Photos from the weekend"
     :messages
     ((:from ("Leo Brandt" . "leo@brandt.example") :ago 1300
       :text "Here they are, the lake ones came out best."
       :attach (("weekend-photos.pdf" "application/pdf")))))
    (:account work :subject "Atlas API naming" :labels ("Work" "Atlas")
     :messages
     ((:from ("Tomás Ruiz" . "tomas@lumenlabs.example") :ago 1700
       :text "Should the endpoint be /uploads or /files? I lean to /uploads.")
      (:from me :to ("tomas@lumenlabs.example") :ago 1650 :quote t
       :text "/uploads: it's what the screens call them.")
      (:from ("Maya Chen" . "maya@lumenlabs.example") :ago 1600 :quote t
       :text "Agreed, /uploads.")
      (:from ("Tomás Ruiz" . "tomas@lumenlabs.example") :ago 1550 :quote t
       :text "Done, renamed in the spec.")))
    (:account work :subject "Invitation: Atlas sync, Wed 10:00" :labels ("Atlas")
     :messages
     ((:from ("Lumen Calendar" . "calendar@lumenlabs.example") :ago 1450
       :text "Maya Chen invited you to Atlas sync, Wednesday 10:00 to 10:30.")))
    (:account personal :subject "Your December statement is ready" :labels ("Finance")
     :messages
     ((:from ("Oakline Bank" . "statements@oakline.example") :ago 1380
       :text "Your December statement is ready to view in the app."
       :html "<p>Your <b>December statement</b> is ready to view in the app.</p>")))
    (:account personal :subject "Your order #20417 has shipped" :labels ("Receipts")
     :messages
     ((:from ("Fernway Market" . "orders@fernway.example") :ago 3100
       :text "Your order is on its way: 2 items, arriving Tuesday.")))
    (:account personal :subject "Your hold is ready: The Glass Orchard"
     :messages
     ((:from ("Riverside Library" . "holds@library.example") :ago 4400
       :text "The Glass Orchard is waiting for you at the front desk until 20 December.")))
    (:account work :subject "Holiday schedule 2026–2027"
     :messages
     ((:from ("Lumen People Team" . "people@lumenlabs.example") :ago 4600
       :text "The office closes from 24 December to 2 January. Happy holidays!")))
    (:account personal :subject "Issue 112: shipping small, shipping often"
     :messages
     ((:from ("The Weekly Byte" . "hello@weeklybyte.example") :ago 5900
       :text "This week: why small releases win, a tour of build caches, and a reader's tiny text editor.")))
    (:account personal :subject "Re: Dinner on Sunday" :draft t
     :messages
     ((:from me :to ("elena@rivera.example") :ago 20
       :text "Sounds lovely. I'll bring dessert.")))
    (:account personal :subject "Your free trial ends soon" :trash t
     :messages
     ((:from ("Streamly" . "billing@streamly.example") :ago 6000
       :text "Your free trial ends in 3 days.")))
    (:account personal :subject "You've won a cruise!!!" :spam t
     :messages
     ((:from ("Lucky Deals" . "promo@luckydeals.example") :ago 800
       :text "Claim your prize now!"))))
  "The mailbox: its threads, oldest message first. A message's :ago, in
minutes; :from `me' is you (the thread's account's address); :quote, the
message before it quoted, folded as a reply's is.")

;; ====== MAKING IT ======

(defun +my/example-email--date (ago)
  "The Date: header of a message AGO minutes old."
  (let ((system-time-locale "C"))
    (format-time-string "%a, %d %b %Y %H:%M:%S %z" (time-subtract nil (* 60 ago)))))

(defun +my/example-email--name (who)
  "WHO, (NAME . ADDRESS), as a header has it."
  (format "%s <%s>" (car who) (cdr who)))

(defun +my/example-email--part (text html)
  "A message's text: TEXT, and HTML as its other part if there's one."
  (let ((plain (concat "Content-Type: text/plain; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n" text "\n")))
    (if (not html)
        plain
      (concat "Content-Type: multipart/alternative; boundary=\"alt\"\n\n"
              "--alt\n" plain
              "--alt\nContent-Type: text/html; charset=utf-8\nContent-Transfer-Encoding: 8bit\n\n"
              "<html><body>" html "</body></html>\n"
              "--alt--\n"))))

(defun +my/example-email--body (text html attachments)
  "A message's body, from its Content-Type on: TEXT, HTML, ATTACHMENTS
\((NAME TYPE)...), each a blank PDF."
  (if (not attachments)
      (+my/example-email--part text html)
    (concat "Content-Type: multipart/mixed; boundary=\"mixed\"\n\n"
            "--mixed\n" (+my/example-email--part text html)
            (mapconcat (lambda (attachment)
                         (format "--mixed\nContent-Type: %s; name=\"%s\"\nContent-Disposition: attachment; filename=\"%s\"\nContent-Transfer-Encoding: base64\n\n%s\n"
                                 (nth 1 attachment) (car attachment) (car attachment)
                                 (base64-encode-string +my/example-email--pdf)))
                       attachments "")
            "--mixed--\n")))

(defun +my/example-email--quoted (before)
  "BEFORE (a message: (WHO AGO TEXT HTML)) quoted, as Gmail quotes it in a
reply: (TEXT . HTML)."
  (pcase-let ((`(,who ,ago ,text ,html) before))
    (let ((said (let ((system-time-locale "C"))
                  (format "On %s %s wrote:"
                          (format-time-string "%a, %b %-d, %Y at %-I:%M %p" (time-subtract nil (* 60 ago)))
                          (+my/example-email--name who)))))
      (cons (concat "\n\n" said "\n"
                    (mapconcat (lambda (line) (concat "> " line)) (split-string text "\n") "\n"))
            (concat "<div class=\"gmail_quote\"><div class=\"gmail_attr\">"
                    (replace-regexp-in-string "<" "&lt;" (replace-regexp-in-string ">" "&gt;" said))
                    "</div><blockquote class=\"gmail_quote\">"
                    (or html (concat "<p>" (replace-regexp-in-string "\n" "<br>" text) "</p>"))
                    "</blockquote></div>")))))

(defun +my/example-email--write (root)
  "The mailbox written in ROOT: each account's folder (as lieer leaves it)
and its mail. Its tags: (ID . TAGS) each."
  (let ((accounts `((personal . ,(cdr +my/example-email--me)) (work . ,+my/example-email--work)))
        (n 0)
        tags)
    (pcase-dolist (`(,_ . ,address) accounts)
      (let ((dir (expand-file-name address root)))
        (dolist (sub '("mail/cur" "mail/new" "mail/tmp"))
          (make-directory (expand-file-name sub dir) t))
        (+my/example-write dir ".gmailieer.json" (format "{\"account\": %S, \"timeout\": 600}\n" address))
        ;; Its last sync, a few minutes ago (the panel says when).
        (set-file-times (+my/example-write dir ".state.gmailieer.json" "{}\n") (time-subtract nil 240))))
    (dolist (thread +my/example-email--threads)
      (let* ((address (alist-get (plist-get thread :account) accounts))
             (me (cons (car +my/example-email--me) address))
             (subject (plist-get thread :subject))
             (ids nil)
             (before nil))
        (dolist (mail (plist-get thread :messages))
          (let* ((id (format "example-%d@mail.example" (cl-incf n)))
                 (from (if (eq (plist-get mail :from) 'me) me (plist-get mail :from)))
                 (mine (eq (plist-get mail :from) 'me))
                 (date (+my/example-email--date (plist-get mail :ago)))
                 (quote (and (plist-get mail :quote) before (+my/example-email--quoted before)))
                 (text (concat (plist-get mail :text) (car quote)))
                 (html (and (plist-get mail :html)
                            (concat (plist-get mail :html) (cdr quote))))
                 (to (or (plist-get mail :to) (list address))))
            (+my/example-write
             (expand-file-name "mail/cur" (expand-file-name address root))
             (format "%d.example%d:2,S" (+ 1800000000 n) n)
             (concat "From: " (+my/example-email--name from) "\n"
                     "To: " (string-join to ", ") "\n"
                     "Subject: " (if ids (concat "Re: " subject) subject) "\n"
                     "Date: " date "\n"
                     "Message-ID: <" id ">\n"
                     (if ids (format "In-Reply-To: <%s>\nReferences: %s\n" (car (last ids))
                                     (mapconcat (lambda (id) (format "<%s>" id)) ids " "))
                       "")
                     "MIME-Version: 1.0\n"
                     (+my/example-email--body text html (plist-get mail :attach))))
            (push (cons id (append (cond ((plist-get thread :draft) '("draft"))
                                         ((plist-get thread :trash) '("trash"))
                                         ((plist-get thread :spam) '("spam"))
                                         (mine '("sent"))
                                         (t '("inbox")))
                                   (and (plist-get mail :unread) '("unread"))
                                   (and (plist-get thread :flagged) (not mine) '("flagged"))
                                   (plist-get thread :labels)))
                  tags)
            (setq ids (append ids (list id))
                  before (list from (plist-get mail :ago) (plist-get mail :text) (plist-get mail :html)))))))
    tags))

(defun +my/example-email--notmuch (config &rest args)
  "notmuch with ARGS, on CONFIG; an error if it fails."
  (with-temp-buffer
    (setq default-directory (file-name-directory config))
    (unless (eql 0 (apply #'call-process (executable-find "notmuch") nil t nil (concat "--config=" config) args))
      (error "notmuch %s: %s" (car args) (string-trim (buffer-string))))))

(defun +my/example-email--make (dir)
  "The made-up mailbox in DIR: mail/ (the accounts, the database), its
notmuch config, and bin/notmuch-example, notmuch on it. That program."
  (let* ((root (expand-file-name "mail/" dir))
         (config (+my/example-write
                  dir "notmuch-config"
                  (format "[database]\npath=%s\n[user]\nname=%s\nprimary_email=%s\nother_email=%s\n[new]\ntags=new\nignore=/.*[.](json|lock|bak)$/\n[search]\nexclude_tags=trash;spam\n[maildir]\nsynchronize_flags=false\n"
                          root (car +my/example-email--me) (cdr +my/example-email--me) +my/example-email--work)))
         (tags (+my/example-email--write root))
         (program (+my/example-write
                   dir "bin/notmuch-example"
                   (format "#!/bin/sh\nexec %s --config=%s \"$@\"\n"
                           (shell-quote-argument (executable-find "notmuch")) (shell-quote-argument config)))))
    (set-file-modes program #o755)
    (+my/example-email--notmuch config "new" "--quiet")
    (let ((batch (+my/example-write
                  dir "tags"
                  (concat "-new -- tag:new\n"
                          (mapconcat (lambda (entry)
                                       (format "%s -- id:%s"
                                               (mapconcat (lambda (tag) (concat "+" tag)) (cdr entry) " ")
                                               (car entry)))
                                     tags "\n")
                          "\n"))))
      (+my/example-email--notmuch config "tag" (concat "--input=" batch)))
    program))

;; ====== WHILE IT'S OPEN ======

(defvar +my/example-email--saved nil
  "Your mail's settings while the example runs: (VARIABLE . VALUE) each.")

(defconst +my/example-email--settings
  '(+my/email-folder notmuch-command notmuch-saved-searches +my/email-sync-every)
  "Mail's settings the example sets while it runs.")

(defun +my/example-email--no-sync (&rest _)
  "In place of a sync while the example runs: its accounts are made up."
  (message "The example's accounts are made up: nothing to sync"))

(defun +my/example-email--end ()
  "The example closed: its mail's buffers closed, your mail's settings back."
  (when +my/example-email--saved
    (advice-remove '+my/email-sync #'+my/example-email--no-sync)
    (dolist (buffer (buffer-list))
      (when (with-current-buffer buffer
              (derived-mode-p 'notmuch-hello-mode 'notmuch-search-mode 'notmuch-tree-mode 'notmuch-show-mode))
        (let ((kill-buffer-query-functions nil))
          (kill-buffer buffer))))
    (pcase-dolist (`(,variable . ,value) +my/example-email--saved)
      (set variable value))
    (setq +my/example-email--saved nil)))

(defun +my/example-email--untiled (fn)
  "FN called, its value, mail shown Doom's way meanwhile, its panel on the
left, though tiling has it as one of its applications (config/tiling/
apps.el: a pane of its own)."
  (if (not (and (boundp '+my/tiling-apps) (boundp '+my/tiling-known-apps)))
      (funcall fn)
    (cl-progv '(+my/tiling-apps)
        (list (remq 'email (if (eq +my/tiling-apps 'all)
                               (mapcar #'car +my/tiling-known-apps)
                             (ensure-list +my/tiling-apps))))
      (funcall fn))))

(defun +my/example-email--in-temp (fn)
  "FN called from the temp folder, its value, untiled (see
`+my/example-email--untiled'): mail's buffers made there, and notmuch run
from them (the example's folder goes first)."
  (save-current-buffer
    (with-temp-buffer
      (setq default-directory temporary-file-directory)
      (+my/example-email--untiled fn))))

(defun +my/example-email--open ()
  "The made-up mailbox made and opened as SPC o e opens mail: its panel on
the left, every account's inbox beside it. The inbox's buffer."
  (unless (executable-find "notmuch")
    (user-error "This example needs notmuch: scripts/tools.sh installs it"))
  (require 'notmuch)
  (when (or +my/example-email--saved (+my/email--open-p))
    (user-error "Mail is open: the example needs it to itself (SPC m q quits it)"))
  (let* ((dir (+my/example-folder "email"))
         (program (+my/example-email--make dir)))
    (setq +my/example-email--saved (mapcar (lambda (variable) (cons variable (symbol-value variable)))
                                           +my/example-email--settings))
    (setq +my/email-folder (expand-file-name "mail/" dir)
          notmuch-command program
          +my/email-sync-every nil
          notmuch-saved-searches (+my/email-saved-searches))
    (advice-add '+my/email-sync :override #'+my/example-email--no-sync)
    (+my/example-alone)
    (let ((main (selected-window))
          (panel (+my/example-email--in-temp (lambda () (get-buffer-create "*notmuch-hello*")))))
      (+my/example-email--in-temp (lambda () (notmuch-hello t)))
      ;; Where Doom's popup rule puts it (config/email.el): its rule first,
      ;; this where there's none.
      (+my/example-email--in-temp
       (lambda ()
         (display-buffer panel `((display-buffer-in-side-window)
                                 (side . left) (slot . 0) (window-width . ,+my/email-panel-width)
                                 (window-parameters (no-delete-other-windows . t) (mode-line-format . none))))))
      (with-current-buffer panel
        (setq-local mode-line-format nil))
      (select-window main)
      (let ((inbox (+my/example-email--in-temp
                    (lambda ()
                      (notmuch-search (plist-get (car notmuch-saved-searches) :query))
                      (current-buffer)))))
        (+my/example-delete-when-closed dir (list panel) #'+my/example-email--end)
        inbox))))

(defun +my/example-email--drawn-p (buffer)
  "Non-nil once BUFFER, a list, has all its threads (its search done)."
  (and (buffer-live-p buffer)
       (not (get-buffer-process buffer))
       (with-current-buffer buffer
         (string-search "Design review moved to Thursday" (buffer-string)))))

(defun +my/example-email ()
  "Example: mail on a made-up mailbox (deleted once closed). See
examples/email.el."
  (interactive)
  (+my/example-email--open)
  (message "Mail, made up: click a subject for its thread. Closing its panel ends it."))

(defun +my/example-email-ready ()
  "Non-nil once the example's inbox is drawn."
  (seq-some #'+my/example-email--drawn-p
            (seq-filter (lambda (buffer) (with-current-buffer buffer (derived-mode-p 'notmuch-search-mode)))
                        (buffer-list))))
