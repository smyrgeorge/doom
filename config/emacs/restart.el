;;; $DOOMDIR/config/emacs/restart.el -*- lexical-binding: t; -*-
;; Emacs restarted, what was open brought back: scripts/restart.sh's Emacs
;; side (docs/restart.md). Loaded from config/emacs.el.

;; THE SESSION
;; What's open, written to `+my/restart-file' just before Emacs quits
;; (`+my/restart'), read back as it starts again (`+my/restart-restore'):
;; - its frames: where each is and its size (or maximized, full screen), its
;;   workspace, its windows (`window-state-get''s: each one's buffer by name,
;;   its tabs in their order, point and scroll; the one selected);
;; - its workspaces (persp-mode's: their buffers, their windows), but a
;;   crew's;
;; - its files and folders (dired), each where point was;
;; - its crews (agent-workspace): their app opened again, which starts the
;;   crew from its crew.json, as opening it does (each agent fresh: its
;;   conversation, a turn it was in, a hand it raised, don't come back);
;; - the sidebar where it was open.
;; Nothing else comes back, said beforehand: what lives only in Emacs (an
;; agent's session, a terminal and its shell, mail, Telegram, a database's
;; session...). A window that showed one shows the tab before it that comes
;; back, else it goes. An agent's session isn't brought back here, but
;; agent-shell offers to when you next start one while none is open
;; (`agent-shell-remember-sessions').
;; Never while a buffer would be lost (`+my/restart-unsaved'): a file not
;; saved, a new buffer (SPC b N) with text in it.

;; QUITTING, AND BACK
;; Emacs quits as `kill-emacs' does (`kill-emacs-hook' runs: the crews stop,
;; Telegram says Emacs closed), and starts again in its own process, with the
;; command line it was started with (`kill-emacs''s RESTART): macOS's app as
;; it was opened, with its environment. Once up (`window-setup-hook'), it
;; reads the session back, moved aside first (FILE.last): one that fails
;; isn't tried again at the next start. A session left by a restart that
;; didn't come back is read by the next start of Emacs.

;; WHICH PROGRAM
;; Emacs and neomacs (docs/neomacs.md) share this config, and run one at a
;; time. Each notes its program in `+my/restart-program-file' as it starts:
;; with none running, scripts/restart.sh starts the one used last.

(require 'cl-lib)

;; persp-mode's (Doom's workspaces), bound or read here.
(defvar persp-add-buffer-on-find-file)
(defvar persp-save-buffer-functions)
(defvar persp-nil-name)
(defvar *persp-hash*)

(defvar +my/restart-file
  (expand-file-name "restart-session.eld"
                    (if (boundp 'doom-data-dir) doom-data-dir user-emacs-directory))
  "Where the session is kept while Emacs restarts (see THE SESSION).")

(defvar +my/restart-program-file
  (expand-file-name "restart-program" (file-name-directory +my/restart-file))
  "Where the program used last is noted (see WHICH PROGRAM): scripts/restart.sh
reads it there (its EMACS_PROGRAM_FILE).")

(defvar +my/restart--state nil
  "This Emacs's restart: (TOKEN . STATE), STATE `leaving' (its session
written, quitting), `restoring' (started again, bringing it back) or,
once back, its report's lines (see `+my/restart--report').")

(defvar +my/restart--quit-function (lambda () (kill-emacs 0 t))
  "Called to quit and start again (tests stand in for it).")

;; ====== WHAT COMES BACK ======

(defun +my/restart--restorable-p (buffer)
  "Non-nil if BUFFER comes back: a file's, or a folder's (dired), not on
another machine."
  (with-current-buffer buffer
    (and (not (buffer-base-buffer))
         (let ((file (or buffer-file-name
                         (and (derived-mode-p 'dired-mode) default-directory))))
           (and (stringp file) (not (file-remote-p file)))))))

(defun +my/restart--real-p (buffer)
  "Non-nil if BUFFER is one you'd miss: Doom's real buffers (yours, not
its internals)."
  (if (fboundp 'doom-real-buffer-p)
      (doom-real-buffer-p buffer)
    (not (string-match-p "\\`[ *]" (buffer-name buffer)))))

(defun +my/restart-unsaved ()
  "The buffers a restart would lose: a file's not saved, one that asks to
be (`buffer-offer-save') with changes, a new buffer (SPC b N) with text
in it."
  (seq-filter
   (lambda (buffer)
     (with-current-buffer buffer
       (and (not (buffer-base-buffer))
            (or (and buffer-file-name (buffer-modified-p))
                (and buffer-offer-save (buffer-modified-p) (> (buffer-size) 0))
                (and (bound-and-true-p +my/tabs--new-buffer) (> (buffer-size) 0))))))
   (buffer-list)))

(defun +my/restart--crews ()
  "The crews running, or with their app open (agent-workspace):
\(PROJECT WORKSPACE AGENTS), AGENTS each (NAME ROLE STATE ISSUE)."
  (when (and (fboundp 'agent-workspace-crews) (fboundp 'agent-workspace-workspace-name))
    (let ((projects (delete-dups
                     (append (agent-workspace-crews)
                             (delq nil (mapcar (lambda (frame)
                                                 (let ((project (frame-parameter frame 'agent-workspace)))
                                                   (and (stringp project) project)))
                                               (frame-list)))))))
      (delq nil
            (mapcar (lambda (project)
                      (let ((agents (agent-workspace-agents project)))
                        (when (or agents
                                  (seq-find (lambda (frame) (equal (frame-parameter frame 'agent-workspace) project))
                                            (frame-list)))
                          (list project (agent-workspace-workspace-name project)
                                (mapcar (lambda (agent)
                                          (list (agent-workspace-agent-name agent)
                                                (agent-workspace-role-text agent)
                                                (agent-workspace-agent-state agent)
                                                (agent-workspace-agent-issue agent)))
                                        agents)))))
                    projects)))))

(defun +my/restart--crew-buffer-p (buffer crews)
  "Non-nil if BUFFER is a crew's (an agent's session, its app's own), of
CREWS (`+my/restart--crews'): it comes back with its crew."
  (or (and (fboundp 'agent-workspace-buffer-agent) (agent-workspace-buffer-agent buffer))
      (string-prefix-p "agent-workspace-" (symbol-name (buffer-local-value 'major-mode buffer)))
      ;; In workspaces, only crews' (its Agent UI canvas...).
      (and (bound-and-true-p persp-mode) crews
           (let ((names (mapcar #'cadr crews))
                 (holders (seq-filter (lambda (persp) (and persp (memq buffer (persp-buffers persp))))
                                      (persp-persps))))
             (and holders
                  (seq-every-p (lambda (persp) (member (safe-persp-name persp) names)) holders))))))

(defun +my/restart--lost (crews)
  "Your buffers a restart doesn't bring back (not a file's nor a folder's,
nor a crew's, of CREWS), grouped by mode: ((MODE NAME...)...)."
  (let (groups)
    (dolist (buffer (buffer-list))
      (when (and (+my/restart--real-p buffer)
                 (not (+my/restart--restorable-p buffer))
                 (not (+my/restart--crew-buffer-p buffer crews)))
        (let* ((mode (buffer-local-value 'major-mode buffer))
               (group (assq mode groups)))
          (if group
              (setcdr group (append (cdr group) (list (buffer-name buffer))))
            (push (list mode (buffer-name buffer)) groups)))))
    (nreverse groups)))

(defun +my/restart--frames ()
  "The frames to bring back, the selected one first: not a child frame (a
popup, a notice), nor one of a minibuffer alone, nor the daemon's; only
GUI frames when there's one (a terminal's goes with its terminal)."
  (let* ((frames (seq-filter (lambda (frame)
                               (and (frame-live-p frame)
                                    (frame-visible-p frame)
                                    (not (frame-parameter frame 'parent-frame))
                                    (not (eq (frame-parameter frame 'minibuffer) 'only))
                                    (not (and (daemonp)
                                              (equal (terminal-name (frame-terminal frame)) "initial_terminal")))))
                             (frame-list)))
         (graphic (seq-filter #'display-graphic-p frames))
         (frames (or graphic frames))
         (selected (if (memq (selected-frame) frames) (selected-frame) (car frames))))
    (and selected (cons selected (delq selected (copy-sequence frames))))))

;; ====== WRITTEN ======

(defun +my/restart--readable (object)
  "OBJECT with what can't be read back (a buffer, a marker, a window...)
as nil; strings without their properties."
  (cond ((stringp object) (substring-no-properties object))
        ((or (symbolp object) (numberp object)) object)
        ((consp object)
         (let (items)
           (while (consp object)
             (push (+my/restart--readable (pop object)) items))
           (nconc (nreverse items) (and object (+my/restart--readable object)))))
        ((vectorp object) (vconcat (mapcar #'+my/restart--readable object)))
        ;; A record, a hash table: kept whole if it reads back.
        ((or (recordp object) (hash-table-p object))
         (and (condition-case nil
                  (let ((print-length nil) (print-level nil) (print-circle t))
                    (read-from-string (prin1-to-string object)))
                (error nil))
              object))
        (t nil)))

(defun +my/restart--clean-leaf (leaf names)
  "Window state LEAF with only buffers among NAMES as its tabs (its
previous and next ones); its buffer not among them, the first of its
tabs before it that is takes its place. None: left as it is, for
`window-state-put' to delete the window."
  (let* ((attributes (cdr leaf))
         (buffer (assq 'buffer attributes))
         (keep (lambda (key) (seq-filter (lambda (entry) (member (car-safe entry) names))
                                         (cdr (assq key attributes)))))
         (prev (funcall keep 'prev-buffers))
         (next (funcall keep 'next-buffers)))
    (when (and buffer (not (member (cadr buffer) names)) prev)
      (let ((entry (pop prev)))
        (setq buffer (cons 'buffer
                           (cons (car entry)
                                 (mapcar (lambda (attribute)
                                           (pcase (car-safe attribute)
                                             ('start (cons 'start (nth 1 entry)))
                                             ('point (cons 'point (nth 2 entry)))
                                             (_ attribute)))
                                         (cddr buffer)))))))
    (cons 'leaf
          (mapcar (lambda (attribute)
                    (pcase (car-safe attribute)
                      ('buffer buffer)
                      ('prev-buffers (cons 'prev-buffers prev))
                      ('next-buffers (cons 'next-buffers next))
                      (_ attribute)))
                  attributes))))

(defun +my/restart--clean-node (node names)
  "Window state NODE (a leaf, or a combination of them) cleaned:
`+my/restart--clean-leaf' on each leaf."
  (pcase (car-safe node)
    ('leaf (+my/restart--clean-leaf node names))
    ((or 'hc 'vc)
     (mapcar (lambda (item)
               (if (memq (car-safe item) '(leaf hc vc))
                   (+my/restart--clean-node item names)
                 item))
             node))
    (_ node)))

(defun +my/restart--clean-state (state names)
  "Writable window STATE (`window-state-get''s) with only the buffers
among NAMES (see `+my/restart--clean-leaf')."
  (and (consp state)
       (cons (car state) (+my/restart--clean-node (cdr state) names))))

(defun +my/restart--sidebar-p (frame)
  "Non-nil if FRAME shows the sidebar (treemacs)."
  (seq-find (lambda (window)
              (eq (buffer-local-value 'major-mode (window-buffer window)) 'treemacs-mode))
            (window-list frame 'nomini)))

(defun +my/restart--state-sidebar-p (state)
  "Non-nil if window STATE shows the sidebar (treemacs's buffer)."
  (cond ((and (eq (car-safe state) 'buffer) (stringp (cadr state)))
         (string-prefix-p " *Treemacs-" (cadr state)))
        ((consp state)
         (seq-some #'+my/restart--state-sidebar-p
                   (if (proper-list-p state) state (list (car state) (cdr state)))))))

(defun +my/restart--persps (crews names)
  "The workspaces as persp-mode saves them, crews' (CREWS's) left out,
each with only the buffers that come back (their names NAMES). One that
showed the sidebar opens it again with its first project file
\(config/treemacs/follow.el)."
  (mapc #'persp-save-state (persp-persps))
  (let* ((skip (mapcar #'cadr crews))
         (persp-save-buffer-functions
          (cons (lambda (buffer) (unless (+my/restart--restorable-p buffer) 'skip))
                persp-save-buffer-functions)))
    (delq nil
          (mapcar (lambda (entry)
                    (pcase entry
                      (`(def-persp ,name ,buffers (def-wconf ,state) (def-params ,params) . ,rest)
                       (unless (member name skip)
                         `(def-persp ,name ,buffers
                                     (def-wconf ,(+my/restart--clean-state state names))
                                     (def-params ,(if (+my/restart--state-sidebar-p state)
                                                      (assq-delete-all '+my/treemacs-opened (copy-sequence params))
                                                    params))
                                     ,@rest)))
                      (_ entry)))
                  (persps-to-savelist)))))

(defun +my/restart--session (token)
  "What's open (see THE SESSION), TOKEN's."
  (let* ((crews (+my/restart--crews))
         (buffers (delq nil
                        (mapcar (lambda (buffer)
                                  (when (+my/restart--restorable-p buffer)
                                    (with-current-buffer buffer
                                      (list (buffer-name)
                                            (or buffer-file-name default-directory)
                                            (point)
                                            (and (derived-mode-p 'dired-mode) t)))))
                                (buffer-list))))
         (names (mapcar #'car buffers))
         (persp (and (bound-and-true-p persp-mode) (fboundp 'persps-to-savelist))))
    (+my/restart--readable
     (list :version 1
           :token token
           :time (float-time)
           :buffers buffers
           :persps (and persp (+my/restart--persps crews names))
           :crews (mapcar (lambda (crew) (list :project (car crew) :workspace (cadr crew))) crews)
           :frames (mapcar
                    (lambda (frame)
                      (let* ((workspace (and persp (safe-persp-name (get-frame-persp frame))))
                             (crew (or (let ((project (frame-parameter frame 'agent-workspace)))
                                         (and (stringp project) project))
                                       (car (seq-find (lambda (crew) (equal (cadr crew) workspace)) crews)))))
                        (list :fullscreen (frame-parameter frame 'fullscreen)
                              :position (frame-position frame)
                              :size (cons (frame-text-width frame) (frame-text-height frame))
                              :workspace workspace
                              :crew crew
                              :sidebar (and (+my/restart--sidebar-p frame) t)
                              ;; A crew's app lays its frame out itself.
                              :windows (unless crew
                                         (+my/restart--clean-state
                                          (window-state-get (frame-root-window frame) t) names)))))
                    (+my/restart--frames))))))

(defun +my/restart--write (session file)
  "SESSION written to FILE, then read back: an error if it doesn't read
back as it is (nothing then quits)."
  (let ((text (let ((print-length nil) (print-level nil) (print-circle t)
                    (print-escape-newlines t) (print-escape-control-characters t))
                (prin1-to-string session))))
    (unless (equal (car (read-from-string text)) session)
      (error "The session doesn't read back as it is"))
    (make-directory (file-name-directory file) t)
    (let ((coding-system-for-write 'utf-8-emacs))
      (write-region (concat ";; Emacs's session across a restart (scripts/restart.sh). -*- coding: utf-8-emacs; -*-\n"
                            text "\n")
                    nil file nil 'silent))
    (unless (equal (+my/restart--read file) session)
      (error "%s doesn't read back as it was written" file))
    file))

(defun +my/restart--read (file)
  "The session in FILE."
  (with-temp-buffer
    (let ((coding-system-for-read 'utf-8-emacs))
      (insert-file-contents file))
    (read (current-buffer))))

;; ====== SAID ======
;; What scripts/restart.sh shows: a line each, KIND TAB TEXT, KIND ok, info,
;; warn or unsaved.

(defun +my/restart--names (names &optional most)
  "NAMES joined, MOST of them at most (default 4), \"and N more\" after."
  (let ((most (or most 4)))
    (concat (string-join (seq-take names most) ", ")
            (if (> (length names) most) (format " and %d more" (- (length names) most)) ""))))

(defun +my/restart--plural (count word)
  "COUNT WORD, WORD plural (an s) unless COUNT is 1."
  (format "%d %s%s" count word (if (= count 1) "" "s")))

(defun +my/restart--check-lines ()
  "What a restart would bring back and what it wouldn't, as lines (see
SAID)."
  (let* ((crews (+my/restart--crews))
         (frames (+my/restart--frames))
         (workspaces (and (bound-and-true-p persp-mode)
                          (seq-remove (lambda (name) (member name (mapcar #'cadr crews)))
                                      (delete persp-nil-name (copy-sequence (persp-names))))))
         (buffers (seq-filter #'+my/restart--restorable-p (buffer-list)))
         (folders (seq-count (lambda (buffer) (with-current-buffer buffer (derived-mode-p 'dired-mode))) buffers))
         lines)
    (push (format "ok\t%s%s" (+my/restart--plural (length frames) "frame")
                  (if workspaces
                      (format ", %s: %s" (+my/restart--plural (length workspaces) "workspace")
                              (+my/restart--names workspaces 8))
                    ""))
          lines)
    (push (format "ok\t%s%s, each with its windows and tabs"
                  (+my/restart--plural (- (length buffers) folders) "file")
                  (if (> folders 0) (format ", %s" (+my/restart--plural folders "folder")) ""))
          lines)
    (dolist (crew crews)
      (push (format "info\tthe crew of %s%s: started again from its crew.json, each agent fresh (its conversation isn't kept)"
                    (file-name-nondirectory (directory-file-name (car crew)))
                    (if (nth 2 crew)
                        (concat " (" (+my/restart--names (mapcar #'car (nth 2 crew)) 8) ")")
                      ""))
            lines)
      (dolist (agent (nth 2 crew))
        (pcase-let ((`(,name ,_role ,state ,issue) agent))
          (pcase state
            ('working (push (format "warn\t%s is working%s: that turn stops" name
                                    (if issue (format " on %s" issue) ""))
                            lines))
            ('hand (push (format "warn\t%s has a hand raised: its question goes" name) lines))
            ('waiting (push (format "warn\t%s has work in the background: it stops" name) lines))))))
    (dolist (group (+my/restart--lost crews))
      (push (format "warn\tnot brought back: %s (%s)"
                    (+my/restart--names (cdr group))
                    (string-remove-suffix "-mode" (symbol-name (car group))))
            lines))
    (dolist (buffer (+my/restart-unsaved))
      (push (format "unsaved\t%s%s" (buffer-name buffer)
                    (if (buffer-file-name buffer)
                        (concat " (" (abbreviate-file-name (buffer-file-name buffer)) ")")
                      ""))
            lines))
    (nreverse lines)))

(defun +my/restart--report (lines file)
  "LINES written to FILE (if any), a line each."
  (when file
    (let ((coding-system-for-write 'utf-8))
      (write-region (mapconcat (lambda (line) (concat line "\n")) lines "") nil file nil 'silent))))

;; ====== SCRIPTS/RESTART.SH'S ======

(defun +my/restart-check (&optional report)
  "What a restart would bring back and what it wouldn't, written to REPORT
\(a file; see SAID). Nothing else done."
  (+my/restart--report (+my/restart--check-lines) report)
  t)

(defun +my/restart (token &optional report)
  "Restart Emacs, what's open brought back (see THE SESSION), as TOKEN's.

What it brings back and what it doesn't written to REPORT (see SAID). A
buffer it would lose (`+my/restart-unsaved'): nothing done, `unsaved'
returned. Else the session written to `+my/restart-file', and Emacs quits
and starts again a moment later (the reply goes first): `quitting'."
  (let ((lines (+my/restart--check-lines)))
    (+my/restart--report lines report)
    (if (seq-find (lambda (line) (string-prefix-p "unsaved\t" line)) lines)
        'unsaved
      (+my/restart--write (+my/restart--session token) +my/restart-file)
      (setq +my/restart--state (cons token 'leaving))
      (run-at-time 0.2 nil +my/restart--quit-function)
      'quitting)))

(defun +my/restart-state (&optional token report)
  "Where this Emacs's restart is, TOKEN's (any, if nil): `leaving' (its
session written, quitting), `restoring' (started again, bringing it
back), `restored' (its report written to REPORT), or `none'."
  (let ((state (and +my/restart--state
                    (or (null token) (equal (car +my/restart--state) token))
                    (cdr +my/restart--state))))
    (cond ((memq state '(leaving restoring)) state)
          ((consp state) (+my/restart--report state report) 'restored)
          ((and (not +my/restart--state) (file-exists-p +my/restart-file)
                (or (null token)
                    (equal (plist-get (ignore-errors (+my/restart--read +my/restart-file)) :token) token)))
           'restoring)
          (t 'none))))

;; ====== BROUGHT BACK ======

(defun +my/restart--frame-parameters (saved)
  "A new frame's parameters for SAVED (a frame of the session): made where
it was, its size, never first somewhere else."
  (let ((fullscreen (plist-get saved :fullscreen))
        (size (plist-get saved :size))
        (position (plist-get saved :position)))
    (append (and fullscreen `((fullscreen . ,fullscreen)))
            (and (numberp (car-safe position)) (numberp (cdr-safe position))
                 `((left + ,(car position)) (top + ,(cdr position))))
            (and (numberp (car-safe size)) (numberp (cdr-safe size))
                 `((width text-pixels . ,(car size)) (height text-pixels . ,(cdr size)))))))

(defun +my/restart--place (frame saved)
  "FRAME where SAVED (a frame of the session) was, its size. Its full
screen set only if it differs (macOS gives a frame its size before when
it's set); left, placed again once that's done."
  (when (display-graphic-p frame)
    (let ((fullscreen (plist-get saved :fullscreen))
          (size (plist-get saved :size))
          (position (plist-get saved :position))
          (was (frame-parameter frame 'fullscreen)))
      (unless (eq was fullscreen)
        (set-frame-parameter frame 'fullscreen fullscreen))
      (unless fullscreen
        (let ((place (lambda ()
                       (when (frame-live-p frame)
                         (when (and (numberp (car-safe size)) (numberp (cdr-safe size)))
                           (set-frame-size frame (car size) (cdr size) t))
                         (when (and (numberp (car-safe position)) (numberp (cdr-safe position)))
                           (set-frame-position frame (car position) (cdr position)))))))
          (funcall place)
          (when was
            (run-at-time 0.5 nil place)))))))

(defun +my/restart--open-crew (project frame)
  "PROJECT's crew's app opened in FRAME: its crew started from crew.json."
  (with-selected-frame frame
    (with-temp-buffer
      (setq default-directory (file-name-as-directory project))
      (agent-workspace-open))))

(defun +my/restart--sidebar (frame)
  "The sidebar opened in FRAME (as it opens with a workspace's first
project file), if it isn't: with the project of the first file shown."
  (when (and (fboundp 'treemacs-add-and-display-current-project-exclusively)
             (not (+my/restart--sidebar-p frame)))
    (when-let* ((window (seq-find (lambda (window) (buffer-file-name (window-buffer window)))
                                  (window-list frame 'nomini))))
      (with-selected-frame frame
        (with-selected-window window
          (save-selected-window
            (treemacs-add-and-display-current-project-exclusively)))))))

(defun +my/restart--buffers-back (buffers)
  "The session's BUFFERS opened again, each where point was: ((FILES .
FOLDERS) . GONE), how many came back, GONE those no longer there."
  (let ((back (cons 0 0)) gone)
    (dolist (entry buffers)
      (pcase-let ((`(,name ,file ,point ,dired) entry))
        (if (not (file-exists-p file))
            (push (abbreviate-file-name file) gone)
          (condition-case err
              (let ((buffer (if dired (dired-noselect file) (find-file-noselect file))))
                (with-current-buffer buffer
                  (unless (or (equal (buffer-name) name) (get-buffer name))
                    (rename-buffer name))
                  (when (integerp point)
                    (goto-char (min (max point (point-min)) (point-max)))))
                (if dired (setcdr back (1+ (cdr back))) (setcar back (1+ (car back)))))
            (error (push (format "%s (%s)" (abbreviate-file-name file) (error-message-string err)) gone))))))
    (cons back (nreverse gone))))

(defun +my/restart--files-there (persps)
  "PERSPS (persp-mode's saved workspaces) without the files no longer
there: persp-mode would make an empty buffer of each, by its name."
  (mapcar (lambda (entry)
            (pcase entry
              (`(def-persp ,name ,buffers . ,rest)
               `(def-persp ,name
                           ,(seq-filter (lambda (buffer)
                                          (pcase buffer
                                            (`(def-buffer ,_ ,(and (pred stringp) file) . ,_) (file-exists-p file))
                                            (_ t)))
                                        buffers)
                           ,@rest))
              (_ entry)))
          persps))

(defun +my/restart--bring-back (session file)
  "SESSION (read from FILE) brought back: what came back, as lines (see
SAID)."
  (let* ((persp (and (bound-and-true-p persp-mode) (plist-get session :persps)))
         (saved-frames (plist-get session :frames))
         (crew-name (lambda (project) (format "the crew of %s" (file-name-nondirectory (directory-file-name project)))))
         (problems nil)
         (opened nil)
         (frames nil)
         (back nil))
    (cl-flet ((try (what fn)
                (condition-case err
                    (funcall fn)
                  (error (push (format "%s: %s" what (error-message-string err)) problems)))))
      ;; The workspaces this Emacs made as it started (Doom's main) gone,
      ;; unless the session has them, before its files open (each would be
      ;; one of theirs); their buffers kept.
      (when persp
        (try "its workspaces"
             (lambda ()
               (let ((names (delq nil (mapcar (lambda (entry) (and (eq (car-safe entry) 'def-persp) (cadr entry)))
                                              persp))))
                 (dolist (name (persp-names))
                   (unless (or (equal name persp-nil-name) (member name names))
                     (persp-kill name t)))))))
      (setq back (let ((persp-add-buffer-on-find-file nil))
                   (+my/restart--buffers-back (plist-get session :buffers))))
      ;; Its workspaces, their buffers (opened above) and windows.
      (when persp
        (try "its workspaces"
             (lambda () (persp-load-state-from-file file *persp-hash* nil nil (+my/restart--files-there persp)))))
      ;; Its frames: the first this one, the others made. A daemon's first
      ;; frame (no display of its own) none of them.
      (dolist (saved saved-frames)
        (let ((frame (if (or frames (and (daemonp) (equal (terminal-name (frame-terminal)) "initial_terminal")))
                         (make-frame (+my/restart--frame-parameters saved))
                       (selected-frame))))
          (push frame frames)
          (try "a frame" (lambda () (+my/restart--place frame saved)))))
      (setq frames (nreverse frames))
      ;; A crew no frame showed, in the first frame, which shows its own
      ;; workspace after.
      (dolist (crew (plist-get session :crews))
        (let ((project (plist-get crew :project)))
          (when (and frames (fboundp 'agent-workspace-open)
                     (not (seq-find (lambda (saved) (equal (plist-get saved :crew) project)) saved-frames)))
            (try (funcall crew-name project)
                 (lambda () (+my/restart--open-crew project (car frames)) (push project opened))))))
      (cl-mapc
       (lambda (frame saved)
         (let ((crew (plist-get saved :crew))
               (workspace (plist-get saved :workspace))
               (windows (plist-get saved :windows)))
           (if (and crew (fboundp 'agent-workspace-open))
               (try (funcall crew-name crew)
                    (lambda () (+my/restart--open-crew crew frame) (push crew opened)))
             (when (and persp workspace (persp-get-by-name workspace *persp-hash* nil))
               (try (format "workspace %s" workspace) (lambda () (persp-frame-switch workspace frame))))
             (when windows
               (try "a frame's windows" (lambda () (window-state-put windows (frame-root-window frame) 'safe)))))
           (when (plist-get saved :sidebar)
             (try "the sidebar" (lambda () (+my/restart--sidebar frame))))))
       frames saved-frames)
      (when frames
        (select-frame (car frames))))
    (let ((workspaces (and persp (seq-remove (lambda (name) (or (null name) (equal name persp-nil-name)))
                                             (mapcar #'cadr persp)))))
      (append
       (list (format "ok\t%s back%s" (+my/restart--plural (length frames) "frame")
                     (if workspaces
                         (format ", %s: %s" (+my/restart--plural (length workspaces) "workspace")
                                 (+my/restart--names workspaces 8))
                       ""))
             (format "ok\t%s%s open again" (+my/restart--plural (caar back) "file")
                     (if (> (cdar back) 0) (format ", %s" (+my/restart--plural (cdar back) "folder")) "")))
       (and (cdr back) (list (format "warn\tno longer there: %s" (+my/restart--names (cdr back)))))
       (mapcar (lambda (project) (format "ok\t%s opened: its agents start from its crew.json"
                                         (funcall crew-name project)))
               (nreverse opened))
       (mapcar (lambda (problem) (concat "warn\t" problem)) (nreverse problems))))))

(defun +my/restart-restore (&optional file)
  "The session a restart left in FILE (default `+my/restart-file') brought
back (see THE SESSION). FILE moved aside first (FILE.last): one that
fails isn't read again at the next start. What came back said in the
echo area, and to scripts/restart.sh (`+my/restart-state')."
  (interactive)
  (let* ((file (or file +my/restart-file))
         (last (concat file ".last"))
         (token nil)
         (lines nil))
    (rename-file file last t)
    (condition-case err
        (let ((session (+my/restart--read last)))
          (setq token (plist-get session :token)
                +my/restart--state (cons token 'restoring)
                lines (+my/restart--bring-back session last)))
      (error (setq lines (list (format "warn\tthe session not brought back (%s): %s"
                                       (abbreviate-file-name last) (error-message-string err))))))
    (setq +my/restart--state (cons token lines))
    (message "Restarted: %s" (mapconcat (lambda (line) (cadr (split-string line "\t"))) lines "; "))
    lines))

(defun +my/restart-resume-h ()
  "As Emacs starts: a session a restart left (`+my/restart-file') brought
back, once it's up (Doom's workspaces on, its first frame laid out)."
  (when (and (not noninteractive) (file-exists-p +my/restart-file))
    (run-at-time 0 nil #'+my/restart-restore)))

(add-hook 'window-setup-hook #'+my/restart-resume-h 90)

;; ====== WHICH PROGRAM ======

(defun +my/restart-note-program-h ()
  "As Emacs starts: its program noted in `+my/restart-program-file', links
followed (neomacs's command is one, into its app)."
  (when (and (not noninteractive) invocation-directory)
    (with-demoted-errors "Restart: this Emacs's program not noted: %S"
      (make-directory (file-name-directory +my/restart-program-file) t)
      (let ((coding-system-for-write 'utf-8-unix))
        (write-region (file-truename (expand-file-name invocation-name invocation-directory))
                      nil +my/restart-program-file nil 'silent)))))

;; Not `window-setup-hook': a daemon doesn't run it.
(add-hook 'emacs-startup-hook #'+my/restart-note-program-h)
