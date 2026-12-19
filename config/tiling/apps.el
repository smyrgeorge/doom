;;; $DOOMDIR/config/tiling/apps.el -*- lexical-binding: t; -*-
;; Tiling first: applications in new panes, files as tabs in the pane they're
;; opened from, a pane closed with its last tab (see TILING FIRST in
;; config/tiling.el). Loaded from config/tiling.el.

;; MAIL, AN APPLICATION
;; Doom's =notmuch (SPC o e) switches to a workspace of its own, *notmuch*, its
;; first page a panel on the left. Mail one of the applications: its first
;; page where tiling puts one (a new pane, or the one showing it), its
;; searches and threads then in its place, each a tab.
(defun +my/tiling-email-p ()
  "Non-nil if mail is one of the applications chosen."
  (or (eq +my/tiling-apps 'all) (and (memq 'email (+my/tiling--chosen)) t)))

(defun +my/tiling-email-open-a (open)
  "Around Doom's =notmuch (OPEN): mail in a pane of its own, when it's an
application; else Doom's."
  (if (not (+my/tiling-email-p))
      (funcall open)
    ;; In its mode before it's shown: an application is known by its mode.
    (let ((buffer (get-buffer-create "*notmuch-hello*")))
      (with-current-buffer buffer
        (unless (derived-mode-p 'notmuch-hello-mode)
          (notmuch-hello-mode)))
      (pop-to-buffer buffer)
      (notmuch-hello))))

(advice-add '=notmuch :around #'+my/tiling-email-open-a)

;; THE CALENDAR, AN APPLICATION
;; The calendar (SPC o k: =calendar) opens as a tab in the window you're in
;; (config/calendar/view.el). The calendar one of the applications: in a pane
;; where tiling puts one (a new pane, or the one showing it). A new pane made
;; first, the calendar drawn in it then: calfw draws its grid to the size of
;; the window it's drawn in.
(defvar calfw-calendar-buffer-name)
(defvar +calendar-open-function)

(defun +my/tiling-calendar-p ()
  "Non-nil if the calendar is one of the applications chosen."
  (or (eq +my/tiling-apps 'all) (and (memq 'calendar (+my/tiling--chosen)) t)))

