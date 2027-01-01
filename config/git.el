;;; $DOOMDIR/config/git.el -*- lexical-binding: t; -*-
;; Git: Magit's additions (the commit graph like tig, git-delta diffs, TODOs in
;; the status buffer), SPC g d (the current file's diff in a pane), the gutter
;; following git outside Emacs. Loaded from config.el; its code is in
;; config/git/.

;; ====== VARIABLES ======

;; COMMIT GRAPH
;; Commits are shown as a tree, like tig: in the log (l l) and in the status
;; buffer's commit sections (SPC g g: open, 40 commits), each branch's lane in
;; its own colour, drawn with box-drawing lines instead of ASCII (`*' `|' `/'
;; `\'). The log has the author and date in the margin. The status buffer has
;; them at the right end of its commits' lines instead (config/git/magit.el):
;; a margin takes its width from the whole window, and its diffs and headers
;; were cut where it starts (L L there shows it, for that buffer).
(defvar +my/magit-graph-glyphs
  '((?* . "●") (?| . "│") (?/ . "╱") (?\\ . "╲") (?- . "─"))
  "How the characters of git's graph are drawn.")

;; THE MARGIN IN A NARROW PANE
;; The margin (the log's date and author: 36 columns) is hidden where it would
;; leave fewer columns of text than this, and shown again once the pane is
;; wide enough (config/git/magit.el). L L still hides or shows it. The status
;; buffer's authors and dates are hidden and shown again by the same rule.
(defvar +my/magit-margin-min-text 40
  "The fewest columns of text a magit buffer's margin may leave its window
(in the status buffer: its commits' author and date, their line).")

(after! magit-log
  (put 'magit-log-mode 'magit-log-default-arguments
       '("--graph" "--color" "-n256" "--decorate"))
  (setq magit-log-margin '(t "%Y-%m-%d %H:%M " magit-log-margin-width t 18)))

(after! magit-status
  ;; The status buffer's commit sections (recent, unpushed, unpulled): open
  ;; (magit folds "Recent commits"), with more of them.
  (put 'magit-status-mode 'magit-log-default-arguments
       '("--graph" "--color" "-n256" "--decorate"))
  ;; No margin (see above). Its look is the log's: L L's margin has it, and
  ;; the author and date on the commits' lines.
  (setq magit-status-margin '(nil "%Y-%m-%d %H:%M " magit-log-margin-width t 18)
        magit-log-section-commit-count 40)
  (add-to-list 'magit-section-initial-visibility-alist '(recent . show))
  (add-to-list 'magit-section-initial-visibility-alist '(unpushed . show)))

;; MAGIT IN THE WINDOW YOU'RE IN
;; Magit's buffers (SPC g g's status, a log, a diff, a commit, a stash) open in
;; the window you're in, in place of what it shows (q brings it back), and
;; keep it: from the status, a log or a commit replaces it there too. Not an
;; application of tiling's (config/tiling.el): no pane of its own. Magit's
;; process log, and a commit message's diff, open below as Doom has them; SPC
;; g d's diff is a pane of its own (below). (config/git/magit.el)

;; A diff's --stat summary (SPC g d's) as wide as its window, not git's 80
;; columns cut at a narrow pane's edge; fitted again on each refresh (a save,
;; g).
(after! magit-diff
  (setq magit-diff-extra-stat-arguments #'magit-diff-use-window-width-as-stat-width))

;; A MERGE COMMIT
;; A merge's files are listed against its first parent (the branch merged
;; into), but git's diff of it has only those that differ from both parents: a
;; clean merge listed its files and had no diff. Each file's diff is against
;; the first parent too. A commit that isn't a merge has the same diff as
;; without it. How conflicts were resolved is in the combined diff: D, then -X,
;; in the commit's buffer.
(after! magit-diff
  (put 'magit-revision-mode 'magit-diff-default-arguments
       '("--stat" "--no-ext-diff" "--diff-merges=first-parent")))

;; GIT OUTSIDE EMACS
;; A commit, git add, a reset or a checkout made outside Emacs (your agent, a
;; terminal) changes a file's diff, not the file: nothing was reverted, and
;; Doom's vc-gutter redraws only on ESC, a window or frame switch. Each
;; repository a file is open in has its git folder watched (file-notify: its
;; index, HEAD, ORIG_HEAD, packed-refs; config/git/gutter.el): changed, its
;; buffers' git state is read again (the mode line's branch and state) and
;; their gutter (diff-hl) redrawn, and with it the stripe's changes (config/
;; stripe.el). Those shown at once; the others once shown (a workspace
;; switched to). A buffer with unsaved changes is left alone. Magit's own
;; refreshes do it already (diff-hl-magit-post-refresh). Other features
;; follow it too: `+my/git-changed-functions' are told (the commit panel),
;; and a repository stays watched while one of
;; `+my/git-watch-wanted-functions' wants it, though no file of it is open.
(defvar +my/git-changed-functions nil
  "Functions called with a repository's root once its git folder changed
(after the gutter's own refresh, once for a burst).")

(defvar +my/git-watch-wanted-functions nil
  "Functions called with a repository's root: one returning non-nil keeps
its git folder watched while no file of it is open.")

;; ====== KEY BINDINGS ======

;; SPC g d: the current file's diff in a pane (config/git/diff-pane.el).
(map! :leader :desc "Diff file (side pane)" "g d" #'+my/git-diff-pane)

;; Esc closes the pane too (like q).
(map! :after magit-diff
      :map magit-diff-mode-map
      :n [escape] #'+my/git-diff-pane-escape)

;; ====== CODE ======

(load! "git/magit")                     ; delta, TODOs, the graph, authors and dates
(load! "git/diff-pane")                 ; SPC g d
(load! "git/gutter")                    ; the gutter following git outside Emacs
