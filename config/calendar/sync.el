;;; $DOOMDIR/config/calendar/sync.el -*- lexical-binding: t; -*-
;; Google Calendar's events in Org files (see config/calendar.el): each
;; account's calendars, as Google lists them, in a file each, their events
;; fetched there by org-gcal, in the background, each account's token got
;; first (config/calendar/google.el). Loaded from config/calendar.el.

(defvar org-directory)
(defvar org-agenda-files)
(defvar org-gcal-entry-id-property)
(defvar org-startup-folded)
(defvar org-generic-id-search-archives)
(declare-function org-gcal--sync-calendar "org-gcal")
(declare-function org-gcal--up-time "org-gcal")
(declare-function org-gcal--down-time "org-gcal")
(declare-function org-generic-id-update-id-locations "org-generic-id")
(declare-function org-generic-id-files-modified-since-modtime "org-generic-id")
(declare-function deferred:nextc "deferred")
(declare-function deferred:error "deferred")
(declare-function deferred:loop "deferred")
(declare-function +my/email-accounts "accounts")
(declare-function +my/calendar-redraw "view")

;; ====== THE CALENDARS, AS THEIR FILES SAY ======
;; A calendar's file starts with what it is, as Org keywords: its name
;; (#+title, #+category: what Org's agenda shows of it), id, account, colour
;; (Google's: the calendar draws it in the theme's, config/calendar/view.el)
;; and your access to it (owner, writer, reader...). Named by its id, which
;; stays when it's renamed.

(defconst +my/calendar--keywords
  '(("TITLE" . :name) ("CALENDAR_ID" . :id) ("CALENDAR_ACCOUNT" . :account)
    ("CALENDAR_COLOR" . :color) ("CALENDAR_ACCESS" . :access))
  "The keywords a calendar's file starts with, each one's key in the
calendar's plist; #+category too, its name.")

(defvar +my/calendar--calendars nil
  "The calendars, as read from their files: (DIRECTORY . CALENDARS), each a
plist (:id :account :name :color :access :file).")

(defun +my/calendar--directory ()
  "Where each calendar's file is kept (`+my/calendar-directory'), a folder."
  (file-name-as-directory
   (expand-file-name +my/calendar-directory
                     (or (bound-and-true-p org-directory) "~/org/"))))

(defun +my/calendar--header-values ()
  "This buffer's first lines of keywords that are the calendar's (its
#+category too): an alist (KEYWORD . VALUE), KEYWORD upper case, in their
order."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (let ((keywords (cons "CATEGORY" (mapcar #'car +my/calendar--keywords)))
            values)
        (while (looking-at "#\\+\\([A-Za-z_]+\\):[ \t]*\\(.*?\\)[ \t]*$")
          (let ((keyword (upcase (match-string 1))))
            (when (member keyword keywords)
              (push (cons keyword (match-string 2)) values)))
          (forward-line 1))
        (nreverse values)))))

