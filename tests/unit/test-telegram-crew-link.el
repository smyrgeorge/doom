;;; tests/unit/test-telegram-crew-link.el -*- lexical-binding: t; -*-
;; A crew linked to a group in one tap (config/telegram/crew-link.el), on
;; the stand-in Telegram (tests/helper-telegram.el), the bot paired: M-x
;; +my/telegram-crew-link's link (startgroup with a code, the bot's admin
;; rights) shown and sent to your chat as a button; /start CODE from you in
;; the group: that crew linked, no "send /link" hint, the group's name
;; left alone, the link's message settled, its buffer closed. A code used,
;; replaced or expired: said. Topics off, the bot no admin: said, Check
;; again links once fixed; a basic group made a supergroup: followed. A
;; linked group renamed in Telegram, or /link sent there again: its title
;; kept.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-crew-link (&rest body)
  "BODY on the stand-in Telegram, the bot paired, crews open in /proj/ and
/other/."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((inhibit-message t))
       (cl-letf (((symbol-function 'agent-workspace-crews) (lambda () '("/proj/" "/other/")))
                 ((symbol-function 'agent-workspace-agents) #'ignore)
                 ((symbol-function 'agent-workspace-project) #'ignore))
         (provide 'agent-workspace-core)
         ,@body))))

(defconst +test-crew-link--id (plist-get +test-telegram-group :id))

(defun +test-crew-link--start (project)
  "M-x +my/telegram-crew-link for PROJECT: the link it shows (not popped
up)."
  (let (link)
    (cl-letf (((symbol-function 'pop-to-buffer)
               (lambda (buffer &rest _)
                 (with-current-buffer buffer
                   (goto-char (point-min))
                   (re-search-forward "https://t\\.me/[^ \n]+")
                   (setq link (match-string 0))))))
      (+my/telegram-crew-link project))
    link))

(defun +test-crew-link--code (link)
  "The code LINK carries."
  (and (string-match "startgroup=\\([A-Za-z0-9_-]+\\)" link) (match-string 1 link)))

(defun +test-crew-link--texts (chat)
  "The texts the bot sent to CHAT (an id), oldest first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to chat)))

(defun +test-crew-link--wait-text (chat regexp)
  "Wait until the bot sent CHAT a text matching REGEXP."
  (+test-telegram-wait (lambda () (seq-some (lambda (text) (string-match-p regexp text))
                                            (+test-crew-link--texts chat)))
                       regexp))

(defun +test-crew-link--wait-edit (regexp)
  "Wait until the bot edited a message to a text matching REGEXP."
  (+test-telegram-wait (lambda () (seq-some (lambda (params) (string-match-p regexp (plist-get params :text)))
                                            (+test-telegram-bot-calls-of "editMessageText")))
                       regexp))

(defun +test-crew-link--press (chat label)
  "Press LABEL on the last message with buttons the bot sent to CHAT."
  (let* ((params (car (last (seq-filter (lambda (params) (plist-get params :reply_markup))
                                        (+test-telegram-bot-sent-to chat)))))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (should button)
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id)
                              :chat (+test-telegram-bot--chat (list :chat_id chat)))
    (+test-telegram-settle 0.1)))

(defun +test-crew-link--linked (project chat)
  "Wait until PROJECT's crew is linked to group CHAT (its id)."
  (+test-telegram-wait (lambda () (equal (+my/telegram-group project) chat)) "linked"))

;; ====== IN ONE TAP ======

(ert-deftest telegram-crew-link/linked-in-one-tap ()
  "The link: the bot's, a code, its admin right (Manage Topics alone); in
your chat with the bot as a button. Added by you, the bot says nothing;
/start CODE there: linked, the group's name left alone, the message
settled, the buffer closed. The code again: used."
  (+test-crew-link
    (let* ((link (+test-crew-link--start "/proj/"))
           (code (+test-crew-link--code link)))
      (should (string-match-p "\\`https://t\\.me/stand_in_emacs_bot\\?startgroup=[A-Za-z0-9_-]\\{32\\}&admin=manage_topics\\+pin_messages\\'"
                              link))
      (should (get-buffer "*Telegram: link a crew*"))
      (+test-crew-link--wait-text 4242 "Link crew · proj to a group")
      (should (equal (plist-get (car (last (+test-telegram-bot-sent-to 4242))) :reply_markup)
                     (list :inline_keyboard (list (list (list :text "Pick a group" :url link))))))
      (+test-telegram-bot-membership +test-telegram-group "administrator")
      (+test-telegram-bot-message (format "/start@stand_in_emacs_bot %s" code) :chat +test-telegram-group)
      (+test-crew-link--linked "/proj/" +test-crew-link--id)
      (+test-crew-link--wait-text +test-crew-link--id "Linked to crew · proj: its agents come here")
      (should-not (seq-some (lambda (text) (string-search "/link" text)) (+test-crew-link--texts +test-crew-link--id)))
      (+test-crew-link--wait-edit "✓ Linked to Crew proj")
      (should-not (get-buffer "*Telegram: link a crew*"))
      (should-not (+test-telegram-bot-calls-of "setChatTitle"))
      (should (equal (+my/telegram-group-title "/proj/") "Crew proj"))
      (+test-telegram-bot-message (format "/start %s" code) :chat +test-telegram-other-group)
      (+test-crew-link--wait-text (plist-get +test-telegram-other-group :id) "That link was used, or replaced")
      (should-not (+my/telegram-group-crew (plist-get +test-telegram-other-group :id))))))

