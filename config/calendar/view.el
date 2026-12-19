;;; $DOOMDIR/config/calendar/view.el -*- lexical-binding: t; -*-
;; The calendar's view: a tab in the window you're in; Org's agenda files
;; that exist, their TODO keywords known; each calendar in its colour, there
;; and in Org's agenda; evil and the tab line in its buffers, the grid fitted
;; to its window (see config/calendar.el). Loaded from config/calendar.el.

(defvar calfw-component)
(defvar calfw-calendar-buffer-name)
(defvar calfw-org-schedule-map)
(defvar org-agenda-skip-unavailable-files)
(declare-function org-agenda-files "org")
(declare-function org-agenda-prepare-buffers "org-agenda")
(declare-function org-get-at-bol "org")
(declare-function calfw-component-dest "calfw")
(declare-function calfw-dest-width "calfw")
(declare-function calfw-dest-height "calfw")
(declare-function calfw-default-window-dims "calfw")
(declare-function calfw-refresh-calendar-buffer "calfw")
(declare-function calfw-open-calendar-buffer "calfw")
(declare-function calfw-navi-goto-today-command "calfw")
(declare-function calfw-cp-get-component "calfw")
(declare-function calfw-cp-set-contents-sources "calfw")
(declare-function make-calfw-source "calfw")
(declare-function calfw-org--schedule-period-to-calendar "calfw-org")
(declare-function calfw-org--schedule-sorter "calfw-org")
(declare-function +my/calendar-calendars "sync")
(declare-function +my/calendar-sync "sync")

