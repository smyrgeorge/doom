;;; tests/unit/test-telegram.el -*- lexical-binding: t; -*-
;; config/telegram.el: telega pinned in packages.el, nothing of it loaded with
;; the config; its files in Doom's data folder; M-x +my/telegram-doctor's
;; checks, on a stand-in telega-directory (a fake telega-server, the VERSION
;; scripts/telega.sh writes); telega started without its server says how to
;; get it.

(+test-load "config/telegram")

;; telega's variables, bound by the tests (`let': dynamic, as telega's own).
(defvar telega-directory)
(defvar telega-server-libs-prefix)
(defvar telega-use-docker)

(defvar +test-telegram--features features
  "The features loaded once config/telegram.el has, before any test ran.")

;; ====== HELPERS ======

(defun +test-telegram--package-form (name)
  "packages.el's (package! NAME ...) form, or nil."
  (with-temp-buffer
    (insert-file-contents (expand-file-name "packages.el" +test-root))
    (let (found)
      (condition-case nil
          (while (not found)
            (let ((form (read (current-buffer))))
              (when (and (eq (car-safe form) 'package!) (eq (cadr form) name))
                (setq found form))))
        (end-of-file))
      found)))

(defmacro +test-telegram--with-directory (spec &rest body)
  "BODY with telega-directory a new temp folder, filled as SPEC says: a plist
of :server (a fake telega-server, printing its -h), :library (TDLib's in
tdlib/lib/), :version (VERSION's text)."
  (declare (indent 1))
  `(let* ((telega-directory (file-name-as-directory (make-temp-file (+test-tmp-file "telega/dir-") t)))
          (telega-server-libs-prefix (expand-file-name "tdlib/" telega-directory))
          (spec (list ,@spec)))
     (when (plist-get spec :server)
       (let ((server (expand-file-name "telega-server" telega-directory)))
         (with-temp-file server
           (insert "#!/bin/sh\necho 'Version 1.2.2, with zlib'\necho 'usage: telega-server [-h]'\n"))
         (set-file-modes server #o755)))
     (when (plist-get spec :library)
       (let ((lib (expand-file-name "lib/libtdjson.dylib" telega-server-libs-prefix)))
         (make-directory (file-name-directory lib) t)
         (write-region "" nil lib nil 'silent)))
     (when (plist-get spec :version)
       (write-region (plist-get spec :version) nil (expand-file-name "VERSION" telega-directory) nil 'silent))
     ,@body))

(defun +test-telegram--check (what)
  "The doctor's check of WHAT: (STATE WHAT DETAIL)."
  (seq-find (lambda (check) (equal (nth 1 check) what)) (+my/telegram-doctor-checks)))

(defconst +test-telegram--pin (plist-get (cddr (+test-telegram--package-form 'telega)) :pin))

;; ====== THE PACKAGE ======

(ert-deftest telegram/pinned ()
  "telega is pinned to a commit: its TDLib (scripts/telega.sh) moves with it."
  (should (string-match-p "\\`[0-9a-f]\\{40\\}\\'" +test-telegram--pin))
  (should (equal (+my/telegram-pin) +test-telegram--pin)))

(ert-deftest telegram/installed ()
  "It's installed (doom sync), with what it needs, and its server's sources."
  (dolist (library '("telega" "visual-fill-column" "transient"))
    (should (locate-library library)))
  (should (file-exists-p (expand-file-name "server/telega-server.c"
                                           (file-name-directory (locate-library "telega"))))))

(ert-deftest telegram/nothing-loaded-with-the-config ()
  "Loading the config loads none of telega: its commands load it."
  (should-not (seq-filter (lambda (feature) (string-prefix-p "telega" (symbol-name feature)))
                          +test-telegram--features)))

;; ====== ITS FILES ======

(ert-deftest telegram/its-files-in-doom-s-data-folder ()
  "telega-directory in Doom's data folder, its server's TDLib under it."
  (should (equal telega-directory (expand-file-name "telega/" doom-data-dir)))
  (should (equal telega-server-libs-prefix (expand-file-name "telega/tdlib/" doom-data-dir))))

(ert-deftest telegram/its-folders-follow-the-directory ()
  "Set before telega loads, the folders telega derives from it follow:
its database, cache, temp files and log, none in ~/.telega."
  (require 'telega-customize)
  (dolist (dir (list telega-database-dir telega-cache-dir telega-temp-dir telega-server-logfile))
    (should (string-prefix-p (expand-file-name "telega/" doom-data-dir) (expand-file-name dir)))))

;; ====== THE DOCTOR ======

(ert-deftest telegram/doctor-all-there ()
  "Everything scripts/telega.sh puts there, at the pin: each check ok."
  (+test-telegram--with-directory
      (:server t :library t :version (format "tdlib 1.8.70 c8828d50\ntelega %s\n" +test-telegram--pin))
    (let ((process-environment process-environment))
      (should (eq (car (+test-telegram--check "telega.el")) 'ok))
      (should (equal (+test-telegram--check "TDLib")
                     (list 'ok "TDLib" (format "1.8.70 prebuilt, %s"
                                               (abbreviate-file-name
                                                (expand-file-name "lib/libtdjson.dylib" telega-server-libs-prefix))))))
      (should (equal (+test-telegram--check "telega-server")
                     '(ok "telega-server" "1.2.2, against TDLib 1.8.70")))
      (should (+my/telegram-ready-p))
      (should (equal (+my/telegram-built)
                     (list :tdlib "1.8.70" :tdlib-commit "c8828d50" :telega +test-telegram--pin))))))

(ert-deftest telegram/doctor-nothing-there ()
  "Before scripts/telega.sh: TDLib and telega-server missing, it named."
  (+test-telegram--with-directory ()
    (should (equal (+test-telegram--check "TDLib") '(missing "TDLib" "not installed: scripts/telega.sh")))
    (should (equal (+test-telegram--check "telega-server")
                   '(missing "telega-server" "not built: scripts/telega.sh")))
    (should-not (+my/telegram-ready-p))))

(ert-deftest telegram/doctor-built-for-another-pin ()
  "telega's pin moved since telega-server was built: missing, saying both."
  (+test-telegram--with-directory (:server t :library t :version "tdlib 1.8.66 abc\ntelega 0123456789abcdef0123\n")
    (should (equal (+test-telegram--check "telega-server")
                   (list 'missing "telega-server"
                         (format "built for telega 0123456789ab, pinned at %s: scripts/telega.sh"
                                 (substring +test-telegram--pin 0 12)))))))

(ert-deftest telegram/doctor-with-docker ()
  "With telega-use-docker: Docker checked, not TDLib nor telega-server."
  (+test-telegram--with-directory ()
    (let ((telega-use-docker "no-such-docker-here"))
      (should (equal (car (+test-telegram--check "Docker")) 'missing))
      (should-not (+test-telegram--check "TDLib"))
      (should-not (+test-telegram--check "telega-server")))
    (let ((telega-use-docker "sh"))
      (should (equal (car (+test-telegram--check "Docker")) 'ok)))))

(ert-deftest telegram/doctor-optional-tools ()
  "ffmpeg and dwebp missing: optional (telega starts), saying what's lost."
  (+test-telegram--with-directory (:server t :library t)
    (let ((exec-path nil))
      (should (equal (car (+test-telegram--check "ffmpeg")) 'optional))
      (should (equal (car (+test-telegram--check "dwebp")) 'optional)))))

(ert-deftest telegram/doctor-shows-them ()
  "M-x +my/telegram-doctor: a line each, then whether telega can start."
  (+test-telegram--with-directory ()
    (save-window-excursion
      (+my/telegram-doctor)
      (with-current-buffer "*Telegram doctor*"
        (should (string-search "✖ telega-server  not built: scripts/telega.sh" (buffer-string)))
        (should (string-search "telega won't start until" (buffer-string))))
      (kill-buffer "*Telegram doctor*"))))

;; ====== TELEGA WITHOUT ITS SERVER ======

(ert-deftest telegram/starting-without-its-server-says-how ()
  "telega's check before starting its server: none there, nor Docker, says
what to run instead of offering to compile it; there, telega's own goes on."
  (+test-telegram--with-directory ()
    (cl-letf (((symbol-function 'telega-server-build) (lambda (&rest _) (error "Asked to build"))))
      (require 'telega-server)
      (let ((err (should-error (telega-server--ensure-build) :type 'user-error)))
        (should (string-search "run scripts/telega.sh" (cadr err)))))))
