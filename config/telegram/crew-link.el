;;; $DOOMDIR/config/telegram/crew-link.el -*- lexical-binding: t; -*-
;; A crew linked to a group in one tap (config/telegram.el, A CREW'S GROUP).
;; Loaded from config/telegram.el.
;;
;; M-x +my/telegram-crew-link (the crew of the project you're in; several
;; open, picked): a link, and its QR code, that has Telegram add the bot to
;; a group you pick, as its admin, Manage Topics and Pin Messages (its
;; board pinned: config/telegram/crew-board.el) already ticked: Telegram's
;; startgroup link, with a code (32 random characters, good for 10 minutes,
;; the latest link only). The same
;; link comes to your chat with the bot as a button, to tap on your phone.
;; Telegram then sends the bot /start CODE from you in that group: the code
;; says which crew, linked there at once (config/telegram/groups.el's own
;; link: its agents' topics made; the crew's group before, or the group's
;; crew before, unlinked). Its topics off, or the bot no admin with Manage
;; Topics (unticked in Telegram's dialog): said there, with Check again. A
;; basic group made a supergroup (turning its topics on does it: a new id):
;; followed, and checked again by itself. The group's name is yours: the
;; bot never changes it.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-project "agent-workspace-core")

(defvar +my/telegram-crew-link--waiting nil
  "The link waiting for its group: (:project :code :until :handle), or
nil.")

(defvar +my/telegram-crew-link--groups nil
  "The groups a link reached, waiting to be ready (topics on, the bot an
admin with Manage Topics): ((CHAT . LINK)...), LINK as
`+my/telegram-crew-link--waiting' was.")

(defconst +my/telegram-crew-link--buffer "*Telegram: link a crew*"
  "The buffer showing a link and its QR code.")

;; THE LINK
(defun +my/telegram-crew-link--read-project ()
  "The crew to link: the one of the project you're in, else the only one
open, else picked."
  (let* ((crews (or (and (featurep 'agent-workspace-core) (agent-workspace-crews))
                    (user-error "No crew is open: open one (SPC o w in its project), then link it")))
         (here (ignore-errors (agent-workspace-project)))
         (same (lambda (a b) (equal (file-name-as-directory (expand-file-name a))
                                    (file-name-as-directory (expand-file-name b))))))
    (or (and here (seq-find (lambda (project) (funcall same project here)) crews))
        (and (null (cdr crews)) (car crews))
        (let ((choices (mapcar (lambda (project)
                                 (cons (format "%s (%s)" (+my/telegram-crew-name project) (abbreviate-file-name project))
                                       project))
                               crews)))
          (cdr (assoc (completing-read "Link which crew to a Telegram group? " choices nil t) choices))))))

(defun +my/telegram-crew-link (project)
  "Link PROJECT's crew to a Telegram group in one tap (read: the crew of
the project you're in). A link, and its QR code: opened, Telegram asks
which group, then to confirm the bot as its admin; the crew is linked
there (see config/telegram.el, A CREW'S GROUP)."
  (interactive
   (progn (unless (+my/telegram-bot-paired-p)
            (user-error "Set the Telegram bot up first: M-x +my/telegram-bot-setup"))
          (list (+my/telegram-crew-link--read-project))))
  (unless (+my/telegram-bot-paired-p)
    (user-error "Set the Telegram bot up first: M-x +my/telegram-bot-setup"))
  (let* ((bot (plist-get (+my/telegram-bot-pairing) :bot))
         (crew (+my/telegram-crew-name project))
         (code (+my/telegram-bot--new-code))
         (link (format "https://t.me/%s?startgroup=%s&admin=manage_topics+pin_messages" bot code)))
    (when-let* ((handle (plist-get +my/telegram-crew-link--waiting :handle)))
      (+my/telegram-bot-answered handle "replaced by a new link"))
    (setq +my/telegram-crew-link--waiting
          (list :project project :code code :until (time-add nil (* 60 10))
                :handle (+my/telegram-bot-send
                         (format "Link %s to a group: press below, pick the group (its topics on), then confirm me as its admin. Good for 10 minutes."
                                 crew)
                         :buttons (list (list (list "Pick a group" :url link))))))
    (+my/telegram-crew-link--show bot crew link)))

(defun +my/telegram-crew-link--show (bot crew link)
  "LINK, adding BOT to a group for CREW, shown: its QR code, the steps."
  (let ((qr (+my/telegram-bot--qr link)))
    (with-current-buffer (get-buffer-create +my/telegram-crew-link--buffer)
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize (format "Link %s to a Telegram group\n\n" crew) 'face 'bold)
                "1. In Telegram, make a group for it (or take one of yours), and turn its\n"
                "   Topics on (its settings: Topics).\n"
                (format "2. %s, pick that group, then confirm @%s\n"
                        (if qr "Scan this with your phone, or open the link" "Open the link") bot)
                "   as its admin (Manage Topics and Pin Messages already ticked).\n\n")
        (cond ((stringp qr) (insert qr "\n"))
              (qr (insert "    ") (insert-image qr "[QR code]") (insert "\n\n")))
        (insert "    ")
        (insert-text-button link 'action (lambda (_) (browse-url link)) 'follow-link t
                            'help-echo "Open it in Telegram, then pick the group")
        (insert "\n\nIt's in your chat with the bot too. Good for 10 minutes.\n"))
      (special-mode)
      (goto-char (point-min))
      (pop-to-buffer (current-buffer)))))

(defun +my/telegram-crew-link-expected-p (chat)
  "Non-nil if the bot in group CHAT (its id) is a link's doing: a link
waits, or CHAT is a link's group not ready yet."
  (or (and +my/telegram-crew-link--waiting
           (not (time-less-p (plist-get +my/telegram-crew-link--waiting :until) nil)))
      (and (assoc chat +my/telegram-crew-link--groups) t)))

;; ITS GROUP
(defun +my/telegram-crew-link--start-h (message &optional _about)
  "Your MESSAGE in a group, /start CODE (what a link has Telegram send):
the crew the code is for, linked there once the group is ready; a code
spent, replaced or expired, said. Non-nil if it was one
\(`+my/telegram-bot-message-functions', before the others, and
`+my/telegram-bot-unlinked-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) "")))
        (chat (plist-get message :chat)))
    (when (and (member (plist-get chat :type) '("group" "supergroup"))
               (string-match "\\`/start\\(?:@[A-Za-z0-9_]+\\)?[ \t]+\\([A-Za-z0-9_-]+\\)\\'" text))
      (let ((code (match-string 1 text))
            (waiting +my/telegram-crew-link--waiting))
        (cond ((not (equal code (plist-get waiting :code)))
               (+my/telegram-bot-say "That link was used, or replaced: M-x +my/telegram-crew-link in Emacs makes a new one."))
              ((time-less-p (plist-get waiting :until) nil)
               (setq +my/telegram-crew-link--waiting nil)
               (+my/telegram-bot-say "That link expired: M-x +my/telegram-crew-link in Emacs makes a new one."))
              (t
               (setq +my/telegram-crew-link--waiting nil)
               (push (cons (plist-get chat :id) waiting) +my/telegram-crew-link--groups)
               (+my/telegram-crew-link--check (plist-get chat :id)))))
      t)))

