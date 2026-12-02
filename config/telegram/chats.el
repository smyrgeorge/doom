;;; $DOOMDIR/config/telegram/chats.el -*- lexical-binding: t; -*-
;; Telegram's chat list and chats in panes (config/telegram.el, CHATS).
;; Loaded from config/telegram.el.

(defvar telega-root-buffer-name)
(declare-function telega "telega")
(declare-function telega-server-live-p "telega-server")
(declare-function telega-completing-read-chat "telega-completions")
(declare-function telega-chat--pop-to-buffer "telega-chat")
(declare-function evil-insert-state "evil-states")
(defvar telega-use-images)
(declare-function telega-ins--content "telega-ins")

;; THE CHAT LIST
(defun +my/telegram-open ()
  "Telegram's chat list (SPC o m), in its pane: a new one, where tiling puts
it, or the one showing it already. telega started first if it isn't (its
server not installed: said, with the way to install it)."
  (interactive)
  (require 'telega)
  (telega t)
  (pop-to-buffer telega-root-buffer-name))

;; A CHAT BY NAME
(defun +my/telegram-open-chat ()
  "A chat picked by name (SPC o M), shown. telega not running yet: started,
its chat list shown, to pick from once it's loaded."
  (interactive)
  (require 'telega)
  (if (not (telega-server-live-p))
      (progn (+my/telegram-open)
             (message "Telegram is starting: SPC o M again once its chats are there"))
    (telega-chat--pop-to-buffer (telega-completing-read-chat "Chat: "))))

;; WRITING
(defun +my/telegram-write ()
  "Write at the chat's prompt (A, on a message too): its end, in insert state."
  (interactive)
  (goto-char (point-max))
  (evil-insert-state))

;; WHAT A MESSAGE SAYS
(defconst +my/telegram-content-words
  '(("messagePhoto" . "a photo") ("messageVideo" . "a video") ("messageAnimation" . "a GIF")
    ("messageVoiceNote" . "a voice note") ("messageVideoNote" . "a video note")
    ("messageAudio" . "an audio file") ("messageDocument" . "a file") ("messageSticker" . "a sticker")
    ("messageLocation" . "a location") ("messageVenue" . "a place") ("messageContact" . "a contact")
    ("messagePoll" . "a poll") ("messageDice" . "a dice"))
  "What a message's content is, in words, by its TDLib type.")

(defun +my/telegram-message-text (msg)
  "What MSG says, plain: its text; a photo's or file's caption, with what it
is (\"a photo\"); a file's name, a sticker's emoji, a poll's question; else
as telega shows it; else \"a message\"."
  (let* ((content (plist-get msg :content))
         (type (plist-get content :@type))
         (word (cdr (assoc type +my/telegram-content-words)))
         (text (or (plist-get (plist-get content :text) :text)
                   (plist-get (plist-get content :caption) :text)))
         (text (and (stringp text) (not (string-empty-p (string-trim text))) (substring-no-properties text)))
         (detail (pcase type
                   ("messageDocument" (plist-get (plist-get content :document) :file_name))
                   ("messageAudio" (plist-get (plist-get content :audio) :title))
                   ("messageSticker" (plist-get (plist-get content :sticker) :emoji))
                   ("messagePoll" (plist-get (plist-get (plist-get content :poll) :question) :text)))))
    (cond ((and text word) (format "%s (%s)" text word))
          (text text)
          (word (if (and (stringp detail) (not (string-empty-p detail))) (format "%s: %s" word detail) word))
          (t (or (ignore-errors
                   (with-temp-buffer
                     (dlet ((telega-use-images nil))
                       (telega-ins--content msg))
                     (let ((shown (string-trim (buffer-substring-no-properties (point-min) (point-max)))))
                       (and (not (string-empty-p shown)) shown))))
                 "a message")))))
