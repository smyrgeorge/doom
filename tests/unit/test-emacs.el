;;; tests/unit/test-emacs.el -*- lexical-binding: t; -*-
;; config/emacs.el's garbage collection: it waits for 256 MB, idle (gcmh's low
;; threshold, 800 KB its own) or while you work (gcmh's high one, Doom's 64 MB). Its parts' tests: test-os.el,
;; test-libraries.el, test-profiling.el, test-compile.el, test-gc.el.

(defun +test-emacs--doom-gcmh ()
  "Doom's own gcmh setup (its `use-package! gcmh' in modules/doom/init.el:
64 MB while you work, once gcmh loads), as Doom has it before a config loads."
  (let ((file (seq-find #'file-exists-p
                        (mapcar (lambda (dir) (expand-file-name "doom/init.el" dir))
                                (list (expand-file-name "sources/doom+/modules" +test-doom-emacs-dir)
                                      (expand-file-name "modules" +test-doom-emacs-dir))))))
    (with-temp-buffer
      (insert-file-contents file)
      (let (form)
        (while (not (equal (seq-take (setq form (read (current-buffer))) 2)
                           '(use-package! gcmh))))
        (eval form t)))))

(+test-emacs--doom-gcmh)
(+test-load "config/emacs")

;; Set before gcmh loads (Doom loads it with the first buffer).
(defconst +test-emacs--gcmh-loaded-first (featurep 'gcmh))
(require 'gcmh)

(defun +test-emacs--config-forms ()
  "The top-level forms of config.el."
  (let (forms)
    (with-temp-buffer
      (insert-file-contents (expand-file-name "config.el" +test-root))
      (condition-case nil
          (while t (push (read (current-buffer)) forms))
        (end-of-file)))
    (nreverse forms)))

;; ====== GARBAGE COLLECTION ======

(ert-deftest emacs/idle-threshold-is-the-limit ()
  (should-not +test-emacs--gcmh-loaded-first)
  (should (= gcmh-low-cons-threshold (* 256 1024 1024))))

(ert-deftest emacs/gcmh-keeps-it ()
  "gcmh's own default (800 KB) doesn't replace it once gcmh loads."
  (should (= (eval (car (get 'gcmh-low-cons-threshold 'standard-value))) 800000))
  (should (= gcmh-low-cons-threshold (* 256 1024 1024))))

(ert-deftest emacs/idle-collection-leaves-the-limit ()
  "After collecting while idle, the next collection waits for the limit: a
lower one, under the gate, would come mid-work before a look found enough."
  (let ((gc-cons-threshold gc-cons-threshold)
        (+my/gc-idle-garbage 0))            ; collecting (config/emacs/gc.el)
    (cl-letf (((symbol-function 'garbage-collect) #'ignore))
      (gcmh-idle-garbage-collect))
    (should (= gc-cons-threshold (* 256 1024 1024)))))

(ert-deftest emacs/working-threshold-256mb ()
  "While commands run, 256 MB: Doom's 64 MB (its setup run first, as in Doom:
it turns gcmh on with the first buffer) replaced once gcmh loads; well above
the idle collection's gate (config/emacs/gc.el)."
  (should (memq #'gcmh-mode doom-first-buffer-hook))
  (should (= gcmh-high-cons-threshold (* 256 1024 1024)))
  (should (<= (* 2 +my/gc-idle-garbage) gcmh-high-cons-threshold)))

(defun +test-emacs--allocate (megabytes)
  "MEGABYTES of conses allocated and dropped, a thousand at a time (a
collection can come between two)."
  (dotimes (_ (/ (* megabytes 1024 1024) 16000))
    (make-list 1000 nil)))

(ert-deftest emacs/collected-at-pauses-not-mid-work ()
  "Short bursts of work, a pause after each: their garbage is collected at a
pause, once there's `+my/gc-idle-garbage' of it (config/emacs/gc.el), never
mid-work. At Doom's 64 MB, the gate's own, every collection came mid-work,
wherever 64 MB ran out, and none at a pause."
  (let ((gc-cons-threshold gc-cons-threshold)
        (gc-cons-percentage 0.1)              ; Doom's, once started
        (mid-work 0)
        (at-pauses 0))
    (garbage-collect)
    (dotimes (_ 8)                            ; 12 MB each: 72 at the 6th pause
      (gcmh-set-high-threshold)               ; a command starts
      (let ((before gcs-done))
        (+test-emacs--allocate 12)
        (cl-incf mid-work (- gcs-done before)))
      (let ((before gcs-done))
        (gcmh-idle-garbage-collect)           ; gcmh's timer, after the command
        (cl-incf at-pauses (- gcs-done before))))
    (should (= mid-work 0))
    (should (= at-pauses 1))))

(ert-deftest emacs/gcmh-mode-off-leaves-the-limit ()
  (let ((gc-cons-threshold gc-cons-threshold))
    (unwind-protect
        (progn (gcmh-mode 1)
               (should (= gc-cons-threshold gcmh-high-cons-threshold))
               (gcmh-mode -1)
               (should (= gc-cons-threshold (* 256 1024 1024))))
      (gcmh-mode -1))))

(ert-deftest emacs/config-el-loads-it-first ()
  "First of the config files, so it holds from the start; its parts for
Emacs's libraries (config/emacs/libraries.el, their autoloads) and what
differs between macOS and Linux (config/emacs/os.el) first of its own: the
other files use their functions."
  (let* ((forms (+test-emacs--config-forms))
         (loads (seq-filter (lambda (form) (eq (car-safe form) 'load!)) forms)))
    (should (equal (car loads) '(load! "config/emacs")))
    (should-not (member '(load! "config/os") loads))
    (with-temp-buffer
      (insert-file-contents (expand-file-name "config/emacs.el" +test-root))
      (should (re-search-forward "^(load! \"\\([^\"]+\\)\")" nil t))
      (should (equal (match-string 1) "emacs/libraries"))
      (should (re-search-forward "^(load! \"\\([^\"]+\\)\")" nil t))
      (should (equal (match-string 1) "emacs/os")))))
