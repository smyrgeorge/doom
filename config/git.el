;;; $DOOMDIR/config/git.el -*- lexical-binding: t; -*-
;; Git: Magit's additions (the commit graph like tig, git-delta diffs, TODOs in
;; the status buffer), SPC g d (the current file's diff in a pane), the gutter
;; following git outside Emacs, repositories on GitHub opened without cloning
;; (El Remoto). Loaded from config.el; its code is in config/git/.

;; ====== VARIABLES ======

;; COMMIT GRAPH
;; Commits are shown as a tree, like tig: in the log (l l) and in the status
;; buffer's commit sections (SPC g g: open, 20 commits), each branch's lane in
;; its own colour, drawn with box-drawing lines instead of ASCII (`*' `|' `/'
;; `\'). The log has the date and author in the margin; the status buffer
;; doesn't: a margin takes its width from the whole window, and its diffs and
;; headers were cut where it starts (L L there shows it, for that buffer).
(defvar +my/magit-graph-glyphs
  '((?* . "●") (?| . "│") (?/ . "╱") (?\\ . "╲") (?- . "─"))
  "How the characters of git's graph are drawn.")

;; THE MARGIN IN A NARROW PANE
;; The margin (the log's date and author: 36 columns) is hidden where it would
;; leave fewer columns of text than this, and shown again once the pane is
;; wide enough (config/git/magit.el). L L still hides or shows it.
(defvar +my/magit-margin-min-text 40
  "The fewest columns of text a magit buffer's margin may leave its window.")

(after! magit-log
  (put 'magit-log-mode 'magit-log-default-arguments
       '("--graph" "--color" "-n256" "--decorate"))
  (setq magit-log-margin '(t "%Y-%m-%d %H:%M " magit-log-margin-width t 18)))

(after! magit-status
  ;; The status buffer's commit sections (recent, unpushed, unpulled): open
  ;; (magit folds "Recent commits"), with more of them.
  (put 'magit-status-mode 'magit-log-default-arguments
       '("--graph" "--color" "-n256" "--decorate"))
  ;; No margin (see above); its look, when L L shows it, the log's.
  (setq magit-status-margin '(nil "%Y-%m-%d %H:%M " magit-log-margin-width t 18)
        magit-log-section-commit-count 20)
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

;; REPOSITORIES WITHOUT CLONING
;; El Remoto (packages.el) opens any GitHub or Codeberg repository, and gists,
;; as files: C-x C-f or :e /gh:OWNER/REPO (/cb: for Codeberg, /gist:), Dired
;; on it, its files read-only. On GitHub it signs in with the gh command line
;; tool's token, read when remoto first loads (config/git/remoto.el): nothing
;; stored, nothing asked; private repositories, your organizations, your
;; gists writable. Without gh, or logged out, remoto looks its own token up
;; (M-x remoto-login). Its directories open in Dired as any other
;; (config/git/remoto.el: dirvish took them for TRAMP's).
(defvar +my/remoto-gh-token t
  "Non-nil: remoto signs in to GitHub with gh's token (`gh auth token').")

;; Nothing checks a file on a forge: no language server (remoto's own
;; choice), no Flycheck (another's code, read-only: its warnings are noise).
(after! remoto
  (setopt remoto-inhibited-functions '(lsp eglot-ensure flycheck-mode)))

;; ====== KEY BINDINGS ======

;; SPC g d: the current file's diff in a pane (config/git/diff-pane.el).
(map! :leader :desc "Diff file (side pane)" "g d" #'+my/git-diff-pane)

;; Esc closes the pane too (like q).
(map! :after magit-diff
      :map magit-diff-mode-map
      :n [escape] #'+my/git-diff-pane-escape)

;; ====== CODE ======

(load! "git/magit")                     ; delta, TODOs, the graph drawn
(load! "git/diff-pane")                 ; SPC g d
(load! "git/gutter")                    ; the gutter following git outside Emacs
(load! "git/remoto")                    ; remoto signs in with gh's token
