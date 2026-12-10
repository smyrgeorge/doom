;;; tests/unit/test-telegram-crew-topics.el -*- lexical-binding: t; -*-
;; config/telegram/crew-topics.el, on the stand-in Telegram and crew
;; (tests/helper-telegram.el): a topic per agent in its crew's group, made
;; as the group is linked (named by its name and role, its colour's icon)
;; and as an agent joins; given again, not made again; asked twice while
;; made, made once; renamed with a new name or role; closed when it leaves
;; or the crew closes, reopened when it's back, after Emacs restarts too;
;; gone in Telegram, made again; refused, said once; a crew not linked,
;; nothing.

(+test-load "config/emacs" "config/presence" "config/telegram")
(load (expand-file-name "../helper-telegram" (file-name-directory (or load-file-name buffer-file-name))) nil t)

(defconst +test-crew-topics--group (plist-get +test-telegram-group :id))

(defun +test-crew-topics--made ()
  "The topics made (createForumTopic): (NAME ICON-COLOR) each, oldest first."
  (mapcar (lambda (params) (list (plist-get params :name) (plist-get params :icon_color)))
          (+test-telegram-bot-calls-of "createForumTopic")))

(defun +test-crew-topics--topic (agent)
  "AGENT's topic, waited for: (CHAT THREAD)."
  (let (got)
    (+my/telegram-crew-topic agent (lambda (chat thread) (setq got (list chat thread))))
    (+test-telegram-wait (lambda () got) "its topic")
    got))

(ert-deftest telegram-crew-topics/linked-a-topic-per-agent ()
  "Linked: a topic for each agent, its name and role, its colour's icon,
kept with the link; given again, not made again."
  (+test-telegram-crew
    (+test-telegram-crew-link)
    (should (equal (+test-crew-topics--made) '(("ada · builder" 7322096) ("ken · reviewer" 13338331))))
    (should (equal (mapcar (lambda (params) (plist-get params :chat_id)) (+test-telegram-bot-calls-of "createForumTopic"))
                   (list +test-crew-topics--group +test-crew-topics--group)))
    (let ((ada (+test-telegram-crew-agent "ada")))
      (should (equal (+test-crew-topics--topic ada) (list +test-crew-topics--group (+test-telegram-crew-thread "ada")))))
    (should (= (length (+test-crew-topics--made)) 2))
    (should (equal (+my/telegram-crew-topic-agent +test-crew-topics--group (+test-telegram-crew-thread "ken"))
                   (+test-telegram-crew-agent "ken")))
    (should-not (+my/telegram-crew-topic-agent +test-crew-topics--group 1))))

(ert-deftest telegram-crew-topics/an-agent-joining ()
  (+test-telegram-crew
    (+test-telegram-crew-link)
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'waking)))
      (setq +test-telegram-crew-agents (append +test-telegram-crew-agents (list eve)))
      (run-hook-with-args 'agent-workspace-change-functions eve 'created)
      (+test-telegram-wait (lambda () (+test-telegram-crew-thread "eve")) "eve's topic"))
    (should (equal (car (last (+test-crew-topics--made))) '("eve · tester" 9367192)))))

(ert-deftest telegram-crew-topics/asked-twice-made-once ()
  (+test-telegram-crew
    (+my/telegram-groups--link "/proj/" +test-telegram-group nil)
    (let ((eve (list :name "eve" :role "tester" :colour "green" :project "/proj/" :state 'desk))
          got)
      (+my/telegram-crew-topic eve (lambda (_chat thread) (push thread got)))
      (+my/telegram-crew-topic eve (lambda (_chat thread) (push thread got)))
      (+test-telegram-wait (lambda () (= (length got) 2)) "both told")
      (should (equal (car got) (cadr got)))
      (should (= (seq-count (lambda (made) (equal (car made) "eve · tester")) (+test-crew-topics--made)) 1)))))

(ert-deftest telegram-crew-topics/renamed ()
  "A new name: its topic follows it, renamed; a new role: renamed."
  (+test-telegram-crew
    (+test-telegram-crew-link)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (thread (+test-telegram-crew-thread "ada")))
      (plist-put ada :name "ava")
      (run-hook-with-args 'agent-workspace-renamed-functions ada "ada")
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "editForumTopic")) "renamed")
      (should (equal (+test-telegram-crew-thread "ava") thread))
      (should-not (+test-telegram-crew-thread "ada"))
      (plist-put ada :role "lead")
      (run-hook-with-args 'agent-workspace-change-functions ada 'role)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "editForumTopic")) 2)) "renamed again")
      (should (equal (mapcar (lambda (params) (list (plist-get params :message_thread_id) (plist-get params :name)))
                             (+test-telegram-bot-calls-of "editForumTopic"))
                     (list (list thread "ava · builder") (list thread "ava · lead")))))))

