;;; tests/unit/test-calendar-events.el -*- lexical-binding: t; -*-
;; config/calendar/sync.el, events.el, view.el: Google Calendar's events in
;; Emacs, both ways, through org-gcal (the real one). Two accounts, each
;; calendar Google lists for them (those shown in Google Calendar) in an Org
;; file of its own; synced in the background (each account's token got
;; first, without waiting: `url-retrieve-synchronously' fails the test), a
;; failure said (which account, why), never raised. Events created, changed
;; and deleted from Emacs, pushed to Google. Google is a stand-in: its token
;; endpoint and calendar list (`url-retrieve', answering later, as Google
;; would) and its Calendar API (`request-deferred', org-gcal's), keeping
;; events in memory. No network; the keyring a stand-in too.

(load (expand-file-name "../helper-calendar" (file-name-directory (or load-file-name buffer-file-name))) nil t)

;; ====== THE CALENDARS ======

(ert-deftest calendar-events/each-calendar-a-file ()
  "A sync: each account's calendars Google lists, those shown in Google
Calendar, each in a file of its own named by its id, its first lines what
it is (its name, the one you gave it, as Org's category; id, account,
colour, your access); one both accounts list synced once (the first's);
one hidden left out."
  (+test-cal
    (should (+test-cal--sync))
    (should (equal (sort (mapcar (lambda (calendar) (plist-get calendar :id)) (+my/calendar-calendars 'reread))
                         #'string<)
                   '("en.greek#holiday@group.v.calendar.google.com" "family@group.calendar.google.com"
                     "me@example.com" "me@work.example")))
    (should (equal (+test-cal--file "family@group.calendar.google.com")
                   (expand-file-name "family@group.calendar.google.com.org" dir)))
    (should (equal (+test-cal--file "en.greek#holiday@group.v.calendar.google.com")
                   (expand-file-name "en.greek_holiday@group.v.calendar.google.com.org" dir)))
    (should (string-prefix-p
             (concat "#+title: Home\n#+category: Home\n#+calendar_id: family@group.calendar.google.com\n"
                     "#+calendar_account: me@example.com\n#+calendar_color: #f83a22\n"
                     "#+calendar_access: writer\n")
             (+test-cal--text "family@group.calendar.google.com")))
    (should (equal (plist-get (+my/calendar-calendar "en.greek#holiday@group.v.calendar.google.com") :account)
                   "me@example.com"))
    (should-not (file-exists-p (expand-file-name "hidden@group.calendar.google.com.org" dir)))
    (should (+test-cal--said "^Calendar: synced$"))))

(ert-deftest calendar-events/renamed-recoloured-header-updated ()
  "A calendar renamed or recoloured in Google: its file's first lines say
so after the next sync, its file the same, its events and your own
keywords kept."
  (+test-cal
    (+test-cal--add "family@group.calendar.google.com" "Picnic" (+test-cal--at 1 12) (+test-cal--at 1 14))
    (should (+test-cal--sync))
    (let ((file (+test-cal--file "family@group.calendar.google.com")))
      (with-current-buffer (find-file-noselect file)
        (goto-char (point-min))
        (forward-line 6)
        (insert "#+filetags: :home:\n")
        (save-buffer))
      (let ((item (seq-find (lambda (item) (equal (alist-get 'id item) "family@group.calendar.google.com"))
                            (cdr (assoc "me@example.com" +test-cal--lists)))))
        (setf (alist-get 'summaryOverride item) "Family and friends"
              (alist-get 'backgroundColor item) "#ffad46"))
      (should (+test-cal--sync))
      (should (equal (+test-cal--file "family@group.calendar.google.com") file))
      (let ((text (+test-cal--text "family@group.calendar.google.com")))
        (should (string-prefix-p "#+title: Family and friends\n#+category: Family and friends\n" text))
        (should (string-search "#+calendar_color: #ffad46\n" text))
        (should (string-search "#+filetags: :home:\n" text))
        (should (string-search "* Picnic" text))))))

(ert-deftest calendar-events/nothing-new-files-left-alone ()
  "A sync that brings nothing new from Google leaves each calendar's file
as it was, its modification time too, a buffer visiting it not saved: its
first lines rewritten only when a value they say changed, not when they
come in another order (Google's calendar a plist in another order than
the file's, the file's lines in another order)."
  (+test-cal
    (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45))
    (should (+test-cal--sync))
    (let ((family (+test-cal--file "family@group.calendar.google.com"))
          (past (time-convert (- (truncate (float-time)) 3600) 'integer)))
      (with-temp-file family
        (insert "#+calendar_access: writer\n#+calendar_id: family@group.calendar.google.com\n"
                "#+title: Home\n#+calendar_color: #f83a22\n#+category: Home\n"
                "#+calendar_account: me@example.com\n"))
      (let ((files (mapcar (lambda (calendar) (plist-get calendar :file)) (+my/calendar-calendars))))
        (should (= (length files) 4))
        (dolist (file files) (set-file-times file past))
        (let ((buffer (find-file-noselect (+test-cal--file "me@example.com"))))
          ;; The same values, in another order: not rewritten.
          (+my/calendar--save-calendar
           (list :access "writer" :color "#f83a22" :name "Home" :account "me@example.com"
                 :id "family@group.calendar.google.com"))
          (should (time-equal-p (file-attribute-modification-time (file-attributes family)) past))
          (should (+test-cal--sync))
          (should-not (buffer-modified-p buffer))
          (dolist (file files)
            (should (time-equal-p (file-attribute-modification-time (file-attributes file)) past))))))))

(ert-deftest calendar-events/files-opened-for-what-changed ()
  "A sync opens a calendar's file only when Google gives it events (none
when nothing changed since the last sync), without Org's startup folding
\(each event's drawer hidden, Doom's: for a buffer no one sees), closed
after."
  (+test-cal
    (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45))
    (let ((org-startup-folded nil)
          (opened nil)
          (folded 0)
          (find (symbol-function 'find-file-noselect))
          (hide (symbol-function 'org-cycle-hide-drawers)))
      (cl-letf (((symbol-function 'find-file-noselect)
                 (lambda (file &rest args)
                   (when (string-prefix-p dir (expand-file-name file))
                     (cl-pushnew (file-name-nondirectory file) opened :test #'equal))
                   (apply find file args)))
                ((symbol-function 'org-cycle-hide-drawers)
                 (lambda (&rest args)
                   (when buffer-file-name (cl-incf folded))
                   (apply hide args))))
        (should (+test-cal--sync))
        (should (equal opened '("me@work.example.org")))
        (should (string-search "* Standup" (+test-cal--text "me@work.example")))
        (should (= folded 0))
        (should-not (+test-cal--buffers))
        (setq opened nil)
        (should (+test-cal--sync))
        (should-not opened)))))

(ert-deftest calendar-events/ids-not-read-again-in-files-the-calendar-saved ()
  "Before org-gcal writes a calendar's events, where each already is:
not read again in a calendar's file the calendar saved (org-gcal knew
where its entries are as it wrote them), while it's as saved; changed
since (yours), read again. An event changed in Google updated where it
is, not added again."
  (+test-cal
    (let ((id (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45)))
          (read nil)
          (scanning nil))
      (should (+test-cal--sync))
      (let ((file (+test-cal--file "me@work.example"))
            (scan (symbol-function 'org-generic-id-update-id-locations))
            (insert (symbol-function 'insert-file-contents)))
        (cl-letf (((symbol-function 'org-generic-id-update-id-locations)
                   (lambda (&rest args)
                     (setq scanning t)
                     (unwind-protect (apply scan args) (setq scanning nil))))
                  ((symbol-function 'insert-file-contents)
                   (lambda (name &rest args)
                     (when (and scanning (file-equal-p name file)) (push name read))
                     (apply insert name args))))
          (+test-cal--change "me@work.example" id 'summary "Standup (moved)")
          ;; The last scan before the calendar saved the file, as it is
          ;; (the test's files keep their times to the second).
          (org-generic-id--last-update-id-time-put org-gcal-entry-id-property (time-subtract nil 10))
          (should (+test-cal--sync))
          (should-not read)
          (let ((text (+test-cal--text "me@work.example")))
            (should (string-search "* Standup (moved)" text))
            (should (= (with-temp-buffer (insert text) (count-matches "^\\* Standup" (point-min) (point-max)))
                       1)))
          ;; Changed since: read again.
          (with-temp-file file (insert (+test-cal--text "me@work.example") "\n* A note of yours\n"))
          (set-file-times file (time-add nil 2))
          (should (+test-cal--sync))
          (should read))))))

(ert-deftest calendar-events/both-accounts-events ()
  "Both accounts' events in their calendars' files, as Org's agenda reads
them (their time in Emacs's zone); each calendar's asked with its
account's token (a calendar's id isn't its account's address: mapped)."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11)
                    '((location . "Main St 1")))
    (+test-cal--add "family@group.calendar.google.com" "Picnic" (+test-cal--at 2 12) (+test-cal--at 2 15))
    (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45))
    (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday"
                    (+test-cal--date 3) (+test-cal--date 4))
    (should (+test-cal--sync))
    (let ((text (+test-cal--text "me@example.com")))
      (should (string-search "* Dentist" text))
      (should (string-search (format "<%s 10:00-11:00>" (+test-cal--org-date 1)) text))
      (should (string-search ":LOCATION: Main St 1" text)))
    (should (string-search (format "<%s 12:00-15:00>" (+test-cal--org-date 2))
                           (+test-cal--text "family@group.calendar.google.com")))
    (should (string-search (format "<%s 09:30-09:45>" (+test-cal--org-date 1))
                           (+test-cal--text "me@work.example")))
    (should (string-search (format "<%s>" (+test-cal--org-date 3))
                           (+test-cal--text "en.greek#holiday@group.v.calendar.google.com")))
    ;; Each calendar asked with its account's token.
    (dolist (request +test-cal--requests)
      (pcase-let ((`(,_ ,url ,token) request))
        (should (equal token (if (string-search "work.example" url) "ya29.b" "ya29.a")))))
    (should (equal (org-gcal--get-access-token "family@group.calendar.google.com") "ya29.a"))
    (should (equal (org-gcal--get-access-token "me@work.example") "ya29.b"))
    ;; Saved, and their buffers closed (none was open before).
    (should-not (+test-cal--buffers))
    ;; One open before: left open.
    (let ((buffer (find-file-noselect (+test-cal--file "me@example.com"))))
      (+test-cal--add "me@example.com" "Gym" (+test-cal--at 2 18) (+test-cal--at 2 19))
      (should (+test-cal--sync))
      (should (equal (+test-cal--buffers) (list buffer)))
      (should (string-search "* Gym" (with-current-buffer buffer (buffer-string))))
      (should-not (buffer-modified-p buffer)))))

