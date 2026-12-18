;;; $DOOMDIR/config/calendar/view.el -*- lexical-binding: t; -*-
;; The calendar's view: Org's agenda files that exist, the grid fitted to its
;; window (see config/calendar.el). Loaded from config/calendar.el.

(defvar calfw-component)
(defvar org-agenda-skip-unavailable-files)
(declare-function org-agenda-files "org")
(declare-function calfw-component-dest "calfw")
(declare-function calfw-dest-width "calfw")
(declare-function calfw-dest-height "calfw")
(declare-function calfw-default-window-dims "calfw")
(declare-function calfw-refresh-calendar-buffer "calfw")
(declare-function +calendar/open-calendar "calendar/autoload") ; Doom's :app calendar

;; ORG'S AGENDA FILES
(defun +my/calendar--missing-files ()
  "Org's agenda files (`org-agenda-files', a folder's files) that don't exist."
  (require 'org-agenda)
  (let ((org-agenda-skip-unavailable-files nil))
    (seq-remove #'file-exists-p (org-agenda-files nil 'ifmode))))

(defun +my/calendar-open-calendar ()
  "Doom's view of the calendar (`+calendar/open-calendar'), in the selected
window: Org's agenda in calfw's grid, today selected. Agenda files that don't
exist left out, said: not asked about."
  (let ((missing (+my/calendar--missing-files)))
    (let ((org-agenda-skip-unavailable-files t))
      (+calendar/open-calendar))
    (when missing
      (message "Calendar: %s not there: no events from %s"
               (mapconcat #'abbreviate-file-name missing ", ")
               (if (cdr missing) "them" "it")))))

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
  "The calendar's grid in WINDOW drawn again to WINDOW's size, unless it is."
  (when (and (window-live-p window)
             (local-variable-p 'calfw-component (window-buffer window))
             (not (+my/calendar--fits-p window)))
    (with-selected-window window
      (calfw-refresh-calendar-buffer))))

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
