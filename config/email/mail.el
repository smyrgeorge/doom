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

;; MAIL, IN ITS PANE
;; SPC o e: mail's first page (notmuch-hello) where tiling puts an
;; application (config/tiling.el: a new pane), or the pane showing it. Its
;; searches and threads then open there, in its place, each a tab.
(defun +my/email-open ()
  "Mail (SPC o e): its first page, in its pane."
  (interactive)
  (unless (executable-find "notmuch")
    (user-error "notmuch isn't installed: scripts/tools.sh"))
  (require 'notmuch)
  (setq notmuch-saved-searches (+my/email-saved-searches))
  ;; In its mode before it's shown: tiling knows it by its mode.
  (let ((buffer (get-buffer-create "*notmuch-hello*")))
    (with-current-buffer buffer
      (unless (derived-mode-p 'notmuch-hello-mode)
        (notmuch-hello-mode)))
    (pop-to-buffer buffer)
    (notmuch-hello)))

;; THE SYNC
;; SPC m u (Doom's key, `+my/email-sync' in its command's place) runs this
;; shell command in *email: sync* (config/email/run.el): each account's
;; folder (lieer's config there) synced in turn, its failure remembered, not
;; stopping the others; then the index, "new" dropped; it fails if one did.
;; Finished: its buffer closed, mail's buffers refreshed.
(defun +my/email-sync-command ()
  "The shell command syncing every account, then notmuch's index."
  ;; Not $status: zsh's (your shell, Doom's sync runs it) is read-only.
  (format (concat "failed=0; for dir in %s*/; do "
                  "[ -f \"$dir.gmailieer.json\" ] || continue; "
                  "echo \"== $(basename \"$dir\")\"; "
                  "gmi sync -C \"$dir\" || failed=1; "
                  "done; notmuch new && notmuch tag -new -- tag:new && exit $failed")
          (shell-quote-argument (+my/email-root))))

(defun +my/email-sync ()
  "Sync every account, then notmuch's index (SPC m u), in *email: sync*."
  (interactive)
  (+my/email-run "sync" (+my/email-sync-command)
                 (lambda (ok)
                   (if (not ok)
                       (message "Email: the sync failed, see *email: sync*")
                     (when-let* ((window (get-buffer-window (current-buffer) t)))
                       (quit-window nil window))
                     (when (fboundp 'notmuch-refresh-all-buffers)
                       (notmuch-refresh-all-buffers))
                     (message "Email: synced")))))
