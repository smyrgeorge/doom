;;; $DOOMDIR/config/calendar/events.el -*- lexical-binding: t; -*-
;; Events from Emacs (see config/calendar.el): a new one, one changed, one
;; deleted (asked first), each pushed to Google at once by org-gcal in the
;; background, its account's token got first. Loaded from config/calendar.el.
;; An event is a heading in its calendar's file (config/calendar/sync.el), as
;; org-gcal writes it: its time in its org-gcal drawer.

(defvar org-time-was-given)
(defvar org-gcal-calendar-id-property)
(defvar org-gcal-entry-id-property)
(defvar org-gcal-drawer-name)
(declare-function org-gcal-post-at-point "org-gcal")
(declare-function org-gcal--delete-event "org-gcal")
(declare-function org-gcal--get-id "org-gcal")
(declare-function org-read-date "org")
(declare-function org-back-to-heading "org")
(declare-function org-entry-get "org")
(declare-function org-entry-put "org")
(declare-function org-entry-delete "org")
(declare-function org-edit-headline "org")
(declare-function org-get-heading "org")
(declare-function org-get-at-bol "org")
(declare-function org-schedule "org")
(declare-function org-end-of-subtree "org")
(declare-function org-timestamp-from-string "org")
(declare-function org-element-property "org-element-ast")
(declare-function org-duration-to-minutes "org-duration")
(declare-function org-agenda-redo "org-agenda")
(declare-function outline-next-heading "outline")
(declare-function calfw-cursor-to-nearest-date "calfw")
(declare-function deferred-p "deferred")
(declare-function deferred:nextc "deferred")
(declare-function deferred:error "deferred")
(declare-function org-end-of-meta-data "org")
(declare-function +my/calendar--fresh-token "google")
(declare-function +my/calendar-calendars "sync")
(declare-function +my/calendar-calendar "sync")
(declare-function +my/calendar-writable-p "sync")
(declare-function +my/calendar--save-buffers "sync")
(declare-function +my/calendar--release-buffers "sync")
(declare-function +my/calendar--once "sync")
(declare-function +my/calendar--error-text-of "sync")
(declare-function +my/calendar-redraw "view")

(defun +my/calendar--require ()
  "org-gcal loaded, else a user error saying what's missing."
  (unless (require 'org-gcal nil t)
    (user-error (concat "Google Calendar's packages aren't installed: Doom's :app calendar"
                        " (init.el), doom sync, a restart"))))

;; ====== AN EVENT'S TIME ======
;; An event: a plist (:title :start :end :all-day :where :description),
;; :start and :end Emacs times; all day: :start its first day, :end its
;; last.

(defun +my/calendar--timestamp (start end all-day)
  "Org's timestamp for an event from START to END (ALL-DAY: whole days, END
the last), as org-gcal writes it."
  (let* ((system-time-locale "C")
         (day (lambda (time) (format-time-string "%Y-%m-%d %a" time)))
         (minute (lambda (time) (format-time-string "%H:%M" time)))
         (same-day (equal (funcall day start) (funcall day end))))
    (cond ((and all-day same-day) (format "<%s>" (funcall day start)))
          (all-day (format "<%s>--<%s>" (funcall day start) (funcall day end)))
          (same-day (format "<%s %s-%s>" (funcall day start) (funcall minute start) (funcall minute end)))
          (t (format "<%s %s>--<%s %s>" (funcall day start) (funcall minute start)
                     (funcall day end) (funcall minute end))))))

(defun +my/calendar--times (timestamp)
  "(START END ALL-DAY) of Org's TIMESTAMP (a string, or a timestamp object)."
  (let* ((ts (if (stringp timestamp) (org-timestamp-from-string timestamp) timestamp))
         (get (lambda (property) (org-element-property property ts)))
         (all-day (not (funcall get :hour-start)))
         (time (lambda (part)
                 (let ((at (lambda (name) (funcall get (intern (format ":%s-%s" name part))))))
                   (encode-time (list 0 (or (funcall at "minute") 0) (or (funcall at "hour") 0)
                                      (funcall at "day") (funcall at "month") (funcall at "year")
                                      nil -1 nil))))))
    (list (funcall time "start") (funcall time "end") all-day)))

