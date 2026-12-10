;;; $DOOMDIR/config/email/run.el -*- lexical-binding: t; -*-
;; lieer's runs (an account's sign-in and first download, the sync), each in
;; a buffer of its own. Loaded from config/email.el.

;; A RUN, IN ITS BUFFER
;; *email: NAME*: the command's output as it comes, lieer's progress bar
;; redrawn in place (a terminal's carriage returns), then whether it finished
;; or failed; q closes it. Shown as it starts, unless hidden (the sync: its
;; progress in mail's panel, config/email/progress.el, which reads the
;; output as it comes too). A plain process, not `compile' (Doom's sync used
;; it): that saved the project's modified files first, without asking, said
;; [Compiling] in every mode line, and looked for build errors in lieer's
;; output. One run at a time: two would both write to notmuch's database.
(declare-function comint-carriage-motion "comint" (start end))

(define-derived-mode +my/email-run-mode special-mode "Email run"
  "A run of lieer's (`+my/email-run'): its output, then how it ended.")

(defun +my/email--running ()
  "The buffer of the run going on, or nil."
  (seq-find (lambda (buffer)
              (and (string-prefix-p "*email: " (buffer-name buffer))
                   (process-live-p (get-buffer-process buffer))))
            (buffer-list)))

(defun +my/email--run-filter (process output)
  "OUTPUT of PROCESS at its buffer's end, carriage returns redrawing the line."
  (when (buffer-live-p (process-buffer process))
    (with-current-buffer (process-buffer process)
      (let ((inhibit-read-only t)
            (follow (= (point) (process-mark process))))
        (save-excursion
          (goto-char (process-mark process))
          (let ((start (point)))
            (insert output)
            (set-marker (process-mark process) (point))
            (comint-carriage-motion start (point))))
        (when follow
          (goto-char (process-mark process))))))
  (when-let* ((reader (process-get process '+my/email-output)))
    (with-demoted-errors "Email: reading a run's output: %S"
      (funcall reader output))))

(defun +my/email-run (name command &optional done output hidden)
  "Run COMMAND (/bin/sh's) in *email: NAME*, shown (not selected) unless
HIDDEN; OUTPUT, if given, called with its output as it comes; then DONE, if
given, called in that buffer with t if it finished, nil if it failed.
Refused while another run goes on. Its buffer."
  (when-let* ((running (+my/email--running)))
    (user-error "Email: %s is still running, wait for it" (string-remove-prefix "*email: " (string-trim-right (buffer-name running) "\\*"))))
  ;; Its carriage returns drawn by comint's (loaded now, not as Emacs starts).
  (require 'comint)
  (let ((buffer (get-buffer-create (format "*email: %s*" name))))
    (with-current-buffer buffer
      (let ((inhibit-read-only t))
        (erase-buffer))
      (+my/email-run-mode)
      (setq default-directory (+my/email-root))
      (let ((inhibit-read-only t))
        (insert (propertize (format "$ %s\n\n" command) 'face 'shadow))))
    (let ((process
           (make-process
            :name (format "email: %s" name)
            :buffer buffer
            ;; A terminal: lieer draws its progress bar only on one.
            :connection-type 'pty
            ;; POSIX sh, whatever your shell is (zsh's $status is read-only...).
            :command (list "/bin/sh" "-c" command)
            :filter #'+my/email--run-filter
            :sentinel (lambda (process _event)
                        (unless (process-live-p process)
                          (let ((ok (and (eq (process-status process) 'exit)
                                         (zerop (process-exit-status process)))))
                            (when (buffer-live-p buffer)
                              (with-current-buffer buffer
                                (let ((inhibit-read-only t))
                                  (goto-char (point-max))
                                  (unless (bolp) (insert "\n"))
                                  (insert "\n" (if ok
                                                   (propertize "Finished." 'face 'success)
                                                 (propertize (format "Failed (%s %d)."
                                                                     (process-status process)
                                                                     (process-exit-status process))
                                                             'face 'error))
                                          "\n"))
                                (when done (funcall done ok))))))))))
      ;; Read by the filter (no output's read before this returns).
      (process-put process '+my/email-output output))
    (unless hidden
      (display-buffer buffer))
    buffer))
