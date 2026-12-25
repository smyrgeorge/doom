;;; tests/unit/test-newline.el -*- lexical-binding: t; -*-
;; config/editor/newline.el: a newline a mode adds text after (a list in
;; agent-shell's prompt) gives no error with Doom's electric module, which
;; still continues comments. No agent: a buffer with agent-shell's keys, a
;; prompt and its list hook.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

;; As in Doom: its module's advice first, then this config's.
(+test-load-module :emacs 'electric)
(load (expand-file-name "lib/text.el" doom-core-dir) nil t)
(+test-load "config/emacs/childframe" "config/banner" "config/webkit" "config/excalidraw"
            "config/editor" "config/agent-shell")
(require 'agent-shell)

;; ====== HELPERS ======

(defvar +test-newline--after nil
  "How many times the hook function after electric-indent's ran.")

(defun +test-newline--prompt (input)
  "Type S-<return> after INPUT at an agent-shell prompt, in insert state;
return the input then. Every function of `post-self-insert-hook' must run."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "newline-prompt" "Claude> "))
    (use-local-map agent-shell-mode-map)
    (goto-char (point-max))
    (setq-local comint-last-prompt (cons (copy-marker (point-min)) (copy-marker (point))))
    (add-hook 'post-self-insert-hook #'agent-shell--continue-list-item nil t)
    (let* ((+test-newline--after 0)
           (last (lambda () (cl-incf +test-newline--after)))
           (start (point)))
      (insert input)
      (evil-local-mode 1)
      (evil-insert-state)
      (should electric-indent-mode)
      (add-hook 'post-self-insert-hook last 100)
      (unwind-protect
          (execute-kbd-macro (kbd "S-<return>"))
        (remove-hook 'post-self-insert-hook last))
      (should (= +test-newline--after 1))
      (buffer-substring-no-properties start (point-max)))))

;; ====== TESTS ======

(ert-deftest newline/prompt-list-item-continued ()
  "S-<return> after a list item starts the next, with no error."
  (should (equal (+test-newline--prompt "fafa:\n- fadfa") "fafa:\n- fadfa\n- "))
  (should (equal (+test-newline--prompt "- a") "- a\n- "))
  (should (equal (+test-newline--prompt "1. a") "1. a\n2. ")))

(ert-deftest newline/prompt-outside-a-list ()
  "S-<return> after a line that's no list item, and on an empty one."
  (should (equal (+test-newline--prompt "fafa:") "fafa:\n"))
  (should (equal (+test-newline--prompt "- a\n- ") "- a\n\n")))

(ert-deftest newline/comment-continued ()
  "RET in a comment continues it; in code, it indents."
  (+test-with-reset
    (switch-to-buffer (+test-buffer "newline.el" ";; one" #'emacs-lisp-mode))
    (goto-char (point-max))
    (evil-insert-state)
    (execute-kbd-macro (kbd "RET"))
    (should (equal (buffer-string) ";; one\n;; "))
    (erase-buffer)
    (insert "(progn")
    (execute-kbd-macro (kbd "RET"))
    (should (equal (buffer-string) "(progn\n  "))))
