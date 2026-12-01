;;; tests/unit/test-keychain.el -*- lexical-binding: t; -*-
;; config/emacs/keychain.el: secrets saved, read and forgotten in the
;; system's keychain, never a file. macOS: `security' is a stand-in (an
;; in-memory keychain answering its commands, as the real one prints), both
;; for the save (its -i command on stdin) and for auth-source's read; a real
;; stand-in program shows the secret goes on stdin, never in the arguments.
;; Linux: the Secret Service's functions recorded. ~/.authinfo is never read.

(defvar +test-keychain--features-before features
  "The features loaded before config/emacs.el (tests/helper.el's: auth-source
among them).")

(+test-load "config/emacs")

(defvar +test-keychain--features features
  "The features loaded once config/emacs.el has.")

;; ====== A STAND-IN KEYCHAIN (macOS) ======

(defvar +test-keychain--items nil
  "The stand-in Keychain: ((SERVER ACCOUNT PORT) . SECRET).")

(defvar +test-keychain--argv nil
  "The `security' command lines run, the latest first (lists of strings).")

(defvar +test-keychain--stdin nil
  "What `security -i' got on its stdin, the latest first.")

(defun +test-keychain--option (args option)
  "OPTION's value in ARGS (\"-s\" -> the server)."
  (cadr (member option args)))