(ert-deftest calendar-events/never-waits-for-google ()
  "A sync never waits for Google: each account's token got in the
background (`url-retrieve'), org-gcal then finding it fresh (never
refreshing it itself, `url-retrieve-synchronously' failing the test); a
second sync, its tokens still fresh, asks for none, org-gcal given them at
once (not waiting for oauth2-auto's answer: a timer's turn each time);
expired, oauth2-auto's."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (should (+test-cal--sync))
    (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
    (let ((refreshes (seq-filter (lambda (fetch) (string-prefix-p "https://oauth2.googleapis.com/token" (nth 1 fetch)))
                                 +test-cal--fetches)))
      (should (= (length refreshes) 2))
      (should (equal (mapcar #'car refreshes) '("POST" "POST"))))
    (should (= (+test-messages "Emacs held") 0))
    (setq +test-cal--fetches nil)
    ;; org-gcal given the token at once, its waiting for oauth2-auto's
    ;; (a timer's turn, twice for each request) not run.
    (let ((waits 0)
          (wait (symbol-function 'aio-wait-for)))
      (cl-letf (((symbol-function 'aio-wait-for) (lambda (promise) (cl-incf waits) (funcall wait promise))))
        (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45))
        (should (+test-cal--sync))
        (should (string-search "* Standup" (+test-cal--text "me@work.example")))
        (should-not (seq-find (lambda (fetch) (string-prefix-p "https://oauth2.googleapis.com/token" (nth 1 fetch)))
                              +test-cal--fetches))
        (should (= waits 0))
        (should (equal (org-gcal--get-access-token "family@group.calendar.google.com") "ya29.a"))
        (should (= waits 0))
        ;; Expired: oauth2-auto's, as before.
        (plist-put (gethash "me@example.com" +my/calendar--tokens) :expiration (- (truncate (float-time)) 10))
        (ignore-errors (org-gcal--get-access-token "family@group.calendar.google.com"))
        (should (= waits 1))))))

(ert-deftest calendar-events/changed-and-deleted-in-google ()
  "An event changed in Google: so in Emacs after the next sync; deleted
there: gone in Emacs too, never asked."
  (+test-cal
    (let ((id (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))))
      (+test-cal--add "me@example.com" "Gym" (+test-cal--at 2 18) (+test-cal--at 2 19))
      (should (+test-cal--sync))
      (+test-cal--change "me@example.com" id 'summary "Dentist (moved)"
                         'start (+test-cal--at 1 15) 'end (+test-cal--at 1 16))
      (+test-cal--change "me@example.com" (alist-get 'id (+test-cal--event-titled "me@example.com" "Gym"))
                         'status "cancelled")
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) (error "Asked"))))
        (should (+test-cal--sync)))
      (let ((text (+test-cal--text "me@example.com")))
        (should (string-search "* Dentist (moved)" text))
        (should (string-search (format "<%s 15:00-16:00>" (+test-cal--org-date 1)) text))
        (should-not (string-search "Gym" text))))))

;; An account's own calendar shared with the other: its own account's,
;; whichever is synced first; signing it in keeps its token as its own.
(ert-deftest calendar-events/own-calendar-shared-with-the-other ()
  "An account's own calendar the other lists too (shared with it): synced
with its own account, whichever is synced first, its events asked with its
token; its token never kept as the other's."
  (+test-cal
    (setf (alist-get "me@work.example" +test-cal--lists nil nil #'equal)
          (append (cdr (assoc "me@work.example" +test-cal--lists))
                  '(((id . "me@example.com") (summary . "Home's") (backgroundColor . "#000000")
                     (accessRole . "reader") (selected . t)))))
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (let ((+my/calendar-accounts '("me@work.example" "me@example.com")))
      (should (+test-cal--sync))
      (should (equal (plist-get (+my/calendar-calendar "me@example.com") :account) "me@example.com"))
      (should (string-search "#+calendar_access: owner" (+test-cal--text "me@example.com")))
      (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
      (dolist (request +test-cal--requests)
        (when (string-search "/calendars/me%40example.com/" (nth 1 request))
          (should (equal (nth 2 request) "ya29.a")))))
    ;; Its sign-in's token: kept as its own.
    (+my/calendar--write-a #'ignore "me@example.com" 'org-gcal
                           '(:access-token "ya29.new" :refresh-token "1//new" :expiration 0))
    (should (equal (cdr (assoc (cons +test-cal--host "me@example.com") +test-cal--keyring)) "1//new"))
    (should (equal (cdr (assoc (cons +test-cal--host "me@work.example") +test-cal--keyring)) "1//b"))))

;; ====== FAILURES SAID ======

(ert-deftest calendar-events/failure-said-other-account-synced ()
  "An account's sign-in refused (expired, revoked): said, which account and
why (sign in again), never raised; the other account synced."
  (+test-cal
    (setf (alist-get (cons +test-cal--host "me@work.example") +test-cal--keyring nil nil #'equal) "1//revoked")
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (should (+test-cal--sync))
    (should (+test-cal--said (regexp-quote "Calendar: me@work.example not synced: its sign-in expired, or was revoked: M-x +my/calendar-sign-in")))
    (should (= (+test-messages "^Calendar: synced$") 0))
    (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
    (should-not (+my/calendar-calendar "me@work.example"))
    (should-not (string-search "GOCSPX" (with-current-buffer (messages-buffer) (buffer-string))))))

(ert-deftest calendar-events/failures-why ()
  "Why a sync failed, said: Google not reached; the Google Calendar API off;
the calendar's permission not given; Google Calendar refusing an
account's calendar (org-gcal's error)."
  (+test-cal
    (let ((+my/calendar-accounts '("me@example.com")))
      (let ((+test-cal--token-answer '(nil)))
        (should (+test-cal--sync))
        (should (+test-cal--said "Calendar: me@example.com not synced: Google not reached (")))
      (+test-clear-messages)
      (let ((+test-cal--list-answer
             '(403 . "{\"error\":{\"code\":403,\"message\":\"Google Calendar API has not been used\",\"errors\":[{\"reason\":\"accessNotConfigured\"}]}}")))
        (should (+test-cal--sync))
        (should (+test-cal--said (regexp-quote "Calendar: me@example.com not synced: the Google Calendar API is off in your Google Cloud project: turn it on"))))
      (+test-clear-messages)
      (let ((+test-cal--list-answer
             '(403 . "{\"error\":{\"code\":403,\"message\":\"Insufficient Permission\",\"errors\":[{\"reason\":\"insufficientPermissions\"}]}}")))
        (should (+test-cal--sync))
        (should (+test-cal--said (regexp-quote "Calendar: me@example.com not synced: Google Calendar's permission not given"))))
      (+test-clear-messages)
      (let ((+test-cal--api-answer (lambda (&rest _) (+test-cal--error 500 "Backend Error"))))
        (should (+test-cal--sync))
        (should (+test-cal--said (regexp-quote "Calendar: me@example.com not synced: me@example.com: Google Calendar refused it (500); Home: Google Calendar refused it (500)")))
        (should-not org-gcal--sync-lock))
      ;; Then it works again.
      (+test-clear-messages)
      (should (+test-cal--sync))
      (should (+test-cal--said "^Calendar: synced$")))))

(ert-deftest calendar-events/one-calendar-failing-others-synced ()
  "A calendar Google refuses (gone, its access lost): said, its name and
why; the account's other calendars synced."
  (+test-cal
    (let ((+my/calendar-accounts '("me@example.com"))
          (+test-cal--api-answer (lambda (_method calendar _id)
                                   (and (equal calendar "family@group.calendar.google.com")
                                        (+test-cal--error 404 "Not Found")))))
      (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
      (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday" (+test-cal--date 3) (+test-cal--date 4))
      (should (+test-cal--sync))
      (should (+test-cal--said (regexp-quote "Calendar: me@example.com not synced: Home: Google Calendar refused it (404)")))
      (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
      (should (string-search "* Holiday" (+test-cal--text "en.greek#holiday@group.v.calendar.google.com"))))))

(ert-deftest calendar-events/sync-never-answered-given-up ()
  "A sync Google never answers: \"syncing already\" for a while, then given
up (`+my/calendar--sync-timeout'): the next one runs, the old one's answers
ignored if they come."
  (+test-cal
    (let ((+test-cal--unanswered t))
      (+my/calendar-sync 'quiet))
    (let ((stuck +my/calendar--sync))
      (should stuck)
      (+my/calendar-sync)
      (should (+test-cal--said "^Calendar: syncing already$"))
      (plist-put stuck :started (time-subtract nil (1+ +my/calendar--sync-timeout)))
      (should (+test-cal--sync))
      (should (+test-cal--said "^Calendar: synced$"))
      (should-not (eq +my/calendar--sync stuck))
      ;; Its answers, late: nothing asked of Google after them.
      (setq +test-cal--fetches nil)
      (dolist (timer timer-list)
        (when (> (timer-until timer nil) 1000)
          (timer-event-handler timer)))
      (should-not +test-cal--fetches)
      (should-not +my/calendar--sync))))

(ert-deftest calendar-events/quiet-says-failures-once ()
  "A quiet sync (the timer's, the calendar opening): nothing said when it
works; a failure said, not again while it's the same; a sync you ask for
says it again."
  (+test-cal
    (let ((+my/calendar-accounts '("me@example.com")))
      (should (+test-cal--sync 'quiet))
      (should (= (+test-messages "^Calendar:") 0))
      (setq +my/calendar--tokens (make-hash-table :test #'equal))
      (let ((+test-cal--token-answer '(nil)))
        (should (+test-cal--sync 'quiet))
        (should (= (+test-messages "not synced") 1))
        (setq +my/calendar--tokens (make-hash-table :test #'equal))
        (should (+test-cal--sync 'quiet))
        (should (= (+test-messages "not synced") 1))
        (should (+test-cal--sync))
        (should (= (+test-messages "not synced") 2))))))

(ert-deftest calendar-events/never-signed-in ()
  "An account never signed in: a quiet sync leaves it out, saying nothing;
one you ask for says so (sign it in)."
  (+test-cal
    (setq +test-cal--keyring (list (car +test-cal--keyring)))
    (should (+test-cal--sync 'quiet))
    (should (= (+test-messages "^Calendar:") 0))
    (should (+my/calendar-calendar "me@example.com"))
    (should (+test-cal--sync))
    (should (+test-cal--said (regexp-quote "Calendar: me@work.example not synced: not signed in: M-x +my/calendar-sign-in")))))

(ert-deftest calendar-events/one-sync-at-a-time ()
  "A sync asked for while one runs: said, not started."
  (+test-cal
    (+my/calendar-sync)
    (+my/calendar-sync)
    (should (+test-cal--said "^Calendar: syncing already$"))
    (should (+test-wait-for (lambda () (null +my/calendar--sync)) 10))
    (should (= (seq-count (lambda (fetch) (string-search "calendarList" (nth 1 fetch))) +test-cal--fetches) 2))))

(ert-deftest calendar-events/no-account ()
  "No Google account (none given, no email's): said, nothing asked."
  (+test-cal
    (let ((+my/calendar-accounts nil))
      (cl-letf (((symbol-function '+my/email-accounts) #'ignore))
        (+my/calendar-sync)
        (should (+test-cal--said "Calendar: no Google account: M-x \\+my/calendar-sign-in"))
        (should-not +my/calendar--sync)
        (should-not +test-cal--fetches)))))

(ert-deftest calendar-events/emails-accounts-read-once-a-sync ()
  "No accounts given: the email's read once for a sync, as it starts, not
again for each calendar Google lists and each request (reading them reads
each account's lieer settings); both accounts synced; after it, read
again."
  (+test-cal
    (let ((+my/calendar-accounts nil)
          (reads 0))
      (cl-letf (((symbol-function '+my/email-accounts)
                 (lambda ()
                   (cl-incf reads)
                   '((:name "home" :address "me@example.com") (:name "work" :address "me@work.example")))))
        (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
        (+test-cal--add "me@work.example" "Standup" (+test-cal--at 1 9 30) (+test-cal--at 1 9 45))
        (should (+test-cal--sync))
        (should (= reads 1))
        (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
        (should (string-search "* Standup" (+test-cal--text "me@work.example")))
        (should (equal (+my/calendar--accounts) '("me@example.com" "me@work.example")))
        (should (= reads 2))))))

(ert-deftest calendar-events/accounts-the-emails ()
  "No accounts given: the email's."
  (let ((+my/calendar-accounts nil))
    (cl-letf (((symbol-function '+my/email-accounts)
               (lambda () '((:name "home" :address "me@example.com") (:name "work" :address "me@work.example")))))
      (should (equal (+my/calendar--accounts) '("me@example.com" "me@work.example"))))))

;; ====== ON A TIMER, IN ORG'S AGENDA ======

(ert-deftest calendar-events/timer ()
  "Synced quietly every `+my/calendar-sync-interval' seconds, from Emacs's
start (not in a batch Emacs, nor as a file's loaded before it); nil: no
timer."
  (should (memq #'+my/calendar-sync-start emacs-startup-hook))
  (unwind-protect
      (progn
        (let ((+my/calendar-sync-interval 600))
          (+my/calendar-sync-start)
          (should (timerp +my/calendar--sync-timer))
          (should (= (timer--repeat-delay +my/calendar--sync-timer) 600))
          (should (eq (timer--function +my/calendar--sync-timer) #'+my/calendar-sync))
          (should (equal (timer--args +my/calendar--sync-timer) '(quiet))))
        (let ((+my/calendar-sync-interval nil))
          (let ((timer +my/calendar--sync-timer))
            (+my/calendar-sync-start)
            (should-not (memq timer timer-list))
            (should-not +my/calendar--sync-timer))))
    (when (timerp +my/calendar--sync-timer) (cancel-timer +my/calendar--sync-timer))))

(ert-deftest calendar-events/in-org-s-agenda ()
  "The calendars' folder in Org's agenda files; each calendar's events in
Org's agenda in its colour, the theme's, in their files' order (not the
order a sync left them in: me@example.com's first)."
  (+test-cal
    (let ((org-agenda-files (list (+test-tmp-file "cal/notes.org"))))
      ;; Not there yet (no sync yet): not in them (Org's agenda would ask).
      (let ((+my/calendar-directory (expand-file-name "not-yet/" dir)))
        (+my/calendar-agenda-files-h)
        (should (equal org-agenda-files (list (+test-tmp-file "cal/notes.org")))))
      (+my/calendar-agenda-files-h)
      (should (equal org-agenda-files (list (+test-tmp-file "cal/notes.org") dir)))
      (+my/calendar-agenda-files-h)
      (should (= (length org-agenda-files) 2)))
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 0 10) (+test-cal--at 0 11))
    (+test-cal--add "me@work.example" "Standup" (+test-cal--at 0 9) (+test-cal--at 0 10))
    (should (+test-cal--sync))
    (should (equal (plist-get (car (+my/calendar-calendars)) :id) "me@example.com"))
    (org-agenda-list nil nil 'day)
    (with-current-buffer org-agenda-buffer-name
      (dolist (expected '(("Dentist" . "#98be65") ("Standup" . "#ECBE7B")))
        (goto-char (point-min))
        (should (search-forward (car expected) nil t))
        (should (member (list :foreground (cdr expected))
                        (ensure-list (get-text-property (match-beginning 0) 'face))))))))

;; ====== THE CALENDAR'S VIEW ======

(ert-deftest calendar-events/view-each-calendar-its-colour ()
  "The calendar: Org's agenda (the calendars' files left out of it) in the
text's colour and each calendar a source of its own, in its colour, the
theme's (not Google's), in the grid and its legend; opened, synced; a
calendar added by that sync drawn there once it's done."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 0 10) (+test-cal--at 0 11))
    (+test-cal--add "family@group.calendar.google.com" "Picnic" (+test-cal--at 0 12) (+test-cal--at 0 14))
    (should (+test-cal--open))
    (with-current-buffer calfw-calendar-buffer-name
      (dolist (expected '(("Dentist" . "#98be65") ("Picnic" . "#c678dd")))
        (goto-char (point-min))
        (should (search-forward (car expected) nil t))
        (should (equal (calfw-source-color (get-text-property (match-beginning 0) 'cfw:source))
                       (cdr expected))))
      (let ((sources (calfw-cp-get-contents-sources (calfw-cp-get-component))))
        (should (equal (mapcar #'calfw-source-name sources)
                       (cons "org-agenda" (mapcar (lambda (calendar) (plist-get calendar :name))
                                                  (+my/calendar-calendars)))))
        (should (equal (mapcar #'calfw-source-color sources)
                       '("#bbc2cf" "#51afef" "#c678dd" "#98be65" "#ECBE7B"))))
      ;; Its legend: each calendar's name after a square in its colour (its
      ;; events' in the grid).
      (dolist (expected '(("Holidays in Greece" . "#51afef") ("Home" . "#c678dd")
                          ("me@example.com" . "#98be65") ("me@work.example" . "#ECBE7B")))
        (goto-char (point-min))
        (should (re-search-forward (concat "■ " (regexp-quote (car expected)) "\\_>") nil t))
        (should (equal (calfw-source-color (get-text-property (match-beginning 0) 'cfw:source))
                       (cdr expected)))
        (should (equal (get-text-property (match-beginning 0) 'face)
                       (list :foreground (calfw-make-fg-color (cdr expected) (cdr expected)))))))))

(ert-deftest calendar-events/colours-the-theme-s-in-order ()
  "The calendars' colours: the theme's ANSI colours, in their files' order
whatever order they're given in, from the first again after the last; the
theme's as they are now (a theme loaded since, its colours)."
  (let* ((calendars (mapcar (lambda (name) (list :name name :file (format "/cal/%s.org" name)))
                            '("h" "g" "f" "e" "d" "c" "b" "a")))
         (+my/calendar-colours '("blue" "magenta" "green" "yellow" "cyan" "red")))
    (should (equal (+my/calendar--colours calendars)
                   '(("/cal/a.org" . "#51afef") ("/cal/b.org" . "#c678dd") ("/cal/c.org" . "#98be65")
                     ("/cal/d.org" . "#ECBE7B") ("/cal/e.org" . "#46D9FF") ("/cal/f.org" . "#ff6c6b")
                     ("/cal/g.org" . "#51afef") ("/cal/h.org" . "#c678dd"))))
    (let ((blue (face-foreground 'ansi-color-blue)))
      (unwind-protect
          (progn
            (set-face-attribute 'ansi-color-blue nil :foreground "#0000ff")
            (should (equal (cdar (+my/calendar--colours calendars)) "#0000ff")))
        (set-face-attribute 'ansi-color-blue nil :foreground blue)))))

(ert-deftest calendar-events/gr-syncs-and-draws ()
  "gr in the calendar: synced (said), drawn again with what changed."
  (+test-cal
    (should (+test-cal--sync))
    (should (+test-cal--open))
    (with-current-buffer calfw-calendar-buffer-name
      (should (eq (lookup-key (evil-get-auxiliary-keymap calfw-calendar-mode-map 'motion) "gr")
                  #'+my/calendar-refresh))
      (should-not (string-search "Lunch" (buffer-string)))
      (+test-cal--add "me@work.example" "Lunch" (+test-cal--at 0 13) (+test-cal--at 0 14))
      (+test-clear-messages)
      (+my/calendar-refresh)
      (should (+test-wait-for (lambda () (null +my/calendar--sync)) 10))
      (should (+test-cal--said "^Calendar: synced$"))
      (should (string-search "Lunch" (buffer-string))))))

(ert-deftest calendar-events/drawn-again-only-when-changed ()
  "The calendar open: a sync that brings nothing new leaves it as drawn
\(drawing it reads Org's agenda files again); gr draws it once, at once;
a sync that brings an event draws it again, the event there; one that
saves a calendar's buffer you changed as it ends, too."
  (+test-cal
    (should (+test-cal--sync))
    (should (+test-cal--open))
    (let ((draws 0)
          (refresh (symbol-function 'calfw-refresh-calendar-buffer)))
      (cl-letf (((symbol-function 'calfw-refresh-calendar-buffer)
                 (lambda (&rest args) (cl-incf draws) (apply refresh args))))
        (should (+test-cal--sync 'quiet))
        (should (= draws 0))
        (with-current-buffer calfw-calendar-buffer-name
          (+my/calendar-refresh))
        (should (+test-wait-for (lambda () (null +my/calendar--sync)) 10))
        (should (= draws 1))
        (+test-cal--add "me@work.example" "Lunch" (+test-cal--at 0 13) (+test-cal--at 0 14))
        (should (+test-cal--sync 'quiet))
        (should (= draws 2))
        (should (string-search "Lunch" (with-current-buffer calfw-calendar-buffer-name (buffer-string))))
        ;; A calendar's buffer you changed, saved as a sync ends (its
        ;; accounts not synced): drawn again.
        (with-current-buffer (find-file-noselect (+test-cal--file "me@work.example"))
          (goto-char (point-max))
          (insert (format "\n* Tea\n<%s 16:00-16:30>\n" (+test-cal--org-date 0))))
        (clrhash +my/calendar--tokens)
        (let ((+test-cal--token-answer '(nil)))
          (should (+test-cal--sync 'quiet)))
        (should (= draws 3))
        (should (string-search "Tea" (with-current-buffer calfw-calendar-buffer-name (buffer-string))))))))

(ert-deftest calendar-events/keys ()
  "In the calendar (its grid, a day's items): c a new event, e changed, x
deleted."
  (dolist (map (list calfw-calendar-mode-map calfw-details-mode-map))
    (let ((motion (evil-get-auxiliary-keymap map 'motion)))
      (should (eq (lookup-key motion "c") #'+my/calendar-new-event))
      (should (eq (lookup-key motion "e") #'+my/calendar-change-event))
      (should (eq (lookup-key motion "x") #'+my/calendar-delete-event)))))

;; ====== A NEW EVENT ======

(ert-deftest calendar-events/new-event ()
  "A new event, from Emacs: in Google Calendar (its title, time, place), in
its calendar's file as Google has it (its id), said; on another account's
calendar, with that account's token."
  (+test-cal
    (should (+test-cal--sync))
    (let ((done (list nil)))
      (+my/calendar-new-event (+my/calendar-calendar "family@group.calendar.google.com")
                              (list :title "Dinner" :start (+test-cal--at 2 20) :end (+test-cal--at 2 21 30)
                                    :where "Home")
                              (lambda (why) (setcar done (or why 'ok))))
      (should (eq (+test-cal--wait done) 'ok)))
    (let ((event (+test-cal--event-titled "family@group.calendar.google.com" "Dinner")))
      (should event)
      (should (equal (alist-get 'location event) "Home"))
      (should (time-equal-p (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'start event)))
                            (+test-cal--at 2 20)))
      (should (time-equal-p (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'end event)))
                            (+test-cal--at 2 21 30)))
      (let ((text (+test-cal--text "family@group.calendar.google.com")))
        (should (string-search (format ":entry-id: %s/family@group.calendar.google.com" (alist-get 'id event)) text))
        (should (string-search (format "<%s 20:00-21:30>" (+test-cal--org-date 2)) text))))
    (should (+test-cal--said (format "Calendar: Dinner added to Home (.* 20:00-21:30)")))
    (should-not (+test-cal--buffers))
    (should (equal (car (car +test-cal--requests)) "POST"))
    ;; The other account's calendar: its token.
    (let ((done (list nil)))
      (+my/calendar-new-event (+my/calendar-calendar "me@work.example")
                              (list :title "Review" :start (+test-cal--at 3 11) :end (+test-cal--at 3 12))
                              (lambda (why) (setcar done (or why 'ok))))
      (should (eq (+test-cal--wait done) 'ok))
      (should (+test-cal--event-titled "me@work.example" "Review"))
      (should (equal (nth 2 (car +test-cal--requests)) "ya29.b")))))

(ert-deftest calendar-events/new-all-day-event ()
  "A new event all day, over days: Google's dates (its last day's next, as
Google counts), Org's range of days."
  (+test-cal
    (should (+test-cal--sync))
    (let ((done (list nil)))
      (+my/calendar-new-event (+my/calendar-calendar "me@example.com")
                              (list :title "Trip" :start (+test-cal--at 5 0) :end (+test-cal--at 7 0) :all-day t)
                              (lambda (why) (setcar done (or why 'ok))))
      (should (eq (+test-cal--wait done) 'ok)))
    (let ((event (+test-cal--event-titled "me@example.com" "Trip")))
      (should (equal (alist-get 'date (alist-get 'start event)) (+test-cal--date 5)))
      (should (equal (alist-get 'date (alist-get 'end event)) (+test-cal--date 8))))
    (should (string-search (format "<%s>--<%s>" (+test-cal--org-date 5) (+test-cal--org-date 7))
                           (+test-cal--text "me@example.com")))))

(ert-deftest calendar-events/new-event-refused ()
  "Google refusing a new event: said why, not in Emacs either."
  (+test-cal
    (should (+test-cal--sync))
    (let ((+test-cal--api-answer (lambda (method &rest _)
                                   (and (equal method "POST") (+test-cal--error 403 "Forbidden"))))
          (done (list nil)))
      (+my/calendar-new-event (+my/calendar-calendar "me@example.com")
                              (list :title "Dinner" :start (+test-cal--at 2 20) :end (+test-cal--at 2 21))
                              (lambda (why) (setcar done (or why 'ok))))
      (should (stringp (+test-cal--wait done))))
    (should (+test-cal--said "Calendar: Dinner not added to me@example.com: Google Calendar refused it (403)"))
    (should-not (string-search "Dinner" (+test-cal--text "me@example.com")))
    (should-not (+test-cal--event-titled "me@example.com" "Dinner"))))

(ert-deftest calendar-events/new-event-read-only-calendar ()
  "A calendar read-only to you: not offered for a new event; given, a user
error."
  (+test-cal
    (should (+test-cal--sync))
    (let (offered)
      (cl-letf (((symbol-function 'completing-read)
                 (lambda (_prompt collection &rest _)
                   (setq offered (mapcar #'car collection))
                   (car offered))))
        (+my/calendar--read-calendar))
      (should (equal (sort offered #'string<)
                     '("Home (me@example.com)" "me@example.com" "me@work.example"))))
    (should-error (+my/calendar-new-event (+my/calendar-calendar "en.greek#holiday@group.v.calendar.google.com")
                                          (list :title "Mine" :start (+test-cal--at 1 9) :end (+test-cal--at 1 10)))
                  :type 'user-error)))

(ert-deftest calendar-events/read-event ()
  "A new event asked: its title, when (a time given: at it; none: all day,
how many days asked), how long (a default offered), where; an event's
change: what it is offered."
  (cl-letf (((symbol-function 'read-string)
             (lambda (prompt &optional initial _history default)
               (pcase prompt
                 ("Title: " "  Dinner ")
                 ((pred (string-prefix-p "How long")) (should (equal default "1:00")) "1:30")
                 ((pred (string-prefix-p "Where")) (should-not initial) "")
                 (_ (error "Asked %s" prompt)))))
            ((symbol-function 'org-read-date)
             (lambda (&rest _) (setq org-time-was-given t) (+test-cal--at 1 19))))
    (let ((event (+my/calendar--read-event nil (+test-cal--at 1 0))))
      (should (equal (plist-get event :title) "Dinner"))
      (should (time-equal-p (plist-get event :start) (+test-cal--at 1 19)))
      (should (time-equal-p (plist-get event :end) (+test-cal--at 1 20 30)))
      (should-not (plist-get event :all-day))
      (should-not (plist-get event :where))))
  (cl-letf (((symbol-function 'read-string)
             (lambda (prompt &optional initial _history _default)
               (pcase prompt
                 ("Title: " (should (equal initial "Trip")) "Trip")
                 ((pred (string-prefix-p "Where")) (should (equal initial "Crete")) "Crete")
                 (_ (error "Asked %s" prompt)))))
            ((symbol-function 'read-number)
             (lambda (_prompt default) (should (= default 2)) 3))
            ((symbol-function 'org-read-date)
             (lambda (_with-time _to-time _from _prompt default-time default-input)
               (should (equal default-input (+test-cal--date 5)))
               (setq org-time-was-given nil)
               default-time)))
    (let ((event (+my/calendar--read-event
                  (list :title "Trip" :start (+test-cal--at 5 0) :end (+test-cal--at 6 0) :all-day t
                        :where "Crete"))))
      (should (plist-get event :all-day))
      (should (time-equal-p (plist-get event :end) (+test-cal--at 7 0)))
      (should (equal (plist-get event :where) "Crete")))))

;; ====== AN EVENT CHANGED ======

(ert-deftest calendar-events/change-event ()
  "An event changed from Emacs (its title, time, place): so in Google
Calendar and its file, said."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11)
                    '((location . "Main St 1")))
    (should (+test-cal--sync))
    (let ((marker (+test-cal--marker "me@example.com" "Dentist"))
          (done (list nil)))
      (should (equal (plist-get (+my/calendar-event-at marker) :where) "Main St 1"))
      (should (time-equal-p (plist-get (+my/calendar-event-at marker) :start) (+test-cal--at 1 10)))
      (+my/calendar-change-event marker
                                 (list :title "Dentist (moved)" :start (+test-cal--at 1 15)
                                       :end (+test-cal--at 1 16) :where nil)
                                 (lambda (why) (setcar done (or why 'ok))))
      (should (eq (+test-cal--wait done) 'ok)))
    (let ((event (+test-cal--event-titled "me@example.com" "Dentist (moved)")))
      (should event)
      (should-not (alist-get 'location event))
      (should (time-equal-p (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'start event)))
                            (+test-cal--at 1 15))))
    (let ((text (+test-cal--text "me@example.com")))
      (should (string-search "* Dentist (moved)" text))
      (should (string-search (format "<%s 15:00-16:00>" (+test-cal--org-date 1)) text))
      (should-not (string-search "Main St" text)))
    (should (equal (car (car +test-cal--requests)) "PATCH"))
    (should (+test-cal--said "Calendar: Dentist (moved) changed (.* 15:00-16:00)"))))

(ert-deftest calendar-events/change-refused-as-it-was ()
  "Google refusing a change: said why, the event as it was in Emacs too."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (should (+test-cal--sync))
    (let* ((before (+test-cal--text "me@example.com"))
           (+test-cal--api-answer (lambda (method &rest _)
                                    (and (equal method "PATCH") (+test-cal--error 500 "Backend Error"))))
           (done (list nil)))
      (+my/calendar-change-event (+test-cal--marker "me@example.com" "Dentist")
                                 (list :title "Moved" :start (+test-cal--at 1 15) :end (+test-cal--at 1 16))
                                 (lambda (why) (setcar done (or why 'ok))))
      (should (stringp (+test-cal--wait done)))
      (should (+test-cal--said "Calendar: Dentist not changed: Google Calendar refused it (500)"))
      (should (equal (+test-cal--text "me@example.com") before))
      (should (+test-cal--event-titled "me@example.com" "Dentist")))))

(ert-deftest calendar-events/change-after-changed-in-google ()
  "An event changed in Google since the last sync, then from Emacs: not
changed (said), as Google has it now."
  (+test-cal
    (let ((id (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))))
      (should (+test-cal--sync))
      (+test-cal--change "me@example.com" id 'summary "Dentist (theirs)")
      (let ((done (list nil)))
        (+my/calendar-change-event (+test-cal--marker "me@example.com" "Dentist")
                                   (list :title "Dentist (mine)" :start (+test-cal--at 1 15) :end (+test-cal--at 1 16))
                                   (lambda (why) (setcar done (or why 'ok))))
        (should (stringp (+test-cal--wait done))))
      (should (+test-cal--said "Calendar: Dentist not changed: it was changed in Google Calendar since"))
      (should (equal (alist-get 'summary (+test-cal--event "me@example.com" id)) "Dentist (theirs)"))
      (should (string-search "* Dentist (theirs)" (+test-cal--text "me@example.com"))))))

(ert-deftest calendar-events/read-only-not-changed ()
  "An event of a calendar read-only to you: a user error, nothing asked of
Google."
  (+test-cal
    (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday" (+test-cal--date 3) (+test-cal--date 4))
    (should (+test-cal--sync))
    (setq +test-cal--requests nil)
    (let ((marker (+test-cal--marker "en.greek#holiday@group.v.calendar.google.com" "Holiday")))
      (should-error (+my/calendar-change-event marker (list :title "Mine" :start (+test-cal--at 3 0)
                                                            :end (+test-cal--at 3 0) :all-day t))
                    :type 'user-error)
      (should-error (+my/calendar-delete-event marker t) :type 'user-error))
    (should-not +test-cal--requests)))

;; ====== AN EVENT DELETED ======

(ert-deftest calendar-events/delete-event-asked-first ()
  "An event deleted from Emacs: asked first (its title, when, calendar);
no: nothing; yes: gone in Google Calendar and in its file, said."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (+test-cal--add "me@example.com" "Gym" (+test-cal--at 2 18) (+test-cal--at 2 19))
    (should (+test-cal--sync))
    (let ((marker (+test-cal--marker "me@example.com" "Dentist"))
          asked)
      (setq +test-cal--requests nil)
      (cl-letf (((symbol-function 'y-or-n-p) (lambda (prompt) (setq asked prompt) nil)))
        (+my/calendar-delete-event marker))
      (should (string-match-p "\\`Delete Dentist (.* 10:00-11:00, me@example.com) in Google Calendar\\? \\'" asked))
      (should-not +test-cal--requests)
      (let ((done (list nil)))
        (cl-letf (((symbol-function 'y-or-n-p) (lambda (_) t)))
          (+my/calendar-delete-event marker nil (lambda (why) (setcar done (or why 'ok)))))
        (should (eq (+test-cal--wait done) 'ok))))
    (should-not (+test-cal--event-titled "me@example.com" "Dentist"))
    (should (equal (car (car +test-cal--requests)) "DELETE"))
    (let ((text (+test-cal--text "me@example.com")))
      (should-not (string-search "Dentist" text))
      (should (string-search "* Gym" text)))
    (should (+test-cal--said "Calendar: Dentist deleted from me@example.com"))))

(ert-deftest calendar-events/delete-refused ()
  "Google refusing a deletion: said why, the event still in Emacs."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (should (+test-cal--sync))
    (let ((+test-cal--api-answer (lambda (method &rest _)
                                   (and (equal method "DELETE") (+test-cal--error 403 "Forbidden"))))
          (done (list nil)))
      (+my/calendar-delete-event (+test-cal--marker "me@example.com" "Dentist") t
                                 (lambda (why) (setcar done (or why 'ok))))
      (should (stringp (+test-cal--wait done))))
    (should (+test-cal--said "Calendar: Dentist not deleted: "))
    (should (string-search "* Dentist" (+test-cal--text "me@example.com")))
    (should (+test-cal--event-titled "me@example.com" "Dentist"))))

;; ====== THE EVENT AT POINT ======

(ert-deftest calendar-events/event-at-point ()
  "The event at point: in the calendar (on its item), in Org's agenda (its
line), in its file (the heading point is in); elsewhere, or not one of
Google Calendar's, a user error."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 0 10) (+test-cal--at 0 11))
    (should (+test-cal--sync))
    (let ((heading (+test-cal--marker "me@example.com" "Dentist")))
      ;; Its file.
      (with-current-buffer (marker-buffer heading)
        (goto-char heading)
        (forward-line 3)
        (should (equal (marker-position (+my/calendar--event-marker)) (marker-position heading))))
      ;; Org's agenda.
      (org-agenda-list nil nil 'day)
      (with-current-buffer org-agenda-buffer-name
        (goto-char (point-min))
        (should (search-forward "Dentist" nil t))
        (should (equal (marker-position (+my/calendar--event-marker)) (marker-position heading))))
      ;; The calendar.
      (should (+test-cal--open))
      (with-current-buffer calfw-calendar-buffer-name
        (goto-char (point-min))
        (should (search-forward "Dentist" nil t))
        (goto-char (match-beginning 0))
        (should (equal (marker-position (+my/calendar--event-marker)) (marker-position heading)))
        (goto-char (point-min))
        (should-error (+my/calendar--event-marker) :type 'user-error)))
    (with-temp-buffer
      (org-mode)
      (insert "* Not an event\n")
      (should-error (+my/calendar--event-marker) :type 'user-error))))
