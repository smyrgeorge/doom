;;; $DOOMDIR/config/telegram/crew-questions.el -*- lexical-binding: t; -*-
;; A raised hand's several questions, answered from a crew's group (config/
;; telegram.el, A CREW'S GROUP). Loaded from config/telegram.el, after
;; crews.el (whose hands they are).
;;
;; An agent asking two questions or more at once (Claude Code's
;; AskUserQuestion with several, in its session, or Qwen Code's, asked as a
;; permission), or one picking several options (`agent-workspace-hand-
;; questions'): under its hand's message (config/telegram/crews.el: its
;; topic, else the Requests topic, else General), each question its own
;; message, its header and text, its options' descriptions, its options as
;; buttons (the recommended one ⭐), one a row. A press picks one, kept
;; here, not sent: ✓ on its button (a question picking several: each press
;; picks or unpicks one). A reply to a question's message is your own words
;; for it, if it takes them (its "Other", a text field), kept too, a ✍ on
;; your reply. What's kept for each shows under it. Under the last, Submit
;; sends them all at once (`agent-workspace-hand-answer-questions', with
;; its hand's key: changed meanwhile, nothing sent), each question's
;; message then saying its answer, its buttons gone, its hand's message
;; what was sent; one left without an answer, said, nothing sent. Decline:
;; none answered (`agent-workspace-hand-decline-questions').
;;
;; Answered in Emacs first, or the agent gone on: each question's message
;; says so, its buttons gone, as its hand's does (`+my/telegram--hand-
;; settle').

(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-state "agent-workspace-core")
(declare-function agent-workspace-agent-ask "agent-workspace-core")
(declare-function agent-workspace-hand-questions "agent-workspace-hands")
(declare-function agent-workspace-hand-answer-questions "agent-workspace-hands")
(declare-function agent-workspace-hand-decline-questions "agent-workspace-hands")
(declare-function agent-workspace--ask-key "agent-workspace-hands")

(defun +my/telegram--hand-questions (agent)
  "AGENT's raised hand's questions, if each is answered here with its own
buttons: two or more, or one picking several options
\(`agent-workspace-hand-questions''s plists); else nil (one question: its
options on its hand's message, config/telegram/crews.el). An agent
workspace without `agent-workspace-hand-questions': nil."
  (when-let* (((fboundp 'agent-workspace-hand-questions))
              ((eq (agent-workspace-agent-state agent) 'hand))
              (questions (agent-workspace-hand-questions agent))
              ((or (cdr questions) (plist-get (car questions) :multiple))))
    questions))

(defun +my/telegram--hand-questions-sent (agent)
  "AGENT's raised hand's questions sent here, each its own message: their
entries (`+my/telegram--questions-send''s); nil if none."
  (plist-get (gethash agent +my/telegram--hands) :questions))

(defun +my/telegram--questions-how (count free)
  "How to answer COUNT questions, FREE non-nil if one takes your words."
  (if (> count 1)
      (format "pick an answer under each%s, then Submit" (if free " (or reply to one with your own words)" ""))
    (format "pick your answers under it%s, then Submit" (if free " (or reply to it with your own words)" ""))))

(defun +my/telegram--questions-hint (questions)
  "How to answer QUESTIONS (`+my/telegram--hand-questions''s), under their
hand's message."
  (format "\n\n%s below: %s."
          (if (cdr questions) (format "%d questions" (length questions)) "Its question")
          (+my/telegram--questions-how (length questions)
                                       (seq-some (lambda (question) (plist-get question :free)) questions))))

(defun +my/telegram--questions-not-sent (agent)
  "Why your words to AGENT, written beside its questions sent here, aren't
sent: how to answer them. Nil if it asks none here."
  (when-let* ((questions (+my/telegram--hand-questions-sent agent)))
    (let ((how (+my/telegram--questions-how
                (length questions)
                (seq-some (lambda (entry) (plist-get (plist-get entry :question) :free)) questions))))
      (format "Not sent: %s asks %s here: %s."
              (agent-workspace-agent-name agent)
              (if (cdr questions) (format "%d questions" (length questions)) "a question")
              how))))

;; A QUESTION'S MESSAGE
;; Each question kept as an entry: (:question QUESTION :index I :count N
;; :last LAST :picked LABELS :words TEXT :handle HANDLE), QUESTION its
;; plist, I its place of N (LAST: the last, Submit under it), LABELS its
;; options picked, TEXT your own words for it, HANDLE its message's.

(defun +my/telegram--question-heading (question)
  "QUESTION's (its plist's) name in a line: its header, else its text."
  (or (plist-get question :title) (plist-get question :question) (plist-get question :key)))

(defun +my/telegram--question-head (entry)
  "ENTRY's question: its place, header and text (Markdown)."
  (let* ((question (plist-get entry :question))
         (title (plist-get question :title))
         (text (plist-get question :question))
         (place (and (> (plist-get entry :count) 1)
                     (format "%d/%d" (plist-get entry :index) (plist-get entry :count)))))
    (concat "❓ " (if (or place title)
                      (format "**%s**" (string-join (delq nil (list place title)) " · "))
                    "")
            (if (and text (not (equal text title)))
                (concat (if (or place title) "\n" "") text)
              ""))))

(defun +my/telegram--question-shown (entry)
  "What's kept for ENTRY's question, in a line: its options picked, then
your words (their first line, cut); nil if none."
  (let* ((words (plist-get entry :words))
         (lines (and words (split-string words "\n"))))
    (and (or (plist-get entry :picked) words)
         (string-join (append (plist-get entry :picked)
                              (and words (list (concat (truncate-string-to-width (car lines) 60 nil nil "…")
                                                       (if (cdr lines) " …" "")))))
                      ", "))))

(defun +my/telegram--question-answer (entry)
  "ENTRY's answer for `agent-workspace-hand-answer-questions': an option's
label or your words; a list of them for a question picking several.
Nil if none."
  (let ((picked (plist-get entry :picked))
        (words (plist-get entry :words)))
    (if (plist-get (plist-get entry :question) :multiple)
        (append picked (and words (list words)))
      (or words (car picked)))))

(defun +my/telegram--question-how (question)
  "How to answer QUESTION (its plist), under it."
  (let ((free (plist-get question :free)))
    (cond ((not (plist-get question :options))
           (if (memq (plist-get question :type) '(number integer))
               "Reply to this with a number."
             "Reply to this with your answer."))
          ((plist-get question :multiple)
           (if free "Pick one or more; a reply to this adds your own words." "Pick one or more."))
          (free "Pick one, or reply to this with your own answer.")
          (t "Pick one."))))

(defun +my/telegram--question-text (entry)
  "ENTRY's question's message while it waits (Markdown): its head, its
options' descriptions, how to answer it, what's kept for it."
  (let* ((question (plist-get entry :question))
         (options (plist-get question :options))
         (shown (+my/telegram--question-shown entry)))
    (concat (+my/telegram--question-head entry)
            (if (seq-some (lambda (option) (and (plist-get option :description)
                                                (not (string-empty-p (plist-get option :description)))))
                          options)
                (concat "\n\n"
                        (mapconcat (lambda (option)
                                     (let ((description (plist-get option :description)))
                                       (format "• **%s**%s" (plist-get option :label)
                                               (if (and description (not (string-empty-p description)))
                                                   (concat ": " description)
                                                 ""))))
                                   options "\n"))
              "")
            "\n\n" (+my/telegram--question-how question)
            (if shown (format "\n\n**Your answer:** %s" shown) ""))))

(defun +my/telegram--question-label (option)
  "OPTION's button: its label, the one recommended ⭐ instead of its
\"(Recommended)\"."
  (let ((label (plist-get option :label))
        (case-fold-search t))
    (if (and (plist-get option :recommended)
             (string-match "\\`\\(.*?\\)[[:space:]]*(recommended)[[:space:]]*\\'" label)
             (not (string-empty-p (match-string 1 label))))
        (concat "⭐ " (match-string 1 label))
      label)))

(defun +my/telegram--question-buttons (entry)
  "ENTRY's question's buttons: an option a row, ✓ on those picked, each
\(pick . LABEL); under the last question, Submit and Decline."
  (let ((picked (plist-get entry :picked)))
    (append (mapcar (lambda (option)
                      (let ((label (plist-get option :label)))
                        (list (cons (concat (if (member label picked) "✓ " "") (+my/telegram--question-label option))
                                    (cons 'pick label)))))
                    (plist-get (plist-get entry :question) :options))
            (and (plist-get entry :last)
                 (list (list (cons "Submit" 'submit) (cons "Decline" 'decline)))))))

(defun +my/telegram--question-redraw (entry)
  "ENTRY's question's message as it is now: what's kept for it, its
buttons."
  (when-let* ((handle (plist-get entry :handle)))
    (+my/telegram-bot-edit handle (+my/telegram--question-text entry)
                           :buttons (+my/telegram--question-buttons entry))))

(defun +my/telegram--question-settle (entry how &optional what)
  "ENTRY's question no longer waits: its message its head and HOW under
it, its buttons gone. HOW as `+my/telegram--hand-settle' takes it, with
WHAT: `you', its answer sent from Telegram; `declined', declined there;
`emacs', answered in Emacs; `on', its agent went on (WHAT: where it is
now); `not', not answered (WHAT: why)."
  (when-let* ((handle (plist-get entry :handle)))
    (+my/telegram-bot-mark-answered handle (if (memq how '(you declined)) 'telegram 'emacs))
    (+my/telegram-bot-edit handle
                           (concat (+my/telegram--question-head entry) "\n\n"
                                   (pcase how
                                     ('you (format "✓ %s" (or (+my/telegram--question-shown entry) "answered")))
                                     ('declined "— declined")
                                     ('emacs "— answered in Emacs")
                                     ('on (format "— no longer asked: %s" what))
                                     (_ (format "— not answered: %s" what)))))))

;; SENT
(defun +my/telegram--questions-send (agent entry questions where still)
  "Send AGENT's hand's QUESTIONS (`+my/telegram--hand-questions''s), each
its own message, to WHERE (`+my/telegram--crew-asks-where''s, after its
hand's message), STILL saying whether its hand still waits; their
entries kept in ENTRY (`+my/telegram--hands''s), :questions."
  (let* ((key (plist-get entry :key))
         (count (length questions))
         (entries (seq-map-indexed
                   (lambda (question index)
                     (list :question question :index (1+ index) :count count :last (= index (1- count))
                           :picked nil :words nil :handle nil))
                   questions)))
    (plist-put entry :questions entries)
    (dolist (question entries)
      (plist-put question :handle
                 (+my/telegram-bot-send
                  (+my/telegram--question-text question)
                  :buttons (+my/telegram--question-buttons question)
                  ;; A reply to it: your words for this question alone.
                  :about (list :agent agent :hand key
                               :hand-question (plist-get (plist-get question :question) :key))
                  :still still
                  :callback (lambda (value _about) (+my/telegram--question-press agent key question value))
                  :chat (plist-get where :chat) :thread (plist-get where :thread)
                  :label (plist-get where :label))))))

(defun +my/telegram--question-current-p (agent key question)
  "Non-nil if QUESTION (an entry) is of AGENT's hand KEY, still waiting
here."
  (when-let* ((entry (gethash agent +my/telegram--hands)))
    (and (equal (plist-get entry :key) key)
         (memq question (plist-get entry :questions))
         entry)))

;; PICKED, YOUR WORDS
(defun +my/telegram--question-press (agent key question value)
  "VALUE pressed under QUESTION's message (an entry of AGENT's hand KEY):
\(pick . LABEL), an option picked, kept; `submit', all sent; `decline',
none answered. Its hand no longer that one: its message says so."
  (when value
    (if-let* ((entry (+my/telegram--question-current-p agent key question)))
        (pcase value
          (`(pick . ,label)
           (let ((picked (plist-get question :picked)))
             (if (plist-get (plist-get question :question) :multiple)
                 (plist-put question :picked (if (member label picked)
                                                 (remove label picked)
                                               (append picked (list label))))
               (plist-put question :picked (list label))
               (plist-put question :words nil)))
           (+my/telegram--question-redraw question))
          ('submit (+my/telegram--questions-submit agent entry))
          ('decline (+my/telegram--questions-decline agent entry)))
      (+my/telegram--question-settle
       question 'not (format "%s no longer asks that" (agent-workspace-agent-name agent))))))

(defun +my/telegram--question-words (agent about text)
  "TEXT, your reply to the message of AGENT's question ABOUT names (its
:hand and :hand-question): kept as its answer in your own words, not
sent. Nil if kept, else why not."
  (let* ((key (plist-get about :hand))
         (question (seq-find (lambda (entry)
                               (equal (plist-get (plist-get entry :question) :key) (plist-get about :hand-question)))
                             (+my/telegram--hand-questions-sent agent))))
    (cond ((not (and question (+my/telegram--question-current-p agent key question)))
           (format "Not kept: %s no longer asks that." (agent-workspace-agent-name agent)))
          ((not (plist-get (plist-get question :question) :free))
           (format "Not kept: \"%s\" takes one of its options: pick it."
                   (+my/telegram--question-heading (plist-get question :question))))
          (t
           (plist-put question :words text)
           (unless (plist-get (plist-get question :question) :multiple)
             (plist-put question :picked nil))
           (+my/telegram--question-redraw question)
           nil))))

;; SUBMIT, DECLINE
(defun +my/telegram--questions-summary (entries)
  "ENTRIES' answers, in a line: \"Next: Rebuild; Branches: main, next\"."
  (mapconcat (lambda (entry)
               (format "%s: %s" (+my/telegram--question-heading (plist-get entry :question))
                       (+my/telegram--question-shown entry)))
             entries "; "))

(defun +my/telegram--questions-still-p (agent key)
  "Non-nil if AGENT's hand is still the one KEY names."
  (and (eq (agent-workspace-agent-state agent) 'hand)
       (equal (agent-workspace--ask-key (agent-workspace-agent-ask agent)) key)))

(defun +my/telegram--questions-sent-or-said (agent entry function)
  "FUNCTION called to answer AGENT's hand ENTRY (`+my/telegram--hands''s),
its entry forgotten meanwhile (its hand lowered within the call isn't
\"answered in Emacs\"). A user error: its hand still the same, it's kept
and the error said, nothing settled; else its messages say why. Non-nil
if FUNCTION returned."
  (remhash agent +my/telegram--hands)
  (condition-case err
      (progn (funcall function) t)
    (user-error
     (if (+my/telegram--questions-still-p agent (plist-get entry :key))
         (progn (puthash agent entry +my/telegram--hands)
                (+my/telegram-bot-say (format "Not sent: %s." (error-message-string err))))
       (+my/telegram--hand-settle entry 'not (error-message-string err)))
     nil)))

(defun +my/telegram--questions-submit (agent entry)
  "Submit pressed for AGENT's hand ENTRY: each question's answer sent, at
once (`agent-workspace-hand-answer-questions', with its hand's key), its
messages settled. One left without an answer: said, nothing sent."
  (let* ((questions (plist-get entry :questions))
         (missing (seq-find (lambda (question) (not (+my/telegram--question-answer question))) questions)))
    (if missing
        (let ((question (plist-get missing :question)))
          (+my/telegram-bot-say
           (format "Not sent yet: \"%s\" has no answer. %s, then Submit."
                   (+my/telegram--question-heading question)
                   (cond ((not (plist-get question :options)) "Reply to it with your answer")
                         ((plist-get question :free) "Pick one, or reply to it with your own words")
                         (t "Pick one")))))
      (when (+my/telegram--questions-sent-or-said
             agent entry
             (lambda ()
               (agent-workspace-hand-answer-questions
                agent
                (mapcar (lambda (question)
                          (cons (plist-get (plist-get question :question) :key)
                                (+my/telegram--question-answer question)))
                        questions)
                (plist-get entry :key))))
        (+my/telegram--hand-settle entry 'you (+my/telegram--questions-summary questions))))))

(defun +my/telegram--questions-decline (agent entry)
  "Decline pressed for AGENT's hand ENTRY: none answered
\(`agent-workspace-hand-decline-questions', with its hand's key), its
messages settled."
  (when (+my/telegram--questions-sent-or-said
         agent entry (lambda () (agent-workspace-hand-decline-questions agent (plist-get entry :key))))
    (+my/telegram--hand-settle entry 'declined)))
