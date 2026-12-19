;;; $DOOMDIR/config/telegram/groups.el -*- lexical-binding: t; -*-
;; A crew's group (config/telegram.el, A CREW'S GROUP): a Telegram group of
;; yours, its topics on, the bot an admin with Manage Topics, linked to one
;; crew (config/agent-workspace.el) by /link from you there. Loaded from
;; config/telegram.el.
;;
;; LINKED: `+my/telegram-groups-file' keeps the links, with the bot's id (a
;; new bot has none: its own to make): each crew's project, its group's
;; chat id and title (renamed in Telegram, or /link sent there again: as it
;; is now), its agents' topics (crew-topics.el; on demand, their threads:
;; crew-threads.el), its Agents, Monitors, Issues and Pulse topics and
;; their messages (crew-agents.el, crew-monitors.el, crew-issues.el,
;; crew-pulse.el). A group per
;; crew, a crew per group. In one tap, M-x +my/telegram-crew-link
;; (config/telegram/crew-link.el): /link is for a group set up by hand. The bot hears you in a linked group
;; (`+my/telegram-bot-group-functions'), you alone.
;;
;; /link (from you, in a group): its topics on (its chat says is_forum) and
;; the bot an admin with Manage Topics (getChatMember) checked, else said
;; what to turn on; then the crews open in Emacs as buttons, the one pressed
;; linked (a crew linked elsewhere, or this group to another crew: moved,
;; said). /unlink there, or M-x +my/telegram-crew-unlink, undoes it.
;; `+my/telegram-group-linked-functions' and
;; `+my/telegram-group-unlinked-functions' are told.
;;
;; THE MENUS: a linked group has its own (the crew's commands: /status,
;; /sleep, /wake, /loop, /reset, /stop, /show, /pulse, /chat, /close), set
;; as it's linked and as the bot starts, deleted as it's unlinked; the
;; groups not linked, /link alone.
;;
;; THE BOT ADDED OR REMOVED: added by you to a group not linked, it says
;; how to link it; made an admin, to /link; removed from a linked group (or
;; unable to write there), the link goes, said. Added by anyone else, it
;; left already (config/telegram/bot.el).
;;
;; THE OLD PINS: a link kept from before (doom-raf2.6) has the crew's
;; board, pinned in General, and its agents' cards, pinned in their
;; topics (:board, :cards: their messages). As the bot starts, each is
;; deleted, its pin with it; refused (Telegram won't delete every old
;; message), unpinned and left saying it's no longer updated, its buttons
;; gone; gone already, nothing. Then dropped from the link: once.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function +my/telegram-crew-link-expected-p "crew-link")

