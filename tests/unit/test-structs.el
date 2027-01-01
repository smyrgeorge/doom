;;; tests/unit/test-structs.el -*- lexical-binding: t; -*-
;; config/emacs/structs.el: a struct whose slots a file changed while Emacs
;; holds records of it (scripts/lib-reload.sh's and scripts/config-reload.sh's
;; question before they load). A slot added, removed, moved, a struct gone, one
;; including another that changed: named, with what changed. A default or a
;; docstring alone, a struct not loaded, none of its records: nothing. Its
;; records found in a hash table, a vector, another record, a closure, a
;; buffer's variable, a timer, a process, an overlay; taken as held when the
;; search takes too long.

(+test-load "config/emacs/structs")

(defvar +my/test-st-held nil "What the test holds.")

(defun +test-st--file (text)
  "A file of the test's holding TEXT."
  (let ((file (make-temp-file (+test-tmp-file "structs/") nil ".el")))
    (with-temp-file file (insert ";;; -*- lexical-binding: t; -*-\n(require 'cl-lib)\n" text "\n"))
    file))

(defun +test-st--changed (before after &optional hold)
  "What's said of a file holding BEFORE, loaded, HOLD then called for what
to hold, once it holds AFTER."
  (let ((file (+test-st--file before)))
    (load file nil t)
    (setq +my/test-st-held (and hold (funcall hold)))
    (with-temp-file file (insert after))
    (unwind-protect (+my/structs-changed (list file))
      (setq +my/test-st-held nil))))

(defconst +test-st--before "(cl-defstruct +test-st-a \"A.\" name (state 'on) buffer)")

(ert-deftest structs/what-changed ()
  "Each change of its slots said, while a record is held."
  (pcase-dolist (`(,after . ,said)
                 '(("(cl-defstruct +test-st-a \"A.\" name effort (state 'on) buffer)" . "+test-st-a: added effort")
                   ("(cl-defstruct (+test-st-a (:copier nil)) name buffer)" . "+test-st-a: removed state")
                   ("(cl-defstruct +test-st-a state name buffer)" . "+test-st-a: reordered, now state, name, buffer")
                   ("(cl-defstruct +test-st-a name status buffer)" . "+test-st-a: added status; removed state")
                   (";; nothing" . "+test-st-a: gone")
                   ("(cl-defstruct +test-st-a \"New.\" name (state 'off) (buffer nil :type t))" . "")
                   ("(cl-defstruct +test-st-a name (state 'on) buffer)\n(cl-defstruct +test-st-never x)" . "")))
    (should (equal (+test-st--changed +test-st--before after (lambda () (list (funcall 'make-+test-st-a))))
                   said))))

(ert-deftest structs/no-record-held ()
  "Its slots changed, none of its records held: nothing said."
  (should (equal (+test-st--changed +test-st--before "(cl-defstruct +test-st-a name)") "")))

(ert-deftest structs/one-including-another ()
  "A struct that includes one that changed: both, its record held; the
other's alone: that one."
  (let ((before "(cl-defstruct +test-st-p name)\n(cl-defstruct (+test-st-c (:include +test-st-p)) more)")
        (after "(cl-defstruct +test-st-p new name)\n(cl-defstruct (+test-st-c (:include +test-st-p)) more)"))
    (should (equal (+test-st--changed before after (lambda () (funcall 'make-+test-st-c)))
                   "+test-st-c: added new|+test-st-p: added new"))
    (should (equal (+test-st--changed before after (lambda () (funcall 'make-+test-st-p)))
                   "+test-st-p: added new"))))

(ert-deftest structs/where-a-record-is ()
  "A record found wherever Emacs holds it."
  (load (+test-st--file +test-st--before) nil t)
  (let* ((record (funcall 'make-+test-st-a))
         (found (lambda () (+my/structs--held '(+test-st-a) (+my/structs--roots) 60)))
         (buffer (generate-new-buffer " *structs*"))
         process timer)
    (should-not (funcall found))
    (unwind-protect
        (progn
          (dolist (held (list (let ((table (make-hash-table))) (puthash 1 (list record) table) table)
                              (vector 1 (cons 2 record))
                              (record 'other record)
                              (lambda () record)
                              (byte-compile (let ((kept record)) (lambda () kept)))))
            (setq +my/test-st-held held)
            (should (equal (funcall found) '(+test-st-a))))
          (setq +my/test-st-held nil)
          (should-not (funcall found))
          (with-current-buffer buffer (setq-local +test-st-local (list record)))
          (should (funcall found))
          (with-current-buffer buffer
            (kill-local-variable '+test-st-local)
            (insert "text")
            (overlay-put (make-overlay 1 3) 'of record))
          (should (funcall found))
          (with-current-buffer buffer (delete-all-overlays))
          (setq timer (run-at-time 1000 nil #'ignore record))
          (should (funcall found))
          (cancel-timer timer)
          (setq process (make-pipe-process :name "structs" :noquery t :sentinel (lambda (&rest _) record)))
          (should (funcall found))
          (delete-process process)
          (should-not (funcall found)))
      (setq +my/test-st-held nil)
      (when timer (cancel-timer timer))
      (when process (delete-process process))
      (kill-buffer buffer))))

(ert-deftest structs/too-long-to-tell ()
  "Not done in time: taken as held."
  (should (equal (+my/structs--held '(+test-st-a) (list (number-sequence 1 30000)) -1) '(+test-st-a)))
  (should-not (+my/structs--held '(+test-st-a) (list (number-sequence 1 30000)) 60)))
