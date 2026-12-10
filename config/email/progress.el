;;; $DOOMDIR/config/email/progress.el -*- lexical-binding: t; -*-
;; A sync's progress, in mail's panel above its keys. Loaded from
;; config/email.el.

;; THE SYNC IN THE PANEL
;; While it runs (SPC m u, config/email/mail.el), above the panel's keys:
;; Syncing and for how long, then each account: ○ waiting, ● syncing
;; (pushing, then pulling, lieer's bar and its count under it), ✓ done, ✗
;; failed; then the index (notmuch new). Read from what the sync prints as it
;; comes: its command's markers (== ACCOUNT, !! ACCOUNT failed, -- indexing)
;; and lieer's (pull: ..., its bars, tqdm's: DESCRIPTION: 11%|█  | 118/1033
;; [...], each redrawn after a carriage return). Not running, one line: when
;; an account was last synced (lieer's state file written) and ⟳ Sync, or,
;; the last sync failed, which account, until its log's opened. A click on
;; the block (RET too): the sync's log, a tab in mail's main area; on ⟳ Sync,
;; a sync.

(defvar +my/email--sync nil
  "The sync of this session going on, or the last one: a plist, :start and
:end (`float-time'), :ok, :seen (its log opened), :index (nil, running,
done, failed), :pending (output not yet a whole line), :accounts, a list of
\(NAME . PLIST): :state (waiting, running, done, failed), :phase, :done,
:total.")

(defvar +my/email--sync-clock nil
  "The timer redrawing the sync's block each second while it runs.")

(defvar +my/email--sync-soon nil
  "The timer redrawing the sync's block once output came.")

;; ====== ITS STATE ======

(defun +my/email--sync-start ()
  "A sync starting: every account waiting; its block redrawn each second."
  (setq +my/email--sync
        (list :start (float-time)
              :accounts (mapcar (lambda (account) (list (plist-get account :name) :state 'waiting))
                                (+my/email-accounts))))
  (when (timerp +my/email--sync-clock)
    (cancel-timer +my/email--sync-clock))
  (setq +my/email--sync-clock (run-with-timer 1 1 #'+my/email--sync-redraw)))

(defun +my/email--sync-end (ok)
  "The sync ended, OK (t) or failed: what was running, done or failed."
  (when (timerp +my/email--sync-clock)
    (cancel-timer +my/email--sync-clock))
  (setq +my/email--sync-clock nil)
  (when-let* ((running (+my/email--sync-running)))
    (+my/email--sync-set running :state (if ok 'done 'failed)))
  (when (eq (plist-get +my/email--sync :index) 'running)
    (setq +my/email--sync (plist-put +my/email--sync :index (if ok 'done 'failed))))
  (setq +my/email--sync (plist-put (plist-put +my/email--sync :end (float-time)) :ok ok))
  (+my/email--sync-redraw))

(defun +my/email--sync-running-p ()
  "Non-nil while a sync runs."
  (and +my/email--sync (not (plist-get +my/email--sync :end))))

(defun +my/email--sync-entry (name)
  "Account NAME's entry in the sync's state, added if it isn't there."
  (or (assoc name (plist-get +my/email--sync :accounts))
      (let ((entry (list name :state 'waiting)))
        (setq +my/email--sync (plist-put +my/email--sync :accounts
                                         (append (plist-get +my/email--sync :accounts) (list entry))))
        entry)))

(defun +my/email--sync-set (entry &rest properties)
  "ENTRY's PROPERTIES (KEY VALUE...) set."
  (while properties
    (setcdr entry (plist-put (cdr entry) (pop properties) (pop properties)))))

(defun +my/email--sync-running ()
  "The entry of the account syncing, or nil."
  (seq-find (lambda (entry) (eq (plist-get (cdr entry) :state) 'running))
            (plist-get +my/email--sync :accounts)))

(defun +my/email--sync-count (text)
  "The running account's bar's count from TEXT (tqdm's 118/1033 [...])."
  (when-let* ((running (+my/email--sync-running))
              ((string-match "\\([0-9]+\\)/\\([0-9]+\\) \\[" text)))
    (+my/email--sync-set running
                         :done (string-to-number (match-string 1 text))
                         :total (string-to-number (match-string 2 text)))))

(defun +my/email--sync-line (line)
  "LINE of the sync's output into its state (see above)."
  (let ((running (+my/email--sync-running)))
    (cond ((string-match "\\`== \\(.+\\)\\'" line)
           (when running (+my/email--sync-set running :state 'done))
           (+my/email--sync-set (+my/email--sync-entry (match-string 1 line))
                                :state 'running :phase "pushing" :done nil :total nil))
          ((string-match "\\`!! \\(.+\\)\\'" line)
           (+my/email--sync-set (+my/email--sync-entry (match-string 1 line)) :state 'failed))
          ((string-prefix-p "-- indexing" line)
           (when running (+my/email--sync-set running :state 'done))
           (setq +my/email--sync (plist-put +my/email--sync :index 'running)))
          (running
           (when (string-prefix-p "pull:" line)
             (+my/email--sync-set running :phase "pulling"))
           (+my/email--sync-count line)))))

(defun +my/email--sync-output (output)
  "OUTPUT of the sync, as it comes (`+my/email-run''s), into its state; its
block redrawn soon."
  (when +my/email--sync
    (let* ((text (replace-regexp-in-string
                  "\e\\[[0-9;?]*[A-Za-z]" ""
                  (concat (or (plist-get +my/email--sync :pending) "") output)))
           (lines (split-string text "[\r\n]")))
      (setq +my/email--sync (plist-put +my/email--sync :pending (car (last lines))))
      (dolist (line (butlast lines))
        (+my/email--sync-line (string-trim line)))
      ;; tqdm's bar, redrawn after a carriage return: not a whole line yet.
      (+my/email--sync-count (car (last lines)))))
  (unless (timerp +my/email--sync-soon)
    (setq +my/email--sync-soon
          (run-with-timer 0.3 nil (lambda ()
                                    (setq +my/email--sync-soon nil)
                                    (+my/email--sync-redraw))))))

;; ====== ITS BLOCK ======

(defvar +my/email-sync-log-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'+my/email-sync-log)
    (define-key map [return] #'+my/email-sync-log)
    (define-key map [down-mouse-1] #'ignore)
    (define-key map [mouse-1] #'+my/email-sync-log)
    map)
  "Keys on the panel's sync block: RET or a click, its log.")

(defvar +my/email-sync-start-map
  (let ((map (make-sparse-keymap)))
    (define-key map (kbd "RET") #'+my/email-sync)
    (define-key map [return] #'+my/email-sync)
    (define-key map [down-mouse-1] #'ignore)
    (define-key map [mouse-1] #'+my/email-sync)
    map)
  "Keys on the panel's ⟳ Sync: RET or a click, a sync.")

(defun +my/email--sync-width ()
  "The panel's width, in columns."
  (if-let* ((window (get-buffer-window "*notmuch-hello*" t)))
      (window-body-width window)
    +my/email-panel-width))

(defun +my/email--sync-row (left right &optional right-face)
  "A line of the block: LEFT, then RIGHT on the right (in RIGHT-FACE)."
  (concat left
          (propertize " " 'display `(space :align-to (- right ,(+ 3 (string-width right)))))
          (propertize right 'face (or right-face 'shadow))
          " \n"))

(defun +my/email--sync-bar (done total width)
  "A bar WIDTH cells wide, DONE of TOTAL filled."
  (let ((filled (if (> total 0) (min width (round (* width (/ (float done) total)))) 0)))
    (concat (propertize (make-string filled ?▰) 'face '+my/email-progress)
            (propertize (make-string (- width filled) ?▱) 'face 'shadow))))

(defun +my/email--sync-account (entry width)
  "ENTRY's lines in the block (see above), WIDTH columns."
  (let* ((state (plist-get (cdr entry) :state))
         (right (pcase state
                  ('running (plist-get (cdr entry) :phase))
                  (_ (symbol-name state))))
         (mark (pcase state
                 ('running (propertize "●" 'face '+my/email-progress))
                 ('done (propertize "✓" 'face 'success))
                 ('failed (propertize "✗" 'face 'error))
                 (_ (propertize "○" 'face 'shadow))))
         (name (truncate-string-to-width (car entry) (max 8 (- width 9 (string-width right))) nil nil "…"))
         (total (plist-get (cdr entry) :total)))
    (concat (+my/email--sync-row (concat "  " mark " " name) right
                                 (pcase state ('running '+my/email-progress) ('failed 'error) (_ 'shadow)))
            (when (and (eq state 'running) total)
              (let ((count (format "%d / %d" (plist-get (cdr entry) :done) total)))
                (+my/email--sync-row (concat "    " (+my/email--sync-bar (plist-get (cdr entry) :done) total
                                                                        (max 4 (- width 10 (string-width count)))))
                                     count))))))

(defun +my/email--ago (time)
  "TIME as how long ago: just now, 5 min ago, 3 h ago, Dec 9."
  (let ((seconds (float-time (time-subtract nil time))))
    (cond ((< seconds 60) "just now")
          ((< seconds 3600) (format "%d min ago" (/ seconds 60)))
          ((< seconds 86400) (format "%d h ago" (/ seconds 3600)))
          (t (format-time-string "%b %-d" time)))))

(defun +my/email--last-synced ()
  "When an account was last synced (lieer's state file written), or nil."
  (car (sort (delq nil (mapcar (lambda (account)
                                 (file-attribute-modification-time
                                  (file-attributes (expand-file-name ".state.gmailieer.json"
                                                                     (plist-get account :dir)))))
                               (+my/email-accounts)))
             (lambda (a b) (time-less-p b a)))))

(defun +my/email--sync-idle ()
  "The block's one line when no sync runs (see above)."
  (let* ((failed (and +my/email--sync (not (plist-get +my/email--sync :ok))
                      (not (plist-get +my/email--sync :seen))))
         (button (propertize (concat (+my/email--icon "nf-md-sync") " Sync")
                             'keymap +my/email-sync-start-map 'mouse-face '+my/email-hover
                             'pointer 'hand 'help-echo "Sync every account"))
         (label (if failed
                    (let ((names (mapcar #'car (seq-filter (lambda (entry) (eq (plist-get (cdr entry) :state) 'failed))
                                                           (plist-get +my/email--sync :accounts)))))
                      (concat (propertize "✗" 'face 'error) " "
                              (propertize (truncate-string-to-width
                                           (if names (format "%s failed" (string-join names ", ")) "Indexing failed")
                                           (- (+my/email--sync-width) 14) nil nil "…")
                                          'face 'error)))
                  (concat (propertize "✓" 'face 'success) " "
                          (propertize (if-let* ((time (+my/email--last-synced)))
                                          (format "Synced %s" (+my/email--ago time))
                                        "Not synced yet")
                                      'face 'shadow))))
         ;; Its mark and words a link to the log (as Sync, its icon and word:
         ;; under the pointer only they're highlighted), not the room before.
         (label (if (get-buffer "*email: sync*")
                    (propertize label 'keymap +my/email-sync-log-map 'mouse-face '+my/email-hover
                                'pointer 'hand 'help-echo "The sync's log")
                  label)))
    (concat "  " label
            (propertize " " 'display `(space :align-to (- right ,(+ 3 (string-width button)))))
            button " \n")))

(defun +my/email--sync-block ()
  "The panel's sync block, a string (see above); nil without accounts."
  (when (+my/email-accounts)
    (propertize
     (if (not (+my/email--sync-running-p))
         (+my/email--sync-idle)
       (let ((width (+my/email--sync-width))
             (seconds (round (- (float-time) (plist-get +my/email--sync :start))))
             (index (plist-get +my/email--sync :index)))
         (propertize
          (concat (+my/email--sync-row (concat "  " (+my/email--icon "nf-md-sync" '+my/email-progress) " "
                                               (propertize "Syncing" 'face '+my/email-heading))
                                       (format "%d:%02d" (/ seconds 60) (% seconds 60)))
                  (mapconcat (lambda (entry) (+my/email--sync-account entry width))
                             (plist-get +my/email--sync :accounts) "")
                  (+my/email--sync-account (list "Index" :state (or index 'waiting) :phase "indexing") width))
          'keymap +my/email-sync-log-map 'mouse-face '+my/email-hover 'pointer 'hand
          'help-echo "The sync's log")))
     '+my/email-sync t)))

(defun +my/email--sync-redraw ()
  "The panel's sync block drawn again, if the panel's open; the cursor kept
where it was in it, the keys kept at the panel's bottom."
  (when-let* ((buffer (get-buffer "*notmuch-hello*")))
    (with-current-buffer buffer
      (when-let* ((start (text-property-any (point-min) (point-max) '+my/email-sync t)))
        (let* ((end (or (next-single-property-change start '+my/email-sync) (point-max)))
               (windows (mapcar (lambda (window) (cons window (window-point window)))
                                (get-buffer-window-list buffer nil t)))
               (here (point))
               (inhibit-read-only t)
               (buffer-undo-list t)
               (block (+my/email--sync-block)))
          (when block
            (save-excursion
              (goto-char start)
              (delete-region start end)
              (insert block))
            ;; Points in it, at the same place or its end; after it, moved by
            ;; its change in length.
            (let ((change (- (length block) (- end start))))
              (dolist (pair (cons (cons nil here) windows))
                (let ((point (cdr pair)))
                  (setq point (cond ((< point start) point)
                                    ((< point end) (min point (+ start (length block) -1)))
                                    (t (+ point change))))
                  (if (car pair) (set-window-point (car pair) point) (goto-char point)))))
            (+my/email--panel-fit)))))))

;; ====== ITS LOG ======

(defun +my/email-sync-log ()
  "The sync's log (*email: sync*), a tab in mail's main area: a window
showing a mail list, else one that isn't a side window."
  (interactive)
  (if-let* ((log (get-buffer "*email: sync*")))
      (let ((window (or (seq-find (lambda (window)
                                    (and (not (window-parameter window 'window-side))
                                         (string-match-p +my/email--list-name
                                                         (buffer-name (window-buffer window)))))
                                  (window-list nil 'nomini))
                        (seq-find (lambda (window) (not (window-parameter window 'window-side)))
                                  (window-list nil 'nomini)))))
        (when +my/email--sync
          (setq +my/email--sync (plist-put +my/email--sync :seen t)))
        (select-window window)
        (switch-to-buffer log)
        (+my/email--sync-redraw))
    (message "Email: no sync yet (SPC m u)")))