(defun +my/calendar--timestamp-at ()
  "Where this heading's event's time is, as org-gcal reads it (SCHEDULED,
else the first timestamp in its drawer): (BEGIN . END), or nil."
  (save-excursion
    (org-back-to-heading t)
    (let ((limit (save-excursion (outline-next-heading) (point)))
          (timestamp "<[0-9]\\{4\\}-[0-9]\\{2\\}-[0-9]\\{2\\}[^>\n]*>\\(?:--<[^>\n]+>\\)?"))
      (or (and (re-search-forward (concat "^[ \t]*SCHEDULED:[ \t]*\\(" timestamp "\\)")
                                  (save-excursion (forward-line 2) (min limit (point))) t)
               (cons (match-beginning 1) (match-end 1)))
          (and (re-search-forward (format "^[ \t]*:%s:[ \t]*$" (regexp-quote org-gcal-drawer-name)) limit t)
               (re-search-forward timestamp limit t)
               (cons (match-beginning 0) (match-end 0)))))))

(defun +my/calendar--when-text (event)
  "When EVENT is, said briefly: Sat 19 Dec 10:00-11:00."
  (let* ((start (plist-get event :start))
         (end (plist-get event :end))
         (system-time-locale "C")
         (same-day (equal (format-time-string "%F" start) (format-time-string "%F" end))))
    (if (plist-get event :all-day)
        (concat (format-time-string "%a %-d %b" start)
                (if same-day "" (format-time-string " - %a %-d %b" end)))
      (concat (format-time-string "%a %-d %b %H:%M" start)
              (format-time-string (if same-day "-%H:%M" " - %a %-d %b %H:%M") end)))))

;; ====== THE EVENT AT POINT ======

