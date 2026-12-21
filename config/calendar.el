;;; $DOOMDIR/config/calendar.el -*- lexical-binding: t; -*-
;; The calendar: Doom's :app calendar module (init.el), calfw's grid of Org's
;; agenda; Google Calendar's events there and in Org's agenda, both ways
;; (org-gcal). Loaded from config.el; its code is in config/calendar/
;; (docs/calendar.md).

;; ====== VARIABLES ======

;; THE CALENDAR (SPC o k)
;; Doom's =calendar: a month of Org's agenda (`org-agenda-files': its
;; scheduled items, deadlines, timestamps) and of Google Calendar's events,
;; each calendar in its colour, today selected. A tab in the window you're
;; in, as Beads' issues are (SPC o i), not Doom's *calendar* workspace; shown
;; in a window already: that window (config/calendar/view.el). One of
;; tiling's applications (chosen in config.el): in a pane of its own instead
;; (config/tiling/apps.el). In it Doom's keys: h / j / k / l a day / a week,
;; < / > a month, t today, D / W / T / M a day / week / two weeks / month,
;; RET a day's items; q closes it, its tab. Its own: gr synced, drawn again
;; (the day selected kept, as by a sync, its window resized); c / e / x an
;; event (below).

;; ORG'S AGENDA FILES (config/calendar/view.el)
;; Those that don't exist (`org-directory' not made yet) left out, said, not
;; asked about: Org would ask, for each, whether to remove it from
;; `org-agenda-files' (and save that). The files are read as it opens: one
;; made after, shown once it's opened again.
(setq +calendar-open-function #'+my/calendar-open-calendar)

;; ITS LOOK
;; doom-one's colours (the theme has calfw's faces), Doom's frame of lines;
;; no line under each of a day's items but its last: Doom's look, which sets
;; calfw's old name for it (`calfw-face-item-separator-color'), not its own.
(setq calfw-item-separator-color-face nil)

;; ITS TOP BAR (config/calendar/look.el)
;; calfw's buttons ([ < ] [ > ] [Today], [Day] ... [Month]) were bracketed
;; text on a band of its own blue: each a button of the theme's instead, its
;; label in the text's colour on the selection's grey (doom-one's), the view
;; shown in the theme's highlight (its blue), the one under the mouse too.
;; Before / after Nerd's chevrons (‹ / › in a terminal, or without Nerd
;; icons); the views on the right, their right edge the grid's. In a window
;; too narrow for them, the views by their keys' letters (D W T M). A click
;; does what calfw's did; the keys are the calendar's (above).
(defface +my/calendar-button '((t :inherit secondary-selection))
  "A button of the calendar's top bar.")

(defface +my/calendar-button-on '((t :inherit highlight :weight bold))
  "The calendar's top bar: the view shown.")

;; ITS LEGEND (config/calendar/look.el)
;; Under the grid, each calendar a square in its colour (its events' in the
;; grid) and its name, in even columns: on one row if they fit, else on as
;; few rows as they need, as many on each. A name longer than
;; `+my/calendar-legend-width' shortened (…), whole in its tooltip. A click
;; on one (RET on it) hides its events, its square then empty and its name
;; struck through; again, shows them. The grid drawn to leave its rows room:
;; the calendar fits its window, its legend too.
(defvar +my/calendar-legend-width 32
  "The widest a calendar's name is in the calendar's legend, in columns:
a longer one shortened.")

(defface +my/calendar-legend-hidden '((t :inherit shadow :strike-through t))
  "The calendar's legend: a calendar whose events are hidden.")

;; AN EVENT'S TITLE (config/calendar/look.el)
;; Wider than its day: cut (…), as calfw cuts it; its day with lines to
;; spare (those left once each of its events has one), on to a second line
;; instead, its words whole where they fit, the events cut taking those
;; lines in their order. A busy day: each event a line, as many as fit (its
;; count, (6), says how many it has). In each view: a month, a week, two
;; weeks, a day. calfw's line breakers (Doom's: none) not used.

;; EACH CALENDAR'S COLOUR (config/calendar/view.el)
;; The theme's, as the crew's agents get theirs (agent-workspace): its ANSI
;; faces' foregrounds (doom-one's blue, magenta, green...), clear on its
;; background and far apart; not Google's, pale and alike. The calendars in
;; their files' order (by their ids), each the next colour, from the first
;; again after the last: the same every time. In the grid, its legend and
;; Org's agenda; Org's agenda's own items in the text's colour.
(defvar +my/calendar-colours '("blue" "magenta" "green" "yellow" "cyan" "red")
  "The calendars' colours, in the order they're given: the theme's ANSI
faces (`ansi-color-blue'...), their foreground.")

;; THE GRID (config/calendar/view.el)
;; calfw draws its grid to the size of its window as it opens: its window
;; changing size after (a pane opened beside it, SPC w ] / [), drawn again to
;; fit it, once it stops changing.
(defvar +my/calendar-fit-delay 0.2
  "Seconds the calendar's window stays the same size before its grid is
drawn again to fit it.")

;; GOOGLE CALENDAR'S SIGN-IN (config/calendar/google.el)
;; Each Google account signs in once: M-x +my/calendar-sign-in, its address
;; (the email's accounts offered), Google's sign-in in the browser. With your
;; Google Cloud client, the email's (its project with the Google Calendar API
;; on, the calendar's scope on its consent screen: docs/calendar.md), read
;; from its file each time it's needed, never copied. Then Google Calendar
;; asked, to check it answers: if it doesn't, said why (the API off, the
;; permission not given). Again once its sign-in expired, or was revoked:
;; what uses it says so; the browser never opens by itself. Each account's
;; token in the system's keyring (config/emacs/keyring.el), never a file (no
;; GPG file, as org-gcal's sign-in would keep); its hour's access token in
;; memory only. The email's sign-ins are lieer's own, left alone: Gmail's
;; only.
(defvar +my/calendar-client-secret nil
  "Your Google Cloud OAuth client's file (a Desktop app's JSON), which the
calendar signs in with; nil: the email's, `+my/email-client-secret'.")

(defvar +my/calendar-google-scope "https://www.googleapis.com/auth/calendar"
  "What signing in asks Google for: your calendars and their events, read
and changed.")

;; GOOGLE CALENDAR'S EVENTS (config/calendar/sync.el)
;; Each account's calendars, those you show in Google Calendar (checked in
;; its list), each in an Org file of its own in `+my/calendar-directory', its
;; events there (org-gcal's: a month back, two ahead), in Org's agenda and
;; the calendar, each calendar in its colour (above). Synced in the
;; background: as the calendar opens, on gr there, and every
;; `+my/calendar-sync-interval' seconds; Emacs never waits for Google (each
;; account's token got first, then each calendar's events). A failure said:
;; which account, why; again from the timer only when it changed. An account
;; never signed in left out (the timer's and the calendar's opening say
;; nothing of it; gr does). A sync that brings nothing new leaves the
;; calendars' files as they were, the calendar as drawn; an event you
;; archive isn't followed to its archive (changed in Google, it's back in
;; its calendar's file).
(defvar +my/calendar-accounts nil
  "The Google accounts whose calendars are synced: their addresses; nil: the
email's (`+my/email-accounts').")

(defvar +my/calendar-directory "calendar/"
  "Where each calendar's Org file is kept: a folder, in `org-directory' if
relative. In Org's agenda (`org-agenda-files').")

(defvar +my/calendar-sync-interval 900
  "Seconds between syncs in the background (the first a minute after Emacs
starts); nil: none.")

;; org-gcal (config/calendar/sync.el, events.el) as the calendar uses it:
;; - its client's id and secret: never these, the email's client (its file),
;;   given by config/calendar/google.el; set only so org-gcal doesn't warn
;;   as it loads that they aren't;
;; - nothing said by org-gcal itself (the calendar says what happened);
;; - past events kept where they are (no archive files beside them);
;; - an event deleted in Google Calendar: gone in Emacs too, never asked (a
;;   sync runs in the background);
;; - an event pushed to Google by the calendar's commands only (new, change,
;;   delete): never by a sync.
(setq org-gcal-client-id "not-this-one"
      org-gcal-client-secret "not-this-one"
      org-gcal-notify-p nil
      org-gcal-auto-archive nil
      org-gcal-remove-api-cancelled-events t
      org-gcal-managed-create-from-entry-mode "gcal")

;; EVENTS FROM EMACS (config/calendar/events.el)
;; In the calendar: c a new event (on the day selected), e the event at
;; point changed, x deleted (asked first); in Org's agenda or an event's Org
;; file, the same commands (M-x +my/calendar-new-event, -change-event,
;; -delete-event). Each pushed to Google at once, in the background: said
;; when it's there, or why not (the event then as it was).
(defvar +my/calendar-default-duration "1:00"
  "A new event's length, offered: hours:minutes.")

;; FOR YOUR AGENTS (config/calendar/agent.el, reading.el, drafts.el;
;; skills/calendar/)
;; Sessions are told your calendar is there (how many calendars, not which),
;; once one's synced: read with cmd/calendar (the calendar skill:
;; /doom-calendar), which Emacs answers in JSON from the calendars' files (a
;; day, a week, a range, a search, an event, the free slots between two
;; times), never Google; syncing stays Emacs's. Each event's guests are kept
;; there too (ORGANIZER, ATTENDEES, your RESPONSE: Google's, as org-gcal
;; writes the event). An agent adds, changes, deletes or answers an event as
;; a draft, made in Emacs without a window, shows it to you (its Agent UI
;; canvas: a confirm saying its calendar, title, when and how long, where,
;; who's invited, its description; a change before and after; who Google
;; tells), and pushes it only once you approve it (`+my/calendar-agent-push';
;; `+my/calendar-agent-discard' your cancel; Edit in Emacs opening it, C-c
;; C-c there pushing it yourself). Inviting people and answering an
;; invitation (Google telling them, sendUpdates=all) only so. Org-gcal's own
;; commands and the calendar's are always asked
;; (config/agent-shell/permissions.el).

;; ====== KEY BINDINGS ======

;; SPC o k: the calendar (Doom gives it no key; SPC o c is your agent).
(map! :leader :desc "Calendar" "o k" #'=calendar)

;; In the calendar (its grid and a day's items): c a new event, e the event
;; at point changed, x deleted; gr synced with Google, drawn again.
(map! :after calfw
      :map calfw-calendar-mode-map
      :m "c"  #'+my/calendar-new-event
      :m "e"  #'+my/calendar-change-event
      :m "x"  #'+my/calendar-delete-event
      :m "gr" #'+my/calendar-refresh
      :map calfw-details-mode-map
      :m "c"  #'+my/calendar-new-event
      :m "e"  #'+my/calendar-change-event
      :m "x"  #'+my/calendar-delete-event)

;; ====== CODE ======

(load! "calendar/view")
(load! "calendar/look")
(load! "calendar/google")
(load! "calendar/sync")
(load! "calendar/events")
(load! "calendar/reading")
(load! "calendar/drafts")
(load! "calendar/agent")
