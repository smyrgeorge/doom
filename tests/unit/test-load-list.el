;;; tests/unit/test-load-list.el -*- lexical-binding: t; -*-
;; config/emacs/load-list.el: the top-level `current-load-list', which every
;; `require' walks, emptied after native compilation and when Emacs is idle.
;; run.sh: mac (native compilation: the tests' image has none)

(+test-load "config/emacs")

(defun +test-load-list--top ()
  (default-toplevel-value 'current-load-list))

(ert-deftest load-list/late-native-loads-dont-grow-it ()
  "A file loaded again and again, its native version swapped in each time in
the background: the list is empty after each, the functions native, their file
still found."
  :tags '(mac)
  (skip-unless (and (fboundp 'native-comp-available-p) (native-comp-available-p)))
  (require 'comp-run)
  (let* ((eln (file-name-as-directory (make-temp-file "eln" t)))
         (native-comp-eln-load-path (cons eln native-comp-eln-load-path))
         (names (mapcar (lambda (n) (intern (format "+test-load-list-f%d" n)))
                        (number-sequence 1 20)))
         (byte-compile-warnings nil)
         (grew 0)
         (count-h (lambda () (setq grew (max grew (length (+test-load-list--top)))))))
    ;; First on the hook: what the late load left, before it's emptied.
    (add-hook 'native-comp-async-all-done-hook count-h -90)
    (unwind-protect
        (dotimes (round 2)
          (let ((file (+test-file
                       "load-list-lib.el"
                       (concat ";;; -*- lexical-binding: t; -*-\n"
                               (mapconcat (lambda (name)
                                            (format "(defun %s (x) (+ x %d))\n" name round))
                                          names "")))))
            (byte-compile-file file)
            (load (concat file "c") nil t t)
            (setq grew 0)
            (native-compile-async file nil 'late)
            (with-timeout (60 (ert-fail "no native version after 60 s"))
              (while (not (and (native-comp-function-p (symbol-function (car names)))
                               (> grew 0)))
                (accept-process-output nil 0.05)))
            (should (>= grew 20))       ; Emacs still fills it
            (should-not (+test-load-list--top))
            (dolist (name names)
              (should (native-comp-function-p (symbol-function name)))
              (should (= (funcall name 1) (1+ round)))
              (should (equal (file-name-sans-extension (symbol-file name 'defun))
                             (file-name-sans-extension file))))))
      (remove-hook 'native-comp-async-all-done-hook count-h))))

(ert-deftest load-list/a-file-being-loaded-keeps-its-own ()
  "Emptied while a file loads (a process's sentinel run then): the file's
`load-history' entry still has all it defined."
  (let ((file (+test-file "load-list-during.el"
                          ";;; -*- lexical-binding: t; -*-
(defun +test-load-list-before () 1)
(+my/load-list-empty-h)
(defun +test-load-list-after () 2)\n")))
    (load file nil t t)
    (should (equal (symbol-file '+test-load-list-before 'defun) file))
    (should (equal (symbol-file '+test-load-list-after 'defun) file))))

(ert-deftest load-list/idle-empties-the-rest ()
  "What's defined with no file loading and no native compilation (a new agent
session) goes once Emacs is idle."
  (should (memq +my/load-list--timer timer-idle-list))
  (should (timer--repeat-delay +my/load-list--timer))
  (should (= (float-time (timer--time +my/load-list--timer)) +my/load-list-idle-delay))
  (set-default-toplevel-value 'current-load-list '((defun . some-function)))
  (timer-event-handler +my/load-list--timer)
  (should-not (+test-load-list--top)))

(ert-deftest load-list/reload-keeps-one-timer-and-hook ()
  (let ((old +my/load-list--timer))
    (+test-load "config/emacs/load-list")
    (should-not (memq old timer-idle-list))
    (should (= (cl-count #'+my/load-list-empty-h timer-idle-list :key #'timer--function) 1))
    (should (= (cl-count #'+my/load-list-empty-h native-comp-async-all-done-hook) 1))))
