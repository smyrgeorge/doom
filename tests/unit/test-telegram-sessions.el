;;; tests/unit/test-telegram-sessions.el -*- lexical-binding: t; -*-
;; config/telegram/sessions.el: which agent a message is from. A session's
;; marker (the first no other live session has, kept for its life), its
;; label (marker, title, project: left out when the title says it), the
;; sessions numbered in the order they first reached you; the label on top
;; of a message sent with :session (bold), kept by its edits; /to N, on the
;; stand-in Telegram (tests/helper-telegram.el).

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defmacro +test-telegram-sessions (names &rest body)
  "BODY with sessions named NAMES (fake agent-shell buffers, each in a
project folder of its own, shop-N), bound as `sessions'; killed after."
  (declare (indent 1))
  `(let ((sessions (seq-map-indexed
                    (lambda (name index)
                      (let ((buffer (+test-buffer name))
                            (dir (file-name-as-directory (make-temp-file (+test-tmp-file (format "telegram/shop%d-" index)) t))))
                        (make-directory (expand-file-name ".git" dir))
                        (with-current-buffer buffer
                          (setq major-mode 'agent-shell-mode
                                default-directory dir))
                        buffer))
                    ,names)))
     (unwind-protect (progn ,@body)
       (mapc #'kill-buffer sessions))))

(defun +test-telegram-sessions--project (buffer)
  (file-name-nondirectory (directory-file-name (buffer-local-value 'default-directory buffer))))

;; ====== MARKERS ======

(ert-deftest telegram-sessions/markers-unique-and-kept ()
  "The first marker no other live session has; kept for the session's life;
one ended: its marker given again."
  (+test-telegram-sessions '("Claude" "Claude<2>" "Codex")
    (pcase-let ((`(,a ,b ,c) sessions)
                (`(,first ,second ,third) +my/telegram-markers))
      (should (equal (+my/telegram-session-marker a) first))
      (should (equal (+my/telegram-session-marker b) second))
      (should (equal (+my/telegram-session-marker a) first))
      (kill-buffer b)
      (should (equal (+my/telegram-session-marker c) second))
      ;; Its mode set again (agent-shell restarting it): kept.
      (with-current-buffer a (kill-all-local-variables) (setq major-mode 'agent-shell-mode))
      (should (equal (+my/telegram-session-marker a) first))
      (ignore third))))

(ert-deftest telegram-sessions/markers-all-taken ()
  "More sessions than markers: one given again, in turn."
  (let ((+my/telegram-markers '("🟣" "🔵")))
    (+test-telegram-sessions '("a" "b" "c")
      (should (equal (mapcar #'+my/telegram-session-marker sessions) '("🟣" "🔵" "🟣"))))))

;; ====== LABELS ======

(ert-deftest telegram-sessions/label ()
  "MARKER TITLE · PROJECT; the project left out when the title says it."
  (+test-telegram-sessions '("Claude" "Claude Agent @ shop")
    (pcase-let ((`(,a ,b) sessions))
      (should (equal (+my/telegram-session-label a)
                     (format "🟣 Claude · %s" (+test-telegram-sessions--project a))))
      (should (string-prefix-p "shop" (+test-telegram-sessions--project b)))
      (with-current-buffer b (setq default-directory (file-name-as-directory (make-temp-file (+test-tmp-file "telegram/shop") t))))
      (with-current-buffer b
        (rename-buffer (format "Claude Agent @ %s" (+test-telegram-sessions--project b)) t))
      (should (equal (+my/telegram-session-label b) (format "🔵 %s" (buffer-name b)))))))

(ert-deftest telegram-sessions/numbered-in-the-order-first-seen ()
  "Numbered in the order they first reached you; never seen, after."
  (+test-telegram-sessions '("one" "two" "three")
    (pcase-let ((`(,one ,two ,three) sessions))
      (+my/telegram-session-marker three)
      (+my/telegram-session-marker one)
      (should (equal (seq-take (+my/telegram-sessions) 2) (list three one)))
      (should (eq (+my/telegram-session-numbered 1) three))
      (should (eq (+my/telegram-session-numbered 3) two))
      (should-not (+my/telegram-session-numbered 0))
      (should-not (+my/telegram-session-numbered 9)))))

;; ====== ON A MESSAGE ======

(ert-deftest telegram-sessions/label-on-top-kept-by-edits ()
  "Sent with :session: its label in bold on top (escaped), the text under
it; a photo's caption too; an edit keeps it; without one, no label."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (+test-telegram-sessions '("Claude <dev>")
      (let* ((session (car sessions))
             (label (+my/telegram-session-label session))
             (handle (+my/telegram-bot-send "Deploy **now**?" :session session :buttons '(("Yes")))))
        (+test-telegram-wait (lambda () +test-telegram-bot-sent) "sent")
        (should (equal (plist-get (+test-telegram-bot-last-sent) :text)
                       (format "<b>%s</b>\nDeploy <b>now</b>?" (replace-regexp-in-string "<dev>" "&lt;dev&gt;" label))))
        (should (equal (+my/telegram-bot-handle-text handle) "Deploy **now**?"))
        (+test-telegram-wait (lambda () (plist-get (gethash handle +my/telegram-bot--handles) :message-id)) "its id")
        (+my/telegram-bot-edit handle "Deployed")
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
        (should (string-match-p "\\`<b>🟣 Claude &lt;dev&gt; · [^<]+</b>\nDeployed\\'"
                                (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))
        (let ((photo (make-temp-file (+test-tmp-file "telegram/shot-") nil ".png")))
          (+my/telegram-bot-send "" :photo photo :session session)
          (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "sendPhoto")) "the photo")
          (should (string-prefix-p "<b>🟣 Claude" (plist-get (car (+test-telegram-bot-calls-of "sendPhoto")) :caption))))
        (+my/telegram-bot-say "plain")
        (+test-telegram-wait (lambda () (equal (plist-get (+test-telegram-bot-last-sent) :text) "plain")) "plain")))))

;; ====== /TO N ======

(ert-deftest telegram-sessions/to-by-number ()
  "/to N TEXT: the Nth session in /status gets it; no such number: said."
  (+test-telegram-with
    (+test-telegram-bot-paired)
    (+test-telegram-sessions '("Claude" "Claude<2>")
      (let ((+my/telegram-control 'prompt)
            prompted)
        (cl-letf (((symbol-function '+my/telegram--prompt) (lambda (buffer text) (push (list buffer text) prompted))))
          (should (string-match-p "1\\. 🟣 Claude · [^:]+: idle\n2\\. 🔵 Claude<2> · [^:]+: idle"
                                  (+my/telegram-status-text nil)))
          (+test-telegram-bot-message "/to 2 run the tests")
          (+test-telegram-wait (lambda () prompted) "prompted")
          (should (equal prompted (list (list (cadr sessions) "run the tests"))))
          (+test-telegram-wait (lambda () (string-prefix-p "→ 🔵 Claude&lt;2&gt;" (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                               "said where")
          (+test-telegram-bot-message "/to 7 hello")
          (+test-telegram-wait (lambda () (equal (plist-get (+test-telegram-bot-last-sent) :text) "No session 7: /status numbers them."))
                               "no session 7"))))))
