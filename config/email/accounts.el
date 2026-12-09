;;; $DOOMDIR/config/email/accounts.el -*- lexical-binding: t; -*-
;; The accounts: folders of `+my/email-folder' lieer keeps, and adding one.
;; Loaded from config/email.el.

;; THE ACCOUNTS
;; Found on disk each time: a folder of the mail folder with lieer's
;; .gmailieer.json, its "account" the address. Nothing about them is kept
;; anywhere else.
(defun +my/email-root ()
  "The mail folder, as a directory name."
  (file-name-as-directory (expand-file-name +my/email-folder)))

(defun +my/email--address (config)
  "The address in lieer's CONFIG file (.gmailieer.json), or nil."
  (ignore-errors
    (let ((json (json-parse-string (with-temp-buffer
                                     (insert-file-contents config)
                                     (buffer-string))
                                   :object-type 'alist)))
      (let ((address (alist-get 'account json)))
        (and (stringp address) (string-search "@" address) address)))))

(defun +my/email-accounts ()
  "The accounts, by name: (:name NAME :address ADDRESS :dir DIR) each, a
folder of the mail folder lieer keeps (NAME the folder's)."
  (let ((root (+my/email-root)))
    (when (file-directory-p root)
      (seq-keep (lambda (dir)
                  (let ((config (expand-file-name ".gmailieer.json" dir)))
                    (when (and (file-directory-p dir) (file-exists-p config))
                      (list :name (file-name-nondirectory dir)
                            :address (+my/email--address config)
                            :dir (file-name-as-directory dir)))))
                (directory-files root t "\\`[^.]")))))

(defun +my/email-account-for (address)
  "The account whose address is ADDRESS (any case), or nil."
  (seq-find (lambda (account)
              (let ((own (plist-get account :address)))
                (and own (string-equal-ignore-case own address))))
            (+my/email-accounts)))

