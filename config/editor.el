;;; $DOOMDIR/config/editor.el -*- lexical-binding: t; -*-
;; The editor: editing, scrolling, tabs, Option+Enter, getting around, a
;; column of cursors, the sticky header, spelling, tree-sitter grammars, long
;; lines, Evil, the mode line. Loaded from config.el; its code is in
;; config/editor/.

;; ====== VARIABLES ======

;; EDITING
;; SPC c ~: cycle the word at point through snake_case, UPPER_CASE,
;; PascalCase, camelCase and kebab-case.
(use-package! string-inflection
  :commands string-inflection-all-cycle)

;; RAINBOW BRACKETS
;; Color (), [] and {} by nesting depth in code, so matching pairs are easy
;; to spot.
(use-package! rainbow-delimiters
  :hook (prog-mode . rainbow-delimiters-mode))

;; SMOOTH SCROLL
;; Doom's smooth-scroll module (ultra-scroll) scrolls by the pixels each wheel
;; event reports, all at once: right for a trackpad's stream of small steps,
;; but a mouse wheel reports a few lines per notch (51 px here), so it still
;; moved in jumps. Bigger steps now glide, fast at first and slowing down
;; (ease-out); notches in quick succession add to what's left, without a
;; restart. A frame per refresh of the display (60 Hz), each covering a share
;; of what's left that depends on the time since the last one: a late frame
;; catches up instead of slowing the glide down.
(defvar +my/smooth-scroll-min-step 20
  "Wheel steps bigger than this many pixels glide; smaller ones (trackpads) don't.")

(defvar +my/smooth-scroll-frame (/ 1.0 60)
  "Seconds between the frames of a glide: the display's refresh (60 Hz).")

