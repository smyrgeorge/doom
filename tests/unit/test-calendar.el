;;; tests/unit/test-calendar.el -*- lexical-binding: t; -*-
;; config/calendar.el: Doom's :app calendar, calfw's grid of Org's agenda.
;; SPC o k (a key Doom leaves free) opens it as a tab in the window you're
;; in (config.el leaves it out of tiling's applications), no new pane, no
;; workspace, drawn to that window, the window's tab line there (calfw's
;; mode runs no `after-change-major-mode-hook'); again: there, or the window
;; showing it; q closes its tab; failing to draw, the window back to what it
;; showed. One of tiling's applications (config/tiling/apps.el): in a pane
;; of its own, again: that pane; q closes it, its pane too; failing to draw,
;; no empty pane. Evil's motion state in its buffers, Doom's keys there.
;; Org's agenda files that don't exist left out, said, never asked about;
;; TODO keywords in their colours; no line under a day's items. Its top bar
;; the theme's buttons, the view shown chosen, each doing what calfw's did;
;; its legend in even columns, a square in each calendar's colour, long
;; names shortened, RET or a click hiding a calendar, the grid leaving its
;; rows room. The grid drawn again to fit its window as that changes size,
;; once it stops; drawn again (gr, a sync, a resize), the day selected
;; kept. A batch Emacs runs no window change functions: the tests run them
;; where Emacs would.

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it

(+test-load "config/emacs" "config/editor" "config/tiling")
(require 'tab-line)                     ; a window's tabs (config/editor/tabs.el)

;; Doom's module: its commands (autoload.el), then its settings (config.el),
;; calfw loaded (its :config run, evil's states and keys in the grid); what
;; its :config uses of Doom's (`doom-disable-line-numbers-h', in its UI
;; library; `set-evil-initial-state!', in its evil module). Then this
;; config, after Doom's module as Doom loads it: its keys (gr) over the
;; module's.
(load (expand-file-name "lib/ui.el" doom-core-dir) nil t)
(load (seq-find #'file-exists-p
                (mapcar (lambda (dir) (expand-file-name dir +test-doom-emacs-dir))
                        '("sources/doom+/modules/editor/evil/autoload/evil.el"
                          "modules/editor/evil/autoload/evil.el")))
      nil t)
(load (seq-find #'file-exists-p
                (mapcar (lambda (dir) (expand-file-name dir +test-doom-emacs-dir))
                        '("sources/doom+/modules/app/calendar/autoload.el"
                          "modules/app/calendar/autoload.el")))
      nil t)
(let ((noninteractive nil))             ; Doom's `map!' binds keys (as `+test-load')
  (+test-load-module :app 'calendar)
  (require 'calfw)
  (require 'calfw-org))
(+test-load "config/calendar")

;; doom-one's text and background, as the theme sets them: a batch Emacs has
;; none ("unspecified-fg"), and Doom's view gives Org's items the text's
;; colour, calfw blending others from it.
(set-face-attribute 'default nil :foreground "#bbc2cf" :background "#282c34")

;; ====== HELPERS ======

(defun +test-calendar--today (&optional days)
  "Today's date (DAYS after it), as Org writes it: 2026-12-18 Fri."
  (format-time-string "%Y-%m-%d %a" (time-add nil (* 86400 (or days 0)))))

(defmacro +test-calendar (&rest body)
  "BODY from one window on notes.txt, in a frame 240 columns wide (a day's
cell wide enough for its item in half of it), tall tiling, the calendar one
of the applications; Org's agenda: `org-file', an item scheduled today
\(Dentist). The calendar's buffers killed after, its timer stopped. Doom's
workspaces module isn't loaded: no *calendar* workspace (as from SPC o k)."
  (declare (indent 0))
  `(+test-with-reset
     (set-frame-size (selected-frame) 240 60)
     (let* ((this-command 'test)
            (+my/tiling-strategy 'tall)
            (+my/tiling-tall-ratio 0.5)
            (+my/tiling-apps '(calendar))
            (org-file (+test-tmp-file "calendar/agenda.org"))
            (org-agenda-files (list org-file))
            (notes (+test-buffer "notes.txt" "Notes.\n")))
       (with-temp-file org-file
         (insert (format "* Dentist\nSCHEDULED: <%s 10:00>\n" (+test-calendar--today))))
       (cl-letf (((symbol-function '+workspace-exists-p) #'ignore))
         (unwind-protect
             (progn
               (switch-to-buffer notes)
               ,@body)
           (when (timerp +my/calendar--fit-timer)
             (cancel-timer +my/calendar--fit-timer))
           (dolist (buffer (buffer-list))
             (when (string-match-p "\\`\\*cfw[:-]" (buffer-name buffer))
               (kill-buffer buffer))))))))

(defun +test-calendar--window ()
  "The window showing the calendar, or nil."
  (get-buffer-window calfw-calendar-buffer-name))

