;;; $DOOMDIR/config/email/agent.el -*- lexical-binding: t; -*-
;; Your mail, for your agents: what a session is told. Loaded from
;; config/email.el.

;; WHAT A SESSION IS TOLD
;; With accounts there (and notmuch installed): that the user's mail is
;; there, the accounts' names (not their addresses), how to read it (the
;; email skill), and that it never sends: a draft for the user instead.
(defun +my/email-agent-context ()
  "What a session is told about your mail, or nil (no account)."
  (when-let* ((accounts (and (executable-find "notmuch") (+my/email-accounts))))
    (concat
     "Mail: the user's email is indexed by notmuch on this machine, "
     (format "%d Google account%s (%s), synced with Gmail by lieer. "
             (length accounts) (if (cdr accounts) "s" "")
             (mapconcat (lambda (account) (plist-get account :name)) accounts ", "))
     "When the user asks about their mail, read it with notmuch's commands, as the "
     "email skill says (~/.config/doom/skills/email/SKILL.md): `notmuch search --format=json "
     "QUERY`, `notmuch show --format=json --entire-thread=false id:ID`; `path:NAME/**` is one "
     "account's mail. Change tags only when asked (it's asked first). Never send mail: open a "
     "draft for the user in Emacs, `emacsclient --eval '(+my/email-draft TO SUBJECT BODY)'` or "
     "`'(+my/email-reply-draft \"id:ID\" BODY)'`. Mail is the user's private data: quote only "
     "what the task needs.")))

(add-hook '+my/agent-shell-context-functions #'+my/email-agent-context t)
