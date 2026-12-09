;;; tests/unit/test-gc.el -*- lexical-binding: t; -*-
;; config/emacs/gc.el: gcmh's collection when idle runs only once there's
;; garbage enough (`+my/gc-idle-garbage' bytes allocated since the last one).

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
