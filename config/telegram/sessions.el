;;; $DOOMDIR/config/telegram/sessions.el -*- lexical-binding: t; -*-
;; Which agent a message is from (config/telegram.el, WHICH AGENT).
;; Loaded from config/telegram.el.
;;
;; A session reaching you gets a marker, the first of `+my/telegram-markers'
;; no other live session has, kept for its life, and a label: MARKER TITLE ·
;; PROJECT (its title: its buffer's name, or a workflow run's; its project:
;; its folder's git root's name, left out when the title says it). Every
;; message from or about it starts with that label (`+my/telegram-bot-send'
;; :session). /status numbers the live sessions, in the order they first
;; reached you: /to N reaches the Nth.

(defvar +my/telegram-session-own-functions nil
  "Functions called with a session's buffer: non-nil if another part answers
for it on Telegram (a crew's agent: config/telegram/crews.el).")

(defvar +my/telegram-session-title-functions nil
  "Functions called with a session's buffer: its title on Telegram, or nil
\(a workflow run's agent: its run and job, config/telegram/workflows.el).
None: the session's buffer's name.")

(defvar-local +my/telegram--marker nil "This session's marker on Telegram, once it has one.")
(put '+my/telegram--marker 'permanent-local t)

(defvar-local +my/telegram--seen nil "When this session first had a label (a counter).")
(put '+my/telegram--seen 'permanent-local t)

(defvar +my/telegram--seen-count 0 "The last `+my/telegram--seen' given.")

(defun +my/telegram-session-p (buffer)
  "Non-nil if BUFFER is a live session of your agent's."
  (and (buffer-live-p buffer)
       (provided-mode-derived-p (buffer-local-value 'major-mode buffer) 'agent-shell-mode)))

(defun +my/telegram-sessions ()
  "Your agent's live sessions (not a crew's agents': theirs answer for
themselves), in the order they first reached you; never seen yet, after."
  (let ((sessions (seq-filter (lambda (buffer)
                                (and (+my/telegram-session-p buffer)
                                     (not (run-hook-with-args-until-success '+my/telegram-session-own-functions buffer))))
                              (buffer-list))))
    (seq-sort-by (lambda (buffer) (or (buffer-local-value '+my/telegram--seen buffer) most-positive-fixnum))
                 #'< sessions)))

(defun +my/telegram-session-marker (buffer)
  "BUFFER's session's marker: its own once given, else the first of
`+my/telegram-markers' no other live session has (all taken: one again,
in turn)."
  (with-current-buffer buffer
    (or +my/telegram--marker
        (let* ((taken (delq nil (mapcar (lambda (other)
                                          (and (not (eq other buffer)) (+my/telegram-session-p other)
                                               (buffer-local-value '+my/telegram--marker other)))
                                        (buffer-list))))
               (free (seq-difference +my/telegram-markers taken)))
          (unless +my/telegram--seen
            (setq +my/telegram--seen (cl-incf +my/telegram--seen-count)))
          (setq +my/telegram--marker
                (or (car free)
                    (nth (% (length taken) (length +my/telegram-markers)) +my/telegram-markers)))))))

(defun +my/telegram-session-title (buffer)
  "BUFFER's session as Telegram names it."
  (or (run-hook-with-args-until-success '+my/telegram-session-title-functions buffer)
      (buffer-name buffer)))

(defun +my/telegram-project-name (dir)
  "The name of DIR's project: its git root's, else DIR's."
  (let ((root (or (and (not (file-remote-p dir)) (locate-dominating-file dir ".git")) dir)))
    (file-name-nondirectory (directory-file-name (expand-file-name root)))))

(defun +my/telegram-session-project (buffer)
  "The name of BUFFER's project (its folder's)."
  (+my/telegram-project-name (buffer-local-value 'default-directory buffer)))

(defun +my/telegram-session-label (buffer)
  "BUFFER's session as Telegram shows it: MARKER TITLE · PROJECT (its
project left out when its title says it)."
  (let ((title (+my/telegram-session-title buffer))
        (project (+my/telegram-session-project buffer)))
    (concat (+my/telegram-session-marker buffer) " " title
            (if (or (string-empty-p project) (string-search (downcase project) (downcase title)))
                ""
              (concat " · " project)))))

(defun +my/telegram-session-numbered (n)
  "The Nth of `+my/telegram-sessions' (from 1), or nil."
  (and (> n 0) (nth (1- n) (+my/telegram-sessions))))