(defvar +my/telegram-groups--links nil
  "The crews' groups: ((PROJECT :chat ID :title TITLE)...), from
`+my/telegram-groups-file'.")
(defvar +my/telegram-groups--read nil "Non-nil once `+my/telegram-groups-file' was read.")

(defvar +my/telegram-group-linked-functions nil
  "Functions called with (PROJECT CHAT) once PROJECT's crew is linked to
group CHAT (its id).")

(defvar +my/telegram-group-unlinked-functions nil
  "Functions called with (PROJECT CHAT) once PROJECT's crew is no longer
linked to group CHAT (its id).")

(defconst +my/telegram-group-commands
  '(("status" . "The crew's board; in an agent's topic, its card")
    ("sleep" . "Put the agent to sleep: in its topic, or /sleep NAME")
    ("wake" . "Wake the agent: in its topic, or /wake NAME")
    ("loop" . "The agent's loop: /loop on, /loop off, /loop (whether it's on)")
    ("reset" . "Start the agent fresh: in its topic, or /reset NAME")
    ("stop" . "Stop the agent's turn, its context kept: in its topic, or /stop NAME")
    ("show" . "An issue in full: /show ID (the Issues topic shows the ids)")
    ("pulse" . "The crew's pulse: what it closed, what it costs, where work waits")
    ("chat" . "On demand: open the agent's thread, /chat NAME")
    ("close" . "On demand: close the agent's thread, in it"))
  "The bot's commands in a linked group, its own menu (/link and /unlink
still work typed).")

(defconst +my/telegram-group-link-commands
  '(("link" . "Link this group to a crew of yours, open in Emacs"))
  "The bot's commands in the groups not linked, their menu.")

;; KEPT
(defun +my/telegram-groups--read ()
  "The links, from `+my/telegram-groups-file' (once): only the current
bot's."
  (unless +my/telegram-groups--read
    (setq +my/telegram-groups--read t
          +my/telegram-groups--links
          (let ((kept (and (file-readable-p +my/telegram-groups-file)
                           (ignore-errors
                             (with-temp-buffer
                               (insert-file-contents +my/telegram-groups-file)
                               (read (current-buffer)))))))
            (and (equal (plist-get kept :bot-id) (+my/telegram-bot-id))
                 (plist-get kept :links)))))
  +my/telegram-groups--links)

(defun +my/telegram-groups--save ()
  (make-directory (file-name-directory +my/telegram-groups-file) t)
  (with-temp-file +my/telegram-groups-file
    (insert ";; The crews' Telegram groups (config/telegram/groups.el): no secret.\n")
    (prin1 (list :bot-id (+my/telegram-bot-id) :links +my/telegram-groups--links) (current-buffer))
    (insert "\n")))

(defun +my/telegram-group (project)
  "The group PROJECT's crew is linked to (its chat id), or nil."
  (plist-get (cdr (assoc project (+my/telegram-groups--read))) :chat))

(defun +my/telegram-group-crew (chat)
  "The project whose crew group CHAT (its id) is linked to, or nil."
  (car (seq-find (lambda (link) (equal (plist-get (cdr link) :chat) chat))
                 (+my/telegram-groups--read))))

(defun +my/telegram-group-title (project)
  "The title of PROJECT's crew's group, as it was when linked."
  (plist-get (cdr (assoc project (+my/telegram-groups--read))) :title))

(defun +my/telegram-group-topics (project)
  "The topics of PROJECT's crew's agents in its group, kept with its link:
\((NAME :thread ID :closed BOOL)...)."
  (plist-get (cdr (assoc project (+my/telegram-groups--read))) :topics))

(defun +my/telegram-group-set-topics (project topics)
  "The topics of PROJECT's crew's agents now TOPICS (see
`+my/telegram-group-topics'): kept, if it's linked."
  (+my/telegram-groups--set project :topics topics))

(defun +my/telegram-group-listing (project prop)
  "A listing topic of PROJECT's crew's group, kept with its link under
PROP (config/telegram/crew-listing.el): (:thread ID :closed BOOL :icon
ICON :messages ((KEY :id ID :text TEXT :footer KIND)...)), or nil."
  (plist-get (cdr (assoc project (+my/telegram-groups--read))) prop))

(defun +my/telegram-group-set-listing (project prop listing)
  "The listing topic of PROJECT's crew's group kept under PROP now LISTING
\(see `+my/telegram-group-listing'): kept, if it's linked."
  (+my/telegram-groups--set project prop listing))

(defun +my/telegram-group-agents (project)
  "The Agents topic of PROJECT's crew's group, kept with its link
\(config/telegram/crew-agents.el), as `+my/telegram-group-listing'."
  (+my/telegram-group-listing project :agents))

(defun +my/telegram-group-monitors (project)
  "The Monitors topic of PROJECT's crew's group, kept with its link
\(config/telegram/crew-monitors.el), as `+my/telegram-group-listing'."
  (+my/telegram-group-listing project :monitors))

(defun +my/telegram-groups--set (project prop value)
  "PROP of PROJECT's link (:title, :topics, :agents, :monitors) now VALUE:
kept, if it's linked."
  (when-let* ((link (assoc project (+my/telegram-groups--read))))
    (setcdr link (plist-put (cdr link) prop value))
    (+my/telegram-groups--save)))

(defun +my/telegram-project-name (dir)
  "The name of DIR's project: its git root's, else DIR's."
  (let ((root (or (and (not (file-remote-p dir)) (locate-dominating-file dir ".git")) dir)))
    (file-name-nondirectory (directory-file-name (expand-file-name root)))))

(defun +my/telegram-crew-name (project)
  "PROJECT's crew as Telegram names it: crew · NAME."
  (format "crew · %s" (+my/telegram-project-name project)))

(add-hook '+my/telegram-bot-group-functions #'+my/telegram-group-crew)

;; LINKING
(defun +my/telegram-groups--say (chat thread text)
  "TEXT to group CHAT (its id), in topic THREAD (nil: its General)."
  (+my/telegram-bot-send text :chat chat :thread thread))

(defun +my/telegram-groups--crews ()
  "The projects whose crews are open in Emacs."
  (and (featurep 'agent-workspace-core) (agent-workspace-crews)))

(defun +my/telegram-groups--link-ask (message)
  "/link in MESSAGE's group: checked, then the crews to link it to, as
buttons."
  (let* ((chat (plist-get message :chat))
         (id (plist-get chat :id))
         (thread (plist-get message :message_thread_id)))
    (cond
     ((equal (plist-get chat :type) "private")
      (+my/telegram-bot-say "Send /link in the group you want a crew in: your group, its topics on, me an admin with Manage Topics."))
     ((not (plist-get chat :is_forum))
      (+my/telegram-groups--say id thread "Turn this group's topics on first (its settings: Topics), then send /link again."))
     (t
      (+my/telegram-bot-call
       "getChatMember" (list :chat_id id :user_id (+my/telegram-bot-id))
       (lambda (answer)
         (let ((member (plist-get answer :result))
               (crews (+my/telegram-groups--crews)))
           (cond
            ((not (and (equal (plist-get member :status) "administrator") (plist-get member :can_manage_topics)))
             (+my/telegram-groups--say id thread "Make me an admin of this group, with Manage Topics (its settings: Administrators), then send /link again."))
            ((null crews)
             (+my/telegram-groups--say id thread "No crew is open in Emacs: open one (SPC o w in its project), then send /link again."))
            (t
             (let (handle)
               (setq handle
                     (+my/telegram-bot-send
                      "Link this group to which crew?"
                      :chat id :thread thread
                      :buttons (append (mapcar (lambda (project) (list (cons (+my/telegram-crew-name project) project)))
                                               crews)
                                       (list (list (cons "Cancel" :cancel))))
                      :callback (lambda (value _about)
                                  (if (eq value :cancel)
                                      (+my/telegram-bot-settled handle "Not linked")
                                    (+my/telegram-bot-settled handle (format "Linked to %s" (+my/telegram-crew-name value)))
                                    (+my/telegram-groups--link value chat thread)))))))))))))))

(defun +my/telegram-groups--link (project chat thread)
  "Group CHAT (Telegram's) linked to PROJECT's crew, said there (in topic
THREAD) and in Emacs; the crew's group before, or the group's crew before,
unlinked. Linked there already: its title kept as it is now."
  (let* ((id (plist-get chat :id))
         (title (or (plist-get chat :title) (format "%s" id)))
         (before-group (+my/telegram-group project))
         (before-crew (+my/telegram-group-crew id))
         (said nil))
    (when (and before-crew (not (equal before-crew project)))
      (+my/telegram-groups--unlink before-crew)
      (push (format "It was %s's: no longer." (+my/telegram-crew-name before-crew)) said))
    (when (and before-group (not (equal before-group id)))
      (let ((old-title (+my/telegram-group-title project)))
        (+my/telegram-groups--unlink project)
        (+my/telegram-groups--say before-group nil (format "%s is in another group now: this one is unlinked."
                                                           (+my/telegram-crew-name project)))
        (push (format "Its group was %s: no longer." old-title) said)))
    (if (equal before-group id)
        ;; Linked there already: its title as it is now (renamed meanwhile).
        (+my/telegram-groups--set project :title title)
      (setq +my/telegram-groups--links
            (cons (list project :chat id :title title) (assoc-delete-all project (+my/telegram-groups--read))))
      (+my/telegram-groups--save)
      (run-hook-with-args '+my/telegram-group-linked-functions project id))
    (message "Telegram: %s linked to the group %s" (+my/telegram-crew-name project) title)
    (+my/telegram-groups--say id thread
                              (string-join (cons (format "Linked to %s: its agents come here, a topic each."
                                                         (+my/telegram-crew-name project))
                                                 (nreverse said))
                                           " "))))

(defun +my/telegram-groups--unlink (project)
  "PROJECT's crew no longer linked to its group: its id, or nil."
  (when-let* ((chat (+my/telegram-group project)))
    (setq +my/telegram-groups--links (assoc-delete-all project (+my/telegram-groups--read)))
    (+my/telegram-groups--save)
    (run-hook-with-args '+my/telegram-group-unlinked-functions project chat)
    chat))

(defun +my/telegram-groups--unlink-here (message)
  "/unlink in MESSAGE's group."
  (let* ((id (plist-get (plist-get message :chat) :id))
         (thread (plist-get message :message_thread_id))
         (project (+my/telegram-group-crew id)))
    (if (not project)
        (+my/telegram-groups--say id thread "This group isn't linked to a crew: /link links it.")
      (+my/telegram-groups--unlink project)
      (message "Telegram: %s unlinked from its group" (+my/telegram-crew-name project))
      (+my/telegram-groups--say id thread (format "Unlinked from %s." (+my/telegram-crew-name project))))))

(defun +my/telegram-crew-unlink (project)
  "Unlink PROJECT's crew from its Telegram group (read: the crews linked)."
  (interactive
   (let ((choices (or (mapcar (lambda (link) (cons (format "%s (%s)" (+my/telegram-crew-name (car link))
                                                           (plist-get (cdr link) :title))
                                                   (car link)))
                              (+my/telegram-groups--read))
                      (user-error "No crew is linked to a Telegram group"))))
     (list (cdr (assoc (completing-read "Unlink from its Telegram group: " choices nil t) choices)))))
  (when-let* ((chat (+my/telegram-groups--unlink project)))
    (+my/telegram-groups--say chat nil (format "Unlinked from %s, in Emacs." (+my/telegram-crew-name project)))
    (message "Telegram: %s unlinked from its group" (+my/telegram-crew-name project))))

;; /LINK, /UNLINK
(defun +my/telegram-groups--command-h (message &optional _about)
  "Your MESSAGE, /link or /unlink: done. Non-nil if it was one (in
`+my/telegram-bot-message-functions', before the others, and
`+my/telegram-bot-unlinked-message-functions')."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (when (string-match "\\`/\\(link\\|unlink\\)\\(?:@[A-Za-z0-9_]+\\)?\\s-*\\'" text)
      (if (equal (match-string 1 text) "link")
          (+my/telegram-groups--link-ask message)
        (if (equal (plist-get (plist-get message :chat) :type) "private")
            (+my/telegram-bot-say "Send /unlink in the group, or M-x +my/telegram-crew-unlink in Emacs.")
          (+my/telegram-groups--unlink-here message)))
      t)))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram-groups--command-h -60)
(add-hook '+my/telegram-bot-unlinked-message-functions #'+my/telegram-groups--command-h)

;; THE MENUS
;; Telegram gives a group one menu, General's and its topics' alike. A
;; linked group has its own (setMyCommands, scope chat): its crew's
;; commands; the groups not linked (all_group_chats), /link alone.
(defun +my/telegram-groups--menu (commands)
  "COMMANDS ((NAME . WHAT)...) as setMyCommands takes them."
  (mapcar (lambda (c) (list :command (car c) :description (cdr c))) commands))

(defun +my/telegram-groups--menu-set (chat)
  "Linked group CHAT's own menu: its crew's commands."
  (+my/telegram-bot-call "setMyCommands"
                         (list :commands (+my/telegram-groups--menu +my/telegram-group-commands)
                               :scope (list :type "chat" :chat_id chat))))

(defun +my/telegram-groups--register-commands ()
  "The groups' menus: /link in those not linked, each linked one's own."
  (+my/telegram-bot-call "setMyCommands"
                         (list :commands (+my/telegram-groups--menu +my/telegram-group-link-commands)
                               :scope (list :type "all_group_chats")))
  (dolist (link (+my/telegram-groups--read))
    (+my/telegram-groups--menu-set (plist-get (cdr link) :chat))))

(add-hook '+my/telegram-bot-started-functions #'+my/telegram-groups--register-commands)
(add-hook '+my/telegram-bot-paired-functions #'+my/telegram-groups--register-commands)

(defun +my/telegram-groups--menu-linked-h (_project chat)
  "A crew linked to group CHAT: its menu, the crew's commands."
  (when (+my/telegram-bot-paired-p)
    (+my/telegram-groups--menu-set chat)))

(defun +my/telegram-groups--menu-unlinked-h (_project chat)
  "A crew unlinked from group CHAT: its own menu gone (the groups' again:
/link)."
  (when (+my/telegram-bot-paired-p)
    (+my/telegram-bot-call "deleteMyCommands" (list :scope (list :type "chat" :chat_id chat)))))

(add-hook '+my/telegram-group-linked-functions #'+my/telegram-groups--menu-linked-h)
(add-hook '+my/telegram-group-unlinked-functions #'+my/telegram-groups--menu-unlinked-h)

;; THE BOT ADDED OR REMOVED
(defun +my/telegram-groups--membership-h (chat _from status old)
  "The bot's membership in CHAT (Telegram's) now STATUS, OLD before
\(`+my/telegram-bot-membership-functions'): removed from a linked group,
unlinked, said; added by you, or made an admin, how to link it said
\(not when a link of M-x +my/telegram-crew-link brought it there: that
says what's next)."
  (let* ((id (plist-get chat :id))
         (project (+my/telegram-group-crew id))
         (in '("member" "administrator" "creator" "restricted")))
    (cond
     ((not (member status in))
      (when project
        (+my/telegram-groups--unlink project)
        (display-warning 'telegram (format "The bot is no longer in %s's group (%s): unlinked"
                                           (+my/telegram-crew-name project) (or (plist-get chat :title) id))
                         :warning)))
     (project)
     ;; Brought there by M-x +my/telegram-crew-link: the link says what's
     ;; next (config/telegram/crew-link.el).
     ((+my/telegram-crew-link-expected-p id))
     ((not (member old in))
      (+my/telegram-groups--say id nil "To talk to a crew here: turn this group's topics on (its settings: Topics), make me an admin with Manage Topics, then send /link."))
     ((and (equal status "administrator") (not (equal old "administrator")))
      (+my/telegram-groups--say id nil "Now send /link to link this group to a crew.")))))

(add-hook '+my/telegram-bot-membership-functions #'+my/telegram-groups--membership-h)

;; RENAMED IN TELEGRAM
(defun +my/telegram-groups--changed-h (message)
  "A group renamed (MESSAGE's :new_chat_title,
`+my/telegram-bot-chat-changed-functions'): a linked one's title kept, as
/status and M-x +my/telegram-crew-unlink say it."
  (when-let* ((title (plist-get message :new_chat_title))
              (project (+my/telegram-group-crew (plist-get (plist-get message :chat) :id))))
    (+my/telegram-groups--set project :title title)))

(add-hook '+my/telegram-bot-chat-changed-functions #'+my/telegram-groups--changed-h)

;; THE OLD PINS
(defconst +my/telegram-groups--old-pin-text
  "No longer updated: /status sends what's going on now, as a new message."
  "What an old pinned board or card says, left there (not deleted).")

(defun +my/telegram-groups--old-pin-gone (chat id)
  "Message ID in group CHAT, an old pinned board or card: deleted;
refused, unpinned and left saying it's no longer updated; gone already,
nothing."
  (+my/telegram-bot--enqueue
   "deleteMessage" (list :chat_id chat :message_id id)
   (lambda (answer)
     (unless (or (plist-get answer :ok)
                 (string-match-p "not found" (downcase (or (plist-get answer :description) ""))))
       (+my/telegram-bot--enqueue "unpinChatMessage" (list :chat_id chat :message_id id) #'ignore)
       (+my/telegram-bot--enqueue "editMessageText"
                                  (list :chat_id chat :message_id id :text +my/telegram-groups--old-pin-text)
                                  #'ignore)))))

(defun +my/telegram-groups--old-pins-h ()
  "The bot started: each link's old pinned board and cards gone (see THE
OLD PINS above), dropped from it."
  (let (changed)
    (dolist (link (+my/telegram-groups--read))
      (let ((kept (cdr link)))
        (when (or (plist-member kept :board) (plist-member kept :cards))
          (dolist (id (delq nil (cons (plist-get (plist-get kept :board) :message)
                                      (mapcar (lambda (card) (plist-get (cdr card) :message))
                                              (plist-get kept :cards)))))
            (+my/telegram-groups--old-pin-gone (plist-get kept :chat) id))
          (setcdr link (cl-loop for (prop value) on kept by #'cddr
                                unless (memq prop '(:board :cards)) append (list prop value)))
          (setq changed t))))
    (when changed
      (+my/telegram-groups--save))))

(add-hook '+my/telegram-bot-started-functions #'+my/telegram-groups--old-pins-h)

;; ANOTHER BOT, OR NONE
(defun +my/telegram-groups--paired-h ()
  "Paired (a bot set up again, maybe another): its links read again."
  (setq +my/telegram-groups--read nil))

(add-hook '+my/telegram-bot-paired-functions #'+my/telegram-groups--paired-h)

(defun +my/telegram-groups--forget-h ()
  "The bot forgotten: its groups' links too."
  (setq +my/telegram-groups--links nil
        +my/telegram-groups--read t)
  (when (file-exists-p +my/telegram-groups-file)
    (delete-file +my/telegram-groups-file)))

(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-groups--forget-h)
