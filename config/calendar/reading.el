;;; $DOOMDIR/config/calendar/reading.el -*- lexical-binding: t; -*-
;; Your calendar as your agents read it (see FOR YOUR AGENTS in
;; config/calendar.el): from the copy org-gcal keeps (each calendar's Org
;; file), never from Google; its events in JSON, a date as Org reads it,
;; the free slots between two times. Loaded from config/calendar.el.

(defvar parse-time-weekdays)
(defvar parse-time-months)
(declare-function parse-iso8601-time-string "parse-time")
(defvar org-gcal-entry-id-property)
(defvar org-gcal-drawer-name)
(defvar org-gcal-after-update-entry-functions)
(defvar org-outline-regexp-bol)
(defvar +my/calendar--failures)
(declare-function org-read-date "org")
(declare-function org-back-to-heading "org")
(declare-function org-entry-get "org")
(declare-function org-entry-put "org")
(declare-function org-entry-delete "org")
(declare-function org-get-heading "org")
(declare-function org-duration-to-minutes "org-duration")
(declare-function outline-next-heading "outline")
(declare-function +my/calendar--require "events")
(declare-function +my/calendar--timestamp-at "events")
(declare-function +my/calendar--times "events")
(declare-function +my/calendar--calendar-label "events")
(declare-function +my/calendar-calendars "sync")
(declare-function +my/calendar-calendar "sync")
(declare-function +my/calendar-writable-p "sync")
(declare-function +my/calendar--accounts "sync")

