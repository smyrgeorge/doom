;;; tests/unit/test-telegram-crew-issues.el -*- lexical-binding: t; -*-
;; config/telegram/crew-issues.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el), its issues fetched as its app fetches them
;; (`agent-workspace-issues-fetched-functions'), bd stood in for, its group
;; linked: an Issues topic only with Beads, its icon 📝, two messages
;; posted without a notification once its issues are fetched, In progress
;; then Next up, each with a Show button per issue (its id alone, as many
;; a row as a phone shows uncut). Their text: each issue in progress, who
;; holds it and for how long (bd asked once per issue); the ready ones in
;; order, their roles, the first 10 and how many more; closed today,
;; blocked. At Emacs: saying so, not edited. Away: a fetch
;; that changes them edits them, nothing changed no edit; back, each
;; edited once saying so. The crew closed: said, the topic closed; back,
;; reopened. Loaded into a running Emacs: posted from what its app last
;; fetched. Show and /show ID: the issue in full, a reply; none such, said;
;; no id, or not in a linked group, how. Written there: how. bd itself run
;; in the project: its JSON, its failure, its timeout.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-issues--group (plist-get +test-telegram-group :id))

(defvar +test-crew-issues-bd nil "bd's runs, the latest first: (PROJECT . ARGS) each.")

(defvar +test-crew-issues-beads t "Non-nil: the stand-in project tracks its issues with Beads.")

(defvar +test-crew-issues-shown nil
  "What bd show finds: ((ID . ALIST)...), ID its full id (bd finds it by
its short one too).")

(defvar +test-crew-issues-started nil
  "What bd list --status in_progress answers: alists, or `error'.")

(defun +test-crew-issues--bd (project args callback)
  "bd, stood in for: ARGS run in PROJECT, kept; CALLBACK given its answer
later, as a process's would come."
  (push (cons project args) +test-crew-issues-bd)
  (run-at-time 0 nil callback
               (pcase args
                 (`("list" . ,_) +test-crew-issues-started)
                 (`("show" ,id . ,_)
                  (if-let* ((issue (cdr (or (assoc id +test-crew-issues-shown)
                                            (assoc (concat "doom-" id) +test-crew-issues-shown)))))
                      (list issue)
                    'error))
                 (_ 'error))))

(defun +test-crew-issues--asked (&rest args)
  "How many times bd was run with ARGS in the stand-in project."
  (seq-count (lambda (run) (equal run (cons "/proj/" args))) +test-crew-issues-bd))

(defun +test-crew-issues--iso (time)
  "TIME (a `float-time') as bd writes it."
  (format-time-string "%FT%TZ" time t))

(defun +test-crew-issues--data (&rest props)
  "The stand-in crew's issues as its app fetches them, PROPS over them: in
progress a1 (ada's) and b2 (grace's, not in the crew); ready c3
\(documenter, P1), d4 (builder, P2), e5 (no role); two blocked; one closed
today; the project's issue prefix doom-."
  (let ((data (list :doing (list (list :id "doom-a1" :title "Lexer escapes" :assignee "ada" :status 'in_progress)
                                 (list :id "doom-b2" :title "Review the parser" :assignee "grace" :status 'in_progress))
                    :ready (list (list :id "doom-c3" :title "Docs for the lexer" :role "documenter" :priority 1)
                                 (list :id "doom-d4" :title "Fix the build" :role "builder" :priority 2)
                                 (list :id "doom-e5" :title "Untriaged" :role nil :priority 3))
                    :blocked (list (list :id "doom-f6" :title "Blocked one") (list :id "doom-g7" :title "Blocked two"))
                    :done (list (list :id "doom-h8" :title "Done today"))
                    :prefix "doom-")))
    (while props
      (setq data (plist-put data (pop props) (pop props))))
    data))

(defun +test-crew-issues--fetch (&optional data)
  "The stand-in crew's issues fetched, DATA (else the default), as its app
tells it."
  (run-hook-with-args 'agent-workspace-issues-fetched-functions "/proj/" (or data (+test-crew-issues--data))))

(defmacro +test-crew-issues--crew (&rest body)
  "BODY on the stand-in crew with Beads, the Issues topic on (edits a
short interval apart), bd stood in for (a1 started 25 minutes ago, b2
when bd doesn't say), you here (the listings' presence hook alone); its
group not linked yet."
  (declare (indent 0))
  `(+test-telegram-crew
     (let ((+my/presence-change-functions (list #'+my/telegram-crew-listing--presence-h))
           (+my/telegram-crew-issues t)
           (+my/telegram-crew-issues-interval 0.3)
           (+test-crew-issues-bd nil)
           (+test-crew-issues-beads t)
           (+test-crew-issues-shown nil)
           (+test-crew-issues-started
            (list (list (cons 'id "doom-a1") (cons 'started_at (+test-crew-issues--iso (- (float-time) 1530))))
                  (list (cons 'id "doom-b2")))))
       (+my/presence-set 'here)
       (cl-letf (((symbol-function '+my/telegram-crew-issues--bd) #'+test-crew-issues--bd)
                 ((symbol-function '+my/telegram-crew-issues--beads-p)
                  (lambda (project) (and (equal project "/proj/") +test-crew-issues-beads))))
         (unwind-protect (progn ,@body)
           (let ((+my/presence-change-functions nil))
             (+my/presence-set 'here)))))))

(defmacro +test-crew-issues (&rest body)
  "BODY as `+test-crew-issues--crew', its group linked, its issues fetched:
both messages posted."
  (declare (indent 0))
  `(+test-crew-issues--crew
     (+test-telegram-crew-link)
     (+test-crew-issues--fetch)
     (+test-crew-issues--posted "doing" "next")
     ,@body))

(defun +test-crew-issues--thread ()
  "The Issues topic's thread, as kept."
  (plist-get (+my/telegram-group-listing "/proj/" :issues) :thread))

(defun +test-crew-issues--kept (key)
  "Message KEY's (doing, next), as kept: (:id :text :footer...)."
  (cdr (assoc key (plist-get (+my/telegram-group-listing "/proj/" :issues) :messages))))

(defun +test-crew-issues--id (key)
  (plist-get (+test-crew-issues--kept key) :id))

(defun +test-crew-issues--posted (&rest keys)
  "Wait until each message of KEYS is posted."
  (dolist (key keys)
    (+test-telegram-wait (lambda () (+test-crew-issues--id key)) (format "the %s message" key))))

(defun +test-crew-issues--posts ()
  "The messages posted in the Issues topic: their params, oldest first."
  (+test-telegram-bot-sent-to +test-crew-issues--group (+test-crew-issues--thread)))

(defun +test-crew-issues--edits (key)
  "The edits of message KEY: their params, oldest first."
  (let ((id (+test-crew-issues--id key)))
    (seq-filter (lambda (params) (and (equal (plist-get params :chat_id) +test-crew-issues--group)
                                      (equal (plist-get params :message_id) id)))
                (+test-telegram-bot-calls-of "editMessageText"))))

(defun +test-crew-issues--edited (key count)
  "Wait until message KEY has COUNT edits: the last one's params."
  (+test-telegram-wait (lambda () (>= (length (+test-crew-issues--edits key)) count))
                       (format "the %s message edited %d times" key count))
  (car (last (+test-crew-issues--edits key))))

(defun +test-crew-issues--labels (markup)
  "MARKUP's buttons, row after row: (LABEL . DATA) each."
  (mapcar (lambda (row)
            (mapcar (lambda (button) (cons (plist-get button :text) (plist-get button :callback_data))) row))
          (plist-get markup :inline_keyboard)))

(defun +test-crew-issues--topic-made ()
  "How many times the Issues topic was asked for: their params."
  (seq-filter (lambda (params) (equal (plist-get params :name) "Issues"))
              (+test-telegram-bot-calls-of "createForumTopic")))

(defconst +test-crew-issues--here
  "\n\n<i>not updated since [0-9][0-9]:[0-9][0-9]: you're at Emacs</i>\\'"
  "How a message ends while you're at Emacs (a regexp).")

(defun +test-crew-issues--said (&optional thread)
  "The texts the bot sent in the group (in topic THREAD if given), oldest
first."
  (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to +test-crew-issues--group thread)))

(defun +test-crew-issues--wait-said (regexp &optional thread)
  "Wait until the bot said what REGEXP matches in the group (topic THREAD
if given): its params."
  (+test-telegram-wait (lambda () (seq-find (lambda (params) (string-match-p regexp (or (plist-get params :text) "")))
                                            (+test-telegram-bot-sent-to +test-crew-issues--group thread)))
                       regexp))

;; ====== ITS TEXT ======

(ert-deftest telegram-crew-issues/in-progress-text ()
  "In progress: each issue's short id and title (escaped), who holds it:
the agent of the crew it's assigned to (its colour and name), else the
one on it, else its assignee, else nobody; for how long, when bd said."
  (+test-crew-issues--crew
    (plist-put (+test-telegram-crew-agent "ken") :issue "doom-k9")
    (puthash "/proj/" (list (cons "doom-a1" (- (float-time) 1530)) (cons "doom-b2" 'unknown))
             +my/telegram-crew-issues--started)
    (let ((data (+test-crew-issues--data
                 :doing (append (plist-get (+test-crew-issues--data) :doing)
                                (list (list :id "doom-k9" :title "A <b> title" :status 'in_progress)
                                      (list :id "other-z1" :title "Nobody's" :status 'in_progress))))))
      (should (equal (+my/telegram-crew-issues--doing-text "/proj/" data nil)
                     (concat "🛠 <b>In progress</b> · 4\n\n"
                             "• <b>a1</b> Lexer escapes\n🔵 ada · 25m\n"
                             "• <b>b2</b> Review the parser\n👤 grace\n"
                             "• <b>k9</b> A &lt;b&gt; title\n🟣 ken\n"
                             "• <b>other-z1</b> Nobody's\nnobody")))
      (should (equal (+my/telegram-crew-issues--doing-text "/proj/" (+test-crew-issues--data :doing nil) nil)
                     "🛠 <b>In progress</b> · 0\n\nNothing in progress.")))))

(ert-deftest telegram-crew-issues/next-up-text ()
  "Next up: the ready issues in order, each with its role (or none), one
given to an agent meanwhile left out; the first 10, how many more; then
how many closed today and blocked."
  (should (equal (+my/telegram-crew-issues--next-text (+test-crew-issues--data) nil)
                 (concat "⏭ <b>Next up</b> · 3\n\n"
                         "1. <b>c3</b> · documenter: Docs for the lexer\n"
                         "2. <b>d4</b> · builder: Fix the build\n"
                         "3. <b>e5</b> · no role: Untriaged\n\n"
                         "✅ 1 closed today · ⛔ 2 blocked")))
  (let* ((ready (cl-loop for n from 1 to 13
                         collect (list :id (format "doom-r%d" n) :title (format "Ready %d" n) :role "builder")))
         (text (+my/telegram-crew-issues--next-text
                (+test-crew-issues--data :ready (cons (list :id "doom-r0" :title "Given" :role "builder" :given "ada")
                                                      ready)
                                         :done nil :blocked nil)
                nil)))
    (should (string-prefix-p "⏭ <b>Next up</b> · 13\n\n1. <b>r1</b> · builder: Ready 1\n" text))
    (should (string-match-p "\n10\\. <b>r10</b> · builder: Ready 10\n… and 3 more\n\n✅ 0 closed today · ⛔ 0 blocked\\'" text))
    (should-not (string-match-p "Given\\|r11" text)))
  (should (equal (+my/telegram-crew-issues--next-text (+test-crew-issues--data :ready nil) nil)
                 "⏭ <b>Next up</b> · 0\n\nNothing ready.\n\n✅ 1 closed today · ⛔ 2 blocked")))

(ert-deftest telegram-crew-issues/show-text ()
  "Show: the issue in full, as bd show gives it: its id and title; type,
priority, status, assignee; labels; its epic; its description, design,
acceptance criteria, notes, why it was closed (those it has)."
  (should (equal (+my/telegram-crew-issues-text
                  '((id . "doom-a1") (title . "Lexer escapes") (issue_type . "bug") (priority . 1)
                    (status . "in_progress") (assignee . "ada") (labels "build" "lexer") (parent . "doom-e0")
                    (dependencies ((id . "doom-e0") (title . "The lexer") (dependency_type . "parent-child")))
                    (description . "Escapes in strings are wrong.\n") (design . "")
                    (acceptance_criteria . "A test for \\t.") (notes . "Check \\n too.")))
                 (concat "**doom-a1** Lexer escapes\n"
                         "bug · P1 · in progress · ada\n"
                         "Labels: build, lexer\n"
                         "Part of doom-e0: The lexer\n"
                         "\nEscapes in strings are wrong.\n"
                         "\n**Acceptance criteria**\nA test for \\t.\n"
                         "\n**Notes**\nCheck \\n too.")))
  (should (equal (+my/telegram-crew-issues-text
                  '((id . "doom-h8") (title . "Done") (issue_type . "task") (priority . 2) (status . "closed")
                    (close_reason . "Merged it.")))
                 "**doom-h8** Done\ntask · P2 · closed\n\n**Closed**\nMerged it.")))

;; ====== ITS BUTTONS ======

(defconst +test-crew-issues--phone '((3 . 7) (2 . 14) (1 . 30))
  "What a phone shows of a button uncut, by how many share its row:
\((COUNT . COLUMNS)...). A third of its width cut \"📄 raf2.9.2\".")

(defun +test-crew-issues--buttons (ids &optional prefix)
  "The Show buttons of an In progress message listing IDS, the project's
issue prefix doom- (PREFIX t) or not known (nil): their rows of
\(LABEL . DATA), each label checked to fit a phone uncut."
  (let (rows)
    (+test-crew-issues--crew
      (puthash "/proj/" (+test-crew-issues--data
                         :doing (mapcar (lambda (id) (list :id id :title id :status 'in_progress)) ids)
                         :prefix (if (eq prefix t) "doom-" prefix))
               +my/telegram-crew-issues--data)
      (setq rows (+test-crew-issues--labels (+my/telegram-crew-issues--keyboard (cons "/proj/" 'doing)))))
    (dolist (row rows)
      (dolist (button row)
        (should (<= (string-width (car button)) (alist-get (length row) +test-crew-issues--phone)))))
    rows))

(ert-deftest telegram-crew-issues/show-buttons-fit-a-phone ()
  "Show's buttons: each issue's id as its message shows it, nothing more;
its data the whole id. As many a row as a phone shows uncut: three
when each fits 7 columns, two when 14, else one; in the issues' order."
  (should (equal (+test-crew-issues--buttons '("doom-pbk.237" "doom-raf2.12" "doom-yg4p" "doom-pbk.240") t)
                 '((("pbk.237" . "iss:show:doom-pbk.237") ("raf2.12" . "iss:show:doom-raf2.12")
                    ("yg4p" . "iss:show:doom-yg4p"))
                   (("pbk.240" . "iss:show:doom-pbk.240")))))
  (should (equal (+test-crew-issues--buttons '("doom-pbk.237" "doom-raf2.9.2" "doom-pbk.238") t)
                 '((("pbk.237" . "iss:show:doom-pbk.237") ("raf2.9.2" . "iss:show:doom-raf2.9.2"))
                   (("pbk.238" . "iss:show:doom-pbk.238")))))
  ;; Its prefix not known: whole ids.
  (should (equal (+test-crew-issues--buttons '("doom-raf2.9.2" "doom-pbk.237") nil)
                 '((("doom-raf2.9.2" . "iss:show:doom-raf2.9.2") ("doom-pbk.237" . "iss:show:doom-pbk.237")))))
  (should (equal (+test-crew-issues--buttons '("doom-pbk.237" "doom-a-rather-long-name.12") t)
                 '((("pbk.237" . "iss:show:doom-pbk.237"))
                   (("a-rather-long-name.12" . "iss:show:doom-a-rather-long-name.12"))))))

;; ====== THE TOPIC ======

(ert-deftest telegram-crew-issues/linked-a-topic-two-messages ()
  "Linked: an Issues topic, its icon 📝, kept with the link; nothing in it
until the issues are fetched; then In progress and Next up, in that
order, no notification, never pinned, saying you're at Emacs, each with
a Show button per issue, three in a row. bd asked when the issues in
progress started, once."
  (+test-crew-issues--crew
    (+test-telegram-crew-link)
    (+test-telegram-wait (lambda () (+test-crew-issues--thread)) "the Issues topic")
    (should (equal (mapcar (lambda (params) (plist-get params :icon_custom_emoji_id)) (+test-crew-issues--topic-made))
                   '("5373251851074415873")))
    (+test-telegram-settle 0.2)
    (should-not (+test-crew-issues--posts))
    (+test-crew-issues--fetch)
    (+test-crew-issues--posted "doing" "next")
    (let ((posts (+test-crew-issues--posts)))
      (should (equal (mapcar (lambda (params) (plist-get params :message_id)) posts)
                     (list (+test-crew-issues--id "doing") (+test-crew-issues--id "next"))))
      (should (string-match-p (concat "\\`🛠 <b>In progress</b> · 2\n\n• <b>a1</b> Lexer escapes\n🔵 ada"
                                      "[^\0]*" +test-crew-issues--here)
                              (plist-get (car posts) :text)))
      (should (string-match-p (concat "\\`⏭ <b>Next up</b> · 3\n\n1\\. <b>c3</b>[^\0]*⛔ 2 blocked"
                                      +test-crew-issues--here)
                              (plist-get (cadr posts) :text)))
      (dolist (params posts)
        (should (plist-get params :disable_notification))
        (should (equal (plist-get params :parse_mode) "HTML")))
      (should (equal (+test-crew-issues--labels (plist-get (car posts) :reply_markup))
                     '((("a1" . "iss:show:doom-a1") ("b2" . "iss:show:doom-b2")))))
      (should (equal (+test-crew-issues--labels (plist-get (cadr posts) :reply_markup))
                     '((("c3" . "iss:show:doom-c3") ("d4" . "iss:show:doom-d4") ("e5" . "iss:show:doom-e5"))))))
    (should-not (+test-telegram-bot-calls-of "pinChatMessage"))
    (should (= (length (+test-crew-issues--topic-made)) 1))
    (+test-telegram-settle 0.5)
    (should (= (+test-crew-issues--asked "list" "--status" "in_progress" "--json" "--limit" "0") 1))
    ;; At Emacs: a fetch changing them, no edit.
    (+test-crew-issues--fetch (+test-crew-issues--data :ready nil))
    (+test-telegram-settle 0.5)
    (should-not (+test-telegram-bot-calls-of "editMessageText"))
    (should (= (length (+test-crew-issues--posts)) 2))))

(ert-deftest telegram-crew-issues/no-beads-no-topic ()
  "A project without Beads: no Issues topic, nothing posted."
  (+test-crew-issues--crew
    (setq +test-crew-issues-beads nil)
    (+test-telegram-crew-link)
    (+test-crew-issues--fetch)
    (+test-telegram-settle 0.3)
    (should-not (+test-crew-issues--topic-made))
    (should-not (+test-crew-issues--thread))))

(ert-deftest telegram-crew-issues/away-follows-the-issues ()
  "Away: each brought up to date at once (for how long, as bd said); an
issue taken (in progress now, no longer next) edits both, bd asked when
it started; the same fetch again, no edit. Back at Emacs: each edited
once, saying so; a fetch after, no edit."
  (+test-crew-issues
    (+my/presence-set 'away)
    (let ((doing (plist-get (+test-crew-issues--edited "doing" 1) :text)))
      (should (string-match-p "\n🔵 ada · 25m\n• <b>b2</b> Review the parser\n👤 grace\\'" doing)))
    (+test-crew-issues--edited "next" 1)
    (push (list (cons 'id "doom-d4") (cons 'started_at (+test-crew-issues--iso (- (float-time) 3900))))
          +test-crew-issues-started)
    (let ((taken (+test-crew-issues--data
                  :doing (append (plist-get (+test-crew-issues--data) :doing)
                                 (list (list :id "doom-d4" :title "Fix the build" :assignee "ken")))
                  :ready (seq-remove (lambda (issue) (equal (plist-get issue :id) "doom-d4"))
                                     (plist-get (+test-crew-issues--data) :ready)))))
      (+test-crew-issues--fetch taken)
      (should (string-match-p "\n• <b>d4</b> Fix the build\n🟣 ken · 1h 5m\\'"
                              (plist-get (+test-telegram-wait
                                          (lambda () (seq-find (lambda (params) (string-match-p "ken · 1h" (plist-get params :text)))
                                                               (+test-crew-issues--edits "doing"))))
                                         :text)))
      (should (string-match-p "\\`⏭ <b>Next up</b> · 2\n\n1\\. <b>c3</b>[^\n]+\n2\\. <b>e5</b>"
                              (plist-get (+test-crew-issues--edited "next" 2) :text)))
      (should (equal (+test-crew-issues--labels (plist-get (car (last (+test-crew-issues--edits "doing"))) :reply_markup))
                     '((("a1" . "iss:show:doom-a1") ("b2" . "iss:show:doom-b2") ("d4" . "iss:show:doom-d4")))))
      (should (= (+test-crew-issues--asked "list" "--status" "in_progress" "--json" "--limit" "0") 2))
      (let ((doing (length (+test-crew-issues--edits "doing")))
            (next (length (+test-crew-issues--edits "next"))))
        (+test-crew-issues--fetch taken)
        (+test-telegram-settle 0.6)
        (should (= (length (+test-crew-issues--edits "doing")) doing))
        (should (= (length (+test-crew-issues--edits "next")) next))
        (should (= (+test-crew-issues--asked "list" "--status" "in_progress" "--json" "--limit" "0") 2))
        (+my/presence-set 'here)
        (should (string-match-p +test-crew-issues--here (plist-get (+test-crew-issues--edited "doing" (1+ doing)) :text)))
        (should (string-match-p +test-crew-issues--here (plist-get (+test-crew-issues--edited "next" (1+ next)) :text)))
        (+test-crew-issues--fetch)
        (+test-telegram-settle 0.6)
        (should (= (length (+test-crew-issues--edits "doing")) (1+ doing)))
        (should (= (length (+test-crew-issues--edits "next")) (1+ next)))
        (should (= (length (+test-crew-issues--posts)) 2))))))

(ert-deftest telegram-crew-issues/an-agent-renamed-its-line-follows ()
  "Away, an agent renamed (its issue's assignee its old name until bd's
fetched again): its line in In progress follows, the agent on it."
  (+test-crew-issues
    (+my/presence-set 'away)
    (+test-crew-issues--edited "doing" 1)
    (let ((ada (+test-telegram-crew-agent "ada")))
      (plist-put ada :issue "doom-a1")
      (plist-put ada :name "linus")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (should (string-match-p "\\`[^\0]+\n🔵 linus · 25m\n• <b>b2</b>"
                              (plist-get (+test-crew-issues--edited "doing" 2) :text))))))

(ert-deftest telegram-crew-issues/crew-closed-then-back ()
  "The crew closing: each message says so, its buttons gone; the topic
closed after them. Back: reopened, the same messages brought up to date,
their buttons back."
  (+test-crew-issues
    (let ((thread (+test-crew-issues--thread))
          (ids (list (+test-crew-issues--id "doing") (+test-crew-issues--id "next"))))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "closeForumTopic")))
                           "the Issues topic closed")
      (let ((closed (+test-crew-issues--edited "doing" 1)))
        (should (string-match-p "\\`🛠 <b>In progress</b>[^\0]+\n\n<i>not updated since [0-9:]+: its crew is closed in Emacs</i>\\'"
                                (plist-get closed :text)))
        (should-not (plist-member closed :reply_markup)))
      (+test-crew-issues--edited "next" 1)
      (should (plist-get (+my/telegram-group-listing "/proj/" :issues) :closed))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-wait (lambda () (seq-some (lambda (params) (equal (plist-get params :message_thread_id) thread))
                                                (+test-telegram-bot-calls-of "reopenForumTopic")))
                           "reopened")
      (let ((back (+test-crew-issues--edited "doing" 2)))
        (should (string-match-p +test-crew-issues--here (plist-get back :text)))
        (should (equal (+test-crew-issues--labels (plist-get back :reply_markup))
                       '((("a1" . "iss:show:doom-a1") ("b2" . "iss:show:doom-b2"))))))
      (+test-crew-issues--edited "next" 2)
      (should-not (plist-get (+my/telegram-group-listing "/proj/" :issues) :closed))
      (should (equal (list (+test-crew-issues--id "doing") (+test-crew-issues--id "next")) ids))
      (should (= (length (+test-crew-issues--posts)) 2)))))

(ert-deftest telegram-crew-issues/bot-started-from-what-its-app-fetched ()
  "The bot started (Emacs started again, or this file loaded into a
running Emacs), its crew linked before, no fetch told since: both
messages posted at once, from the issues its app last fetched."
  (+test-crew-issues--crew
    (let ((+my/telegram-crew-issues nil))
      (+test-telegram-crew-link)
      (+test-telegram-settle 0.2))
    (should-not (+test-crew-issues--topic-made))
    (cl-letf (((symbol-function 'agent-workspace--issues-data)
               (lambda (project) (and (equal project "/proj/") (+test-crew-issues--data)))))
      (run-hooks '+my/telegram-bot-started-functions)
      (+test-crew-issues--posted "doing" "next"))
    (should (= (length (+test-crew-issues--topic-made)) 1))
    (should (string-prefix-p "⏭ <b>Next up</b> · 3\n\n1. <b>c3</b>" (plist-get (cadr (+test-crew-issues--posts)) :text)))
    (should (= (length (+test-crew-issues--posts)) 2))))

;; ====== SHOW ======

(ert-deftest telegram-crew-issues/show-button-sends-the-issue ()
  "Show pressed: bd show run in the group's project, the issue in full a
reply to that message, in the Issues topic; nothing in the popup. The
crew closed too. No such issue: said there."
  (+test-crew-issues
    (setq +test-crew-issues-shown
          '(("doom-c3" (id . "doom-c3") (title . "Docs for the lexer") (issue_type . "task") (priority . 1)
             (status . "open") (description . "Write **docs/lexer.md**."))))
    (let ((next (+test-crew-issues--id "next"))
          (thread (+test-crew-issues--thread)))
      (+test-telegram-bot-press "iss:show:doom-c3" next :chat +test-telegram-group :thread thread)
      (let ((shown (+test-crew-issues--wait-said "\\`<b>doom-c3</b> Docs for the lexer\n" thread)))
        (should (equal (plist-get (plist-get shown :reply_parameters) :message_id) next))
        (should (string-match-p "\ntask · P1 · open\n\nWrite <b>docs/lexer.md</b>\\.\\'" (plist-get shown :text))))
      (should (= (+test-crew-issues--asked "show" "doom-c3" "--json") 1))
      (let ((id (format "cb%d" +test-telegram-bot--update-id)))
        (should-not (plist-get (+test-telegram-wait
                                (lambda () (seq-find (lambda (params) (equal (plist-get params :callback_query_id) id))
                                                     (+test-telegram-bot-calls-of "answerCallbackQuery")))
                                "the press answered")
                               :text)))
      (run-hook-with-args 'agent-workspace-closing-functions "/proj/")
      (+test-telegram-bot-press "iss:show:doom-zz" next :chat +test-telegram-group :thread thread)
      (should (equal (plist-get (plist-get (+test-crew-issues--wait-said "\\`No issue doom-zz in " thread) :reply_parameters)
                                :message_id)
                     next)))))

(ert-deftest telegram-crew-issues/show-command ()
  "/show ID anywhere in the group: the issue in full, a reply to it (its
short id found by bd); no id, how; in your chat with the bot, where."
  (+test-crew-issues
    (setq +test-crew-issues-shown '(("doom-a1" (id . "doom-a1") (title . "Lexer escapes") (description . "Fix it."))))
    (let ((asked (+test-telegram-bot-message "/show a1" :chat +test-telegram-group)))
      (let ((shown (+test-crew-issues--wait-said "\\`<b>doom-a1</b> Lexer escapes\n\nFix it\\.\\'")))
        (should-not (plist-get shown :message_thread_id))
        (should (equal (plist-get (plist-get shown :reply_parameters) :message_id)
                       (plist-get (plist-get asked :message) :message_id)))))
    (should (= (+test-crew-issues--asked "show" "a1" "--json") 1))
    (+test-telegram-bot-message "/show@stand_in_emacs_bot a1" :chat +test-telegram-group
                                :thread (+test-crew-issues--thread))
    (+test-telegram-wait (lambda () (= (length (seq-filter (lambda (text) (string-prefix-p "<b>doom-a1</b>" text))
                                                          (+test-crew-issues--said)))
                                       2))
                         "shown in the Issues topic")
    (should (+test-crew-issues--wait-said "\\`<b>doom-a1</b>" (+test-crew-issues--thread)))
    (+test-telegram-bot-message "/show" :chat +test-telegram-group)
    (+test-crew-issues--wait-said "\\`Say which: /show ID")
    (+test-telegram-bot-message "/show a1")
    (+test-telegram-wait (lambda () (string-prefix-p "Send /show ID in a crew's group"
                                                     (or (plist-get (+test-telegram-bot-last-sent) :text) "")))
                         "where, said")
    (should (= (+test-crew-issues--asked "show" "a1" "--json") 2))))

(ert-deftest telegram-crew-issues/written-there ()
  "In the Issues topic: #name to that agent; anything else, how to see an
issue."
  (+test-crew-issues
    (+test-telegram-bot-message "#ada build it" :chat +test-telegram-group :thread (+test-crew-issues--thread))
    (+test-telegram-bot-handled)
    (should (equal (mapcar (lambda (done) (list (nth 1 done) (nth 2 done)))
                           (seq-filter (lambda (done) (eq (car done) 'send)) +test-telegram-crew-done))
                   '(("ada" "[Telegram] build it"))))
    (+test-telegram-bot-message "what's next?" :chat +test-telegram-group :thread (+test-crew-issues--thread))
    (+test-crew-issues--wait-said "\\`To see an issue in full, press its button, or send /show ID\\."
                                  (+test-crew-issues--thread))))

;; ====== BD ======

(ert-deftest telegram-crew-issues/bd-runs-in-the-project ()
  "bd run in the project, in the background: its JSON; failing, `error';
no answer in time, stopped, `error'; not there, `error' (later)."
  (let* ((dir (make-temp-file (+test-tmp-file "issues-bd-") t))
         (bin (expand-file-name "bin" dir))
         (exec-path (cons bin exec-path))
         (process-environment (cons (concat "PATH=" bin ":" (getenv "PATH")) process-environment))
         (answers nil))
    (make-directory bin)
    (with-temp-file (expand-file-name "bd" bin)
      (insert "#!/bin/sh\n"
              "case \"$1\" in\n"
              "  show) printf '[{\"id\":\"%s\",\"where\":\"%s\"}]' \"$2\" \"$(pwd)\" ;;\n"
              "  hang) sleep 5 ;;\n"
              "  *) echo nope >&2; exit 1 ;;\n"
              "esac\n"))
    (set-file-modes (expand-file-name "bd" bin) #o755)
    (+my/telegram-crew-issues--bd dir '("show" "doom-a1" "--json") (lambda (json) (push (cons 'show json) answers)))
    (+my/telegram-crew-issues--bd dir '("list") (lambda (json) (push (cons 'list json) answers)))
    (let ((+my/telegram-crew-issues--bd-timeout 0.3))
      (+my/telegram-crew-issues--bd dir '("hang") (lambda (json) (push (cons 'hang json) answers))))
    (let ((exec-path nil)
          (process-environment (cons "PATH=" process-environment)))
      (should-not (+my/telegram-crew-issues--bd dir '("show" "doom-a1") (lambda (json) (push (cons 'none json) answers))))
      (should-not (assq 'none answers)))
    (+test-telegram-wait (lambda () (= (length answers) 4)) "bd's answers" 4)
    (let ((shown (car (alist-get 'show answers))))
      (should (equal (alist-get 'id shown) "doom-a1"))
      ;; Run in the project.
      (should (string-suffix-p (file-name-nondirectory (directory-file-name dir)) (alist-get 'where shown))))
    (should (eq (alist-get 'list answers) 'error))
    (should (eq (alist-get 'hang answers) 'error))
    (should (eq (alist-get 'none answers) 'error))))
