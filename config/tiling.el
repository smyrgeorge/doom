;;; $DOOMDIR/config/tiling.el -*- lexical-binding: t; -*-
;; Tiling, like a tiling window manager. Loaded from config.el; its code is in
;; config/tiling/.

;; ====== VARIABLES ======

;; TILING
;; SPC w SPC opens a new pane where the tiling strategy puts it, like a tiling
;; window manager does (its layouts). The strategy is chosen in config.el
;; (`+my/tiling-strategy'), another for the session with SPC w e or SPC w
;; TAB. The usual splits (SPC w v, SPC w s...) don't change: tiling only
;; happens on these keys.
;;   SPC w SPC   a new pane where the strategy puts it, showing the current
;;               buffer (its only tab, as SPC w v), which takes focus
;;   SPC w a     arrange the panes as the strategy lays them out (e.g. after
;;               splits of your own)
;;   SPC w RET   the current pane's buffer to the main pane (the first one),
;;               the main's to where it was, the focus with it (a swap with
;;               the main); from the main pane, the next one's to it
;;   SPC w ] / [ the main area bigger / smaller, as the strategy has it (tall:
;;               the main pane's width, by `+my/tiling-resize-step' of it),
;;               from any pane; ] and [ again repeat it. Kept: SPC w a and new
;;               panes lay it out so (the main area expanded / shrunk)
;;   SPC w } / { the current pane bigger / smaller, as the strategy has it
;;               (tall: a pane of the stack taller / shorter, by
;;               `+my/tiling-resize-step' of the stack's height, the others of
;;               the stack at equal heights); } and { again repeat it, as do ]
;;               and [. Kept: SPC w a, new panes and a closed pane keep its
;;               height (one pane at a time: resizing another evens it out)
;;   SPC w w / W the next / previous pane in front, in the fullscreen strategy
;;               (its panes hidden but one, see below); else the next /
;;               previous window, as Evil's
;;   SPC w e     another strategy (M-x +my/tiling-choose-strategy), asked for
;;               among `+my/tiling-strategies', for the session: the panes
;;               laid out its way at once (as SPC w a), said
;;   SPC w TAB / the next / previous strategy of `+my/tiling-strategies'
;;   S-TAB       (wrapping), the panes laid out its way, said ("Tiling: wide
;;               (3/5)"); TAB and S-TAB again the next / previous one. From
;;               fullscreen, its hidden panes shown again (as many as fit);
;;               to fullscreen, the others hidden, the current one in front;
;;               from a side panel, the panes laid out all the same. Another
;;               workspace's hidden panes: at its next SPC w a or SPC w SPC
;; Panes are the frame's windows besides its side panels (treemacs, popups...),
;; in order: left to right, top to bottom; the main pane is the first one, or
;; where the strategy has it (tall-right: on the right).
;; A pane closed, however (SPC w d, q, its last tab...): the others laid out
;; again as the strategy has them (tall: the stack's panes at equal heights,
;; but one resized with SPC w } / {; Emacs gave the closed one's rows to its
;; neighbour).
;; TILING FIRST (config/tiling/apps.el)
;; - Applications (`+my/tiling-known-apps': your agent's sessions, the terminal,
;;   drawings, Agent UI's canvas, a page in WebKit, a database's session,
;;   Telegram, mail, the calendar; those chosen in config.el,
;;   `+my/tiling-apps') open in a new pane where the strategy puts it,
;;   whatever their own setting or Doom's popup rules say; one shown already,
;;   or a tab of a pane (a file over it): that pane. But from a
;;   command opening one in the window you're in (`+my/tiling-here-commands':
;;   Doom's SPC o T, a new terminal there): where it asks, as without tiling;
;;   from a popup or a side panel, in the pane used last, as files are.
;;   Magit isn't one: it opens in the window you're in (config/git/magit.el),
;;   but SPC g d's diff, which asks for a pane of its own (`pane-of-its-own'
;;   in its display action): the strategy places it, as an application's.
;; - Applications then behave as any buffer: a file opened in their pane is a
;;   tab there, they keep theirs (shown again when its tab closes).
;; - Files open as a tab in the current pane, always: an application's too (a
;;   link in a session, RET in magit or SPC g d's diff, SPC SPC there), one
;;   asked for in another window too, Doom's terminal's pane too. From a popup
;;   or a side panel (the sidebar, *Help*), in the pane used last (a new pane
;;   without one). Git's own (a commit message, the rebase todo: in .git/,
;;   edited for git) stay where git opens them.
;; - A pane closes with its last tab: its tab closed (config/editor/tabs.el)
;;   or its buffer killed (SPC b k, a terminal's shell ending), but the
;;   frame's last pane.
;; Without this file (config.el not loading it), each opens as it did: a
;; session in the current window, the terminal as Doom's popup, the diff on
;; the right, a drawing for the agent on its shell's left.
;; Strategies:
;; - tall: the first pane is the main one, on the left (`+my/tiling-tall-ratio'
;;   of the width), the others stacked on the right at equal heights. The
;;   second pane opens on the right, the next ones at the bottom of the stack,
;;   from whichever pane. Panes laid out otherwise are arranged tall first.
;; - tall-right: tall with its sides swapped, the main pane on the right (the
;;   same share of the width, `+my/tiling-tall-ratio'), the others stacked on
;;   the left, top to bottom. The second pane opens on the left, the next ones
;;   at the bottom of the stack.
;; - wide: tall turned on its side, the main pane on top
;;   (`+my/tiling-wide-ratio' of the height), the others in a row below it at
;;   equal widths, left to right. The second pane opens below, the next ones
;;   at the right end of the row (a full row: said).
;; - fullscreen: the current pane alone, the others hidden in order
;;   (config/tiling/hidden.el), each workspace's. A new pane opens alone, after
;;   the current one; SPC w w / W bring the others to the front in turn ("Pane
;;   2/4"); an application already open in a hidden pane: that pane in front.
;;   One Emacs opens on its own (no command: an agent's canvas, from a timer or
;;   a process) goes behind the current one instead, hidden just after it,
;;   said ("Pane 2/2, behind this one"): what you were doing stays in front.
;;   SPC w RET makes the pane on the screen the first (the main one); nothing
;;   to resize. Closing it (SPC w d, its last tab, its buffer killed, q) shows
;;   the next one. Another strategy shows them all again (its SPC w a, SPC w
;;   SPC...), as many as it has room for (the rest stay hidden, said).
;; - bsp (binary space partitioning): no main pane; a new pane halves the
;;   current one along its longer side (in pixels), on the right or below. SPC
;;   w a lays them out as a spiral, every split even; a pane closed, every split
;;   along its longer side again. SPC w ] / [ the current pane's split, SPC w }
;;   / { the one above it (not kept: even again next time).
;; More can be added to `+my/tiling-strategies'.
(defvar +my/tiling-strategy 'tall
  "How SPC w SPC places new panes: a strategy of `+my/tiling-strategies'.")

(defvar +my/tiling-tall-ratio 0.5
  "The main pane's share of the width in the tall and tall-right strategies.")

(defvar +my/tiling-tall-ratio-limits '(0.2 . 0.8)
  "The smallest and biggest share of the width SPC w [ / ] give the main pane.")

(defvar +my/tiling-wide-ratio 0.5
  "The main pane's share of the height in the wide strategy.")

(defvar +my/tiling-wide-ratio-limits '(0.2 . 0.8)
  "The smallest and biggest share of the height SPC w [ / ] give wide's main
pane.")

(defvar +my/tiling-resize-step 0.05
  "The share SPC w ] / [ add to or take from the main area, and SPC w } / {
from the current pane (tall: of the width; of the stack's height; wide: of
the height; of the row's width).")

;; FRAMES LEFT ALONE
;; A frame laid out by an application of its own: tiling neither redirects
;; what's shown in it, nor evens its panes when one closes, nor closes a
;; pane with its last tab. The agent workspace's crew (config/agent-workspace.el:
;; its stage arranges itself). Each function, called with a frame, says so;
;; one not defined (its module not loaded) is skipped.
(defvar +my/tiling-left-alone '(+my/agent-workspace-frame-p)
  "Functions of a frame: non-nil, tiling leaves it alone (see FRAMES LEFT
ALONE above).")

;; WINDOWS ATTACHED TO A PANE
;; Another module's windows inside a pane, part of it: Agent UI's views in the
;; bottom half of their session's pane (config/agent-ui.el), the Markdown and
;; Mermaid previews beside or below their file (config/emacs/attached.el).
;; They aren't panes: tiling skips them, and lays the panes out with them out
;; of the way.
;; Each function of `+my/tiling-around-layout-functions' is called with the
;; layout to do (SPC w SPC, a, RET, resizing, a strategy chosen, a new pane, a
;; pane closed), a function of no argument, and calls it: its module takes its
;; windows out before and puts them back after. Tiling knows nothing more of
;; them; one not defined (its module not loaded) is skipped.
(defvar +my/tiling-attached-functions '(agent-ui-pane-window-p +my/attached-window-p)
  "Functions of a window: non-nil, it's attached to a pane, not a pane (see
WINDOWS ATTACHED TO A PANE above).")

(defvar +my/tiling-around-layout-functions '(agent-ui-pane-around-layout +my/attached-around-layout)
  "Functions each called with a layout to do, a function of no argument,
which they call, returning its value (see WINDOWS ATTACHED TO A PANE above).")

;; APPLICATIONS, by name (see TILING FIRST above). Which are is chosen in
;; config.el: (setq +my/tiling-apps 'all), every one of them (the default), or
;; a list of names, '(agent-shell terminal); M-x customize-variable +my/tiling-apps
;; ticks them. One left out opens as it would without tiling (the terminal as
;; Doom's popup...) and isn't one otherwise either (no tab kept under a file,
;; not added to the workspace). A name unknown: a warning at startup; an old
;; one (claude: agent-shell) is still its application's (`+my/tiling-renamed-apps').
(defvar +my/tiling-known-apps
  '((agent-shell agent-shell-mode)                  ; your agent's sessions (SPC o c)
    (terminal ghostel-mode)                         ; the terminal (SPC o t)
    (drawings +my/excalidraw-mode)                  ; drawings (Option+Enter, C-c C-d)
    (agent-ui agent-ui-canvas-mode                  ; Agent UI's canvas (config/agent-ui.el)
              agent-ui-form-mode)                   ; a form of it, filled in (Fill in)
    (html +my/html-page-mode)                       ; a page in WebKit (config/html.el)
    (database sql-interactive-mode                  ; a database's session (SPC o q)
              +my/database-pin-mode)                ; a pinned result, in a pane of its own
    (telegram telega-root-mode                      ; Telegram's chat list (SPC o m)
              (telega-chat-mode . +my/tiling-telegram-new-pane-p)) ; a chat: its own pane, then that pane
    (email notmuch-hello-mode)                      ; mail (SPC o e): its searches, threads there
    (calendar calfw-calendar-mode))                 ; the calendar (SPC o k)
  "Every application tiling knows (see TILING FIRST above): (NAME MODE...),
each MODE a major mode (and the modes derived from it), whose buffers open in
a new pane; or (MODE . PREDICATE), MODE's buffers an application's, opening
in a new pane when PREDICATE, called in the buffer being shown, says so
\(else as they ask).")

(defconst +my/tiling-renamed-apps '((claude . agent-shell))
  "Applications renamed: (OLD . NEW), OLD in `+my/tiling-apps' still NEW.")

(defcustom +my/tiling-apps 'all
  "The applications (see APPLICATIONS above): all, every one of
`+my/tiling-known-apps', or a list of their names. Chosen in config.el."
  :type `(choice (const :tag "All of them" all)
                 (set :tag "These" ,@(mapcar (lambda (app) (list 'const (car app))) +my/tiling-known-apps)))
  :group 'windows)

(defvar +my/tiling-here-commands '(+ghostel/here)
  "Commands opening an application in the window you're in (see TILING
FIRST above): what they show goes where they ask, not in a new pane.")

;; AGENT PANEL'S PANE beside a session (config/agent-panel.el): a new pane
;; where the strategy puts it, as a raw split would copy the session's tabs.
(setq agent-panel-split-function #'+my/tiling-agent-panel-split)

(defvar +my/tiling-strategies
  '((tall :split +my/tiling-tall-split :arrange +my/tiling-tall-arrange
          :fits +my/tiling-tall-fits-p
          :resize-main +my/tiling-tall-resize-main :resize-pane +my/tiling-tall-resize-pane
          :closed +my/tiling-tall-closed)
    (tall-right :split +my/tiling-tall-right-split :arrange +my/tiling-tall-right-arrange
                :fits +my/tiling-tall-right-fits-p
                :resize-main +my/tiling-tall-right-resize-main
                :resize-pane +my/tiling-tall-right-resize-pane
                :closed +my/tiling-tall-right-closed :order +my/tiling-tall-right-order)
    (wide :split +my/tiling-wide-split :arrange +my/tiling-wide-arrange
          :fits +my/tiling-wide-fits-p
          :resize-main +my/tiling-wide-resize-main :resize-pane +my/tiling-wide-resize-pane
          :closed +my/tiling-wide-closed)
    (fullscreen :split +my/tiling-fullscreen-split :arrange +my/tiling-fullscreen-arrange
                :hides t :swap-main +my/tiling-fullscreen-swap-main
                :show +my/tiling-fullscreen-show)
    (bsp :split +my/tiling-bsp-split :arrange +my/tiling-bsp-arrange :fits +my/tiling-bsp-fits-p
         :resize-main +my/tiling-bsp-resize-main :resize-pane +my/tiling-bsp-resize-pane
         :closed +my/tiling-bsp-closed))
  "Tiling strategies: (NAME :split FUNCTION :arrange FUNCTION [:fits
FUNCTION] [:resize-main FUNCTION] [:resize-pane FUNCTION] [:closed FUNCTION]
[:order FUNCTION]). Each takes the panes in order, the main pane first (see
above): :split opens a new pane and returns it, :arrange lays the panes out
\(no room for them all: said, nothing changed), :closed lays out the panes
left once one closed; :fits, given a count, says if that many panes fit laid
out its way (hidden panes shown again: only so many, the rest stay hidden;
without it, all); :order, given the panes in order on the screen, puts the
main pane first if it isn't (tall-right's). A strategy that hides panes
\(:hides t, fullscreen) also has :swap-main (SPC w RET, saying what it did)
and :show (given a buffer, its hidden pane brought to the front: its window,
or nil). Resizing, as
the strategy has it, also given a DIRECTION (1 bigger, -1 smaller), keeping
the size for SPC w a and new panes, and returning what to say (\"Main pane:
55% of the width\"): :resize-main the main area (tall: its width; a strategy
whose main pane is on top: its height); :resize-pane, also given the current
pane, that pane within the others. Without one: nothing to resize, said.")

;; ====== KEY BINDINGS ======

;; In Evil's window map: SPC w ... and C-w ...
(after! evil
  (map! :map evil-window-map
        :desc "New pane (tiling)"      "SPC" #'+my/tiling-split
        :desc "Arrange panes (tiling)" "a"   #'+my/tiling-arrange
        :desc "Swap with main (tiling)" "RET" #'+my/tiling-swap-main
        :desc "Main pane bigger (tiling)" "]" #'+my/tiling-main-bigger
        :desc "Main pane smaller (tiling)" "[" #'+my/tiling-main-smaller
        :desc "Pane bigger (tiling)"       "}" #'+my/tiling-pane-bigger
        :desc "Pane smaller (tiling)"      "{" #'+my/tiling-pane-smaller
        :desc "Next pane / window"         "w" #'+my/tiling-next-pane
        :desc "Previous pane / window"     "W" #'+my/tiling-previous-pane
        :desc "Choose strategy (tiling)"   "e" #'+my/tiling-choose-strategy
        :desc "Next strategy (tiling)"     "TAB" #'+my/tiling-next-strategy
        :desc "Previous strategy (tiling)" "<backtab>" #'+my/tiling-previous-strategy))

(defvar +my/tiling-strategy-map
  (let ((map (make-sparse-keymap)))
    ;; Tab and Shift+Tab as such too: a mode binding them (org's) would take
    ;; them before they're read as TAB and S-TAB.
    (define-key map (kbd "TAB") #'+my/tiling-next-strategy)
    (define-key map [tab] #'+my/tiling-next-strategy)
    (define-key map [backtab] #'+my/tiling-previous-strategy)
    (define-key map [S-tab] #'+my/tiling-previous-strategy)
    map)
  "After SPC w TAB / S-TAB: TAB the next strategy, S-TAB the previous one.")

;; ====== CODE ======

;; In config/tiling/, in this order: each part can use what the ones before it
;; define.
(load! "tiling/panes")
(load! "tiling/hidden")                 ; panes hidden: fullscreen's
(load! "tiling/stack")                  ; a main pane and a stack: tall's, tall-right's, wide's
(load! "tiling/tall")
(load! "tiling/tall-right")
(load! "tiling/wide")
(load! "tiling/fullscreen")
(load! "tiling/bsp")
(load! "tiling/commands")
(load! "tiling/apps")
(when +my/neomacs-p
  (load! "tiling/neomacs"))
