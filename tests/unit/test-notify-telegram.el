;;; tests/unit/test-notify-telegram.el -*- lexical-binding: t; -*-
;; config/notify/telegram.el and config/telegram/modeline.el, on the stand-in
;; Telegram (tests/helper-telegram.el): a message telega would notify of
;; notifies, of its chat's kind (private, a mention in a group, another in a
;; group not muted); not a muted chat's (unless it mentions you), not one of
;; yours, not one older than a minute, not one read meanwhile; who, where,
;; what; a click shows it. The mode line's unread count. What the desktop
;; would show recorded; Emacs taken as not in front.

(+test-load "config/emacs" "config/notify" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar telega-notifications-delay)

(defvar +test-notify-telegram--shown nil
  "What `+my/os-notify' was asked to show, (TITLE BODY ON-CLICK), latest first.")

(defmacro +test-notify-telegram (&rest body)
  "BODY on the stand-in Telegram, telega started, Emacs not in front,
notifications on and shown at once (no delay), what's shown recorded."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-with-reset
       (let ((+test-notify-telegram--shown nil)
             (+my/notify-enabled t)
             (+my/notify-off nil))
         (cl-letf (((symbol-function '+my/notify-emacs-in-front-p) #'ignore)
                   ((symbol-function '+my/os-notify)
                    (lambda (title body &optional on-click)
                      (push (list title body on-click) +test-notify-telegram--shown)
                      t)))
           (+test-telega-start)
           (dlet ((telega-notifications-delay 0))
             ,@body))))))

(defun +test-notify-telegram--body ()
  (nth 1 (car +test-notify-telegram--shown)))

;; ====== THE KINDS ======

