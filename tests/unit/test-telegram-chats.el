;;; tests/unit/test-telegram-chats.el -*- lexical-binding: t; -*-
;; config/telegram/chats.el with config/tiling, on the stand-in Telegram
;; (tests/helper-telegram.el): SPC o m the chat list in a new pane (telega
;; started first), a chat beside it in a pane of its own, the next chat in
;; that pane (the first one its tab), SPC o M a chat by name; the keys; a
;; file saved to Downloads.

(+test-load "config/emacs" "config/tiling" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defvar telega-root-buffer-name)
(defvar telega-msg-save-dir)
(defvar telega-chat--display-buffer-action)

(defmacro +test-telegram-chats (&rest body)
  "BODY on the stand-in Telegram, from one window on notes.txt, tiling's
tall strategy, every application tiling knows chosen."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-with-reset
       (let ((+my/tiling-strategy 'tall)
             (+my/tiling-apps 'all)
             (this-command 'test))
         (switch-to-buffer (+test-buffer "notes.txt" "Notes.\n"))
         ,@body))))

(defun +test-telegram-chats--shown ()
  "The buffers shown, a pane each, in the frame's order."
  (mapcar (lambda (window) (buffer-name (window-buffer window))) (window-list nil 'nomini (frame-first-window))))

(defun +test-telegram-chats--chat-buffer (id)
  (telega-chatbuf--get-create (telega-chat-get id) 'no-history-load))

;; ====== THE CHAT LIST ======

(ert-deftest telegram-chats/the-list-in-a-new-pane ()
  "SPC o m: telega started (not running yet), its chat list in a new pane;
again: that pane."
  (+test-telegram-chats
    (+my/telegram-open)
    (should (+my/telegram-standin-requests-of "setTdlibParameters"))
    (should (equal (+test-telegram-chats--shown) (list "notes.txt" telega-root-buffer-name)))
    (should (eq (window-buffer (selected-window)) (get-buffer telega-root-buffer-name)))
    (select-window (car (window-list)))
    (+my/telegram-open)
    (should (= (length (window-list nil 'nomini)) 2))))

;; ====== CHATS ======

(ert-deftest telegram-chats/a-chat-in-its-pane-the-next-there-too ()
  "A chat opened from the list: a pane of its own beside it. The next one:
that pane, the first one its tab; the list's pane kept."
  (+test-telegram-chats
    (+test-telega-start)
    (+my/telegram-open)
    (let ((root (selected-window)))
      (telega-chat--pop-to-buffer (telega-chat-get 101) 'no-history-load)
      (let ((alice (+test-telegram-chats--chat-buffer 101)))
        (should (= (length (window-list nil 'nomini)) 3))
        (should (eq (window-buffer root) (get-buffer telega-root-buffer-name)))
        (let ((chat-window (get-buffer-window alice)))
          (should chat-window)
          (should-not (eq chat-window root))
          (select-window root)
          (telega-chat--pop-to-buffer (telega-chat-get 102) 'no-history-load)
          (should (= (length (window-list nil 'nomini)) 3))
          (should (eq (window-buffer chat-window) (+test-telegram-chats--chat-buffer 102)))
          (should (assq alice (window-prev-buffers chat-window)))
          (should (eq (window-buffer root) (get-buffer telega-root-buffer-name))))))))

(ert-deftest telegram-chats/a-new-pane-only-when-no-chat-is-shown ()
  (+test-telegram-chats
    (+test-telega-start)
    (with-current-buffer (+test-telegram-chats--chat-buffer 101)
      (should (+my/tiling-telegram-new-pane-p)))
    (switch-to-buffer (+test-telegram-chats--chat-buffer 101))
    (with-current-buffer (+test-telegram-chats--chat-buffer 102)
      (should-not (+my/tiling-telegram-new-pane-p)))
    ;; The chat shown itself: no other.
    (with-current-buffer (+test-telegram-chats--chat-buffer 101)
      (should (+my/tiling-telegram-new-pane-p)))))

(ert-deftest telegram-chats/a-chat-by-name ()
  "SPC o M: the chat picked, shown; telega not running yet: started, its
list shown, said."
  (+test-telegram-chats
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (+my/telegram-open-chat))
      (should (string-search "SPC o M again" (car said))))
    (should (member telega-root-buffer-name (+test-telegram-chats--shown)))
    (+test-telega-wait-chats)
    (cl-letf (((symbol-function 'telega-completing-read-chat) (lambda (&rest _) (telega-chat-get 102))))
      (+my/telegram-open-chat))
    (should (eq (window-buffer (selected-window)) (+test-telegram-chats--chat-buffer 102)))))

;; ====== KEYS AND SETTINGS ======

(ert-deftest telegram-chats/keys ()
  (should (eq (lookup-key doom-leader-map (kbd "o m")) #'+my/telegram-open))
  (should (eq (lookup-key doom-leader-map (kbd "o M")) #'+my/telegram-open-chat))
  (require 'telega-chat)
  (require 'evil)
  (let ((normal (evil-get-auxiliary-keymap telega-chat-mode-map 'normal)))
    (should (eq (lookup-key normal (kbd "C-j")) #'telega-msg-next))
    (should (eq (lookup-key normal (kbd "C-k")) #'telega-msg-previous))
    (should (eq (lookup-key normal (kbd "A")) #'+my/telegram-write))))

(ert-deftest telegram-chats/writing-from-anywhere-in-a-chat ()
  "A: the prompt (the chat's end), in insert state."
  (require 'evil)
  (with-temp-buffer
    (insert "A message.\nAnother.\n> ")
    (goto-char (point-min))
    (evil-local-mode 1)
    (evil-normal-state)
    (+my/telegram-write)
    (should (eobp))
    (should (eq evil-state 'insert))))

(ert-deftest telegram-chats/settings ()
  "A file saved from a message goes to Downloads; a chat shows where one is
shown already."
  (should (equal telega-msg-save-dir (expand-file-name "~/Downloads/")))
  (should (memq 'display-buffer-reuse-mode-window (car telega-chat--display-buffer-action)))
  (should (equal (alist-get 'mode (cdr telega-chat--display-buffer-action)) 'telega-chat-mode)))

(ert-deftest telegram-chats/org-links ()
  "Org links to chats: telega's ol-telega, once telega and Org are loaded."
  (require 'telega)
  (require 'org)
  (should (featurep 'ol-telega))
  (should (assoc "telega" org-link-parameters)))

(ert-deftest telegram-chats/what-a-message-says ()
  "Its text; a caption with what it is; a file's name, a sticker's emoji,
a poll's question; else what it is."
  (cl-flet ((says (content) (+my/telegram-message-text (list :@type "message" :content content))))
    (should (equal (says '(:@type "messageText" :text (:@type "formattedText" :text "Hello" :entities [])))
                   "Hello"))
    (should (equal (says '(:@type "messagePhoto" :caption (:@type "formattedText" :text "Our cat" :entities [])))
                   "Our cat (a photo)"))
    (should (equal (says '(:@type "messagePhoto" :caption (:@type "formattedText" :text "" :entities [])))
                   "a photo"))
    (should (equal (says '(:@type "messageDocument" :document (:file_name "report.pdf")))
                   "a file: report.pdf"))
    (should (equal (says '(:@type "messageSticker" :sticker (:emoji "👍"))) "a sticker: 👍"))
    (should (equal (says '(:@type "messagePoll" :poll (:question (:text "Lunch?")))) "a poll: Lunch?"))
    (should (equal (says '(:@type "messageVoiceNote")) "a voice note"))))

(ert-deftest telegram-chats/no-flycheck-in-telega ()
  "Flycheck never on in telega's buffers, its chat list and chats too (it
said it had no checker for telega-chat-mode); elsewhere as it was."
  (require 'flycheck)
  (require 'telega-chat)
  (should (equal flycheck-global-modes
                 '(not telega-root-mode telega-chat-mode telega-image-mode telega-webpage-mode)))
  ;; Buffers of their own: Flycheck never turns on in a temp one (its name
  ;; begins with a space).
  (let ((chat (+test-buffer "Maya")) (code (+test-buffer "notes.el")))
    (unwind-protect
        (progn
          (with-current-buffer chat
            (dolist (mode '(telega-root-mode telega-chat-mode))
              (setq major-mode mode)
              (should-not (flycheck-may-enable-mode))))
          (with-current-buffer code
            (emacs-lisp-mode)
            (should (flycheck-may-enable-mode))))
      (kill-buffer chat)
      (kill-buffer code))))
