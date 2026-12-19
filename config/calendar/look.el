;;; $DOOMDIR/config/calendar/look.el -*- lexical-binding: t; -*-
;; The calendar's top bar, its buttons the theme's, and its legend of
;; calendars in even columns (see ITS TOP BAR, ITS LEGEND in
;; config/calendar.el): drawn instead of calfw's own. Loaded from
;; config/calendar.el.

(defvar calfw-toolbar-buttons)
(declare-function calfw-navi-prev-view "calfw")
(declare-function calfw-navi-next-view "calfw")
(declare-function calfw-cp-get-component "calfw")
(declare-function calfw-cp-set-view "calfw")
(declare-function calfw-component-model "calfw")
(declare-function calfw-source-name "calfw")
(declare-function calfw-source-color "calfw")
(declare-function calfw-source-hidden "calfw")
(declare-function calfw-make-fg-color "calfw")
(declare-function calfw--model-get-contents-sources "calfw")
(declare-function calfw-event-mouse-click-toggle-calendar "calfw")
(declare-function calfw-event-toggle-calendar "calfw")
(declare-function nerd-icons-mdicon "nerd-icons")

;; THE TOP BAR
;; Its two sides: before / after (side by side, one bar) and Today on the
;; left, the views on the right, a space between two buttons, their right
;; edge at the grid's (WIDTH, a space aligned to it: a Nerd icon a little
;; wider than a column moves nothing).

