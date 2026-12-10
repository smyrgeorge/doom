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

(defun +my/email-sync ()
  "Sync every account, then notmuch's index (SPC m u), in *email: sync*,
its progress in mail's panel. Its buffer."
  (interactive)
  (when-let* ((running (+my/email--running)))
    (user-error "Email: %s is still running, wait for it"
                (string-remove-prefix "*email: " (string-trim-right (buffer-name running) "\\*"))))
  (+my/email--sync-start)
  (prog1 (+my/email-run "sync" (+my/email-sync-command)
                        (lambda (ok)
                          (+my/email--sync-end ok)
                          (when (fboundp 'notmuch-refresh-all-buffers)
                            (notmuch-refresh-all-buffers))
                          (message (if ok "Email: synced"
                                     "Email: the sync failed (mail's panel says which; a click there, its log)")))
                        #'+my/email--sync-output t)
    (+my/email--sync-redraw)))
