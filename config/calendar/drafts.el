;;; $DOOMDIR/config/calendar/drafts.el -*- lexical-binding: t; -*-
;; Your agent's events as drafts (see FOR YOUR AGENTS in config/calendar.el),
;; pushed to Google only once you approve them; guests invited, invitations
;; answered, Google telling them. Loaded from config/calendar.el.

(require 'cl-lib)

(defvar org-gcal-entry-id-property)
(defvar url-request-method)             ; url.el's, maybe not loaded yet:
(defvar url-request-data)               ; bound dynamically, as it reads them
(defvar url-request-extra-headers)
(defvar json-object-type)
(defvar json-array-type)
(declare-function json-encode "json")
(declare-function json-read-from-string "json")
(declare-function org-gcal-events-url "org-gcal")
(declare-function org-gcal--update-entry "org-gcal")
(declare-function org-back-to-heading "org")
(declare-function +my/calendar--require "events")
(declare-function +my/calendar--when-text "events")
(declare-function +my/calendar--duration-text "events")
(declare-function +my/calendar--calendar-label "events")
(declare-function +my/calendar--add "events")
(declare-function +my/calendar-change-event "events")
(declare-function +my/calendar-delete-event "events")
(declare-function +my/calendar-calendar "sync")
(declare-function +my/calendar-writable-p "sync")
(declare-function +my/calendar--save-buffers "sync")
(declare-function +my/calendar--release-buffers "sync")
(declare-function +my/calendar--fresh-token "google")
(declare-function +my/calendar--unreached "google")
(declare-function +my/calendar-redraw "view")
(declare-function +my/calendar-agent-event "reading")
(declare-function +my/calendar-read-when "reading")
(declare-function +my/calendar--read-end "reading")
(declare-function +my/calendar--json-event "reading")
(declare-function +my/calendar--find-calendar "reading")
(declare-function +my/calendar--default-calendar "reading")

;; ====== DRAFTS ======
;; An event added, changed, deleted or answered is first a draft: a buffer
;; made without a window (no question asked, your focus left where it is),
;; its fields a line each, as you'd change them (Calendar, Title, Start,
;; End, Where, Guests; an answer's Answer), its description after them. Its
;; agent shows it to you (its canvas: a confirm, see `+my/calendar--confirm')
;; and pushes it only once you approve it, as it is then (changed by you or
;; not): `+my/calendar-agent-push'; `+my/calendar-agent-discard' your cancel;
;; `+my/calendar-open-draft' shows it for you to change (its Edit in Emacs).
;; In a draft, C-c C-c pushes it yourself, C-c C-k discards it.

(defvar-local +my/calendar-draft nil
  "In a calendar draft, what it is: a plist (:action new, change, delete or
answer; :entry the event's id; :calendar its calendar's id; :before the
event as it was; :confirm its confirm's id, on its agent's canvas).")

(defvar +my/calendar--drafts-made 0
  "How many drafts were made: each draft's confirm its own id.")

(defconst +my/calendar--draft-separator "--description follows this line--"
  "The line after a draft's fields: its description below it.")

(defvar +my/calendar-draft-mode-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "C-c C-c") #'+my/calendar-draft-push)
    (define-key map (kbd "C-c C-k") #'+my/calendar-draft-discard)
    map)
  "Keys in a calendar draft.")

(define-derived-mode +my/calendar-draft-mode text-mode "Calendar draft"
  "A calendar draft (see DRAFTS in config/calendar/agent.el): an event to
add, change, delete or answer, pushed to Google Calendar once approved.
\\{+my/calendar-draft-mode-map}"
  (setq-local font-lock-defaults
              `(((,(concat "^" (regexp-quote +my/calendar--draft-separator) "$") . 'shadow)
                 ("^\\(Calendar\\|Title\\|Start\\|End\\|Where\\|Guests\\|Answer\\|Event\\):"
                  . 'font-lock-keyword-face))
                t)))

(defun +my/calendar--draft-when (time all-day)
  "TIME as a draft writes it: 2026-12-20, or 2026-12-20 13:00."
  (format-time-string (if all-day "%F" "%F %H:%M") time))

(defun +my/calendar--draft-text (action event)
  "A draft's text for ACTION (new, change, delete, answer) of EVENT (a
plist; :answer an answer's)."
  (let ((all-day (plist-get event :all-day))
        (calendar (plist-get event :calendar)))
    (concat
     (if (eq action 'answer) (format "Answer: %s\n" (plist-get event :answer)) "")
     (format "Calendar: %s\n" (+my/calendar--calendar-label calendar))
     (format "Title: %s\n" (plist-get event :title))
     (format "Start: %s\n" (+my/calendar--draft-when (plist-get event :start) all-day))
     (format "End: %s\n" (+my/calendar--draft-when (plist-get event :end) all-day))
     (format "Where: %s\n" (or (plist-get event :where) ""))
     (format "Guests: %s\n" (string-join (plist-get event :guests) ", "))
     +my/calendar--draft-separator "\n"
     (or (plist-get event :description) "") "\n")))

(defun +my/calendar--draft-header (action title)
  "A draft's header line: what it is (ACTION, of TITLE), its keys."
  (format " %s  C-c C-c pushes it to Google Calendar, C-c C-k discards it"
          (pcase action
            ('new "A new event.")
            ('change (format "A change to %s." title))
            ('delete (format "%s deleted." title))
            ('answer (format "Your answer to %s (accepted, declined or tentative)." title)))))

(defun +my/calendar--make-draft (action event plist)
  "A draft of ACTION on EVENT (see `+my/calendar--draft-text'), PLIST what
it is (`+my/calendar-draft'), made, not shown: its buffer's name."
  (let ((buffer (generate-new-buffer (format "*calendar draft: %s*" (plist-get event :title)))))
    (with-current-buffer buffer
      (+my/calendar-draft-mode)
      (insert (+my/calendar--draft-text action event))
      (goto-char (point-min))
      (set-buffer-modified-p nil)
      (setq-local header-line-format (+my/calendar--draft-header action (plist-get event :title)))
      (setq-local +my/calendar-draft
                  (append (list :action action
                                :confirm (format "calendar-%s-%d" action (cl-incf +my/calendar--drafts-made)))
                          plist)))
    (buffer-name buffer)))

(defun +my/calendar--draft (name)
  "The draft NAME, a buffer: refused if there's none."
  (let ((buffer (get-buffer name)))
    (unless (and buffer (buffer-local-value '+my/calendar-draft buffer))
      (user-error "Calendar: no draft %s (pushed or discarded already?)" name))
    buffer))

(defun +my/calendar--draft-fields (buffer)
  "BUFFER's (a draft's) fields: an alist (FIELD . VALUE), FIELD lowercase,
\"description\" the text after its separator."
  (with-current-buffer buffer
    (save-excursion
      (goto-char (point-min))
      (let (fields)
        (while (and (not (eobp))
                    (not (looking-at-p (concat "^" (regexp-quote +my/calendar--draft-separator) "$"))))
          (when (looking-at "^\\([A-Za-z]+\\):[ \t]*\\(.*?\\)[ \t]*$")
            (push (cons (downcase (match-string 1)) (match-string-no-properties 2)) fields))
          (forward-line 1))
        (forward-line 1)
        (let ((description (string-trim (buffer-substring-no-properties (point) (point-max)))))
          (push (cons "description" (unless (string-empty-p description) description)) fields))
        (nreverse fields)))))

(defun +my/calendar--read-guests (text)
  "TEXT's addresses (separated by commas or spaces); a user error if one
isn't an address."
  (let ((guests (split-string (or text "") "[ \t,;]+" t)))
    (dolist (guest guests)
      (unless (string-match-p "\\`[^@ \t<>]+@[^@ \t<>]+\\'" guest)
        (user-error "Not an address: %S" guest)))
    (seq-uniq guests #'string-equal-ignore-case)))

(defun +my/calendar--fields-event (fields)
  "A draft's FIELDS as an event: a plist (:title :start :end :all-day
:where :description :guests :calendar); a user error if one's wrong."
  (let* ((get (lambda (field) (let ((value (cdr (assoc field fields))))
                                (and value (not (string-empty-p value)) value))))
         (title (or (funcall get "title") (user-error "An event needs a title")))
         (start (+my/calendar-read-when (or (funcall get "start") (user-error "An event needs a start"))))
         (all-day (not (cdr start)))
         (end (if (funcall get "end")
                  (+my/calendar--read-end (funcall get "end") (car start) all-day)
                (car start))))
    (when (time-less-p end (car start))
      (user-error "%s ends before it starts" title))
    (when (and (not all-day) (time-equal-p end (car start)))
      (user-error "%s ends as it starts: give its end" title))
    (list :title (replace-regexp-in-string "[\n\r]+" " " title)
          :start (car start) :end end :all-day all-day
          :where (funcall get "where")
          :description (cdr (assoc "description" fields))
          :guests (+my/calendar--read-guests (funcall get "guests"))
          :calendar (and (funcall get "calendar") (+my/calendar--find-calendar (funcall get "calendar"))))))

(defun +my/calendar--event-for-draft (event)
  "EVENT (as read: :attendees) as a draft writes it (:guests)."
  (append (list :guests (mapcar #'car (plist-get event :attendees))) event))

(defun +my/calendar-new-draft (event &optional calendar)
  "A draft of EVENT (a plist: :title :start :end :all-day :where
:description :guests, addresses) added to CALENDAR (a plist; nil: your
first account's own), made, not shown, not pushed: its buffer's name."
  (+my/calendar--require)
  (let ((calendar (or calendar (+my/calendar--default-calendar))))
    (unless (+my/calendar-writable-p calendar)
      (user-error "%s is read-only to you: its events can't be added to" (plist-get calendar :name)))
    (+my/calendar--make-draft 'new (plist-put (copy-sequence event) :calendar calendar)
                              (list :calendar (plist-get calendar :id)))))

(defun +my/calendar-change-draft (id event)
  "A draft of the event ID changed to EVENT (a plist, as
`+my/calendar-new-draft' takes; :guests all of them after), made, not
shown, not pushed: its buffer's name."
  (+my/calendar--require)
  (let* ((before (+my/calendar-agent-event id))
         (calendar (plist-get before :calendar)))
    (unless (+my/calendar-writable-p calendar)
      (user-error "%s is read-only to you: its events can't be changed" (plist-get calendar :name)))
    (+my/calendar--make-draft 'change (plist-put (copy-sequence event) :calendar calendar)
                              (list :entry id :calendar (plist-get calendar :id) :before before))))

(defun +my/calendar-delete-draft (id)
  "A draft of the event ID deleted, made, not shown, not pushed: its
buffer's name."
  (+my/calendar--require)
  (let* ((event (+my/calendar-agent-event id))
         (calendar (plist-get event :calendar)))
    (unless (+my/calendar-writable-p calendar)
      (user-error "%s is read-only to you: its events can't be deleted" (plist-get calendar :name)))
    (+my/calendar--make-draft 'delete (+my/calendar--event-for-draft event)
                              (list :entry id :calendar (plist-get calendar :id) :before event))))

(defconst +my/calendar--answers
  '(("accepted" . "accepted") ("accept" . "accepted") ("yes" . "accepted")
    ("declined" . "declined") ("decline" . "declined") ("no" . "declined")
    ("tentative" . "tentative") ("maybe" . "tentative"))
  "The answers to an invitation, as given: Google's.")

(defun +my/calendar--read-answer (text)
  "TEXT, an answer to an invitation: Google's (accepted, declined,
tentative); a user error if it isn't one."
  (or (cdr (assoc (downcase (string-trim (or text ""))) +my/calendar--answers))
      (user-error "Not an answer: %S (accepted, declined or tentative)" text)))

(defun +my/calendar-answer-draft (id answer)
  "A draft of your ANSWER (accepted, declined, tentative) to the invitation
ID, made, not shown, not pushed: its buffer's name."
  (+my/calendar--require)
  (let ((event (+my/calendar-agent-event id))
        (answer (+my/calendar--read-answer answer)))
    (unless (plist-get event :response)
      (user-error "%s isn't an invitation to you: nothing to answer" (plist-get event :title)))
    (+my/calendar--make-draft 'answer (append (list :answer answer) (+my/calendar--event-for-draft event))
                              (list :entry id :calendar (plist-get (plist-get event :calendar) :id)
                                    :before event))))

(defun +my/calendar-open-draft (name)
  "Show the draft NAME, for you to change it: \"opened\"."
  (pop-to-buffer (+my/calendar--draft name))
  "opened")

(defun +my/calendar-agent-discard (name)
  "Close the draft NAME, your agent's, not pushed (you cancelled it):
\"discarded\"."
  (let ((kill-buffer-query-functions nil))
    (kill-buffer (+my/calendar--draft name)))
  "discarded")

(defun +my/calendar-draft-discard ()
  "Discard this calendar draft: nothing pushed."
  (interactive)
  (+my/calendar-agent-discard (buffer-name))
  (message "Calendar: draft discarded"))

;; ====== WHAT THE DRAFT DOES, SAID ======
;; What you approve: its agent's confirm (on its canvas, or Telegram's
;; question while you're away), from the draft as it is: its calendar,
;; title, when and how long, where, who's invited, its description; a
;; change, before and after; a deletion, what goes; an answer, who's told.

(defun +my/calendar--how-long (event)
  "How long EVENT is, said: 1:30, 2 days."
  (if (plist-get event :all-day)
      (let ((days (1+ (- (time-to-days (plist-get event :end)) (time-to-days (plist-get event :start))))))
        (format "%d day%s" days (if (= days 1) "" "s")))
    (+my/calendar--duration-text
     (round (/ (float-time (time-subtract (plist-get event :end) (plist-get event :start))) 60)))))

(defun +my/calendar--when-line (event)
  "When EVENT is and how long, said: Sun 20 Dec 13:00-14:00 (1:00)."
  (format "%s (%s)" (+my/calendar--when-text event) (+my/calendar--how-long event)))

(defun +my/calendar--description-lines (description)
  "DESCRIPTION's lines for a confirm (none blank: a confirm refuses one)."
  (seq-remove #'string-blank-p (split-string (or description "") "\n")))

(defun +my/calendar--draft-state (name)
  "The draft NAME as it is now: (ACTION PLIST EVENT), EVENT what its
fields say (an answer's: its event, :answer from its field)."
  (let* ((buffer (+my/calendar--draft name))
         (plist (buffer-local-value '+my/calendar-draft buffer))
         (action (plist-get plist :action))
         (fields (+my/calendar--draft-fields buffer)))
    (list action plist
          (pcase action
            ((or 'delete 'answer)
             (append (list :answer (and (eq action 'answer)
                                        (+my/calendar--read-answer (cdr (assoc "answer" fields)))))
                     (plist-get plist :before)))
            (_ (+my/calendar--fields-event fields))))))

(defun +my/calendar--guests-added (before after)
  "AFTER's guests (addresses) BEFORE (an event as read) hasn't."
  (let ((had (mapcar #'car (plist-get before :attendees))))
    (seq-remove (lambda (guest) (member-ignore-case guest had)) (plist-get after :guests))))

(defun +my/calendar--guests-removed (before after)
  "BEFORE's guests (an event as read) AFTER doesn't have."
  (seq-remove (lambda (guest) (member-ignore-case guest (plist-get after :guests)))
              (mapcar #'car (plist-get before :attendees))))

(defun +my/calendar--confirm (name)
  "What the draft NAME does, said: a plist (:question :details :proceed
:people), :details lines, :people those Google tells (invited, removed,
an answer's organiser)."
  (pcase-let* ((`(,action ,plist ,event) (+my/calendar--draft-state name))
               (before (plist-get plist :before))
               (calendar (or (plist-get event :calendar) (plist-get before :calendar)
                             (+my/calendar-calendar (plist-get plist :calendar))))
               (title (plist-get event :title)))
    (pcase action
      ('new
       (let ((guests (plist-get event :guests)))
         (list :question (if guests
                             (format "Create %s and invite %s? Google sends them an invitation." title
                                     (string-join guests ", "))
                           (format "Create %s in Google Calendar?" title))
               :details (append (list (format "Calendar: %s" (+my/calendar--calendar-label calendar))
                                      (format "Title: %s" title)
                                      (format "When: %s" (+my/calendar--when-line event)))
                                (and (plist-get event :where) (list (format "Where: %s" (plist-get event :where))))
                                (and guests (list (format "Invited: %s" (string-join guests ", "))))
                                (+my/calendar--description-lines (plist-get event :description)))
               :proceed "Create" :people guests)))
      ('change
       (let* ((added (+my/calendar--guests-added before event))
              (removed (+my/calendar--guests-removed before event))
              (line (lambda (field old new)
                      (cond ((equal old new) (and new (format "%s: %s" field new)))
                            ((null new) (format "%s: %s, taken out" field old))
                            ((null old) (format "%s: %s, added" field new))
                            (t (format "%s: %s → %s" field old new)))))
              (old-text (plist-get before :description))
              (new-text (plist-get event :description))
              (people (append added removed)))
         (list :question (format "Change %s in Google Calendar?%s" (plist-get before :title)
                                 (if people (format " Google tells %s." (string-join people ", ")) ""))
               :details (append (list (format "Calendar: %s" (+my/calendar--calendar-label calendar)))
                                (delq nil (list (funcall line "Title" (plist-get before :title) title)
                                                (funcall line "When" (+my/calendar--when-line before)
                                                         (+my/calendar--when-line event))
                                                (funcall line "Where" (plist-get before :where)
                                                         (plist-get event :where))))
                                (and added (list (format "Invited: %s" (string-join added ", "))))
                                (and removed (list (format "No longer invited: %s" (string-join removed ", "))))
                                (cond ((equal old-text new-text) nil)
                                      ((null new-text) (list "Description: taken out"))
                                      (t (cons (if old-text "Description, changed:" "Description, added:")
                                               (+my/calendar--description-lines new-text)))))
               :proceed "Change" :people people)))
      ('delete
       (list :question (format "Delete %s from Google Calendar?" title)
             :details (append (list (format "Calendar: %s" (+my/calendar--calendar-label calendar))
                                    (format "Title: %s" title)
                                    (format "When: %s" (+my/calendar--when-line event)))
                              (and (plist-get event :where) (list (format "Where: %s" (plist-get event :where))))
                              (and (plist-get event :attendees)
                                   (list (format "Guests: %s" (mapconcat #'car (plist-get event :attendees) ", ")))))
             :proceed "Delete" :people nil))
      ('answer
       (let* ((answer (plist-get event :answer))
              (organizer (or (plist-get event :organizer) "its organiser")))
         (list :question (format "Answer %s to %s? %s is told." answer title organizer)
               :details (append (list (format "Answer: %s" answer)
                                      (format "Calendar: %s" (+my/calendar--calendar-label calendar))
                                      (format "Title: %s" title)
                                      (format "When: %s" (+my/calendar--when-line event)))
                                (and (plist-get event :where) (list (format "Where: %s" (plist-get event :where))))
                                (list (format "Organiser: %s" organizer)))
               :proceed (pcase answer ("accepted" "Accept") ("declined" "Decline") (_ "Answer tentative"))
               :people (and (plist-get event :organizer) (list (plist-get event :organizer)))))))))

(defun +my/calendar--draft-json (name)
  "The draft NAME for its agent: an alist, with the event (after), before
\(a change's, a deletion's, an answer's), the confirm to show on its ask
canvas, and the same as text (for Telegram)."
  (pcase-let* ((`(,action ,plist ,event) (+my/calendar--draft-state name))
               (said (+my/calendar--confirm name))
               (before (plist-get plist :before))
               (json-event (lambda (event)
                             (let ((guests (plist-get event :guests)))
                               (append (+my/calendar--json-event
                                        (append (and guests (list :attendees (mapcar #'list guests))) event)
                                        t)
                                       nil))))
               (confirm `((id . ,(plist-get plist :confirm))
                          (type . "confirm")
                          (canvas . "ask")
                          (title . "Google Calendar")
                          (question . ,(plist-get said :question))
                          (details . ,(vconcat (plist-get said :details)))
                          (proceed . ,(plist-get said :proceed))
                          (cancel . "Discard")
                          (actions . [((label . "Edit in Emacs")
                                       (prompt . ,(format "Open the calendar draft %s in Emacs: I want to change it."
                                                          name))
                                       (submit . t))]))))
    (seq-filter #'cdr
                `((draft . ,name)
                  (action . ,(pcase action ('new "create") (_ (symbol-name action))))
                  (event . ,(if (memq action '(delete answer))
                                (funcall json-event before)
                              (funcall json-event (plist-put (copy-sequence event) :calendar
                                                             (or (plist-get event :calendar)
                                                                 (plist-get before :calendar))))))
                  (answer . ,(plist-get event :answer))
                  (before . ,(and (eq action 'change) (+my/calendar--json-event before t)))
                  (people_told . ,(vconcat (plist-get said :people)))
                  (confirm . ,confirm)
                  (text . ,(string-join (cons (plist-get said :question) (plist-get said :details)) "\n"))))))

;; ====== PUSHING IT, ONCE YOU APPROVED IT ======

(defun +my/calendar--entry-marker (calendar-id id)
  "The heading of the event ID (org-gcal's) in calendar CALENDAR-ID's
file, a marker; a user error if it isn't there."
  (let ((calendar (or (+my/calendar-calendar calendar-id)
                      (user-error "Calendar %s isn't synced any more" calendar-id))))
    (with-current-buffer (find-file-noselect (plist-get calendar :file))
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (unless (re-search-forward (format "^[ \t]*:%s:[ \t]+%s[ \t]*$"
                                             (regexp-quote org-gcal-entry-id-property) (regexp-quote id))
                                     nil t)
            (user-error "The event %s isn't in the calendar any more (deleted since?)" id))
          (org-back-to-heading t)
          (point-marker))))))

(defun +my/calendar--event-id (id)
  "Google's id of the event whose id is ID (org-gcal's: EVENT-ID/CALENDAR-ID)."
  (car (split-string id "/")))

(defun +my/calendar-agent-push (name &optional then)
  "Push the draft NAME, your agent's, which you approved (see DRAFTS), as it
is now, to Google Calendar, in the background: the event added, changed,
deleted or answered, guests invited or told as it says. THEN, if given,
called after with nil and what was done, or why not (a string). The draft
closed once Google has it (kept if Google refused it). \"pushing\"."
  (pcase-let* ((buffer (+my/calendar--draft name))
               (`(,action ,plist ,event) (+my/calendar--draft-state name))
               (opened (buffer-list))
               (called nil)
               (done (lambda (why &optional did)
                       (unless called
                         (setq called t)
                         (+my/calendar--release-buffers opened)
                         (when (and (not why) (buffer-live-p buffer))
                           (let ((kill-buffer-query-functions nil)) (kill-buffer buffer)))
                         (message "Calendar: %s" (or why did))
                         (when then (funcall then why did))))))
    (+my/calendar--require)
    (condition-case err
        (+my/calendar--push-draft action plist event buffer done)
      (error (+my/calendar--release-buffers opened)
             (signal (car err) (cdr err))))
    "pushing"))

(defun +my/calendar--push-draft (action plist event buffer done)
  "Push a draft (its BUFFER): ACTION, as PLIST and EVENT say (see
`+my/calendar--draft-state'); DONE called with nil and what was done, or
why not."
  (let ((before (plist-get plist :before))
        (title (plist-get event :title)))
    (pcase action
      ('new
       (let ((calendar (or (plist-get event :calendar) (+my/calendar-calendar (plist-get plist :calendar)))))
         (unless (+my/calendar-writable-p calendar)
           (user-error "%s is read-only to you: its events can't be added to" (plist-get calendar :name)))
         (+my/calendar--add
          calendar event
          (lambda (why entry)
            (let ((did (format "created %s (%s) in %s" title (+my/calendar--when-text event)
                               (plist-get calendar :name))))
              (cond (why (funcall done (format "%s not created: %s" title why)))
                    ((null (plist-get event :guests)) (funcall done nil did))
                    (t
                     ;; Created: the draft's done, whatever the guests'.
                     (when (buffer-live-p buffer)
                       (let ((kill-buffer-query-functions nil)) (kill-buffer buffer)))
                     (+my/calendar--set-guests
                      calendar (or entry "") (plist-get event :guests) nil
                      (lambda (why)
                        (funcall done (and why (format "%s, but its guests weren't invited: %s" did why))
                                 (format "%s, %s invited" did (string-join (plist-get event :guests) ", "))))))))))))
      ('change
       (let* ((calendar (plist-get before :calendar))
              (id (plist-get plist :entry))
              (added (+my/calendar--guests-added before event))
              (removed (+my/calendar--guests-removed before event))
              (moved (and (plist-get event :calendar)
                          (not (equal (plist-get (plist-get event :calendar) :id) (plist-get calendar :id)))))
              (same (and (equal (plist-get event :title) (plist-get before :title))
                         (equal (plist-get event :all-day) (plist-get before :all-day))
                         (time-equal-p (plist-get event :start) (plist-get before :start))
                         (time-equal-p (plist-get event :end) (plist-get before :end))
                         (equal (plist-get event :where) (plist-get before :where))
                         (equal (plist-get event :description) (plist-get before :description))))
              (did (format "changed %s (%s)" title (+my/calendar--when-text event)))
              (guests (lambda ()
                        (if (not (or added removed))
                            (funcall done nil did)
                          (+my/calendar--set-guests
                           calendar id added removed
                           (lambda (why)
                             (funcall done (and why (format "%s guests not changed: %s" title why))
                                      (concat did (if added (format ", %s invited" (string-join added ", ")) "")
                                              (if removed (format ", %s no longer invited"
                                                                  (string-join removed ", "))
                                                "")))))))))
         (when moved
           (user-error "An event can't move to another calendar: create it there, and delete this one"))
         (if same
             (funcall guests)
           (+my/calendar-change-event
            (+my/calendar--entry-marker (plist-get calendar :id) id) event
            (lambda (why)
              (if why
                  (funcall done (format "%s not changed: %s" (plist-get before :title) why))
                (funcall guests)))))))
      ('delete
       (+my/calendar-delete-event
        (+my/calendar--entry-marker (plist-get plist :calendar) (plist-get plist :entry)) t
        (lambda (why)
          (funcall done (and why (format "%s not deleted: %s" title why))
                   (format "deleted %s (%s)" title (+my/calendar--when-text event))))))
      ('answer
       (+my/calendar--answer
        (plist-get before :calendar) (plist-get plist :entry) (plist-get event :answer)
        (lambda (why)
          (funcall done (and why (format "%s not answered: %s" title why))
                   (format "answered %s to %s; %s told" (plist-get event :answer) title
                           (or (plist-get event :organizer) "its organiser")))))))))

(defun +my/calendar-draft-push ()
  "Push this calendar draft to Google Calendar, as it is (you approve it)."
  (interactive)
  (+my/calendar-agent-push (buffer-name)))

;; ====== GUESTS AND ANSWERS, IN GOOGLE ======
;; org-gcal pushes an event's title, time, place and description, not its
;; guests: those asked of Google Calendar here, with the account's token
;; (got first, in the background), Google telling them (sendUpdates=all).

(defun +my/calendar--api-response ()
  "The HTTP response in this buffer: (CODE . DATA), DATA its JSON as
org-gcal reads it (plists, vectors), or nil."
  (require 'json)
  (save-excursion
    (goto-char (point-min))
    (cons (and (looking-at "HTTP/[0-9.]+ \\([0-9]+\\)") (string-to-number (match-string 1)))
          (and (re-search-forward "\r?\n\r?\n" nil t)
               (ignore-errors
                 (let ((json-object-type 'plist) (json-array-type 'vector))
                   (json-read-from-string
                    (decode-coding-string (buffer-substring-no-properties (point) (point-max)) 'utf-8))))))))

(defun +my/calendar--api-why (code data status)
  "Why Google Calendar refused a request: its answer (CODE, DATA), or
url.el's STATUS (not reached)."
  (if (null code)
      (+my/calendar--unreached status)
    (let ((said (plist-get (plist-get data :error) :message)))
      (format "Google Calendar refused it (%s%s)" code (if (stringp said) (concat ": " said) "")))))

(defun +my/calendar--api (account method url body callback)
  "METHOD to Google Calendar's URL with ACCOUNT's token, BODY (a plist, as
JSON; or nil), in the background: CALLBACK with nil and Google's answer
\(its DATA, as org-gcal reads it), or why not (a string)."
  (+my/calendar--fresh-token
   account
   (lambda (token &optional why)
     (if (not token)
         (funcall callback why)
       (let ((url-request-method method)
             (url-request-data (and body (encode-coding-string (json-encode body) 'utf-8)))
             (url-request-extra-headers
              `(("Authorization" . ,(concat "Bearer " token))
                ("Accept" . "application/json")
                ,@(and body '(("Content-Type" . "application/json"))))))
         (condition-case err
             (url-retrieve url
                           (lambda (status)
                             (let ((buffer (current-buffer)))
                               (pcase-let ((`(,code . ,data) (unwind-protect (+my/calendar--api-response)
                                                               (kill-buffer buffer))))
                                 (if (and code (<= 200 code 299))
                                     (funcall callback nil data)
                                   (funcall callback (+my/calendar--api-why code data status))))))
                           nil t t)
           (error (funcall callback (error-message-string err)))))))))

(defun +my/calendar--event-url (calendar-id event-id &optional query)
  "Google Calendar's URL of CALENDAR-ID's event EVENT-ID, QUERY after it."
  (concat (org-gcal-events-url calendar-id) "/" (url-hexify-string event-id) (if query (concat "?" query) "")))

(defun +my/calendar--update-local (calendar id data)
  "The event ID in CALENDAR's file as Google answered (DATA, as org-gcal
reads it): its guests, your answer, its ETag. Saved."
  (ignore-errors
    (let ((marker (+my/calendar--entry-marker (plist-get calendar :id) id)))
      (with-current-buffer (marker-buffer marker)
        (save-excursion
          (save-restriction
            (widen)
            (goto-char marker)
            (org-gcal--update-entry (plist-get calendar :id) data 'update-existing))))
      (+my/calendar--save-buffers)
      (+my/calendar-redraw))))

(defun +my/calendar--patch-attendees (calendar id change done)
  "CALENDAR's event ID's guests in Google, as CHANGE (a function of its
guests, a list of plists, returning the new list, or a string: why not)
says, Google telling them; then DONE with nil, or why not."
  (let ((account (plist-get calendar :account))
        (url (+my/calendar--event-url (plist-get calendar :id) (+my/calendar--event-id id))))
    (+my/calendar--api
     account "GET" url nil
     (lambda (why &optional data)
       (if why
           (funcall done why)
         (let ((attendees (funcall change (append (plist-get data :attendees) nil))))
           (if (stringp attendees)
               (funcall done attendees)
             (+my/calendar--api
              account "PATCH" (concat url "?sendUpdates=all") (list :attendees (vconcat attendees))
              (lambda (why &optional data)
                (unless why (+my/calendar--update-local calendar id data))
                (funcall done why))))))))))

(defun +my/calendar--set-guests (calendar id invite remove done)
  "CALENDAR's event ID (org-gcal's): INVITE (addresses) invited, REMOVE no
longer, in Google, Google telling them; then DONE with nil, or why not."
  (if (string-empty-p id)
      (funcall done "Google gave the event no id")
    (+my/calendar--patch-attendees
     calendar id
     (lambda (attendees)
       (append (seq-remove (lambda (attendee) (member-ignore-case (plist-get attendee :email) remove)) attendees)
               (mapcar (lambda (guest) (list :email guest))
                       (seq-remove (lambda (guest)
                                     (seq-find (lambda (attendee)
                                                 (string-equal-ignore-case (plist-get attendee :email) guest))
                                               attendees))
                                   invite))))
     done)))

(defun +my/calendar--answer (calendar id answer done)
  "Your ANSWER (accepted, declined, tentative) to CALENDAR's event ID, in
Google, its organiser told; then DONE with nil, or why not."
  (+my/calendar--patch-attendees
   calendar id
   (lambda (attendees)
     (if-let* ((self (seq-find (lambda (attendee) (eq (plist-get attendee :self) t)) attendees)))
         (mapcar (lambda (attendee)
                   (if (eq attendee self) (plist-put (copy-sequence attendee) :responseStatus answer) attendee))
                 attendees)
       "you aren't one of its guests in Google Calendar"))
   done))
