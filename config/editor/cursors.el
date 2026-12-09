;;; $DOOMDIR/config/editor/cursors.el -*- lexical-binding: t; -*-
;; A column of cursors: gz j j j. Loaded from config/editor.el.

;; A COLUMN OF CURSORS
;; gz j / gz k put a cursor on the line and point on the next / previous one,
;; as Doom's (evil-mc's) did; then j / k (↓ / ↑) go on, until any other key
;; (`+my/cursors-column-map'). Away from the line it started on, a key adds a
;; cursor; back towards it, the last one added goes (point takes its place),
;; and past it the column grows the other way. Its cursors keep the column it
;; started at, on shorter lines at their end, as j / k keep it. Lines are the
;; buffer's, not wrapped rows (as j / k).

(defvar-local +my/cursors--column nil
  "The column of cursors being made: (LINE OFFSET COLUMN). LINE is the
line it started on, OFFSET the lines from it to point's (below: positive),
COLUMN the column its cursors keep.")

(defun +my/cursors--line-p (direction)
  "Non-nil if there's a line DIRECTION (1 or -1) lines from point's; the
empty one after a final newline isn't one (j doesn't go there)."
  (save-excursion
    (and (zerop (forward-line direction))
         (not (and (eobp) (bolp) (> direction 0))))))

(defun +my/cursors--move (direction column)
  "Point DIRECTION lines on, at COLUMN or the end of a shorter line (in
normal state on its last character, as Evil keeps it)."
  (forward-line direction)
  (move-to-column column)
  (when (and (eolp) (not (bolp)) (not (evil-insert-state-p)))
    (backward-char)))

(defun +my/cursors--step (direction)
  "Point one line on in DIRECTION (1 down, -1 up): away from the column's
first line a cursor is left where it was; back towards it, the cursor on the
line it comes to goes."
  (pcase-let* ((`(,_ ,offset ,column) +my/cursors--column)
               (away (or (zerop offset) (= (cl-signum offset) direction))))
    (when (and away (not (+my/cursors--line-p direction)))
      (user-error (if (> direction 0) "No line below" "No line above")))
    (when away
      (evil-mc-run-cursors-before)
      (evil-mc-make-cursor-at-pos (point)))
    (+my/cursors--move direction column)
    ;; Back on a cursor's line (or onto one already there): point is that
    ;; cursor now.
    (when (evil-mc-undo-cursor-at-pos (point))
      (evil-mc-run-cursors-after t))
    (setf (nth 1 +my/cursors--column) (+ offset direction))))

(defun +my/cursors--said ()
  "Say how many cursors there are, and the keys going on."
  (let ((n (1+ (length (and (evil-mc-has-cursors-p) evil-mc-cursor-list)))))
    (message "%d cursor%s (j / k again)" n (if (= n 1) "" "s"))))

(defun +my/cursors--start (direction count)
  "A new column from point: COUNT (default 1) steps in DIRECTION, then
`+my/cursors-column-map' on."
  (require 'evil-mc)
  (evil-force-normal-state)
  (setq +my/cursors--column (list (line-number-at-pos) 0 (current-column)))
  (dotimes (_ (max 1 (or count 1)))
    (+my/cursors--step direction))
  (set-transient-map +my/cursors-column-map t)
  (+my/cursors--said))

(defun +my/cursors--go-on (direction)
  "One more step of the column being made, in DIRECTION."
  (unless +my/cursors--column
    (user-error "No column of cursors being made (gz j / gz k)"))
  (+my/cursors--step direction)
  (+my/cursors--said))

(evil-define-command +my/cursors-column-down (count)
  "A cursor on the line and point on the next one (COUNT times); then j / k
(↓ / ↑) go on (`+my/cursors-column-map')."
  :repeat ignore
  :evil-mc t
  (interactive "<c>")
  (+my/cursors--start 1 count))

(evil-define-command +my/cursors-column-up (count)
  "A cursor on the line and point on the previous one (COUNT times); then
k / j (↑ / ↓) go on (`+my/cursors-column-map')."
  :repeat ignore
  :evil-mc t
  (interactive "<c>")
  (+my/cursors--start -1 count))

(evil-define-command +my/cursors-column-next ()
  "The column of cursors a line down: a cursor added below, or (above its
first line) the top one taken back."
  :repeat ignore
  :evil-mc t
  (+my/cursors--go-on 1))

(evil-define-command +my/cursors-column-previous ()
  "The column of cursors a line up: a cursor added above, or (below its
first line) the bottom one taken back."
  :repeat ignore
  :evil-mc t
  (+my/cursors--go-on -1))