;; ORG'S AGENDA FILES
;; Their TODO keywords known first, as Org's agenda knows them: calfw draws
;; them in their colours only then, and said "Warning: open org-agenda buffer
;; first." each time it opened.
(defun +my/calendar--agenda-files ()
  "Org's agenda files (`org-agenda-files', a folder's files), those that
don't exist too."
  (require 'org-agenda)
  (let ((org-agenda-skip-unavailable-files nil))
    (org-agenda-files nil 'ifmode)))

(defun +my/calendar-open-calendar ()
  "The calendar, in the selected window: Org's agenda and Google Calendar's
calendars (each in its colour) in calfw's grid, as Doom's view draws Org's
agenda, today selected, its TODO keywords in their colours; then synced
with Google, quietly. Agenda files that don't exist left out, said: not
asked about. A command: Doom calls it so."
  (interactive)
  (require 'calfw-org)
  (let* ((files (+my/calendar--agenda-files))
         (missing (seq-remove #'file-exists-p files)))
    (let ((org-agenda-skip-unavailable-files t))
      (org-agenda-prepare-buffers (seq-difference files missing))
      (calfw-open-calendar-buffer :contents-sources (+my/calendar--sources 'reread)
                                  :view 'month
                                  :custom-map calfw-org-schedule-map
                                  :sorter #'calfw-org--schedule-sorter)
      (calfw-navi-goto-today-command))
    (when missing
      (message "Calendar: %s not there: no events from %s"
               (mapconcat #'abbreviate-file-name missing ", ")
               (if (cdr missing) "them" "it")))
    (+my/calendar-sync 'quiet)))

;; A TAB IN THE WINDOW YOU'RE IN
;; Doom's =calendar (SPC o k) switched to a workspace of its own, *calendar*,
;; the calendar alone there. It opens in the selected window instead, a tab
;; there (what you were on another, behind it), as Beads' issues do (SPC o
;; i); shown in a window already: that window. Shown first, then drawn:
;; calfw draws its grid to the size of the window showing it; open already,
;; drawn again to fit the window it's shown in now. Drawing it failing, its
;; empty buffer closed, the window back to what it showed. Innermost of
;; =calendar's advice: one around it (tiling's, the calendar one of its
;; applications) decides first.
(defvar +calendar-open-function)

(defun +my/calendar-open-a ()
  "Doom's =calendar: the calendar in the selected window, a tab there; shown
in a window already, that window (see above)."
  (require 'calfw)
  (let* ((buffer (get-buffer-create calfw-calendar-buffer-name))
         (open (with-current-buffer buffer (derived-mode-p 'calfw-calendar-mode))))
    (cond
     ((and open (get-buffer-window buffer))
      (select-window (get-buffer-window buffer)))
     (open
      (pop-to-buffer-same-window buffer)
      (+my/calendar-fit (selected-window)))
     (t
      (pop-to-buffer-same-window buffer)
      (let ((drawn nil))
        (unwind-protect
            (progn (call-interactively +calendar-open-function)
                   (setq drawn t))
          (unless drawn
            (kill-buffer buffer))))))))

(advice-add '=calendar :override #'+my/calendar-open-a '((depth . 100)))

;; EACH CALENDAR'S COLOUR
;; The theme's (`+my/calendar-colours'), as it is when they're drawn: a
;; theme loaded since, its colours the next time. In their files' order, not
;; the order they're known in (a sync puts an account's last).

(defun +my/calendar--colours (calendars)
  "CALENDARS' colours: an alist (FILE . COLOUR), FILE a calendar's file
\(expanded); in their files' order, each the next of `+my/calendar-colours'
\(an ANSI face's foreground, the theme's), from the first again after the
last."
  (require 'ansi-color)                 ; its faces: loaded when first used
  (seq-map-indexed
   (lambda (file index)
     (let ((name (nth (% index (length +my/calendar-colours)) +my/calendar-colours)))
       (cons file (face-foreground (intern (concat "ansi-color-" name)) nil 'default))))
   (sort (mapcar (lambda (calendar) (expand-file-name (plist-get calendar :file))) calendars)
         #'string<)))

;; ITS SOURCES: ORG'S AGENDA, EACH CALENDAR
;; Each calendar's file a source of its own, in its colour; Org's agenda
;; (those files left out of it) one more, in the text's colour (Doom's look).
;; Each reads its files as it's drawn: one made since (a sync), there.

(defun +my/calendar--draw-files (files)
  "A source's data: FILES' items between two dates, those of FILES that
exist (FILES a list, or a function returning one)."
  (lambda (begin end)
    (calfw-org--schedule-period-to-calendar
     (seq-filter #'file-exists-p (if (functionp files) (funcall files) files))
     begin end)))

(defun +my/calendar--sources (&optional reread)
  "The calendar's sources: Org's agenda, then each calendar (its files
read again with REREAD)."
  (let* ((calendars (+my/calendar-calendars reread))
         (colours (+my/calendar--colours calendars)))
    (cons (make-calfw-source
           :name "org-agenda" :color (face-foreground 'default nil t)
           :data (+my/calendar--draw-files
                  (lambda ()
                    (seq-remove (lambda (file) (assoc (expand-file-name file) colours))
                                (+my/calendar--agenda-files)))))
          (mapcar (lambda (calendar)
                    (make-calfw-source :name (plist-get calendar :name)
                                       :color (cdr (assoc (expand-file-name (plist-get calendar :file)) colours))
                                       :data (+my/calendar--draw-files (list (plist-get calendar :file)))))
                  calendars))))

;; THE DAY KEPT
;; calfw draws its grid again clearing it (`calfw-refresh-calendar-buffer'),
;; point left at its end, on the legend (RET there hides a calendar); calfw's
;; own going back to a day (`calfw-cp-goto-date') moves point in the
;; selected window's buffer when no window shows the calendar. The day
;; selected before is selected after: in the window it's drawn in, and in
;; those that showed it last, where it's shown again (its tab behind
;; another).
(declare-function calfw-cursor-to-nearest-date "calfw")
(declare-function calfw--find-by-date "calfw")

(defun +my/calendar--draw (&optional no-resize)
  "The calendar's grid, the current buffer, drawn again
\(`calfw-refresh-calendar-buffer', NO-RESIZE its): the day at point before
\(the selected window's, if it shows it), at point after."
  (let ((day (calfw-cursor-to-nearest-date))
        (component (calfw-cp-get-component)))
    (calfw-refresh-calendar-buffer no-resize)
    (when-let* ((position (and day (calfw--find-by-date (calfw-component-dest component) day))))
      (goto-char position)
      (dolist (window (window-list-1 nil nil t))
        (when-let* ((shown (assq (current-buffer) (window-prev-buffers window))))
          (set-marker (nth 2 shown) position))))))

;; DRAWN AGAIN
;; After a sync (its events changed), and on gr: its sources again (a
;; calendar added), the grid drawn again, where it is, the day kept.

(defun +my/calendar-redraw ()
  "The calendar drawn again, if it's open: its sources, then its grid (in
its window, if it's shown)."
  (when-let* ((buffer (and (boundp 'calfw-calendar-buffer-name)
                           (get-buffer calfw-calendar-buffer-name))))
    (with-current-buffer buffer
      (when-let* ((component (calfw-cp-get-component t)))
        (calfw-cp-set-contents-sources component (+my/calendar--sources 'reread))
        (let ((org-agenda-skip-unavailable-files t))
          (if-let* ((window (get-buffer-window buffer t)))
              (with-selected-window window
                (+my/calendar--draw))
            (+my/calendar--draw t)))))))

(defun +my/calendar-refresh ()
  "gr in the calendar: drawn again now, then synced with Google, drawn
again once it is."
  (interactive)
  (+my/calendar-redraw)
  (+my/calendar-sync))

;; EACH CALENDAR'S COLOUR IN ORG'S AGENDA
;; Its events' lines in its colour, as the calendar shows them.

(defun +my/calendar-agenda-colours-h ()
  "In Org's agenda: each calendar's events in its colour."
  (let ((colours (+my/calendar--colours (+my/calendar-calendars))))
    (when colours
      (save-excursion
        (goto-char (point-min))
        (while (not (eobp))
          (when-let* ((marker (or (org-get-at-bol 'org-hd-marker) (org-get-at-bol 'org-marker)))
                      (buffer (marker-buffer marker))
                      (file (buffer-file-name buffer))
                      (colour (cdr (assoc (expand-file-name file) colours))))
            (let ((inhibit-read-only t))
              (add-face-text-property (line-beginning-position) (line-end-position)
                                      (list :foreground colour))))
          (forward-line 1))))))

(add-hook 'org-agenda-finalize-hook #'+my/calendar-agenda-colours-h)

;; EVIL'S STATE IN ITS BUFFERS
;; calfw's modes (the grid's, a day's items') aren't made by
;; `define-derived-mode': nothing runs `after-change-major-mode-hook' as one
;; starts, so evil wasn't set up there, Doom's keys (motion state's) not
;; there either: no evil (Doom's =calendar), or normal state's (a buffer
;; shown before it was the calendar's, as tiling shows it), q recording a
;; macro.
(declare-function evil-initialize "evil-core")

(defun +my/calendar-evil-h ()
  "In the calendar's buffers: evil set up, in its state for them (Doom's
motion state, its keys there)."
  (when (bound-and-true-p evil-mode)
    (evil-initialize)))

(add-hook 'calfw-calendar-mode-hook #'+my/calendar-evil-h)
(add-hook 'calfw-details-mode-hook #'+my/calendar-evil-h)

;; THE TAB LINE IN ITS BUFFERS
;; The same: `global-tab-line-mode' never turned the tab line on there, so
;; the calendar's tab (SPC o k) took its whole window, the window's tabs
;; gone while it was shown. On as that mode turns it on in any buffer, its
;; exclusions kept; a day's items, a popup, none (config/editor/tabs.el).
;; Drawn again (gr, a sync, its window resized), calfw keeps its buffer's
;; mode: the tab line stays.
(declare-function tab-line-mode--turn-on "tab-line")

(defun +my/calendar-tab-line-h ()
  "In the calendar's buffers: the tab line on, as `global-tab-line-mode'
turns it on in any buffer (its exclusions kept)."
  (when (bound-and-true-p global-tab-line-mode)
    (tab-line-mode--turn-on)))

(add-hook 'calfw-calendar-mode-hook #'+my/calendar-tab-line-h)
(add-hook 'calfw-details-mode-hook #'+my/calendar-tab-line-h)

;; THE GRID FITTED TO ITS WINDOW
(defvar +my/calendar--fit-timer nil
  "The timer drawing the calendar's grid again, its window resized.")

(defun +my/calendar--fits-p (window)
  "Non-nil if the calendar's grid in WINDOW is drawn to WINDOW's size."
  (let ((dest (calfw-component-dest (buffer-local-value 'calfw-component (window-buffer window))))
        (dims (calfw-default-window-dims window)))
    (and (eql (calfw-dest-width dest) (car dims))
         (eql (calfw-dest-height dest) (cdr dims)))))

(defun +my/calendar-fit (window)
  "The calendar's grid in WINDOW drawn again to WINDOW's size, unless it is;
the day selected kept."
  (when (and (window-live-p window)
             (local-variable-p 'calfw-component (window-buffer window))
             (not (+my/calendar--fits-p window)))
    (with-selected-window window
      (+my/calendar--draw))))

(defun +my/calendar-fit-h (window)
  "WINDOW, showing the calendar, changed size (`window-size-change-functions'):
its grid drawn again once it stays so `+my/calendar-fit-delay' seconds."
  (when (timerp +my/calendar--fit-timer)
    (cancel-timer +my/calendar--fit-timer))
  (setq +my/calendar--fit-timer
        (run-with-timer +my/calendar-fit-delay nil #'+my/calendar-fit window)))

(defun +my/calendar-fit-setup-h ()
  "In the calendar: its grid fitted to its window as that changes size."
  (add-hook 'window-size-change-functions #'+my/calendar-fit-h nil t))

(add-hook 'calfw-calendar-mode-hook #'+my/calendar-fit-setup-h)