;; ====== WHO'S INVITED, IN THE COPY ======
;; org-gcal keeps an event's title, time, place and description, not who's
;; invited: as it writes each event, its guests written too, as properties
;; (none without guests): ORGANIZER (an address), ATTENDEES (each
;; ADDRESS:ANSWER, Google's: needsAction, accepted, declined, tentative) and
;; RESPONSE (yours, when you're one of them). Rooms left out.

(defun +my/calendar--people-h (_calendar-id event &rest _)
  "The event at point's guests, as Google sent it (EVENT, as org-gcal reads
it), in its properties (see above)."
  (condition-case nil
      (let* ((attendees (seq-remove (lambda (attendee) (eq (plist-get attendee :resource) t))
                                    (append (plist-get event :attendees) nil)))
             (self (seq-find (lambda (attendee) (eq (plist-get attendee :self) t)) attendees))
             (answer (lambda (attendee) (or (plist-get attendee :responseStatus) "needsAction"))))
        (if (null attendees)
            (dolist (property '("ORGANIZER" "ATTENDEES" "RESPONSE"))
              (org-entry-delete nil property))
          (if-let* ((organizer (plist-get (plist-get event :organizer) :email)))
              (org-entry-put nil "ORGANIZER" organizer)
            (org-entry-delete nil "ORGANIZER"))
          (org-entry-put nil "ATTENDEES"
                         (mapconcat (lambda (attendee)
                                      (format "%s:%s" (plist-get attendee :email) (funcall answer attendee)))
                                    attendees " "))
          (if self
              (org-entry-put nil "RESPONSE" (funcall answer self))
            (org-entry-delete nil "RESPONSE"))))
    (error nil)))

(with-eval-after-load 'org-gcal
  (add-hook 'org-gcal-after-update-entry-functions #'+my/calendar--people-h))

(defun +my/calendar--attendees (text)
  "The ATTENDEES property's TEXT: ((ADDRESS . ANSWER)...)."
  (mapcar (lambda (word)
            (if (string-match "\\`\\(.+\\):\\([A-Za-z]+\\)\\'" word)
                (cons (match-string 1 word) (match-string 2 word))
              (cons word "needsAction")))
          (split-string (or text "") "[ \t]+" t)))

;; ====== AN EVENT, AS THE AGENT READS IT ======
;; From each calendar's file (its buffer's text if it's open), never from
;; Google: a plist (:id :title :start :end :all-day :where :description
;; :organizer :attendees :response :free :recurring :calendar), :id
;; org-gcal's (EVENT-ID/CALENDAR-ID), :calendar its calendar's plist.

(defun +my/calendar--description ()
  "The event at point's description: what its drawer has after its time,
or nil."
  (save-excursion
    (org-back-to-heading t)
    (let ((limit (save-excursion (outline-next-heading) (point))))
      (when (re-search-forward (format "^[ \t]*:%s:[ \t]*\n" (regexp-quote org-gcal-drawer-name)) limit t)
        (let ((begin (point)))
          (when (re-search-forward "^[ \t]*:END:[ \t]*$" limit t)
            (let* ((text (buffer-substring-no-properties begin (match-beginning 0)))
                   (text (replace-regexp-in-string "\\`[ \t]*<[0-9]\\{4\\}-[^\n]*\n?" "" text))
                   (text (string-trim (replace-regexp-in-string "^✱" "*" text))))
              (unless (string-empty-p text) text))))))))

(defun +my/calendar--entry (calendar)
  "The event whose heading point is on, of CALENDAR, as the agent reads it
\(see above); nil if it isn't one of Google's, or has no time."
  (when-let* ((id (org-entry-get nil org-gcal-entry-id-property))
              (bounds (+my/calendar--timestamp-at)))
    (pcase-let ((`(,start ,end ,all-day)
                 (+my/calendar--times (buffer-substring-no-properties (car bounds) (cdr bounds)))))
      (list :id id :title (org-get-heading t t t t)
            :start start :end end :all-day all-day
            :where (org-entry-get nil "LOCATION")
            :description (+my/calendar--description)
            :organizer (org-entry-get nil "ORGANIZER")
            :attendees (+my/calendar--attendees (org-entry-get nil "ATTENDEES"))
            :response (org-entry-get nil "RESPONSE")
            :free (equal (org-entry-get nil "TRANSPARENCY") "transparent")
            :recurring (and (org-entry-get nil "recurrence") t)
            :calendar calendar))))

(defun +my/calendar--file-events (calendar)
  "CALENDAR's events, as its file has them (its buffer's text if open)."
  (let ((file (plist-get calendar :file))
        (read (lambda ()
                (save-excursion
                  (save-restriction
                    (widen)
                    (goto-char (point-min))
                    (let (events)
                      (while (re-search-forward org-outline-regexp-bol nil t)
                        (when-let* ((event (ignore-errors (+my/calendar--entry calendar))))
                          (push event events))
                        (end-of-line))
                      (nreverse events)))))))
    (cond ((null file) nil)
          ((find-buffer-visiting file)
           (with-current-buffer (find-buffer-visiting file) (funcall read)))
          ((file-readable-p file)
           (with-temp-buffer
             (insert-file-contents file)
             ;; Org, without its hooks (yours): only read.
             (delay-mode-hooks (org-mode))
             (funcall read))))))

(defun +my/calendar--day-start (time &optional days)
  "The start of TIME's day (DAYS after it): an Emacs time."
  (let ((day (decode-time time)))
    (encode-time (list 0 0 0 (+ (decoded-time-day day) (or days 0))
                       (decoded-time-month day) (decoded-time-year day) nil -1 nil))))

(defun +my/calendar--event-end (event)
  "When EVENT ends: an all-day one's last day's end."
  (if (plist-get event :all-day)
      (+my/calendar--day-start (plist-get event :end) 1)
    (plist-get event :end)))

(defun +my/calendar--during-p (event from to)
  "Non-nil if EVENT is (in part) between FROM and TO (Emacs times; nil:
no limit)."
  (let ((start (plist-get event :start))
        (end (+my/calendar--event-end event)))
    (and (or (null to) (time-less-p start to))
         (or (null from) (time-less-p from end)
             (and (time-equal-p start end) (not (time-less-p start from)))))))

(defun +my/calendar-agent-events (&optional from to calendars)
  "The events between FROM and TO (Emacs times; nil: no limit) of
CALENDARS (plists; nil: all synced), from their files, by start time."
  (+my/calendar--require)
  (sort (seq-filter (lambda (event) (+my/calendar--during-p event from to))
                    (mapcan #'+my/calendar--file-events (or calendars (+my/calendar-calendars))))
        (lambda (a b) (time-less-p (plist-get a :start) (plist-get b :start)))))

(defun +my/calendar-agent-event (id)
  "The event whose id is ID (org-gcal's), or a user error."
  (or (seq-find (lambda (event) (equal (plist-get event :id) id)) (+my/calendar-agent-events))
      (user-error "No event %s in the calendar (synced in Emacs: if it's new, it's there after the next sync)" id)))

(defun +my/calendar--matches-p (event text)
  "Non-nil if EVENT's title, place, description or guests have TEXT, any
case."
  (let ((case-fold-search t)
        (pattern (regexp-quote text)))
    (seq-some (lambda (field) (and (stringp field) (string-match-p pattern field)))
              (append (list (plist-get event :title) (plist-get event :where)
                            (plist-get event :description) (plist-get event :organizer))
                      (mapcar #'car (plist-get event :attendees))))))

;; ====== IN JSON ======

(defun +my/calendar--json-time (time all-day)
  "TIME for the agent: ALL-DAY a date (2026-12-20), else with its offset
\(2026-12-20T10:00:00+02:00)."
  (format-time-string (if all-day "%F" "%FT%T%:z") time))

(defun +my/calendar--json-calendar (calendar)
  "CALENDAR for the agent: an alist."
  `((id . ,(plist-get calendar :id))
    (name . ,(plist-get calendar :name))
    (account . ,(plist-get calendar :account))
    (access . ,(or (plist-get calendar :access) "reader"))
    (writable . ,(if (+my/calendar-writable-p calendar) t :false))))

(defun +my/calendar--json-event (event &optional full)
  "EVENT for the agent: an alist, nothing empty; FULL: its description too.
An all-day event's start and end are its first and last days."
  (let ((calendar (plist-get event :calendar))
        (all-day (plist-get event :all-day)))
    (seq-filter
     #'cdr
     `((id . ,(plist-get event :id))
       (title . ,(plist-get event :title))
       (start . ,(+my/calendar--json-time (plist-get event :start) all-day))
       (end . ,(+my/calendar--json-time (plist-get event :end) all-day))
       (all_day . ,(if all-day t :false))
       (where . ,(plist-get event :where))
       (calendar . ,(plist-get calendar :name))
       (calendar_id . ,(plist-get calendar :id))
       (account . ,(plist-get calendar :account))
       (writable . ,(if (+my/calendar-writable-p calendar) t :false))
       (organizer . ,(plist-get event :organizer))
       (guests . ,(and (plist-get event :attendees)
                       (vconcat (mapcar (lambda (guest)
                                          (seq-filter #'cdr `((email . ,(car guest)) (response . ,(cdr guest)))))
                                        (plist-get event :attendees)))))
       (your_response . ,(plist-get event :response))
       (free . ,(and (plist-get event :free) t))
       (recurring . ,(and (plist-get event :recurring) t))
       (description . ,(and full (plist-get event :description)))))))

