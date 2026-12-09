;;; tests/unit/test-email.el -*- lexical-binding: t; -*-
;; config/email.el: accounts found on disk, the searches made from them, the
;; sync (an account failing doesn't stop the others), sending through the
;; From's account, notmuch's config made and added to, adding an account,
;; drafts, what a session is told. lieer (gmi) is a stand-in noting its
;; arguments; notmuch is the real one, in a folder of the test's (skipped
;; where it isn't installed).

(+test-load "config/email")

;; ====== HELPERS ======

(defun +test-email--program (dir name script)
  "A program NAME in DIR running SCRIPT (sh), its arguments noted in
DIR/NAME.log, a line each run."
  (let ((file (expand-file-name name dir)))
    (with-temp-file file
      (insert "#!/bin/sh\n"
              "echo \"$*\" >> \"$(dirname \"$0\")/" name ".log\"\n"
              script "\n"))
    (set-file-modes file #o755)
    file))

(defun +test-email--log (dir name)
  "The lines DIR's program NAME noted."
  (let ((file (expand-file-name (concat name ".log") dir)))
    (and (file-exists-p file)
         (split-string (with-temp-buffer (insert-file-contents file) (buffer-string)) "\n" t))))

(defmacro +test-email (accounts &rest body)
  "BODY with a mail folder of the test's (`+my/email-folder'; ROOT bound to
it) holding ACCOUNTS, ((NAME . ADDRESS)...) as lieer leaves them, and a
folder that isn't one; notmuch's config a file of the test's (none yet);
BIN, a folder first on the PATH."
  (declare (indent 1))
  `(let* ((root (file-name-as-directory (make-temp-file (+test-tmp-file "email/mail-") t)))
          (bin (file-name-as-directory (make-temp-file (+test-tmp-file "email/bin-") t)))
          (+my/email-folder root)
          (+my/email-client-secret (expand-file-name "client_secret.json" root))
          (process-environment
           (append (list (concat "PATH=" bin ":" (getenv "PATH"))
                         (concat "NOTMUCH_CONFIG=" (make-temp-file (+test-tmp-file "email/config-")
                                                                   nil ".absent")))
                   process-environment))
          (exec-path (cons bin exec-path)))
     (delete-file (getenv "NOTMUCH_CONFIG"))
     (dolist (account ,accounts)
       (let ((dir (expand-file-name (car account) root)))
         (make-directory (expand-file-name "mail/cur" dir) t)
         (with-temp-file (expand-file-name ".gmailieer.json" dir)
           (insert (format "{\"account\": %S, \"timeout\": 600}" (cdr account))))))
     (make-directory (expand-file-name "notes" root) t)
     (with-temp-file (expand-file-name "client_secret.json" root) (insert "{}"))
     ,@body))

(defconst +test-email--two '(("personal" . "me@gmail.com") ("work" . "Me@Work.example")))

;; ====== ACCOUNTS ======

(ert-deftest email/accounts-are-lieers-folders ()
  "An account: a folder with lieer's config, its address read there; other
folders, files and dotted folders aren't."
  (+test-email +test-email--two
    (with-temp-file (expand-file-name "README" root) (insert "x"))
    (make-directory (expand-file-name ".notmuch" root) t)
    (should (equal (mapcar (lambda (a) (plist-get a :name)) (+my/email-accounts))
                   '("personal" "work")))
    (should (equal (plist-get (car (+my/email-accounts)) :address) "me@gmail.com"))
    (should (equal (plist-get (car (+my/email-accounts)) :dir)
                   (file-name-as-directory (expand-file-name "personal" root))))))

(ert-deftest email/account-for-an-address-any-case ()
  (+test-email +test-email--two
    (should (equal (plist-get (+my/email-account-for "me@work.example") :name) "work"))
    (should (equal (plist-get (+my/email-account-for "ME@gmail.com") :name) "personal"))
    (should-not (+my/email-account-for "someone@else.example"))))

(ert-deftest email/no-mail-folder-no-accounts ()
  (let ((+my/email-folder (+test-tmp-file "email/none-here")))
    (should-not (+my/email-accounts))))

;; ====== SEARCHES ======

(ert-deftest email/searches-every-accounts-then-each ()
  "Every account's searches, then each account's on its folder's mail."
  (+test-email +test-email--two
    (let ((searches (+my/email-saved-searches)))
      (should (equal (mapcar (lambda (s) (plist-get s :name)) searches)
                     '("inbox" "unread" "flagged" "sent" "drafts"
                       "personal inbox" "personal unread" "work inbox" "work unread")))
      (should (equal (plist-get (nth 5 searches) :query) "(tag:inbox) and path:personal/**"))
      (should (equal (plist-get (car searches) :key) "i")))))

(ert-deftest email/one-account-no-searches-of-its-own ()
  (+test-email '(("personal" . "me@gmail.com"))
    (should (= (length (+my/email-saved-searches)) (length +my/email-searches)))))

;; ====== THE SYNC ======

(ert-deftest email/sync-every-account-one-failing ()
  "Each account synced (the one failing doesn't stop the next), then the
index, \"new\" dropped; it fails, since one did."
  (+test-email +test-email--two
    (+test-email--program bin "gmi" "case \"$*\" in *personal*) exit 1 ;; esac; exit 0")
    (+test-email--program bin "notmuch" "exit 0")
    (let ((status (call-process "sh" nil nil nil "-c" (+my/email-sync-command))))
      (should (= status 1)))
    (should (equal (+test-email--log bin "gmi")
                   (list (concat "sync -C " root "personal/")
                         (concat "sync -C " root "work/"))))
    (should (equal (+test-email--log bin "notmuch") '("new" "tag -new -- tag:new")))))

(ert-deftest email/sync-all-well ()
  (+test-email +test-email--two
    (+test-email--program bin "gmi" "exit 0")
    (+test-email--program bin "notmuch" "exit 0")
    (should (= (call-process "sh" nil nil nil "-c" (+my/email-sync-command)) 0))))

;; ====== SENDING ======

(defun +test-email--message (from)
  "A message being written, from FROM."
  (let ((buffer (generate-new-buffer "*test message*")))
    (with-current-buffer buffer
      (message-mode)
      (insert "From: " from "\nTo: bob@example.com\nSubject: Monday\n"
              mail-header-separator "\nMonday works.\n"))
    buffer))

(ert-deftest email/sent-through-the-from-accounts-gmail ()
  "gmi send, from the From's account's folder, the message on its stdin."
  (+test-email +test-email--two
    (+test-email--program bin "gmi" "cat > \"$(dirname \"$0\")/stdin\"")
    (let ((buffer (+test-email--message "Me <ME@work.example>")))
      (unwind-protect
          (with-current-buffer buffer (+my/email-send))
        (kill-buffer buffer)))
    (let ((args (car (+test-email--log bin "gmi"))))
      (should (string-search (concat "send --quiet -C " root "work") args))
      (should-not (string-search " -f " args)))
    (should (string-search "Subject: Monday"
                           (with-temp-buffer (insert-file-contents (expand-file-name "stdin" bin))
                                             (buffer-string))))))

(ert-deftest email/no-account-for-the-from-not-sent ()
  (+test-email +test-email--two
    (+test-email--program bin "gmi" "exit 0")
    (let ((buffer (+test-email--message "someone@else.example")))
      (unwind-protect
          (with-current-buffer buffer
            (should-error (+my/email-send) :type 'user-error))
        (kill-buffer buffer)))
    (should-not (+test-email--log bin "gmi"))))

;; ====== NOTMUCH'S CONFIG ======

(ert-deftest email/notmuch-config-made-then-added-to ()
  "None: made (the mail folder its database, new mail tagged new, lieer's
files left out), the database created. Then each address added once."
  (skip-unless (executable-find "notmuch"))
  (+test-email nil
    (+my/email--notmuch-setup "Me" "me@gmail.com")
    (should (equal (+my/email--notmuch-get "database.path") (list (directory-file-name root))))
    (should (equal (+my/email--notmuch-get "user.primary_email") '("me@gmail.com")))
    (should (equal (+my/email--notmuch-get "new.tags") '("new")))
    (should (equal (+my/email--notmuch-get "new.ignore") '("/.*[.](json|lock|bak)$/")))
    (should (file-directory-p (expand-file-name ".notmuch" root)))
    ;; Made once: a second account leaves it.
    (+my/email--notmuch-setup "Someone" "other@x.example")
    (should (equal (+my/email--notmuch-get "user.name") '("Me")))
    (+my/email--notmuch-add-address "me@work.example")
    (+my/email--notmuch-add-address "ME@WORK.example")
    (+my/email--notmuch-add-address "me@gmail.com")
    (should (equal (+my/email--notmuch-get "user.other_email") '("me@work.example")))))

;; ====== ADDING AN ACCOUNT ======

(ert-deftest email/add-account-command ()
  "Signed in, new kept from Gmail, downloaded, indexed, in that order."
  (should (equal (+my/email--add-command "/m/work/" "/m/client.json" "me@work.example")
                 (concat "gmi init -C /m/work -c /m/client.json "
                         (shell-quote-argument "me@work.example")
                         " && gmi set -C /m/work --ignore-tags-local new"
                         " && gmi pull -C /m/work && notmuch new && notmuch tag -new -- tag:new")))
  ;; Again: signed in, then the same setup (a first sign-in that failed left
  ;; it undone).
  (should (equal (+my/email--reauth-command "/m/work/" "/m/client.json")
                 (concat "gmi auth -f -C /m/work -c /m/client.json"
                         " && gmi set -C /m/work --ignore-tags-local new"
                         " && gmi pull -C /m/work && notmuch new && notmuch tag -new -- tag:new"))))

(ert-deftest email/add-account-named-by-its-address ()
  "Only the address asked: the account's folder is named by it, notmuch's
config made and given it, then signed in and downloaded in its buffer."
  (+test-email +test-email--two
    (let (ran setup added)
      (cl-letf (((symbol-function '+my/email--programs) #'ignore)
                ((symbol-function '+my/email--notmuch-setup) (lambda (_name address) (setq setup address)))
                ((symbol-function '+my/email--notmuch-add-address) (lambda (address) (setq added address)))
                ((symbol-function '+my/email--run) (lambda (name command) (setq ran (list name command)))))
        (+my/email-add-account " george.smyrnaios@example.org ")
        (should (equal (car ran) "george.smyrnaios@example.org"))
        (should (string-prefix-p (concat "gmi init -C "
                                         (shell-quote-argument (concat root "george.smyrnaios@example.org")))
                                 (cadr ran)))
        (should (file-directory-p (expand-file-name "george.smyrnaios@example.org" root)))
        (should (equal (list setup added) '("george.smyrnaios@example.org" "george.smyrnaios@example.org")))))))

(ert-deftest email/add-account-refuses ()
  "Not an address, one that can't name a folder, a folder of its name that's
not an account, no Google Cloud client: said, nothing run."
  (+test-email +test-email--two
    (cl-letf (((symbol-function '+my/email--programs) #'ignore)
              ((symbol-function '+my/email--run) (lambda (&rest _) (error "Ran"))))
      (should-error (+my/email-add-account "personal") :type 'user-error)
      (should-error (+my/email-add-account "odd!name@example.org") :type 'user-error)
      (make-directory (expand-file-name "taken@example.org" root))
      (should-error (+my/email-add-account "taken@example.org") :type 'user-error)
      (delete-file +my/email-client-secret)
      (should (string-search "docs/email.md"
                             (cadr (should-error (+my/email-add-account "new@example.org")
                                                 :type 'user-error)))))))

(ert-deftest email/add-account-again-signs-in-again ()
  "An account's address (any case, whatever its folder's name): signed in
again, in its folder."
  (+test-email +test-email--two
    (let (ran)
      (cl-letf (((symbol-function '+my/email--programs) #'ignore)
                ((symbol-function '+my/email--run) (lambda (name command) (setq ran (list name command)))))
        (+my/email-add-account "ME@work.example")
        (should (equal (car ran) "work"))
        (should (string-prefix-p (concat "gmi auth -f -C " (shell-quote-argument (concat root "work")))
                                 (cadr ran)))))))

(ert-deftest email/account-names ()
  "Letters, digits, ., - and _, a letter or digit first and last; not ending
as the files notmuch skips."
  (dolist (name '("gmail" "work" "george.smyrnaios" "my-mail_2" "a" "a.b.c"
                  "smyrgeorge@gmail.com" "george.smyrnaios@example.org" "me+lists@example.org"))
    (should (+my/email--valid-name-p name)))
  (dolist (name '("" ".hidden" "trailing." "-x" "x-" "has space" "a/b" "@x" "x@"
                  "mail.json" "x.lock" "old.bak"))
    (should-not (+my/email--valid-name-p name))))

;; ====== DRAFTS ======

(ert-deftest email/a-draft-opens-not-sent ()
  "A draft: To, Subject, the text in, modified (closing it asks), shown in
mail's pane when one shows mail."
  (skip-unless (executable-find "notmuch"))
  (+test-with-reset
    (+test-email '(("personal" . "me@gmail.com"))
      (+my/email--notmuch-setup "Me" "me@gmail.com")
      (require 'notmuch)
      (let ((list (get-buffer-create "*test mail list*")))
        (with-current-buffer list (notmuch-search-mode))
        (split-window)
        (set-window-buffer (next-window) list)
        (let ((name (+my/email-draft "bob@example.com" "Monday" "Monday works.\n")))
          (with-current-buffer name
            (should (derived-mode-p 'notmuch-message-mode))
            (should (equal (message-fetch-field "to") "bob@example.com"))
            (should (equal (message-fetch-field "subject") "Monday"))
            (should (string-search "Monday works.\n" (buffer-string)))
            (should (string-search "me@gmail.com" (message-fetch-field "from")))
            (should (buffer-modified-p))
            (set-buffer-modified-p nil))
          (should (eq (window-buffer (selected-window)) (get-buffer name)))
          (should-not (get-buffer-window list))
          (kill-buffer name))
        (kill-buffer list)))))

;; ====== FOR YOUR AGENTS ======

(ert-deftest email/a-session-is-told-how-many-not-which ()
  "How many accounts, not their names (a name can be its address)."
  (skip-unless (executable-find "notmuch"))
  (+test-email +test-email--two
    (let ((told (+my/email-agent-context)))
      (should (string-search "2 Google accounts (each a folder of ~/Mail)" told))
      (should-not (string-search "personal" told))
      (should (string-search "skills/email/SKILL.md" told))
      (should-not (string-search "me@gmail.com" told))
      (should-not (string-search "Work.example" told))))
  (+test-email nil
    (should-not (+my/email-agent-context)))
  (should (memq #'+my/email-agent-context +my/agent-shell-context-functions)))
