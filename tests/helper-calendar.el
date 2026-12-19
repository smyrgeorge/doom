;;; tests/helper-calendar.el -*- lexical-binding: t; -*-
;; A stand-in Google Calendar for the calendar's tests
;; (tests/unit/test-calendar-events.el, test-calendar-agent.el): no network,
;; no account. Doom's calendar module and this config's calendar loaded, as
;; Doom loads them; org-gcal the real one. Google answering: its token
;; endpoint and calendar list (`url-retrieve', answering later, as Google
;; would), its Calendar API (org-gcal's `request-deferred', and
;; `url-retrieve' too: the guests and answers config/calendar/drafts.el asks
;; for), keeping events in memory; two accounts signed in (the keyring a
;; stand-in too). `+test-cal' runs a test's body with it; helpers after it.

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

;; doom-one's ANSI colours (the calendars'), as the theme sets them: a batch
;; Emacs has Emacs's own (blue2...).
(require 'ansi-color)
(dolist (colour '(("red" . "#ff6c6b") ("green" . "#98be65") ("yellow" . "#ECBE7B")
                  ("blue" . "#51afef") ("magenta" . "#c678dd") ("cyan" . "#46D9FF")))
  (set-face-attribute (intern (concat "ansi-color-" (car colour))) nil :foreground (cdr colour)))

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

(defvar +test-cal--api-calls nil
  "The Calendar API's requests through `url-retrieve' (the guests and
answers config/calendar/drafts.el asks for), the latest first: (METHOD URL
BODY), BODY its JSON as an alist, or nil.")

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
                        ((string-prefix-p "https://www.googleapis.com/calendar/v3/calendars/" url)
                         (+test-cal--api-by-url url-request-method url authorization data))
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

(defun +test-cal--api-by-url (method url authorization data)
  "Google's Calendar API answering METHOD on URL (`url-retrieve''s), with
the token AUTHORIZATION has and DATA (JSON, UTF-8): (STATUS . JSON-TEXT)."
  (let* ((path-and-query (url-path-and-query (url-generic-parse-url url)))
         (path (split-string (string-remove-prefix "/calendar/v3/calendars/" (car path-and-query)) "/"))
         (calendar (url-unhex-string (nth 0 path)))
         (event-id (and (nth 2 path) (url-unhex-string (nth 2 path))))
         (body (and data (decode-coding-string data 'utf-8)))
         (answer (or (and +test-cal--api-answer (funcall +test-cal--api-answer method calendar event-id))
                     (+test-cal--api method calendar event-id
                                     (string-remove-prefix "Bearer " (or authorization ""))
                                     (+test-cal--query (cdr path-and-query)) body nil))))
    (push (list method url (and body (json-parse-string body :object-type 'alist :null-object nil)))
          +test-cal--api-calls)
    (cons (car answer) (if (consp (cdr answer)) (json-encode (cdr answer)) (cdr answer)))))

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
          (+test-cal--api-calls nil)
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
