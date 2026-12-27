;;; tests/unit/test-gc.el -*- lexical-binding: t; -*-
;; config/emacs/gc.el: gcmh's collection when idle runs only once there's
;; garbage enough (`+my/gc-idle-garbage' bytes allocated since the last one),
;; looked for again while no command runs; its limit kept with a language server.

(+test-load "config/emacs")
(require 'gcmh)

(defmacro +test-gc--counting (counts &rest body)
  "BODY with `memory-use-counts' saying COUNTS (a variable, setq it to move)."
  (declare (indent 1))
  `(cl-letf (((symbol-function 'memory-use-counts) (lambda () ,counts)))
     ,@body))

(ert-deftest gc/sixty-four-megabytes ()
  (should (= +my/gc-idle-garbage (* 64 1024 1024))))

(ert-deftest gc/noted-after-each-collection ()
  (should (memq #'+my/gc-note-h post-gc-hook))
  (let ((+my/gc--counts nil))
    (garbage-collect)
    (should (= (length +my/gc--counts) 7))))

(ert-deftest gc/garbage-in-bytes ()
  "What was allocated since the last collection, each kind at its size."
  (let ((now (list 0 0 0 0 0 0 0)))
    (+test-gc--counting now
      (let ((+my/gc--counts nil))
        (should (= (+my/gc-garbage) most-positive-fixnum))   ; none noted yet
        (+my/gc-note-h)
        (should (= (+my/gc-garbage) 0))
        ;; conses floats vector-slots symbols string-bytes intervals strings
        (setq now (list 10 1 100 1 1000 2 3))
        (should (= (+my/gc-garbage)
                   (+ (* 16 10) (* 8 1) (* 8 100) (* 48 1) 1000 (* 56 2) (* 32 3))))))))

(ert-deftest gc/idle-collection-only-with-garbage-enough ()
  "gcmh's idle collection: skipped under `+my/gc-idle-garbage' (gcmh's high
limit kept), run from there."
  (should (advice-member-p #'+my/gc-idle-a 'gcmh-idle-garbage-collect))
  (let ((now (list 0 0 0 0 0 0 0))
        (collected 0)
        (gc-cons-threshold gcmh-high-cons-threshold)
        (+my/gc-idle-garbage 1600))
    (+test-gc--counting now
      (cl-letf (((symbol-function 'garbage-collect) (lambda () (cl-incf collected))))
        (let ((+my/gc--counts nil))
          (+my/gc-note-h)
          (setq now (list 99 0 0 0 0 0 0))                    ; 1584 bytes
          (gcmh-idle-garbage-collect)
          (should (= collected 0))
          (should (= gc-cons-threshold gcmh-high-cons-threshold))
          (setq now (list 100 0 0 0 0 0 0))                   ; 1600
          (gcmh-idle-garbage-collect)
          (should (= collected 1))
          (should (= gc-cons-threshold gcmh-low-cons-threshold)))))))

(ert-deftest gc/zero-collects-every-time ()
  (let ((now (list 0 0 0 0 0 0 0))
        (collected 0)
        (gc-cons-threshold gc-cons-threshold)
        (+my/gc-idle-garbage 0))
    (+test-gc--counting now
      (cl-letf (((symbol-function 'garbage-collect) (lambda () (cl-incf collected))))
        (let ((+my/gc--counts nil))
          (+my/gc-note-h)
          (gcmh-idle-garbage-collect)
          (should (= collected 1)))))))

;; ====== LOOKING AGAIN ======

(defmacro +test-gc--with-gcmh (&rest body)
  "BODY with gcmh on, everything as it was after."
  (declare (indent 0))
  `(let ((gc-cons-threshold gc-cons-threshold)
         (gcmh-last-gc-time gcmh-last-gc-time)
         (gcmh-idle-timer nil))
     (unwind-protect (progn (gcmh-mode 1) ,@body)
       (when (timerp gcmh-idle-timer) (cancel-timer gcmh-idle-timer))
       (gcmh-mode -1))))

(ert-deftest gc/a-timers-garbage-collected-with-no-command ()
  "One command, its look finding nothing, then a timer makes garbage: found by
a later look, and again after that collection. Far too little of it for Emacs
to collect by itself."
  (let ((+my/gc-idle-garbage (* 4 1024 1024))
        (+my/gc-idle-check 0.05)
        (gcmh-idle-delay 0.01))
    (+test-gc--with-gcmh
      (garbage-collect)
      (gcmh-register-idle-gc)
      (sleep-for 0.03)
      (dotimes (_ 2)
        (let ((before gcs-done))
          (run-with-timer 0 nil (lambda () (make-list 400000 nil)))   ; ~6 MB
          (with-timeout (5)
            (while (= gcs-done before) (sleep-for 0.02)))
          (should (> gcs-done before)))))))

(ert-deftest gc/one-look-at-a-time ()
  "A look asks for the next one in place of the last; a command's replaces it;
none once gcmh is off."
  (cl-flet ((looks () (seq-count (lambda (timer)
                                   (eq (timer--function timer) #'gcmh-idle-garbage-collect))
                                 timer-list)))
    (let ((+my/gc-idle-garbage most-positive-fixnum)
          (+my/gc--counts (memory-use-counts))
          (before (looks)))
      (+test-gc--with-gcmh
        (gcmh-idle-garbage-collect)
        (gcmh-idle-garbage-collect)
        (should (= (looks) (1+ before)))
        (gcmh-register-idle-gc)
        (should (= (looks) (1+ before))))
      (gcmh-idle-garbage-collect)
      (should (= (looks) before)))))

;; ====== WITH A LANGUAGE SERVER ======

(ert-deftest gc/limit-kept-with-a-language-server ()
  "Doom's `+lsp-optimization-mode' doubles gcmh's limit: put back, what it
reads of a process at once kept."
  (+test-load-module :tools 'lsp)
  (let ((read-max (default-value 'read-process-output-max)))
    (+test-gc--with-gcmh
      (unwind-protect
          (progn
            (+lsp-optimization-mode 1)
            (should (= gcmh-high-cons-threshold +my/gc-limit (* 256 1024 1024)))
            (should (= gc-cons-threshold +my/gc-limit))
            (should (= (default-value 'read-process-output-max) (* 1024 1024))))
        (+lsp-optimization-mode -1))
      (should (= gcmh-high-cons-threshold +my/gc-limit))
      (should (= (default-value 'read-process-output-max) read-max)))))