(defun +my/tiling-calendar-open-a (open)
  "Around =calendar (OPEN): the calendar in a pane of its own, when it's an
application; else OPEN's (a tab in the window you're in)."
  (if (not (+my/tiling-calendar-p))
      (funcall open)
    (require 'calfw)
    (let ((buffer (get-buffer-create calfw-calendar-buffer-name)))
      (if (with-current-buffer buffer (derived-mode-p 'calfw-calendar-mode))
          (pop-to-buffer buffer)
        ;; Not the calendar's yet (not an application's): a pane of its own,
        ;; then drawn there, as Doom draws it; failing, the empty buffer
        ;; closed, its pane too.
        (pop-to-buffer buffer '(nil (pane-of-its-own . t)))
        (let ((drawn nil))
          (unwind-protect
              (progn (call-interactively +calendar-open-function)
                     (setq drawn t))
            (unless drawn
              (kill-buffer buffer))))))))

(advice-add '=calendar :around #'+my/tiling-calendar-open-a)

;; WHAT A BUFFER IS
(defun +my/tiling-telegram-new-pane-p ()
  "In a Telegram chat being shown: non-nil if it opens in a new pane, when no
other chat is shown. Else it takes the pane of the one that is (telega's
display action, config/telegram.el), that one a tab there."
  (not (seq-find (lambda (window)
                   (and (not (eq (window-buffer window) (current-buffer)))
                        (with-current-buffer (window-buffer window)
                          (derived-mode-p 'telega-chat-mode))))
                 (window-list nil 'nomini))))

(defun +my/tiling--chosen ()
  "The applications' names `+my/tiling-apps' chooses (a list), an old name
as its new one (`+my/tiling-renamed-apps')."
  (mapcar (lambda (name) (alist-get name +my/tiling-renamed-apps name))
          (ensure-list +my/tiling-apps)))

(defun +my/tiling--apps ()
  "The applications chosen (`+my/tiling-apps'): their modes, as
`+my/tiling-known-apps' has them (MODE, or (MODE . PREDICATE))."
  (let ((chosen (+my/tiling--chosen)))
    (mapcan (lambda (app)
              (when (or (eq +my/tiling-apps 'all) (memq (car app) chosen))
                (copy-sequence (cdr app))))
            +my/tiling-known-apps)))

(defun +my/tiling--check-apps ()
  "Warn of names in `+my/tiling-apps' tiling doesn't know (config.el's), the
ones it does said."
  (unless (eq +my/tiling-apps 'all)
    (when-let* ((unknown (seq-remove (lambda (name) (assq name +my/tiling-known-apps))
                                     (+my/tiling--chosen))))
      (display-warning
       'tiling
       (format "+my/tiling-apps: no application %s; it's all, or a list of: %s"
               (mapconcat (lambda (name) (format "%s" name)) unknown ", ")
               (mapconcat (lambda (app) (symbol-name (car app))) +my/tiling-known-apps ", "))))))

(+my/tiling--check-apps)

(defun +my/tiling--app (buffer)
  "BUFFER's entry among the applications chosen (`+my/tiling--apps'), if
it's one's."
  (with-current-buffer buffer
    (seq-find (lambda (app) (derived-mode-p (if (consp app) (car app) app)))
              (+my/tiling--apps))))

(defun +my/tiling-app-p (buffer)
  "Non-nil if BUFFER is an application's (see `+my/tiling-apps')."
  (and (+my/tiling--app buffer) t))

(defun +my/tiling--new-pane-p (buffer)
  "Non-nil if application BUFFER, being shown, opens in a new pane (see
`+my/tiling-known-apps')."
  (when-let* ((app (+my/tiling--app buffer)))
    (or (not (consp app))
        (with-current-buffer buffer (funcall (cdr app))))))

(defun +my/tiling--file-p (buffer)
  "Non-nil if BUFFER is a file's (or a folder's, dired); not git's own (in
.git/, a commit message, edited for git: where git opens them)."
  (with-current-buffer buffer
    (if-let* ((file buffer-file-name))
        (not (or (string-match-p "/\\.git/" file)
                 (bound-and-true-p git-commit-mode)
                 (bound-and-true-p with-editor-mode)))
      (derived-mode-p 'dired-mode))))

;; PANES
(defun +my/tiling--last-pane ()
  "The pane used last (where a file shown from a popup or a side panel
opens); nil without one."
  (car (sort (copy-sequence (+my/tiling--panes))
             (lambda (a b) (> (window-use-time a) (window-use-time b))))))

(defun +my/tiling--tab-pane (buffer)
  "A pane BUFFER is a tab of, not shown (a file over it): the current pane
first; nil if none."
  (seq-find (lambda (pane) (assq buffer (window-prev-buffers pane)))
            (let ((panes (+my/tiling--panes)))
              (if (memq (selected-window) panes)
                  (cons (selected-window) (delq (selected-window) panes))
                panes))))

(defun +my/tiling--show-file (buffer pane alist)
  "BUFFER in PANE, as a tab there (ALIST, a `display-buffer' one, without its
size). PANE taking tabs like any: Doom's terminal's was dedicated to it."
  (set-window-dedicated-p pane nil)
  (window--display-buffer buffer pane 'reuse (+my/tiling--alist alist)))

(defun +my/tiling--alist (alist)
  "ALIST, a `display-buffer' one, without where and how big its window should
be (other rules', e.g. Doom's popups': the strategy decides)."
  (seq-remove (lambda (entry)
                (memq (car-safe entry) '(window-width window-height window-size preserve-size
                                         window-parameters dedicated side slot direction)))
              alist))

(defun +my/tiling--beside-atom (atom)
  "A new pane beside ATOM, a layout kept whole (config/tiling/panes.el): the
first on its right (below it if it's taller than wide), ATOM keeping
`+my/tiling-tall-ratio' of the width (`+my/tiling-wide-ratio' of the
height); the next ones halving the last pane beside it, below it (on its
right). No room: said."
  (if-let* ((last (car (last (+my/tiling--panes (window-frame atom))))))
      (+my/tiling--split-window last nil (if (>= (car (window-edges last)) (nth 2 (window-edges atom)))
                                             'below
                                           'right))
    (let ((across (>= (window-pixel-width atom) (window-pixel-height atom))))
      (+my/tiling--split-window
       atom (round (* (if across +my/tiling-tall-ratio +my/tiling-wide-ratio)
                      (window-size atom across)))
       (if across 'right 'below)))))

(defun +my/tiling--new-pane ()
  "A new pane where the strategy puts it, or beside a layout kept whole
\(config/tiling/panes.el), with no tabs yet; nil in a frame without panes."
  (+my/tiling--with-layout
    (when-let* ((new (if-let* ((atom (+my/tiling--atom)))
                           (+my/tiling--beside-atom atom)
                         (when-let* ((panes (+my/tiling--ready-panes)))
                           (funcall (plist-get (+my/tiling--strategy) :split) panes)))))
      (set-window-prev-buffers new nil)
      (set-window-next-buffers new nil)
      (set-window-parameter new 'tab-line-buffers nil)
      new)))

(defun +my/tiling--hidden-pane (buffer)
  "A hidden pane holding BUFFER brought to the front (the strategy's :show:
fullscreen's); its window, or nil."
  (when-let* (((not (+my/tiling--atom)))
              (show (plist-get (alist-get +my/tiling-strategy +my/tiling-strategies) :show)))
    (funcall show buffer)))

(defun +my/tiling--behind (buffer)
  "Application BUFFER shown by Emacs on its own (no command running: a
timer, a process, a request to the server, an agent's canvas) under a
strategy that hides panes (fullscreen), its pane on the screen alone: not
put in front of it (it took the screen and the keys from what you were
doing), but behind it, hidden just after it, said; a hidden pane holding it
already left so. `fail' then (`display-buffer' shows it nowhere), else nil."
  (when (and (null this-command)
             (plist-get (+my/tiling--strategy) :hides)
             (not (+my/tiling--atom))
             (let ((panes (+my/tiling--panes))) (and panes (null (cdr panes)))))
    (cond
     ((+my/tiling--hidden-holds-p buffer) 'fail)
     ((+my/tiling--new-pane-p buffer)
      (let* ((slots (or (+my/tiling--slots) (list :shown)))
             (index (seq-position slots :shown)))
        (+my/tiling--set-slots
         (append (seq-take slots (1+ index))
                 (list (with-current-buffer buffer
                         (list :buffer buffer :point (point) :start (point-min) :hscroll 0)))
                 (seq-drop slots (1+ index))))
        (message "Pane %d/%d, behind this one: %s" (+ 2 index) (1+ (length slots)) (buffer-name buffer))
        'fail)))))

(defun +my/tiling-display-buffer (buffer alist)
  "A `display-buffer' action: BUFFER in a new pane where the tiling strategy
puts it (config/tiling.el), its only tab; quitting it closes the pane. Nil
(the next action then) in a frame without panes."
  (when-let* ((new (+my/tiling--new-pane)))
    (window--display-buffer buffer new 'window (+my/tiling--alist alist))))

;; APPLICATIONS AND FILES SHOWN (`display-buffer', see config/tiling.el)
(defun +my/tiling--display (buffer alist)
  "`display-buffer-overriding-action': an application in its pane (shown, one
of its tabs, or hidden: brought to the front), else a new one (as the
strategy puts it; fullscreen, shown by Emacs on its own: behind the current
one, `+my/tiling--behind'); a file in the current pane, as a tab, from a
popup or a side panel in the pane used last (a new pane without one); a
buffer asking for a pane of its own (ALIST's `pane-of-its-own'): a new
one, a hidden one holding it brought to the front. Nil
for anything else (popups, *Completions*, transient menus, git's own
files...), for a buffer shown in no window (ALIST's `allow-no-window'), in a
frame left alone (`+my/tiling-left-alone'),
while the minibuffer is open (previews put back what they showed), and from
a command of `+my/tiling-here-commands' (Doom's SPC o T: the window you're
in): as it asks; such a command from a popup or a side panel (no pane to be
in, a split made instead): in the pane used last, as a file."
  (cond
   ((active-minibuffer-window) nil)
   ((alist-get 'allow-no-window alist) nil)
   ((+my/tiling--left-alone-p) nil)
   ;; A pane of its own, asked for (SPC g d's diff: magit isn't an
   ;; application): hidden, brought to the front; else a new one.
   ((alist-get 'pane-of-its-own alist)
    (or (when-let* ((window (+my/tiling--hidden-pane buffer)))
          (window--display-buffer buffer window 'reuse (+my/tiling--alist alist)))
        (+my/tiling-display-buffer buffer alist)))
   ((memq this-command +my/tiling-here-commands)
    (unless (memq (selected-window) (+my/tiling--panes))
      (when-let* ((pane (+my/tiling--last-pane)))
        (+my/tiling--show-file buffer pane alist))))
   ((+my/tiling-app-p buffer)
    (cond ((get-buffer-window buffer)
           (window--display-buffer buffer (get-buffer-window buffer) 'reuse
                                   (+my/tiling--alist alist)))
          ((+my/tiling--tab-pane buffer)
           (window--display-buffer buffer (+my/tiling--tab-pane buffer) 'reuse
                                   (+my/tiling--alist alist)))
          ((+my/tiling--behind buffer))
          ((when-let* ((window (+my/tiling--hidden-pane buffer)))
             (window--display-buffer buffer window 'reuse (+my/tiling--alist alist))))
          ((+my/tiling--new-pane-p buffer)
           (+my/tiling-display-buffer buffer alist))))
   ((+my/tiling--file-p buffer)
    (let ((here (selected-window)))
      (if-let* ((pane (if (memq here (+my/tiling--panes)) here (+my/tiling--last-pane))))
          (+my/tiling--show-file buffer pane alist)
        (+my/tiling-display-buffer buffer alist))))))

(setq display-buffer-overriding-action '((+my/tiling--display)))

;; APPLICATIONS ARE DOOM'S "REAL" BUFFERS
;; As Doom has magit and the terminal: a file opened in an application's pane
;; is a tab there, the application one too, shown again when the file's tab
;; closes. Doom's frames only go back to real buffers (`buffer-predicate':
;; `doom-buffer-frame-predicate'), and tabs (config/editor/tabs.el) keep only
;; those besides files: an application wasn't one, so its tab went once a
;; file covered it, and closing the file's showed another buffer (a file of
;; another pane) in its place. SPC b b lists them.
(add-hook 'doom-real-buffer-functions #'+my/tiling-app-p)

;; A PANE CLOSED WITH ITS LAST TAB (see config/tiling.el)
(defun +my/tiling--last-tab-p (window buffer)
  "Non-nil if BUFFER is WINDOW's only tab (config/editor/tabs.el), or without
tabs the only live buffer it showed."
  (with-selected-window window
    (if (and (fboundp '+my/tabs-window-buffers) (bound-and-true-p tab-line-mode))
        (equal (+my/tabs-window-buffers) (list buffer))
      (not (seq-some (lambda (entry) (and (buffer-live-p (car entry)) (not (eq (car entry) buffer))))
                     (window-prev-buffers window))))))

(defun +my/tiling-close-pane-h ()
  "The buffer killed: the panes it was the last tab of close, but a frame's
last pane (one hidden then shown: config/tiling/hidden.el), and in a frame
left alone (nor a layout kept whole's windows: config/tiling/panes.el)."
  (let ((buffer (current-buffer)))
    (dolist (window (get-buffer-window-list buffer 'nomini t))
      (when (and (window-live-p window)
                 (not (+my/tiling--left-alone-p (window-frame window)))
                 (not (window-parameter window 'window-side))
                 (not (window-parameter window 'window-atom))
                 (or (eq (window-deletable-p window) t) (+my/tiling--shown-alone-p window))
                 (+my/tiling--last-tab-p window buffer))
        (delete-window window)))))

(add-hook 'kill-buffer-hook #'+my/tiling-close-pane-h)

;; SPC b k (`kill-current-buffer') on a pane's last tab: Doom's first shows
;; another buffer there (the previous one, else any), then kills it: the
;; pane, no longer showing it, stayed. Killed at once instead: its pane closes
;; (above). Elsewhere (other tabs, the frame's last pane), Doom's.
(defun +my/tiling-kill-last-tab-a (&rest _)
  "`kill-current-buffer' on its pane's last tab: killed, the pane closed (see
above). Non-nil if so (Doom's and Emacs's then skipped)."
  (let ((buffer (current-buffer))
        (window (selected-window)))
    (when (and (eq (window-buffer window) buffer)
               (memq window (+my/tiling--panes))
               (not (window-parameter window 'window-side))
               (or (eq (window-deletable-p window) t) (+my/tiling--shown-alone-p window))
               (not (and (fboundp 'doom-fallback-buffer) (eq buffer (doom-fallback-buffer))))
               (+my/tiling--last-tab-p window buffer))
      ;; A modified file's asked about first (`kill-buffer'): no, nothing.
      (kill-buffer buffer)
      t)))

(advice-add 'kill-current-buffer :before-until #'+my/tiling-kill-last-tab-a '((depth . -90)))