(ert-deftest telegram-crew-topics/closed-and-reopened ()
  "Gone from the crew: closed; back: reopened, the same topic; its crew
closed, every topic closed; Emacs started again: the same topics,
reopened as the crew comes back."
  (+test-telegram-crew
    (+test-telegram-crew-link)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (ken (+test-telegram-crew-agent "ken"))
          (thread (+test-telegram-crew-thread "ada")))
      (run-hook-with-args 'agent-workspace-change-functions ada 'forgotten)
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "closeForumTopic")) "closed")
      (should (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :closed))
      (run-hook-with-args 'agent-workspace-change-functions ada 'created)
      (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "reopenForumTopic")) "reopened")
      (+test-telegram-wait (lambda () (not (plist-get (cdr (assoc "ada" (+my/telegram-group-topics "/proj/"))) :closed)))
                           "open")
      (should (equal (+test-telegram-crew-thread "ada") thread))
      (dolist (agent (list ada ken))
        (run-hook-with-args 'agent-workspace-change-functions agent 'closed))
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "closeForumTopic")) 3)) "all closed")
      ;; Emacs started again: read from the file.
      (setq +my/telegram-groups--read nil +my/telegram-groups--links nil)
      (run-hook-with-args 'agent-workspace-change-functions ken 'created)
      (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "reopenForumTopic")) 2)) "ken's reopened")
      (should (= (length (+test-crew-topics--made)) 2)))))

(ert-deftest telegram-crew-topics/gone-in-telegram-made-again ()
  "Its topic deleted in Telegram: a message there refused, sent to General
instead; its next topic a new one. Reopening one gone: a new one."
  (+test-telegram-crew
    (+test-telegram-crew-link)
    (let ((ada (+test-telegram-crew-agent "ada"))
          (thread (+test-telegram-crew-thread "ada")))
      (push '("sendMessage" . (:ok nil :error_code 400 :description "Bad Request: message thread not found"))
            +test-telegram-bot-replies)
      (+my/telegram-bot-send "hello" :chat +test-crew-topics--group :thread thread)
      (+test-telegram-wait (lambda () (seq-find (lambda (params) (equal (plist-get params :text) "hello"))
                                                (+test-telegram-bot-sent-to +test-crew-topics--group)))
                           "sent to General")
      (should-not (plist-get (seq-find (lambda (params) (equal (plist-get params :text) "hello"))
                                       (+test-telegram-bot-sent-to +test-crew-topics--group))
                             :message_thread_id))
      (should-not (+test-telegram-crew-thread "ada"))
      (should-not (equal (cadr (+test-crew-topics--topic ada)) thread))
      (should (= (length (+test-crew-topics--made)) 3))
      (let ((ken (+test-telegram-crew-agent "ken")))
        (run-hook-with-args 'agent-workspace-change-functions ken 'forgotten)
        (+test-telegram-wait (lambda () (+test-telegram-bot-calls-of "closeForumTopic")) "closed")
        (push '("reopenForumTopic" . (:ok nil :error_code 400 :description "Bad Request: TOPIC_ID_INVALID"))
              +test-telegram-bot-replies)
        (run-hook-with-args 'agent-workspace-change-functions ken 'created)
        (+test-telegram-wait (lambda () (= (length (+test-crew-topics--made)) 4)) "ken's made again")))))

(ert-deftest telegram-crew-topics/refused-said-once ()
  "Telegram refusing to make topics: said once, in General and in Emacs;
those waiting get no topic."
  (+test-telegram-crew
    (push (cons "createForumTopic" (lambda (_) '(:ok nil :error_code 400 :description "Bad Request: not enough rights to create a topic")))
          +test-telegram-bot-replies)
    (let (said)
      (cl-letf (((symbol-function 'message) (lambda (format &rest args) (push (apply #'format format args) said))))
        (+my/telegram-groups--link "/proj/" +test-telegram-group nil)
        (+test-telegram-wait (lambda () (= (length (+test-telegram-bot-calls-of "createForumTopic")) 2)) "both tried")
        (+test-telegram-settle 0.1)
        (should (equal (cadr (+test-crew-topics--topic (+test-telegram-crew-agent "ada"))) nil)))
      (should (= (seq-count (lambda (text) (string-search "I can't make a topic" text))
                            (mapcar (lambda (params) (plist-get params :text)) (+test-telegram-bot-sent-to +test-crew-topics--group)))
                 1))
      (should (seq-some (lambda (line) (string-search "no topic for ada" line)) said))
      (should-not (+my/telegram-group-topics "/proj/")))))

(ert-deftest telegram-crew-topics/a-crew-not-linked-nothing ()
  (+test-telegram-crew
    (let (got)
      (+my/telegram-crew-topic (+test-telegram-crew-agent "ada") (lambda (&rest args) (setq got args)))
      (run-hook-with-args 'agent-workspace-change-functions (+test-telegram-crew-agent "ada") 'created)
      (+test-telegram-settle 0.1)
      (should-not got)
      (should-not (+test-telegram-bot-calls-of "createForumTopic")))))
