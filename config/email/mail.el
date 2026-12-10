;;; $DOOMDIR/config/email/mail.el -*- lexical-binding: t; -*-
;; Mail opened (SPC o e), its searches, the sync. Loaded from config/email.el.

;; SEARCHES
;; Every account's (`+my/email-searches'), then each account's
;; (`+my/email-account-searches', its folder's mail: path:NAME/**), made from
;; the accounts there are, each time mail opens or one is added.
(defun +my/email--account-query (account query)
  "QUERY on ACCOUNT's mail only."
  (format "(%s) and path:%s/**" query (plist-get account :name)))

(defun +my/email-saved-searches ()
  "Notmuch's saved searches: every account's, then each account's."
  (append (copy-tree +my/email-searches)
          (let ((accounts (+my/email-accounts)))
            ;; One account: its mail is every account's, no need to say so.
            (when (cdr accounts)
              (mapcan (lambda (account)
                        (mapcar (lambda (search)
                                  (list :name (format "%s %s" (plist-get account :name)
                                                      (plist-get search :name))
                                        :query (+my/email--account-query
                                                account (plist-get search :query))))
                                +my/email-account-searches))
                      accounts)))))

(defun +my/email-searches-update ()
  "The saved searches made again (an account added); mail's first page too,
if it's open."
  (when (featurep 'notmuch)
    (setq notmuch-saved-searches (+my/email-saved-searches))
    (when-let* ((hello (get-buffer "*notmuch-hello*")))
      (with-current-buffer hello (notmuch-hello-update)))))

;; MAIL OPENED
;; SPC o e: Doom's =notmuch, with this config's searches: a workspace of its
;; own (*notmuch*), its first page a panel on the left, the inbox beside it
;; (see DOOM'S WAY below), a thread in a popup.
;; Tiling, mail one of its applications, has it in a pane instead
;; (config/tiling/apps.el).

(defun +my/email-open ()
  "Mail (SPC o e): Doom's =notmuch, with this config's searches."
  (interactive)
  (unless (executable-find "notmuch")
    (user-error "notmuch isn't installed: scripts/tools.sh"))
  (require 'notmuch)
  (setq notmuch-saved-searches (+my/email-saved-searches))
  (=notmuch))

;; DOOM'S WAY: THE INBOX AT ONCE, LISTS IN THE MAIN AREA
;; Doom shows its dashboard in a new workspace, and mail's first page is a
;; popup on the left: the dashboard stayed in the main window. A list (a
;; search, a tree) opened from that popup can't take the popup's window, and
;; Emacs split the main one instead (a frame wider than
;; `split-width-threshold'), the dashboard left beside it. So mail opened
;; (`+notmuch-home-function') shows its first search, the inbox, in the main
;; window; and a list shown from a side window goes where the last list is,
;; or the dashboard, else some window: never a new split.
(defconst +my/email--list-name
  "\\`\\*notmuch-\\(?:saved-search\\|search\\|tree\\)-"
  "The names notmuch gives its lists (a saved search's, a search's, a tree's).")

(defun +my/email--list-from-panel-p (buffer-or-name _action)
  "Non-nil for a mail list (BUFFER-OR-NAME) shown from a side window (Doom's
mail panel)."
  (and (string-match-p +my/email--list-name
                       (if (bufferp buffer-or-name) (buffer-name buffer-or-name) buffer-or-name))
       (window-parameter (selected-window) 'window-side)))

(defun +my/email--display-list (buffer alist)
  "Show BUFFER, a mail list, in the main window showing a list or Doom's
dashboard (ALIST, `display-buffer''s); nil if none does."
  (when-let* ((window (seq-find (lambda (window)
                                  (and (not (window-parameter window 'window-side))
                                       (not (window-dedicated-p window))
                                       (with-current-buffer (window-buffer window)
                                         (or (string-match-p +my/email--list-name (buffer-name))
                                             (derived-mode-p '+doom-dashboard-mode)))))
                                (window-list nil 'nomini))))
    (window--display-buffer buffer window 'reuse alist)))

(defconst +my/email--list-rule
  '(+my/email--list-from-panel-p (+my/email--display-list display-buffer-use-some-window))
  "Mail's lists shown from its panel: in the main area (see above).")

(defun +my/email-lists-in-main ()
  "`+my/email--list-rule' first in `display-buffer-alist', and in Doom's
popups' list too: setting a popup rule replaces the one with the other."
  (when (boundp '+popup--display-buffer-alist)
    (setq +popup--display-buffer-alist
          (cons +my/email--list-rule (delete +my/email--list-rule +popup--display-buffer-alist))))
  (setq display-buffer-alist
        (cons +my/email--list-rule (delete +my/email--list-rule display-buffer-alist))))

(defun +my/email-home ()
  "Mail's home, Doom's way (`+notmuch-home-function'): its first page, then
its first search (the inbox) in the main window, Doom's dashboard's place."
  (notmuch-hello)
  (when-let* ((first (car notmuch-saved-searches))
              (main (seq-find (lambda (window) (not (window-parameter window 'window-side)))
                              (window-list nil 'nomini))))
    (select-window main)
    (notmuch-search (plist-get first :query))))

;; THE SYNC
;; SPC m u (Doom's key, `+my/email-sync' in its command's place) runs this
;; shell command in *email: sync* (config/email/run.el), no window shown: its
;; progress in mail's panel (config/email/progress.el), its log a click on it
;; away. Each account's folder (lieer's config there) synced in turn, its
;; failure remembered, not stopping the others; then the index, "new"
;; dropped; it fails if one did. Markers for the panel: == ACCOUNT before
;; each, !! ACCOUNT when one failed, -- indexing. Finished: mail's buffers
;; refreshed.
(defun +my/email-sync-command ()
  "The shell command syncing every account, then notmuch's index."
  ;; Not $status: zsh's (your shell, Doom's sync runs it) is read-only.
  (format (concat "failed=0; for dir in %s*/; do "
                  "[ -f \"$dir.gmailieer.json\" ] || continue; "
                  "echo \"== $(basename \"$dir\")\"; "
                  "gmi sync -C \"$dir\" || { failed=1; echo \"!! $(basename \"$dir\")\"; }; "
                  "done; echo \"-- indexing\"; "
                  "notmuch new && notmuch tag -new -- tag:new && exit $failed")
          (shell-quote-argument (+my/email-root))))

(defun +my/email-sync (&optional auto)
  "Sync every account, then notmuch's index (SPC m u), in *email: sync*,
its progress in mail's panel. Its buffer. AUTO (one made while mail's
open, see below): nothing said, threads not refreshed."
  (interactive)
  (when-let* ((running (+my/email--running)))
    (user-error "Email: %s is still running, wait for it"
                (string-remove-prefix "*email: " (string-trim-right (buffer-name running) "\\*"))))
  (+my/email--sync-start)
  (prog1 (+my/email-run "sync" (+my/email-sync-command)
                        (lambda (ok)
                          (+my/email--sync-end ok)
                          (if auto
                              (+my/email--refresh-lists)
                            (when (fboundp 'notmuch-refresh-all-buffers)
                              (notmuch-refresh-all-buffers))
                            (message (if ok "Email: synced"
                                       "Email: the sync failed (mail's panel says which; a click there, its log)"))))
                        #'+my/email--sync-output t)
    (+my/email--sync-redraw)))

;; A SYNC EVERY FEW MINUTES
;; While mail's open (a buffer of notmuch's: its panel, a list, a thread), a
;; sync every `+my/email-sync-every' minutes, counted from the last sync's
;; end (SPC m u's too), or from mail opened. Another of lieer's runs going
;; on: none, the next try half a minute later. Quiet: its progress and a
;; failure in the panel; then the panel and the lists refreshed, not a
;; thread (you may be reading it: what you unfolded stays). Mail's first
;; buffer turns it on, its last one killed (SPC m q kills them all) off: no
;; timer left.
(defconst +my/email--modes
  '(notmuch-hello-mode notmuch-search-mode notmuch-tree-mode notmuch-show-mode)
  "Mail's modes: its panel, its lists, a thread.")

(defvar +my/email--auto-sync-timer nil
  "The timer of the next sync made while mail's open, or nil: off.")

(defvar +my/email--auto-sync-since nil
  "When mail was opened (`float-time'): the first sync is due from then.")

(defun +my/email--open-p (&optional except)
  "Non-nil if mail's open: a buffer of mail's (`+my/email--modes') other
than EXCEPT."
  (seq-some (lambda (buffer)
              (and (not (eq buffer except))
                   (apply #'provided-mode-derived-p
                          (buffer-local-value 'major-mode buffer) +my/email--modes)))
            (buffer-list)))

(defun +my/email--refresh-lists ()
  "Mail's panel and lists refreshed, not its threads."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (and (derived-mode-p 'notmuch-hello-mode 'notmuch-search-mode 'notmuch-tree-mode)
                 (fboundp 'notmuch-refresh-this-buffer))
        (with-demoted-errors "Email: refreshing a list: %S"
          (notmuch-refresh-this-buffer))))))

(defun +my/email--auto-sync-every ()
  "`+my/email-sync-every' in seconds, or nil: none."
  (and (numberp +my/email-sync-every) (> +my/email-sync-every 0)
       (* 60 +my/email-sync-every)))

(defun +my/email--auto-sync-due ()
  "When the next sync is due (`float-time'): every `+my/email-sync-every'
minutes from the last sync's end, or from mail opened."
  (+ (max (or (plist-get +my/email--sync :end) 0) (or +my/email--auto-sync-since 0))
     (+my/email--auto-sync-every)))

(defun +my/email--auto-sync-schedule ()
  "The next try timed: when the next sync is due, half a minute at least."
  (setq +my/email--auto-sync-timer
        (run-with-timer (max 30 (- (+my/email--auto-sync-due) (float-time))) nil
                        #'+my/email--auto-sync-tick)))

(defun +my/email--auto-sync-tick ()
  "Mail open and a sync due: a sync, unless one of lieer's runs goes on; the
next try timed. Mail closed, or `+my/email-sync-every' nil: off."
  (setq +my/email--auto-sync-timer nil)
  (when (and (+my/email--auto-sync-every) (+my/email--open-p))
    (when (and (>= (float-time) (- (+my/email--auto-sync-due) 1))
               (not (+my/email--running)))
      (with-demoted-errors "Email: a sync: %S"
        (+my/email-sync t)))
    (+my/email--auto-sync-schedule)))

(defun +my/email--auto-sync-stop ()
  "The syncs made while mail's open, off."
  (when (timerp +my/email--auto-sync-timer)
    (cancel-timer +my/email--auto-sync-timer))
  (setq +my/email--auto-sync-timer nil))

(defun +my/email--auto-sync-start-h ()
  "A buffer of mail's made: the syncs on, if they aren't; its killing may
turn them off."
  (add-hook 'kill-buffer-hook #'+my/email--auto-sync-stop-h nil t)
  (when (and (+my/email--auto-sync-every) (not +my/email--auto-sync-timer))
    (setq +my/email--auto-sync-since (float-time))
    (+my/email--auto-sync-schedule)))

(defun +my/email--auto-sync-stop-h ()
  "A buffer of mail's killed: the syncs off if it was mail's last."
  (unless (+my/email--open-p (current-buffer))
    (+my/email--auto-sync-stop)))

(dolist (mode +my/email--modes)
  (add-hook (intern (format "%s-hook" mode)) #'+my/email--auto-sync-start-h))
