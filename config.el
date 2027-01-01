;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; ====== VARIABLES ======

;; Place your private configuration here! Remember, you do not need to run 'doom
;; sync' after modifying this file!


;; Some functionality uses this to identify you, e.g. GPG configuration, email
;; clients, file templates and snippets. It is optional.
(setq user-full-name "Yorgos S."
      user-mail-address "smyrgeorge@gmail.com")

;; Doom exposes five (optional) variables for controlling fonts in Doom:
;;
;; - `doom-font' -- the primary font to use
;; - `doom-variable-pitch-font' -- a non-monospace font (where applicable)
;; - `doom-big-font' -- used for `doom-big-font-mode'; use this for
;;   presentations or streaming.
;; - `doom-symbol-font' -- for symbols
;; - `doom-serif-font' -- for the `fixed-pitch-serif' face
;;
;; See 'C-h v doom-font' for documentation and more examples of what they
;; accept. For example:
;;
;;(setq doom-font (font-spec :family "Fira Code" :size 12 :weight 'semi-light)
;;      doom-variable-pitch-font (font-spec :family "Fira Sans" :size 13))
;;
;; JetBrains Mono (brew install --cask font-jetbrains-mono; Linux: the
;; fonts-jetbrains-mono package, or jetbrains.com/mono): has ligatures. 13
;; pixels on macOS (its pixels are points); on Linux 10 points, which follow
;; the screen's DPI (a HiDPI screen's text the same size as a plain one's).
(setq doom-font (font-spec :family "JetBrains Mono"
                           :size (if (eq system-type 'darwin) 13 10.0)))
;; Its Greek and Cyrillic drawn in it too, not in a fallback font
;; (config/emacs.el, FONTS).

;;
;; If you or Emacs can't find your font, use 'M-x describe-font' to look them
;; up, `M-x eval-region' to execute elisp code, and 'M-x doom/reload-font' to
;; refresh your font settings. If Emacs still can't find your font, it likely
;; wasn't installed correctly. Font issues are rarely Doom issues!

;; There are two ways to load a theme. Both assume the theme is installed and
;; available. You can either set `doom-theme' or manually load a theme with the
;; `load-theme' function. This is the default:
(setq doom-theme 'doom-one)

;; This determines the style of line numbers in effect. If set to `nil', line
;; numbers are disabled. For relative line numbers, set this to `relative'.
(setq display-line-numbers-type t)

;; If you use `org' and don't want your org files in the default location below,
;; change `org-directory'. It must be set before org loads!
(setq org-directory "~/dev/org/")

;; Whenever you reconfigure a package, make sure to wrap your config in an
;; `after!' block, otherwise Doom's defaults may override your settings. E.g.
;;
;;   (after! PACKAGE
;;     (setq x y))
;;
;; The exceptions to this rule:
;;
;;   - Setting file/directory variables (like `org-directory')
;;   - Setting variables which explicitly tell you to set them before their
;;     package is loaded (see 'C-h v VARIABLE' to look up their documentation).
;;   - Setting doom variables (which start with 'doom-' or '+').
;;
;; Here are some additional functions/macros that will help you configure Doom.
;;
;; - `load!' for loading external *.el files relative to this one
;; - `use-package!' for configuring packages
;; - `after!' for running code after a package has loaded
;; - `add-load-path!' for adding directories to the `load-path', relative to
;;   this file. Emacs searches the `load-path' when you load packages with
;;   `require' or `use-package'.
;; - `map!' for binding new keys
;;
;; To get information about any of these functions/macros, move the cursor over
;; the highlighted symbol at press 'K' (non-evil users must press 'C-c c k').
;; This will open documentation for it, including demos of how they are used.
;; Alternatively, use `C-h o' to look up a symbol (functions, variables, faces,
;; etc).
;;
;; You can also try 'gd' (or 'C-c c d') to jump to their definition and see how
;; they are implemented.

;; CUSTOM CONFIG ;;
(setq default-directory "~")

;; Projects: where Projectile looks for them (SPC p D discovers them there;
;; config/projectile.el sets none).
(setq projectile-project-search-path '("~/dev"))

;; Maximum line length: where the right margin's line is drawn and where gq /
;; M-q wrap text (config/editor.el). A project's .editorconfig overrides it with
;; max_line_length. `setq-default', not `setq': each buffer has its own.
(setq-default fill-column 120)

;; Tiling strategy: where SPC w SPC opens a new pane, like a tiling window
;; manager (config/tiling.el). `tall': a main pane on the left, the others
;; stacked on the right; `tall-right': the main pane on the right, the others
;; on the left; `wide': the main pane on top, the others in a row below;
;; `fullscreen': the current pane alone, the others hidden; `bsp': each new
;; pane halves the current one (binary space partitioning).
(setq +my/tiling-strategy 'tall)

;; The applications tiling opens in a new pane (config/tiling.el): all of them,
;; or a list of: agent-shell (your agent's sessions), terminal, drawings,
;; agent-ui (Agent UI's canvas), html (a page in WebKit), database (a
;; database's session), telegram (its chat list, its chats), email (mail:
;; SPC o e), calendar (SPC o k). One left out opens as it would without
;; tiling. Magit opens in the window you're in. For now, mail as Doom has it:
;; its *notmuch* workspace. The calendar left out: a tab in the window you're
;; in, as Beads' issues are (SPC o i).
(setq +my/tiling-apps '(agent-shell terminal drawings agent-ui html database telegram))

;; Your agent: Claude Code. SPC o c starts it, as new shells (the Option+Enter
;; actions') do, without asking which: another of agent-shell's (codex, gemini,
;; opencode...: M-x agent-shell lists them) here, or nil to be asked each time.
;; Claude Code logs in with the claude CLI's login (agent-shell's default: run
;; `claude' once in a terminal to log in).
(setq agent-shell-preferred-agent-config 'claude-code)

;; The other agents you use beside it, a list ('(codex gemini-cli)), on one
;; line: SPC o C starts one, scripts/tools.sh installs their adapters too.
;; Yours: in .local/init.el.
(setq +my/more-agents nil)

;; What SPC o c carries into a new session's prompt (agent-shell's context):
;; only what you chose, the buffer's comments (SPC o n n; it asks first), or
;; else dired's marked files, the image you're on, the selection. Add `error'
;; and `line' for the error at point, or else the line you're on (in
;; agent-shell's default: every new prompt started with that line).
(setq agent-shell-context-sources '(annotations files region))

;; PDFs: dark pages (inverted to dark greys, the colours' hues kept) in the
;; first PDF opened; SPC m d turns them light (config/pdf.el).
(setq +my/pdf-dark-pages t)

;; Database connections every project has (config/database.el), after its own
;; (its .databases.eld): plists as that file's, no password (they're in the
;; keyring: M-x +my/database-new-connection). None for now; e.g.
;;   '((:name "scratch" :backend sqlite :file "~/scratch.sqlite"))
(setq +my/database-connections nil)

;; The agent workspace's agents talk to each other (config/agent-workspace.el's
;; default, `agent-workspace-agents-talk': messages, issues handed on from role
;; to role), but no event from outside reaches them, for now (cmd/agent-workspace
;; send from the shell or a script). t turns it on.
(setq agent-workspace-outside-events nil)

;; Mail synced every 5 minutes while it's open (config/email.el): its panel, a
;; list or a thread; none once it's closed. nil: only when you sync (SPC m u).
(setq +my/email-sync-every 5)

;; ====== NEOMACS ======

;; Neomacs (github.com/eval-exec/neomacs), an editor compatible with Emacs, its
;; text drawn on the GPU, loads this config too; `emacs-version' is the same in
;; both. What a feature does otherwise in it is in a part of its own,
;; config/NAME/neomacs.el, loaded by config/NAME.el in neomacs only
;; (docs/neomacs.md).
(defconst +my/neomacs-p (boundp 'neomacs-compositor-scrolling)
  "Non-nil in neomacs, nil in Emacs: whether a variable of neomacs's own, set
before any config loads, is there.")

;; ====== YOUR OWN ======

;; Your own settings, kept out of git, in .local/ (docs/local.md): its init.el
;; loads here, its values over those above, before any feature reads them; its
;; config.el last, after every feature. A file missing is skipped. Emacs makes
;; .local/ from templates/local/ when it isn't there (templates/NAME/ copied to
;; .NAME/), and copies nothing when it is: a file you deleted stays deleted.
(defvar +my/local-root doom-user-dir
  "The folder .local/ is made and read in: this config's (the tests', a
temporary one).")

(dolist (name '("local"))
  (let ((template (expand-file-name (concat "templates/" name "/") doom-user-dir))
        (copy (expand-file-name (concat "." name "/") +my/local-root)))
    (when (and (file-directory-p template) (not (file-exists-p copy)))
      (copy-directory template copy nil t t))))

;; Whole features you turn off, in .local/init.el: (setq +my/features-off
;; '(email telegram)), config/NAME's NAMEs. Those CODE loads with
;; `+my/feature!' can be off, the others doing without them; the rest can't,
;; the others need them: loaded all the same, a warning says so.
(defvar +my/features-off nil
  "The features you turned off (.local/init.el, docs/local.md): config/NAME's
NAMEs, not loaded. Only those config.el loads with `+my/feature!' can be.")

(load (expand-file-name ".local/init.el" +my/local-root) t t t)

;; ====== CODE ======

;; Each feature, config/NAME. One loaded with `+my/feature!' (config/emacs/
;; features.el) can be off: left out when named in `+my/features-off' (YOUR
;; OWN above). One loaded with `load!' can't: the others need it.

;; EMACS (what differs between macOS and Linux: keys, other apps, which the
;; files below use; the frame maximized, new windows get focus; child frames
;; laid over a window: the notices, the error stripe, WebKit's cover; Emacs in
;; a terminal; other languages' letters in the main font; garbage collection;
;; profiling: SPC h T starts the profiler, again writes a profile for an
;; agent, who reads skills/emacs-profiling first; this config's functions
;; byte-compiled when Emacs is idle; Emacs's libraries loaded when first used,
;; not at startup)
(load! "config/emacs")

;; TILING (SPC w SPC: a new pane where the tiling strategy puts it; tiling first:
;; applications in new panes, files as tabs; without it, as they open alone)
(load! "config/tiling")

;; BANNERS (notices at the top of a window, with actions)
(load! "config/banner")

;; ERROR STRIPE (marks for git changes and errors at the right edge)
(load! "config/stripe")

;; TREEMACS (project view)
(load! "config/treemacs")

;; GIT (Magit: the commit graph, git-delta diffs, TODOs in the status buffer;
;; SPC g d: the current file's diff in a pane)
(load! "config/git")

;; MERGE (conflicts resolved in three panes: e on a conflicted file in Magit)
(load! "config/merge")

;; COMMIT (the changed files in the sidebar's place, a message box under them, a
;; file opened from there with its changes drawn over it; loaded when first used)
(load! "config/commit")

;; EXAMPLES (M-x +my/example: a feature shown on files of its own, e.g. a merge in conflict)
(load! "config/examples")

;; EDITOR (editing, smooth scrolling, tabs, Option+Enter, Cmd+B, the sticky header,
;; spelling, tree-sitter grammars, long lines, Evil, the mode line)
(load! "config/editor")

;; LSP (semantic highlighting; each language's server and settings in
;; config/lsp/LANGUAGE.el; lsp-ui's usages/definitions peek: calmer, with
;; functions and line numbers)
(load! "config/lsp")

;; AGENT-SHELL (your coding agent via ACP; SPC o c)
(load! "config/agent-shell")

;; AGENT UI (what the agent shows beyond its replies: progress, tables, charts)
(load! "config/agent-ui")

;; VOICE INPUT (speak, the text where the cursor was; whisper.cpp on this
;; machine, built by scripts/whisper.sh, through whisper.el; loaded when
;; first used)
(+my/feature! voice)

;; DATABASE (PostgreSQL, MySQL and SQLite through usql: a session per
;; connection, SPC o q; C-c C-c's rows in a grid beside the .sql file; a
;; project's connections in its .databases.eld; cmd/database for the agent:
;; after agent-shell, whose context it adds to)
(+my/feature! database)

;; AGENT WORKSPACE (a crew of coding agents on one project, each in its own
;; worktree, with a name, a role and a state)
(+my/feature! agent-workspace)

;; AGENT WORKSPACE REMOTE (remote machines for a crew's jobs; being built:
;; nothing until its package is in ~/dev)
(+my/feature! agent-workspace-remote)

;; AGENT WORKFLOW (the work on an issue described as GitHub Actions does: jobs
;; and their steps, some an LLM in agent-shell; being built)
(+my/feature! agent-workflow)

;; AGENT PANEL (an agent-shell session's running subagents and background
;; shells: a strip under its input, a panel of live views beside it, C-c C-j
;; or SPC m p)
(+my/feature! agent-panel)

;; PRESENCE (here, away or quiet: away by itself when Emacs is idle and not in
;; front, or the screen locks; SPC t a; what needs you goes elsewhere while
;; you're away; the Mac kept awake while your agents work)
(+my/feature! presence)

;; TELEGRAM (telega.el: Telegram in Emacs; its server, TDLib prebuilt, installed
;; by scripts/telega.sh; M-x +my/telegram-doctor says what's missing)
(+my/feature! telegram)

;; EMAIL (Doom's notmuch, your Google accounts synced by lieer: SPC o e;
;; M-x +my/email-add-account; nothing about them in this repo)
(+my/feature! email)

;; CALENDAR (Doom's calendar: Org's agenda in calfw's grid, SPC o k)
(+my/feature! calendar)

;; NOTIFICATIONS (on the desktop while Emacs isn't in front: Claude Code
;; finished, or needs your permission; SPC t n)
(+my/feature! notify)

;; WEBKIT (web pages inside Emacs: what the PDF viewer, the Markdown preview and
;; drawings share)
(load! "config/webkit")

;; MARKDOWN
(load! "config/markdown")

;; MERMAID (.mmd files in mermaid-mode, its commands on SPC m; diagrams in the
;; theme's colours)
(load! "config/mermaid")

;; HTML (a notice: open this file in the browser)
(load! "config/html")

;; PDF (PDFs in WebKit, drawn by PDF.js, inside the file's tab)
(load! "config/pdf")

;; IMAGES (Emacs's image viewer, with a toolbar: zoom, rotate, crop, copy, diff)
(load! "config/image")

;; DRAWINGS (*.excalidraw.svg, *.excalidraw: Excalidraw in WebKit, in the file's tab)
(load! "config/excalidraw")

;; PROJECTILE (no file cache, a project opening on its README, each workspace
;; its project; where projects are: `projectile-project-search-path' above)
(load! "config/projectile")

;; ISSUES (Beads, the project's issues in .beads/: SPC o i / SPC o I)
(load! "config/beads")

;; SEARCH EVERYWHERE (classes, files, symbols, actions in one list)
(load! "config/search")

;; A name in `+my/features-off' that can't be off, or that's no feature:
;; warned of, the features that can be off said.
(+my/features-check)

;; ====== YOUR OWN, LAST ======

;; .local/config.el (YOUR OWN above): your own code, after every feature.
(load (expand-file-name ".local/config.el" +my/local-root) t t t)
