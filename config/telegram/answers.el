;;; $DOOMDIR/config/telegram/answers.el -*- lexical-binding: t; -*-
;; From Telegram: your agent's sessions answered while you're away
;; (config/telegram.el, ANSWERING FROM TELEGRAM). Loaded from
;; config/telegram.el.
;;
;; A session waiting on you (agent-shell's events, as config/notify's): its
;; permission, with the request's own options as buttons; its question
;; (AskUserQuestion: agent-shell's elicitation), a field at a time, its
;; options as buttons, your reply's text for the rest; a question on its
;; Agent UI canvas (a choice, a confirm). What you press answers it in
;; Emacs, as if at its pane; answered in Emacs first, the message says so,
;; its buttons gone. Your reply to a session's message is its next prompt,
;; with `+my/telegram-control' prompt. Not a crew's agent's session
;; (`+my/telegram-session-own-functions': config/telegram/crews.el); a
;; workflow run's titled by its run (`+my/telegram-session-title-functions').

(defvar agent-ui-act-unfocused)
(declare-function agent-shell-subscribe-to "agent-shell")
(declare-function agent-shell--state "agent-shell")
(declare-function agent-shell--send-permission-response "agent-shell")
(declare-function agent-shell-insert "agent-shell")
(declare-function agent-shell-prompt-queue "agent-shell-prompt-queue")
(declare-function shell-maker-busy "shell-maker")
(declare-function agent-shell-elicitation--get "agent-shell-elicitation")
(declare-function agent-shell-elicitation--set-values "agent-shell-elicitation")
(declare-function agent-shell-elicitation--submit "agent-shell-elicitation")
(declare-function agent-ui-get "agent-ui-canvas")
(declare-function agent-ui-update "agent-ui-canvas")
(declare-function agent-ui-ask-answer-text "agent-ui-ask")
(declare-function agent-ui-ask-answered-text "agent-ui-ask")
(declare-function agent-ui--act-in "agent-ui-agent")

