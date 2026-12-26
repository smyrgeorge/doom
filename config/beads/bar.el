;;; $DOOMDIR/config/beads/bar.el -*- lexical-binding: t; -*-
;; The issue list's mode line: its name, its counts. Loaded from
;; config/beads.el.

;; THE MODE LINE
;; doom-modeline's bar and evil state, then the list's name; on the right the
;; project's counts, as the list's icons in their colours (○5 ◔1 ⊘1 ✓1: ready,
;; in progress, blocked, closed), in words in their help. In a narrow pane the
;; name is cut, the counts whole (`+my/modeline-keep', config/editor/modeline.el).
;; beads.el's own said them in words, 84 columns: cut in most panes.
(declare-function doom-modeline-face "doom-modeline-core" (&optional face inactive-face))
(declare-function doom-modeline-spc "doom-modeline-core" ())
(declare-function doom-modeline-set-modeline "doom-modeline-core" (key &optional default))
(declare-function beads-list--format-header-line "beads-list" (stats))
(declare-function beads-client-stats "beads-client" ())

(defvar-local +my/beads--stats nil
  "The list's counts (bd stats), for its mode line; nil: none shown.")

(defconst +my/beads--counts-shown
  '((ready_issues . "ready") (in_progress_issues . "in_progress")
    (blocked_issues . "blocked") (closed_issues . "closed"))
  "The counts the mode line shows: (COUNT . STATUS), STATUS's icon before it
\(`+my/beads--statuses-look').")

(defun +my/beads--short-counts (stats)
  "STATS (bd stats) short: each count after its status's icon, in its colour."
  (mapconcat (lambda (count)
               (let ((look (assoc (cdr count) +my/beads--statuses-look)))
                 (propertize (format "%s%d" (nth 1 look) (alist-get (car count) stats 0))
                             'face (nth 2 look))))
             +my/beads--counts-shown " "))

(defun +my/beads--counts-in-words (stats)
  "STATS (bd stats) in words: beads.el's, and the closed ones."
  (format "%s | %d closed"
          (string-trim (substring-no-properties (beads-list--format-header-line stats)))
          (alist-get 'closed_issues stats 0)))

(defun +my/beads--mode-line-counts ()
  "The list's counts for its mode line (see above), or nil without them."
  (when +my/beads--stats
    (propertize (+my/beads--short-counts +my/beads--stats)
                'help-echo (+my/beads--counts-in-words +my/beads--stats)
                '+my/modeline-keep t)))

(after! doom-modeline
  (doom-modeline-def-segment beads-name
    "The issue list's name (config/beads/bar.el)."
    (concat (doom-modeline-spc)
            ;; Its help: how config/editor/modeline.el finds the name to cut.
            (propertize (string-replace "%" "%%" (buffer-name))
                        'face (doom-modeline-face 'doom-modeline-buffer-file)
                        'help-echo "Buffer name")
            (doom-modeline-spc)))
  (doom-modeline-def-segment beads-counts
    "The issue list's counts (config/beads/bar.el)."
    (+my/beads--mode-line-counts))
  (doom-modeline-def-modeline 'beads '(bar modals beads-name) '(beads-counts " ")))

(defun +my/beads-mode-line-h ()
  "The issue list's mode line: doom-modeline's layout for it (see above)."
  (when (fboundp 'doom-modeline-set-modeline)
    (doom-modeline-set-modeline 'beads)))

(add-hook 'beads-list-mode-hook #'+my/beads-mode-line-h)

(defun +my/beads-update-counts ()
  "`beads-list--update-mode-line': the counts asked of bd, for the mode line;
none if they're off (`beads-list-show-header-stats') or bd fails."
  (setq +my/beads--stats (and beads-list-show-header-stats
                              (condition-case nil
                                  (beads-client-stats)
                                (beads-client-error nil))))
  (force-mode-line-update))

(after! beads-list
  (advice-add 'beads-list--update-mode-line :override #'+my/beads-update-counts))