(defun +my/calendar--read-file (file)
  "The calendar FILE is (a plist, :file FILE), as its first lines say; nil
if they don't."
  (with-temp-buffer
    (ignore-errors (insert-file-contents file nil 0 4096))
    (let (calendar)
      (pcase-dolist (`(,keyword . ,value) (+my/calendar--header-values))
        (when-let* ((key (cdr (assoc keyword +my/calendar--keywords))))
          (setq calendar (plist-put calendar key value))))
      (and (plist-get calendar :id) (plist-get calendar :account)
           (plist-put calendar :file file)))))

(defun +my/calendar-calendars (&optional reread)
  "The calendars synced, as their files say: plists (:id :account :name
:color :access :file). Read again with REREAD, or when the folder changed."
  (let ((dir (+my/calendar--directory)))
    (if (and (not reread) (equal (car +my/calendar--calendars) dir))
        (cdr +my/calendar--calendars)
      (cdr (setq +my/calendar--calendars
                 (cons dir (and (file-directory-p dir)
                                (delq nil (mapcar #'+my/calendar--read-file
                                                  (directory-files dir t "\\`[^.].*\\.org\\'"))))))))))

(defun +my/calendar--find (id calendars)
  "The calendar of CALENDARS whose id is ID, or nil."
  (seq-find (lambda (calendar) (equal (plist-get calendar :id) id)) calendars))

(defun +my/calendar-calendar (id)
  "The calendar whose id is ID, or nil."
  (+my/calendar--find id (+my/calendar-calendars)))

(defun +my/calendar--account-of (id)
  "The address of the account calendar ID is synced with, or nil: an
account's own (its id its address) that account's, else as its file says."
  (or (seq-find (lambda (account) (string-equal-ignore-case account id)) (+my/calendar--accounts))
      (plist-get (+my/calendar-calendar id) :account)))

(defun +my/calendar--account-for (id)
  "The address of the account to ask Google with for calendar ID: its
account's, else ID itself (an address)."
  (or (+my/calendar--account-of id) id))

(defun +my/calendar-file-p (file)
  "Non-nil if FILE is a calendar's."
  (and file (member (expand-file-name file)
                    (mapcar (lambda (calendar) (expand-file-name (plist-get calendar :file)))
                            (+my/calendar-calendars)))
       t))

(defun +my/calendar-writable-p (calendar)
  "Non-nil if you can add and change CALENDAR's events."
  (and (member (plist-get calendar :access) '("owner" "writer")) t))

;; ====== EACH CALENDAR'S FILE ======

(defun +my/calendar--file-name (id)
  "The file name of calendar ID's file: its id, safe as a name."
  (concat (replace-regexp-in-string "[^[:alnum:]@._-]" "_" id) ".org"))

(defun +my/calendar--header (calendar)
  "The lines CALENDAR's file starts with."
  (let ((name (plist-get calendar :name)))
    (concat (format "#+title: %s\n#+category: %s\n" name name)
            (format "#+calendar_id: %s\n" (plist-get calendar :id))
            (format "#+calendar_account: %s\n" (plist-get calendar :account))
            (format "#+calendar_color: %s\n" (plist-get calendar :color))
            (format "#+calendar_access: %s\n" (plist-get calendar :access)))))

(defun +my/calendar--replace-header (header)
  "In this buffer, its first lines of keywords HEADER, those not the
calendar's (yours) kept after it."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (point-min))
      (let (others)
        (while (looking-at "#\\+\\([A-Za-z_]+\\):.*$")
          (unless (member (upcase (match-string 1)) (cons "CATEGORY" (mapcar #'car +my/calendar--keywords)))
            (push (concat (match-string 0) "\n") others))
          (delete-region (point) (min (point-max) (1+ (line-end-position)))))
        (insert header (apply #'concat (nreverse others)))))))

(defun +my/calendar--same-header-p (file header)
  "Non-nil if FILE's first lines say what HEADER says, value by value,
whatever their order: read as `+my/calendar--read-file' reads them."
  (cl-flet ((values-in (insert)
              (with-temp-buffer
                (funcall insert)
                (sort (+my/calendar--header-values) (lambda (a b) (string< (car a) (car b)))))))
    (equal (values-in (lambda () (ignore-errors (insert-file-contents file nil 0 4096))))
           (values-in (lambda () (insert header))))))

;; A calendar's file rewritten only when what its first lines say changed:
;; a sync that brings nothing new leaves each file as it was (its
;; modification time too), so the next one's scan for its events' ids
;; (`+my/calendar--fetch') doesn't read it again, nor a buffer visiting it
;; saved.
(defun +my/calendar--save-calendar (calendar)
  "CALENDAR's file made, or its first lines brought up to date if what
they say changed; CALENDAR returned, :file its file (the one it had, if it
had one)."
  (let* ((old (+my/calendar-calendar (plist-get calendar :id)))
         (file (or (plist-get old :file)
                   (expand-file-name (+my/calendar--file-name (plist-get calendar :id))
                                     (+my/calendar--directory))))
         (calendar (plist-put (copy-sequence calendar) :file file))
         (header (+my/calendar--header calendar)))
    (cond ((not (file-exists-p file))
           (make-directory (file-name-directory file) t)
           (with-temp-file file (insert header)))
          ((not (+my/calendar--same-header-p file header))
           (+my/calendar--changed)
           (if-let* ((buffer (find-buffer-visiting file)))
               (with-current-buffer buffer
                 (+my/calendar--replace-header header)
                 (save-buffer))
             (with-temp-buffer
               (insert-file-contents file)
               (+my/calendar--replace-header header)
               (write-region nil nil file nil 'silent)))))
    calendar))

(defun +my/calendar--listed (account items)
  "ACCOUNT's calendars Google lists (calendarList's ITEMS) that you show in
Google Calendar (checked in its list): plists, without their files."
  (seq-keep (lambda (item)
              (let ((id (alist-get 'id item)))
                (when (and (stringp id)
                           (eq (alist-get 'selected item) t)
                           (not (eq (alist-get 'hidden item) t))
                           (not (eq (alist-get 'deleted item) t)))
                  (list :id id
                        :account account
                        :name (seq-find #'stringp (list (alist-get 'summaryOverride item)
                                                        (alist-get 'summary item) id))
                        :color (or (alist-get 'backgroundColor item) "#9fc6e7")
                        :access (or (alist-get 'accessRole item) "reader")))))
            items))

(defun +my/calendar--theirs-p (account calendar)
  "Non-nil if CALENDAR, which ACCOUNT lists, is synced with another account:
its own (shared with ACCOUNT), or one listing it too, synced before. A
calendar is synced once."
  (let ((owner (+my/calendar--account-of (plist-get calendar :id))))
    (and owner (not (string-equal-ignore-case owner account))
         (seq-find (lambda (other) (string-equal-ignore-case other owner)) (+my/calendar--accounts))
         t)))

(defun +my/calendar--remember (account calendars)
  "ACCOUNT's CALENDARS (with their files) the ones known for it, the other
accounts' kept."
  (setq +my/calendar--calendars
        (cons (+my/calendar--directory)
              (append (seq-remove (lambda (calendar) (equal (plist-get calendar :account) account))
                                  (+my/calendar-calendars))
                      calendars))))

;; ====== THE ACCOUNTS ======

;; The email's read once for a sync, as it starts: reading them (each
;; account's lieer settings) takes 0.015 s, and a sync asks for them for
;; each calendar Google lists and each request org-gcal sends, 0.15 s of
;; Emacs held as an account's calendars came.
(defun +my/calendar--accounts ()
  "The accounts whose calendars are synced: `+my/calendar-accounts', else
the email's (the sync running's, those it started with)."
  (or +my/calendar-accounts
      (plist-get +my/calendar--sync :accounts)
      (and (fboundp '+my/email-accounts)
           (delq nil (mapcar (lambda (account) (plist-get account :address))
                             (+my/email-accounts))))))

;; ====== SYNCING ======

(defvar +my/calendar--sync nil
  "The sync running: a plist (:quiet QUIET :failed FAILED :started TIME
:buffers BUFFERS :changed CHANGED :files FILES :accounts ACCOUNTS, the
buffers, the calendars' files and the accounts as it started, CHANGED
non-nil once it changed one), or nil.")

(defconst +my/calendar--sync-timeout 300
  "Seconds after which a sync that hasn't ended (Google never answered) is
given up: the next one starts, the old one's answers ignored.")

(defvar +my/calendar--failures (make-hash-table :test #'equal)
  "Each account's last failure (why), said: a quiet sync says it again only
when it changed.")

(defvar +my/calendar-after-sync-hook nil
  "Run after each sync, its events saved and the calendar drawn again (if
they changed).")

(defvar +my/calendar--list-url
  "https://www.googleapis.com/calendar/v3/users/me/calendarList?maxResults=250"
  "Where Google lists an account's calendars.")

(defun +my/calendar-sync (&optional quiet)
  "Sync your Google accounts' calendars with their Org files, in the
background: each account's calendars, as Google lists them, and their
events. Said when done, or why not (each account's failure). QUIET (the
timer's, the calendar's opening): only failures said, those a quiet sync
said before not again, accounts never signed in left out."
  (interactive)
  (let ((accounts (+my/calendar--accounts)))
    (when (and +my/calendar--sync
               (> (float-time (time-since (plist-get +my/calendar--sync :started)))
                  +my/calendar--sync-timeout))
      (setq +my/calendar--sync nil))
    (cond (+my/calendar--sync (unless quiet (message "Calendar: syncing already")))
          ((null accounts)
           (unless quiet (message "Calendar: no Google account: M-x +my/calendar-sign-in")))
          ((not (require 'org-gcal nil t))
           (unless quiet
             (message (concat "Calendar: Google Calendar's packages aren't installed: Doom's :app"
                              " calendar (init.el), doom sync, a restart"))))
          (t
           (let ((sync (list :quiet quiet :failed nil :started (current-time) :buffers (buffer-list)
                             :changed nil :files (+my/calendar--files) :accounts accounts)))
             (setq +my/calendar--sync sync)
             (unless quiet (message "Calendar: syncing…"))
             (+my/calendar--sync-next sync accounts))))
    nil))

(defun +my/calendar--sync-next (sync accounts)
  "Sync ACCOUNTS, the first then the others, then end SYNC; nothing if SYNC
was given up (it took too long)."
  (when (eq sync +my/calendar--sync)
    (if (null accounts)
        (+my/calendar--sync-done)
      (let ((account (car accounts)))
        (+my/calendar--sync-account
         sync account
         (lambda (why)
           (when (eq sync +my/calendar--sync)
             (if why
                 (+my/calendar--failed account why)
               (remhash account +my/calendar--failures))
             (+my/calendar--sync-next sync (cdr accounts)))))))))

(defun +my/calendar--failed (account why)
  "ACCOUNT's sync failed, WHY: said (a quiet sync: unless it said so last)."
  (plist-put +my/calendar--sync :failed t)
  (unless (and (plist-get +my/calendar--sync :quiet)
               (equal (gethash account +my/calendar--failures) why))
    (message "Calendar: %s not synced: %s" account why))
  (puthash account why +my/calendar--failures))

(defun +my/calendar--once (done)
  "DONE, callable once: later calls do nothing."
  (let (called)
    (lambda (why) (unless called (setq called t) (funcall done why)))))

(defun +my/calendar--sync-account (sync account done)
  "Sync ACCOUNT's calendars (in SYNC), then call DONE with nil, or why not
\(a string). Never signed in and quiet: left out, DONE called with nil.
SYNC given up meanwhile: no more done."
  (let ((done (+my/calendar--once done)))
    (condition-case err
        (if (and (plist-get sync :quiet) (not (+my/calendar-signed-in-p account)))
            (funcall done nil)
          (+my/calendar--fresh-token
           account
           (lambda (token &optional why)
             (cond ((not (eq sync +my/calendar--sync)))
                   ((not token) (funcall done why))
                   (t (+my/calendar--list sync account token done))))))
      (error (funcall done (error-message-string err))))))

(defun +my/calendar--list (sync account token done)
  "Ask Google for ACCOUNT's calendars (its access TOKEN), their files made,
then their events fetched (unless SYNC was given up meanwhile); DONE as
`+my/calendar--sync-account' calls it."
  (+my/calendar--request
   "GET" +my/calendar--list-url token nil
   (lambda (code json status)
     (condition-case err
         (cond
          ((not (eq sync +my/calendar--sync)))
          ((not (eql code 200))
           (funcall done (+my/calendar--refused-text code json status)))
          (t
           (let ((calendars (mapcar #'+my/calendar--save-calendar
                                    (seq-remove (apply-partially #'+my/calendar--theirs-p account)
                                                (+my/calendar--listed
                                                 account (and (consp json) (alist-get 'items json)))))))
             (+my/calendar--remember account calendars)
             (+my/calendar--fetch account done))))
       (error (funcall done (error-message-string err)))))))

(defun +my/calendar--fetch (account done)
  "Fetch the events of ACCOUNT's calendars into their files, a calendar
after the other (org-gcal's fetch of a calendar: nothing pushed); DONE as
`+my/calendar--sync-account' calls it. Not `org-gcal-sync': its end comes
before its calendars' events do (its loop doesn't wait for them)."
  (let ((calendars (seq-filter (lambda (calendar) (equal (plist-get calendar :account) account))
                               (+my/calendar-calendars)))
        (up (org-gcal--up-time))
        (down (org-gcal--down-time)))
    (if (null calendars)
        (funcall done nil)
      (+my/calendar--update-id-locations (mapcar (lambda (calendar) (plist-get calendar :file)) calendars))
      ;; Each calendar's failure kept (its name, why), the others fetched.
      (let (failures)
        (deferred:error
         (deferred:nextc
          (deferred:loop calendars
                         (lambda (calendar)
                           (deferred:error
                            (org-gcal--sync-calendar (cons (plist-get calendar :id) (plist-get calendar :file))
                                                     t t up down)
                            (lambda (err)
                              (push (format "%s: %s" (plist-get calendar :name) (+my/calendar--error-text-of err))
                                    failures)
                              nil))))
          (lambda (_)
            (+my/calendar--save-buffers)
            (funcall done (and failures (string-join (nreverse failures) "; ")))))
         (lambda (err)
           (+my/calendar--save-buffers)
           (funcall done (+my/calendar--error-text-of err))))))))

(defun +my/calendar--error-text-of (err)
  "Why org-gcal failed, from its error ERR: Google's answer, said simply."
  (let ((text (if (and (consp err) (symbolp (car err))) (error-message-string err) (format "%s" err))))
    (cond ((string-match "\\`Got error nil" text) "Google Calendar not reached")
          ((string-match "\\`Got error \\([0-9]+\\)" text)
           (format "Google Calendar refused it (%s)" (match-string 1 text)))
          (t text))))

;; WHERE EACH EVENT IS
;; Before org-gcal writes a calendar's events, where each already is, its
;; entry updated, not added again: Org's agenda files (the calendars' among
;; them) read for their ids (`org-generic-id-update-id-locations'), those
;; changed since they last were. Each sync opened every one of them, cold
;; (0.6 s for four calendars, Emacs held meanwhile), to look for its
;; archives: none looked for (the calendar archives none, and doesn't
;; follow events you archive). Nor read again a calendar's file the
;; calendar saved, while it's as saved: org-gcal kept where its entries are
;; as it wrote them (`org-gcal--put-id'), and reading it (0.12 s for 150
;; events) came after each sync that changed it. Changed since (yours),
;; read again.

(defvar +my/calendar--saved-files (make-hash-table :test #'equal)
  "The calendars' files the calendar saved, org-gcal knowing where their
entries are: each (expanded) its modification time as saved.")

(defun +my/calendar--saved-as-is-p (file)
  "Non-nil if FILE is as the calendar last saved it (its buffer too)."
  (let ((saved (gethash (expand-file-name file) +my/calendar--saved-files))
        (buffer (find-buffer-visiting file)))
    (and saved
         (not (and buffer (buffer-modified-p buffer)))
         (time-equal-p saved (file-attribute-modification-time (file-attributes file))))))

(defun +my/calendar--update-id-locations (files)
  "Where each event of Org's agenda files and FILES is, read again in those
changed since (org-gcal's ids, as org-gcal reads them), quietly: no file
opened for its archives, those as the calendar saved them left out."
  (let ((modified (symbol-function 'org-generic-id-files-modified-since-modtime))
        (org-generic-id-search-archives nil)
        (inhibit-message t)
        (message-log-max nil))
    (cl-letf (((symbol-function 'org-generic-id-files-modified-since-modtime)
               (lambda (&rest args)
                 (seq-remove #'+my/calendar--saved-as-is-p (apply modified args)))))
      (org-generic-id-update-id-locations org-gcal-entry-id-property files t))))

(defun +my/calendar--changed ()
  "The sync running changed the calendars' files: the calendar drawn again
as it ends."
  (when +my/calendar--sync
    (plist-put +my/calendar--sync :changed t)))

(defun +my/calendar--save-buffers ()
  "Save the calendars' files that org-gcal changed, each kept as saved
\(`+my/calendar--saved-files'): non-nil if one was."
  (let (saved)
    (dolist (calendar (+my/calendar-calendars))
      (when-let* ((buffer (find-buffer-visiting (plist-get calendar :file))))
        (when (buffer-modified-p buffer)
          (setq saved t)
          (+my/calendar--changed)
          (with-current-buffer buffer
            (let ((save-silently t))
              (save-buffer))
            (unless (buffer-modified-p)
              (puthash (expand-file-name buffer-file-name) (visited-file-modtime) +my/calendar--saved-files))))))
    saved))

;; ORG-GCAL'S FILES, OPENED FOR WHAT CHANGED
;; org-gcal opened a calendar's file (Org set up in it) for each of Google's
;; answers, even one with no events, nothing changed since the last sync:
;; each calendar's at each sync, 0.1 s for one of 150 events, Emacs held
;; meanwhile. Opened for events only; in a sync, without Org's startup
;; folding (each event's drawer hidden: half of that time), for a buffer
;; no one sees, closed at the sync's end (`+my/calendar--release-buffers').

(defun +my/calendar--handle-events-a (handle calendar-id file events &rest args)
  "org-gcal handling EVENTS Google gave for CALENDAR-ID, into FILE (HANDLE,
ARGS its): none, nothing, no file opened; else FILE opened (in a sync,
without Org's startup folding), then HANDLE."
  (unless (seq-empty-p events)
    (when (and +my/calendar--sync (not (find-buffer-visiting file)))
      (let ((org-startup-folded 'showeverything))
        (find-file-noselect file)))
    (apply handle calendar-id file events args)))

(with-eval-after-load 'org-gcal
  (advice-add 'org-gcal--sync-handle-events :around #'+my/calendar--handle-events-a))

(defun +my/calendar--release-buffers (before)
  "Kill the calendars' files' buffers org-gcal opened (not in BEFORE, the
buffers there before), saved, unless shown: none left in your buffers
\(nor your workspace's) from a sync in the background."
  (dolist (calendar (+my/calendar-calendars))
    (when-let* ((buffer (find-buffer-visiting (plist-get calendar :file))))
      (unless (or (memq buffer before) (buffer-modified-p buffer) (get-buffer-window buffer t))
        (kill-buffer buffer)))))

(defun +my/calendar--files ()
  "The calendars' files, by name: a calendar added or gone, compared."
  (sort (mapcar (lambda (calendar) (plist-get calendar :file)) (+my/calendar-calendars)) #'string<))

;; The calendar drawn again (0.2 s, its month's items read from Org's agenda
;; files) only after a sync that changed its calendars' files, or which
;; they are: one that brought nothing new leaves them as they were.
(defun +my/calendar--sync-done ()
  "The sync over: the calendar drawn again if its files changed, said
\(unless quiet, or failed)."
  (let ((sync +my/calendar--sync))
    (setq +my/calendar--sync nil)
    (when (+my/calendar--save-buffers)
      (plist-put sync :changed t))
    (+my/calendar--release-buffers (plist-get sync :buffers))
    (+my/calendar-agenda-files-h)
    (when (or (plist-get sync :changed) (not (equal (plist-get sync :files) (+my/calendar--files))))
      (+my/calendar-redraw))
    (unless (or (plist-get sync :quiet) (plist-get sync :failed))
      (message "Calendar: synced"))
    (run-hooks '+my/calendar-after-sync-hook)))

;; ====== ON A TIMER ======

(defvar +my/calendar--sync-timer nil
  "The timer syncing the calendars every `+my/calendar-sync-interval'.")

(defun +my/calendar-sync-start ()
  "Sync the calendars every `+my/calendar-sync-interval' seconds, quietly,
the first a minute from now; nil: no timer."
  (when (timerp +my/calendar--sync-timer)
    (cancel-timer +my/calendar--sync-timer))
  (setq +my/calendar--sync-timer
        (and +my/calendar-sync-interval
             (run-with-timer 60 +my/calendar-sync-interval #'+my/calendar-sync 'quiet))))

;; ====== IN ORG'S AGENDA ======
;; The calendars' folder one of Org's agenda files' (its files there), once
;; Org has its own (Doom's: `org-directory').

(defun +my/calendar-agenda-files-h ()
  "The calendars' folder in `org-agenda-files', if that's a list and the
folder is there (made by the first sync): Org's agenda asks about a file
that isn't."
  (let ((dir (+my/calendar--directory)))
    (when (and (boundp 'org-agenda-files) (listp org-agenda-files) (file-directory-p dir)
               (not (member dir (mapcar (lambda (file) (file-name-as-directory (expand-file-name file)))
                                        org-agenda-files))))
      (setq-default org-agenda-files (append org-agenda-files (list dir))))))

(with-eval-after-load 'org
  (+my/calendar-agenda-files-h))

;; Once Emacs has started (loaded again into one running: at once).
(if (bound-and-true-p doom-init-time)
    (+my/calendar-sync-start)
  (add-hook 'emacs-startup-hook #'+my/calendar-sync-start))
