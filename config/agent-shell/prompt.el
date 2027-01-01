;;; $DOOMDIR/config/agent-shell/prompt.el -*- lexical-binding: t; -*-
;; Typing in a session's prompt, and text put there. Loaded from
;; config/agent-shell.el.

;; NO SNIPPETS IN THE PROMPT
;; Typing stalled in a long session: each pause (corfu's completion, 0.4 s)
;; asked yasnippet for a snippet's key before point (`yasnippet-capf', which
;; Doom adds where yasnippet is on), a search that took a third of the time in
;; a session of 1.2 MB (thing-at-point-looking-at). Snippets have no place in
;; a prompt: yasnippet stays off in agent-shell's buffers, its completion with
;; it; agent-shell's own (/ commands, @ files) stays.
;;
;; The rule alone misses a session opened before yasnippet loads (Doom loads
;; it lazily): Doom's own setup, which runs first, turns yasnippet on in every
;; buffer already open, the session's too, before the rule is there. So as
;; yasnippet loads, it's turned off again in the sessions already open. And
;; Doom adds `yasnippet-capf' as yasnippet turns off too (on
;; `yas-minor-mode-hook', run both ways): it's taken out again where yasnippet
;; is off.
(defun +my/agent-shell-no-snippets-p ()
  "Non-nil in agent-shell's buffers: yasnippet stays off (see above)."
  (derived-mode-p 'agent-shell-mode))

(defun +my/agent-shell-no-snippet-capf-h ()
  "No `yasnippet-capf' in an agent-shell buffer where yasnippet is off."
  (when (and (+my/agent-shell-no-snippets-p)
             (not (bound-and-true-p yas-minor-mode)))
    (remove-hook 'completion-at-point-functions #'yasnippet-capf t)))

(defun +my/agent-shell-snippets-off ()
  "Yasnippet off in the agent-shell buffers already open (see above)."
  (dolist (buffer (buffer-list))
    (with-current-buffer buffer
      (when (+my/agent-shell-no-snippets-p)
        (when (bound-and-true-p yas-minor-mode)
          (yas-minor-mode -1))
        (+my/agent-shell-no-snippet-capf-h)))))

(after! yasnippet
  (add-hook 'yas-dont-activate-functions #'+my/agent-shell-no-snippets-p)
  ;; After Doom's, which adds it.
  (add-hook 'yas-minor-mode-hook #'+my/agent-shell-no-snippet-capf-h 90)
  (+my/agent-shell-snippets-off))

;; TEXT PUT IN AN EMPTY PROMPT
;; agent-shell puts text in the prompt, not sent, two lines below what's
;; there: an issue picked (SPC m i, C-c C-a on one), a Telegram message, a
;; query's results, a drawing, what an agent workspace hands an agent. Its
;; newlines go first even in an empty prompt. With the focus, they're the line
;; for your question about the text: agent-shell puts point there, above it,
;; so they stay. Without it (:no-focus), point isn't moved there and they'd
;; only be a blank line: in a prompt holding nothing but blanks, the text
;; takes their place.

(declare-function agent-shell--prompt-input-start "agent-shell-prompt")
(declare-function agent-shell--shell-buffer "agent-shell")

(defun +my/agent-shell-blank-prompt-start (shell)
  "Where SHELL's prompt input starts, if it holds nothing but blanks; else nil."
  (when (buffer-live-p shell)
    (with-current-buffer shell
      (when-let* ((start (and (fboundp 'agent-shell--prompt-input-start)
                              (agent-shell--prompt-input-start))))
        (and (string-blank-p (buffer-substring-no-properties start (point-max)))
             start)))))

(defun +my/agent-shell-insert-in-empty-prompt-a (fn &rest args)
  "`agent-shell--insert-to-shell-buffer' (FN) with ARGS; text not to be sent
put, without the focus, in a prompt holding nothing but blanks: in their
place, without the newlines before it (see above). What it returns, its
places moved too."
  (let* ((shell (or (plist-get args :shell-buffer)
                    (ignore-errors (agent-shell--shell-buffer :no-create t))))
         (blank (and (plist-get args :no-focus)
                     (not (plist-get args :submit))
                     (+my/agent-shell-blank-prompt-start shell)))
         (result (apply fn args))
         (inserted (alist-get :start result)))
    (if (and blank inserted (buffer-live-p shell)
             (with-current-buffer shell
               (and (<= blank inserted)
                    (equal (buffer-substring-no-properties inserted (min (point-max) (+ inserted 2)))
                           "\n\n"))))
        (let ((gone (- (+ inserted 2) blank)))
          (with-current-buffer shell
            (let ((inhibit-read-only t))
              (delete-region blank (+ inserted 2))))
          `((:buffer . ,shell) (:start . ,blank)
            (:end . ,(and (alist-get :end result) (- (alist-get :end result) gone)))))
      result)))

(advice-add 'agent-shell--insert-to-shell-buffer :around #'+my/agent-shell-insert-in-empty-prompt-a)
