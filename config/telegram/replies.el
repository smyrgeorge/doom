;;; $DOOMDIR/config/telegram/replies.el -*- lexical-binding: t; -*-
;; A session's answer to what you wrote it from Telegram, back there
;; (config/telegram.el, ANSWERING FROM TELEGRAM). Loaded from
;; config/telegram.el.
;;
;; Your message from Telegram made a session's prompt (`+my/telegram--prompt':
;; a reply, its topic, /to): once it's submitted (at once, or after the turn
;; it waited behind), that turn answers you. Its text is collected as it
;; streams (agent-shell's agent-message-chunk), a new part at each tool call;
;; when the turn ends, its last part (what it said after its last tool call)
;; goes back to you, from the session (its topic, else labelled): a reply to
;; it reaches the session again. Stopped (an error, cancelled, too long):
;; said instead, or after.

(declare-function agent-shell-subscribe-to "agent-shell")

(defvar-local +my/telegram--asked nil
  "Your Telegram messages to this session not submitted yet, oldest first.")
(defvar-local +my/telegram--answering nil
  "While this session's turn answers your Telegram message: its text, a part
per tool call, the latest first.")
(defvar-local +my/telegram--replies-watched nil
  "Non-nil once this session's turns are watched for your Telegram messages.")

(defun +my/telegram-replies-asked (buffer text)
  "You sent BUFFER's session TEXT from Telegram: the turn it starts answers
you there."
  (with-current-buffer buffer
    (setq +my/telegram--asked (append +my/telegram--asked (list (string-trim text))))
    (unless +my/telegram--replies-watched
      ;; Not watched (agent-shell refusing): its answer stays in Emacs, the
      ;; prompt still sent.
      (condition-case err
          (progn
            (dolist (watch `((input-submitted . +my/telegram--replies-submitted)
                             (agent-message-chunk . +my/telegram--replies-chunk)
                             (tool-call-update . +my/telegram--replies-tool)
                             (turn-complete . +my/telegram--replies-done)
                             (error . +my/telegram--replies-failed)))
              (let ((handler (cdr watch)))
                (agent-shell-subscribe-to :shell-buffer buffer :event (car watch)
                                          :on-event (lambda (event) (funcall handler buffer event)))))
            (setq +my/telegram--replies-watched t))
        (error (message "Telegram: %s's answers won't come back to Telegram (%s)"
                        (buffer-name buffer) (error-message-string err)))))))

(defun +my/telegram--replies-submitted (buffer event)
  "BUFFER's session got a prompt (EVENT): one of your Telegram messages, its
turn answers you."
  (let ((prompt (string-trim (or (map-nested-elt event '(:data :prompt)) ""))))
    (with-current-buffer buffer
      (when-let* ((asked (seq-find (lambda (text) (string-search text prompt)) +my/telegram--asked)))
        (setq +my/telegram--asked (remove asked +my/telegram--asked)
              +my/telegram--answering (list ""))))))

(defun +my/telegram--replies-chunk (buffer event)
  "A piece of BUFFER's session's answer (EVENT): kept, while it answers you."
  (with-current-buffer buffer
    (when-let* ((text (map-nested-elt event '(:data :text-chunk))))
      (when (and +my/telegram--answering (stringp text))
        (setcar +my/telegram--answering (concat (car +my/telegram--answering) text))))))

(defun +my/telegram--replies-tool (buffer _event)
  "BUFFER's session runs a tool: what it says next is a new part."
  (with-current-buffer buffer
    (when (and +my/telegram--answering
               (not (string-empty-p (string-trim (car +my/telegram--answering)))))
      (push "" +my/telegram--answering))))

(defun +my/telegram--replies-send (buffer text)
  (when (+my/telegram-bot-paired-p)
    (+my/telegram-bot-send text :session buffer :about (list :session buffer))))

(defun +my/telegram--replies-done (buffer event)
  "BUFFER's session's turn ended (EVENT): answering you, its last part sent
to you; stopped, said."
  (with-current-buffer buffer
    (when +my/telegram--answering
      (let ((said (seq-find (lambda (part) (not (string-empty-p part)))
                            (mapcar #'string-trim +my/telegram--answering)))
            (stopped (pcase (map-nested-elt event '(:data :stop-reason))
                       ((or 'nil "end_turn") nil)
                       ("cancelled" "Cancelled.")
                       ("max_tokens" "Stopped: the answer was too long.")
                       ("max_turn_requests" "Stopped: too many steps.")
                       ("refusal" "Stopped: it refused.")
                       (reason (format "Stopped (%s)." reason)))))
        (setq +my/telegram--answering nil)
        (+my/telegram--replies-send
         buffer (cond ((and said stopped) (format "%s\n\n%s" said stopped))
                      (said)
                      (stopped)
                      (t "Done (it said nothing).")))))))

(defun +my/telegram--replies-failed (buffer event)
  "BUFFER's session stopped on an error (EVENT) while answering you: said."
  (with-current-buffer buffer
    (when +my/telegram--answering
      (setq +my/telegram--answering nil)
      (let ((message (map-nested-elt event '(:data :message))))
        (+my/telegram--replies-send
         buffer (if (and (stringp message) (not (string-empty-p (string-trim message))))
                    (format "Stopped on an error: %s" (car (split-string (string-trim message) "\n")))
                  "Stopped on an error."))))))