(defvar +my/calendar--last-synced nil
  "When the last sync ended in this Emacs, or nil.")

(defun +my/calendar--synced-h ()
  "A sync ended: noted, for the agent (`+my/calendar-after-sync-hook')."
  (setq +my/calendar--last-synced (current-time)))

(add-hook '+my/calendar-after-sync-hook #'+my/calendar--synced-h)

(defun +my/calendar--json-synced ()
  "When the copy was last synced (the last sync's end in this Emacs, else
its files' last change), and each account's last failure: an alist."
  (let* ((files (delq nil (mapcar (lambda (calendar) (plist-get calendar :file)) (+my/calendar-calendars))))
         (changed (car (sort (delq nil (mapcar (lambda (file) (file-attribute-modification-time
                                                               (file-attributes file)))
                                               files))
                             (lambda (a b) (time-less-p b a)))))
         (synced (or +my/calendar--last-synced changed))
         failures)
    (when (bound-and-true-p +my/calendar--failures)
      (maphash (lambda (account why) (push (cons (intern account) why) failures)) +my/calendar--failures))
    `((synced . ,(if synced (format-time-string "%FT%T%:z" synced) :null))
      ,@(and failures `((not_synced . ,failures))))))

(defun +my/calendar--json (alist)
  "ALIST as JSON (a line), with when the copy was synced after it."
  (concat (json-serialize (append alist (+my/calendar--json-synced))) "\n"))