(defun +test-calendar--width ()
  "The width the calendar's grid is drawn to."
  (calfw-dest-width (calfw-component-dest
                     (buffer-local-value 'calfw-component (get-buffer calfw-calendar-buffer-name)))))

(defun +test-calendar--fits-p (window)
  "Non-nil if no line of the calendar's grid in WINDOW is wider than it."
  (with-current-buffer (window-buffer window)
    (seq-every-p (lambda (line) (<= (string-width line) (window-max-chars-per-line window)))
                 (split-string (buffer-string) "\n"))))

(defun +test-calendar--resized (window)
  "Run what Emacs runs after WINDOW, showing the calendar, changed size: its
buffer's `window-size-change-functions'."
  (with-current-buffer (window-buffer window)
    (run-hook-with-args 'window-size-change-functions window)))

;; ====== THE KEY ======

(ert-deftest calendar/key-opens-it ()
  "SPC o k: Doom's =calendar, this config's (a tab), tiling's around it (a
pane, the calendar one of its applications); this config's view drawn, a
command (called interactively, as Doom calls it)."
  (should (eq (lookup-key doom-leader-map (kbd "o k")) #'=calendar))
  (should (advice-member-p #'+my/calendar-open-a '=calendar))
  (should (advice-member-p #'+my/tiling-calendar-open-a '=calendar))
  (should (eq +calendar-open-function #'+my/calendar-open-calendar))
  (should (commandp +calendar-open-function))
  (should (equal (assq 'calendar +my/tiling-known-apps) '(calendar calfw-calendar-mode))))

(ert-deftest calendar/key-free-in-doom ()
  "SPC o k is none of Doom's own keys (its SPC o map, in its
+evil-bindings.el: no k there, in any of its prefixes), nor bound by another
of this config's files."
  (let ((file (seq-find #'file-exists-p
                        (mapcar (lambda (dir) (expand-file-name dir +test-doom-emacs-dir))
                                '("sources/doom+/modules/config/default/+evil-bindings.el"
                                  "modules/config/default/+evil-bindings.el"))))
        open-map)
    (with-temp-buffer
      (insert-file-contents file)
      (should (search-forward "(:prefix-map (\"o\" . \"open\")" nil t))
      (goto-char (match-beginning 0))
      (setq open-map (read (current-buffer))))
    (cl-labels ((keys (form) (cond ((stringp form) (list form))
                                   ((consp form) (append (keys (car form)) (keys (cdr form)))))))
      (should (member "t" (keys open-map)))      ; its keys read (SPC o t)
      (should-not (member "k" (keys open-map)))))
  (let (binders)
    (dolist (file (directory-files-recursively (expand-file-name "config" +test-root) "\\.el\\'"))
      (with-temp-buffer
        (insert-file-contents file)
        (when (re-search-forward "\"o k\"" nil t)
          (push (file-relative-name file +test-root) binders))))
    (should (equal binders '("config/calendar.el")))))

;; ====== A TAB IN THE WINDOW YOU'RE IN ======

(defmacro +test-calendar-tab (&rest body)
  "BODY in `+test-calendar', the calendar not one of tiling's applications
(as config.el has it), `notes' a file's (a tab once another is shown);
Doom's workspaces never switched to."
  (declare (indent 0))
  `(+test-calendar
     (let ((+my/tiling-apps '(agent-shell terminal))
           (notes (find-file-noselect (+test-file "calendar/notes.txt" "Notes.\n"))))
       (switch-to-buffer notes)
       (cl-letf (((symbol-function '+workspace-switch)
                  (lambda (&rest _) (error "Switched to a workspace"))))
         ,@body))))

(ert-deftest calendar/opens-as-a-tab-in-the-selected-window ()
  "=calendar: in the window you're in, a tab there (notes another, behind
it), selected; no new pane, the other one as it was; the month's grid drawn
to its window, today's item there, in motion state. Again, from its notes:
there, no new pane; from the other pane: the window showing it. q (Doom's):
its tab closed, the window back on the notes, both panes there."
  (+test-calendar-tab
    (let* ((here (selected-window))
           (other (split-window here nil 'right))
           (elsewhere (+test-buffer "elsewhere.txt" "Elsewhere.\n")))
      (set-window-buffer other elsewhere)
      (=calendar)
      (let ((calendar (get-buffer calfw-calendar-buffer-name)))
        (should (eq (selected-window) here))
        (should (eq (window-buffer here) calendar))
        (should (eq (window-buffer other) elsewhere))
        (should (equal (+my/tiling--panes) (list here other)))
        (should (equal (+my/tabs-window-buffers) (list notes calendar)))
        (with-current-buffer calendar
          (should (derived-mode-p 'calfw-calendar-mode))
          (should (string-match-p "Dentist" (buffer-string)))
          (should (eq evil-state 'motion))
          (should (eq (key-binding "q") #'+calendar/quit)))
        (should (= (+test-calendar--width) (window-max-chars-per-line here)))
        (should (+test-calendar--fits-p here))
        ;; Again, from its notes: its tab, no new pane.
        (switch-to-buffer notes)
        (=calendar)
        (should (eq (selected-window) here))
        (should (eq (window-buffer here) calendar))
        (should (equal (+my/tiling--panes) (list here other)))
        (should (equal (+my/tabs-window-buffers) (list notes calendar)))
        ;; From the other pane: the window showing it.
        (select-window other)
        (=calendar)
        (should (eq (selected-window) here))
        (should (eq (window-buffer other) elsewhere))
        ;; q: its tab closed, the notes shown again, both panes there.
        (execute-kbd-macro "q")
        (should-not (buffer-live-p calendar))
        (should (eq (window-buffer here) notes))
        (should (equal (+my/tiling--panes) (list here other)))))))

(ert-deftest calendar/tab-drawn-again-for-its-window ()
  "The calendar a tab behind another, its window narrower since: shown again
by =calendar, drawn to that window's width."
  (+test-calendar-tab
    (let ((here (selected-window)))
      (=calendar)
      (switch-to-buffer notes)
      (split-window here 80 'right)
      (should (> (+test-calendar--width) (window-max-chars-per-line here)))
      (=calendar)
      (should (eq (window-buffer here) (get-buffer calfw-calendar-buffer-name)))
      (should (= (+test-calendar--width) (window-max-chars-per-line here)))
      (should (+test-calendar--fits-p here)))))

(ert-deftest calendar/tab-its-tab-line-shown ()
  "The calendar a tab, `global-tab-line-mode' on (as Doom has it): the
window's tab line shown there, its tab among the others; drawn again (gr,
a sync, its window resized), still there. A day's items: the tab line
there too (a popup in Doom: none, config/editor/tabs.el). Its mode
excluded, or the global mode off: none, as in any buffer."
  (+test-calendar-tab
    (unwind-protect
        (let ((here (selected-window)))
          (global-tab-line-mode 1)
          (=calendar)
          (let ((calendar (get-buffer calfw-calendar-buffer-name)))
            (with-current-buffer calendar
              (should tab-line-mode)
              (should (equal tab-line-format '(:eval (tab-line-format))))
              (should (eq tab-line-tabs-function #'+my/tabs-window-buffers))
              (should (equal (funcall tab-line-tabs-function) (list notes calendar))))
            ;; A day's items (RET on today).
            (execute-kbd-macro (kbd "RET"))
            (should (buffer-local-value 'tab-line-mode (get-buffer calfw-details-buffer-name)))
            (execute-kbd-macro "q")
            (should (eq (window-buffer here) calendar))
            ;; Drawn again: gr or a sync, its window resized.
            (+my/calendar-redraw)
            (should (buffer-local-value 'tab-line-mode calendar))
            (split-window here 80 'right)
            (+my/calendar-fit here)
            (should (= (+test-calendar--width) (window-max-chars-per-line here)))
            (should (buffer-local-value 'tab-line-mode calendar))
            (delete-other-windows here)
            ;; Its mode excluded: none.
            (kill-buffer calendar)
            (let ((tab-line-exclude-modes (cons 'calfw-calendar-mode tab-line-exclude-modes)))
              (=calendar)
              (should-not (buffer-local-value 'tab-line-mode (get-buffer calfw-calendar-buffer-name))))
            (kill-buffer calfw-calendar-buffer-name)
            ;; The global mode off: none.
            (global-tab-line-mode -1)
            (=calendar)
            (should-not (buffer-local-value 'tab-line-mode (get-buffer calfw-calendar-buffer-name)))))
      (global-tab-line-mode -1))))

(ert-deftest calendar/tab-failing-to-draw-back-to-what-it-showed ()
  "Drawing the calendar failing: said (its error), its empty buffer closed,
the window you were in back on what it showed, no pane closed."
  (+test-calendar-tab
    (let ((here (selected-window)))
      (cl-letf (((symbol-function '+my/calendar-open-calendar)
                 (lambda () (interactive) (error "No calendar"))))
        (should (equal (should-error (=calendar)) '(error "No calendar"))))
      (should-not (get-buffer calfw-calendar-buffer-name))
      (should (eq (selected-window) here))
      (should (eq (window-buffer here) notes))
      (should (equal (+my/tiling--panes) (list here))))))

;; ====== IN A PANE OF ITS OWN ======

(ert-deftest calendar/opens-in-a-pane-of-its-own ()
  "=calendar: a new pane beside the one you're in, selected, the month's grid
drawn to its size, today's item there; again: that pane, no other; q closes
it, its pane too."
  (+test-calendar
    (let ((here (selected-window)))
      (=calendar)
      (let ((pane (+test-calendar--window)))
        (should pane)
        (should-not (eq pane here))
        (should (eq (selected-window) pane))
        (should (eq (window-buffer here) notes))
        (should (= (length (+my/tiling--panes)) 2))
        (with-current-buffer (window-buffer pane)
          (should (derived-mode-p 'calfw-calendar-mode))
          (should (string-match-p "Dentist" (buffer-string))))
        ;; Drawn to its pane's width, not the window it was opened from.
        (should (= (+test-calendar--width) (window-max-chars-per-line pane)))
        (should (+test-calendar--fits-p pane))
        ;; Again, from the notes: its pane, no new one.
        (select-window here)
        (=calendar)
        (should (eq (selected-window) pane))
        (should (= (length (+my/tiling--panes)) 2))
        ;; q (Doom's, in the grid's motion state): gone, its pane too.
        (should (eq evil-state 'motion))
        (execute-kbd-macro "q")
        (should-not (get-buffer calfw-calendar-buffer-name))
        (should-not (window-live-p pane))
        (should (equal (+my/tiling--panes) (list here)))))))

(ert-deftest calendar/failing-to-draw-no-empty-pane ()
  "Drawing the calendar failing: said (its error), its empty buffer and pane
closed, the pane you were in selected."
  (+test-calendar
    (let ((here (selected-window)))
      (cl-letf (((symbol-function '+my/calendar-open-calendar)
                 (lambda () (interactive) (error "No calendar"))))
        (should (equal (should-error (=calendar)) '(error "No calendar"))))
      (should-not (get-buffer calfw-calendar-buffer-name))
      (should (equal (+my/tiling--panes) (list here)))
      (should (eq (selected-window) here)))))

(ert-deftest calendar/day-s-items-motion-state ()
  "RET on today (Doom's key): its items in a buffer of their own, in motion
state (Doom's keys there); q closes it, back in the grid."
  (+test-calendar
    (=calendar)
    (let ((pane (selected-window)))
      (execute-kbd-macro (kbd "RET"))
      (let ((details (get-buffer calfw-details-buffer-name)))
        (should (eq (window-buffer (selected-window)) details))
        (should (string-match-p "Dentist" (with-current-buffer details (buffer-string))))
        (should (eq evil-state 'motion))
        (execute-kbd-macro "q")
        (should-not (buffer-live-p details))
        (should (eq (selected-window) pane))
        (should (eq evil-state 'motion))))))

(ert-deftest calendar/left-out-of-tiling-its-own ()
  "The calendar not one of tiling's applications: =calendar's own (a tab in
the window you're in); one of them, it isn't run."
  (+test-calendar
    (let (ran)
      (let ((+my/tiling-apps '(agent-shell terminal)))
        (should-not (+my/tiling-calendar-p))
        (+my/tiling-calendar-open-a (lambda () (setq ran t)))
        (should ran)
        (should-not (get-buffer calfw-calendar-buffer-name)))
      (setq ran nil)
      (let ((+my/tiling-apps 'all))
        (should (+my/tiling-calendar-p))
        (+my/tiling-calendar-open-a (lambda () (setq ran t)))
        (should-not ran)
        (should (+test-calendar--window))))))

;; ====== ORG'S AGENDA FILES ======

(ert-deftest calendar/missing-agenda-files-left-out-not-asked ()
  "An agenda folder that doesn't exist (`org-directory' not made yet): left
out, said; never asked about (Org's [R]emove from list or [A]bort), nor taken
out of `org-agenda-files'. The others' items shown."
  (+test-calendar
    (let* ((missing (+test-tmp-file "calendar/no-org/"))
           (org-agenda-files (list missing org-file))
           (said nil))
      (ignore-errors (delete-directory missing t))
      (cl-letf (((symbol-function 'read-char-exclusive) (lambda (&rest _) (error "Asked")))
                ((symbol-function 'message)
                 (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (=calendar))
      (should (equal org-agenda-files (list missing org-file)))
      (should (equal (car said)
                     (format "Calendar: %s not there: no events from it" (abbreviate-file-name missing))))
      (with-current-buffer calfw-calendar-buffer-name
        (should (string-match-p "Dentist" (buffer-string))))
      ;; None of them there: an empty month, said for each.
      (kill-buffer calfw-calendar-buffer-name)
      (let ((other (+test-tmp-file "calendar/gone.org")))
        (ignore-errors (delete-file other))
        (setq org-agenda-files (list missing other) said nil)
        (cl-letf (((symbol-function 'read-char-exclusive) (lambda (&rest _) (error "Asked")))
                  ((symbol-function 'message)
                   (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
          (=calendar))
        (should (equal (car said)
                       (format "Calendar: %s, %s not there: no events from them"
                               (abbreviate-file-name missing) (abbreviate-file-name other))))
        (with-current-buffer calfw-calendar-buffer-name
          (should (derived-mode-p 'calfw-calendar-mode))
          (should-not (string-match-p "Dentist" (buffer-string))))))))

(ert-deftest calendar/all-agenda-files-there-nothing-said ()
  "Every agenda file there: nothing said of them."
  (+test-calendar
    (let (said)
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (=calendar))
      (should-not (seq-find (lambda (line) (string-prefix-p "Calendar:" line)) said)))))

;; ====== ITS LOOK ======

(ert-deftest calendar/a-day-s-items-not-underlined ()
  "Two items on a day: neither underlined (calfw's line between them off,
as Doom has it)."
  (+test-calendar
    (with-temp-file org-file
      (insert (format "* Dentist\nSCHEDULED: <%s 10:00>\n* Lunch\nSCHEDULED: <%s 13:00>\n"
                      (+test-calendar--today) (+test-calendar--today))))
    (=calendar)
    (dolist (item '("10:00 Dentist" "13:00 Lunch"))
      (goto-char (point-min))
      (should (search-forward item nil t))
      (let ((face (get-text-property (match-beginning 0) 'face)))
        (should-not (plist-get (if (symbolp face) (face-all-attributes face) face) :underline))))))

(ert-deftest calendar/todo-keywords-in-their-colours ()
  "A TODO item: its keyword in Org's colour for it (as Org's agenda shows it),
Org's agenda never opened; calfw's warning to open it first not said."
  (+test-calendar
    (setq org-todo-keywords-for-agenda nil)
    (with-temp-file org-file
      (insert (format "* TODO Call the bank\nSCHEDULED: <%s 11:00>\n" (+test-calendar--today))))
    (let (said)
      (cl-letf (((symbol-function 'message)
                 (lambda (format &rest args) (when format (push (apply #'format format args) said)))))
        (=calendar))
      (should-not (seq-find (lambda (line) (string-match-p "org-agenda buffer first" line)) said)))
    (goto-char (point-min))
    (should (search-forward "11:00 TODO" nil t))
    (should (memq 'org-todo (ensure-list (get-text-property (- (point) 4) 'face))))))

;; ====== AN EVENT'S TITLE ON TWO LINES ======

(defun +test-calendar--rows (lines height)
  "LINES of a day 12 columns wide, HEIGHT lines high, as the calendar breaks
them: the rows, their text."
  (mapcar #'substring-no-properties
          (+my/calendar-break-lines-a (mapcar #'copy-sequence lines) 12 height)))

(ert-deftest calendar/title-cut-on-to-a-second-line ()
  "A day 12 columns wide: an event's title wider, the day with a line to
spare, on two lines, the first ending at a word's end (at the day's edge
too), else in its word. Each event its line first, in their order; those
left over to the titles cut, in order; none left (a busy day), each cut
as calfw cuts it. Longer than two lines: the rest cut, its tooltip the
whole title. calfw's line under each event but the last."
  (should (equal (+test-calendar--rows '("Lunch" "Quarterly review" "Gym") 5)
                 '("Lunch" "Quarterly" "review" "Gym")))
  (should (equal (+test-calendar--rows '("Lunch with the team") 3) '("Lunch with" "the team")))
  (should (equal (+test-calendar--rows '("ParserEngineReview") 3) '("ParserEngine" "Review")))
  ;; One line to spare: the first cut on two, the next cut.
  (should (equal (+test-calendar--rows '("Gym" "Quarterly review" "Gardening Lisbon") 4)
                 '("Gym" "Quarterly" "review" "Gardening Lisbon")))
  ;; None to spare.
  (dolist (height '(3 2))
    (should (equal (+test-calendar--rows '("Quarterly review" "Gardening Lisbon" "Gym") height)
                   '("Quarterly review" "Gardening Lisbon" "Gym"))))
  (should-not (+my/calendar-break-lines-a nil 12 5))
  (let ((rows (+my/calendar-break-lines-a (list (copy-sequence "Quarterly review of the year") "Gym")
                                          12 5)))
    (should (equal (mapcar #'substring-no-properties rows) '("Quarterly" "review of the year" "Gym")))
    (should (equal (get-text-property 0 'help-echo (nth 1 rows)) "Quarterly review of the year"))
    (should (equal (mapcar (lambda (row) (get-text-property 0 'cfw:item-separator row)) rows)
                   '(nil t nil)))))

(defun +test-calendar--two-rows (text)
  "In the calendar's grid, the day's row where TEXT starts and the one under
it: their text to the day's edge, their properties too."
  (with-current-buffer calfw-calendar-buffer-name
    (goto-char (point-min))
    (should (search-forward text nil t))
    (goto-char (match-beginning 0))
    (let ((column (current-column))
          rows)
      (dotimes (_ 2)
        (move-to-column column)
        (push (buffer-substring (point) (1- (search-forward "┃"))) rows)
        (forward-line 1))
      (nreverse rows))))

(ert-deftest calendar/title-cut-on-two-lines-in-the-grid ()
  "Today's event, its title wider than its day: in the month's grid on two
lines, nothing cut, the second line the event's too (e changes it there);
in a week's too."
  (+test-calendar-tab
    (let ((title "Quarterly review with the whole engineering team of ours"))
      (with-temp-file org-file
        (insert (format "* Gym\nSCHEDULED: <%s 08:00>\n* %s\nSCHEDULED: <%s 10:00>\n"
                        (+test-calendar--today) title (+test-calendar--today))))
      (=calendar)
      (let* ((cell (calfw--k 'cell-width
                             (calfw--calc-param (calfw-component-dest (calfw-cp-get-component))
                                                7 6 15 5)))
             (line (format "10:00 %s" title))
             (rows (+my/calendar--two-lines (copy-sequence line) cell)))
        (should (< cell (string-width line) (* 2 cell)))
        (dolist (view '(month week))
          (calfw-cp-set-view (calfw-cp-get-component) view)
          (let* ((shown (+test-calendar--two-rows (car rows)))
                 (marker (get-text-property 0 'org-marker (cadr shown))))
            (should (equal (mapcar #'string-trim-right shown) rows))
            (should (equal (with-current-buffer (marker-buffer marker)
                             (save-excursion (goto-char marker) (org-get-heading t t t t)))
                           title))))))))

(ert-deftest calendar/busy-day-titles-cut ()
  "Today with more events than its lines, their titles wider than it: each
a line, cut (…), none on a second; its count all of them; the grid the
size of its window."
  (+test-calendar-tab
    (with-temp-file org-file
      (dotimes (n 12)
        (insert (format "* Quarterly review number %d of the year\nSCHEDULED: <%s 1%d:00>\n"
                        n (+test-calendar--today) (% n 10)))))
    (=calendar)
    (with-current-buffer calfw-calendar-buffer-name
      (goto-char (point-min))
      (should (search-forward "(12)" nil t))
      (let ((cut 0))
        (goto-char (point-min))
        (while (re-search-forward "1[0-9]:00 Quarterly review[^┃]*…" nil t)
          (cl-incf cut))
        (should (> cut 4)))
      (goto-char (point-min))
      (should-not (re-search-forward "┃\\(number\\|of the\\)" nil t))
      (should (<= (count-lines (point-min) (point-max))
                  (cdr (calfw-default-window-dims (selected-window))))))
    (should (+test-calendar--fits-p (selected-window)))))

;; ====== ITS TOP BAR ======

(defun +test-calendar--line (n)
  "The calendar's line N (from 1), its properties too."
  (with-current-buffer calfw-calendar-buffer-name
    (save-excursion
      (goto-char (point-min))
      (forward-line (1- n))
      (buffer-substring (point) (line-end-position)))))

(defun +test-calendar--faces (string text)
  "The faces of TEXT's first character in STRING: a list."
  (let ((face (get-text-property (string-search text string) 'face string)))
    (if (and (consp face) (not (keywordp (car face)))) face (list face))))

(ert-deftest calendar/top-bar-the-theme-s-buttons ()
  "Under the month's title, its top bar: before / after (‹ ›) and Today,
then the views, no brackets; as wide as the grid, the views' right edge its
\(a space aligned to it). Each the theme's button, the view shown (Month)
its highlight, no hand's highlight over it; calfw's blue band gone. Before
/ after's tooltips say what they go to. In a graphic frame, Nerd icons
loaded: Nerd's chevrons, in their own font."
  (+test-calendar-tab
    (=calendar)
    (let* ((width (+test-calendar--width))
           (bar (+test-calendar--line 2))
           (right " Day   Week   Two Weeks   Month "))
      (should (equal (+test-calendar--line 1) (calfw-render-title-month (calendar-current-date))))
      (should (string-match-p "\\`  ‹  ›   Today  +Day   Week   Two Weeks   Month \\'" bar))
      (should (= (string-width bar) width))
      (should (equal (get-text-property (+ (string-search "Today" bar) 6) 'display bar)
                     `(space :align-to ,(- width (length right)))))
      (dolist (label '("‹" "›" "Today" "Day" "Week" "Two Weeks"))
        (should (memq '+my/calendar-button (+test-calendar--faces bar label)))
        (should (equal (get-text-property (string-search label bar) 'mouse-face bar) '(highlight))))
      (should (memq '+my/calendar-button-on (+test-calendar--faces bar "Month")))
      (should-not (memq '+my/calendar-button (+test-calendar--faces bar "Month")))
      (should-not (get-text-property (string-search "Month" bar) 'mouse-face bar))
      (dotimes (i (length bar))
        (should-not (memq 'calfw-toolbar-face (ensure-list (get-text-property i 'face bar)))))
      (should (equal (get-text-property (string-search "‹" bar) 'help-echo bar) "The month before"))
      (should (equal (get-text-property (string-search "›" bar) 'help-echo bar) "The month after"))
      ;; A graphic frame, Nerd icons loaded.
      (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
                ((symbol-function 'nerd-icons-mdicon)
                 (lambda (name &rest _) (propertize "N" 'face '(:family "Symbols Nerd Font Mono") 'icon name))))
        (let ((bar (+my/calendar-toolbar-a width 'week)))
          (should (string-match-p "\\`  N  N   Today " bar))
          (should (equal (get-text-property 2 'icon bar) "nf-md-chevron_left"))
          (should (equal (get-text-property 5 'icon bar) "nf-md-chevron_right"))
          (should (member '(:family "Symbols Nerd Font Mono") (get-text-property 2 'face bar)))
          (should (memq '+my/calendar-button (get-text-property 2 'face bar)))
          (should (equal (get-text-property 2 'help-echo bar) "The week before"))
          (should (memq '+my/calendar-button-on (+test-calendar--faces bar "Week"))))))))

(ert-deftest calendar/top-bar-buttons-work ()
  "A click on a button does what calfw's did: Week the week's view (it the
one chosen in the bar), › the week after, ‹ back, Today today, Month the
month's again."
  (+test-calendar-tab
    (=calendar)
    (with-current-buffer calfw-calendar-buffer-name
      (cl-flet ((click (label)
                  (let* ((bar (+test-calendar--line 2))
                         (command (lookup-key (get-text-property (string-search label bar) 'keymap bar)
                                              [mouse-1])))
                    (should (commandp command))
                    (call-interactively command)))
                (view () (calfw-component-view (calfw-cp-get-component)))
                (begin () (calendar-absolute-from-gregorian
                           (calfw--k 'begin-date (calfw-component-model (calfw-cp-get-component))))))
        (click "Week")
        (should (eq (view) 'week))
        (should (memq '+my/calendar-button-on (+test-calendar--faces (+test-calendar--line 2) "Week")))
        (should-not (memq '+my/calendar-button-on (+test-calendar--faces (+test-calendar--line 2) "Month")))
        (let ((week (begin)))
          (click "›")
          (should (= (begin) (+ week 7)))
          (click "‹")
          (should (= (begin) week))
          (click "›")
          (click "›")
          (click "Today")
          (should (= (begin) week))
          (should (equal (calfw-cursor-to-nearest-date) (calendar-current-date))))
        (click "Month")
        (should (eq (view) 'month))))))

(ert-deftest calendar/top-bar-narrow-views-by-their-keys ()
  "A window too narrow for the views' names: each by its first letter, its
key (D W T M), its name in its tooltip; the bar no wider than it."
  (+test-calendar-tab
    (=calendar)
    (let ((bar (+my/calendar-toolbar-a 44 'two-weeks)))
      (should (string-match-p "\\`  ‹  ›   Today  +D   W   T   M \\'" bar))
      (should (= (string-width bar) 44))
      (should (memq '+my/calendar-button-on (+test-calendar--faces bar "T ")))
      (should (equal (get-text-property (string-search "D" bar) 'help-echo bar) "Day"))
      (should (equal (get-text-property (string-search "T " bar) 'help-echo bar) "Two Weeks")))
    (should (<= (string-width (+my/calendar-toolbar-a 20 'month)) 20))))

;; ====== ITS LEGEND ======

(defun +test-calendar--set-sources (names)
  "The calendar's sources: Org's agenda's (the first), then a calendar named
each of NAMES, each a colour of doom-one's, no events; drawn again."
  (with-current-buffer calfw-calendar-buffer-name
    (let ((component (calfw-cp-get-component))
          (colours '("#51afef" "#c678dd" "#98be65" "#ECBE7B" "#46D9FF" "#ff6c6b")))
      (calfw-cp-set-contents-sources
       component
       (cons (car (calfw-cp-get-contents-sources component))
             (seq-map-indexed (lambda (name index)
                                (make-calfw-source :name name :color (nth (% index 6) colours)
                                                   :data (lambda (_begin _end) nil)))
                              names)))
      (calfw-refresh-calendar-buffer))))

(defun +test-calendar--legend ()
  "The calendar's legend: its lines under the grid's last, their
properties too."
  (with-current-buffer calfw-calendar-buffer-name
    (save-excursion
      (goto-char (point-max))
      (re-search-backward "^┣")
      (forward-line 1)
      (split-string (buffer-substring (point) (point-max)) "\n"))))

(defun +test-calendar--marks (line)
  "Where the legend's LINE has a calendar's square: their columns."
  (let ((start 0) columns)
    (while (string-match "[■□]" line start)
      (push (string-width (substring line 0 (match-beginning 0))) columns)
      (setq start (match-end 0)))
    (nreverse columns)))

(defconst +test-calendar--long-name "A Very Long Calendar Name That Goes On For Ever")

(ert-deftest calendar/legend-even-columns ()
  "The legend under the grid: each calendar a square in its colour (its
events' in the grid) and its name, in the text's; no calfw's [(==) ...].
In even columns: as many on a row as fit, the rows as even (3 and 2, not 4
and 1); a name longer than `+my/calendar-legend-width' shortened (…), whole
in its tooltip. Wide enough: on one row."
  (+test-calendar-tab
    (set-frame-size (selected-frame) 150 60)
    (=calendar)
    (+test-calendar--set-sources (list +test-calendar--long-name "Holidays" "work@example.com"
                                       "home@example.com"))
    (let ((legend (+test-calendar--legend))
          (column (+ 2 +my/calendar-legend-width 3)))
      (should (= (length legend) 2))
      (should (equal (mapcar #'+test-calendar--marks legend)
                     (list (list 1 (+ 1 column) (+ 1 column column)) (list 1 (+ 1 column)))))
      (should (string-match-p "\\` ■ org-agenda +■ A Very Long Calendar Name That … +■ Holidays\\'"
                              (car legend)))
      (should (string-match-p "\\` ■ work@example\\.com +■ home@example\\.com\\'" (cadr legend)))
      (should-not (string-search "(==)" (with-current-buffer calfw-calendar-buffer-name (buffer-string))))
      (let ((row (car legend)))
        (should (equal (get-text-property (string-search "A Very" row) 'help-echo row)
                       (format "%s: click (RET) to hide its events" +test-calendar--long-name)))
        (should (equal (get-text-property (string-search "■ Holidays" row) 'face row)
                       (list :foreground (calfw-make-fg-color "#c678dd" "#c678dd"))))
        (should (eq (get-text-property (string-search "Holidays" row) 'face row) 'calfw-default-content-face))
        (should (equal (get-text-property (string-search "Holidays" row) 'mouse-face row) '(highlight)))))
    ;; Wider: one row.
    (set-frame-size (selected-frame) 240 60)
    (+my/calendar-fit (selected-window))
    (let ((legend (+test-calendar--legend)))
      (should (= (length legend) 1))
      (should (= (length (+test-calendar--marks (car legend))) 5)))))

(ert-deftest calendar/legend-click-hides-a-calendar ()
  "RET on a calendar in the legend (or a click): its events hidden, its
square empty, its name struck through; again: shown."
  (+test-calendar-tab
    (=calendar)
    (with-current-buffer calfw-calendar-buffer-name
      (cl-flet ((agenda () (save-excursion
                             (goto-char (point-max))
                             (search-backward "org-agenda"))))
        (should (string-search "Dentist" (buffer-string)))
        (goto-char (agenda))
        (should (eq (key-binding (kbd "RET")) #'calfw-event-toggle-calendar))
        (execute-kbd-macro (kbd "RET"))
        (should-not (string-search "Dentist" (buffer-string)))
        (should (equal (buffer-substring-no-properties (- (agenda) 2) (agenda)) "□ "))
        (should (eq (get-text-property (agenda) 'face) '+my/calendar-legend-hidden))
        ;; A click: shown again.
        (let ((command (lookup-key (get-text-property (agenda) 'keymap) [mouse-1])))
          (should (eq command #'calfw-event-mouse-click-toggle-calendar))
          (funcall command (list 'mouse-1 (list (selected-window) (agenda) '(0 . 0) 0))))
        (should (string-search "Dentist" (buffer-string)))
        (should (equal (buffer-substring-no-properties (- (agenda) 2) (agenda)) "■ "))))))

(ert-deftest calendar/legend-rows-room-in-its-window ()
  "Many calendars in a narrow window: the legend on many rows, the grid
drawn shorter for them, the calendar no taller than its window, whatever
its height."
  (+test-calendar-tab
    (set-frame-size (selected-frame) 50 40)
    (=calendar)
    (+test-calendar--set-sources (mapcar (lambda (n) (format "Calendar number %d of ours" n))
                                         (number-sequence 1 7)))
    (dolist (lines '(40 41 42 43 44 45))
      (set-frame-size (selected-frame) 50 lines)
      (+my/calendar-fit (selected-window))
      (should (= (length (+test-calendar--legend)) 8))
      (with-current-buffer calfw-calendar-buffer-name
        (should (<= (count-lines (point-min) (point-max))
                    (cdr (calfw-default-window-dims (selected-window)))))))))

;; ====== DRAWN AGAIN, THE DAY KEPT ======

(defun +test-calendar--day (window)
  "The calendar's day at WINDOW's point, or nil (not on a day)."
  (with-current-buffer (window-buffer window)
    (get-text-property (window-point window) 'cfw:date)))

(ert-deftest calendar/drawn-again-the-day-kept ()
  "A day selected (not today): the calendar drawn again by gr, by a sync
\(its window selected or not, its tab behind another then shown again),
its window resized: point still on that day, RET there a day's items, not
the legend's toggle."
  (+test-calendar-tab
    (let* ((here (selected-window))
           (other (split-window here nil 'right))
           (today (calendar-current-date))
           (day (list (calendar-extract-month today)
                      (if (= (calendar-extract-day today) 15) 16 15)
                      (calendar-extract-year today))))
      (select-window here)
      (=calendar)
      (let ((calendar (get-buffer calfw-calendar-buffer-name)))
        (calfw-navi-goto-date day)
        (should (equal (+test-calendar--day here) day))
        ;; gr: drawn again, then synced (not here).
        (should (eq (key-binding "gr") #'+my/calendar-refresh))
        (cl-letf (((symbol-function '+my/calendar-sync) #'ignore))
          (execute-kbd-macro "gr"))
        (should (equal (+test-calendar--day here) day))
        (should (eq (key-binding (kbd "RET")) #'calfw-show-details-command))
        ;; A sync's, another window selected: its point where it was.
        (select-window other)
        (goto-char (point-max))
        (+my/calendar-redraw)
        (should (equal (+test-calendar--day here) day))
        (should (= (window-point other) (point-max)))
        ;; A sync's, its tab behind another; its tab shown again (as
        ;; `+my/tabs-select' shows it).
        (select-window here)
        (switch-to-buffer notes)
        (+my/calendar-redraw)
        (switch-to-buffer calendar nil t)
        (should (equal (+test-calendar--day here) day))
        ;; Its window narrower: drawn to it, the day kept.
        (delete-window other)
        (split-window here 80 'right)
        (+my/calendar-fit here)
        (should (= (+test-calendar--width) (window-max-chars-per-line here)))
        (should (equal (+test-calendar--day here) day))
        (should (eq (key-binding (kbd "RET")) #'calfw-show-details-command))))))

;; ====== THE GRID FITTED TO ITS WINDOW ======

(ert-deftest calendar/grid-fits-its-window-once-resized ()
  "Its pane narrower (another opened beside it): the grid drawn again to its
new width once it stops changing size (`+my/calendar-fit-delay'), once for
changes in a row; its size unchanged, not drawn again."
  (+test-calendar
    (=calendar)
    (let* ((pane (+test-calendar--window))
           (before (+test-calendar--width))
           (drawn 0))
      (should (memq #'+my/calendar-fit-h
                    (buffer-local-value 'window-size-change-functions (window-buffer pane))))
      ;; Its pane shown (Emacs runs them for a window added): fitted to it
      ;; (calfw measured it before its mode line was hidden).
      (+test-calendar--resized pane)
      (timer-event-handler +my/calendar--fit-timer)
      (should (= (+test-calendar--width) (window-max-chars-per-line pane)))
      (advice-add 'calfw-refresh-calendar-buffer :before (lambda (&rest _) (cl-incf drawn))
                  '((name . +test-calendar-drawn)))
      (unwind-protect
          (progn
            ;; Unchanged: nothing drawn.
            (+test-calendar--resized pane)
            (should (timerp +my/calendar--fit-timer))
            (should (< (abs (- (- (timer-until +my/calendar--fit-timer nil)) +my/calendar-fit-delay)) 0.05))
            (+my/calendar-fit pane)
            (should (= drawn 0))
            ;; Narrower: drawn again to its width, once.
            (split-window pane nil 'right)
            (should (< (window-max-chars-per-line pane) before))
            (should-not (+test-calendar--fits-p pane))
            (+test-calendar--resized pane)
            (let ((first +my/calendar--fit-timer))
              (+test-calendar--resized pane)
              (should-not (memq first timer-list)))
            (timer-event-handler +my/calendar--fit-timer)
            (should (= drawn 1))
            (should (= (+test-calendar--width) (window-max-chars-per-line pane)))
            (should (+test-calendar--fits-p pane)))
        (advice-remove 'calfw-refresh-calendar-buffer '+test-calendar-drawn)))))

(ert-deftest calendar/fit-gone-window-or-buffer-nothing ()
  "The window closed, or showing something else, by the time its timer
runs: nothing, no error."
  (+test-calendar
    (=calendar)
    (let ((pane (+test-calendar--window)))
      (set-window-buffer pane notes)
      (+my/calendar-fit pane)
      (delete-window pane)
      (+my/calendar-fit pane))))
