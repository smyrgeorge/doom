;;; $DOOMDIR/config/commit.el -*- lexical-binding: t; -*-
;; The commit panel: the repository's changed files in the sidebar's place, to
;; stage and unstage; a file's diff is Magit's. Loaded from config.el; its code
;; is in config/commit/, loaded with Magit (`after!'): nothing of it as Emacs
;; starts.

;; ====== VARIABLES ======

;; THE CHANGES (config/commit/git.el)
;; What the panel shows, read from git in three calls whatever the number of
;; files (the status, the counts of the staged changes, of the unstaged): each
;; changed file in its group (Staged, Unstaged, Untracked; Conflicts while a
;; merge, a rebase or a cherry-pick stops on some), its state (modified, added,
;; deleted, renamed or copied from another, type changed), its lines added and
;; removed (none for a binary file). A file staged in part is in Staged and in
;; Unstaged. An untracked file's lines are counted in Emacs, up to a size; the
;; branch, its upstream and the commits ahead and behind it come with the status.
(defvar +my/commit-count-max-size (* 1024 1024)
  "Untracked files larger than this (bytes) show no count of their lines.")

;; THE TREE (config/commit/tree.el)
;; The repository's changed files as a tree, in treemacs (its library for trees
;; of anything): the repository (its folder, branch, ↑↓ its upstream), its
;; groups (Conflicts, Staged, Unstaged, Untracked: how many files, their lines
;; added and removed), their files (the icon the sidebar gives them, the name
;; in its state's colour, the folder dimmed, the counts at the right). A
;; checkbox before a group or a file says whether it's staged; a click on it
;; stages or unstages it. Its buffer is in treemacs-mode, so the sidebar's keys
;; and clicks work there: the arrows, a click selects, a double click opens.
;;   RET, double click   Magit's diff of the file, in the window files go in:
;;                       its changes not staged, or in Staged its staged ones;
;;                       Magit's keys there (an untracked file: the file)
;;   s / u               stage / unstage the file, or the group's files (a
;;                       conflicted file: marked resolved, asked first)
;;   x                   revert it, asked first: an untracked file deleted
;;                       (to the trash, as Emacs's setting says), a change
;;                       not staged undone, a staged file back to HEAD's
;;   e                   resolve a conflicted file (config/merge.el)
;;   gr (g without Evil) read the changes again
;;   F                   the files under their folders (a folder each, its
;;                       files under it; on a folder, s / u / x take its
;;                       files), or not: kept for the repository
;;   =                   the window fitted to the tree again (THE SIDEBAR)
(defvar +my/commit-tree-drawn-hook nil
  "Run in a tree's buffer each time it's drawn.")

(defvar +my/commit-tree-mode-map (make-sparse-keymap)
  "Keys in the tree (see `+my/commit-tree-mode').")

(defvar +my/commit-checkbox-map (make-sparse-keymap)
  "Keys on a checkbox in the tree: a click stages or unstages its line.")

(defface +my/commit-checked '((t :inherit link :underline nil))
  "A checked checkbox (staged): its colour.")

(defface +my/commit-unchecked '((t :inherit shadow))
  "An unchecked one.")

(defface +my/commit-repo '((t :inherit treemacs-root-face))
  "The repository's name.")

(defface +my/commit-branch '((t :inherit +my/treemacs-branch-face))
  "Its branch, as the sidebar shows it.")

(defface +my/commit-group '((t :inherit bold))
  "A group's name: Staged, Unstaged...")

(defface +my/commit-count '((t :inherit shadow))
  "A group's count of files, its lines added and removed, the carets.")

(defface +my/commit-folder '((t :inherit shadow))
  "A file's folder, where it was renamed from.")

(defface +my/commit-folder-name '((t :inherit treemacs-directory-face))
  "A folder's name, the tree grouped by folder.")

(defface +my/commit-deleted '((t :inherit shadow :strike-through t))
  "A deleted file's name.")

(defface +my/commit-added '((t :inherit success :weight normal))
  "A file's lines added (+3).")

(defface +my/commit-removed '((t :inherit error :weight normal))
  "Its lines removed (−1).")

;; THE SIDEBAR (config/commit/sidebar.el)
;; SPC o g shows the tree in the sidebar's place: in the project tree's window
;; (the same width, the same place), or, with no sidebar open, in a window of
;; its own where the sidebar goes. It's selected, its changes read again, and
;; from a changed file it's on that file. SPC o g there brings the project
;; tree back (SPC o p too), and so does q, as SPC o p opens it. Opened, the
;; window widens to fit the tree, as treemacs's = fits its own (= there does
;; it again), when the project tree's width is too narrow for it: at most
;; `+my/commit-max-width' columns, and half the frame; the project tree's
;; width comes back with it. A folder too long for its line (a long path in
;; a monorepo) is shortened to its end, as many of its last folders as fit
;; (…/common/entities/jsonb; … alone if not even the last one does), whole
;; on hover; again as the window's width changes (drag its edge wider: more
;; of it). It follows the
;; repository of the window you're in, as the sidebar follows its project.
;; Its header line shows
;; the repository's line, as the sidebar's sticky title does (the tree's own
;; line for it hidden); Cmd+C copies the file at point itself (Linux:
;; Ctrl+Shift+C), Option+Cmd+C and ya its path, as in the sidebar.

(defvar +my/commit-max-width 60
  "The most columns the commit panel widens to, opened: its lines longer
than that, their folders shortened.")

;; THE MESSAGE (config/commit/message.el)
;; Under the tree, in the sidebar's column, a box for the commit's message (a
;; git-commit buffer: the summary's length marked, M-p / M-n the earlier
;; messages), and under it a bar of its own (a mode line, as tall as the ones
;; beside it, with doom-modeline). On its left what the commit takes (3
;; staged +42 −7; Nothing staged; the conflicts, while some are); on its
;; right a button: Commit (C-c C-c), its ↑ half Commit and Push (C-c C-p: the
;; branch pushed with Magit once the commit is done, to its push-remote,
;; else its upstream, else Magit asks). With nothing to commit and the branch
;; ahead of its upstream (or with none yet), the ↑ half pushes alone (↑2:
;; its commits ahead). A half that can't be used now is dimmed, why said on
;; hover; one that can, its key. Images as tall as the bar, their corners
;; rounded; text in a terminal.
;; A commit runs through Magit, in the background: git's hooks run, Magit
;; logs it, the bar's left says Committing… then Pushing…, a spinner turning;
;; failed, Magit's log shows why, the message stays and the bar says so a
;; moment; done, the box is emptied, the tree read again and the bar says the
;; commit's hash a moment. Nothing staged: Commit says so. The message stays
;; in its box while the panel is closed; c in the tree goes to it. A thin
;; line over the box parts it from the tree; empty, it says "Commit
;; message", dimmed; no line numbers, current line's highlight or ~ past its
;; end there.
(defvar +my/commit-message-height 10
  "The message box's height, in lines (its bar included).")

(defvar +my/commit-message-mode-map (make-sparse-keymap)
  "Keys in the message box (see `+my/commit-message-mode').")

