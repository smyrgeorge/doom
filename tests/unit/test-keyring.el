;;; tests/unit/test-keyring.el -*- lexical-binding: t; -*-
;; config/emacs/keyring.el: secrets saved, got and deleted in the system's
;; keyring, never a file. macOS: `security' is a stand-in (an in-memory
;; Keychain answering its commands, as the real one prints), both for the
;; save (its -i command on stdin) and for auth-source's read; a real stand-in
;; program shows the secret goes on stdin, never in the arguments. Linux: the
;; Secret Service's functions recorded. ~/.authinfo is never read.

(defvar +test-keyring--features-before features
  "The features loaded before config/emacs.el (tests/helper.el's: auth-source
among them).")

(+test-load "config/emacs")

(defvar +test-keyring--features features
  "The features loaded once config/emacs.el has.")

;; ====== A STAND-IN KEYCHAIN (macOS) ======

(defvar +test-keyring--items nil
  "The stand-in Keychain: ((SERVER ACCOUNT PORT) . SECRET).")

(defvar +test-keyring--argv nil
  "The `security' command lines run, the latest first (lists of strings).")

(defvar +test-keyring--stdin nil
  "What `security -i' got on its stdin, the latest first.")

(defun +test-keyring--option (args option)
  "OPTION's value in ARGS (\"-s\" -> the server)."
  (cadr (member option args)))