(defvar +my/telegram--from-telegram nil
  "Non-nil while an answer from Telegram is given (the response's event then
isn't an answer in Emacs).")

(dolist (kind '(agent-shell-permission agent-shell-question agent-ui-question))
  (add-to-list '+my/telegram-answered-kinds kind))

;; WHO'S ANSWERED FROM TELEGRAM
(defun +my/telegram-answers-p (kind)
  "Non-nil if Telegram answers notifications of KIND itself, with buttons
\(the relay leaves them to it): one of `+my/telegram-answered-kinds', and
`+my/telegram-control' lets Telegram answer."
  (and (memq kind +my/telegram-answered-kinds)
       (memq +my/telegram-control '(answer prompt))
       t))

(defun +my/telegram--answering-p (buffer)
  "Non-nil if BUFFER's session's asks go to Telegram now: you're away, the
bot has you, Telegram may answer, no other part answers for it."
  (and (fboundp '+my/presence) (eq (+my/presence) 'away)
       (+my/telegram-bot-paired-p)
       (memq +my/telegram-control '(answer prompt))
       (buffer-live-p buffer)
       (not (run-hook-with-args-until-success '+my/telegram-session-own-functions buffer))))

(defun +my/telegram--open (buffer)
  (lambda () (when (buffer-live-p buffer) (pop-to-buffer buffer))))

(defun +my/telegram--settled (handle text)
  "HANDLE's message settled from Telegram: TEXT under it, its buttons gone."
  (+my/telegram-bot-mark-answered handle 'telegram)
  (+my/telegram-bot-edit handle (format "%s\n\n✓ %s" (+my/telegram-bot-handle-text handle) text)))

;; PERMISSIONS
(defvar +my/telegram--permissions (make-hash-table :test #'equal)
  "Each permission sent: (BUFFER . REQUEST-ID) → its message's handle.")

(defun +my/telegram--permission-text (tool-call)
  "What a permission's message says under its session's label: what it
wants, its command if one."
  (let ((command (and (fboundp '+my/agent-shell--tool-call-command)
                      (ignore-errors (+my/agent-shell--tool-call-command tool-call)))))
    (concat (format "Wants your permission: %s" (or (map-elt tool-call :title) "a tool"))
            (if (and (stringp command) (not (string-empty-p command))
                     (not (equal command (string-trim (or (map-elt tool-call :title) "") "[` ]+" "[` ]+"))))
                (format "\n```\n%s\n```" command)
              ""))))

(defun +my/telegram--permission-pending-p (buffer tool-call-id request-id)
  "Non-nil if BUFFER's permission REQUEST-ID still waits."
  (and (buffer-live-p buffer)
       (with-current-buffer buffer
         (equal (map-nested-elt (agent-shell--state) (list :tool-calls tool-call-id :permission-request-id))
                request-id))))

(defun +my/telegram--permission-h (buffer event)
  "BUFFER's session asks for permission (EVENT, agent-shell's): to Telegram,
its options as buttons, if you're away."
  (when (+my/telegram--answering-p buffer)
    (let* ((data (map-elt event :data))
           (request-id (map-elt data :request-id))
           (tool-call-id (map-elt data :tool-call-id))
           (tool-call (map-elt data :tool-call))
           (actions (map-elt tool-call :permission-actions)))
      (puthash (cons buffer request-id)
               (+my/telegram-bot-send
                (+my/telegram--permission-text tool-call)
                :session buffer
                :buttons (list (mapcar (lambda (action) (cons (map-elt action :option) (map-elt action :option-id)))
                                       actions))
                :about (list :session buffer)
                :open (+my/telegram--open buffer)
                :still (lambda () (+my/telegram--permission-pending-p buffer tool-call-id request-id))
                :callback (lambda (option-id _about)
                            (+my/telegram--permission-answer buffer request-id tool-call-id option-id actions)))
               +my/telegram--permissions))))

(defun +my/telegram--permission-answer (buffer request-id tool-call-id option-id actions)
  "OPTION-ID pressed for BUFFER's permission REQUEST-ID: answered in Emacs,
if it still waits; else said."
  (let ((handle (gethash (cons buffer request-id) +my/telegram--permissions))
        (name (map-elt (seq-find (lambda (action) (equal (map-elt action :option-id) option-id)) actions)
                       :option)))
    (if (not (+my/telegram--permission-pending-p buffer tool-call-id request-id))
        (+my/telegram-bot-answered handle "answered already, in Emacs")
      (remhash (cons buffer request-id) +my/telegram--permissions)
      (let ((+my/telegram--from-telegram t))
        (with-current-buffer buffer
          (agent-shell--send-permission-response
           :client (map-elt (agent-shell--state) :client) :request-id request-id :option-id option-id
           :state (agent-shell--state) :tool-call-id tool-call-id)))
      (+my/telegram--settled handle (or name option-id)))))

(defun +my/telegram--permission-response-h (buffer event)
  "BUFFER's permission answered (EVENT): in Emacs, its message says so."
  (let* ((data (map-elt event :data))
         (key (cons buffer (map-elt data :request-id))))
    (when-let* (((not +my/telegram--from-telegram))
                (handle (gethash key +my/telegram--permissions)))
      (remhash key +my/telegram--permissions)
      (+my/telegram-bot-answered handle "answered in Emacs"))))

;; QUESTIONS (AskUserQuestion: agent-shell's elicitation)
(defvar +my/telegram--questions (make-hash-table :test #'equal)
  "Each question being asked: (BUFFER . ID) → (:fields :index :picked
:handles :message).")

(defun +my/telegram--question-fields (elicitation)
  "ELICITATION's fields to ask, in order: not a free-text one folded into
its select (its Other)."
  (seq-remove (lambda (field) (map-elt field :folded-into)) (map-elt elicitation :fields)))

(defun +my/telegram--question-h (buffer event)
  "BUFFER's session asks you a question (EVENT): to Telegram, a field at a
time, if you're away."
  (when (+my/telegram--answering-p buffer)
    (let* ((id (map-elt (map-elt event :data) :request-id))
           (elicitation (with-current-buffer buffer
                          (agent-shell-elicitation--get (agent-shell--state) id))))
      (when elicitation
        (puthash (cons buffer id)
                 (list :fields (+my/telegram--question-fields elicitation) :index 0 :picked nil :handles nil
                       :message (or (map-elt elicitation :message) (map-elt (map-elt event :data) :message)))
                 +my/telegram--questions)
        (+my/telegram--question-ask buffer id)))))

(defun +my/telegram--option-label (option)
  (or (map-elt option :title) (format "%s" (map-elt option :value))))

(defun +my/telegram--question-ask (buffer id)
  "Ask the next field of BUFFER's question ID; none left: submitted."
  (let* ((entry (gethash (cons buffer id) +my/telegram--questions))
         (field (nth (plist-get entry :index) (plist-get entry :fields))))
    (if (not field)
        (+my/telegram--question-submit buffer id)
      (let* ((type (map-elt field :type))
             (title (string-join (delq nil (list (and (= (plist-get entry :index) 0) (plist-get entry :message))
                                                 (map-elt field :title) (map-elt field :description)))
                                 "\n"))
             (text (format "Asks:\n%s%s" title
                           (pcase type
                             ((or 'string 'number 'integer) "\n\nReply to this message with your answer.")
                             ('multi-select "\n\nPick, then Done.")
                             ('unsupported "\n\nAnswer it in Emacs.")
                             (_ ""))))
             (buttons (pcase type
                        ('single-select
                         (append (mapcar (lambda (option) (list (cons (+my/telegram--option-label option)
                                                                      (list :pick (map-elt option :value)))))
                                         (map-elt field :options))
                                 (and (map-elt field :custom-key) (list (list (cons "Other…" '(:other)))))))
                        ('multi-select
                         (append (mapcar (lambda (option) (list (cons (+my/telegram--option-label option)
                                                                      (list :toggle (map-elt option :value)))))
                                         (map-elt field :options))
                                 (list (list (cons "Done" '(:done))))))
                        ('boolean (list (list (cons "Yes" '(:pick t)) (cons "No" '(:pick nil)))))))
             (handle (+my/telegram-bot-send
                      text :buttons buttons :session buffer :takes-text (memq type '(string number integer))
                      :about (list :question (cons buffer id) :field (map-elt field :key) :type type
                                   :session buffer)
                      :open (+my/telegram--open buffer)
                      :still (lambda () (+my/telegram--question-waits-p buffer id))
                      :callback (lambda (value _about) (+my/telegram--question-press buffer id field value)))))
        (plist-put entry :handles (cons handle (plist-get entry :handles)))
        (plist-put entry :handle handle)))))

(defun +my/telegram--question-waits-p (buffer id)
  "Non-nil if BUFFER's question ID still waits for its answer."
  (and (buffer-live-p buffer)
       (eq (map-elt (with-current-buffer buffer (agent-shell-elicitation--get (agent-shell--state) id)) :status)
           'pending)))

(defun +my/telegram--question-set (buffer id pairs)
  "Set BUFFER's question ID's fields PAIRS ((KEY . VALUE)...), shown in its
form too."
  (with-current-buffer buffer
    (agent-shell-elicitation--set-values (agent-shell--state) id pairs)))

(defun +my/telegram--question-press (buffer id field value)
  "VALUE pressed for FIELD of BUFFER's question ID."
  (let* ((key (cons buffer id))
         (entry (gethash key +my/telegram--questions))
         (handle (plist-get entry :handle)))
    (cond
     ((not (and entry (+my/telegram--question-waits-p buffer id)))
      (when handle (+my/telegram-bot-answered handle "answered already, in Emacs")))
     ((eq (car value) :pick)
      (+my/telegram--question-set buffer id (append (list (cons (map-elt field :key) (cadr value)))
                                                    (and (map-elt field :custom-key)
                                                         (list (cons (map-elt field :custom-key) nil)))))
      (+my/telegram--settled handle (let ((option (seq-find (lambda (o) (equal (map-elt o :value) (cadr value)))
                                                            (map-elt field :options))))
                                      (cond (option (+my/telegram--option-label option))
                                            ((eq (cadr value) t) "Yes")
                                            ((null (cadr value)) "No")
                                            (t (format "%s" (cadr value))))))
      (+my/telegram--question-next buffer id))
     ((eq (car value) :toggle)
      (let ((picked (plist-get entry :picked)))
        (plist-put entry :picked (if (member (cadr value) picked) (delete (cadr value) picked)
                                   (append picked (list (cadr value)))))
        (+my/telegram-bot-edit handle (format "%s\n\nPicked: %s" (+my/telegram-bot-handle-text handle)
                                              (if (plist-get entry :picked)
                                                  (mapconcat (lambda (v) (format "%s" v)) (plist-get entry :picked) ", ")
                                                "none"))
                               :buttons (append
                                         (mapcar (lambda (option) (list (cons (+my/telegram--option-label option)
                                                                              (list :toggle (map-elt option :value)))))
                                                 (map-elt field :options))
                                         (list (list (cons "Done" '(:done))))))))
     ((eq (car value) :done)
      (+my/telegram--question-set buffer id (list (cons (map-elt field :key) (plist-get entry :picked))))
      (+my/telegram--settled handle (mapconcat (lambda (v) (format "%s" v)) (plist-get entry :picked) ", "))
      (plist-put entry :picked nil)
      (+my/telegram--question-next buffer id))
     ((eq (car value) :other)
      (+my/telegram-bot-send "Your own answer: reply to this message with it."
                             :session buffer :takes-text t
                             :still (lambda () (+my/telegram--question-waits-p buffer id))
                             :about (list :question key :field (map-elt field :custom-key) :type 'string
                                          :session buffer))))))

(defun +my/telegram--question-reply (about text)
  "Your reply TEXT to a question's message (ABOUT: its :question, :field,
:type): its answer, then the next field. Non-nil if it took it."
  (pcase-let* ((`(,buffer . ,id) (plist-get about :question))
               (entry (gethash (cons buffer id) +my/telegram--questions)))
    (when (and entry (+my/telegram--question-waits-p buffer id))
      (let ((value (pcase (plist-get about :type)
                     ((or 'number 'integer) (string-to-number text))
                     (_ text))))
        (+my/telegram--question-set buffer id (list (cons (plist-get about :field) value)))
        (+my/telegram--settled (plist-get entry :handle) text)
        (+my/telegram--question-next buffer id)
        t))))

(defun +my/telegram--question-next (buffer id)
  (let ((entry (gethash (cons buffer id) +my/telegram--questions)))
    (plist-put entry :index (1+ (plist-get entry :index)))
    (+my/telegram--question-ask buffer id)))

(defun +my/telegram--question-submit (buffer id)
  "Every field asked: BUFFER's question ID's answer sent; what blocks it
\(a required field left), said."
  (let ((key (cons buffer id)))
    (condition-case err
        (let ((+my/telegram--from-telegram t))
          (with-current-buffer buffer
            (agent-shell-elicitation--submit :state (agent-shell--state) :id id))
          (remhash key +my/telegram--questions)
          (+my/telegram-bot-say (format "Sent to %s." (+my/telegram-session-label buffer))))
      (user-error
       (+my/telegram-bot-say (format "Not sent (%s): answer it in Emacs." (error-message-string err)))))))

(defun +my/telegram--question-response-h (buffer event)
  "BUFFER's question answered (EVENT): in Emacs, its messages say so."
  (let ((key (cons buffer (map-elt (map-elt event :data) :request-id))))
    (when-let* (((not +my/telegram--from-telegram))
                (entry (gethash key +my/telegram--questions)))
      (remhash key +my/telegram--questions)
      (when-let* ((handle (plist-get entry :handle)))
        (+my/telegram-bot-answered handle "answered in Emacs")))))

;; A QUESTION ON ITS CANVAS (Agent UI)
(defun +my/telegram--canvas-question-h (session canvas id)
  "SESSION's turn ended with question ID waiting on CANVAS
\(`agent-ui-question-waiting-functions'): a choice or a confirm to Telegram
with its options as buttons (a confirm's details with it); another kind
said, to answer in Emacs."
  (when (+my/telegram--answering-p session)
    (let* ((component (agent-ui-get id :canvas canvas))
           (type (plist-get component :type))
           (question (or (plist-get component :question) "a question"))
           (word (and (equal type "confirm")
                      (or (plist-get component :word) (eq (plist-get component :danger) 'high)))))
      (pcase type
        ("choice"
         (let ((labels (mapcar (lambda (o) (if (stringp o) o (plist-get o :label))) (plist-get component :options))))
           (+my/telegram-bot-send
            (format "Asks:\n%s%s" question
                    (if (plist-get component :multiple) "\n\nPick, then Done." ""))
            :buttons (append (mapcar (lambda (label) (list (cons label label))) labels)
                             (and (plist-get component :multiple) (list (list (cons "Done" :done)))))
            :session session :about (list :session session) :open (+my/telegram--open canvas)
            :still (lambda () (+my/telegram--canvas-waits-p canvas id))
            :callback (let ((picked nil))
                        (lambda (value _about)
                          (if (and (plist-get component :multiple) (not (eq value :done)))
                              (setq picked (if (member value picked) (delete value picked) (append picked (list value))))
                            (+my/telegram--canvas-answer session canvas id "choice" question
                                                         (if (plist-get component :multiple) picked (list value)))))))))
        ((and "confirm" (guard (not word)))
         (+my/telegram-bot-send
          ;; Its details too (a mail your agent would send: whom to, its
          ;; text): what you'd read on its canvas.
          (concat (format "Asks you to confirm:\n%s" question)
                  (let ((details (plist-get component :details)))
                    (if (and details (sequencep details) (not (stringp details)))
                        (concat "\n\n" (mapconcat (lambda (line) (format "%s" line)) details "\n"))
                      "")))
          :buttons '((("Proceed" . "proceed") ("Cancel" . "cancel")))
          :session session :about (list :session session) :open (+my/telegram--open canvas)
          :still (lambda () (+my/telegram--canvas-waits-p canvas id))
          :callback (lambda (value _about)
                      (+my/telegram--canvas-answer session canvas id "confirm" question (list value)))))
        (_
         (+my/telegram-bot-send
          (format "Asks on its canvas: %s\n\nAnswer it in Emacs." question)
          :session session :about (list :session session) :open (+my/telegram--open canvas)))))))

(defun +my/telegram--canvas-waits-p (canvas id)
  "Non-nil if question ID on CANVAS still waits for its answer."
  (let ((component (and (buffer-live-p canvas) (ignore-errors (agent-ui-get id :canvas canvas)))))
    (and component (not (plist-get component :answered)))))

(defun +my/telegram--canvas-answer (session canvas id type question picked)
  "PICKED for question ID (a TYPE) on CANVAS: into SESSION's prompt as the
canvas would, sent; the component answered. Answered meanwhile: said."
  (require 'agent-ui-ask)
  (let ((component (and (buffer-live-p canvas) (agent-ui-get id :canvas canvas))))
    (if (or (not component) (plist-get component :answered))
        (+my/telegram-bot-say "Answered already, in Emacs.")
      (let ((agent-ui-act-unfocused t))
        (agent-ui--act-in session (agent-ui-ask-answer-text (format "%s %s" type id) question picked nil) t))
      (agent-ui-update id (list :answered (if (equal type "confirm")
                                              (car picked)
                                            (agent-ui-ask-answered-text picked nil)))
                       :canvas canvas)
      (+my/telegram-bot-say (format "✓ %s: %s" (+my/telegram-session-label session) (string-join picked ", "))))))

;; A REPLY AS A PROMPT
(defun +my/telegram--prompt (buffer text)
  "TEXT as BUFFER's session's next prompt: sent, or queued while its turn
runs. Its answer comes back to Telegram (config/telegram/replies.el)."
  (+my/telegram-replies-asked buffer text)
  (if (with-current-buffer buffer (and (fboundp 'shell-maker-busy) (shell-maker-busy)))
      (with-current-buffer buffer
        (agent-shell-prompt-queue text))
    (agent-shell-insert :text text :submit t :shell-buffer buffer :no-focus t)))

(defun +my/telegram--message-h (message about)
  "Your MESSAGE to the bot, a reply to one ABOUT (`+my/telegram-bot-message-
functions'): a question's answer; a session's next prompt, when Telegram may
prompt. Non-nil if taken."
  (let ((text (string-trim (or (plist-get message :text) ""))))
    (cond
     ((string-empty-p text) nil)
     ((plist-get about :question)
      (or (+my/telegram--question-reply about text)
          (progn (+my/telegram-bot-say "That question was answered already.") t)))
     ((buffer-live-p (plist-get about :session))
      (let ((buffer (plist-get about :session)))
        (if (eq +my/telegram-control 'prompt)
            (progn (+my/telegram--prompt buffer text)
                   ;; In its topic, a reaction says it went: the topic says where.
                   (if (plist-get message :message_thread_id)
                       (+my/telegram-bot-react message "👀")
                     (+my/telegram-bot-say (format "→ %s" (+my/telegram-session-label buffer)))))
          (+my/telegram-bot-say "Telegram may answer your agents here, not prompt them: (setq +my/telegram-control 'prompt) in config.el."))
        t)))))

(add-hook '+my/telegram-bot-message-functions #'+my/telegram--message-h)

;; EACH SESSION WATCHED
(defun +my/telegram--watch-h ()
  "A new session: its permissions and questions, and their answers, watched."
  (let ((buffer (current-buffer)))
    (agent-shell-subscribe-to :shell-buffer buffer :event 'permission-request
                              :on-event (lambda (event) (+my/telegram--permission-h buffer event)))
    (agent-shell-subscribe-to :shell-buffer buffer :event 'permission-response
                              :on-event (lambda (event) (+my/telegram--permission-response-h buffer event)))
    (agent-shell-subscribe-to :shell-buffer buffer :event 'elicitation-request
                              :on-event (lambda (event) (+my/telegram--question-h buffer event)))
    (agent-shell-subscribe-to :shell-buffer buffer :event 'elicitation-response
                              :on-event (lambda (event) (+my/telegram--question-response-h buffer event)))))

(add-hook 'agent-shell-mode-hook #'+my/telegram--watch-h)
(add-hook 'agent-ui-question-waiting-functions #'+my/telegram--canvas-question-h)