(defvar +my/smooth-scroll-time-constant 0.05
  "Seconds in which a glide covers ~63% of what's left; it ends after about
three times this.")

;; A stream of big steps (a trackpad's flick, its momentum) doesn't glide: each
;; step scrolls as it comes (config/editor/smooth.el). A wheel's notches, even
;; spun fast, come slower than this.
(defvar +my/smooth-scroll-stream 0.03
  "Wheel steps closer than this many seconds are a stream: scrolled as they
come, not glided.")

;; While one goes on, the mode line (doom-modeline) is built a few times a
;; second, not at each frame: less garbage, fewer pauses to collect it
;; (config/editor/modeline.el).
;; Files shown in windows are coloured whole once Emacs is idle, so a scroll
;; into a part not seen yet draws text coloured already; once edited, only a
;; few screens around each window (config/editor/fontify.el).
(defvar +my/fontify-ahead-idle 1.0
  "Seconds of idle before the files shown in windows are coloured whole.")

(defvar +my/fontify-ahead-max-size 2000000
  "Files bigger than this many characters aren't coloured ahead.")

(defvar +my/fontify-ahead-screens 3
  "Once a file shown was edited, screens of it coloured ahead past the end of
each window showing it, and as many before its start: not the whole file.")

;; In neomacs its own scrolling instead (config/editor/neomacs.el): a scroll is
;; over once no step of it came for this long, as ultra-scroll's is.
(defvar +my/smooth-scroll-idle 0.5
  "Seconds without a step after which a scroll of the built-in pixel
scrolling is over (`ultra-scroll-idle-time' is ultra-scroll's).")

(defvar +my/modeline-scroll-interval 0.1
  "While a wheel or trackpad scroll goes on, seconds at least between a
window's mode lines built (0: at each frame).")

(after! ultra-scroll
  ;; Doom's module pauses hl-todo during scrolls (`ultra-scroll-hide-functions'),
  ;; so TODO/NOTE/FIXME lost their highlight while scrolling and got it back
  ;; when it stopped: they flickered. Keep them on.
  (remove-hook 'ultra-scroll-hide-functions #'hl-todo-mode)

  ;; It "pauses" highlighting too: ultra-scroll calls (jit-lock-mode -1) as a
  ;; scroll starts and (jit-lock-mode 1) once it ends. But jit-lock-mode isn't
  ;; a minor mode: any argument turns it on, and turning it on uncolours the
  ;; whole buffer, to colour it again as it shows. So every scroll after a
  ;; pause wiped the file's colours: its first frames coloured the whole
  ;; window again (26-37 ms against 16.7), the rest of it ran into uncoloured
  ;; text, and the colours made ahead (config/editor/fontify.el) were gone.
  ;; Nothing was ever paused: off the list.
  (remove-hook 'ultra-scroll-hide-functions #'jit-lock-mode)

  ;; Doom also has it freeze the mode line during scrolls, by pushing onto
  ;; `mode-line-format'. In a buffer whose mode line is a string (Doom's popups,
  ;; e.g. *Messages*) that made it an invalid list: evil, which updates the mode
  ;; line on every state change, then failed, so Esc couldn't close the popup;
  ;; and its cleanup timer failed when the window was gone. Leave it alone.
  (setq ultra-scroll-throttle-mode-line nil))

;; INDENT GUIDES AS BITMAPS
;; Doom's indent-guides module draws indent-bars' bars as characters on macOS,
;; bitmaps (stipples) being "far slower" there. Not on Emacs 30 and later:
;; scrolling a 2000-line Python file, a frame took ~5.5 ms more with character
;; bars, ~1 ms with stipples (the frame's budget at 60 Hz: 16.7 ms; a fast
;; scroll lagged). Stipples now, solid as the characters were (indent-bars'
;; own pattern is dashed). Before Emacs 30 as Doom chose: pgtk crashed on them.
(after! indent-bars
  (when (>= emacs-major-version 30)
    (setq indent-bars-prefer-character nil
          indent-bars-pattern ".")))

;; TABS PER WINDOW
;; Each window has its own tabs: the buffers
;; shown in it, in the order they first were (Emacs's tab line, instead of
;; Doom's centaur-tabs, whose tab groups were per project and shared by every
;; window). A split starts with one tab, the buffer it shows. Files, agent
;; sessions, dired, magit, new buffers (SPC b N) and the buffer list (SPC b i)
;; get tabs; other buffers only while shown. With
;; Doom's workspaces, a window's tabs are the current workspace's buffers only
;; (a new workspace starts in the last one's window, its history with it).
;; Closing a tab (its ✕, a middle click) takes it off that window, which goes
;; back to the tab it showed before; closing its last tab closes the window
;; (the frame's only one, beside side panels, shows Doom's dashboard instead).
;; Its buffer is killed too, as SPC b k does, once no other window has it as a
;; tab: a file, an agent's session, a terminal, magit, dired, help. Asked
;; first when it runs (a session, a terminal) or is a file with unsaved
;; changes: no, and nothing closes. The buffer list (SPC b i) is killed with
;; its q too.
;; Tabs look as they did: an icon, a bar on the current one, • when unsaved.
;; Right-clicking a tab: Emacs's Close and Close other tabs, and
;; Split Vertically (a pane on the right) and Split Horizontally (below): the
;; new pane has only that tab and takes focus; the tab stays where it was too.
(defvar +my/tabs-height 22
  "Height of the tab row in graphical frames, in pixels.")

(defvar +my/tabs-bar-width 2
  "Width of the bar marking the current tab, in pixels.")

(defvar +my/tabs-prefix-functions nil
  "Functions called with a tab's buffer, each returning text its tab starts
with (before its icon), or nil; the first text is used. An agent's avatar on
its worktree's files (config/agent-workspace.el).")

(defvar +my/tabs-label-functions nil
  "Functions called with the buffer of a tab visiting no file, each returning
the tab's label instead of its buffer's name, or nil; the first label is
used. An Agent UI canvas showing a lone panel: its title (config/agent-ui.el).")

(defvar +my/tabs-real-modes '(ibuffer-mode
                               beads-list-mode beads-detail-mode beads-detail-vui-mode
                               +my/database-table-mode
                               +my/webkit-mode)
  "Major modes whose buffers keep a tab though they visit no file, as files
do: in the workspace, listed by SPC b b, killed once no window has them as
a tab (q too). The buffer list (SPC b i); the issue list and its issues
\(SPC o i, config/beads.el); a table's rows opened from the database
explorer (config/database/table.el); a web page (config/webkit.el). Modes
derived from them too, but those of `+my/tabs-own-rule-modes'.")

(defvar +my/tabs-own-rule-modes '(+my/pdf-mode +my/excalidraw-mode +my/html-page-mode
                                  +md-preview-page-mode +my/mermaid-preview-page-mode)
  "Modes derived from one of `+my/tabs-real-modes' that it doesn't take in.
A PDF and a drawing are files: their tab is a file's, and q only hides them.
An HTML page is one of tiling's applications. The Markdown and Mermaid
previews are part of their file's pane: no tab.")

;; A pane's tab line never resizes it (a pane below another: Emacs drags its
;; top edge from wherever its tab line has no keymap): every part of it has
;; one (config/editor/tabs.el). Off its tabs, this one: a press selects the
;; window; the pane is resized from the mode line above it or the divider.
(defvar-keymap +my/tabs-line-map
  :doc "The tab line's keymap off its tabs: between them, after the last."
  "<tab-line> <down-mouse-1>" #'ignore
  "<tab-line> <drag-mouse-1>" #'ignore
  "<tab-line> <mouse-1>" #'mouse-select-window)

;; A MINIBUFFER LEFT OPEN (M-x, a prompt) while you're in another window:
;; tinted with the theme's yellow, its prompt and input in their own colours,
;; instead of Emacs's bold dark red on bright yellow
;; (config/editor/minibuffer.el).
(defvar +my/minibuffer-nonselected-tint 0.25
  "How much of the theme's yellow the minibuffer left open is tinted with.")

;; THE BUFFER LIST (SPC b i)
;; Grouped by workspace: each buffer under the one it's in, Beads' issues and
;; agents' sessions too; one in none under Default. Without workspaces,
;; by project (Doom's).

;; The tab line drawn and closed as above (config/editor/tabs.el); none in the
;; sidebar or the dashboard.
(after! tab-line
  (setq tab-line-tabs-function #'+my/tabs-window-buffers
        tab-line-tab-name-format-function #'+my/tabs-format
        tab-line-cache-key-function #'+my/tabs-cache-key
        tab-line-close-tab-function #'+my/tabs-close
        tab-line-close-button-show t
        tab-line-new-button-show nil      ; new buffers come from the usual commands
        tab-line-switch-cycling t)
  (dolist (mode '(treemacs-mode +doom-dashboard-mode))
    (add-to-list 'tab-line-exclude-modes mode)))

;; On with the first buffer opened (Doom's `doom-first-buffer-hook').
(add-hook 'doom-first-buffer-hook #'global-tab-line-mode)

;; CONTEXT ACTIONS
;; One menu (grouped, in vertico) with everything that applies at point:
;; - Spelling: suggestions and "add to dictionary", when spell-fu flagged the
;;   word at point.
;; - Code actions: the LSP server's quick fixes and refactors for the point or
;;   the active region (same list as SPC c a).
;; - Your agent (named for it: the project's session's, else yours, Claude
;;   Code): send the error at point or the selection to it (agent-shell),
;;   either as a ready prompt (fix / explain) or into the prompt for you to
;;   finish.
;; - PDF: in a PDF (config/pdf.el, which adds its provider first), for
;;   the selected text: copy, search the PDF or the web, the agent; Preview, print.
;;
;; Each section comes from a provider: a function that returns a list of
;; (GROUP LABEL FUNCTION). To add more, write a provider and
;; (add-to-list '+my/context-action-providers #'my-provider t).
(defvar +my/context-action-providers
  '(+my/context-actions-spelling
    +my/context-actions-lsp
    +my/context-actions-agent-shell)
  "Functions returning the actions available at point, as (GROUP LABEL FUNCTION).
The menu shows groups in this order.")

(defvar +my/context-actions-max-suggestions 5
  "How many spelling suggestions to show (aspell lists the likeliest first).")

;; STICKY HEADER
;; The header line of code windows shows the classes/functions the top visible
;; line is inside, once their first lines have scrolled out of view: e.g.
;; "class Foo › def bar(self):". Otherwise it
;; shows the file's path in the project. Nested scopes come from tree-sitter
;; where the major mode uses it; other modes get the enclosing defun only.
;; In Markdown (markdown-ts-mode) the scopes are the headings: "# Guide › ## Setup".
;; Never wider than its window: in a narrow pane the scopes are cut to their
;; names ("class Foo › def bar"), then the outer ones dropped ("… › def bar");
;; the path is cut from the left, its file's name kept.
;; The header row is always there, so the text doesn't shift when it changes.
;; Only where scopes can be told (e.g. not in HTML: web-mode has no notion of
;; them): elsewhere there's no header row.
(defvar +my/sticky-separator " › "
  "Between the scopes in the header.")

(defvar +my/sticky-defun-types
  '((kotlin . "\\`\\(class\\|object\\|function\\)_declaration\\'\\|\\`companion_object\\'"))
  "Tree-sitter node types of the scopes the sticky header shows (classes,
functions), by language, for languages whose mode declares neither its
defuns nor an outline (kotlin-ts-mode); the others' come from their mode.
An entry overrides a mode's own (set in config.el).")

;; SPELLING
;; CAMELCASE
;; Check identifiers like AgreementController as Agreement + Controller
;; instead of flagging them whole. Only applies to words that
;; would otherwise be marked as misspelled.
(setq spell-fu-word-delimit-camel-case t)

;; TECH WORDS
;; dict/tech.txt holds ~40k programming words English lacks (rect, rgba, async,
;; kotlin, stdout, postgres...), built by scripts/dict.sh from cspell's
;; dictionaries. Load it in every spell-checked buffer, next to English and the
;; personal dictionary. It's read-only, so zg / "Add to dictionary" still go to
;; the personal dictionary without asking which one.
(defvar +my/spell-tech-words-file (expand-file-name "dict/tech.txt" doom-user-dir))

;; TREE-SITTER GRAMMARS
;; The first file of a language asked to download and build its tree-sitter
;; grammar (Doom's "Missing tree-sitter grammars: ... Install now?"). Instead,
;; once Emacs has started and been idle a moment, every grammar the enabled
;; languages need (what their modules in init.el register with
;; `set-tree-sitter!') that isn't there yet is downloaded and built, with the
;; same recipes, into Doom's grammar folder (.local/etc/tree-sitter). In the
;; background: another Emacs (`emacs --batch') builds them, as building them
;; here would freeze Emacs for minutes. Its output is in *tree-sitter
;; grammars*; a message says when it starts and ends. A language enabled later
;; (init.el, `doom sync') gets its grammars at the next start.
;; M-x +my/tree-sitter-install-grammars does it now.
(defvar +my/tree-sitter-install-delay 10
  "Idle seconds after startup before missing grammars get built; nil: never.")

(defconst +my/tree-sitter-buffer "*tree-sitter grammars*"
  "Where the build's output goes.")

;; LONG LINES
;; Files with very long lines (e.g. an HTML report embedding its data as one
;; 50,000-character line) open in `so-long-mode', which still wraps them: one
;; line then fills screens of rows, and each scroll step over it lays it all out
;; again (~60 ms a step: the scroll stuttered). Don't wrap there (~13 ms): the
;; line takes one row; M-x toggle-truncate-lines to read it wrapped.
;; Lines over 5,000 characters count as very long (Doom keeps Emacs's 10,000
;; in native-comp builds): an HTML report with 7,000-character SVG lines stayed
;; in web-mode, where redisplay walks each such line character by character
;; (highlighting, ligatures), ~6 ms a line a pass: scrolling stalled for
;; seconds. A notice says so, with the way back (editor/long-lines.el).
(defvar +my/long-line-threshold 5000
  "Files with lines longer than this many characters open in `so-long-mode'.")

(after! so-long
  (setq so-long-threshold +my/long-line-threshold)
  (setf (alist-get 'truncate-lines so-long-variable-overrides) t))

;; LARGE FILES
;; Decided before a file's mode runs, not after (editor/large-files.el): very
;; long lines open in `so-long-mode' at once, the file's own mode never run; a
;; large file (more lines than Doom's `doom-file-lines-threshold-alist', 20,000
;; here, or bigger than this) opens in its own mode without the language
;; server, spelling, syntax checking, the sticky header and the stripe, with a
;; notice and Open normally (asked first over the second size).
(defvar +my/large-file-size (* 1024 1024)
  "Files bigger than this many bytes open light (see above).")

(defvar +my/large-file-ask-size (* 10 1024 1024)
  "Opening normally a large file bigger than this asks first.")

;; EMACS LISP PACKAGES CHECKED
;; flycheck-package (package-lint) checks that each package in a file's
;; Package-Requires can be installed from package.el's archives. Doom installs
;; packages with straight and never downloads their index, so each one was "not
;; installable" (agent-ui.el's agent-shell and vui, both on MELPA). That check
;; is skipped while package.el knows no packages; package-lint's others run as
;; before, and a package's CI runs it with MELPA's index (editor/package-lint.el).

;; A NEWLINE WITH TEXT ADDED AFTER IT
;; Doom continues a comment on RET, looking for the newline just typed before
;; point. Where a mode had already added text after it (agent-shell, a list's
;; next "- "), it wasn't found, and each newline there ended in an error.
;; Emacs's own indentation skips such a newline; so does Doom's part now
;; (editor/newline.el).

;; EVIL
;; Saving a buffer returns to normal state.
(add-hook! 'after-save-hook #'evil-normal-state)

;; A COLUMN OF CURSORS
;; gz j / gz k (a cursor on the line, point on the next / previous one) go on
;; with j / k (↓ / ↑) until any other key; back towards where it started, the
;; last cursor goes: gz j j, 3 cursors down a column
;; (config/editor/cursors.el).
(defvar +my/cursors-column-map
  (let ((map (make-sparse-keymap)))
    (define-key map "j" #'+my/cursors-column-next)
    (define-key map "k" #'+my/cursors-column-previous)
    (define-key map [down] #'+my/cursors-column-next)
    (define-key map [up] #'+my/cursors-column-previous)
    map)
  "After gz j / gz k: j / ↓ the column a line down, k / ↑ a line up.")

;; ====== KEY BINDINGS ======

(map! :leader :desc "Cycle case style" "c ~" #'string-inflection-all-cycle)

;; Q CLOSES TRANSIENT MENUS
;; Transient menus (agent-shell's help and drawing menus, magit's...) closed
;; with Esc (Doom binds it) or C-g, but q only said "Unbound suffix: q". q
;; closes them too now, like Vim's q and Doom's popups. A menu that uses q for
;; something of its own keeps it: in magit's dispatch it buries the buffer, in
;; blame and git-timemachine it quits those (`transient-bind-q-to-quit' would
;; move such keys to Q, and Q's to M-q; not done).
(after! transient
  (keymap-set transient-base-map "q" #'transient-quit-one)
  (keymap-set transient-sticky-map "q" #'transient-quit-seq))

;; TABS
(map! :n "gt" #'tab-line-switch-to-next-tab
      :n "gT" #'tab-line-switch-to-prev-tab)

;; Cmd+1..8 show the window's tabs 1-8, Cmd+9 its last, as in browsers (Doom
;; had them switch workspaces: M-1..9 and SPC TAB 1..9 still do); where there
;; are no tabs (side panels, popups), they switch workspaces, as before.
(map! :gn "s-1" #'+my/tabs-select-1
      :gn "s-2" #'+my/tabs-select-2
      :gn "s-3" #'+my/tabs-select-3
      :gn "s-4" #'+my/tabs-select-4
      :gn "s-5" #'+my/tabs-select-5
      :gn "s-6" #'+my/tabs-select-6
      :gn "s-7" #'+my/tabs-select-7
      :gn "s-8" #'+my/tabs-select-8
      :gn "s-9" #'+my/tabs-select-9)

;; On Linux also Ctrl+1..9 (config/emacs.el, KEYS), as Linux's browsers
;; (Alt+1..9 stay Doom's workspaces).
(map! :unless (+my/macos-p)
      :gn "C-1" #'+my/tabs-select-1
      :gn "C-2" #'+my/tabs-select-2
      :gn "C-3" #'+my/tabs-select-3
      :gn "C-4" #'+my/tabs-select-4
      :gn "C-5" #'+my/tabs-select-5
      :gn "C-6" #'+my/tabs-select-6
      :gn "C-7" #'+my/tabs-select-7
      :gn "C-8" #'+my/tabs-select-8
      :gn "C-9" #'+my/tabs-select-9)

;; Cmd+W closes the current tab, like its ✕ (Doom's closed the window, or the
;; workspace with its last window); where there are no tabs (popups, side
;; panels), the window, as before.
(map! "s-w" #'+my/tabs-close-current)

;; On Linux also Ctrl+Shift+W (Ctrl+W is Vim's windows), as Linux's terminals.
(map! :unless (+my/macos-p) "C-S-w" #'+my/tabs-close-current)

;; SPC b z (bury the buffer) on a window's last tab closes the window, as the
;; tab's ✕ does, the buffer kept; with other tabs, back to the one before.
(map! [remap bury-buffer] #'+my/tabs-bury)

;; The tab menu (right click, see above). A press on a tab's ✕ doesn't resize
;; its pane either (Emacs's map for it has only the click, which closes it).
(after! tab-line
  (keymap-set tab-line-tab-map "<tab-line> <down-mouse-3>" #'+my/tabs-context-menu)
  (keymap-set tab-line-tab-close-map "<tab-line> <down-mouse-1>" #'ignore))

;; OPTION+ENTER
;; Visual state too: code actions and the agent's actions work on the selection.
(map! :nvi "M-RET" #'+my/context-actions)

;; Org keeps M-RET for "new heading/item".
(map! :after org :map org-mode-map :ni "M-RET" #'org-meta-return)

;; GO TO DECLARATION OR USAGES
;; Cmd+B on a symbol: on a use, jump to its declaration; on the
;; declaration itself, list its usages (Enter opens one). Cmd+[ goes back.
(map! "s-b" #'+my/goto-declaration-or-usages)

;; On Linux Ctrl+Shift+B (Ctrl+B is Vim's page up).
(map! :unless (+my/macos-p) "C-S-b" #'+my/goto-declaration-or-usages)

;; A COLUMN OF CURSORS
;; gz j / gz k: Doom's keys, its commands' places taken (the same first step,
;; then j / k go on).
(map! [remap evil-mc-make-cursor-move-next-line] #'+my/cursors-column-down
      [remap evil-mc-make-cursor-move-prev-line] #'+my/cursors-column-up)

;; BACK / FORWARD
;; Cmd+[ / Cmd+]: back / forward through the places the cursor jumped from and
;; to (better-jumper).
(map! "s-[" #'better-jumper-jump-backward)

(map! "s-]" #'better-jumper-jump-forward)

;; On Linux Alt+← / Alt+→, as browsers (C-o / C-i too, Vim's); in insert
;; state they still move by words.
(map! :unless (+my/macos-p)
      :nvm "M-<left>"  #'better-jumper-jump-backward
      :nvm "M-<right>" #'better-jumper-jump-forward)

;; PREVIOUS / NEXT BUFFER
;; M-[ / M-], GUI only: in a terminal, M-[ / M-] are ESC [ / ESC ], the
;; prefixes of escape sequences (mouse, focus, OSC), so binding them flips
;; buffers. (Defined here: the bindings call it as this file loads.)
(defun +my/gui-only (cmd)
  `(menu-item "" ,cmd :filter ,(lambda (c) (when (display-graphic-p) c))))

(map! "M-[" (+my/gui-only #'previous-buffer)
      "M-]" (+my/gui-only #'next-buffer))

;; ====== CODE ======

;; In config/editor/, in this order: each part can use what the ones before it
;; define.
(load! "editor/margin")
(load! "editor/wrapped")
(load! "editor/fontify")
(load! "editor/smooth")
(if +my/neomacs-p
    (load! "editor/neomacs")
  (load! "editor/glide"))
(load! "editor/modeline")
(load! "editor/tabs")
(load! "editor/buffer-list")
(load! "editor/minibuffer")
(load! "editor/actions")
(load! "editor/navigation")
(load! "editor/cursors")
(load! "editor/sticky")
(load! "editor/spell")
(load! "editor/tree-sitter")
(load! "editor/long-lines")
(load! "editor/large-files")
(load! "editor/package-lint")
(load! "editor/newline")