(defun +my/calendar--event-marker ()
  "The event at point, in the calendar (on an item: TAB to one), Org's
agenda or its calendar's file: its heading's marker. A user error if
there's none."
  (+my/calendar--require)
  (let ((marker (cond ((derived-mode-p 'org-agenda-mode)
                       (or (org-get-at-bol 'org-hd-marker) (org-get-at-bol 'org-marker)))
                      ((derived-mode-p 'org-mode)
                       (ignore-errors (save-excursion (org-back-to-heading t) (point-marker))))
                      (t (or (get-text-property (point) 'org-hd-marker)
                             (get-text-property (point) 'org-marker))))))
    (unless (and (markerp marker) (marker-buffer marker))
      (user-error "No event here (in the calendar, TAB to one)"))
    (with-current-buffer (marker-buffer marker)
      (save-excursion
        (save-restriction
          (widen)
          (goto-char marker)
          (org-back-to-heading t)
          (unless (and (org-entry-get nil org-gcal-calendar-id-property)
                       (org-entry-get nil org-gcal-entry-id-property))
            (user-error "Not one of Google Calendar's events: %s" (org-get-heading t t t t)))
          (point-marker))))))

(defun +my/calendar-event-at (marker)
  "The event at MARKER (its heading), as its entry says: a plist (:title
:start :end :all-day :where :calendar), :calendar its calendar's (a plist,
or nil if it isn't one synced)."
  (+my/calendar--require)
  (with-current-buffer (marker-buffer marker)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char marker)
        (org-back-to-heading t)
        (let ((bounds (+my/calendar--timestamp-at)))
          (append (list :title (org-get-heading t t t t)
                        :where (org-entry-get nil "LOCATION")
                        :calendar (+my/calendar-calendar (org-entry-get nil org-gcal-calendar-id-property)))
                  (when bounds
                    (pcase-let ((`(,start ,end ,all-day)
                                 (+my/calendar--times (buffer-substring-no-properties (car bounds) (cdr bounds)))))
                      (list :start start :end end :all-day all-day)))))))))

(defun +my/calendar--writable (event)
  "EVENT's calendar, if you can change its events; else a user error."
  (let ((calendar (plist-get event :calendar)))
    (unless calendar
      (user-error "%s: its calendar isn't one synced (sync first: gr in the calendar)"
                  (plist-get event :title)))
    (unless (+my/calendar-writable-p calendar)
      (user-error "%s is read-only to you: its events can't be changed" (plist-get calendar :name)))
    calendar))

;; ====== ASKING FOR AN EVENT ======

(defvar +my/calendar--last-calendar nil
  "The id of the calendar a new event was last added to: offered first.")

(defun +my/calendar--calendar-label (calendar)
  "CALENDAR as offered: its name, its account's address after it."
  (let ((name (plist-get calendar :name))
        (account (plist-get calendar :account)))
    (if (equal name account) name (format "%s (%s)" name account))))

(defun +my/calendar--read-calendar ()
  "A calendar you can add events to, asked (the one used last first)."
  (+my/calendar--require)
  (let* ((calendars (seq-filter #'+my/calendar-writable-p (+my/calendar-calendars)))
         (last (seq-find (lambda (calendar) (equal (plist-get calendar :id) +my/calendar--last-calendar))
                         calendars))
         (calendars (if last (cons last (delq last calendars)) calendars))
         (labels (mapcar (lambda (calendar) (cons (+my/calendar--calendar-label calendar) calendar))
                         calendars)))
    (cond ((null calendars)
           (user-error "No calendar to add events to: sign in (M-x +my/calendar-sign-in), then sync (gr in the calendar)"))
          ((null (cdr calendars)) (car calendars))
          (t (cdr (assoc (completing-read "Calendar: " labels nil t nil nil (caar labels)) labels))))))

(defun +my/calendar--duration-text (minutes)
  "MINUTES as hours:minutes."
  (format "%d:%02d" (/ minutes 60) (% minutes 60)))

(defun +my/calendar--read-event (&optional event day)
  "An event, asked: its title, when (a time given: at that time, none: all
day), how long, where. EVENT's (a plist) offered, or for a new one DAY's
date (an Emacs time)."
  (require 'org)
  (require 'org-duration)
  (let* ((title (string-trim (replace-regexp-in-string
                              "[\n\r]+" " " (read-string "Title: " (plist-get event :title)))))
         (_ (when (string-empty-p title) (user-error "An event needs a title")))
         (org-time-was-given nil)
         (start (org-read-date t t nil "When (a time, or none: all day): "
                               (or (plist-get event :start) day)
                               (and (plist-get event :start)
                                    (format-time-string (if (plist-get event :all-day) "%Y-%m-%d" "%Y-%m-%d %H:%M")
                                                        (plist-get event :start)))))
         (all-day (not org-time-was-given))
         (end (if all-day
                  (let* ((was (and (plist-get event :all-day) (plist-get event :end)
                                   (1+ (- (time-to-days (plist-get event :end))
                                          (time-to-days (plist-get event :start))))))
                         (days (read-number "How many days: " (or was 1)))
                         (start (decode-time start)))
                    (encode-time (list 0 0 0 (+ (decoded-time-day start) (max 0 (1- days)))
                                       (decoded-time-month start) (decoded-time-year start) nil -1 nil)))
                (let* ((default (if (and (plist-get event :start) (not (plist-get event :all-day)))
                                    (+my/calendar--duration-text
                                     (round (/ (float-time (time-subtract (plist-get event :end) (plist-get event :start)))
                                               60)))
                                  +my/calendar-default-duration))
                       (text (read-string (format "How long (%s): " default) nil nil default))
                       (minutes (condition-case nil (org-duration-to-minutes text)
                                  (error (user-error "Not a length: %S (1:30, 45min, 2h)" text)))))
                  (time-add start (round (* 60 minutes))))))
         (where (string-trim (read-string "Where (or nothing): " (plist-get event :where)))))
    (list :title title :start start :end end :all-day all-day
          :where (unless (string-empty-p where) where))))

(defun +my/calendar--day-at-point ()
  "The day selected in the calendar, an Emacs time; nil elsewhere."
  (when (and (derived-mode-p 'calfw-calendar-mode) (fboundp 'calfw-cursor-to-nearest-date))
    (pcase (ignore-errors (calfw-cursor-to-nearest-date))
      (`(,month ,day ,year) (encode-time (list 0 0 0 day month year nil -1 nil))))))

;; ====== PUSHING IT ======

(defun +my/calendar--push (account push done)
  "Once ACCOUNT's token is fresh (in the background), run PUSH (org-gcal's
push of an event: its deferred); then DONE with nil, or why not (a
string). The calendars' files saved after, the calendar drawn again."
  (let* ((before (buffer-list))
         (done (+my/calendar--once
                (lambda (why)
                  (funcall done why)
                  (+my/calendar--save-buffers)
                  (+my/calendar--release-buffers before)
                  (+my/calendar-redraw)))))
    (+my/calendar--fresh-token
     account
     (lambda (token &optional why)
       (if (not token)
           (funcall done why)
         (condition-case err
             (let ((deferred (funcall push)))
               (if (not (deferred-p deferred))
                   (funcall done nil)
                 (deferred:error
                  (deferred:nextc deferred (lambda (_) (funcall done nil)))
                  (lambda (err) (funcall done (+my/calendar--error-text-of err))))))
           (error (funcall done (error-message-string err)))))))))

(defun +my/calendar--post (marker)
  "org-gcal's push of the event at MARKER, as its entry says: its deferred."
  (with-current-buffer (marker-buffer marker)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char marker)
        (org-gcal-post-at-point nil nil 'always-push)))))

(defun +my/calendar--entry-bounds (marker)
  "Where the entry at MARKER is: (BEGIN . END), its subtree."
  (with-current-buffer (marker-buffer marker)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char marker)
        (org-back-to-heading t)
        (cons (point) (progn (org-end-of-subtree t t) (point)))))))

(defun +my/calendar--remove-entry (marker &optional text)
  "The entry at MARKER removed (TEXT: replaced by it)."
  (when (marker-buffer marker)
    (with-current-buffer (marker-buffer marker)
      (pcase-let ((`(,begin . ,end) (+my/calendar--entry-bounds marker)))
        (save-excursion
          (goto-char begin)
          (delete-region begin end)
          (when text (insert text)))))))

(defun +my/calendar--redo-agenda (buffer)
  "Org's agenda in BUFFER (where a command was run) made again, if it's one."
  (when (and (buffer-live-p buffer)
             (eq (buffer-local-value 'major-mode buffer) 'org-agenda-mode))
    (with-current-buffer buffer
      (org-agenda-redo t))))

;; ====== A NEW EVENT ======

(defun +my/calendar--insert (calendar event)
  "EVENT added at the end of CALENDAR's file, as org-gcal reads an event
\(its description after its time, in its drawer): its heading's marker."
  (with-current-buffer (find-file-noselect (plist-get calendar :file))
    (save-excursion
      (save-restriction
        (widen)
        (goto-char (point-max))
        (unless (bolp) (insert "\n"))
        (prog1 (point-marker)
          (insert "* " (plist-get event :title) "\n"
                  ":PROPERTIES:\n"
                  (format ":%s: %s\n" org-gcal-calendar-id-property (plist-get calendar :id))
                  (if (plist-get event :where) (format ":LOCATION: %s\n" (plist-get event :where)) "")
                  ":END:\n"
                  (format ":%s:\n" org-gcal-drawer-name)
                  (+my/calendar--timestamp (plist-get event :start) (plist-get event :end)
                                           (plist-get event :all-day))
                  "\n" (+my/calendar--description-text (plist-get event :description))
                  ":END:\n"))))))

(defun +my/calendar--description-text (description)
  "DESCRIPTION as it's kept after an event's time in its drawer (a blank
line first, a line starting with * not a heading: org-gcal's ✱), or \"\"."
  (if (or (null description) (string-blank-p description))
      ""
    (concat "\n" (replace-regexp-in-string "^\\*" "✱" (string-trim description "[\n]+" "[ \t\n]+"))
            "\n")))

(defun +my/calendar--set-description (description)
  "The event at point's description DESCRIPTION (nil: none), after its
time in its drawer, as org-gcal reads it."
  (save-excursion
    (org-back-to-heading t)
    (let ((limit (save-excursion (outline-next-heading) (point))))
      (when (re-search-forward (format "^[ \t]*:%s:[ \t]*\n" (regexp-quote org-gcal-drawer-name)) limit t)
        (let ((begin (point)))
          (when (re-search-forward "^[ \t]*:END:[ \t]*$" limit t)
            (let* ((end (match-beginning 0))
                   (text (buffer-substring-no-properties begin end))
                   (time (and (string-match "\\`[ \t]*<[0-9]\\{4\\}-[^\n]*\n?" text)
                              (match-string 0 text))))
              (delete-region begin end)
              (goto-char begin)
              (insert (if time (string-trim-right time "[ \t\n]*") "")
                      (if time "\n" "")
                      (+my/calendar--description-text description)))))))))

(defun +my/calendar-new-event (calendar event &optional then)
  "Add EVENT (a plist: :title :start :end :all-day :where) to CALENDAR (a
calendar's plist, one you can write to) in Google Calendar, in the
background: said when it's there, or why not (then not in Emacs either).
THEN, if given, called after with nil or why not. In the calendar, on the
day selected."
  (interactive (let ((calendar (+my/calendar--read-calendar)))
                 (list calendar (+my/calendar--read-event nil (+my/calendar--day-at-point)))))
  (+my/calendar--require)
  (let ((title (plist-get event :title))
        (name (plist-get calendar :name)))
    (unless (+my/calendar-writable-p calendar)
      (user-error "%s is read-only to you: its events can't be added to" name))
    (setq +my/calendar--last-calendar (plist-get calendar :id))
    (message "Calendar: adding %s to %s…" title name)
    (+my/calendar--add
     calendar event
     (lambda (why _entry)
       (if (not why)
           (message "Calendar: %s added to %s (%s)" title name (+my/calendar--when-text event))
         (message "Calendar: %s not added to %s: %s" title name why))
       (when then (funcall then why))))))

(defun +my/calendar--add (calendar event done)
  "EVENT (a plist: :title :start :end :all-day :where :description) added
to CALENDAR in Google Calendar, in the background; then DONE called with
nil and its entry's id (org-gcal's: EVENT-ID/CALENDAR-ID), or why not
\(then not in Emacs either)."
  (let (marker)
    (+my/calendar--push
     (plist-get calendar :account)
     (lambda ()
       (setq marker (+my/calendar--insert calendar event))
       (+my/calendar--post marker))
     (lambda (why)
       (let ((entry (and (not why) marker (marker-buffer marker)
                         (org-entry-get marker org-gcal-entry-id-property))))
         (when (and why marker) (+my/calendar--remove-entry marker))
         (funcall done why entry))))))

;; ====== AN EVENT CHANGED ======

(defun +my/calendar--write (marker event)
  "The entry at MARKER as EVENT says: its heading, time and place; its
description too if EVENT has one (:description, nil for none)."
  (with-current-buffer (marker-buffer marker)
    (save-excursion
      (save-restriction
        (widen)
        (goto-char marker)
        (org-back-to-heading t)
        (org-edit-headline (plist-get event :title))
        (if (plist-get event :where)
            (org-entry-put nil "LOCATION" (plist-get event :where))
          (org-entry-delete nil "LOCATION"))
        (let ((timestamp (+my/calendar--timestamp (plist-get event :start) (plist-get event :end)
                                                  (plist-get event :all-day)))
              (bounds (+my/calendar--timestamp-at)))
          (if bounds
              (progn (goto-char (car bounds))
                     (delete-region (car bounds) (cdr bounds))
                     (insert timestamp))
            (org-end-of-meta-data)
            (insert (format ":%s:\n%s\n:END:\n" org-gcal-drawer-name timestamp))))
        ;; Its description: only when EVENT says one (nil: none).
        (when (plist-member event :description)
          (+my/calendar--set-description (plist-get event :description)))))))

(defun +my/calendar--as-written-p (marker event)
  "Non-nil if the entry at MARKER says what EVENT does (its title and time):
Google took the change, rather than giving its own (the event changed there
since the last sync)."
  (let ((now (+my/calendar-event-at marker)))
    (and (equal (plist-get now :title) (plist-get event :title))
         (equal (plist-get now :all-day) (plist-get event :all-day))
         (time-equal-p (plist-get now :start) (plist-get event :start))
         (time-equal-p (plist-get now :end) (plist-get event :end)))))

(defun +my/calendar-change-event (marker event &optional then)
  "Change the event at MARKER (its heading) to EVENT (a plist: :title :start
:end :all-day :where) in Google Calendar, in the background: said when it's
changed there, or why not (then as it was in Emacs too). THEN, if given,
called after with nil or why not. In the calendar, the event at point (TAB
to one); in Org's agenda, its line's; in its file, the one point is in."
  (interactive (let ((marker (+my/calendar--event-marker)))
                 (+my/calendar--writable (+my/calendar-event-at marker))
                 (list marker (+my/calendar--read-event (+my/calendar-event-at marker)))))
  (+my/calendar--require)
  (let* ((old (+my/calendar-event-at marker))
         (calendar (+my/calendar--writable old))
         (title (plist-get old :title))
         (from (current-buffer))
         (text (pcase-let ((`(,begin . ,end) (+my/calendar--entry-bounds marker)))
                 (with-current-buffer (marker-buffer marker)
                   (save-restriction (widen) (buffer-substring begin end))))))
    (message "Calendar: changing %s…" title)
    (+my/calendar--push
     (plist-get calendar :account)
     (lambda ()
       (+my/calendar--write marker event)
       (+my/calendar--post marker))
     (lambda (why)
       (cond (why
              (+my/calendar--remove-entry marker text)
              (message "Calendar: %s not changed: %s" title why))
             ((+my/calendar--as-written-p marker event)
              (message "Calendar: %s changed (%s)" (plist-get event :title) (+my/calendar--when-text event)))
             (t
              (setq why "changed in Google Calendar since the last sync")
              (message "Calendar: %s not changed: it was changed in Google Calendar since; as it is there now"
                       title)))
       (+my/calendar--redo-agenda from)
       (when then (funcall then why))))))

(defun +my/calendar-push-event (marker &optional then)
  "Push the event at MARKER to Google Calendar as its entry says (its
heading, time and description, as you edited them in its file), in the
background: said when it's there, or why not. THEN, if given, called after
with nil or why not."
  (interactive (list (+my/calendar--event-marker)))
  (+my/calendar--require)
  (let* ((event (+my/calendar-event-at marker))
         (calendar (+my/calendar--writable event))
         (title (plist-get event :title)))
    (message "Calendar: pushing %s…" title)
    (+my/calendar--push
     (plist-get calendar :account)
     (lambda () (+my/calendar--post marker))
     (lambda (why)
       (if why
           (message "Calendar: %s not pushed: %s" title why)
         (message "Calendar: %s pushed" title))
       (when then (funcall then why))))))

;; ====== AN EVENT DELETED ======

(defun +my/calendar-delete-event (marker &optional confirmed then)
  "Delete the event at MARKER (its heading) in Google Calendar, asked first
\(unless CONFIRMED), in the background: said when it's gone there (then in
Emacs too), or why not. THEN, if given, called after with nil or why not.
In the calendar, the event at point (TAB to one); in Org's agenda, its
line's; in its file, the one point is in."
  (interactive (list (+my/calendar--event-marker)))
  (+my/calendar--require)
  (let* ((event (+my/calendar-event-at marker))
         (calendar (+my/calendar--writable event))
         (title (plist-get event :title))
         (from (current-buffer)))
    (when (or confirmed
              (y-or-n-p (format "Delete %s (%s, %s) in Google Calendar? " title
                                (if (plist-get event :start) (+my/calendar--when-text event) "no time")
                                (plist-get calendar :name))))
      (message "Calendar: deleting %s…" title)
      (+my/calendar--push
       (plist-get calendar :account)
       ;; Not `org-gcal-delete-at-point': its end says nothing of Google
       ;; refusing (its error caught, said in a message). Deleted whatever
       ;; was changed in Google since (no ETag): you asked for it.
       (lambda ()
         (with-current-buffer (marker-buffer marker)
           (save-excursion
             (save-restriction
               (widen)
               (goto-char marker)
               (org-gcal--delete-event (plist-get calendar :id) (org-gcal--get-id (point)) nil
                                       (copy-marker marker))))))
       (lambda (why)
         (if why
             (message "Calendar: %s not deleted: %s" title why)
           (+my/calendar--remove-entry marker)
           (message "Calendar: %s deleted from %s" title (plist-get calendar :name)))
         (+my/calendar--redo-agenda from)
         (when then (funcall then why)))))))
