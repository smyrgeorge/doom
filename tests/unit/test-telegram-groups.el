;;; tests/unit/test-telegram-groups.el -*- lexical-binding: t; -*-
;; The bot in groups (config/telegram/bot.el) and a crew's group linked
;; (config/telegram/groups.el), on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired: a message sent to a group's topic, its
;; General, your chat with the bot; heard only from you, in your chat or a
;; linked group (anyone else, anywhere: ignored; you in a group not linked:
;; only /link); a reply traced in its own chat; a press in a group. /link:
;; topics off or the bot no admin, said; no crew open, said; the crews as
;; buttons, the one pressed linked, kept for that bot; moved; /unlink and
;; M-x +my/telegram-crew-unlink. The bot added by someone else: it leaves;
;; by you: how to link said; removed, or unable to write: unlinked. The
;; pairing's code in a group: nothing. The old pinned board and cards of a
;; link kept from before: gone as the bot starts, once.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar +test-telegram-groups--heard nil "Your messages the handlers got: (TEXT CHAT ABOUT), the latest first.")

(defun +test-telegram-groups--hear (message about)
  "A handler taking every message of yours but commands."
  (unless (string-prefix-p "/" (or (plist-get message :text) ""))
    (push (list (plist-get message :text) (plist-get (plist-get message :chat) :id) about)
          +test-telegram-groups--heard)
    t))

