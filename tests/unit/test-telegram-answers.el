;;; tests/unit/test-telegram-answers.el -*- lexical-binding: t; -*-
;; config/telegram/answers.el, on the stand-in Telegram (tests/helper-
;; telegram.el), the bot paired, you away: a session's permission (its
;; options as buttons, a press answering it, answered in Emacs first: said),
;; its question (AskUserQuestion: a field at a time, a select's options, a
;; multi-select's picks and Done, Other and free text by reply, then sent),
;; a question on its canvas (a choice, a confirm; another kind: in Emacs);
;; a reply as its next prompt (only with +my/telegram-control prompt). A
;; session is a buffer in agent-shell-mode with a state of its own; what
;; agent-shell would do with an answer recorded.

(+test-load "config/emacs" "config/presence" "config/notify" "config/agent-shell" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)
(require 'agent-shell)
(require 'agent-shell-elicitation)
;; Loaded first: its functions stood in for would be its own again once the
;; answer loads it.
(require 'agent-ui-ask)

(defvar +test-telegram-answers--done nil
  "What agent-shell and Agent UI were asked, the latest first: (WHAT . ARGS).")

(defmacro +test-telegram-answers (&rest body)
  "BODY on the stand-in Telegram, the bot paired, you away, a session
`session' (a buffer in agent-shell-mode, its state its own); what's done
with answers recorded."
  (declare (indent 0))
  `(+test-telegram-with
     (+test-telegram-bot-paired)
     (let ((+test-telegram-answers--done nil)
           (+my/telegram-control 'answer)
           (+my/presence-change-functions nil)
           (session (+test-buffer "Claude Agent @ shop")))
       (with-current-buffer session
         (setq major-mode 'agent-shell-mode)
         (setq-local agent-shell--state
                     (list (cons :buffer session) (cons :client 'client)
                           (cons :tool-calls nil) (cons :elicitations nil) (cons :active-requests nil))))
       (+my/presence-set 'away)
       (cl-letf (((symbol-function 'agent-shell--send-permission-response)
                  (lambda (&rest args) (push (cons 'permission args) +test-telegram-answers--done)))
                 ((symbol-function 'agent-shell-elicitation--set-values)
                  (lambda (_state id pairs) (push (list 'set id pairs) +test-telegram-answers--done)))
                 ((symbol-function 'agent-shell-elicitation--submit)
                  (lambda (&rest args) (push (cons 'submit args) +test-telegram-answers--done)))
                 ((symbol-function 'agent-shell-insert)
                  (lambda (&rest args) (push (cons 'insert args) +test-telegram-answers--done)))
                 ((symbol-function 'agent-shell-prompt-queue)
                  (lambda (text) (push (list 'queue text) +test-telegram-answers--done))))
         (unwind-protect (progn ,@body)
           (+my/presence-set 'here)
           (clrhash +my/telegram--permissions)
           (clrhash +my/telegram--questions)
           (kill-buffer session))))))

(defun +test-telegram-answers--done (what)
  (seq-filter (lambda (entry) (eq (car entry) what)) +test-telegram-answers--done))

(defun +test-telegram-answers--wait-sent (n)
  (+test-telegram-wait (lambda () (>= (length +test-telegram-bot-sent) n)) (format "%d sent" n)))

(defun +test-telegram-answers--buttons (params)
  "The labels of PARAMS' buttons, row by row."
  (mapcar (lambda (row) (mapcar (lambda (b) (plist-get b :text)) row))
          (plist-get (plist-get params :reply_markup) :inline_keyboard)))

(defun +test-telegram-answers--press (label &optional params)
  "Press the button LABEL of PARAMS (the last message sent)."
  (let* ((params (or params (+test-telegram-bot-last-sent)))
         (button (seq-find (lambda (b) (equal (plist-get b :text) label))
                           (apply #'append (plist-get (plist-get params :reply_markup) :inline_keyboard)))))
    (+test-telegram-bot-press (plist-get button :callback_data) (plist-get params :message_id))
    (+test-telegram-settle 0.1)))

;; ====== PERMISSIONS ======

(defconst +test-telegram-answers--actions
  (list (list (cons :label "Allow (y)") (cons :option "Allow") (cons :kind "allow_once") (cons :option-id "allow"))
        (list (cons :label "Always (!)") (cons :option "Always") (cons :kind "allow_always") (cons :option-id "always"))
        (list (cons :label "Reject (n)") (cons :option "Reject") (cons :kind "reject_once") (cons :option-id "reject"))))

(defun +test-telegram-answers--permission (session request-id)
  "SESSION asks for permission REQUEST-ID to run npm install: its pending
tool call, and the event."
  (let ((tool-call (list (cons :title "Bash") (cons :permission-request-id request-id)
                         (cons :raw-input '((command . "npm install")))
                         (cons :permission-actions +test-telegram-answers--actions))))
    (with-current-buffer session
      (map-put! agent-shell--state :tool-calls (list (cons "tc1" tool-call))))
    (+my/telegram--permission-h session (list (cons :event 'permission-request)
                                              (cons :data (list (cons :request-id request-id) (cons :tool-call-id "tc1")
                                                                (cons :tool-call tool-call)))))))

(ert-deftest telegram-answers/a-permission-answered-from-telegram ()
  "Its options as buttons; a press answers it in Emacs; the message says
which."
  (+test-telegram-answers
    (+test-telegram-answers--permission session 7)
    (+test-telegram-answers--wait-sent 1)
    (let ((sent (+test-telegram-bot-last-sent)))
      (should (string-match-p "\\`<b>🟣 Claude Agent @ shop\\( · [^<]+\\)?</b>\nWants your permission: Bash\n<pre>npm install</pre>\\'"
                              (plist-get sent :text)))
      (should (equal (+test-telegram-answers--buttons sent) '(("Allow" "Always" "Reject"))))
      (+test-telegram-answers--press "Always" sent))
    (let ((answer (cdar (+test-telegram-answers--done 'permission))))
      (should (equal (plist-get answer :request-id) 7))
      (should (equal (plist-get answer :option-id) "always"))
      (should (equal (plist-get answer :tool-call-id) "tc1")))
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
    (let ((edited (plist-get (car (last (+test-telegram-bot-calls-of "editMessageText"))) :text)))
      ;; Its label kept by the edit.
      (should (string-prefix-p "<b>🟣 Claude Agent @ shop" edited))
      (should (string-suffix-p "✓ Always" edited)))))

(ert-deftest telegram-answers/a-permission-answered-in-emacs-first ()
  "Answered in Emacs: the message says so, its buttons gone; a press on it
then: nothing answered again."
  (+test-telegram-answers
    (+test-telegram-answers--permission session 8)
    (+test-telegram-answers--wait-sent 1)
    (let ((sent (+test-telegram-bot-last-sent)))
      (+my/telegram--permission-response-h session (list (cons :data (list (cons :request-id 8) (cons :option-id "allow")))))
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
      (should (string-suffix-p "— answered in Emacs" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))
      ;; Its tool call no longer pending.
      (with-current-buffer session
        (map-put! agent-shell--state :tool-calls (list (cons "tc1" (list (cons :title "Bash"))))))
      (+test-telegram-answers--press "Allow" sent)
      (should-not (+test-telegram-answers--done 'permission)))))

(ert-deftest telegram-answers/not-while-here-nor-a-crew-s ()
  "Here: nothing sent. A session another part answers for (a crew's): nothing."
  (+test-telegram-answers
    (+my/presence-set 'here)
    (+test-telegram-answers--permission session 9)
    (+my/presence-set 'away)
    (let ((+my/telegram-session-own-functions (list (lambda (buffer) (eq buffer session)))))
      (+test-telegram-answers--permission session 10))
    (+test-telegram-settle 0.1)
    (should-not +test-telegram-bot-sent)))

;; ====== QUESTIONS ======

(defun +test-telegram-answers--question (session id)
  "SESSION asks question ID: a colour (red or blue, or your own), toppings
\(several), a note (free text)."
  (let ((fields (agent-shell-elicitation--parse-schema
                 :requested-schema
                 '((type . "object")
                   (properties . ((colour . ((type . "string") (title . "Colour?")
                                             (enum . ["red" "blue"])))
                                  (colour_custom . ((type . "string")
                                                    (_meta . ((_askUserQuestionCustomAnswer . ((questionId . "colour")))))))
                                  (toppings . ((type . "array") (title . "Toppings?")
                                               (items . ((enum . ["cheese" "ham" "olives"])))))
                                  (note . ((type . "string") (title . "Anything else?")))))
                   (required . ["colour"])))))
    (with-current-buffer session
      (agent-shell-elicitation--put agent-shell--state id
                                    (list (cons :id id) (cons :fields fields) (cons :values nil)
                                          (cons :status 'pending) (cons :message "Your pizza"))))
    (+my/telegram--question-h session (list (cons :data (list (cons :request-id id) (cons :message "Your pizza")))))))

(ert-deftest telegram-answers/a-question-field-by-field ()
  "A select's options (and Other), a multi-select's picks then Done, free
text by reply: each set in its form as answered; then the form sent."
  (+test-telegram-answers
    (+test-telegram-answers--question session 21)
    (+test-telegram-answers--wait-sent 1)
    (let ((first (+test-telegram-bot-last-sent)))
      (should (string-search "Your pizza\nColour?" (plist-get first :text)))
      (should (equal (+test-telegram-answers--buttons first) '(("red") ("blue") ("Other…"))))
      (+test-telegram-answers--press "blue" first))
    (should (equal (nth 2 (car (+test-telegram-answers--done 'set))) '(("colour" . "blue") ("colour_custom"))))
    (+test-telegram-answers--wait-sent 2)
    (let ((toppings (+test-telegram-bot-last-sent)))
      (should (string-search "Toppings?" (plist-get toppings :text)))
      (+test-telegram-answers--press "cheese" toppings)
      (+test-telegram-answers--press "olives" toppings)
      (+test-telegram-answers--press "Done" toppings))
    (should (equal (nth 2 (car (+test-telegram-answers--done 'set))) '(("toppings" "cheese" "olives"))))
    (+test-telegram-answers--wait-sent 3)
    (let ((note (+test-telegram-bot-last-sent)))
      (should (string-search "Reply to this message" (plist-get note :text)))
      (+test-telegram-bot-message "extra spicy" :reply-to (plist-get note :message_id))
      (+test-telegram-wait (lambda () (+test-telegram-answers--done 'submit)) "sent"))
    (should (equal (nth 2 (car (+test-telegram-answers--done 'set))) '(("note" . "extra spicy"))))
    (should (equal (plist-get (cdar (+test-telegram-answers--done 'submit)) :id) 21))))

(ert-deftest telegram-answers/other-your-own-answer ()
  "Other…: your reply, the select's free-text companion."
  (+test-telegram-answers
    (+test-telegram-answers--question session 22)
    (+test-telegram-answers--wait-sent 1)
    (+test-telegram-answers--press "Other…")
    (+test-telegram-answers--wait-sent 2)
    (should (string-search "Your own answer" (plist-get (+test-telegram-bot-last-sent) :text)))
    (+test-telegram-bot-message "green" :reply-to (plist-get (+test-telegram-bot-last-sent) :message_id))
    (+test-telegram-wait (lambda () (+test-telegram-answers--done 'set)) "set")
    (should (equal (nth 2 (car (+test-telegram-answers--done 'set))) '(("colour_custom" . "green"))))))

(ert-deftest telegram-answers/a-question-answered-in-emacs-first ()
  (+test-telegram-answers
    (+test-telegram-answers--question session 23)
    (+test-telegram-answers--wait-sent 1)
    (+my/telegram--question-response-h session (list (cons :data (list (cons :request-id 23)))))
    (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editMessageText")) "the edit")
    (should (string-suffix-p "— answered in Emacs" (plist-get (car (+test-telegram-bot-calls-of "editMessageText")) :text)))))

;; ====== A QUESTION ON ITS CANVAS ======

(ert-deftest telegram-answers/a-canvas-choice ()
  "A choice: its options as buttons; a press: the answer in the session's
prompt as the canvas would put it, the component answered."
  (+test-telegram-answers
    (let ((canvas (+test-buffer "Agent UI: Claude Agent @ shop")))
      (unwind-protect
          (cl-letf (((symbol-function 'agent-ui-get)
                     (lambda (&rest _) '(:type "choice" :question "Which test to fix?" :options ("lexer" "parser"))))
                    ((symbol-function 'agent-ui--act-in)
                     (lambda (s text submit) (push (list 'act s text submit) +test-telegram-answers--done)))
                    ((symbol-function 'agent-ui-update)
                     (lambda (id patch &rest _) (push (list 'update id patch) +test-telegram-answers--done))))
            (+my/telegram--canvas-question-h session canvas "q1")
            (+test-telegram-answers--wait-sent 1)
            (should (equal (+test-telegram-answers--buttons (+test-telegram-bot-last-sent)) '(("lexer") ("parser"))))
            (+test-telegram-answers--press "parser")
            (should (equal (cdar (+test-telegram-answers--done 'act))
                           (list session "Answer to choice q1 (Which test to fix?): parser" t)))
            (should (equal (cdar (+test-telegram-answers--done 'update)) '("q1" (:answered "parser")))))
        (kill-buffer canvas)))))

(ert-deftest telegram-answers/a-canvas-confirm-or-another-kind ()
  "A confirm: Proceed / Cancel, its details with it; one asking to type a
word, or a form: in Emacs."
  (+test-telegram-answers
    (let ((canvas (+test-buffer "Agent UI: Claude Agent @ shop"))
          (component '(:type "confirm" :question "Send this mail to Bob?"
                       :details ["To: bob@example.com" "Subject: Monday" "" "Monday works."])))
      (unwind-protect
          (cl-letf (((symbol-function 'agent-ui-get) (lambda (&rest _) component)))
            (+my/telegram--canvas-question-h session canvas "c1")
            (+test-telegram-answers--wait-sent 1)
            (should (equal (+test-telegram-answers--buttons (+test-telegram-bot-last-sent)) '(("Proceed" "Cancel"))))
            ;; Its details too: what it would read on its canvas.
            (should (string-search "Send this mail to Bob?\n\nTo: bob@example.com\nSubject: Monday\n\nMonday works."
                                   (plist-get (+test-telegram-bot-last-sent) :text)))
            (setq component '(:type "confirm" :question "Force-push?" :word "main"))
            (+my/telegram--canvas-question-h session canvas "c2")
            (+test-telegram-answers--wait-sent 2)
            (should (string-search "Answer it in Emacs" (plist-get (+test-telegram-bot-last-sent) :text)))
            (should-not (plist-get (+test-telegram-bot-last-sent) :reply_markup)))
        (kill-buffer canvas)))))

;; ====== A REPLY AS A PROMPT ======

(ert-deftest telegram-answers/a-reply-as-the-next-prompt ()
  "Your reply to a session's message: its next prompt with
+my/telegram-control prompt (queued while its turn runs); with answer:
said it may not."
  (+test-telegram-answers
    (+test-telegram-answers--permission session 30)
    (+test-telegram-answers--wait-sent 1)
    (let ((id (plist-get (+test-telegram-bot-last-sent) :message_id)))
      (+test-telegram-bot-message "use pnpm instead" :reply-to id)
      (+test-telegram-answers--wait-sent 2)
      (should (string-search "not prompt them" (plist-get (+test-telegram-bot-last-sent) :text)))
      (should-not (+test-telegram-answers--done 'insert))
      (setq +my/telegram-control 'prompt)
      (cl-letf (((symbol-function 'shell-maker-busy) #'ignore))
        (+test-telegram-bot-message "use pnpm instead" :reply-to id)
        (+test-telegram-wait (lambda () (+test-telegram-answers--done 'insert)) "the prompt"))
      (should (equal (plist-get (cdar (+test-telegram-answers--done 'insert)) :text) "use pnpm instead"))
      (should (plist-get (cdar (+test-telegram-answers--done 'insert)) :submit))
      (cl-letf (((symbol-function 'shell-maker-busy) (lambda () t)))
        (+test-telegram-bot-message "and run the tests" :reply-to id)
        (+test-telegram-wait (lambda () (+test-telegram-answers--done 'queue)) "queued"))
      (should (equal (cdar (+test-telegram-answers--done 'queue)) '("and run the tests"))))))

;; ====== WHAT TELEGRAM ANSWERS ======

(ert-deftest telegram-answers/what-telegram-answers ()
  (let ((+my/telegram-control 'answer))
    (should (+my/telegram-answers-p 'agent-shell-permission))
    (should (+my/telegram-answers-p 'agent-ui-question))
    (should-not (+my/telegram-answers-p 'agent-shell-message)))
  (let ((+my/telegram-control 'tell))
    (should-not (+my/telegram-answers-p 'agent-shell-permission)))
  (should (memq #'+my/telegram--watch-h agent-shell-mode-hook))
  (should (memq #'+my/telegram--canvas-question-h agent-ui-question-waiting-functions)))