(defun +test-keychain--find (args)
  "The item ARGS (-s -a [-P]) find, or nil."
  (let ((server (+test-keychain--option args "-s"))
        (account (+test-keychain--option args "-a"))
        (port (+test-keychain--option args "-P")))
    (seq-find (lambda (item)
                (pcase-let ((`(,s ,a ,p) (car item)))
                  (and (equal s server) (or (null account) (equal a account))
                       (or (null port) (equal p port)))))
              +test-keychain--items)))

(defun +test-keychain--password-line (secret)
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

(defun +test-keychain--run (args)
  "Run the stand-in `security' with ARGS in the current buffer: its exit status."
  (pcase (car args)
    ("add-internet-password"
     (let ((key (list (+test-keychain--option args "-s") (+test-keychain--option args "-a")
                      (+test-keychain--option args "-P"))))
       (setq +test-keychain--items (cons (cons key (+test-keychain--option args "-w"))
                                         (assoc-delete-all key +test-keychain--items)))
       0))
    ("find-internet-password"
     (let ((item (+test-keychain--find args)))
       (if (not item)
           (progn (insert "security: SecKeychainSearchCopyNext: The specified item could not be found in the keychain.\n")
                  44)
         (pcase-let ((`((,server ,account ,port) . ,secret) item))
           (insert "keychain: \"/Users/me/Library/Keychains/login.keychain-db\"\n"
                   "version: 512\nclass: \"inet\"\nattributes:\n"
                   (format "    \"acct\"<blob>=\"%s\"\n" account)
                   (format "    \"port\"<uint32>=0x%08X \n" (if port (string-to-number port) 0))
                   (format "    \"srvr\"<blob>=\"%s\"\n" server)
                   (+test-keychain--password-line secret)))
         0)))
    ("delete-internet-password"
     (let ((item (+test-keychain--find args)))
       (if item
           (progn (setq +test-keychain--items (delq item +test-keychain--items)) 0)
         44)))
    (_ 1)))

(defun +test-keychain--security-p (program)
  (member program (list "/usr/bin/security" +my/keychain-security-program)))

(defmacro +test-keychain-macos (&rest body)
  "BODY as on macOS, `security' the stand-in, the Keychain empty."
  (declare (indent 0))
  `(+test-on-macos
     (let ((+test-keychain--items nil)
           (+test-keychain--argv nil)
           (+test-keychain--stdin nil))
       (cl-letf* ((call-process (symbol-function 'call-process))
                  (call-process-region (symbol-function 'call-process-region))
                  ;; auth-source's read (its output into its buffer), the forget.
                  ((symbol-function 'call-process)
                   (lambda (program &optional infile destination display &rest args)
                     (if (not (+test-keychain--security-p program))
                         (apply call-process program infile destination display args)
                       (push args +test-keychain--argv)
                       (if (eq destination t)
                           (+test-keychain--run args)
                         (with-temp-buffer (+test-keychain--run args))))))
                  ((symbol-function 'call-process-region)
                   (lambda (start end program &optional delete destination display &rest args)
                     (if (not (+test-keychain--security-p program))
                         (apply call-process-region start end program delete destination display args)
                       (push args +test-keychain--argv)
                       (let ((stdin (buffer-substring-no-properties start end)))
                         (push stdin +test-keychain--stdin)
                         (when delete (delete-region start end))
                         ;; Each line a command, its words as security -i reads them.
                         (let ((status 0))
                           (dolist (line (split-string stdin "\n" t))
                             (with-temp-buffer
                               (setq status (+test-keychain--run (split-string-and-unquote line)))))
                           status))))))
         ,@body))))

;; ====== LOADING ======

(ert-deftest keychain/nothing-loaded-with-the-config ()
  "auth-source and secrets.el load when a secret is first read or saved."
  (dolist (feature '(auth-source secrets))
    (should-not (and (memq feature +test-keychain--features)
                     (not (memq feature +test-keychain--features-before))))))

;; ====== MACOS ======

(ert-deftest keychain/macos-saved-and-read-back ()
  (+test-keychain-macos
    (should (+my/keychain-save "db.example.com" "alice" "s3cret" 5432))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5432) "s3cret"))
    (should (equal (+my/keychain-read "db.example.com" "alice" "5432") "s3cret"))
    (should-not (+my/keychain-read "db.example.com" "bob" 5432))))

(ert-deftest keychain/macos-secret-only-on-stdin ()
  "The secret goes to `security -i' on its stdin, never in an argument."
  (+test-keychain-macos
    (+my/keychain-save "slack.com" "me@example.com" "xoxc-1234 \"quoted\" back\\slash")
    (should (equal (car (last +test-keychain--argv)) '("-i")))
    (dolist (args +test-keychain--argv)
      (should-not (seq-find (lambda (arg) (string-search "xoxc-1234" arg)) args)))
    (should (string-search "add-internet-password" (car +test-keychain--stdin)))
    (should (equal (+my/keychain-read "slack.com" "me@example.com")
                   "xoxc-1234 \"quoted\" back\\slash"))))

(ert-deftest keychain/macos-any-character ()
  "Backslashes, quotes and letters not ASCII come back as they went in
(`security -g' octal-escapes some: auth-source decodes them)."
  (+test-keychain-macos
    (dolist (secret '("quo\"te" "back\\slash" "héllo wörld" "%2F+=/xoxd-a;b$c"))
      (+my/keychain-save "example.com" "me" secret)
      (should (equal (+my/keychain-read "example.com" "me") secret)))))

(ert-deftest keychain/macos-replaces ()
  (+test-keychain-macos
    (+my/keychain-save "slack.com" "me" "old")
    (+my/keychain-save "slack.com" "me" "new")
    (should (equal (+my/keychain-read "slack.com" "me") "new"))
    (should (= (length +test-keychain--items) 1))))

(ert-deftest keychain/macos-save-checked ()
  "`security' says nothing when a save goes wrong: read back, a user error."
  (+test-keychain-macos
    (cl-letf (((symbol-function '+test-keychain--run)
               (let ((run (symbol-function '+test-keychain--run)))
                 (lambda (args) (if (equal (car args) "add-internet-password") 0 (funcall run args))))))
      (should-error (+my/keychain-save "slack.com" "me" "lost") :type 'user-error))))

(ert-deftest keychain/macos-forget ()
  (+test-keychain-macos
    (+my/keychain-save "slack.com" "me" "token")
    (should (+my/keychain-forget "slack.com" "me"))
    (should-not (+my/keychain-read "slack.com" "me"))
    (should-not (+my/keychain-forget "slack.com" "me"))))

(ert-deftest keychain/macos-no-line-break ()
  "A line break (or another control character) in the secret, the host or
the user: refused, `security' never run (its -i reads a command a line: the
rest would run as commands of its own), the secret not in the message."
  (+test-keychain-macos
    (dolist (args '(("slack.com" "me" "xoxc-1\n")
                    ("slack.com" "me" "x\"\ndelete-keychain login.keychain\n")
                    ("slack.com" "me" "tab\there")
                    ("slack.com\nlist-keychains" "me" "zz9")
                    ("slack.com" "me\r" "zz9")))
      (let ((err (should-error (apply #'+my/keychain-save args) :type 'user-error)))
        (should-not (string-search (nth 2 args) (cadr err)))))
    (should-not +test-keychain--argv)
    (should-not +test-keychain--items)))

(ert-deftest keychain/nothing-to-save ()
  (+test-keychain-macos
    (should-error (+my/keychain-save "slack.com" "me" "") :type 'user-error)
    (should-error (+my/keychain-save "slack.com" "me" nil) :type 'user-error)))

(ert-deftest keychain/never-reads-authinfo ()
  "A plain ~/.authinfo listing the same host and user isn't read."
  (let* ((authinfo (+test-file "authinfo" "machine slack.com login me password plain-text\n"))
         (auth-sources (list authinfo)))
    (+test-keychain-macos
      (should-not (+my/keychain-read "slack.com" "me"))
      (+my/keychain-save "slack.com" "me" "from-keychain")
      (should (equal (+my/keychain-read "slack.com" "me") "from-keychain")))
    (should (equal auth-sources (list authinfo)))))

(ert-deftest keychain/a-real-program-gets-it-on-stdin ()
  "A real stand-in program for `security': the secret in what it read on
stdin, not in its arguments."
  (let* ((dir (make-temp-file (+test-tmp-file "keychain-") t))
         (argv (expand-file-name "argv" dir))
         (stdin (expand-file-name "stdin" dir))
         (program (+test-file "keychain-security"
                              (format "#!/bin/sh\nprintf '%%s\\n' \"$@\" > %s\ncat > %s\n" argv stdin))))
    (set-file-modes program #o755)
    (let ((+my/keychain-security-program program))
      (+my/keychain--security "add-internet-password -s \"h\" -a \"u\" -w \"top-secret\"\n"))
    (should (equal (with-temp-buffer (insert-file-contents argv) (buffer-string)) "-i\n"))
    (should (string-search "top-secret" (with-temp-buffer (insert-file-contents stdin) (buffer-string))))))

;; ====== LINUX ======

(defmacro +test-keychain-linux (&rest body)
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

(ert-deftest keychain/linux-secret-service ()
  "Saved in the default collection (its alias: GNOME's Login, KWallet's
kdewallet) with host, user and port; read from it, by path; the old one
replaced."
  (+test-keychain-linux
    (should (+my/keychain-save "db.example.com" "alice" "pw" 5432))
    (should (member '(create "default" "alice@db.example.com" (:host "db.example.com" :user "alice" :port "5432"))
                    calls))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5432) "pw"))
    (should (equal (assq 'read calls) '(read "default" "/item/1")))
    (+my/keychain-save "db.example.com" "alice" "pw2" 5432)
    (should (= (length items) 1))
    (should (+my/keychain-forget "db.example.com" "alice" 5432))
    (should-not items)
    (should-not (seq-find (lambda (call) (not (equal (cadr call) "default"))) calls))))

(ert-deftest keychain/linux-another-port-kept ()
  "Two ports for the same user and host, the same label: each saved, read,
replaced and forgotten alone (by path, not label)."
  (+test-keychain-linux
    (should (+my/keychain-save "db.example.com" "alice" "pw-5432" 5432))
    (should (+my/keychain-save "db.example.com" "alice" "pw-5433" 5433))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5433) "pw-5433"))
    (should (+my/keychain-save "db.example.com" "alice" "pw-5433b" 5433))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5432) "pw-5432"))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5433) "pw-5433b"))
    (should (= (length items) 2))
    (should (+my/keychain-forget "db.example.com" "alice" 5433))
    (should (equal (+my/keychain-read "db.example.com" "alice" 5432) "pw-5432"))
    (should-not (+my/keychain-read "db.example.com" "alice" 5433))))

(ert-deftest keychain/linux-another-apps-item-same-label ()
  "Another app's item with the same label, made first: ours read, theirs
kept (a real GNOME Keyring returned theirs when read by label)."
  (+test-keychain-linux
    (push (list "/item/theirs" "me@other.com" "their-secret" '(:service "another-app")) items)
    (should (+my/keychain-save "other.com" "me" "mine"))
    (should (equal (+my/keychain-read "other.com" "me") "mine"))
    (should (assoc "/item/theirs" items))))

(ert-deftest keychain/linux-no-default-collection ()
  "No default collection (KWallet before its first wallet): a user error
saying so, nothing created."
  (+test-keychain-linux
    (setq collections nil)
    (should (string-search "no default collection"
                           (cadr (should-error (+my/keychain-save "slack.com" "me" "x")
                                               :type 'user-error))))
    (should-not items)))

(ert-deftest keychain/linux-no-line-break ()
  "A line break in the secret: refused on Linux too (the same secrets on
both), nothing created."
  (+test-keychain-linux
    (should-error (+my/keychain-save "slack.com" "me" "xoxc-1\n") :type 'user-error)
    (should-not items)))

(ert-deftest keychain/linux-no-secret-service ()
  "No Secret Service (over SSH, a bare window manager): saving a user error,
reading nil."
  (+test-on-linux
    (require 'secrets)
    (cl-letf (((symbol-value 'secrets-enabled) nil))
      (should-error (+my/keychain-save "slack.com" "me" "x") :type 'user-error)
      (should-not (+my/keychain-read "slack.com" "me")))))

;; ====== ASKING FOR ONE ======

(defvar savehist-mode)

(defmacro +test-keychain-asking (paste &rest body)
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

(ert-deftest keychain/read-secret-leaves-no-copy ()
  "Pasted at the prompt (the clipboard's text into the kill ring): out of
the kill ring, its saved history written again, the clipboard emptied."
  (+test-keychain-asking (lambda () (kill-new clipboard) clipboard)
    (setq clipboard "s3cret")
    (should (equal (+my/keychain-read-secret "Token: ") "s3cret"))
    (should (equal kill-ring '("old")))
    (should (eq kill-ring-yank-pointer kill-ring))
    (should (= saved 1))
    (should (equal clipboard ""))))

(ert-deftest keychain/read-secret-quit-leaves-no-copy ()
  "Asking quit after a paste: what was pasted is out all the same."
  (+test-keychain-asking (lambda () (kill-new clipboard) (signal 'quit nil))
    (setq clipboard "half")
    (should-error (+my/keychain-read-secret "Token: ") :type 'quit)
    (should (equal kill-ring '("old")))
    (should (= saved 1))
    (should (equal clipboard ""))))

(ert-deftest keychain/read-secret-typed-leaves-the-rest ()
  "Typed, nothing pasted: the kill ring, its file and the clipboard as they
were."
  (+test-keychain-asking (lambda () "typed")
    (setq clipboard "something else")
    (should (equal (+my/keychain-read-secret "Token: ") "typed"))
    (should (equal kill-ring '("old")))
    (should (= saved 0))
    (should (equal clipboard "something else"))))

(ert-deftest keychain/read-secret-copied-in-emacs-before ()
  "The secret copied in Emacs before it was asked: out of the kill ring
too."
  (+test-keychain-asking (lambda () "s3cret")
    (push "s3cret" kill-ring)
    (should (equal (+my/keychain-read-secret "Token: ") "s3cret"))
    (should (equal kill-ring '("old")))
    (should (= saved 1))))