(ert-deftest notify-telegram/kinds ()
  (dolist (kind '(telegram-message telegram-mention telegram-chat))
    (should (assq kind +my/notify-kinds)))
  (should (memq #'+my/notify-telegram--message telega-chat-post-message-hook)))

(ert-deftest notify-telegram/a-private-chat ()
  "A private chat's message: who and what, titled Telegram."
  (+test-notify-telegram
    (+my/telegram-standin-message 101 "Are you coming tonight?" :sender 101)
    (should (equal (caar +test-notify-telegram--shown) "Telegram"))
    (should (string-prefix-p "Alice: " (+test-notify-telegram--body)))
    (should (string-search "Are you coming tonight?" (+test-notify-telegram--body)))))

(ert-deftest notify-telegram/a-mention-in-a-group ()
  "A group's message mentioning you: telegram-mention, who in which group."
  (+test-notify-telegram
    (let ((+my/notify-off '(telegram-chat)))
      (+my/telegram-standin-message -1001 "@me what do you think?" :sender 102 :mention t)
      (should (string-prefix-p "Bob in Emacs people: " (+test-notify-telegram--body))))))

(ert-deftest notify-telegram/another-group-message ()
  "A group's message, not mentioning you, the group not muted:
telegram-chat; that kind off: none."
  (+test-notify-telegram
    (+my/telegram-standin-message -1001 "Anyone here?" :sender 102)
    (should (string-prefix-p "Bob in Emacs people: " (+test-notify-telegram--body)))
    (setq +test-notify-telegram--shown nil)
    (let ((+my/notify-off '(telegram-chat)))
      (+my/telegram-standin-message -1001 "Hello?" :sender 102))
    (should-not +test-notify-telegram--shown)))

;; ====== NOT NOTIFIED ======

(ert-deftest notify-telegram/not-a-muted-chat-s-unless-a-mention ()
  (+test-notify-telegram
    (+my/telegram-standin-add-chat (+my/telegram-standin-chat -2002 "Noisy" :type 'group :muted t))
    (+my/telegram-standin-message -2002 "chatter" :sender 102)
    (should-not +test-notify-telegram--shown)
    (+my/telegram-standin-message -2002 "@me look" :sender 102 :mention t)
    (should (string-prefix-p "Bob in Noisy: " (+test-notify-telegram--body)))))

(ert-deftest notify-telegram/not-yours-nor-an-old-one ()
  (+test-notify-telegram
    (+my/telegram-standin-message 101 "Mine" :outgoing t)
    (+my/telegram-standin-message 101 "From an hour ago" :sender 101 :date (- (truncate (float-time)) 3600))
    (should-not +test-notify-telegram--shown)))

(ert-deftest notify-telegram/not-in-front ()
  "Emacs in front: nothing shown (config/notify's rule)."
  (+test-notify-telegram
    (cl-letf (((symbol-function '+my/notify-emacs-in-front-p) (lambda () t)))
      (+my/telegram-standin-message 101 "Hi" :sender 101))
    (should-not +test-notify-telegram--shown)))

(ert-deftest notify-telegram/not-one-read-meanwhile ()
  "Read on another device during telega's delay: not shown."
  (+test-notify-telegram
    (dlet ((telega-notifications-delay 0.05))
      (let ((message (+my/telegram-standin-message 101 "Read on the phone" :sender 101)))
        (+my/telegram-standin-event (list :@type "updateChatReadInbox" :chat_id 101
                                  :last_read_inbox_message_id (plist-get message :id) :unread_count 0))
        (+test-telegram-settle 0.2)))
    (should-not +test-notify-telegram--shown)))

(ert-deftest notify-telegram/no-preview-when-the-chat-hides-them ()
  (+test-notify-telegram
    (+my/telegram-standin-event '(:@type "updateChatNotificationSettings" :chat_id 101
                                 :notification_settings
                                 (:@type "chatNotificationSettings" :use_default_mute_for nil :mute_for 0
                                         :use_default_sound t :sound_id "0"
                                         :use_default_show_preview nil :show_preview nil)))
    (+my/telegram-standin-message 101 "A secret" :sender 101)
    (should (equal (+test-notify-telegram--body) "Alice: a new message"))))

(ert-deftest notify-telegram/a-click-shows-the-message ()
  (+test-notify-telegram
    (let ((message (+my/telegram-standin-message 101 "Look" :sender 101))
          shown)
      (cl-letf (((symbol-function 'telega-chat--goto-msg)
                 (lambda (chat id &rest _) (setq shown (list (plist-get chat :id) id))))
                ((symbol-function 'select-frame-set-input-focus) #'ignore))
        (funcall (nth 2 (car +test-notify-telegram--shown))))
      (should (equal shown (list 101 (plist-get message :id)))))))

;; ====== THE MODE LINE ======

(ert-deftest notify-telegram/mode-line ()
  "While telega runs: the chats mentioning you, the chats unread; nothing
when nothing is, nor once it stops; off with +my/telegram-mode-line."
  (+test-telegram-with
    (+test-telega-start)
    (+my/telegram-update-mode-line)
    (should (equal +my/telegram--mode-line ""))
    (+my/telegram-standin-event '(:@type "updateUnreadChatCount" :chat_list (:@type "chatListMain")
                                 :total_count 3 :unread_count 2 :unread_unmuted_count 2
                                 :marked_as_unread_count 0 :marked_as_unread_unmuted_count 0))
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram 2 "))
    (+my/telegram-standin-event '(:@type "updateChatUnreadMentionCount" :chat_id -1001 :unread_mention_count 1))
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @1 2 "))
    (should (memq '+my/telegram--mode-line global-mode-string))
    (let ((+my/telegram-mode-line nil))
      (+my/telegram-update-mode-line)
      (should (equal +my/telegram--mode-line "")))
    ;; Its chat list killed, as you would: gone at once, its server's
    ;; process not seen exiting yet.
    (+my/telegram-update-mode-line)
    (should-not (equal +my/telegram--mode-line ""))
    (let ((kill-buffer-query-functions nil))
      (kill-buffer telega-root-buffer-name))
    (should (equal +my/telegram--mode-line ""))))

(ert-deftest notify-telegram/mode-line-mentions ()
  "The chats mentioning you: those telega starts with, one it gets later, one
an update says mentions you; one whose mentions are read gone."
  (+test-telegram-with
    (+my/telegram-standin-add-chat (+my/telegram-standin-chat -2002 "Noisy" :type 'group :mentions 2))
    (+test-telega-start)
    ;; Its chats may still be coming (the start waits for the first).
    (+test-telegram-wait (lambda () (equal (substring-no-properties +my/telegram--mode-line) " Telegram @1 "))
                         "the mode line's mention at start")
    (+my/telegram-standin-add-chat (+my/telegram-standin-chat -2003 "Quiet" :type 'group :mentions 1))
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @2 "))
    (+my/telegram-standin-event '(:@type "updateChatUnreadMentionCount" :chat_id -1001 :unread_mention_count 3))
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @3 "))
    (+my/telegram-standin-event '(:@type "updateMessageMentionRead" :chat_id -2002 :message_id 1
                                 :unread_mention_count 0))
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @2 "))
    ;; Counted over all chats again (telega ready, its chats fetched): the same.
    (clrhash +my/telegram--mention-chats)
    (+my/telegram--count-mentions-h)
    (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @2 "))
    ;; telega killed: forgotten, not shown again by its next start's updates.
    (let ((kill-buffer-query-functions nil))
      (kill-buffer telega-root-buffer-name))
    (should (zerop (hash-table-count +my/telegram--mention-chats)))))

(ert-deftest notify-telegram/mode-line-redrawn-only-on-a-change ()
  "An update leaving the text as it was redraws no mode line; neither counts
over all chats (doom-ijuj.28)."
  (+test-telegram-with
    (+test-telega-start)
    (let ((redrawn 0))
      (cl-letf (((symbol-function 'force-mode-line-update) (lambda (&rest _) (cl-incf redrawn)))
                ((symbol-function 'telega-filter-chats) (lambda (&rest _) (error "All chats filtered"))))
        (dotimes (_ 2)
          (+my/telegram-standin-event '(:@type "updateUnreadChatCount" :chat_list (:@type "chatListMain")
                                       :total_count 3 :unread_count 2 :unread_unmuted_count 2
                                       :marked_as_unread_count 0 :marked_as_unread_unmuted_count 0)))
        (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram 2 "))
        (should (= redrawn 1))
        (dotimes (_ 2)
          (+my/telegram-standin-event '(:@type "updateChatUnreadMentionCount" :chat_id -1001 :unread_mention_count 1)))
        (should (equal (substring-no-properties +my/telegram--mode-line) " Telegram @1 2 "))
        (should (= redrawn 2))))))

(ert-deftest notify-telegram/a-photo-without-a-caption ()
  "What isn't text said as telega shows it; the sender once."
  (+test-notify-telegram
    (let ((msg (+my/telegram-standin-new-message -1001 "" :sender 102)))
      (setq msg (plist-put msg :content '(:@type "messagePhoto"
                                                 :photo (:@type "photo" :has_stickers nil :minithumbnail nil :sizes [])
                                                 :caption (:@type "formattedText" :text "" :entities [])
                                                 :show_caption_above_media nil :has_spoiler nil :is_secret nil)))
      (push msg (alist-get -1001 +my/telegram-standin-messages))
      (+my/telegram-standin-event (list :@type "updateNewMessage" :message msg))
      (let ((body (+test-notify-telegram--body)))
        (should (string-prefix-p "Bob in Emacs people: " body))
        (should-not (string-search "Bob: " body))
        (should (equal body "Bob in Emacs people: a photo"))))))

(ert-deftest notify-telegram/never-the-bot-s-chat ()
  "The bot's chat (Agent workspace Telegram's bot, its id 777000): what it
says is Emacs's own, shown there already: never notified."
  (+test-notify-telegram
    (cl-letf (((symbol-function 'agent-workspace-telegram-bot-id) (lambda () 777000)))
      (+my/telegram-standin-add-chat (+my/telegram-standin-chat 777000 "Emacs" :user-id 777000))
      (+my/telegram-standin-message 777000 "Claude · doom wants to run npm install" :sender 777000)
      (should-not +test-notify-telegram--shown)
      (+my/telegram-standin-message 101 "But this one" :sender 101)
      (should +test-notify-telegram--shown))))
