;;; $DOOMDIR/config/telegram/crew-requests.el -*- lexical-binding: t; -*-
;; The Requests topic in a crew's group (config/telegram.el, THE REQUESTS
;; TOPIC): what the crew's agents ask of you when they've no thread open to
;; ask in. Loaded from config/telegram.el, after crew-listing.el (the
;; topic's) and crew-board.el (the agents' colours).
;;
;; In a linked group (config/telegram/groups.el), a topic named Requests,
;; its icon ❓: a listing topic without items (crew-listing.el: kept with
;; the link, given its icon, closed with the crew, reopened when it's back),
;; made as the group is linked, as an agent joins (the crew back: reopened)
;; and as the bot starts. Deleted in Telegram (a request there refused, sent
;; to General instead): made again.
;;
;; A REQUEST: what an agent asks of you, of a kind (`+my/telegram-crew-
;; request-kinds'): a raised hand (a permission, a question, a decision:
;; config/telegram/crews.el), here when its agent has no thread open
;; (`+my/telegram-crew-thread-open-p'), or Telegram refused it a topic.
;; Its message: the agent's colour, name and role, its issue, then its
;; kind's mark and what it asks, its options as buttons; a reply to it in
;; your own words answers it, as in the agent's topic. Each kept while it
;; waits, by its message's handle (`+my/telegram-crew-requests--waiting').
;;
;; ANSWERED (here, in Emacs, or by the agent going on): its message edited
;; to say what was chosen and by whom, its buttons gone, so the topic shows
;; what still waits at a glance. The crew closing: each still waiting says
;; so, its buttons gone, then the topic closes.
;;
;; The topic off (`+my/telegram-crew-requests' nil) or refused by Telegram:
;; a request goes to the group's General, labelled with its agent.

(declare-function agent-workspace-crews "agent-workspace-core")
(declare-function agent-workspace-agent-name "agent-workspace-core")
(declare-function agent-workspace-agent-role "agent-workspace-core")
(declare-function agent-workspace-agent-colour "agent-workspace-core")
(declare-function agent-workspace-agent-project "agent-workspace-core")
(declare-function agent-workspace-agent-issue "agent-workspace-core")
(declare-function agent-workspace-agent-issue-title "agent-workspace-core")

(defvar +my/telegram-crew-request-kinds
  '((hand :mark "✋"))
  "The kinds of request an agent makes of you: (KIND :mark MARK)..., MARK
what starts what it asks in the Requests topic. `hand': its raised hand
\(a permission, a question, a decision: config/telegram/crews.el).")

(defvar +my/telegram-crew-requests--waiting (make-hash-table)
  "The requests sent that still wait for you: their message's handle (the
bot's) → (:kind KIND :project PROJECT :agent NAME :body TEXT), TEXT their
message above how to answer it.")

(+my/telegram-crew-listing-define
 'requests
 :title "Requests"
 :icon "5377316857231450742"            ; ❓
 :prop :requests
 :on (lambda () +my/telegram-crew-requests)
 :handles #'ignore)

;; WHERE
(defun +my/telegram-crew-requests-where (agent then)
  "Where a request of AGENT's goes, to THEN as `+my/telegram-bot-send''s
arguments: its crew's Requests topic, (:chat CHAT :thread THREAD :request
t); the topic off or refused by Telegram, the group's General, labelled
with AGENT. Its crew not linked: nothing."
  (let* ((project (agent-workspace-agent-project agent))
         (general (lambda (chat)
                    (funcall then (list :chat chat :thread nil :label (+my/telegram--agent-name agent))))))
    (cond ((not (+my/telegram-group project)))
          ((+my/telegram-crew-listing-on-p 'requests)
           (+my/telegram-crew-listing-topic 'requests project
                                            (lambda (chat thread)
                                              (cond (thread (funcall then (list :chat chat :thread thread :request t)))
                                                    (chat (funcall general chat))))))
          (t (funcall general (+my/telegram-group project))))))

;; A REQUEST
(defun +my/telegram-crew-request-text (kind agent text)
  "A request of KIND from AGENT asking TEXT, as the Requests topic shows it
\(Markdown): AGENT's colour, name and role, its issue and its title, then
KIND's mark and TEXT."
  (let ((issue (agent-workspace-agent-issue agent))
        (title (agent-workspace-agent-issue-title agent))
        (mark (plist-get (alist-get kind +my/telegram-crew-request-kinds) :mark)))
    (concat (or (cdr (assoc (agent-workspace-agent-colour agent) +my/telegram-crew-board--colours)) "⚪")
            (format " **%s** · %s" (agent-workspace-agent-name agent) (agent-workspace-agent-role agent))
            (if issue
                (format "\n📋 %s%s" issue (if (and title (not (string-empty-p title))) (concat " " title) ""))
              "")
            "\n\n" (if mark (concat mark " ") "") text)))

(cl-defun +my/telegram-crew-request-send (kind agent text where &key hint buttons callback still about)
  "Ask you a request of KIND from AGENT, TEXT what it asks, WHERE its
crew's Requests topic (`+my/telegram-crew-requests-where''s): its message
\(`+my/telegram-crew-request-text'), HINT under it (how to answer it),
BUTTONS, CALLBACK, STILL and ABOUT as `+my/telegram-bot-send' takes them.
Kept while it waits. Its handle."
  (let* ((body (+my/telegram-crew-request-text kind agent text))
         (handle (+my/telegram-bot-send (concat body (or hint ""))
                                        :buttons buttons :callback callback :still still :about about
                                        :chat (plist-get where :chat) :thread (plist-get where :thread))))
    (puthash handle (list :kind kind :project (agent-workspace-agent-project agent)
                          :agent (agent-workspace-agent-name agent) :body body)
             +my/telegram-crew-requests--waiting)
    handle))

(defun +my/telegram-crew-request-settle (handle outcome &optional where)
  "HANDLE's request no longer waits: its message edited to the request and
OUTCOME under it (what was chosen and by whom), without how to answer it,
its buttons gone; answered WHERE (telegram; nil, emacs). Non-nil if it
waited."
  (when-let* ((request (gethash handle +my/telegram-crew-requests--waiting)))
    (remhash handle +my/telegram-crew-requests--waiting)
    (+my/telegram-bot-mark-answered handle (or where 'emacs))
    (+my/telegram-bot-edit handle (format "%s\n\n%s" (plist-get request :body) outcome))
    t))

(defun +my/telegram-crew-requests-waiting (project)
  "The handles of PROJECT's requests still waiting, the oldest first."
  (let (handles)
    (maphash (lambda (handle request)
               (when (equal (plist-get request :project) project)
                 (push handle handles)))
             +my/telegram-crew-requests--waiting)
    (sort handles #'<)))

;; THE TOPIC
(defun +my/telegram-crew-requests--topic (project)
  "PROJECT's Requests topic made, or reopened, if it has one (on, the bot
set up, the crew linked)."
  (when (+my/telegram-crew-listing-on-p 'requests)
    (+my/telegram-crew-listing-topic 'requests project #'ignore)))

(defun +my/telegram-crew-requests--linked-h (project _chat)
  "PROJECT's crew just linked to a group: its Requests topic made."
  (+my/telegram-crew-requests--topic project))

(defun +my/telegram-crew-requests--change-h (agent what)
  "AGENT changed (WHAT, `agent-workspace-change-functions'): joined (or its
crew back), its crew's Requests topic made or reopened."
  (when (eq what 'created)
    (+my/telegram-crew-requests--topic (agent-workspace-agent-project agent))))

(defun +my/telegram-crew-requests--closing-h (project)
  "PROJECT's crew closing (`agent-workspace-closing-functions'): each of
its requests still waiting says so, its buttons gone; then its Requests
topic closed. An error only said: the crew closes all the same."
  (with-demoted-errors "Telegram's Requests topic: %S"
    (dolist (handle (+my/telegram-crew-requests-waiting project))
      (+my/telegram-crew-request-settle handle "— no longer asked: its crew closed in Emacs"))
    (when (+my/telegram-crew-listing-on-p 'requests)
      (+my/telegram-crew-listing--close 'requests project))))

(defun +my/telegram-crew-requests--failed-h (chat thread _why)
  "Telegram refused a message to topic THREAD of group CHAT
\(`+my/telegram-bot-group-thread-failed-functions'): the Requests topic,
deleted there, forgotten and made again (that message in General)."
  (when-let* ((project (+my/telegram-group-crew chat))
              ((equal (plist-get (+my/telegram-crew-listing-kept 'requests project) :thread) thread)))
    (+my/telegram-crew-listing--topic-gone 'requests project thread)
    (+my/telegram-crew-requests--topic project)))

(defun +my/telegram-crew-requests--started-h ()
  "The bot started: each linked crew's Requests topic made, or reopened."
  (when (+my/telegram-crew-listing-on-p 'requests)
    (mapc #'+my/telegram-crew-requests--topic (agent-workspace-crews))))

(defun +my/telegram-crew-requests--forget ()
  "The requests waiting forgotten here (the bot forgotten)."
  (clrhash +my/telegram-crew-requests--waiting))

(add-hook '+my/telegram-group-linked-functions #'+my/telegram-crew-requests--linked-h)
(add-hook 'agent-workspace-change-functions #'+my/telegram-crew-requests--change-h)
(add-hook 'agent-workspace-closing-functions #'+my/telegram-crew-requests--closing-h)
(add-hook '+my/telegram-bot-group-thread-failed-functions #'+my/telegram-crew-requests--failed-h)
;; After crew-listing.el's: a topic refused before asked again.
(add-hook '+my/telegram-bot-started-functions #'+my/telegram-crew-requests--started-h 90)
(add-hook '+my/telegram-bot-forgotten-functions #'+my/telegram-crew-requests--forget)

;; Loaded into an Emacs whose bot runs already (scripts/config-reload.sh):
;; each linked crew's Requests topic made now, not as an agent next joins.
(when (+my/telegram-bot-polling-p)
  (+my/telegram-crew-requests--started-h))
