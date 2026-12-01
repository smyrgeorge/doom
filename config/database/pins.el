;;; $DOOMDIR/config/database/pins.el -*- lexical-binding: t; -*-
;; Pinned results: tabs of the results grid, a pin detached into a pane of
;; its own (see PINS in config/database.el). Loaded from config/database.el.

;; ====== PINNING ======

(defconst +my/database-pin-icon "\U000F0403"
  "A pin's icon, before its name: Material Design's pin (nerd-icons'
nf-md-pin, the Symbols Nerd Font's).")

(defun +my/database--pin-icon ()
  "The pin's icon, its font named (nerd-icons'): shown where Emacs's
fontset doesn't map the icons' characters (`+my/database-pin-icon' as it
is, without nerd-icons)."
  (if (fboundp 'nerd-icons-mdicon) (nerd-icons-mdicon "nf-md-pin") +my/database-pin-icon))

(defvar-local +my/database-results--pin-count 0
  "In a results grid: pins made so far: each one's id from it.")

(defun +my/database--pin-name (result source)
  "A name for RESULT, a run of SOURCE: the comment just above its statement
\\(its last line), else the statement's first words; at most 40 columns."
  (let ((name (or (when-let* ((begin (plist-get result :begin))
                              ((markerp begin))
                              ((eq (marker-buffer begin) source)))
                    (with-current-buffer source
                      (save-excursion
                        (goto-char begin)
                        (forward-line -1)
                        (when (looking-at "[ \t]*--+[ \t]*\\(.*[^ \t\n]\\)")
                          (match-string-no-properties 1)))))
                  (car (split-string (string-trim (plist-get result :statement)) "\n")))))
    (truncate-string-to-width (string-trim-right name ";") 40 nil nil "…")))

(defun +my/database-pin ()
  "p in the grid: pin Latest's result (the one shown) in a tab of its own:
the next runs leave it."
  (interactive)
  (when +my/database-results--tab
    (user-error "This tab is a pin already"))
  (let ((result (or (+my/database-results--current) (user-error "No result to pin")))
        (source +my/database-results--source))
    (when (+my/database-results--running-here)
      (user-error "It's running: pin it once its rows come"))
    (let* ((names (mapcar (lambda (pin) (plist-get pin :name)) +my/database-results--pins))
           (base (+my/database--pin-name result source))
           (name base)
           (n 1))
      (while (member name names)
        (setq name (format "%s %d" base (cl-incf n))))
      (setq +my/database-results--pins
            (append +my/database-results--pins
                    (list (list :id (cl-incf +my/database-results--pin-count) :name name :result result))))
      (+my/database-results--tabs-update)
      (message "Pinned: %s (gt / gT the tabs, x unpins)" name))))

(defun +my/database-unpin ()
  "x in the grid: the pin shown unpinned, Latest shown."
  (interactive)
  (unless +my/database-results--tab
    (user-error "Latest isn't a pin: p pins it"))
  (setq +my/database-results--pins
        (seq-remove (lambda (pin) (eql (plist-get pin :id) +my/database-results--tab))
                    +my/database-results--pins)
        +my/database-results--tab nil)
  (+my/database-results--display)
  (+my/database-results--tabs-update))

(defun +my/database-results--select (tab)
  "TAB shown: nil, Latest; else a pin's id."
  (setq +my/database-results--tab tab)
  (+my/database-results--display)
  (+my/database-results--tabs-update))

(defun +my/database-results--tabs ()
  "The grid's tabs: nil (Latest), then its pins' ids."
  (cons nil (mapcar (lambda (pin) (plist-get pin :id)) +my/database-results--pins)))

(defun +my/database-results-next-tab (&optional n)
  "gt in the grid: the next tab (N on: back with a negative N), wrapping."
  (interactive)
  (let* ((tabs (+my/database-results--tabs))
         (at (or (seq-position tabs +my/database-results--tab) 0)))
    (when (cdr tabs)
      (+my/database-results--select (nth (mod (+ at (or n 1)) (length tabs)) tabs)))))

(defun +my/database-results-previous-tab ()
  "gT in the grid: the previous tab, wrapping."
  (interactive)
  (+my/database-results-next-tab -1))

;; ====== ITS TAB LINE ======

(defun +my/database--tab-map (command)
  "A tab's keymap: a click runs COMMAND, a function of its event, on its
press (as Emacs's own tab line: after a press bound to something, its
release isn't a click any more), then takes its release itself. A tab
shown refits the grid, its tab line moving under the mouse: the release,
left alone, fell on the .sql window's mode line (its buffer name: the
previous buffer there). Bound, the press isn't the global
`mouse-drag-tab-line''s either."
  (let ((map (make-sparse-keymap)))
    (define-key map [tab-line down-mouse-1]
                (lambda (event)
                  (interactive "e")
                  (funcall command event)
                  (+my/database--take-release)))
    (define-key map [tab-line mouse-1] #'ignore)
    map))

(defun +my/database--take-release ()
  "After a press: its release (button 1's click or drag), read and
dropped; anything else read meanwhile put back."
  (let ((next (read-event nil nil 2)))
    (when (and next
               (not (and (eq (event-basic-type next) 'mouse-1)
                         (seq-intersection (event-modifiers next) '(click drag)))))
      (push next unread-command-events))))

(defun +my/database-results--tab-label (label tab current)
  "A tab: LABEL, clicked: TAB shown; CURRENT: it's the one shown. A pin's
with its ✕ (unpins)."
  (let ((face (if current 'tab-line-tab-current 'tab-line-tab-inactive))
        (select (lambda (event)
                  (interactive "e")
                  (with-selected-window (posn-window (event-start event))
                    (+my/database-results--select tab)))))
    (concat
     ;; The tab's face merged in, not over: the icon keeps its font.
     (let ((text (concat " " label " ")))
       (add-face-text-property 0 (length text) face t text)
       (add-text-properties 0 (length text)
                            (list 'mouse-face 'tab-line-highlight 'help-echo "mouse-1: show it"
                                  'keymap (+my/database--tab-map select))
                            text)
       text)
     (when tab
       (propertize "✕ " 'face face 'mouse-face 'tab-line-close-highlight
                   'help-echo "mouse-1: unpin it"
                   'keymap (+my/database--tab-map
                            (lambda (event)
                              (interactive "e")
                              (with-selected-window (posn-window (event-start event))
                                (setq +my/database-results--tab tab)
                                (+my/database-unpin))))))
     (propertize " " 'face 'tab-line))))

(defun +my/database-results--tab-line ()
  "The grid's tab line: Latest, then its pins (their icon, NAME, ✕)."
  (concat (+my/database-results--tab-label "Latest" nil (null +my/database-results--tab))
          (mapconcat (lambda (pin)
                       (+my/database-results--tab-label (concat (+my/database--pin-icon) " " (plist-get pin :name))
                                                        (plist-get pin :id)
                                                        (eql (plist-get pin :id) +my/database-results--tab)))
                     +my/database-results--pins "")))

(defun +my/database-results--tabs-update ()
  "The grid's tab line: shown while it has pins, else none; its window as
tall as its rows again."
  (setq-local tab-line-format (and +my/database-results--pins '(:eval (+my/database-results--tab-line))))
  (force-mode-line-update)
  (when (fboundp '+my/attached-fit)
    (+my/attached-fit (current-buffer) (+my/database-results--min-lines))))

;; ====== RUN AGAIN ======

(defun +my/database-pin-rerun ()
  "g r on a pin (its tab, its pane): its statement run again, its result
replacing the pin's in place."
  (interactive)
  (let* ((pane (derived-mode-p '+my/database-pin-mode))
         (result (or (+my/database-results--current) (user-error "No pin here")))
         (source +my/database-results--source)
         (tab +my/database-results--tab)
         (grid (current-buffer)))
    (unless (buffer-live-p source)
      (user-error "Its .sql file is closed: nothing to run it in"))
    (with-current-buffer source
      (let ((connection (or (+my/database-find (plist-get result :connection))
                            (user-error "No connection %s here any more" (plist-get result :connection)))))
        (when (process-live-p +my/database--run) (+my/database-cancel))
        (setq +my/database--run (+my/database--start source connection (plist-get result :statement)
                                                     (plist-get result :begin)))
        (process-put +my/database--run (if pane 'pin-buffer 'pin) (if pane grid tab))
        (+my/database--running-start +my/database--run)))
    (force-mode-line-update)))

(defun +my/database--pin-update (source id result)
  "SOURCE's pin ID run again: RESULT its own now, shown if its tab is."
  (when-let* ((grid (+my/database-results-buffer source)))
    (with-current-buffer grid
      (when-let* ((pin (seq-find (lambda (pin) (eql (plist-get pin :id) id)) +my/database-results--pins)))
        (setq +my/database-results--pins
              (mapcar (lambda (p) (if (eq p pin) (plist-put (copy-sequence p) :result result) p))
                      +my/database-results--pins))
        (when (eql +my/database-results--tab id)
          (+my/database-results--display))
        (force-mode-line-update)))))

(defun +my/database--pin-buffer-update (pane result)
  "A pin's PANE run again: RESULT its own now, shown."
  (when (buffer-live-p pane)
    (with-current-buffer pane
      (setq +my/database-results--history (list result))
      (+my/database-results--display)
      (force-mode-line-update))))

;; ====== A PANE OF ITS OWN ======

(define-derived-mode +my/database-pin-mode +my/database-results-mode "Pin"
  "A pinned result in a pane of its own (see PINS in config/database.el).
\\{+my/database-pin-mode-map}")

(defvar-local +my/database--pin nil
  "In a pin's pane: its pin (its name, its id).")

(defun +my/database-pin-detach ()
  "D on a pin's tab: the pin in a pane of its own (a tiled pane, a frozen
grid), out of the tabs; q there puts it back."
  (interactive)
  (unless +my/database-results--tab
    (user-error "Latest isn't a pin: p pins it, then D"))
  (let* ((pin (seq-find (lambda (pin) (eql (plist-get pin :id) +my/database-results--tab))
                        +my/database-results--pins))
         (source +my/database-results--source)
         (pane (generate-new-buffer (format "*%s %s*" +my/database-pin-icon (plist-get pin :name)))))
    (setq +my/database-results--pins (delq pin +my/database-results--pins)
          +my/database-results--tab nil)
    (+my/database-results--display)
    (+my/database-results--tabs-update)
    (with-current-buffer pane
      (+my/database-pin-mode)
      (setq +my/database-results--source source
            +my/database-results--history (list (plist-get pin :result)))
      (setq-local +my/database--pin pin)
      (+my/database-results--display))
    (pop-to-buffer pane)))

(defun +my/database-pin-attach ()
  "q in a pin's pane: put back as a tab of its file's grid (closed, if
the grid is gone), the pane closed."
  (interactive)
  (let ((pane (current-buffer))
        (pin +my/database--pin)
        (result (car +my/database-results--history))
        (grid (and (buffer-live-p +my/database-results--source)
                   (+my/database-results-buffer +my/database-results--source))))
    (when (and grid pin)
      (with-current-buffer grid
        (setq +my/database-results--pins
              (append +my/database-results--pins (list (plist-put (copy-sequence pin) :result result))))
        (+my/database-results--tabs-update)))
    (let ((kill-buffer-quit-windows t)
          (kill-buffer-query-functions nil))
      (kill-buffer pane))
    (when grid (message "Back as a tab of %s" (buffer-name grid)))))
