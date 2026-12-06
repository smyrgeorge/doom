;;; tests/unit/test-sync-script.el -*- lexical-binding: t; -*-
;; scripts/sync.sh: `doom sync' for this config, its arguments passed on,
;; DOOMDIR this folder unless set; doom sync's exit status; no Doom: says so.
;; Run on a copy of the scripts with a fake doom that notes what it's asked
;; and the DOOMDIR it got: no package is touched.

(require 'cl-lib)

(defun +test-sync-script--dir (&optional status)
  "A throwaway config folder (the scripts copied) and its fake doom, which
exits STATUS (default 0) and notes its arguments and DOOMDIR in calls.log:
its path."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "sync-script/config-") t)))
         (log (expand-file-name "calls.log" dir))
         (doom (expand-file-name "doom/bin/doom" dir)))
    (make-directory (expand-file-name "scripts" dir) t)
    (dolist (script '("sync.sh" "ui.sh"))
      (copy-file (expand-file-name (concat "scripts/" script) +test-root)
                 (expand-file-name (concat "scripts/" script) dir) t))
    (make-directory (file-name-directory doom) t)
    (with-temp-file doom
      (insert (format "#!/bin/sh\necho \"doom $* DOOMDIR=$DOOMDIR\" >> %s\nexit %d\n" log (or status 0))))
    (set-file-modes doom #o755)
    dir))

(defun +test-sync-script--run (dir env &rest args)
  "Run DIR's scripts/sync.sh with ARGS and ENV (\"NAME=VALUE\"s, before
the rest; DOOM_BIN the fake doom unless ENV names another): (STATUS . OUTPUT)."
  (with-temp-buffer
    (let* ((default-directory dir)
           (process-environment
            (append env
                    (list (concat "DOOM_BIN=" (expand-file-name "doom/bin/doom" dir)) "NO_COLOR=1")
                    (seq-remove (lambda (v) (string-prefix-p "DOOMDIR=" v)) process-environment)))
           (status (apply #'call-process "bash" nil t nil (expand-file-name "scripts/sync.sh" dir) args)))
      (cons status (buffer-string)))))

(defun +test-sync-script--calls (dir)
  "What the fake doom was asked, a line each."
  (let ((log (expand-file-name "calls.log" dir)))
    (and (file-exists-p log)
         (split-string (with-temp-buffer (insert-file-contents log) (buffer-string)) "\n" t))))

(ert-deftest sync-script/doom-sync-for-this-config ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
      (should (= status 0))
      (should (string-match-p "doom sync" output))
      (should (string-match-p "restart Emacs" output)))
    (should (equal (+test-sync-script--calls dir)
                   (list (concat "doom sync DOOMDIR=" (directory-file-name (file-truename dir))))))))

(ert-deftest sync-script/its-arguments-passed-on ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir nil "-u")
    (+test-sync-script--run dir nil "--rebuild" "-j" "4")
    (should (equal (mapcar (lambda (line) (car (split-string line " DOOMDIR=")))
                           (+test-sync-script--calls dir))
                   '("doom sync -u" "doom sync --rebuild -j 4")))))

(ert-deftest sync-script/doomdir-kept-when-set ()
  (let ((dir (+test-sync-script--dir)))
    (+test-sync-script--run dir '("DOOMDIR=/elsewhere/doom"))
    (should (equal (+test-sync-script--calls dir) '("doom sync DOOMDIR=/elsewhere/doom")))))

(ert-deftest sync-script/doom-sync-s-failure-its-status ()
  (let ((dir (+test-sync-script--dir 3)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil)))
      (should (= status 3))
      (should (string-match-p "doom sync failed (exit 3)" output)))))

(ert-deftest sync-script/no-doom ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir '("DOOM_BIN=/no/such/doom"))))
      (should (= status 1))
      (should (string-match-p "no doom at /no/such/doom" output)))
    (should-not (+test-sync-script--calls dir))))

(ert-deftest sync-script/help ()
  (let ((dir (+test-sync-script--dir)))
    (pcase-let ((`(,status . ,output) (+test-sync-script--run dir nil "--help")))
      (should (= status 0))
      (should (string-match-p "scripts/sync.sh -u" output)))
    (should-not (+test-sync-script--calls dir))))
