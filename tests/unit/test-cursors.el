;;; tests/unit/test-cursors.el -*- lexical-binding: t; -*-
;; config/editor/cursors.el: a column of cursors, gz j j j.

(defvar doom-disabled-packages nil)     ; Doom's `use-package!' reads it

(+test-load "config/editor")

;; Doom's multiple-cursors module (evil-mc as it sets it up) and its gz j /
;; gz k (its +evil-bindings.el).
(+test-load-module :editor 'multiple-cursors)
(require 'evil-mc)
(evil-define-key* '(normal visual) 'global
  (kbd "gzj") #'evil-mc-make-cursor-move-next-line
  (kbd "gzk") #'evil-mc-make-cursor-move-prev-line)

;; ====== HELPERS ======

(defvar +test-cursors--said nil "The messages said, latest first.")

(defmacro +test-cursors (content &rest body)
  "BODY in a text buffer with CONTENT, in the selected window, in normal
state, point at its start; what's said in `+test-cursors--said'."
  (declare (indent 1))
  `(+test-with-reset
     (let ((buffer (+test-buffer "cursors" ,content #'text-mode))
           (+test-cursors--said nil))
       (unwind-protect
           (progn
             (switch-to-buffer buffer)
             (evil-local-mode 1)
             (evil-normal-state)
             (goto-char (point-min))
             (cl-letf (((symbol-function 'message)
                        (lambda (format &rest args)
                          (when format
                            (push (apply #'format-message format args) +test-cursors--said)))))
               ,@body))
         (with-current-buffer buffer
           (evil-mc-undo-all-cursors))
         (kill-buffer buffer)))))

(defun +test-cursors--keys (keys)
  "Type KEYS (`kbd' syntax), as the user would."
  (execute-kbd-macro (kbd keys)))

(defun +test-cursors--at (pos)
  "POS as (LINE . COLUMN)."
  (save-excursion
    (goto-char pos)
    (cons (line-number-at-pos) (current-column))))

(defun +test-cursors--where ()
  "(CURSORS POINT): the extra cursors' (LINE . COLUMN)s in order, point's."
  (list (sort (mapcar (lambda (cursor) (+test-cursors--at (evil-mc-get-cursor-start cursor)))
                      (and (evil-mc-has-cursors-p) evil-mc-cursor-list))
              (lambda (a b) (or (< (car a) (car b))
                                (and (= (car a) (car b)) (< (cdr a) (cdr b))))))
        (+test-cursors--at (point))))

(defconst +test-cursors--lines "abc\nabc\nabc\nabc\nabc\n")

;; ====== KEYS ======

(ert-deftest cursors/gz-j-j-is-a-column-of-three ()
  "gz j: a cursor on the line, point on the next; j again: one more. Said."
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "gzj")
    (should (equal (+test-cursors--where) '(((1 . 0)) (2 . 0))))
    (should (equal (car +test-cursors--said) "2 cursors (j / k again)"))
    (+test-cursors--keys "j")
    (should (equal (+test-cursors--where) '(((1 . 0) (2 . 0)) (3 . 0))))
    (should (equal (car +test-cursors--said) "3 cursors (j / k again)"))))

(ert-deftest cursors/gz-k-k-goes-up ()
  (+test-cursors +test-cursors--lines
    (forward-line 3)
    (+test-cursors--keys "gzkk")
    (should (equal (+test-cursors--where) '(((3 . 0) (4 . 0)) (2 . 0))))))

(ert-deftest cursors/arrows-too ()
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "gzj <down> <down>")
    (should (equal (+test-cursors--where) '(((1 . 0) (2 . 0) (3 . 0)) (4 . 0))))
    (+test-cursors--keys "<up>")
    (should (equal (+test-cursors--where) '(((1 . 0) (2 . 0)) (3 . 0))))))

(ert-deftest cursors/back-takes-the-last-one-away ()
  "k after gz j j: the last cursor goes, point on its line; k again: none
left, evil-mc off (as Doom's last cursor removed)."
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "gzjjk")
    (should (equal (+test-cursors--where) '(((1 . 0)) (2 . 0))))
    (+test-cursors--keys "k")
    (should (equal (+test-cursors--where) '(nil (1 . 0))))
    (should-not evil-mc-mode)
    (should (equal (car +test-cursors--said) "1 cursor (j / k again)"))))

(ert-deftest cursors/past-the-start-it-grows-the-other-way ()
  (+test-cursors +test-cursors--lines
    (forward-line 2)
    (+test-cursors--keys "gzjkk")
    (should (equal (+test-cursors--where) '(((3 . 0)) (2 . 0))))))

(ert-deftest cursors/a-count ()
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "2gzj")
    (should (equal (+test-cursors--where) '(((1 . 0) (2 . 0)) (3 . 0))))))

(ert-deftest cursors/the-column-is-kept ()
  "Shorter lines get their cursor at their end (on the last character, in
normal state), the lines after them the column again."
  (+test-cursors "abcdef\nab\n\nabcdef\n"
    (move-to-column 4)
    (+test-cursors--keys "gzjjj")
    (should (equal (+test-cursors--where) '(((1 . 4) (2 . 1) (3 . 0)) (4 . 4))))))

(ert-deftest cursors/any-other-key-ends-it-at-every-cursor ()
  "After the column, another key runs as usual, at each cursor; j then moves
them all, adding none."
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "gzjlj")
    (should (equal (+test-cursors--where) '(((2 . 1)) (3 . 1))))))

(ert-deftest cursors/then-edit-them-all ()
  "gz j j, then I: the three lines edited at once."
  (+test-cursors +test-cursors--lines
    (+test-cursors--keys "g z j j I - SPC <escape>")
    (should (equal (buffer-string) "- abc\n- abc\n- abc\nabc\nabc\n"))))

(ert-deftest cursors/no-line-there ()
  "On the last line (the empty one after its newline isn't one), gz j says
so and makes no cursor; on the first, gz k."
  (+test-cursors +test-cursors--lines
    (forward-line 4)
    (should-error (+my/cursors-column-down 1) :type 'user-error)
    (should (equal (+test-cursors--where) '(nil (5 . 0))))
    (goto-char (point-min))
    (should-error (+my/cursors-column-up 1) :type 'user-error)
    (should (equal (+test-cursors--where) '(nil (1 . 0))))))
