;;; tests/unit/test-agent-shell-submit.el -*- lexical-binding: t; -*-
;; config/agent-shell/submit.el: an agent-shell submit doesn't build the
;; session's history, which agent-shell never reads (Enter froze Emacs ~1 s
;; in a 2 MB session: doom-djc.63); the history asked for otherwise (by the
;; executor, another shell-maker shell, M-x...) as it is.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(+test-load "config/agent-shell")
(require 'agent-shell)

(defvar +test-ass--extracted nil "The history extractions shell-maker made.")

(defconst +test-ass--history '(("hello" . "Hi") ("bye" . "Bye"))
  "The session's history, as the stand-in extracts it.")

(defmacro +test-ass--counting (&rest body)
  "BODY with shell-maker's history extraction stood in for (innermost,
under this config's advice): each call counted in `+test-ass--extracted',
its history `+test-ass--history'."
  (declare (indent 0))
  `(let ((+test-ass--extracted 0)
         (stand-in (lambda (&rest _) (cl-incf +test-ass--extracted) +test-ass--history)))
     (advice-add 'shell-maker--extract-history :override stand-in '((depth . 100)))
     (unwind-protect (progn ,@body)
       (advice-remove 'shell-maker--extract-history stand-in))))

(defun +test-ass--submit (mode)
  "A submit in a buffer of MODE, as `shell-maker--eval-input-on-buffer-v2'
does it (its own body stood in for): the history for :history, then the
executor asking for it itself. What each got."
  (with-temp-buffer
    (setq major-mode mode)
    (+my/agent-shell-submit-without-history-a
     (lambda (&rest _)
       (list :history (butlast (shell-maker--extract-history "^Agent> "))
             :executor (shell-maker--extract-history "^Agent> ")))
     :input "hi")))

(ert-deftest agent-shell-submit/advised ()
  (should (advice-member-p #'+my/agent-shell-submit-without-history-a 'shell-maker--eval-input-on-buffer-v2))
  (should (advice-member-p #'+my/agent-shell-history-skipped-a 'shell-maker--extract-history)))

(ert-deftest agent-shell-submit/no-history-built ()
  "An agent-shell submit: its :history not built (nil); the executor asking
for the history itself, after: built."
  (+test-ass--counting
    (let ((got (+test-ass--submit 'agent-shell-mode)))
      (should-not (plist-get got :history))
      (should (equal (plist-get got :executor) +test-ass--history))
      (should (= +test-ass--extracted 1)))))

(ert-deftest agent-shell-submit/other-shells-and-calls-as-they-are ()
  "Another shell-maker shell's submit (chatgpt-shell sends its history):
built, both times. Outside a submit (M-x, a transcript): built."
  (+test-ass--counting
    (let ((got (+test-ass--submit 'chatgpt-shell-mode)))
      (should (equal (plist-get got :history) '(("hello" . "Hi"))))
      (should (equal (plist-get got :executor) +test-ass--history))
      (should (= +test-ass--extracted 2))))
  (+test-ass--counting
    (with-temp-buffer
      (setq major-mode 'agent-shell-mode)
      (should (equal (shell-maker--extract-history "^Agent> ") +test-ass--history))
      (should (= +test-ass--extracted 1)))))

(ert-deftest agent-shell-submit/shell-maker-s-own-submit ()
  "shell-maker's own submit (its body, not stood in for; only its prompt
marker and output): an agent-shell session's executor gets no :history,
nothing extracted for it; another shell's gets it."
  (dolist (case '((agent-shell-mode nil 0) (chatgpt-shell-mode (("hello" . "Hi")) 1)))
    (ert-info ((format "%S" case))
      (+test-ass--counting
        (with-temp-buffer
          (setq major-mode (nth 0 case))
          (let* (shell
                 (config (make-shell-maker-config
                          :name "agent" :prompt "Agent> " :prompt-regexp "^Agent> "
                          :execute-command (lambda (_command attributes) (setq shell attributes)))))
            (setq-local shell-maker--config config)
            (cl-letf (((symbol-function 'shell-maker-insert-end-of-prompt-marker) #'ignore)
                      ((symbol-function 'shell-maker--write-partial-reply) #'ignore)
                      ((symbol-function 'shell-maker-buffer) (lambda (_) (current-buffer))))
              (shell-maker--eval-input-on-buffer-v2 :input "hi" :config config))
            (should (assq :buffer shell))
            ;; Its last exchange left out (shell-maker's butlast).
            (should (equal (alist-get :history shell) (nth 1 case)))
            (should (= +test-ass--extracted (nth 2 case)))))))))