(ert-deftest telegram-crew-link/a-code-replaced-or-expired ()
  "A new link replaces the one before (its message says so); an expired
one: said. Nothing linked."
  (+test-crew-link
    (let ((first (+test-crew-link--code (+test-crew-link--start "/proj/")))
          (second (+test-crew-link--code (+test-crew-link--start "/other/"))))
      (+test-crew-link--wait-edit "replaced by a new link")
      (+test-telegram-bot-message (format "/start %s" first) :chat +test-telegram-group)
      (+test-crew-link--wait-text +test-crew-link--id "That link was used, or replaced")
      (plist-put +my/telegram-crew-link--waiting :until (time-subtract nil 1))
      (+test-telegram-bot-message (format "/start %s" second) :chat +test-telegram-group)
      (+test-crew-link--wait-text +test-crew-link--id "That link expired")
      (should-not (+my/telegram-groups--read)))))

(ert-deftest telegram-crew-link/not-ready-check-again ()
  "Topics off and the bot no admin: both said; Check again with topics on:
the admin said; then ready: linked."
  (let ((group (list :id -1001700 :type "supergroup" :title "New" :is_forum nil)))
    (+test-crew-link
      (let ((+test-telegram-bot-groups (cons group +test-telegram-bot-groups))
            (+test-telegram-bot-member '(:status "member")))
        (+test-telegram-bot-message (format "/start %s" (+test-crew-link--code (+test-crew-link--start "/proj/")))
                                    :chat group)
        (+test-crew-link--wait-text -1001700 "Almost: turn its topics on.*; make me an admin with Manage Topics")
        (plist-put group :is_forum t)
        (+test-crew-link--press -1001700 "Check again")
        (+test-crew-link--wait-text -1001700 "Almost: make me an admin")
        (should-not (+my/telegram-group "/proj/"))
        (setq +test-telegram-bot-member '(:status "administrator" :can_manage_topics t))
        (+test-crew-link--press -1001700 "Check again")
        (+test-crew-link--linked "/proj/" -1001700)))))

(ert-deftest telegram-crew-link/a-basic-group-made-a-supergroup ()
  "In a basic group (the bot its admin): only its topics said; turned on,
Telegram makes it a supergroup, a new id: followed, linked there."
  (let ((basic (list :id -4001 :type "group" :title "Basic"))
        (super (list :id -1001800 :type "supergroup" :title "Basic" :is_forum t)))
    (+test-crew-link
      (let ((+test-telegram-bot-groups (append (list basic super) +test-telegram-bot-groups))
            (+test-telegram-bot-member '(:status "administrator")))
        (+test-telegram-bot-message (format "/start %s" (+test-crew-link--code (+test-crew-link--start "/proj/")))
                                    :chat basic)
        (+test-crew-link--wait-text -4001 "\\`Almost: turn its topics on (its settings: Topics)\\. Then")
        (setq +test-telegram-bot-member '(:status "administrator" :can_manage_topics t))
        (+test-telegram-bot-message nil :chat basic :extra (list :migrate_to_chat_id -1001800))
        (+test-crew-link--linked "/proj/" -1001800)
        (should-not +my/telegram-crew-link--groups)))))

;; ====== ITS TITLE KEPT ======

(ert-deftest telegram-crew-link/a-linked-group-s-title-kept ()
  "A linked group renamed in Telegram: its new title kept; /link sent there
again: its title as it is now."
  (+test-crew-link
    (+test-telegram-bot-message (format "/start %s" (+test-crew-link--code (+test-crew-link--start "/proj/")))
                                :chat +test-telegram-group)
    (+test-crew-link--linked "/proj/" +test-crew-link--id)
    (+test-telegram-bot-message nil :chat +test-telegram-group :extra (list :new_chat_title "Renamed"))
    (+test-telegram-wait (lambda () (equal (+my/telegram-group-title "/proj/") "Renamed")) "renamed")
    (+test-telegram-bot-message "/link" :chat (plist-put (copy-sequence +test-telegram-group) :title "Again"))
    (+test-crew-link--wait-text +test-crew-link--id "which crew")
    (+test-crew-link--press +test-crew-link--id "crew · proj")
    (+test-telegram-wait (lambda () (equal (+my/telegram-group-title "/proj/") "Again")) "its title now")
    (should (equal (+my/telegram-group "/proj/") +test-crew-link--id))))