;; ====== WHEN ======
;; As Org reads a date (`org-read-date'): 2026-12-20, 12-20, dec 24, fri,
;; +1, +2w, .; today, tomorrow and yesterday too (Org's taken as today), an
;; ISO time (2026-12-20T10:00:00+02:00, as the agent reads them); a time
;; after it, 14:30 or 2pm. Anything else refused, rather than read as today.

(defconst +my/calendar--when-words '(("today" . ".") ("tomorrow" . "+1") ("yesterday" . "-1"))
  "Words read as Org's dates.")

(defun +my/calendar--when-word-p (word)
  "Non-nil if WORD is one Org reads in a date (see WHEN above)."
  (require 'parse-time)
  (or (string-match-p (rx bos (or "."
                                  (seq (= 4 digit) "-" (** 1 2 digit) "-" (** 1 2 digit))
                                  (seq (** 1 2 digit) "-" (** 1 2 digit))
                                  (seq (any "+-") (? (any "+-")) (* digit) (? (any "hdwmy")))
                                  (seq (** 1 2 digit) ":" (= 2 digit))
                                  (seq (** 1 2 digit) (? ":" (= 2 digit)) (or "am" "pm"))
                                  (** 1 4 digit))
                              eos)
                      word)
      (assoc word parse-time-weekdays)
      (assoc word parse-time-months)))

(defun +my/calendar--time-word-p (word)
  "Non-nil if WORD is a time of day (14:30, 2pm)."
  (string-match-p "\\`[0-9]\\{1,2\\}\\(?::[0-9]\\{2\\}\\)?\\(?:[ap]m\\)?\\'" word))

(defun +my/calendar-read-when (text)
  "TEXT, a date and maybe a time (see WHEN above): (TIME . TIME-GIVEN), a
date's TIME its day's start. A user error if it isn't one."
  (require 'org)
  (let ((text (string-trim (or text ""))))
    (if (string-match-p "\\`[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}T[0-9]" text)
        (cons (or (ignore-errors (parse-iso8601-time-string text))
                  (user-error "Not a time: %S" text))
              t)
      (let ((words (mapcar (lambda (word) (or (cdr (assoc word +my/calendar--when-words)) word))
                           (split-string (downcase text) "[ \t]+" t))))
        (unless (and words (seq-every-p #'+my/calendar--when-word-p words))
          (user-error "Not a date: %S (2026-12-20, fri, +1, tomorrow; a time after it: 14:30)" text))
        (let ((time (org-read-date t t (string-join words " ")))
              (time-given (seq-some (lambda (word) (and (string-match-p "[0-9]" word)
                                                        (string-match-p ":\\|[ap]m\\'" word)))
                                    words)))
          (cons (if time-given time (+my/calendar--day-start time)) (and time-given t)))))))

(defun +my/calendar--read-end (text start all-day)
  "TEXT, when an event from START ends: a time alone that day (15:00);
ALL-DAY, its last day."
  (let ((words (split-string (string-trim (or text "")) "[ \t]+" t)))
    (if (and (not all-day) words (null (cdr words)) (+my/calendar--time-word-p (car words)))
        (let ((at (car (+my/calendar-read-when (concat (format-time-string "%F " start) (car words))))))
          at)
      (pcase-let ((`(,time . ,time-given) (+my/calendar-read-when text)))
        (cond ((and all-day time-given)
               (user-error "An all-day event ends on a day, without a time: %S" text))
              ((and (not all-day) (not time-given))
               (user-error "It starts at a time, so it ends at one: %S (or a length: --duration)" text))
              (t time))))))

(defun +my/calendar--minutes (text)
  "TEXT, a length (1:30, 45min, 2h), in minutes; a user error if it isn't."
  (require 'org-duration)
  (let ((minutes (condition-case nil (org-duration-to-minutes (string-trim (or text "")))
                   (error nil))))
    (unless (and minutes (> minutes 0))
      (user-error "Not a length: %S (1:30, 45min, 2h)" text))
    (round minutes)))

;; ====== FREE SLOTS ======

(defun +my/calendar--busy (events)
  "When EVENTS make you busy: (START . END) floats, merged, by start. An
all-day event doesn't, nor one marked free, nor one you declined."
  (let ((busy (sort (delq nil (mapcar (lambda (event)
                                        (unless (or (plist-get event :all-day) (plist-get event :free)
                                                    (equal (plist-get event :response) "declined"))
                                          (cons (float-time (plist-get event :start))
                                                (float-time (plist-get event :end)))))
                                      events))
                    (lambda (a b) (< (car a) (car b)))))
        merged)
    (dolist (span busy)
      (if (and merged (<= (car span) (cdar merged)))
          (setcdr (car merged) (max (cdar merged) (cdr span)))
        (push (cons (car span) (cdr span)) merged)))
    (nreverse merged)))

(defun +my/calendar--windows (from to hours)
  "Where free time is looked for between FROM and TO (floats): all of it,
or each day's HOURS ((START . END) minutes from midnight) in it."
  (if (null hours)
      (list (cons from to))
    (let ((day (+my/calendar--day-start (seconds-to-time from)))
          windows)
      (while (< (float-time day) to)
        ;; A day's hours by its clock (summer time too).
        (let* ((decoded (decode-time day))
               (at (lambda (minutes)
                     (float-time (encode-time (list 0 (% minutes 60) (/ minutes 60) (decoded-time-day decoded)
                                                    (decoded-time-month decoded) (decoded-time-year decoded)
                                                    nil -1 nil)))))
               (start (max from (funcall at (car hours))))
               (end (min to (funcall at (cdr hours)))))
          (when (< start end) (push (cons start end) windows)))
        (setq day (+my/calendar--day-start day 1)))
      (nreverse windows))))

(defun +my/calendar-agent-free (from to &optional minutes hours calendars)
  "The free slots between FROM and TO (Emacs times), each at least MINUTES
long (default 30), in each day's HOURS only if given ((START . END),
minutes from midnight), CALENDARS' events (plists; nil: all) making you
busy (see `+my/calendar--busy'): ((START . END)...), Emacs times."
  (let ((busy (+my/calendar--busy (+my/calendar-agent-events from to calendars)))
        (least (* 60 (or minutes 30)))
        slots)
    (dolist (window (+my/calendar--windows (float-time from) (float-time to) hours))
      (let ((at (car window)))
        (dolist (span busy)
          (when (and (< (car span) (cdr window)) (> (cdr span) at))
            (when (>= (- (car span) at) least)
              (push (cons at (car span)) slots))
            (setq at (max at (cdr span)))))
        (when (>= (- (cdr window) at) least)
          (push (cons at (cdr window)) slots))))
    (mapcar (lambda (slot) (cons (seconds-to-time (car slot)) (seconds-to-time (cdr slot))))
            (nreverse slots))))

(defun +my/calendar--read-hours (text)
  "TEXT, hours of a day (9:00-18:00): (START . END), minutes from
midnight; a user error if it isn't."
  (if (string-match "\\`\\([0-9]\\{1,2\\}\\)\\(?::\\([0-9]\\{2\\}\\)\\)?-\\([0-9]\\{1,2\\}\\)\\(?::\\([0-9]\\{2\\}\\)\\)?\\'"
                    (string-trim (or text "")))
      (let ((start (+ (* 60 (string-to-number (match-string 1 text)))
                      (string-to-number (or (match-string 2 text) "0"))))
            (end (+ (* 60 (string-to-number (match-string 3 text)))
                    (string-to-number (or (match-string 4 text) "0")))))
        (unless (< start end (1+ (* 24 60)))
          (user-error "Not hours of a day: %S (9:00-18:00)" text))
        (cons start end))
    (user-error "Not hours of a day: %S (9:00-18:00)" text)))

;; ====== WHICH CALENDAR ======

(defun +my/calendar--find-calendar (text &optional writable)
  "The calendar TEXT names: its id, its name or its label (Name
\(account)), any case; WRITABLE: one you can add to. A user error saying
which there are, else."
  (let* ((calendars (seq-filter (lambda (calendar) (or (not writable) (+my/calendar-writable-p calendar)))
                                (+my/calendar-calendars)))
         (found (seq-filter (lambda (calendar)
                              (seq-some (lambda (name) (and name (string-equal-ignore-case name (string-trim text))))
                                        (list (plist-get calendar :id) (plist-get calendar :name)
                                              (+my/calendar--calendar-label calendar))))
                            calendars)))
    (cond ((null calendars)
           (user-error "No calendar%s synced yet (in Emacs: M-x +my/calendar-sign-in, then gr in the calendar)"
                       (if writable " you can add to" "")))
          ((null found)
           (user-error "No calendar %s%s: %s" text (if writable " you can add to" "")
                       (mapconcat #'+my/calendar--calendar-label calendars ", ")))
          ((cdr found)
           (user-error "Several calendars are %s: give its id, one of %s" text
                       (mapconcat (lambda (calendar) (plist-get calendar :id)) found ", ")))
          (t (car found)))))

(defun +my/calendar--default-calendar ()
  "The calendar a new event goes to unless one's named: your first
account's own; a user error if you can't add to it."
  (let ((own (seq-some #'+my/calendar-calendar (+my/calendar--accounts))))
    (if (and own (+my/calendar-writable-p own))
        own
      (+my/calendar--find-calendar "" t))))