(defvar +my/commit-done-seconds 3
  "How long the bar says a commit or a push is done, or failed (seconds).")

(defface +my/commit-button '((t :inherit (bold link) :underline nil))
  "The bar's button when it can be used: its colour (filled with it, or
outlined; a new theme's at the next redraw).")

(defface +my/commit-button-off '((t :inherit (bold shadow)))
  "The bar's button when it can't be used now (nothing staged, no message,
committing): dimmed.")

(defface +my/commit-status '((t :inherit shadow))
  "\"Nothing staged\" on the bar's left.")

(defface +my/commit-busy '((t :inherit link :underline nil))
  "Committing… and Pushing… on the bar, its spinner.")

(defface +my/commit-done '((t :inherit success))
  "The bar's ✓ once a commit or a push is done.")

(defface +my/commit-failed '((t :inherit error))
  "The bar's ✗ once a commit or a push failed, the conflicts' count.")

(defface +my/commit-placeholder '((t :inherit shadow))
  "\"Commit message\" in the box while it's empty.")

(defface +my/commit-message-rule '((t :inherit vertical-border))
  "The thin line over the box: its foreground's colour (a new theme's at
the next redraw).")

;; FOLLOWING GIT (config/commit/refresh.el)
;; A commit, git add, a reset or a checkout made outside Emacs (the agent, a
;; terminal), Magit's own operations, a file saved: the trees are drawn again,
;; those shown at once, the others once shown; a burst of changes, once. The
;; gutter's watch on the git folder tells (config/git.el, GIT OUTSIDE EMACS);
;; an open tree keeps its repository watched, no file of it open.

;; ====== KEY BINDINGS ======

(map! :leader :desc "Commit panel" "o g" #'+my/commit)

(map! :map +my/commit-tree-mode-map
      "s"  #'+my/commit-stage
      "u"  #'+my/commit-unstage
      "x"  #'+my/commit-revert
      "e"  #'+my/commit-merge-at-point
      "g"  #'+my/commit-tree-refresh
      "F"  #'+my/commit-tree-toggle-folders
      "="  #'+my/commit-fit-width
      "q"  #'+my/commit-quit
      "c"  #'+my/commit-message-focus
      "s-c"   #'+my/commit-copy-file
      "M-s-c" #'+my/commit-copy-path
      :map +my/commit-message-mode-map
      "C-c C-c" #'+my/commit-commit
      "C-c C-p" #'+my/commit-commit-and-push
      :map +my/commit-checkbox-map
      [mouse-1]        #'+my/commit-checkbox-click
      [down-mouse-1]   #'ignore
      [double-mouse-1] #'ignore
      [triple-mouse-1] #'ignore)

(map! :unless (+my/macos-p)
      :map +my/commit-tree-mode-map
      "C-S-c" #'+my/commit-copy-file)

;; treemacs's buffers are in Evil's treemacs state (motion's keys: e, g...).
(after! treemacs-evil
  (evil-define-key* 'treemacs +my/commit-tree-mode-map
    "s"  #'+my/commit-stage
    "u"  #'+my/commit-unstage
    "x"  #'+my/commit-revert
    "e"  #'+my/commit-merge-at-point
    "gr" #'+my/commit-tree-refresh
    "F"  #'+my/commit-tree-toggle-folders
    "="  #'+my/commit-fit-width
    "q"  #'+my/commit-quit
    "c"  #'+my/commit-message-focus
    "ya" #'+my/commit-copy-path))

;; ====== CODE ======

;; Its commands are autoloaded from Magit: the first one run loads Magit, and
;; these parts with it (as SPC g g does), then runs.
(autoload '+my/commit-read "magit")
(autoload '+my/commit-tree-buffer "magit")
(autoload '+my/commit "magit" nil t)

;; In config/commit/, in this order: each part can use what the ones before it
;; define.
(after! magit
  (load! "commit/git")
  (load! "commit/tree")
  (load! "commit/sidebar")
  (load! "commit/message")
  (load! "commit/refresh"))
(when +my/neomacs-p
  (load! "commit/neomacs"))