(defun +my/calendar--icon (name text)
  "Nerd icon NAME (a Material Design one), in a graphic frame with Nerd
icons loaded; else TEXT."
  (or (and (display-graphic-p) (fboundp 'nerd-icons-mdicon)
           (ignore-errors (nerd-icons-mdicon name :height 1.0 :v-adjust 0)))
      text))

(defun +my/calendar--button (label command &optional on help)
  "A button of the top bar: LABEL, padded, COMMAND run when it's clicked;
ON, the one chosen (the view shown); HELP its tooltip."
  (let ((text (concat " " label " "))
        (map (make-sparse-keymap)))
    (define-key map [mouse-1] command)
    ;; Appended: a Nerd icon keeps its font.
    (add-face-text-property 0 (length text)
                            (if on '+my/calendar-button-on '+my/calendar-button)
                            t text)
    (add-text-properties 0 (length text)
                         `(keymap ,map pointer hand help-echo ,help
                                  ;; Its own (a new list): buttons side by
                                  ;; side aren't highlighted as one.
                                  mouse-face ,(and (not on) (list 'highlight)))
                         text)
    text))

(defun +my/calendar--toolbar-button (button view short)
  "BUTTON of `calfw-toolbar-buttons', (TITLE . COMMAND) or (TITLE :view
VIEW), as calfw draws it; VIEW the one shown. SHORT: a view by its title's
first letter (its key)."
  (pcase-let ((`(,title . ,command) button))
    (if (eq (car-safe command) :view)
        (let ((to (cadr command)))
          (+my/calendar--button (if short (substring title 0 1) title)
                                (lambda ()
                                  (interactive)
                                  (calfw-cp-set-view (calfw-cp-get-component) to))
                                (eq view to)
                                (and short title)))
      (+my/calendar--button title command))))

(defun +my/calendar--toolbar-parts (view short)
  "The top bar's sides, (LEFT . RIGHT), VIEW shown; SHORT, see
`+my/calendar--toolbar-button'."
  (let ((unit (alist-get view '((day . "day") (week . "week") (two-weeks . "two weeks"))
                         "month")))
    (cons (concat " "
                  (+my/calendar--button (+my/calendar--icon "nf-md-chevron_left" "‹")
                                        #'calfw-navi-prev-view nil (format "The %s before" unit))
                  (+my/calendar--button (+my/calendar--icon "nf-md-chevron_right" "›")
                                        #'calfw-navi-next-view nil (format "The %s after" unit))
                  (mapconcat (lambda (button)
                               (concat " " (+my/calendar--toolbar-button button view short)))
                             (car calfw-toolbar-buttons)))
          (mapconcat (lambda (button) (+my/calendar--toolbar-button button view short))
                     (cdr calfw-toolbar-buttons)
                     " "))))

(defun +my/calendar-toolbar-a (width view)
  "calfw's top bar (`calfw--render-toolbar'), WIDTH columns wide, VIEW
shown: the theme's buttons (see ITS TOP BAR in config/calendar.el)."
  (let ((parts (+my/calendar--toolbar-parts view nil)))
    (when (> (+ (string-width (car parts)) 1 (string-width (cdr parts))) width)
      (setq parts (+my/calendar--toolbar-parts view t)))
    (let* ((right (string-width (cdr parts)))
           (gap (max 1 (- width (string-width (car parts)) right))))
      (truncate-string-to-width
       (concat (car parts)
               (propertize (make-string gap ?\s)
                           'display `(space :align-to ,(max 0 (- width right))))
               (cdr parts))
       width))))

(advice-add 'calfw--render-toolbar :override #'+my/calendar-toolbar-a)

;; THE LEGEND
;; A calendar a square and its name, in even columns: as many as fit (at
;; most one each), then the fewest rows they need, and as many columns as
;; they take then, the last row the shortest. A column the widest name's
;; (at most `+my/calendar-legend-width') and a gap wide; the first's left
;; edge a day's text's.

(defconst +my/calendar--legend-gap 3
  "Columns between two calendars of the legend.")

(defun +my/calendar--legend-layout (sources width)
  "SOURCES' legend in WIDTH columns: (COLUMNS ROWS NAME-WIDTH), how many
calendars on a row, how many rows, the widest a name is."
  (let* ((count (max 1 (length sources)))
         (room (- width 1 2))           ; its margin, a square and its space
         (name-width (max 1 (min +my/calendar-legend-width room
                                 (apply #'max 0 (mapcar (lambda (source)
                                                          (string-width (or (calfw-source-name source) "")))
                                                        sources)))))
         (column (+ 2 name-width +my/calendar--legend-gap))
         (fit (max 1 (min count (/ (+ room 2 +my/calendar--legend-gap) column))))
         (rows (ceiling count (float fit))))
    (list (ceiling count (float rows)) rows name-width)))

(defvar +my/calendar--legend-map
  (let ((map (make-sparse-keymap)))
    (define-key map [mouse-1] #'calfw-event-mouse-click-toggle-calendar)
    (define-key map (kbd "RET") #'calfw-event-toggle-calendar)
    map)
  "On a calendar of the legend: a click or RET hides its events, or shows
them (calfw's commands).")

(defun +my/calendar--legend-item (source name-width)
  "SOURCE in the legend: a square in its colour (its events' in the grid),
then its name, at most NAME-WIDTH columns; hidden, an empty square, its name
struck through."
  (let* ((hidden (calfw-source-hidden source))
         (name (or (calfw-source-name source) ""))
         (colour (calfw-source-color source))
         (item (concat (propertize (if hidden "□" "■")
                                   'face (if colour
                                             (list :foreground (calfw-make-fg-color colour colour))
                                           'calfw-default-content-face))
                       " "
                       (propertize (truncate-string-to-width name name-width nil nil "…")
                                   'face (if hidden
                                             '+my/calendar-legend-hidden
                                           'calfw-default-content-face)))))
    (add-text-properties 0 (length item)
                         `(cfw:source ,source keymap ,+my/calendar--legend-map
                                      mouse-face ,(list 'highlight) pointer hand
                                      help-echo ,(format "%s: click (RET) to %s its events"
                                                         name (if hidden "show" "hide")))
                         item)
    item))

(defun +my/calendar-legend-a (width sources)
  "calfw's legend (`calfw--render-footer'), WIDTH columns wide: SOURCES in
even columns (see ITS LEGEND in config/calendar.el)."
  (pcase-let* ((`(,columns ,_ ,name-width) (+my/calendar--legend-layout sources width))
               (column (+ 2 name-width +my/calendar--legend-gap)))
    (mapconcat (lambda (row)
                 ;; Each padded to its column but the row's last.
                 (apply #'concat " "
                        (append (mapcar (lambda (item)
                                          (concat item (make-string (- column (string-width item)) ?\s)))
                                        (butlast row))
                                (last row))))
               (seq-partition (mapcar (lambda (source) (+my/calendar--legend-item source name-width))
                                      sources)
                              columns)
               "\n")))

(advice-add 'calfw--render-footer :override #'+my/calendar-legend-a)

;; ROOM FOR ITS ROWS
;; calfw leaves one line under the grid for its legend: its grid drawn a
;; line shorter for each row more, the calendar the height of its window.
;; The component being drawn known as it's drawn (its sources, the
;; legend's): calfw gives the grid's sizes its window alone.
(defvar +my/calendar--drawing nil
  "The calendar's component calfw is drawing, while it does.")

(defun +my/calendar--drawing-a (update component &rest args)
  "Around calfw's drawing of COMPONENT (`calfw--cp-update', UPDATE): it known
as `+my/calendar--drawing'."
  (let ((+my/calendar--drawing component))
    (apply update component args)))

(defun +my/calendar--legend-room-a (calc dest columns rows height-offset &rest args)
  "calfw's sizes of a grid (`calfw--calc-param', CALC): HEIGHT-OFFSET, the
lines around it, one more for each of the legend's rows after its first."
  (let* ((param (apply calc dest columns rows height-offset args))
         (sources (and +my/calendar--drawing
                       (calfw--model-get-contents-sources
                        (calfw-component-model +my/calendar--drawing))))
         (legend (if sources
                     (nth 1 (+my/calendar--legend-layout sources (alist-get 'total-width param)))
                   1)))
    (if (> legend 1)
        (apply calc dest columns rows (+ height-offset legend -1) args)
      param)))

(advice-add 'calfw--cp-update :around #'+my/calendar--drawing-a)
(advice-add 'calfw--calc-param :around #'+my/calendar--legend-room-a)

;; A TITLE CUT ON TO A SECOND LINE
;; calfw cuts an event's title at its day's width (…), and shares a day's
;; lines evenly between its events: none goes on to a second line on a busy
;; day (Doom's calendar breaks none). Each event its line first, in its
;; order; the day's lines left over to those cut, in order, each a second
;; line. The first ends at a word's end where one fits (else in its word),
;; the second has the rest, cut (…) if it's longer still, its tooltip the
;; whole title. No line left: cut as calfw cuts. A period's bar (an event
;; of several days) is a day's width already: as calfw draws it.
(declare-function calfw--render-add-item-separator-sign "calfw")

(defun +my/calendar--two-lines (line width)
  "LINE, wider than WIDTH columns, on two: its first WIDTH columns at most,
ending at a word's end where one does, then the rest."
  (let* ((fit (length (truncate-string-to-width line width)))
         (space (cl-position ?\s line :end (1+ fit) :from-end t))
         (end (if (and space (> space 0)) space fit))
         (rest (string-trim-left (substring line end))))
    (when (and (> (string-width rest) width)
               (not (get-text-property 0 'help-echo rest)))
      (put-text-property 0 (length rest) 'help-echo (substring-no-properties line) rest))
    (list (string-trim-right (substring line 0 end)) rest)))

(defun +my/calendar-break-lines-a (lines cell-width cell-height)
  "calfw's LINES of a day (`calfw--render-break-lines') in CELL-HEIGHT lines
CELL-WIDTH columns wide: each its own, those left over to the lines cut,
in order, each a second line (see A TITLE CUT ON TO A SECOND LINE)."
  (let ((spare (- cell-height (length lines))))
    (cl-loop for (line . more) on lines
             for rows = (if (and (> spare 0) (> (string-width line) cell-width))
                            (progn (cl-decf spare)
                                   (+my/calendar--two-lines line cell-width))
                          (list line))
             ;; calfw's line under each event but the last (no colour in
             ;; Doom's look: none shown).
             when more do (calfw--render-add-item-separator-sign rows)
             append rows)))

(advice-add 'calfw--render-break-lines :override #'+my/calendar-break-lines-a)