(defun +test-keyring--find (args)
  "The item ARGS (-s -a [-P]) find, or nil."
  (let ((server (+test-keyring--option args "-s"))
        (account (+test-keyring--option args "-a"))
        (port (+test-keyring--option args "-P")))
    (seq-find (lambda (item)
                (pcase-let ((`(,s ,a ,p) (car item)))
                  (and (equal s server) (or (null account) (equal a account))
                       (or (null port) (equal p port)))))
              +test-keyring--items)))

(defun +test-keyring--password-line (secret)
  "SECRET's line as `security -g' prints it: in quotes; with a backslash or
a byte not ASCII, those bytes octal-escaped, all of them in hex before it."
  (let* ((bytes (encode-coding-string secret 'utf-8))
         (escaped (mapconcat (lambda (byte)
                               (if (and (< 31 byte 127) (/= byte ?\\))
                                   (string byte)
                                 (format "\\%03o" byte)))
                             bytes "")))
    (if (equal escaped secret)
        (format "password: \"%s\"\n" secret)
      (format "password: 0x%s  \"%s\"\n"
              (mapconcat (lambda (byte) (format "%02X" byte)) bytes "")
              escaped))))

(defun +test-keyring--run (args)
  "Run the stand-in `security' with ARGS in the current buffer: its exit status."
  (pcase (car args)
    ("add-internet-password"
     (let ((key (list (+test-keyring--option args "-s") (+test-keyring--option args "-a")
                      (+test-keyring--option args "-P"))))
       (setq +test-keyring--items (cons (cons key (+test-keyring--option args "-w"))
                                         (assoc-delete-all key +test-keyring--items)))
       0))
    ("find-internet-password"
     (let ((item (+test-keyring--find args)))
       (if (not item)
           (progn (insert "security: SecKeychainSearchCopyNext: The specified item could not be found in the keychain.\n")
                  44)
         (pcase-let ((`((,server ,account ,port) . ,secret) item))
           (insert "keychain: \"/Users/me/Library/Keychains/login.keychain-db\"\n"
                   "version: 512\nclass: \"inet\"\nattributes:\n"
                   (format "    \"acct\"<blob>=\"%s\"\n" account)
                   (format "    \"port\"<uint32>=0x%08X \n" (if port (string-to-number port) 0))
                   (format "    \"srvr\"<blob>=\"%s\"\n" server)
                   (+test-keyring--password-line secret)))
         0)))
    ("delete-internet-password"
     (let ((item (+test-keyring--find args)))
       (if item
           (progn (setq +test-keyring--items (delq item +test-keyring--items)) 0)
         44)))
    (_ 1)))

(defun +test-keyring--security-p (program)
  (member program (list "/usr/bin/security" +my/keyring-security-program)))

(defmacro +test-keyring-macos (&rest body)
  "BODY as on macOS, `security' the stand-in, the Keychain empty."
  (declare (indent 0))
  `(+test-on-macos
     (let ((+test-keyring--items nil)
           (+test-keyring--argv nil)
           (+test-keyring--stdin nil))
       (cl-letf* ((call-process (symbol-function 'call-process))
                  (call-process-region (symbol-function 'call-process-region))
                  ;; auth-source's read (its output into its buffer), the forget.
                  ((symbol-function 'call-process)
                   (lambda (program &optional infile destination display &rest args)
                     (if (not (+test-keyring--security-p program))
                         (apply call-process program infile destination display args)
                       (push args +test-keyring--argv)
                       (if (eq destination t)
                           (+test-keyring--run args)
                         (with-temp-buffer (+test-keyring--run args))))))
                  ((symbol-function 'call-process-region)
                   (lambda (start end program &optional delete destination display &rest args)
                     (if (not (+test-keyring--security-p program))
                         (apply call-process-region start end program delete destination display args)
                       (push args +test-keyring--argv)
                       (let ((stdin (buffer-substring-no-properties start end)))
                         (push stdin +test-keyring--stdin)
                         (when delete (delete-region start end))
                         ;; Each line a command, its words as security -i reads them.
                         (let ((status 0))
                           (dolist (line (split-string stdin "\n" t))
                             (with-temp-buffer
                               (setq status (+test-keyring--run (split-string-and-unquote line)))))
                           status))))))
         ,@body))))

;; ====== LOADING ======

(ert-deftest keyring/nothing-loaded-with-the-config ()
  "auth-source and secrets.el load when a secret is first read or saved."
  (dolist (feature '(auth-source secrets))
    (should-not (and (memq feature +test-keyring--features)
                     (not (memq feature +test-keyring--features-before))))))

;; ====== MACOS ======

(ert-deftest keyring/macos-saved-and-read-back ()
  (+test-keyring-macos
    (should (+my/keyring-save :host "db.example.com" :user "alice" :port 5432 :secret "s3cret"))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5432) "s3cret"))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port "5432") "s3cret"))
    (should-not (+my/keyring-get :host "db.example.com" :user "bob" :port 5432))))

(ert-deftest keyring/macos-secret-only-on-stdin ()
  "The secret goes to `security -i' on its stdin, never in an argument."
  (+test-keyring-macos
    (+my/keyring-save :host "slack.com" :user "me@example.com" :secret "xoxc-1234 \"quoted\" back\\slash")
    (should (equal (car (last +test-keyring--argv)) '("-i")))
    (dolist (args +test-keyring--argv)
      (should-not (seq-find (lambda (arg) (string-search "xoxc-1234" arg)) args)))
    (should (string-search "add-internet-password" (car +test-keyring--stdin)))
    (should (equal (+my/keyring-get :host "slack.com" :user "me@example.com")
                   "xoxc-1234 \"quoted\" back\\slash"))))

(ert-deftest keyring/macos-any-character ()
  "Backslashes, quotes and letters not ASCII come back as they went in
(`security -g' octal-escapes some: auth-source decodes them)."
  (+test-keyring-macos
    (dolist (secret '("quo\"te" "back\\slash" "héllo wörld" "%2F+=/xoxd-a;b$c"))
      (+my/keyring-save :host "example.com" :user "me" :secret secret)
      (should (equal (+my/keyring-get :host "example.com" :user "me") secret)))))

(ert-deftest keyring/macos-replaces ()
  (+test-keyring-macos
    (+my/keyring-save :host "slack.com" :user "me" :secret "old")
    (+my/keyring-save :host "slack.com" :user "me" :secret "new")
    (should (equal (+my/keyring-get :host "slack.com" :user "me") "new"))
    (should (= (length +test-keyring--items) 1))))

(ert-deftest keyring/macos-save-checked ()
  "`security' says nothing when a save goes wrong: read back, a user error."
  (+test-keyring-macos
    (cl-letf (((symbol-function '+test-keyring--run)
               (let ((run (symbol-function '+test-keyring--run)))
                 (lambda (args) (if (equal (car args) "add-internet-password") 0 (funcall run args))))))
      (should-error (+my/keyring-save :host "slack.com" :user "me" :secret "lost") :type 'user-error))))

(ert-deftest keyring/macos-forget ()
  (+test-keyring-macos
    (+my/keyring-save :host "slack.com" :user "me" :secret "token")
    (should (+my/keyring-delete :host "slack.com" :user "me"))
    (should-not (+my/keyring-get :host "slack.com" :user "me"))
    (should-not (+my/keyring-delete :host "slack.com" :user "me"))))

(ert-deftest keyring/macos-no-line-break ()
  "A line break (or another control character) in the secret, the host or
the user: refused, `security' never run (its -i reads a command a line: the
rest would run as commands of its own), the secret not in the message."
  (+test-keyring-macos
    (dolist (args '(("slack.com" "me" "xoxc-1\n")
                    ("slack.com" "me" "x\"\ndelete-keychain login.keychain\n")
                    ("slack.com" "me" "tab\there")
                    ("slack.com\nlist-keychains" "me" "zz9")
                    ("slack.com" "me\r" "zz9")))
      (let ((err (should-error (+my/keyring-save :host (nth 0 args) :user (nth 1 args)
                                                 :secret (nth 2 args))
                               :type 'user-error)))
        (should-not (string-search (nth 2 args) (cadr err)))))
    (should-not +test-keyring--argv)
    (should-not +test-keyring--items)))

(ert-deftest keyring/macos-label ()
  "The item's label: USER@HOST, :PORT after it when there's one."
  (+test-keyring-macos
    (+my/keyring-save :host "db.example.com" :user "alice" :port 5432 :secret "pw")
    (should (string-search "-l \"alice@db.example.com:5432\"" (car +test-keyring--stdin)))
    (+my/keyring-save :host "acme.slack.com" :user "token" :secret "xoxc-1")
    (should (string-search "-l \"token@acme.slack.com\"" (car +test-keyring--stdin)))))

(ert-deftest keyring/needs-host-and-user ()
  "Every secret has a host and a user: an error without either, nothing
run."
  (+test-keyring-macos
    (should-error (+my/keyring-save :user "me" :secret "x"))
    (should-error (+my/keyring-save :host "slack.com" :secret "x"))
    (should-error (+my/keyring-get :host "slack.com"))
    (should-error (+my/keyring-get :host "" :user "me"))
    (should-error (+my/keyring-delete :user "me"))
    (should-not +test-keyring--argv)))

(ert-deftest keyring/nothing-to-save ()
  (+test-keyring-macos
    (should-error (+my/keyring-save :host "slack.com" :user "me" :secret "") :type 'user-error)
    (should-error (+my/keyring-save :host "slack.com" :user "me" :secret nil) :type 'user-error)))

(ert-deftest keyring/never-reads-authinfo ()
  "A plain ~/.authinfo listing the same host and user isn't read."
  (let* ((authinfo (+test-file "authinfo" "machine slack.com login me password plain-text\n"))
         (auth-sources (list authinfo)))
    (+test-keyring-macos
      (should-not (+my/keyring-get :host "slack.com" :user "me"))
      (+my/keyring-save :host "slack.com" :user "me" :secret "from-keychain")
      (should (equal (+my/keyring-get :host "slack.com" :user "me") "from-keychain")))
    (should (equal auth-sources (list authinfo)))))

(ert-deftest keyring/a-real-program-gets-it-on-stdin ()
  "A real stand-in program for `security': the secret in what it read on
stdin, not in its arguments."
  (let* ((dir (make-temp-file (+test-tmp-file "keyring-") t))
         (argv (expand-file-name "argv" dir))
         (stdin (expand-file-name "stdin" dir))
         (program (+test-file "keyring-security"
                              (format "#!/bin/sh\nprintf '%%s\\n' \"$@\" > %s\ncat > %s\n" argv stdin))))
    (set-file-modes program #o755)
    (let ((+my/keyring-security-program program))
      (+my/keyring--security "add-internet-password -s \"h\" -a \"u\" -w \"top-secret\"\n"))
    (should (equal (with-temp-buffer (insert-file-contents argv) (buffer-string)) "-i\n"))
    (should (string-search "top-secret" (with-temp-buffer (insert-file-contents stdin) (buffer-string))))))

;; ====== LINUX ======

(defmacro +test-keyring-linux (&rest body)
  "BODY as on Linux, the Secret Service's functions recorded in `calls';
`items' its items, (PATH LABEL PASSWORD ATTRIBUTES), the latest first, each
with a path of its own. Labels needn't be unique: by one, the oldest item
with it, as GNOME Keyring answers. `collections': the aliases there are
collections for (default: \"default\"). auth-source is never used."
  (declare (indent 0))
  `(+test-on-linux
     (require 'secrets)
     (let ((calls nil)
           (items nil)
           (paths 0)
           (collections '("default")))
       (cl-letf* ((by-path-or-label
                   (lambda (item)
                     (or (assoc item items)
                         (car (last (seq-filter (lambda (it) (equal (nth 1 it) item)) items))))))
                  ((symbol-value 'secrets-enabled) t)
                  ((symbol-function 'secrets-collection-path)
                   (lambda (collection)
                     (and (member collection collections) "/collection/login")))
                  ((symbol-function 'secrets-create-item)
                   (lambda (collection item password &rest attributes)
                     (push (list 'create collection item attributes) calls)
                     (push (list (format "/item/%d" (cl-incf paths)) item password attributes) items)))
                  ((symbol-function 'secrets-search-item-paths)
                   (lambda (collection &rest attributes)
                     (push (list 'search collection attributes) calls)
                     (cl-loop for (path _ _ found) in items
                              when (cl-loop for (key value) on attributes by #'cddr
                                            always (equal (plist-get found key) value))
                              collect path)))
                  ((symbol-function 'secrets-get-secret)
                   (lambda (collection item)
                     (push (list 'read collection item) calls)
                     (nth 2 (funcall by-path-or-label item))))
                  ((symbol-function 'secrets-delete-item)
                   (lambda (collection item)
                     (push (list 'delete collection item) calls)
                     (setq items (delq (funcall by-path-or-label item) items))))
                  ((symbol-function 'auth-source-search)
                   (lambda (&rest _) (error "auth-source used on Linux"))))
         ,@body))))

(ert-deftest keyring/linux-secret-service ()
  "Saved in the default collection (its alias: GNOME's Login, KWallet's
kdewallet) with host, user and port; read from it, by path; the old one
replaced."
  (+test-keyring-linux
    (should (+my/keyring-save :host "db.example.com" :user "alice" :port 5432 :secret "pw"))
    (should (member '(create "default" "alice@db.example.com:5432" (:host "db.example.com" :user "alice" :port "5432"))
                    calls))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5432) "pw"))
    (should (equal (assq 'read calls) '(read "default" "/item/1")))
    (+my/keyring-save :host "db.example.com" :user "alice" :port 5432 :secret "pw2")
    (should (= (length items) 1))
    (should (+my/keyring-delete :host "db.example.com" :user "alice" :port 5432))
    (should-not items)
    (should-not (seq-find (lambda (call) (not (equal (cadr call) "default"))) calls))))

(ert-deftest keyring/linux-another-port-kept ()
  "Two ports for the same user and host, the same label: each saved, read,
replaced and forgotten alone (by path, not label)."
  (+test-keyring-linux
    (should (+my/keyring-save :host "db.example.com" :user "alice" :port 5432 :secret "pw-5432"))
    (should (+my/keyring-save :host "db.example.com" :user "alice" :port 5433 :secret "pw-5433"))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5433) "pw-5433"))
    (should (+my/keyring-save :host "db.example.com" :user "alice" :port 5433 :secret "pw-5433b"))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5432) "pw-5432"))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5433) "pw-5433b"))
    (should (= (length items) 2))
    (should (+my/keyring-delete :host "db.example.com" :user "alice" :port 5433))
    (should (equal (+my/keyring-get :host "db.example.com" :user "alice" :port 5432) "pw-5432"))
    (should-not (+my/keyring-get :host "db.example.com" :user "alice" :port 5433))))

(ert-deftest keyring/linux-another-apps-item-same-label ()
  "Another app's item with the same label, made first: ours read, theirs
kept (a real GNOME Keyring returned theirs when read by label)."
  (+test-keyring-linux
    (push (list "/item/theirs" "me@other.com" "their-secret" '(:service "another-app")) items)
    (should (+my/keyring-save :host "other.com" :user "me" :secret "mine"))
    (should (equal (+my/keyring-get :host "other.com" :user "me") "mine"))
    (should (assoc "/item/theirs" items))))

(ert-deftest keyring/linux-no-default-collection ()
  "No default collection (KWallet before its first wallet): a user error
saying so, nothing created."
  (+test-keyring-linux
    (setq collections nil)
    (should (string-search "no default collection"
                           (cadr (should-error (+my/keyring-save :host "slack.com" :user "me" :secret "x")
                                               :type 'user-error))))
    (should-not items)))

(ert-deftest keyring/linux-no-line-break ()
  "A line break in the secret: refused on Linux too (the same secrets on
both), nothing created."
  (+test-keyring-linux
    (should-error (+my/keyring-save :host "slack.com" :user "me" :secret "xoxc-1\n") :type 'user-error)
    (should-not items)))

(ert-deftest keyring/linux-no-secret-service ()
  "No Secret Service (over SSH, a bare window manager): saving a user error,
reading nil."
  (+test-on-linux
    (require 'secrets)
    (cl-letf (((symbol-value 'secrets-enabled) nil))
      (should-error (+my/keyring-save :host "slack.com" :user "me" :secret "x") :type 'user-error)
      (should-not (+my/keyring-get :host "slack.com" :user "me")))))

;; ====== OTHER PACKAGES ======

(ert-deftest keyring/linux-in-auth-sources ()
  "Linux: the default collection in `auth-sources', after the files, once;
macOS: as Doom's :os macos leaves it (the Keychain in it already)."
  (let ((auth-sources (list "~/.authinfo" "~/.netrc")))
    (+test-on-linux
      (+my/keyring--add-to-auth-sources)
      (+my/keyring--add-to-auth-sources))
    (should (equal auth-sources '("~/.authinfo" "~/.netrc" "secrets:default"))))
  (let ((auth-sources (list "~/.authinfo" 'macos-keychain-internet)))
    (+test-on-macos (+my/keyring--add-to-auth-sources))
    (should (equal auth-sources '("~/.authinfo" macos-keychain-internet)))))

;; ====== ASKING FOR ONE ======

(defvar savehist-mode)

(defmacro +test-keyring-asking (paste &rest body)
  "BODY with `read-passwd' answering what PASTE does (a function, as the
prompt's input), the kill ring (\"old\"), the clipboard (CLIPBOARD, a
variable) and savehist (SAVED: how many times its file was written) stand-ins."
  (declare (indent 1))
  `(let ((kill-ring (list "old"))
         (kill-ring-yank-pointer nil)
         (interprogram-cut-function nil)
         (interprogram-paste-function nil)
         (savehist-mode t)
         (clipboard nil)
         (saved 0))
     (cl-letf (((symbol-function 'read-passwd) (lambda (&rest _) (funcall ,paste)))
               ((symbol-function 'gui-get-selection) (lambda (&rest _) clipboard))
               ((symbol-function 'gui-set-selection) (lambda (_type text) (setq clipboard text)))
               ((symbol-function 'savehist-save) (lambda (&rest _) (cl-incf saved))))
       ,@body)))

(ert-deftest keyring/read-secret-leaves-no-copy ()
  "Pasted at the prompt (the clipboard's text into the kill ring): out of
the kill ring, its saved history written again, the clipboard emptied."
  (+test-keyring-asking (lambda () (kill-new clipboard) clipboard)
    (setq clipboard "s3cret")
    (should (equal (+my/keyring-read-secret "Token: ") "s3cret"))
    (should (equal kill-ring '("old")))
    (should (eq kill-ring-yank-pointer kill-ring))
    (should (= saved 1))
    (should (equal clipboard ""))))

(ert-deftest keyring/read-secret-confirmed ()
  "CONFIRM: `read-passwd' asked for it twice (its own confirm)."
  (let (asked)
    (cl-letf (((symbol-function 'read-passwd) (lambda (prompt &optional confirm &rest _)
                                                (push (list prompt confirm) asked) "s3cret")))
      (should (equal (+my/keyring-read-secret "Password: " t) "s3cret"))
      (should (equal (+my/keyring-read-secret "Token: ") "s3cret")))
    (should (equal asked '(("Token: " nil) ("Password: " t))))))

(ert-deftest keyring/read-secret-quit-leaves-no-copy ()
  "Asking quit after a paste: what was pasted is out all the same."
  (+test-keyring-asking (lambda () (kill-new clipboard) (signal 'quit nil))
    (setq clipboard "half")
    (should-error (+my/keyring-read-secret "Token: ") :type 'quit)
    (should (equal kill-ring '("old")))
    (should (= saved 1))
    (should (equal clipboard ""))))

(ert-deftest keyring/read-secret-typed-leaves-the-rest ()
  "Typed, nothing pasted: the kill ring, its file and the clipboard as they
were."
  (+test-keyring-asking (lambda () "typed")
    (setq clipboard "something else")
    (should (equal (+my/keyring-read-secret "Token: ") "typed"))
    (should (equal kill-ring '("old")))
    (should (= saved 0))
    (should (equal clipboard "something else"))))

(ert-deftest keyring/read-secret-copied-in-emacs-before ()
  "The secret copied in Emacs before it was asked: out of the kill ring
too."
  (+test-keyring-asking (lambda () "s3cret")
    (push "s3cret" kill-ring)
    (should (equal (+my/keyring-read-secret "Token: ") "s3cret"))
    (should (equal kill-ring '("old")))
    (should (= saved 1))))
