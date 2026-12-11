;;; $DOOMDIR/examples/email-thread.el -*- lexical-binding: t; -*-
;; Example: a thread in mail (config/email.el, docs/email.md). M-x
;; +my/example-email-thread opens examples/email.el's made-up mailbox (none
;; of your mail read), then a thread of it, as a click on its subject does:
;; Maya's design review, three messages on their cards, yours among them,
;; each reply's quoted original folded (See more from NAME), Maya's agenda
;; attached; the toolbar at its top. Try: RET on See more from..., Dark and
;; Browser in the toolbar, Reply, q back to the inbox. Closing mail's panel
;; (or SPC m q) ends it.

(declare-function notmuch-search-show-thread "notmuch" (&optional elide-toggle))

(load (expand-file-name "email" +my/examples-dir) nil t)

(defun +my/example-email-thread--name-a (fn thread-id &optional elide-toggle parent-buffer query-context buffer-name)
  "Around notmuch-show (FN, THREAD-ID ... BUFFER-NAME): its buffer named as
Doom's mail module names a thread's, *subject:SUBJECT*, its tab SUBJECT
\(config/email/look.el); Doom's own, where it's loaded, left as it is."
  (funcall fn thread-id elide-toggle parent-buffer query-context
           (if (and buffer-name (not (string-prefix-p "*subject:" buffer-name)))
               (format "*subject:%s*" (substring buffer-name 1 -1))
             buffer-name)))

(defun +my/example-email-thread ()
  "Example: a thread of a made-up mailbox (deleted once closed). See
examples/email-thread.el."
  (interactive)
  (let ((inbox (+my/example-email--open)))
    ;; Its threads come as notmuch finds them: the thread's line once
    ;; they're all there.
    (let ((end (+ (float-time) 10)))
      (while (and (not (+my/example-email--drawn-p inbox)) (< (float-time) end))
        (accept-process-output nil 0.05)))
    (with-current-buffer inbox
      (goto-char (point-min))
      (unless (search-forward "Design review moved to Thursday" nil t)
        (user-error "The example's thread isn't in its inbox"))
      (advice-add 'notmuch-show :around #'+my/example-email-thread--name-a)
      (unwind-protect
          (+my/example-email--untiled #'notmuch-search-show-thread)
        (advice-remove 'notmuch-show #'+my/example-email-thread--name-a)))
    (message "A thread: RET on See more from... unfolds a reply's original.")))

(defun +my/example-email-thread-ready ()
  "Non-nil once the example's thread is drawn."
  (seq-some (lambda (buffer)
              (with-current-buffer buffer
                (and (derived-mode-p 'notmuch-show-mode)
                     (string-search "See more from" (buffer-string)))))
            (buffer-list)))