(defmacro +test-telegram-groups (&rest body)
  "BODY on the stand-in Telegram, the bot paired, a crew open in /proj/,
your messages heard by `+test-telegram-groups--hear'."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+test-telegram-groups--heard nil)
           (+my/telegram-bot-message-functions (cons #'+test-telegram-groups--hear +my/telegram-bot-message-functions))
           (inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () '("/proj/" "/other/")))
                 ((symbol-function 'agent-workspace-agents) #'ignore))
         (provide 'agent-workspace-core)
         ,@body))))

(defun +test-telegram-groups--texts (chat &optional thread)
  "The texts the bot sent to CHAT (an id), in THREAD if given, oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to chat thread)))

(defun +test-telegram-groups--wait-text (chat regexp)
  "Wait until the bot sent CHAT a text matching REGEXP."
  (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-match-p regexp text))
                                            (+test-telegram-groups--texts chat)))
                       regexp))

(defun +test-telegram-groups--press (chat label)
  "Press LABEL on the last message with buttons the bot sent to CHAT."
  (let* ((params (car (last (seq-filter (lambda (params) (plist-get params :reply_markup))
                                        (+test-telegram-bot-sent-to chat)))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                              :chat (+test-telegram-bot--chat (list :chat_id chat)))
    (+test-telegram-settle 0.1)))

(defun +test-telegram-groups--link (&optional group project)
  "/link in GROUP (default the crew's), then PROJECT's crew pressed
\(default /proj/'s): linked."
  (let* ((group (or group +test-telegram-group))
         (project (or project "/proj/"))
         (offers (lambda () (seq-count (lambda (text) (string-search "which crew" text))
                                       (+test-telegram-groups--texts (plist-get group :id)))))
         (before (funcall offers)))
    (+test-telegram-bot-message "/link" :chat group)
    (+test-telegram-wait (lambda () (> (funcall offers) before)) "a new offer")
    (+test-telegram-groups--press (plist-get group :id) (+my/telegram-crew-name project))
    (+test-telegram-wait (lambda () (equal (+my/telegram-group project) (plist-get group :id))) "linked")))

(defconst +test-telegram-groups--id (plist-get +test-telegram-group :id))

;; ====== SENDING ======

(ert-deftest telegram-groups/sent-to-a-topic-its-general-your-chat ()
  (+test-telegram-groups
    (+my/telegram-bot-send "in a topic" :chat +test-telegram-groups--id :thread 77)
    (+my/telegram-bot-send "in its General" :chat +test-telegram-groups--id)
    (+my/telegram-bot-send "to you")
    (+test-telegram-wait (lambda () (= (length +test-telegram-bot-sent) 3)) "3 sent")
    (should (equal (+test-telegram-groups--texts +test-telegram-groups--id 77) '("in a topic")))
    (should (equal (+test-telegram-groups--texts +test-telegram-groups--id) '("in a topic" "in its General")))
    (should-not (plist-get (car (last (+test-telegram-bot-sent-to +test-telegram-groups--id))) :message_thread_id))
    (should (equal (+test-telegram-groups--texts 4242) '("to you")))))

;; ====== HEARD ======

(ert-deftest telegram-groups/heard-only-from-you-in-yours-and-linked ()
  "You in your chat and in a linked group: heard; you in a group not
linked, anyone else anywhere: ignored (and the bot answers no one)."
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (setq +test-telegram-bot-sent nil)
    (+test-telegram-bot-message "in my chat")
    (+test-telegram-bot-message "in the crew's group" :chat +test-telegram-group :thread 77)
    (+test-telegram-bot-message "in another group" :chat +test-telegram-other-group)
    (+test-telegram-bot-message "a stranger in the crew's group" :chat +test-telegram-group :from +test-telegram-stranger)
    (+test-telegram-bot-message "a stranger to the bot" :from +test-telegram-stranger)
    (+test-telegram-settle 0.2)
    (should (equal (reverse (mapcar #'car +test-telegram-groups--heard)) '("in my chat" "in the crew's group")))
    (should (equal (nth 1 (car +test-telegram-groups--heard)) +test-telegram-groups--id))
    (should-not +test-telegram-bot-sent)
    (should (equal (sort (mapcar (lambda (entry) (plist-get entry :text)) +my/telegram-bot-ignored) #'string<)
                   '("a stranger in the crew's group" "a stranger to the bot")))))

(ert-deftest telegram-groups/telegram-s-own-messages-nothing ()
  "A message with nothing in it (you added a member, a topic was made): no
handler, no answer."
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (setq +test-telegram-bot-sent nil)
    (+test-telegram-bot-message nil :chat +test-telegram-group
                                :extra (list :forum_topic_created (list :name "mine" :icon_color 7322096)))
    (+test-telegram-settle 0.1)
    (should-not +test-telegram-groups--heard)
    (should-not +test-telegram-bot-sent)))

(ert-deftest telegram-groups/a-reply-traced-in-its-own-chat ()
  "A reply in the group to a message the bot sent there: what it's about;
the same id in your chat with the bot isn't it."
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (+my/telegram-bot-send "about ada" :chat +test-telegram-groups--id :thread 77 :about '(:agent "ada"))
    (+test-telegram-groups--wait-text +test-telegram-groups--id "about ada")
    (let ((id (plist-get (car (last (+test-telegram-bot-sent-to +test-telegram-groups--id))) :message_id)))
      (+test-telegram-bot-message "go on" :chat +test-telegram-group :thread 77 :reply-to id)
      (+test-telegram-bot-message "elsewhere" :reply-to id)
      (+test-telegram-settle 0.1))
    (should (equal (nth 2 (assoc "go on" +test-telegram-groups--heard)) '(:agent "ada")))
    (should-not (nth 2 (assoc "elsewhere" +test-telegram-groups--heard)))))

(ert-deftest telegram-groups/a-press-in-a-group ()
  "Your press on the bot's message in a group: its callback, what the bot
says then going there; anyone else's: nothing."
  (+test-telegram-groups
    (let (pressed)
      (+my/telegram-bot-send "pick" :chat +test-telegram-groups--id :thread 77 :buttons '(("A" "B"))
                             :callback (lambda (value _) (push value pressed) (+my/telegram-bot-say "got it")))
      (+test-telegram-groups--wait-text +test-telegram-groups--id "pick")
      (let* ((params (car (+test-telegram-bot-sent-to +test-telegram-groups--id)))
             (data (plist-get (cadr (car (plist-get (plist-get params :reply_markup) :inline_keyboard))) :callback_data)))
        (+test-telegram-bot-press data (plist-get params :message_id) :chat +test-telegram-group :from +test-telegram-stranger)
        (+test-telegram-settle 0.1)
        (should-not pressed)
        (+test-telegram-bot-press data (plist-get params :message_id) :chat +test-telegram-group)
        (+test-telegram-groups--wait-text +test-telegram-groups--id "got it"))
      (should (equal pressed '("B")))
      (should (equal (plist-get (car (last (+test-telegram-bot-sent-to +test-telegram-groups--id))) :message_thread_id) 77)))))

(ert-deftest telegram-groups/the-pairing-code-in-a-group-nothing ()
  (+test-telegram-with
    (let ((code (+test-telegram-bot-setup-code))
          (inhibit-message t))
      (+test-telegram-wait #'+test-telegram-bot-polling-p "polling")
      (+test-telegram-bot-message (concat "/start " code) :chat +test-telegram-group)
      (+test-telegram-settle 0.1)
      (should-not (+my/telegram-bot-paired-p))
      (+test-telegram-bot-message (concat "/start " code))
      (+test-telegram-wait #'+my/telegram-bot-paired-p "paired"))))

;; ====== /LINK ======

(ert-deftest telegram-groups/link-a-crew ()
  "/link: the crews open as buttons, Cancel; the one pressed linked, said
there and in Emacs, kept in its file with the bot's id; read again, still
linked; another bot's file: none."
  (+test-telegram-groups
    (let (linked)
      ;; Bound: its own hooks (the topics', the board's...) kept for the
      ;; tests after it.
      (let ((+my/telegram-group-linked-functions
             (cons (lambda (project chat) (push (list project chat) linked)) +my/telegram-group-linked-functions)))
        (+test-telegram-bot-message "/link@stand_in_emacs_bot" :chat +test-telegram-group :thread 5)
        (+test-telegram-groups--wait-text +test-telegram-groups--id "which crew")
        (let ((offer (car (last (+test-telegram-bot-sent-to +test-telegram-groups--id)))))
          (should (equal (plist-get offer :message_thread_id) 5))
          (should (equal (mapcar (lambda (row) (plist-get (car row) :text))
                                 (plist-get (plist-get offer :reply_markup) :inline_keyboard))
                         '("crew · proj" "crew · other" "Cancel"))))
        (+test-telegram-groups--press +test-telegram-groups--id "crew · proj")
        (+test-telegram-groups--wait-text +test-telegram-groups--id "Linked to crew · proj: its agents come here"))
      (should (equal linked (list (list "/proj/" +test-telegram-groups--id))))
      (should (equal (+my/telegram-group "/proj/") +test-telegram-groups--id))
      (should (equal (+my/telegram-group-crew +test-telegram-groups--id) "/proj/"))
      (should (string-search "✓ Linked to crew · proj"
                             (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (should (equal (+my/telegram-group "/proj/") +test-telegram-groups--id))
      (let ((pairing (+my/telegram-bot-pairing)))
        (+my/telegram-bot--save-pairing (plist-put (copy-sequence pairing) :bot-id 999))
        (setq +my/telegram-groups--read nil)
        (should-not (+my/telegram-group "/proj/"))
        (+my/telegram-bot--save-pairing pairing)))))

(ert-deftest telegram-groups/link-refused-until-ready ()
  "Topics off: said; the bot no admin with Manage Topics: said; no crew
open: said. Nothing linked; in your chat with the bot: where to send it."
  (+test-telegram-groups
    (+test-telegram-bot-message "/link" :chat (plist-put (copy-sequence +test-telegram-group) :is_forum nil))
    (+test-telegram-groups--wait-text +test-telegram-groups--id "topics on first")
    (let ((+test-telegram-bot-member '(:status "member")))
      (+test-telegram-bot-message "/link" :chat +test-telegram-group)
      (+test-telegram-groups--wait-text +test-telegram-groups--id "Make me an admin"))
    (let ((+test-telegram-bot-member '(:status "administrator" :can_manage_topics nil)))
      (setq +test-telegram-bot-sent nil)
      (+test-telegram-bot-message "/link" :chat +test-telegram-group)
      (+test-telegram-groups--wait-text +test-telegram-groups--id "Make me an admin"))
    (cl-letf (((symbol-function 'agent-workspace-crews) #'ignore))
      (+test-telegram-bot-message "/link" :chat +test-telegram-group)
      (+test-telegram-groups--wait-text +test-telegram-groups--id "No crew is open in Emacs"))
    (+test-telegram-bot-message "/link")
    (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-search "Send /link in the group" text))
                                              (+test-telegram-groups--texts 4242)))
                         "where to send it")
    (should-not (+my/telegram-groups--read))))

(ert-deftest telegram-groups/link-cancelled ()
  (+test-telegram-groups
    (+test-telegram-bot-message "/link" :chat +test-telegram-group)
    (+test-telegram-groups--wait-text +test-telegram-groups--id "which crew")
    (+test-telegram-groups--press +test-telegram-groups--id "Cancel")
    (should-not (+my/telegram-groups--read))))

(ert-deftest telegram-groups/moved ()
  "The crew linked in another group: moved there, the first told; that
group linked to another crew before: that crew unlinked."
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (+test-telegram-groups--link +test-telegram-other-group)
    (+test-telegram-groups--wait-text (plist-get +test-telegram-other-group :id) "Its group was Crew proj: no longer")
    (+test-telegram-groups--wait-text +test-telegram-groups--id "crew · proj is in another group now")
    (should (equal (+my/telegram-group "/proj/") (plist-get +test-telegram-other-group :id)))
    (should-not (+my/telegram-group-crew +test-telegram-groups--id))
    (+test-telegram-groups--link +test-telegram-other-group "/other/")
    (+test-telegram-groups--wait-text (plist-get +test-telegram-other-group :id) "It was crew · proj's: no longer")
    (should-not (+my/telegram-group "/proj/"))
    (should (equal (+my/telegram-group "/other/") (plist-get +test-telegram-other-group :id)))))

(ert-deftest telegram-groups/unlink ()
  "/unlink in the group; M-x +my/telegram-crew-unlink, the group told."
  (+test-telegram-groups
    (let (unlinked)
      ;; Bound: its own hooks (the topics', the board's...) kept for the
      ;; tests after it.
      (let ((+my/telegram-group-unlinked-functions
             (cons (lambda (project chat) (push (list project chat) unlinked)) +my/telegram-group-unlinked-functions)))
        (+test-telegram-groups--link)
        (+test-telegram-bot-message "/unlink" :chat +test-telegram-group)
        (+test-telegram-groups--wait-text +test-telegram-groups--id "Unlinked from crew · proj\\.")
        (should-not (+my/telegram-group "/proj/"))
        (+test-telegram-bot-message "/unlink" :chat +test-telegram-group)
        (+test-telegram-groups--wait-text +test-telegram-groups--id "isn't linked")
        (+test-telegram-groups--link)
        (cl-letf (((symbol-function 'completing-read) (lambda (_prompt choices &rest _) (caar choices))))
          (call-interactively #'+my/telegram-crew-unlink))
        (+test-telegram-groups--wait-text +test-telegram-groups--id "Unlinked from crew · proj, in Emacs")
        (should-not (+my/telegram-group "/proj/")))
      (should (equal unlinked (list (list "/proj/" +test-telegram-groups--id) (list "/proj/" +test-telegram-groups--id)))))))

(defun +test-telegram-groups--menu (scope)
  "The commands of the last menu set for SCOPE (setMyCommands), or nil."
  (when-let* ((set (car (last (seq-filter (lambda (params) (equal (plist-get params :scope) scope))
                                          (+test-telegram-bot-calls-of "setMyCommands"))))))
    (mapcar (lambda (c) (plist-get c :command)) (plist-get set :commands))))

(ert-deftest telegram-groups/menus-per-group ()
  "The groups not linked: /link alone in their menu, as the bot starts. A
linked group: its own, the crew's commands (no /link, no /unlink), set as
it's linked and as the bot starts; unlinked, its own deleted."
  (+test-telegram-groups
    (let ((own (list :type "chat" :chat_id +test-telegram-groups--id)))
      (should (equal (+test-telegram-groups--menu '(:type "all_group_chats")) '("link")))
      (should-not (+test-telegram-groups--menu own))
      (+test-telegram-groups--link)
      (should (equal (+test-telegram-groups--menu own)
                     '("status" "sleep" "wake" "loop" "reset" "stop" "show" "pulse" "chat" "close")))
      ;; The bot starting again: set again, the links' too.
      (setq +test-telegram-bot-calls nil)
      (+my/telegram-bot-stop)
      (+my/telegram-bot-start)
      (+test-telegram-wait (lambda () (+test-telegram-groups--menu own)) "set as it starts")
      (should (equal (+test-telegram-groups--menu '(:type "all_group_chats")) '("link")))
      ;; /unlink still works typed: its own menu deleted.
      (+test-telegram-bot-message "/unlink" :chat +test-telegram-group)
      (+test-telegram-groups--wait-text +test-telegram-groups--id "Unlinked from crew · proj.")
      (should (equal (+test-telegram-bot-calls-of "deleteMyCommands") (list (list :scope own)))))))

;; ====== ADDED, REMOVED ======

(ert-deftest telegram-groups/added-by-someone-else-it-leaves ()
  (+test-telegram-groups
    (+test-telegram-bot-membership +test-telegram-other-group "member" :from +test-telegram-stranger)
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "leaveChat")) "left")
    (should (equal (car (+test-telegram-bot-calls-of "leaveChat")) (list :chat_id (plist-get +test-telegram-other-group :id))))
    (should-not (+test-telegram-bot-sent-to (plist-get +test-telegram-other-group :id)))))

(ert-deftest telegram-groups/added-by-you-how-to-link ()
  "Added by you: how to link it said there; made an admin: /link said."
  (+test-telegram-groups
    (+test-telegram-bot-membership +test-telegram-group "member")
    (+test-telegram-groups--wait-text +test-telegram-groups--id "turn this group's topics on")
    (+test-telegram-bot-membership +test-telegram-group "administrator" :old "member")
    (+test-telegram-groups--wait-text +test-telegram-groups--id "Now send /link")
    (should-not (+test-telegram-bot-calls-of "leaveChat"))))

(ert-deftest telegram-groups/removed-unlinked ()
  "Removed from the crew's group: unlinked, said; unable to write there
\(403): unlinked."
  (+test-telegram-groups
    (let (warned)
      (cl-letf (((symbol-function 'display-warning) (lambda (_type text &rest _) (push text warned))))
        (+test-telegram-groups--link)
        (+test-telegram-bot-membership +test-telegram-group "kicked" :old "administrator")
        (+test-telegram-wait (lambda () (not (+my/telegram-group "/proj/"))) "unlinked")
        (should (string-search "no longer in crew · proj's group" (car warned)))
        (+test-telegram-groups--link)
        (push '("sendMessage" . (:ok nil :error_code 403 :description "Forbidden: bot was kicked from the supergroup chat"))
              +test-telegram-bot-replies)
        (+my/telegram-bot-send "hello?" :chat +test-telegram-groups--id)
        (+test-telegram-wait (lambda () (not (+my/telegram-group "/proj/"))) "unlinked on a 403")))))

(ert-deftest telegram-groups/forgotten-with-the-bot ()
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (cl-letf (((symbol-function 'y-or-n-p) (lambda (&rest _) t)))
      (+my/telegram-bot-forget))
    (should-not (file-exists-p +my/telegram-groups-file))
    (should-not (+my/telegram-group "/proj/"))))

;; ====== THE OLD PINS ======

(defun +test-telegram-groups--old-pin-edit ()
  "The edit of the old card Telegram wouldn't delete (message 503), if
made: its params."
  (seq-find (lambda (params) (equal (plist-get params :message_id) 503))
            (+test-telegram-bot-calls-of "editMessageText")))

(ert-deftest telegram-groups/old-pins-gone-once ()
  "A link kept with its old pinned board and cards: as the bot starts,
each deleted; one Telegram won't delete, unpinned and left saying it's
no longer updated; one deleted already, nothing more; then dropped from
the link, never tried again."
  (+test-telegram-groups
    (+test-telegram-groups--link)
    (let ((link (assoc "/proj/" (+my/telegram-groups--read))))
      (setcdr link (append (cdr link) (list :board '(:message 501 :pin-said nil)
                                            :cards '(("ada" :thread 7 :message 502) ("ken" :thread 8 :message 503)))))
      (+my/telegram-groups--save))
    (setq +test-telegram-bot-pinned (list (cons +test-telegram-groups--id 503)))
    (push (cons "deleteMessage"
                (lambda (params)
                  (pcase (plist-get params :message_id)
                    (503 '(:ok nil :error_code 400 :description "Bad Request: message can't be deleted for everyone"))
                    (502 '(:ok nil :error_code 400 :description "Bad Request: message to delete not found"))
                    (_ '(:ok t :result t)))))
          +test-telegram-bot-replies)
    ;; Emacs restarted: the links read from the file.
    (setq +my/telegram-groups--read nil
          +my/telegram-groups--links nil)
    (+my/telegram-bot-stop)
    (+my/telegram-bot-start)
    (+test-telegram-wait (lambda () (+test-telegram-groups--old-pin-edit)) "the one not deleted said")
    (should (equal (mapcar (lambda (params) (plist-get params :message_id)) (+test-telegram-bot-calls-of "deleteMessage"))
                   '(501 502 503)))
    (+test-telegram-settle 0.1)
    (should (equal (+test-telegram-bot-calls-of "unpinChatMessage")
                   (list (list :chat_id +test-telegram-groups--id :message_id 503))))
    (should-not (seq-find (lambda (params) (equal (plist-get params :message_id) 502))
                          (+test-telegram-bot-calls-of "editMessageText")))
    (should-not +test-telegram-bot-pinned)
    (let ((edit (+test-telegram-groups--old-pin-edit)))
      (should (equal (plist-get edit :chat_id) +test-telegram-groups--id))
      (should (string-prefix-p "No longer updated: /status" (plist-get edit :text)))
      (should-not (plist-get edit :reply_markup)))
    ;; Dropped from the link, in its file too; the rest kept.
    (setq +my/telegram-groups--read nil
          +my/telegram-groups--links nil)
    (let ((kept (cdr (assoc "/proj/" (+my/telegram-groups--read)))))
      (should (equal (plist-get kept :chat) +test-telegram-groups--id))
      (should-not (plist-member kept :board))
      (should-not (plist-member kept :cards)))
    ;; Started again: nothing more.
    (+my/telegram-bot-stop)
    (+my/telegram-bot-start)
    (+test-telegram-settle 0.2)
    (should (= (length (+test-telegram-bot-calls-of "deleteMessage")) 3))))