;; THE MAIL FOLDER, YOURS ONLY
;; Made readable by you only (no other user of the machine reads your mail or
;; an account's sign-in), as each account is added.
(defun +my/email--private-root ()
  "The mail folder made, if it isn't, and readable by you only."
  (let ((root (+my/email-root)))
    (make-directory root t)
    (set-file-modes root #o700)
    root))

;; NOTMUCH'S CONFIG
;; Its own file (~/.notmuch-config, or $NOTMUCH_CONFIG), never this repo's:
;; made once, the first account added (the mail folder its database; new mail
;; tagged "new", lieer's files left out of the index), then each account's
;; address added to it (your other addresses: a reply is from the one it was
;; sent to, a new message asks among them).
(defun +my/email--notmuch (&rest args)
  "Run notmuch with ARGS: (STATUS OUTPUT ERRORS), its stdout and stderr
trimmed. Apart: without a config, notmuch config get says so on stderr, and
exits 0."
  (let ((errors (make-temp-file "notmuch-errors")))
    (unwind-protect
        (with-temp-buffer
          (let ((status (apply #'call-process "notmuch" nil (list t errors) nil args)))
            (list status (string-trim (buffer-string))
                  (string-trim (with-temp-buffer
                                 (insert-file-contents errors)
                                 (buffer-string))))))
      (delete-file errors))))

(defun +my/email--notmuch-get (key)
  "KEY of notmuch's config: its values (a list, empty if none or no config)."
  (pcase-let ((`(,status ,output ,_) (+my/email--notmuch "config" "get" key)))
    (and (eql status 0) (split-string output "\n" t "[ \t]+"))))

(defun +my/email--notmuch-config-file ()
  "Where notmuch's config is made, when there's none."
  (expand-file-name (or (getenv "NOTMUCH_CONFIG") "~/.notmuch-config")))

(defun +my/email--notmuch-setup (name address)
  "Notmuch's config made (NAME, ADDRESS the first account's), unless it has
one: the mail folder its database, created."
  (unless (+my/email--notmuch-get "database.path")
    (let ((file (+my/email--notmuch-config-file)))
      (make-directory (file-name-directory file) t)
      (with-temp-file file
        (insert "# notmuch's config, made by M-x +my/email-add-account (~/.config/doom, docs/email.md).\n"
                "[database]\npath=" (directory-file-name (+my/email-root)) "\n\n"
                "[user]\nname=" name "\nprimary_email=" address "\n\n"
                ;; lieer: what it pulls tagged new (dropped after a sync), its
                ;; own files not mail.
                "[new]\ntags=new\nignore=/.*[.](json|lock|bak)$/\n\n"
                "[search]\nexclude_tags=deleted;spam;trash\n\n"
                "[maildir]\nsynchronize_flags=true\n"))
      (set-file-modes file #o600))
    (+my/email--private-root)
    (+my/email--check (+my/email--notmuch "new" "--quiet") "notmuch new")
    ;; lieer reads new.tags from the database, where it overrides the file's.
    (+my/email--check (+my/email--notmuch "config" "set" "--database" "new.tags" "new")
                      "notmuch config set")))

(defun +my/email--check (result what)
  "RESULT of `+my/email--notmuch': an error naming WHAT if it failed."
  (unless (eql (car result) 0)
    (error "%s failed: %s" what (if (string-empty-p (nth 2 result)) (nth 1 result) (nth 2 result)))))

(defun +my/email--notmuch-add-address (address)
  "ADDRESS one of yours in notmuch's config (the primary one if there's none)."
  (let ((primary (car (+my/email--notmuch-get "user.primary_email")))
        (others (+my/email--notmuch-get "user.other_email")))
    (cond ((null primary)
           (+my/email--check (+my/email--notmuch "config" "set" "user.primary_email" address)
                             "notmuch config set"))
          ((seq-some (lambda (own) (string-equal-ignore-case own address)) (cons primary others)))
          (t (+my/email--check (apply #'+my/email--notmuch "config" "set" "user.other_email"
                                      (append others (list address)))
                               "notmuch config set")))))

;; ADDING AN ACCOUNT
;; M-x +my/email-add-account: its address, which names it (its folder, its
;; searches); then, in a buffer of its own (lieer's progress), the sign-in to
;; Google (lieer opens the browser), "new" kept from Gmail, the first
;; download (a big mailbox: a while) and the index; the mail folder, the
;; account's and its sign-in readable by you only. An account's address
;; again: signed in again, then its setup done (one whose first sign-in failed
;; is finished). Your Google Cloud client is needed first
;; (`+my/email-client-secret').
(defun +my/email--client-secret ()
  "The Google Cloud client's file, or an error saying how to make it."
  (let ((file (expand-file-name +my/email-client-secret)))
    (unless (file-exists-p file)
      (user-error "No Google Cloud client at %s: make one and save its JSON there (docs/email.md)"
                  (abbreviate-file-name file)))
    file))

(defun +my/email--programs ()
  "An error unless notmuch and lieer (gmi) are installed."
  (dolist (program '("notmuch" "gmi"))
    (unless (executable-find program)
      (user-error "%s isn't installed: scripts/tools.sh" program))))

(defun +my/email--valid-name-p (name)
  "Non-nil if NAME, an address, can be an account's folder (and a search's
word): letters, digits, ., -, _, @ and +, a letter or digit first and last;
not ending as the files notmuch skips (lieer's: .json, .lock, .bak), which
would leave its mail out."
  (and (string-match-p "\\`[A-Za-z0-9]\\(?:[A-Za-z0-9._@+-]*[A-Za-z0-9]\\)?\\'" name)
       (not (string-match-p "\\.\\(?:json\\|lock\\|bak\\)\\'" name))))

(defun +my/email--setup-steps (dir)
  "The commands after DIR's account is signed in: its folder and its sign-in
yours only (lieer writes the sign-in, a token that reads and sends your mail,
readable by everyone; rewriting it later keeps its mode), \"new\" kept from
Gmail, its mail pulled (all of it the first time, else what changed), the
index."
  (let ((credentials (shell-quote-argument (expand-file-name ".credentials.gmailieer.json" dir)))
        (dir (shell-quote-argument (directory-file-name dir))))
    (list (format "chmod 700 %s" dir)
          (format "chmod 600 %s" credentials)
          (format "gmi set -C %s --ignore-tags-local new" dir)
          (format "gmi pull -C %s" dir)
          "notmuch new"
          "notmuch tag -new -- tag:new")))

(defun +my/email--add-command (dir secret address)
  "The shell command adding ADDRESS's account in DIR, signed in with SECRET."
  (string-join (cons (format "gmi init -C %s -c %s %s"
                             (shell-quote-argument (directory-file-name dir))
                             (shell-quote-argument secret) (shell-quote-argument address))
                     (+my/email--setup-steps dir))
               " && "))

(defun +my/email--reauth-command (dir secret)
  "The shell command signing DIR's account in again with SECRET, then its
setup done (an account whose first sign-in failed: finished)."
  (string-join (cons (format "gmi auth -f -C %s -c %s"
                             (shell-quote-argument (directory-file-name dir))
                             (shell-quote-argument secret))
                     (+my/email--setup-steps dir))
               " && "))

(defun +my/email--run (name command)
  "Run COMMAND in *email: NAME* (config/email/run.el), account NAME's; the
searches made again once it's done."
  (+my/email-run name command
                 (lambda (ok)
                   (if ok
                       (progn (+my/email-searches-update)
                              (message "Email: %s is ready" name))
                     (message "Email: %s failed, see *email: %s*" name name)))))

(defun +my/email-add-account (address)
  "Add ADDRESS's account: a folder of the mail folder named ADDRESS, signed
in to Google, downloaded. ADDRESS an account's already (whatever its
folder's name): signed in again, its setup done."
  (interactive (list (read-string "The account's address: ")))
  (+my/email--programs)
  (let ((address (string-trim address)))
    (unless (string-match-p "\\`[^@ \t]+@[^@ \t]+\\'" address)
      (user-error "Not an address: %S" address))
    (let ((secret (+my/email--client-secret))
          (account (+my/email-account-for address)))
      (if account
          (+my/email--run (plist-get account :name)
                          (+my/email--reauth-command (plist-get account :dir) secret))
        (let ((dir (expand-file-name address (+my/email-root))))
          (unless (+my/email--valid-name-p address)
            (user-error "%s can't name a folder: letters, digits, ., -, _, @ and + only" address))
          (when (file-exists-p dir)
            (user-error "%s is there already, not an account: move it away first"
                        (abbreviate-file-name dir)))
          (+my/email--notmuch-setup (or (and (stringp user-full-name)
                                             (not (string-empty-p user-full-name))
                                             user-full-name)
                                        (read-string "Your name, on your mail: "))
                                    address)
          (+my/email--notmuch-add-address address)
          (+my/email--private-root)
          (make-directory dir t)
          (+my/email--run address (+my/email--add-command dir secret address)))))))