(defun +my/telegram-crew-link--check (id)
  "Group ID, a link's: its crew linked there once it's ready (topics on,
the bot an admin with Manage Topics); else what's missing said there, with
Check again."
  (when-let* ((link (alist-get id +my/telegram-crew-link--groups nil nil #'equal)))
    (+my/telegram-bot-call
     "getChat" (list :chat_id id)
     (lambda (answer)
       (let ((chat (plist-get answer :result)))
         (+my/telegram-bot-call
          "getChatMember" (list :chat_id id :user_id (+my/telegram-bot-id))
          (lambda (answer)
            (let* ((member (plist-get answer :result))
                   ;; A basic group's admin has no rights of its own: they
                   ;; come once it's a supergroup (its topics on), checked
                   ;; again then.
                   (missing (if (not chat)
                                (list "Telegram didn't answer me")
                              (delq nil (list (unless (plist-get chat :is_forum)
                                                "turn its topics on (its settings: Topics)")
                                              (unless (and (equal (plist-get member :status) "administrator")
                                                           (or (plist-get member :can_manage_topics)
                                                               (equal (plist-get chat :type) "group")))
                                                "make me an admin with Manage Topics (its settings: Administrators)"))))))
              ;; Still waiting there (not linked or moved meanwhile).
              (when (eq (alist-get id +my/telegram-crew-link--groups nil nil #'equal) link)
                (if missing
                    (+my/telegram-crew-link--missing id link missing)
                  (+my/telegram-crew-link--done id (or chat (list :id id)) link)))))))))))

(defun +my/telegram-crew-link--missing (id link missing)
  "Group ID, LINK's, not ready: what's MISSING said there, with Check again
\(its group's id then, if it changed)."
  (let (handle)
    (setq handle
          (+my/telegram-bot-send
           (format "Almost: %s. Then press Check again." (string-join missing "; "))
           :chat id
           :buttons (list (list (cons "Check again" 'check)))
           :callback (lambda (_value _about)
                       (+my/telegram-bot-settled handle "Checked")
                       (when-let* ((now (car (rassq link +my/telegram-crew-link--groups))))
                         (+my/telegram-crew-link--check now)))))
    (message "Telegram: the group for %s isn't ready: %s"
             (+my/telegram-crew-name (plist-get link :project)) (string-join missing "; "))))

(defun +my/telegram-crew-link--done (id chat link)
  "Group ID (CHAT, Telegram's) ready: LINK's crew linked there, the link's
buffer closed, its message in your chat settled."
  (setq +my/telegram-crew-link--groups (assoc-delete-all id +my/telegram-crew-link--groups))
  (+my/telegram-groups--link (plist-get link :project) chat nil)
  (+my/telegram-bot--close-buffer +my/telegram-crew-link--buffer)
  (when-let* ((handle (plist-get link :handle)))
    (+my/telegram-bot-settled handle (format "Linked to %s" (or (plist-get chat :title) id)))))

(defun +my/telegram-crew-link--changed-h (message)
  "A basic group made a supergroup (MESSAGE's :migrate_to_chat_id,
`+my/telegram-bot-chat-changed-functions'): a link's group followed to
its new id, and checked again (its topics turned on did it)."
  (when-let* ((new (plist-get message :migrate_to_chat_id))
              (old (plist-get (plist-get message :chat) :id))
              (link (alist-get old +my/telegram-crew-link--groups nil nil #'equal)))
    (setq +my/telegram-crew-link--groups
          (cons (cons new link) (assoc-delete-all old +my/telegram-crew-link--groups)))
    (+my/telegram-crew-link--check new)))

(defun +my/telegram-crew-link--forget-h ()
  "The bot forgotten: no link waits."
  (setq +my/telegram-crew-link--waiting nil
        +my/telegram-crew-link--groups nil))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-crew-link--start-h -65)
(add-hook '+my/telegram-bot-unlinked-message-functions #'+my/telegram-crew-link--start-h)
(add-hook '+my/telegram-bot-chat-changed-functions #'+my/telegram-crew-link--changed-h)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-link--forget-h)
