;;; tests/unit/test-agent-shell-submit.el -*- lexical-binding: t; -*-
;; An agent-shell submit doesn't build the session's history, which
;; agent-shell never reads: building it froze Emacs for a second at each
;; Enter in a 2 MB session (doom-djc.63). agent-shell sees to it itself
;; (its shells' :omit-history), nothing of this config's: a later agent-shell
;; that builds it again fails here.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

(+test-load "config/agent-shell")
(require 'agent-shell)

(ert-deftest agent-shell-submit/no-history-built ()
  "shell-maker's own submit, with the config agent-shell makes (only its
executor, and what's written in the buffer, stood in for): no history
extracted for it; the executor asking for the history gets it whole."
  (let* ((history '(("hello" . "Hi") ("bye" . "Bye")))
         (extracted 0)
         (at-executor nil)
         (shell nil)
         (got nil)
         (config (agent-shell--make-shell-maker-config :prompt "Agent> " :prompt-regexp "^Agent> "))
         ;; Innermost, under any advice of this config's.
         (stand-in (lambda (&rest _) (cl-incf extracted) history)))
    (setf (shell-maker-config-execute-command config)
          (lambda (_command attributes)
            (setq at-executor extracted
                  shell attributes
                  got (shell-maker--extract-history "^Agent> "))))
    (advice-add 'shell-maker--extract-history :override stand-in '((depth . 100)))
    (unwind-protect
        (with-temp-buffer
          (setq major-mode 'agent-shell-mode)
          (setq-local shell-maker--config config)
          (cl-letf (((symbol-function 'shell-maker-insert-end-of-prompt-marker) #'ignore)
                    ((symbol-function 'shell-maker--write-partial-reply) #'ignore)
                    ((symbol-function 'shell-maker-buffer) (lambda (_) (current-buffer))))
            (shell-maker--eval-input-on-buffer-v2 :input "hi" :config config))
          ;; The executor ran, with shell-maker's attributes.
          (should (eq (alist-get :buffer shell) (current-buffer))))
      (advice-remove 'shell-maker--extract-history stand-in))
    (should (equal at-executor 0))
    (should-not (alist-get :history shell))
    (should (equal got history))
    (should (= extracted 1))))
