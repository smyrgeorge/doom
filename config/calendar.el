;;; $DOOMDIR/config/calendar.el -*- lexical-binding: t; -*-
;; The calendar: Doom's :app calendar module (init.el), calfw's grid of Org's
;; agenda. Loaded from config.el; its code is in config/calendar/
;; (docs/calendar.md).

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

;; ====== KEY BINDINGS ======

;; SPC o k: the calendar (Doom gives it no key; SPC o c is your agent).
(map! :leader :desc "Calendar" "o k" #'=calendar)

;; ====== CODE ======

(load! "calendar/view")
