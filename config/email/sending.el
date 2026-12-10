;;; $DOOMDIR/config/email/sending.el -*- lexical-binding: t; -*-
;; Mail sent through its account's Gmail; drafts opened for you; your agent's
;; sent once you approve. Loaded from config/email.el.

;; SENDING
;; `message-send-mail-function': the message's From finds its account (the
;; folder whose address it is), and lieer sends it from there, handed over
;; as Emacs hands mail to sendmail (gmi send takes sendmail's arguments).
(defun +my/email--from ()
  "The address the message being sent is from, or nil."
  (when-let* ((from (save-restriction
                      (message-narrow-to-headers)
                      (message-fetch-field "from"))))
    (cadr (mail-extract-address-components from))))

(defun +my/email-send ()
  "Send the message in this buffer through the Gmail of the account it's from."
  (let* ((from (+my/email--from))
         (account (and from (+my/email-account-for from))))
    (unless account
      (user-error "No account sends as %s: M-x +my/email-add-account"
                  (or from "this message's From")))
    (let ((sendmail-program (or (executable-find "gmi")
                                (user-error "lieer (gmi) isn't installed: scripts/tools.sh")))
          (message-sendmail-extra-arguments
           (list "send" "--quiet" "-C" (directory-file-name (plist-get account :dir))))
          ;; gmi takes the sender from the message itself.
          (message-sendmail-f-is-evil t))
      (message-send-mail-with-sendmail))))

;; DRAFTS
;; A message being written, made in Emacs but not shown, its text in:
;; (+my/email-draft TO SUBJECT BODY [FROM]), or a reply,
;; (+my/email-reply-draft QUERY BODY [ALL]), from the address it was sent
;; to. What your agents write mail with (emacsclient --eval): no question
;; asked, nothing waits for you, no window opened or focused; the agent shows
;; it to you on its canvas (see below). (+my/email-open-draft NAME) shows it,
;; in mail's pane when one shows mail (else where Emacs puts it): its canvas's
;; Edit in Emacs, for you to change it, or send it yourself (C-c C-c).
(defun +my/email--mail-window ()
  "A window showing mail (its first page, a search, a thread, a draft), or nil."
  (seq-find (lambda (window)
              (with-current-buffer (window-buffer window)
                (derived-mode-p 'notmuch-hello-mode 'notmuch-search-mode 'notmuch-tree-mode
                                'notmuch-show-mode 'notmuch-message-mode)))
            (window-list nil 'nomini)))

(defun +my/email--show-draft (buffer-or-name)
  "Show BUFFER-OR-NAME, a draft (made if it's a name): in mail's pane if one
shows mail, else as Emacs does."
  (let ((buffer (get-buffer-create buffer-or-name)))
    (if-let* ((window (+my/email--mail-window)))
        (progn (set-window-buffer window buffer)
               (select-window window))
      (pop-to-buffer buffer))))

(defun +my/email--make-draft (buffer-or-name)
  "BUFFER-OR-NAME, a draft (made if it's a name), not shown: notmuch's
switch function for a draft your agent writes."
  (get-buffer-create buffer-or-name))

(defun +my/email--insert-body (body)
  "BODY at the start of the draft's text, point after it. The draft stays
modified: closing it asks first."
  (message-goto-body)
  (insert (string-trim-right body) "\n\n"))

(defun +my/email-draft (to subject body &optional from)
  "A new message to TO about SUBJECT, BODY its text, from FROM (one of your
addresses; default: the primary one), made, not shown, not sent."
  (require 'notmuch)
  (notmuch-mua-mail to subject (and from (list (cons 'From from)))
                    nil #'+my/email--make-draft)
  (+my/email--insert-body body)
  (buffer-name))

(defun +my/email-reply-draft (query body &optional all)
  "A reply to the message QUERY finds (\"id:MESSAGE-ID\"), to all its
recipients if ALL, BODY its text above the quote, made, not shown, not sent."
  (require 'notmuch)
  (cl-letf (((symbol-function 'notmuch-mua-get-switch-function)
             (lambda () #'+my/email--make-draft)))
    (notmuch-mua-new-reply query nil all))
  (+my/email--insert-body body)
  (buffer-name))

;; YOUR AGENT SENDS, ONCE YOU APPROVE
;; Your agent writes a draft (`+my/email-draft', `+my/email-reply-draft'),
;; shows it to you as it shows you anything (its Agent UI canvas: a confirm
;; with the mail, its images beside it, an Edit in Emacs button; Telegram
;; while you're away), and sends it only once you approve that mail, in your
;; words or the confirm's answer (its instructions: the email skill):
;; (+my/email-agent-send NAME) sends the draft NAME as it is then (changed
;; by you or not) as C-c C-c does, no question asked;
;; (+my/email-agent-discard NAME), your cancel, closes it unsent. Their
;; names are none of the commands always asked
;; (config/agent-shell/permissions.el): nothing more to answer.
(defun +my/email--draft (name)
  "The draft NAME, a buffer: refused if there's none."
  (let ((buffer (get-buffer name)))
    (unless (and buffer (with-current-buffer buffer (derived-mode-p 'message-mode)))
      (user-error "Email: no draft %s" name))
    buffer))

(defun +my/email-open-draft (name)
  "Show the draft NAME, for you to change it (see DRAFTS): \"opened\"."
  (+my/email--show-draft (+my/email--draft name))
  "opened")

(defun +my/email-agent-send (name)
  "Send the draft NAME, your agent's, which you approved (see above): \"sent\"."
  (with-current-buffer (+my/email--draft name)
    (message-send-and-exit))
  "sent")

(defun +my/email-agent-discard (name)
  "Close the draft NAME, your agent's, unsent (you cancelled it; see above):
\"discarded\"."
  (let ((buffer (+my/email--draft name)))
    (with-current-buffer buffer
      (set-buffer-modified-p nil))
    (let ((kill-buffer-query-functions nil))
      (kill-buffer buffer)))
  "discarded")
