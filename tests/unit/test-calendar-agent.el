;;; tests/unit/test-calendar-agent.el -*- lexical-binding: t; -*-
;; config/calendar/reading.el, drafts.el, agent.el: the calendar for your
;; agents. cmd/calendar's requests answered by Emacs from the calendars'
;; files (never Google: no request while reading); events added, changed,
;; deleted or answered as drafts, made without a window, their confirm
;; saying what they do and who Google tells, pushed only by the push
;; command (guests invited and invitations answered with sendUpdates=all);
;; the script through emacsclient; what a session is told. Google is the
;; stand-in (tests/helper-calendar.el): no network.

(load (expand-file-name "../helper-calendar" (file-name-directory (or load-file-name buffer-file-name))) nil t)

;; ====== HELPERS ======

(defun +test-cal-agent--request (&rest args)
  "cmd/calendar's request ARGS (strings), answered by
`+my/calendar-agent-request', a push waited for: (STATUS OUT ERR SHOW)."
  (let ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "cal/request-") t))))
    (with-temp-file (expand-file-name "args" dir)
      (set-buffer-multibyte t)
      (dolist (arg args) (insert arg "\0")))
    (with-temp-file (expand-file-name "request" dir)
      (insert default-directory "\n\n"))
    (should (eq (+my/calendar-agent-request dir) t))
    (should (+test-wait-for (lambda () (file-exists-p (expand-file-name "status" dir))) 10))
    (mapcar (lambda (name)
              (let ((file (expand-file-name name dir)))
                (and (file-exists-p file)
                     (with-temp-buffer
                       (let ((coding-system-for-read 'utf-8)) (insert-file-contents file))
                       (buffer-string)))))
            '("status" "out" "err" "show.json"))))

(defun +test-cal-agent--json (text)
  "TEXT, JSON, as alists and lists (false and null nil)."
  (json-parse-string text :object-type 'alist :array-type 'list :null-object nil :false-object nil))

(defun +test-cal-agent--read (&rest args)
  "cmd/calendar's request ARGS, done (status 0): its JSON."
  (pcase-let ((`(,status ,out ,err) (apply #'+test-cal-agent--request args)))
    (should (equal (list status err) '("0" "")))
    (+test-cal-agent--json out)))

(defun +test-cal-agent--titles (json)
  "The titles of JSON's events."
  (mapcar (lambda (event) (alist-get 'title event)) (alist-get 'events json)))

(defun +test-cal-agent--id (title)
  "The id of the event TITLE, as the agent reads it."
  (alist-get 'id (seq-find (lambda (event) (equal (alist-get 'title event) title))
                           (alist-get 'events (+test-cal-agent--read "search" title)))))

(defun +test-cal-agent--google-calls ()
  "How many requests reached Google so far."
  (+ (length +test-cal--fetches) (length +test-cal--requests)))

(defun +test-cal-agent--invitation ()
  "An invitation from ann@example.org to me@example.com, tomorrow 15:00:
its event's id in Google."
  (+test-cal--add "me@example.com" "Review" (+test-cal--at 1 15) (+test-cal--at 1 16)
                  '((organizer . ((email . "ann@example.org")))
                    (attendees . [((email . "ann@example.org") (organizer . t) (responseStatus . "accepted"))
                                  ((email . "me@example.com") (self . t) (responseStatus . "needsAction"))
                                  ((email . "room-1@resource.calendar.google.com") (resource . t)
                                   (responseStatus . "accepted"))]))))

(defun +test-cal-agent--day-of (time)
  "TIME's day, as Org reads a date: 2026-12-20."
  (format-time-string "%F" time))

;; ====== WHO'S INVITED, IN THE COPY ======

(ert-deftest calendar-agent/guests-kept-in-the-copy ()
  "As org-gcal writes an event, its guests too: ORGANIZER, ATTENDEES (each
address and answer, rooms left out), your RESPONSE; none without guests;
brought up to date by the next sync."
  (+test-cal
    (let ((id (+test-cal-agent--invitation)))
      (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
      (should (+test-cal--sync))
      (let ((text (+test-cal--text "me@example.com")))
        (should (string-match-p ":ORGANIZER: +ann@example.org" text))
        (should (string-match-p ":ATTENDEES: +ann@example.org:accepted me@example.com:needsAction$" text))
        (should (string-match-p ":RESPONSE: +needsAction" text))
        (should-not (string-search "room-1" text)))
      (with-temp-buffer
        (insert (+test-cal--text "me@example.com"))
        (org-mode)
        (goto-char (point-min))
        (re-search-forward "^\\* Dentist")
        (should-not (org-entry-get nil "ATTENDEES"))
        (should-not (org-entry-get nil "RESPONSE")))
      ;; You accepted it in Google: so after the next sync.
      (let ((attendees (alist-get 'attendees (+test-cal--event "me@example.com" id))))
        (+test-cal--change "me@example.com" id 'attendees
                           (vconcat (mapcar (lambda (attendee)
                                              (if (alist-get 'self attendee)
                                                  (cons '(responseStatus . "accepted") attendee)
                                                attendee))
                                            attendees))))
      (should (+test-cal--sync))
      (should (string-match-p ":RESPONSE: +accepted" (+test-cal--text "me@example.com"))))))

;; ====== READING ======

(ert-deftest calendar-agent/day-week-range ()
  "A day, a week and a range: their events from the calendars' files, by
start time, each with its id, title, times (with their offset; an all-day
one's dates, its last day its end), place, calendar, account and whether
you can change it; nothing asked of Google."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 0 10) (+test-cal--at 0 11)
                    '((location . "Main St 1")))
    (+test-cal--add "me@work.example" "Standup" (+test-cal--at 0 9 30) (+test-cal--at 0 9 45))
    (+test-cal--add "family@group.calendar.google.com" "Picnic" (+test-cal--at 1 12) (+test-cal--at 1 15))
    (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday"
                    (+test-cal--date 0) (+test-cal--date 2))
    (+test-cal--add "me@example.com" "Far away" (+test-cal--at 20 10) (+test-cal--at 20 11))
    (should (+test-cal--sync))
    (let ((calls (+test-cal-agent--google-calls))
          (today (+test-cal-agent--read "day")))
      (should (equal (+test-cal-agent--titles today) '("Holiday" "Standup" "Dentist")))
      (let ((dentist (nth 2 (alist-get 'events today)))
            (holiday (car (alist-get 'events today))))
        (should (equal (alist-get 'start dentist) (format-time-string "%FT%T%:z" (+test-cal--at 0 10))))
        (should (equal (alist-get 'end dentist) (format-time-string "%FT%T%:z" (+test-cal--at 0 11))))
        (should (equal (alist-get 'where dentist) "Main St 1"))
        (should (equal (alist-get 'calendar dentist) "me@example.com"))
        (should (equal (alist-get 'account dentist) "me@example.com"))
        (should (eq (alist-get 'writable dentist) t))
        (should (string-suffix-p "/me@example.com" (alist-get 'id dentist)))
        (should-not (assq 'description dentist))
        ;; An all-day event: its first and last days, read-only to you.
        (should (equal (alist-get 'start holiday) (+test-cal--date 0)))
        (should (equal (alist-get 'end holiday) (+test-cal--date 1)))
        (should (eq (alist-get 'all_day holiday) t))
        (should-not (alist-get 'writable holiday)))
      ;; The holiday's last day, tomorrow, too.
      (should (equal (+test-cal-agent--titles (+test-cal-agent--read "day" "tomorrow")) '("Holiday" "Picnic")))
      (should (equal (+test-cal-agent--titles (+test-cal-agent--read "day" "+2")) nil))
      ;; A week: tomorrow's, from the calendar's first day of the week.
      (let ((week (+test-cal-agent--read "week" "+1")))
        (should (member "Picnic" (+test-cal-agent--titles week)))
        (should-not (member "Far away" (+test-cal-agent--titles week)))
        (should (= (decoded-time-weekday (decode-time (parse-iso8601-time-string (alist-get 'from week))))
                   calendar-week-start-day))
        (should (equal (substring (alist-get 'from week) 11 19) "00:00:00")))
      (should (equal (+test-cal-agent--titles
                      (+test-cal-agent--read "range" (+test-cal-agent--day-of (+test-cal--at 1 0))
                                             (+test-cal-agent--day-of (+test-cal--at 20 0))))
                     '("Holiday" "Picnic" "Far away")))
      ;; One calendar's.
      (should (equal (+test-cal-agent--titles (+test-cal-agent--read "day" "--calendar" "me@work.example"))
                     '("Standup")))
      ;; Not a word Org reads: refused, rather than read as today.
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "day" "next tuesday")))
        (should (equal status "1"))
        (should (string-search "Not a date" err)))
      ;; Nothing asked of Google.
      (should (= (+test-cal-agent--google-calls) calls)))))

(ert-deftest calendar-agent/search-and-one-event ()
  "A search: the events whose title, place, description or guests have its
text, any case; one event: its description and guests too. An id not
there: said."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11)
                    '((description . "Bring the X-rays.\n\nSecond floor.")))
    (+test-cal-agent--invitation)
    (should (+test-cal--sync))
    (should (equal (+test-cal-agent--titles (+test-cal-agent--read "search" "x-rays")) '("Dentist")))
    (should (equal (+test-cal-agent--titles (+test-cal-agent--read "search" "ann@example")) '("Review")))
    (should (equal (+test-cal-agent--titles (+test-cal-agent--read "search" "nothing like it")) nil))
    (let* ((id (+test-cal-agent--id "Dentist"))
           (event (alist-get 'event (+test-cal-agent--read "event" id))))
      (should (equal (alist-get 'description event) "Bring the X-rays.\n\nSecond floor.")))
    (let ((review (alist-get 'event (+test-cal-agent--read "event" (+test-cal-agent--id "Review")))))
      (should (equal (alist-get 'organizer review) "ann@example.org"))
      (should (equal (alist-get 'your_response review) "needsAction"))
      (should (equal (alist-get 'guests review)
                     '(((email . "ann@example.org") (response . "accepted"))
                       ((email . "me@example.com") (response . "needsAction"))))))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "event" "nope/me@example.com")))
      (should (equal status "1"))
      (should (string-search "No event nope/me@example.com" err)))))

(ert-deftest calendar-agent/free-slots ()
  "The free slots between two times: around what makes you busy (an
all-day event doesn't, nor one marked free, nor one you declined), each
at least --min long, in each day's --hours if given."
  (+test-cal
    (+test-cal--add "me@example.com" "Morning" (+test-cal--at 1 9) (+test-cal--at 1 10))
    (+test-cal--add "me@work.example" "Overlap" (+test-cal--at 1 9 30) (+test-cal--at 1 11))
    (+test-cal--add "me@example.com" "Short gap" (+test-cal--at 1 11 15) (+test-cal--at 1 12))
    (+test-cal--add "me@example.com" "Free time" (+test-cal--at 1 13) (+test-cal--at 1 14)
                    '((transparency . "transparent")))
    (+test-cal--add "me@example.com" "Declined" (+test-cal--at 1 15) (+test-cal--at 1 16)
                    '((attendees . [((email . "me@example.com") (self . t) (responseStatus . "declined"))
                                    ((email . "bob@example.org") (responseStatus . "accepted"))])))
    (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday"
                    (+test-cal--date 1) (+test-cal--date 2))
    (should (+test-cal--sync))
    (let* ((day (+test-cal-agent--day-of (+test-cal--at 1 0)))
           (slots (lambda (&rest more)
                    (mapcar (lambda (slot) (list (substring (alist-get 'start slot) 11 16)
                                                 (substring (alist-get 'end slot) 11 16)
                                                 (alist-get 'minutes slot)))
                            (alist-get 'free (apply #'+test-cal-agent--read "free" (concat day " 08:00")
                                                    (concat day " 18:00") more))))))
      (should (equal (funcall slots) '(("08:00" "09:00" 60) ("12:00" "18:00" 360))))
      (should (equal (funcall slots "--min" "10") '(("08:00" "09:00" 60) ("11:00" "11:15" 15)
                                                   ("12:00" "18:00" 360))))
      (should (equal (funcall slots "--hours" "8:30-12:30") '(("08:30" "09:00" 30) ("12:00" "12:30" 30))))
      (should (equal (funcall slots "--calendar" "me@work.example")
                     '(("08:00" "09:30" 90) ("11:00" "18:00" 420)))))
    ;; Two days, each day's hours.
    (let ((free (alist-get 'free (+test-cal-agent--read "free" (+test-cal-agent--day-of (+test-cal--at 2 0))
                                                        (+test-cal-agent--day-of (+test-cal--at 3 0))
                                                        "--hours" "9:00-17:00"))))
      (should (equal (mapcar (lambda (slot) (alist-get 'minutes slot)) free) '(480 480))))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "free" "today" "+1" "--hours" "18-9")))
      (should (equal status "1"))
      (should (string-search "Not hours of a day" err)))))

(ert-deftest calendar-agent/dates-as-org-reads-them ()
  "A date as Org reads it, today, tomorrow and yesterday too, an ISO time;
a time after it given or not; anything else refused."
  (let ((today (format-time-string "%F")))
    (dolist (case `(("today" ,today nil) ("tomorrow" ,(format-time-string "%F" (time-add nil 86400)) nil)
                    ("2026-12-20" "2026-12-20" nil) ("2026-12-20 13:00" "2026-12-20 13:00" t)
                    ("2026-12-20 2pm" "2026-12-20 14:00" t) ("tomorrow 9:30" ,(format-time-string "%F 09:30" (time-add nil 86400)) t)
                    ("2026-12-20T13:00:00+02:00" ,(format-time-string "%F %H:%M" (parse-iso8601-time-string "2026-12-20T13:00:00+02:00")) t)))
      (ert-info ((car case))
        (pcase-let ((`(,time . ,given) (+my/calendar-read-when (car case))))
          (should (equal (format-time-string (if (nth 2 case) "%F %H:%M" "%F") time) (nth 1 case)))
          (should (eq given (nth 2 case)))
          (unless given (should (equal (format-time-string "%T" time) "00:00:00")))))))
  (should (equal (format-time-string "%a" (car (+my/calendar-read-when "fri"))) "Fri"))
  (dolist (wrong '("next tuesday" "someday" "" "13h"))
    (ert-info (wrong) (should-error (+my/calendar-read-when wrong) :type 'user-error))))

(ert-deftest calendar-agent/when-it-was-synced ()
  "The JSON says when the copy was last synced, and each account whose
last sync failed, why."
  (+test-cal
    (should (+test-cal--sync))
    (let ((json (+test-cal-agent--read "calendars")))
      (should (string-prefix-p (format-time-string "%F") (alist-get 'synced json)))
      (should-not (alist-get 'not_synced json))
      (should (equal (mapcar (lambda (calendar) (alist-get 'name calendar)) (alist-get 'calendars json))
                     '("Holidays in Greece" "Home" "me@example.com" "me@work.example")))
      (should (equal (alist-get 'access (cadr (alist-get 'calendars json))) "writer")))
    (setq +test-cal--list-answer (+test-cal--error 401 "Invalid Credentials"))
    (should (+test-cal--sync))
    (should (string-search "Invalid Credentials"
                           (alist-get 'me@example.com (alist-get 'not_synced (+test-cal-agent--read "day")))))))

;; ====== DRAFTS ======

(ert-deftest calendar-agent/new-event-a-draft-then-pushed ()
  "new: a draft, made without a window, nothing sent to Google; its JSON:
the event, the confirm (on the ask canvas: its calendar, title, when and
how long, where, who's invited, its description; Create, Discard, Edit in
Emacs naming the draft), as text too; --show: that confirm for the canvas.
push: created in Google as the draft says, its guests invited
\(sendUpdates=all), the draft closed."
  (+test-cal
    (should (+test-cal--sync))
    (delete-other-windows)
    (switch-to-buffer (get-buffer-create "notes"))
    (let* ((calls (+test-cal-agent--google-calls))
           (day (+test-cal-agent--day-of (+test-cal--at 2 0)))
           (reply (+test-cal-agent--request
                   "new" "--title" "Lunch with Ann" "--start" (concat day " 13:00") "--duration" "1:30"
                   "--where" "Cafe \"Nikis\"" "--description" "Talk about the trip.\n\nBring the map."
                   "--invite" "ann@example.org" "--calendar" "me@example.com" "--show"))
           (json (+test-cal-agent--json (nth 1 reply)))
           (name (alist-get 'draft json))
           (confirm (alist-get 'confirm json)))
      (should (equal (car reply) "0"))
      (should (string-prefix-p "*calendar draft: Lunch with Ann" name))
      (should (get-buffer name))
      (should-not (get-buffer-window name t))
      (should (eq (window-buffer) (get-buffer "notes")))
      (should (= (+test-cal-agent--google-calls) calls))
      (should-not (+test-cal--event-titled "me@example.com" "Lunch with Ann"))
      (should (equal (alist-get 'action json) "create"))
      (should (equal (alist-get 'people_told json) '("ann@example.org")))
      (should (equal (alist-get 'title (alist-get 'event json)) "Lunch with Ann"))
      ;; The confirm.
      (should (equal (alist-get 'type confirm) "confirm"))
      (should (equal (alist-get 'canvas confirm) "ask"))
      (should (string-search "invite ann@example.org" (alist-get 'question confirm)))
      (let ((when-text (+my/calendar--when-text (list :start (+test-cal--at 2 13) :end (+test-cal--at 2 14 30)))))
        (should (equal (alist-get 'details confirm)
                       (list "Calendar: me@example.com" "Title: Lunch with Ann"
                             (format "When: %s (1:30)" when-text) "Where: Cafe \"Nikis\""
                             "Invited: ann@example.org" "Talk about the trip." "Bring the map."))))
      (should (equal (alist-get 'proceed confirm) "Create"))
      (should (equal (alist-get 'cancel confirm) "Discard"))
      (should (string-search name (alist-get 'prompt (car (alist-get 'actions confirm)))))
      (should (equal (+test-cal-agent--json (nth 3 reply)) confirm))
      (should (string-prefix-p "Create Lunch with Ann and invite" (alist-get 'text json)))
      ;; Pushed.
      (pcase-let ((`(,status ,out ,err) (+test-cal-agent--request "push" name)))
        (should (equal (list status err) '("0" "")))
        (should (string-search "created Lunch with Ann" out))
        (should (string-search "ann@example.org invited" out)))
      (let ((event (+test-cal--event-titled "me@example.com" "Lunch with Ann")))
        (should event)
        (should (equal (alist-get 'location event) "Cafe \"Nikis\""))
        (should (equal (alist-get 'description event) "Talk about the trip.\n\nBring the map."))
        (should (equal (append (alist-get 'attendees event) nil) '(((email . "ann@example.org")))))
        (should (equal (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'start event)))
                       (+test-cal--at 2 13)))
        (should (equal (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'end event)))
                       (+test-cal--at 2 14 30))))
      (let ((patch (seq-find (lambda (call) (equal (car call) "PATCH")) +test-cal--api-calls)))
        (should (string-search "sendUpdates=all" (nth 1 patch))))
      (should-not (get-buffer name))
      (should (string-match-p ":ATTENDEES: +ann@example.org:needsAction" (+test-cal--text "me@example.com")))
      (should-not (+test-cal--buffers))
      ;; Pushed again: no draft.
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "push" name)))
        (should (equal status "1"))
        (should (string-search "no draft" err))))))

(ert-deftest calendar-agent/new-event-defaults-and-all-day ()
  "No calendar named: your first account's own; no end: the default
length; a date alone: all day (--days); without guests nothing but
org-gcal's push. A read-only calendar refused."
  (+test-cal
    (should (+test-cal--sync))
    (let* ((day (+test-cal-agent--day-of (+test-cal--at 3 0)))
           (json (+test-cal-agent--json
                  (nth 1 (+test-cal-agent--request "new" "--title" "Call" "--start" (concat day " 10:00")))))
           (event (alist-get 'event json)))
      (should (equal (alist-get 'calendar_id event) "me@example.com"))
      (should (equal (alist-get 'end event) (format-time-string "%FT%T%:z" (+test-cal--at 3 11))))
      (should (equal (alist-get 'question (alist-get 'confirm json)) "Create Call in Google Calendar?"))
      (should (equal (car (+test-cal-agent--request "push" (alist-get 'draft json))) "0"))
      (should (+test-cal--event-titled "me@example.com" "Call"))
      (should-not +test-cal--api-calls))
    (let* ((json (+test-cal-agent--json
                  (nth 1 (+test-cal-agent--request "new" "--title" "Trip" "--start"
                                                   (+test-cal-agent--day-of (+test-cal--at 4 0)) "--days" "3"
                                                   "--calendar" "Home"))))
           (event (alist-get 'event json)))
      (should (eq (alist-get 'all_day event) t))
      (should (equal (alist-get 'end event) (+test-cal--date 6)))
      (should (member "When: " (mapcar (lambda (line) (substring line 0 6)) (alist-get 'details (alist-get 'confirm json)))))
      (should (seq-find (lambda (line) (string-suffix-p "(3 days)" line)) (alist-get 'details (alist-get 'confirm json))))
      (should (equal (car (+test-cal-agent--request "push" (alist-get 'draft json))) "0"))
      (let ((trip (+test-cal--event-titled "family@group.calendar.google.com" "Trip")))
        (should (equal (alist-get 'date (alist-get 'start trip)) (+test-cal--date 4)))
        (should (equal (alist-get 'date (alist-get 'end trip)) (+test-cal--date 7)))))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "new" "--title" "X" "--start" "+1 10:00"
                                                              "--calendar" "Holidays in Greece")))
      (should (equal status "1"))
      (should (string-search "No calendar Holidays in Greece you can add to" err)))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "new" "--start" "+1 10:00")))
      (should (equal status "1"))
      (should (string-search "--title" err)))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "new" "--title" "X" "--start" "+1 10:00"
                                                              "--end" "9:00")))
      (should (equal status "1"))
      (should (string-search "ends before it starts" err)))))

(ert-deftest calendar-agent/discard-open-and-edit ()
  "discard: the draft closed, nothing pushed. open: shown, for you to
change it (Edit in Emacs); pushed then as you left it."
  (+test-cal
    (should (+test-cal--sync))
    (let ((name (alist-get 'draft (+test-cal-agent--read "new" "--title" "Gym" "--start" "+2 18:00"))))
      (should (equal (+test-cal-agent--request "discard" name) '("0" "discarded\n" "" nil)))
      (should-not (get-buffer name))
      (should-not (+test-cal--event-titled "me@example.com" "Gym")))
    (let ((name (alist-get 'draft (+test-cal-agent--read "new" "--title" "Gym" "--start" "+2 18:00"))))
      (should (equal (car (+test-cal-agent--request "open" name)) "0"))
      (should (get-buffer-window name))
      (with-current-buffer name
        (should (derived-mode-p '+my/calendar-draft-mode))
        (goto-char (point-min))
        (should (re-search-forward "^Title: Gym$"))
        (replace-match "Title: Gym with Bob")
        (should (re-search-forward "^Where: $"))
        (replace-match "Where: The park")
        (goto-char (point-max))
        (insert "Bring water.\n"))
      ;; The confirm, from the draft as it is now.
      (should (seq-contains-p (alist-get 'details (alist-get 'confirm (+my/calendar--draft-json name)))
                              "Where: The park"))
      (should (equal (car (+test-cal-agent--request "push" name)) "0"))
      (let ((event (+test-cal--event-titled "me@example.com" "Gym with Bob")))
        (should (equal (alist-get 'location event) "The park"))
        (should (equal (alist-get 'description event) "Bring water."))))))

(ert-deftest calendar-agent/change-before-and-after ()
  "change: a draft of the event as it would be; its confirm says each field
before and after, who's invited or no longer (Google tells them); push:
changed in Google (its description too), guests changed (sendUpdates=all),
the copy so."
  (+test-cal
    (let ((google (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11)
                                  '((location . "Main St 1") (description . "Old note.")
                                    (attendees . [((email . "bob@example.org") (responseStatus . "accepted"))])))))
      (should (+test-cal--sync))
      (let* ((id (+test-cal-agent--id "Dentist"))
             (json (+test-cal-agent--read "change" id "--start" "+2 12:00" "--where" "Main St 9"
                                          "--description" "New note." "--invite" "carol@example.org"
                                          "--uninvite" "bob@example.org"))
             (confirm (alist-get 'confirm json))
             (details (alist-get 'details confirm)))
        (should (equal (alist-get 'action json) "change"))
        (should (equal (alist-get 'where (alist-get 'before json)) "Main St 1"))
        (should (equal (alist-get 'where (alist-get 'event json)) "Main St 9"))
        (should (string-search "Google tells carol@example.org, bob@example.org" (alist-get 'question confirm)))
        (should (member "Title: Dentist" details))
        (should (member "Where: Main St 1 → Main St 9" details))
        (should (seq-find (lambda (line) (and (string-prefix-p "When: " line) (string-search "(1:00) → " line)))
                          details))
        (should (member "Invited: carol@example.org" details))
        (should (member "No longer invited: bob@example.org" details))
        (should (member "Description, changed:" details))
        (should (member "New note." details))
        (should (equal (alist-get 'proceed confirm) "Change"))
        ;; Nothing pushed yet.
        (should (equal (alist-get 'location (+test-cal--event "me@example.com" google)) "Main St 1"))
        (pcase-let ((`(,status ,out ,err) (+test-cal-agent--request "push" (alist-get 'draft json))))
          (should (equal (list status err) '("0" "")))
          (should (string-search "changed Dentist" out)))
        (let ((event (+test-cal--event "me@example.com" google)))
          (should (equal (alist-get 'location event) "Main St 9"))
          (should (equal (alist-get 'description event) "New note."))
          (should (equal (parse-iso8601-time-string (alist-get 'dateTime (alist-get 'start event)))
                         (+test-cal--at 2 12)))
          (should (equal (mapcar (lambda (guest) (alist-get 'email guest)) (alist-get 'attendees event))
                         '("carol@example.org"))))
        (should (string-search "sendUpdates=all" (nth 1 (car +test-cal--api-calls))))
        (let ((now (alist-get 'event (+test-cal-agent--read "event" id))))
          (should (equal (alist-get 'where now) "Main St 9"))
          (should (equal (alist-get 'description now) "New note."))
          (should (equal (mapcar (lambda (guest) (alist-get 'email guest)) (alist-get 'guests now))
                         '("carol@example.org"))))))))

(ert-deftest calendar-agent/change-refused-draft-kept ()
  "Google refusing a change: said, the draft kept (to try again or
discard), the event as it was; a read-only calendar's event: refused as
a draft."
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
    (+test-cal--add "en.greek#holiday@group.v.calendar.google.com" "Holiday" (+test-cal--date 1) (+test-cal--date 2))
    (should (+test-cal--sync))
    (let ((name (alist-get 'draft (+test-cal-agent--read "change" (+test-cal-agent--id "Dentist")
                                                         "--title" "Dentist (moved)"))))
      (setq +test-cal--api-answer (lambda (method _calendar _id)
                                    (and (equal method "PATCH") (+test-cal--error 403 "Forbidden"))))
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "push" name)))
        (should (equal status "1"))
        (should (string-search "Dentist not changed" err)))
      (should (get-buffer name))
      (should (+test-cal--event-titled "me@example.com" "Dentist"))
      (should (string-search "* Dentist\n" (+test-cal--text "me@example.com")))
      (should (equal (car (+test-cal-agent--request "discard" name)) "0")))
    (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "change" (+test-cal-agent--id "Holiday")
                                                              "--title" "Mine")))
      (should (equal status "1"))
      (should (string-search "read-only" err)))))

(ert-deftest calendar-agent/delete ()
  "delete: a draft saying what goes; push: deleted in Google, gone from the
copy."
  (+test-cal
    (let ((google (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))))
      (should (+test-cal--sync))
      (let* ((json (+test-cal-agent--read "delete" (+test-cal-agent--id "Dentist")))
             (confirm (alist-get 'confirm json)))
        (should (equal (alist-get 'question confirm) "Delete Dentist from Google Calendar?"))
        (should (member "Title: Dentist" (alist-get 'details confirm)))
        (should (equal (alist-get 'proceed confirm) "Delete"))
        (should-not (equal (alist-get 'status (+test-cal--event "me@example.com" google)) "cancelled"))
        (pcase-let ((`(,status ,out) (+test-cal-agent--request "push" (alist-get 'draft json))))
          (should (equal status "0"))
          (should (string-search "deleted Dentist" out))))
      (should (equal (alist-get 'status (+test-cal--event "me@example.com" google)) "cancelled"))
      (should-not (string-search "Dentist" (+test-cal--text "me@example.com")))
      (should-not (+test-cal-agent--titles (+test-cal-agent--read "search" "Dentist"))))))

(ert-deftest calendar-agent/answer-an-invitation ()
  "answer: a draft naming who's told (its organiser); push: your answer in
Google (sendUpdates=all), the others' left as they were, the copy so. An
event that isn't an invitation to you: nothing to answer."
  (+test-cal
    (let ((google (+test-cal-agent--invitation)))
      (+test-cal--add "me@example.com" "Dentist" (+test-cal--at 1 10) (+test-cal--at 1 11))
      (should (+test-cal--sync))
      (let* ((id (+test-cal-agent--id "Review"))
             (json (+test-cal-agent--read "answer" id "accept"))
             (confirm (alist-get 'confirm json)))
        (should (equal (alist-get 'answer json) "accepted"))
        (should (equal (alist-get 'question confirm) "Answer accepted to Review? ann@example.org is told."))
        (should (member "Organiser: ann@example.org" (alist-get 'details confirm)))
        (should (equal (alist-get 'proceed confirm) "Accept"))
        (should (equal (alist-get 'people_told json) '("ann@example.org")))
        (should-not +test-cal--api-calls)
        (pcase-let ((`(,status ,out ,err) (+test-cal-agent--request "push" (alist-get 'draft json))))
          (should (equal (list status err) '("0" "")))
          (should (string-search "answered accepted to Review; ann@example.org told" out)))
        (let ((attendees (append (alist-get 'attendees (+test-cal--event "me@example.com" google)) nil)))
          (should (equal (mapcar (lambda (a) (cons (alist-get 'email a) (alist-get 'responseStatus a))) attendees)
                         '(("ann@example.org" . "accepted") ("me@example.com" . "accepted")
                           ("room-1@resource.calendar.google.com" . "accepted")))))
        (let ((patch (car +test-cal--api-calls)))
          (should (equal (car patch) "PATCH"))
          (should (string-search "sendUpdates=all" (nth 1 patch))))
        (should (equal (alist-get 'your_response (alist-get 'event (+test-cal-agent--read "event" id)))
                       "accepted")))
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "answer" (+test-cal-agent--id "Dentist") "no")))
        (should (equal status "1"))
        (should (string-search "an invitation to you: nothing to answer" err)))
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "answer" (+test-cal-agent--id "Review") "perhaps")))
        (should (equal status "1"))
        (should (string-search "Not an answer" err))))))

(ert-deftest calendar-agent/guests-not-invited-said ()
  "An event created, its guests not invited (Google refused): said (exit
1), the event there, the draft closed (pushing again would add it twice)."
  (+test-cal
    (should (+test-cal--sync))
    (let ((name (alist-get 'draft (+test-cal-agent--read "new" "--title" "Party" "--start" "+3 20:00"
                                                         "--invite" "ann@example.org"))))
      (setq +test-cal--api-answer (lambda (method _calendar _id)
                                    (and (equal method "PATCH") (+test-cal--error 403 "Forbidden"))))
      (pcase-let ((`(,status ,_ ,err) (+test-cal-agent--request "push" name)))
        (should (equal status "1"))
        (should (string-search "created Party" err))
        (should (string-search "its guests weren't invited: Google Calendar refused it (403: Forbidden)" err)))
      (should (+test-cal--event-titled "me@example.com" "Party"))
      (should-not (get-buffer name)))))

(ert-deftest calendar-agent/wrong-uses ()
  "A wrong use (an unknown command or option, missing arguments): exit
status 2, how it's used said."
  (+test-cal
    (should (+test-cal--sync))
    (dolist (args '(("frob") ("day" "--frob") ("range" "today") ("event") ("new" "--title")
                    ("delete" "--invite" "a@b.c" "x") ()))
      (ert-info ((format "%S" args))
        (pcase-let ((`(,status ,_ ,err) (apply #'+test-cal-agent--request args)))
          (should (equal status "2"))
          (should-not (string-empty-p err)))))))

;; ====== THE SCRIPT ======

(ert-deftest calendar-agent/cmd-calendar-through-emacsclient ()
  "cmd/calendar, the script: its request through emacsclient to an Emacs
server (this test's), JSON on stdout, why not on stderr, the exit status;
its arguments as they are (spaces, quotes); a wrong use, 2; no Emacs, 3."
  (skip-unless (executable-find "emacsclient"))
  (require 'server)
  (+test-cal
    (+test-cal--add "me@example.com" "Dentist \"Smile\"" (+test-cal--at 0 10) (+test-cal--at 0 11))
    (should (+test-cal--sync))
    (let* ((server-name (format "doom-test-cal-%d" (emacs-pid)))
           (socket (expand-file-name server-name (or server-socket-dir (temporary-file-directory))))
           (script (expand-file-name "cmd/calendar" +test-root))
           (use-socket socket))
      (server-start)
      (unwind-protect
          (cl-flet ((run (&rest args)
                      (let* ((out (generate-new-buffer " *cmd out*"))
                             (err (generate-new-buffer " *cmd err*"))
                             (process-environment (cons (concat "EMACS_SOCKET_NAME=" use-socket) process-environment))
                             (errors (make-pipe-process :name "cmd-calendar-errors" :buffer err :noquery t
                                                        :sentinel #'ignore))
                             (process (make-process :name "cmd-calendar" :buffer out :command (cons script args)
                                                    :stderr errors :connection-type 'pipe :noquery t
                                                    :sentinel #'ignore)))
                        (+test-wait-for (lambda () (not (process-live-p process))) 30)
                        (while (accept-process-output errors 0.05))
                        (prog1 (list (process-exit-status process)
                                     (with-current-buffer out (buffer-string))
                                     (with-current-buffer err (buffer-string)))
                          (kill-buffer out) (kill-buffer err)))))
            (pcase-let ((`(,status ,out ,err) (run "search" "dentist \"smile\"")))
              (should (equal (list status err) '(0 "")))
              (should (equal (+test-cal-agent--titles (+test-cal-agent--json out)) '("Dentist \"Smile\""))))
            (should (= (car (run "frob")) 2))
            (should (= (car (run "day" "--frob")) 2))
            (pcase-let ((`(,status ,_ ,err) (run "event" "nope")))
              (should (= status 1))
              (should (string-search "No event nope" err)))
            (setq use-socket "/nonexistent/socket")
            (should (= (car (run "day")) 3)))
        (server-force-delete)))))

;; ====== WHAT A SESSION IS TOLD ======

(ert-deftest calendar-agent/what-a-session-is-told ()
  "With calendars synced: that the calendar is there (how many calendars
and accounts, not which), cmd/calendar and the skill, drafts pushed only
once approved; none synced: nothing."
  (+test-cal
    (should-not (+my/calendar-agent-context))
    (should (+test-cal--sync))
    (let ((told (+my/calendar-agent-context)))
      (should (string-search "4 calendars of 2 Google accounts" told))
      (should (string-search "cmd/calendar" told))
      (should (string-search "skills/calendar/SKILL.md" told))
      (should (string-search "never push it before the user approves that draft" told))
      (should-not (string-search "me@example.com" told))
      (should-not (string-search "Home" told))))
  (should (memq #'+my/calendar-agent-context +my/agent-shell-context-functions)))
