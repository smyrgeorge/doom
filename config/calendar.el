;;; $DOOMDIR/config/calendar.el -*- lexical-binding: t; -*-
;; The calendar: Doom's :app calendar module (init.el), calfw's grid of Org's
;; agenda; Google Calendar's sign-in. Loaded from config.el; its code is in
;; config/calendar/ (docs/calendar.md).

;; ====== VARIABLES ======

;; THE CALENDAR (SPC o k)
;; Doom's =calendar: a month of Org's agenda (`org-agenda-files': its
;; scheduled items, deadlines, timestamps), today selected. In a pane of its
;; own, where tiling puts it (config/tiling/apps.el), the calendar being one
;; of tiling's applications (chosen in config.el); left out of them, in
;; Doom's *calendar* workspace. In it Doom's keys: h / j / k / l a day / a
;; week, < / > a month, t today, D / W / T / M a day / week / two weeks /
;; month, RET a day's items, gr drawn again; q closes it.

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

;; ====== KEY BINDINGS ======

;; SPC o k: the calendar (Doom gives it no key; SPC o c is your agent).
(map! :leader :desc "Calendar" "o k" #'=calendar)

;; ====== CODE ======

(load! "calendar/view")
(load! "calendar/google")
