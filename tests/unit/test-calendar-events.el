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

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it

(+test-load "config/emacs" "config/tiling")

;; Doom's calendar module, calfw loaded (as tests/unit/test-calendar.el),
;; before this config's calendar, as Doom loads them: its keys in calfw's
;; maps first, this config's after.
(load (expand-file-name "lib/ui.el" doom-core-dir) nil t)
(load (seq-find #'file-exists-p
                (mapcar (lambda (dir) (expand-file-name dir +test-doom-emacs-dir))
                        '("sources/doom+/modules/editor/evil/autoload/evil.el"
                          "modules/editor/evil/autoload/evil.el")))
      nil t)
(load (seq-find #'file-exists-p
                (mapcar (lambda (dir) (expand-file-name dir +test-doom-emacs-dir))
                        '("sources/doom+/modules/app/calendar/autoload.el"
                          "modules/app/calendar/autoload.el")))
      nil t)
(let ((noninteractive nil))
  (+test-load-module :app 'calendar)
  (+test-load "config/calendar")
  (require 'calfw)
  (require 'calfw-org))
(set-face-attribute 'default nil :foreground "#bbc2cf" :background "#282c34")

(require 'org)
(require 'org-agenda)
(require 'org-gcal)
(require 'url-parse)

;; Its times in a zone that isn't UTC: org-gcal turns Google's into Org's.
(set-time-zone-rule "Europe/Athens")

;; ====== GOOGLE, A STAND-IN ======

(defconst +test-cal--host "calendar.google.com")

(defvar +test-cal--version 0
  "The last change's number on the stand-in's calendars (never reset: each
event's id unique in the run, as org-gcal finds events by id).")

(defvar +test-cal--events nil
  "Each calendar's events in Google: (CALENDAR-ID . EVENTS), each an alist
as Google's JSON, with its change's number (version).")

(defvar +test-cal--lists nil
  "Each account's calendars, as Google lists them: (ADDRESS . ITEMS).")

(defvar +test-cal--keyring nil
  "The stand-in keyring: (((HOST . USER)) . SECRET).")

(defvar +test-cal--fetches nil
  "The requests to the token endpoint and the calendar list, the latest
first: (METHOD URL AUTHORIZATION).")

(defvar +test-cal--requests nil
  "org-gcal's requests, the latest first: (METHOD URL TOKEN).")

(defvar +test-cal--token-answer nil
  "The token endpoint's answer instead: (STATUS . JSON), STATUS nil for not
reached; or nil.")

(defvar +test-cal--list-answer nil
  "The calendar list's answer instead: (STATUS . JSON), or nil.")

(defvar +test-cal--unanswered nil
  "Non-nil: the token endpoint and the calendar list never answer.")

(defvar +test-cal--api-answer nil
  "A function (METHOD CALENDAR EVENT-ID) answering org-gcal instead:
\(STATUS . JSON), or nil to answer as Google.")

(defun +test-cal--lists ()
  "The accounts' calendars: me@example.com's own, Family (writer, named
Home by you), one hidden in Google Calendar, Greece's holidays (reader);
me@work.example's own, the holidays too."
  `(("me@example.com"
     ((id . "me@example.com") (summary . "me@example.com") (backgroundColor . "#9fe1e7")
      (accessRole . "owner") (selected . t) (primary . t))
     ((id . "family@group.calendar.google.com") (summary . "Family") (summaryOverride . "Home")
      (backgroundColor . "#f83a22") (accessRole . "writer") (selected . t))
     ((id . "hidden@group.calendar.google.com") (summary . "Hidden") (backgroundColor . "#000000")
      (accessRole . "owner") (selected . :json-false))
     ((id . "en.greek#holiday@group.v.calendar.google.com") (summary . "Holidays in Greece")
      (backgroundColor . "#16a765") (accessRole . "reader") (selected . t)))
    ("me@work.example"
     ((id . "me@work.example") (summary . "me@work.example") (backgroundColor . "#4986e7")
      (accessRole . "owner") (selected . t) (primary . t))
     ((id . "en.greek#holiday@group.v.calendar.google.com") (summary . "Holidays in Greece")
      (backgroundColor . "#16a765") (accessRole . "reader") (selected . t)))))

(defun +test-cal--account-of-token (token)
  "The account whose access TOKEN it is (ya29.a: me@example.com's)."
  (pcase token
    ("ya29.a" "me@example.com")
    ("ya29.b" "me@work.example")))

(defun +test-cal--http (answer)
  "A buffer with ANSWER, an HTTP response (STATUS . JSON), as url.el leaves
it; STATUS nil: empty (not reached)."
  (let ((buffer (generate-new-buffer " *http*")))
    (when (car answer)
      (with-current-buffer buffer
        (insert (format "HTTP/1.1 %d Status\nContent-Type: application/json\n\n%s"
                        (car answer) (or (cdr answer) "")))))
    buffer))

(defun +test-cal--query (string)
  "STRING's query (a form's body): an alist of strings."
  (mapcar (lambda (pair) (cons (car pair) (cadr pair)))
          (url-parse-query-string (or string ""))))

(defun +test-cal--token (params)
  "Google's token endpoint answering PARAMS: a refresh token's account's
access token (1//a: ya29.a)."
  (or +test-cal--token-answer
      (pcase (alist-get "refresh_token" params nil nil #'equal)
        ("1//a" '(200 . "{\"access_token\":\"ya29.a\",\"expires_in\":3599,\"token_type\":\"Bearer\"}"))
        ("1//b" '(200 . "{\"access_token\":\"ya29.b\",\"expires_in\":3599,\"token_type\":\"Bearer\"}"))
        (_ '(400 . "{\"error\":\"invalid_grant\",\"error_description\":\"Bad Request\"}")))))

(defun +test-cal--calendar-list (authorization)
  "Google's calendar list for the account AUTHORIZATION's token is."
  (or +test-cal--list-answer
      (let ((account (+test-cal--account-of-token (string-remove-prefix "Bearer " (or authorization "")))))
        (if account
            (cons 200 (json-encode `((items . ,(vconcat (cdr (assoc account +test-cal--lists)))))))
          '(401 . "{\"error\":{\"code\":401,\"message\":\"Invalid Credentials\"}}")))))

(defun +test-cal--url-retrieve (url callback &optional cbargs &rest _)
  "url.el's `url-retrieve', Google answering a moment later."
  (let ((authorization (cdr (assoc "Authorization" url-request-extra-headers)))
        (data url-request-data))
    (push (list url-request-method url authorization) +test-cal--fetches)
    (let ((answer (cond ((string-prefix-p "https://oauth2.googleapis.com/token" url)
                         (+test-cal--token (+test-cal--query data)))
                        ((string-search "/users/me/calendarList" url)
                         (+test-cal--calendar-list authorization))
                        (t '(404 . "{}")))))
      (run-at-time (if +test-cal--unanswered 3600 0) nil
                   (lambda ()
                     (with-current-buffer (+test-cal--http answer)
                       (apply callback (if (car answer) nil '(:error (error connection-failed "refused")))
                              cbargs))))
      (generate-new-buffer " *url*"))))

;; Its Calendar API, as org-gcal asks it (`request-deferred').

(defun +test-cal--calendar-events (calendar)
  "CALENDAR's events in Google."
  (cdr (assoc calendar +test-cal--events)))

(defun +test-cal--event (calendar id)
  "CALENDAR's event ID in Google, or nil."
  (seq-find (lambda (event) (equal (alist-get 'id event) id)) (+test-cal--calendar-events calendar)))

(defun +test-cal--event-titled (calendar summary)
  "CALENDAR's event titled SUMMARY in Google (not cancelled), or nil."
  (seq-find (lambda (event) (and (equal (alist-get 'summary event) summary)
                                 (not (equal (alist-get 'status event) "cancelled"))))
            (+test-cal--calendar-events calendar)))

(defun +test-cal--time (object)
  "An event's start or end OBJECT as Google keeps it: a date, or a time in
the calendar's zone (here: Emacs's), as Google answers."
  (let ((date-time (alist-get 'dateTime object))
        (date (alist-get 'date object)))
    (if (stringp date-time)
        `((dateTime . ,(format-time-string "%FT%T%:z" (parse-iso8601-time-string date-time))))
      `((date . ,date)))))

(defun +test-cal--put (calendar event)
  "EVENT kept on CALENDAR in Google, in place of the one with its id: EVENT."
  (let ((events (seq-remove (lambda (old) (equal (alist-get 'id old) (alist-get 'id event)))
                            (+test-cal--calendar-events calendar))))
    (setf (alist-get calendar +test-cal--events nil nil #'equal) (append events (list event)))
    event))

(defun +test-cal--changed (calendar event)
  "EVENT kept on CALENDAR with a new change's number, its ETag too: EVENT."
  (cl-incf +test-cal--version)
  (setf (alist-get 'version event) +test-cal--version
        (alist-get 'etag event) (format "\"%d\"" +test-cal--version))
  (+test-cal--put calendar event))

(defun +test-cal--change (calendar id &rest fields)
  "Change CALENDAR's event ID in Google: FIELDS (a plist of its keys and
values, a time an Emacs time), a change of its own."
  (let ((event (copy-tree (+test-cal--event calendar id))))
    (while fields
      (let ((value (cadr fields)))
        (setf (alist-get (car fields) event)
              (if (and (memq (car fields) '(start end)) (not (stringp value)))
                  `((dateTime . ,(format-time-string "%FT%T%:z" value)))
                value)))
      (setq fields (cddr fields)))
    (+test-cal--changed calendar event)))

(defun +test-cal--add (calendar summary start end &rest fields)
  "An event in Google: on CALENDAR, SUMMARY, from START to END (Emacs times;
strings: dates), FIELDS (an alist) more. Its id."
  (let ((time (lambda (time) (if (stringp time) `((date . ,time))
                               `((dateTime . ,(format-time-string "%FT%T%:z" time)))))))
    (alist-get 'id (+test-cal--changed
                    calendar
                    (copy-tree (append `((id . ,(format "ev%d" (1+ +test-cal--version)))
                                         (status . "confirmed")
                                         (summary . ,summary)
                                         (start . ,(funcall time start))
                                         (end . ,(funcall time end)))
                                       (car fields)))))))

(defun +test-cal--public (event)
  "EVENT as Google answers it: without its change's number."
  (seq-remove (lambda (field) (eq (car field) 'version)) event))

(defun +test-cal--json (alist)
  "ALIST (Google's JSON) as org-gcal reads it (`org-gcal--json-read')."
  (let ((json-object-type 'plist) (json-array-type 'vector))
    (json-read-from-string (json-encode alist))))

(defun +test-cal--error (status message)
  "Google's error answer: STATUS, MESSAGE."
  (cons status (json-encode `((error (code . ,status) (message . ,message))))))

(defun +test-cal--api (method calendar event-id token params data if-match)
  "Google Calendar's API answering METHOD on CALENDAR's events (EVENT-ID's)
with TOKEN, PARAMS, DATA (JSON) and IF-MATCH: (STATUS . JSON-ALIST)."
  (let ((account (+test-cal--account-of-token token))
        (event (and event-id (+test-cal--event calendar event-id))))
    (cond ((null account) (+test-cal--error 401 "Invalid Credentials"))
          ((not (seq-find (lambda (item) (equal (alist-get 'id item) calendar))
                          (cdr (assoc account +test-cal--lists))))
           (+test-cal--error 404 "Not Found"))
          ((and (null event-id) (equal method "GET"))
           (let* ((since (alist-get "syncToken" params nil nil #'equal))
                  (since (and since (string-to-number since))))
             (cons 200 `((items . ,(vconcat
                                    (mapcar #'+test-cal--public
                                            (seq-filter (lambda (event)
                                                          (if since
                                                              (> (alist-get 'version event) since)
                                                            (not (equal (alist-get 'status event) "cancelled"))))
                                                        (+test-cal--calendar-events calendar)))))
                         (nextSyncToken . ,(number-to-string +test-cal--version))))))
          ((equal method "POST")
           (let* ((body (json-parse-string data :object-type 'alist :null-object nil))
                  (fields (seq-keep (lambda (field)
                                      (pcase (car field)
                                        ((or 'start 'end) (cons (car field) (+test-cal--time (cdr field))))
                                        (_ (and (cdr field) field))))
                                    body))
                  (id (+test-cal--add calendar (alist-get 'summary fields) "2000-01-01" "2000-01-02"))
                  (event (copy-tree (+test-cal--event calendar id))))
             (dolist (field fields) (setf (alist-get (car field) event) (cdr field)))
             (cons 200 (+test-cal--public (+test-cal--put calendar event)))))
          ((null event) (+test-cal--error 404 "Not Found"))
          ((and if-match (not (equal if-match (alist-get 'etag event))))
           (+test-cal--error 412 "Precondition Failed"))
          ((equal method "GET") (cons 200 (+test-cal--public event)))
          ((equal method "PATCH")
           (let ((event (copy-tree event)))
             (dolist (field (json-parse-string data :object-type 'alist :null-object nil))
               (pcase (car field)
                 ((or 'start 'end) (setf (alist-get (car field) event) (+test-cal--time (cdr field))))
                 (_ (if (cdr field)
                        (setf (alist-get (car field) event) (cdr field))
                      (setf (alist-get (car field) event nil 'remove) nil)))))
             (cons 200 (+test-cal--public (+test-cal--changed calendar event)))))
          ((equal method "DELETE")
           (+test-cal--change calendar event-id 'status "cancelled")
           (cons 204 nil)))))

(defun +test-cal--request-deferred (url &rest args)
  "request's `request-deferred', as org-gcal calls it: Google's Calendar
API answering a moment later."
  (let* ((method (or (plist-get args :type) "GET"))
         (headers (plist-get args :headers))
         (token (string-remove-prefix "Bearer " (or (cdr (assoc "Authorization" headers)) "")))
         (path (split-string (string-remove-prefix "https://www.googleapis.com/calendar/v3/calendars/" url) "/"))
         (calendar (url-unhex-string (nth 0 path)))
         (event-id (and (nth 2 path) (url-unhex-string (nth 2 path))))
         (answer (or (and +test-cal--api-answer (funcall +test-cal--api-answer method calendar event-id))
                     (+test-cal--api method calendar event-id token (plist-get args :params)
                                     (plist-get args :data) (cdr (assoc "If-Match" headers))))))
    (push (list method url token) +test-cal--requests)
    (deferred:next
     (lambda (_)
       (let ((status (car answer)))
         (make-request-response
          :status-code status
          :data (and (consp (cdr answer)) (+test-cal--json (cdr answer)))
          :error-thrown (and (or (null status) (>= status 400)) (list 'error 'http status))))))))

;; ====== THE STAND-INS IN PLACE ======

(defun +test-cal--client-file ()
  "The client's file (a Desktop app's JSON), in the temp folder."
  (let ((file (+test-tmp-file "cal/client_secret.json")))
    (with-temp-file file
      (insert (json-serialize
               '((installed . ((client_id . "1234-abc.apps.googleusercontent.com")
                               (client_secret . "GOCSPX-the-client-secret")
                               (token_uri . "https://oauth2.googleapis.com/token")))))))
    file))

(defun +test-cal--buffers ()
  "The buffers visiting the test's calendars' files."
  (seq-filter (lambda (buffer)
                (let ((file (buffer-file-name buffer)))
                  (and file (string-prefix-p (expand-file-name "cal/" +test-tmp) file))))
              (buffer-list)))

(defmacro +test-cal (&rest body)
  "BODY with Google a stand-in: two accounts signed in (their refresh
tokens in the keyring), their calendars listed, none of their events yet;
the calendars' folder a new one, Org's agenda it; nothing synced yet."
  (declare (indent 0))
  `(let* ((+test-cal--events nil)
          (+test-cal--lists (copy-tree (+test-cal--lists)))
          (+test-cal--keyring '(((,+test-cal--host . "me@example.com") . "1//a")
                                ((,+test-cal--host . "me@work.example") . "1//b")))
          (+test-cal--fetches nil)
          (+test-cal--requests nil)
          (+test-cal--token-answer nil)
          (+test-cal--list-answer nil)
          (+test-cal--unanswered nil)
          (+test-cal--api-answer nil)
          (dir (file-name-as-directory (make-temp-file (+test-tmp-file "cal/run-") t)))
          (+my/calendar-client-secret (+test-cal--client-file))
          (+my/calendar-accounts '("me@example.com" "me@work.example"))
          (+my/calendar-directory dir)
          (+my/calendar--calendars nil)
          (+my/calendar--tokens (make-hash-table :test #'equal))
          (+my/calendar--failures (make-hash-table :test #'equal))
          (+my/calendar--sync nil)
          (+my/calendar--last-calendar nil)
          (org-gcal--sync-tokens nil)
          (org-gcal--sync-lock nil)
          (org-agenda-files (list dir)))
     (cl-letf (((symbol-function '+my/keyring-get)
                (cl-function (lambda (&key host user port)
                               (should-not port)
                               (cdr (assoc (cons host user) +test-cal--keyring)))))
               ((symbol-function '+my/keyring-save)
                (cl-function (lambda (&key host user port secret)
                               (should-not port)
                               (setf (alist-get (cons host user) +test-cal--keyring nil nil #'equal) secret)
                               t)))
               ((symbol-function 'url-retrieve) #'+test-cal--url-retrieve)
               ((symbol-function 'url-retrieve-synchronously)
                (lambda (&rest _) (error "Emacs held: url-retrieve-synchronously")))
               ((symbol-function 'request-deferred) #'+test-cal--request-deferred))
       (+test-clear-messages)
       (unwind-protect
           (progn ,@body)
         (dolist (buffer (+test-cal--buffers))
           (with-current-buffer buffer (set-buffer-modified-p nil))
           (kill-buffer buffer))
         (when (get-buffer "*Org Agenda*") (kill-buffer "*Org Agenda*"))
         (dolist (buffer (buffer-list))
           (when (string-match-p "\\`\\*cfw[:-]" (buffer-name buffer))
             (kill-buffer buffer)))))))

;; ====== HELPERS ======

(defun +test-cal--at (days hour &optional minute)
  "DAYS from today, at HOUR:MINUTE: an Emacs time."
  (let ((now (decode-time)))
    (encode-time (list 0 (or minute 0) hour (+ (decoded-time-day now) days)
                       (decoded-time-month now) (decoded-time-year now) nil -1 nil))))

(defun +test-cal--date (days)
  "DAYS from today: a date, as Google writes it."
  (format-time-string "%F" (+test-cal--at days 12)))

(defun +test-cal--org-date (days)
  "DAYS from today, as Org writes it: 2026-12-19 Sat."
  (let ((system-time-locale "C"))
    (format-time-string "%Y-%m-%d %a" (+test-cal--at days 12))))

(defun +test-cal--open ()
  "The calendar opened in the one window of a frame 240 columns wide (a
day's cell wide enough for its items), then synced: non-nil once it is."
  (set-frame-size (selected-frame) 240 60)
  (delete-other-windows)
  (switch-to-buffer (get-buffer-create "notes"))
  (+my/calendar-open-calendar)
  (+test-wait-for (lambda () (null +my/calendar--sync)) 10))

(defun +test-cal--sync (&optional quiet)
  "Sync (QUIET), then wait for it to end: non-nil if it did."
  (+my/calendar-sync quiet)
  (+test-wait-for (lambda () (null +my/calendar--sync)) 10))

(defun +test-cal--wait (cell)
  "Wait for CELL (a cons) to be set by a push's callback: its car."
  (+test-wait-for (lambda () (car cell)) 10)
  (car cell))

(defun +test-cal--file (id)
  "Calendar ID's file."
  (plist-get (+my/calendar-calendar id) :file))

(defun +test-cal--text (id)
  "Calendar ID's file, its text."
  (with-temp-buffer
    (insert-file-contents (+test-cal--file id))
    (buffer-string)))

(defun +test-cal--marker (id title)
  "The heading of calendar ID's event TITLE in its file: a marker."
  (with-current-buffer (find-file-noselect (+test-cal--file id))
    (save-excursion
      (goto-char (point-min))
      (should (re-search-forward (format "^\\* %s$" (regexp-quote title)) nil t))
      (beginning-of-line)
      (point-marker))))

(defun +test-cal--said (regexp)
  "Wait until *Messages* has REGEXP: non-nil if it did."
  (+test-wait-for (lambda () (> (+test-messages regexp) 0)) 5))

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
second sync, its tokens still fresh, asks for none."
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
    (should (+test-cal--sync))
    (should-not (seq-find (lambda (fetch) (string-prefix-p "https://oauth2.googleapis.com/token" (nth 1 fetch)))
                          +test-cal--fetches))))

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
Org's agenda in its colour."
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
    (org-agenda-list nil nil 'day)
    (with-current-buffer org-agenda-buffer-name
      (dolist (expected '(("Dentist" . "#9fe1e7") ("Standup" . "#4986e7")))
        (goto-char (point-min))
        (should (search-forward (car expected) nil t))
        (should (member (list :foreground (cdr expected))
                        (ensure-list (get-text-property (match-beginning 0) 'face))))))))

;; ====== THE CALENDAR'S VIEW ======

(ert-deftest calendar-events/view-each-calendar-its-colour ()
  "The calendar: Org's agenda (the calendars' files left out of it) and
each calendar a source of its own, in its colour; opened, synced; a
calendar added by that sync drawn there once it's done."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 0 10) (+test-cal--at 0 11))
    (+test-cal--add "family@group.calendar.google.com" "Picnic" (+test-cal--at 0 12) (+test-cal--at 0 14))
    (should (+test-cal--open))
    (with-current-buffer calfw-calendar-buffer-name
      (dolist (expected '(("Dentist" . "#9fe1e7") ("Picnic" . "#f83a22")))
        (goto-char (point-min))
        (should (search-forward (car expected) nil t))
        (should (equal (calfw-source-color (get-text-property (match-beginning 0) 'cfw:source))
                       (cdr expected))))
      (should (equal (mapcar #'calfw-source-name (calfw-cp-get-contents-sources (calfw-cp-get-component)))
                     (cons "org-agenda" (mapcar (lambda (calendar) (plist-get calendar :name))
                                                (+my/calendar-calendars))))))))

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
