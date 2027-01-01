;;; $DOOMDIR/config/agent-shell.el -*- lexical-binding: t; -*-
;; A coding agent inside Emacs (agent-shell, via ACP): yours chosen in
;; config.el (`agent-shell-preferred-agent-config'). Loaded from config.el;
;; its code is in config/agent-shell/.

;; ====== VARIABLES ======

;; INSIDE EMACS
;; Every session is told where it runs and what that allows, whatever its
;; agent: appended to its system prompt (its own stays) where it takes one
;; from Emacs, else before its first message (config/agent-shell/context.el).
;; What agent-shell shows (its Markdown: tables, highlighted code;
;; file references as links that open the file at that line; local images
;; inline, saved next to agent-shell's transcripts so they keep showing),
;; reports as Markdown with only their diagrams as images, and the editor
;; itself: the agent can ask Emacs (`emacsclient', the server runs) what you're
;; looking at, carefully. A line on the theme's colours is added when the
;; session starts, so the images it draws suit it.
(define-obsolete-variable-alias '+my/agent-shell-claude-context '+my/agent-shell-context "2026-11-24")
(defvar +my/agent-shell-context
  "You are running inside Emacs, in an agent-shell buffer (the agent-shell \
package, through ACP), not in a terminal. The \
user reads your replies in Emacs and works on the same files there.

Formatting: agent-shell renders Markdown: headings, bold, italic, \
strikethrough, inline code, links, task lists, horizontal rules, tables \
(aligned columns with borders, wrapped to the window's width, so keep them \
to a few columns) and fenced code blocks, highlighted by the Emacs mode of \
their language, so always name it. HTML and LaTeX math show as plain \
text: don't use them.

File references: path:line (also path:line-line or path:line:col), relative \
or absolute, bare or in backticks, become links that open the file at that line. \
A file's path alone on its own line (absolute or ~/, with no backticks, bullets \
or punctuation) becomes a link too, and a PDF's or another document's shows a \
preview of its first page: put the paths of files worth opening (PDFs, \
documents, files you changed) that way.

Images: a Markdown image link to a local file (![chart](/abs/path/chart.png)), \
or an image's absolute path alone on a line, shows inline, up to the window's \
width ({width=50%} right after the link caps it at half). PNG, JPEG, WebP and \
SVG; remote URLs aren't fetched: download an image first. Save the images you \
make under .agent-shell/images/ in your working directory (kept out of git), so \
they still show when a transcript is read later. SVG written directly needs no \
tools; check that others (Graphviz, matplotlib) are installed before relying \
on them.

Reports: write the report itself as Markdown in your reply, not as an HTML \
page or one big image; each diagram, chart or graph its own image, linked where \
it belongs (diagram code too, unless it's drawn in replies).

The editor: the user's Emacs (Doom Emacs, configured in ~/.config/doom) \
runs a server, so emacsclient reaches it from your shell. emacsclient --eval \
can tell you what the user is looking at (the buffers in their windows, the \
file and line at point, the active region, flycheck or LSP diagnostics), and \
can open a file at a line in another window when they ask to see something. \
Your Lisp runs inside the editor the user is typing in, and Emacs is \
single-threaded: keep each eval quick and bounded, never call anything that \
waits for input, and change windows, buffers or settings only when asked. \
Emacs reloads a file you edit when its buffer is next shown, unless the \
buffer has unsaved changes: before editing a file the user has open, check \
that its buffer isn't modified."
  "What every session is told (see above), the theme's line after it
\(`+my/agent-shell-theme-context'): config/agent-shell/context.el.")

;; DRAWINGS FOR THE AGENT
;; In an agent-shell buffer, C-c C-d (SPC m d) opens a new drawing on its left
;; (in the window there, which shows its own buffer again once the drawing
;; closes; without one, in a new window), in Excalidraw (config/excalidraw.el),
;; saved in the project's .agent-shell/drawings/ (agent-shell's folder, next to
;; its screenshots, out of git). Like agent-shell's artist mode (M-x
;; agent-shell-artist-insert-text-drawing: text art), with Excalidraw. In it:
;;   C-c C-c    insert it into that shell's prompt: saved, exported as a PNG
;;              beside its file (what agents read: not SVG), shown as
;;              agent-shell shows a screenshot; the drawing closes
;;   C-c C-k    discard it: closed, its files deleted
;;   M-p / M-n  an earlier drawing of the folder instead of this one (newest
;;              first, blank ones left out; M-n back past the newest: this
;;              one again), to change and insert again
;; A notice at its top says so, with buttons. Closed otherwise (its tab,
;; SPC b k) with nothing drawn, it leaves no file. It needs what drawings
;; need: a GUI Emacs with xwidgets, and Excalidraw.
(defvar +my/agent-shell-drawings-subdir "drawings"
  "Where drawings for the agent go, in the project's .agent-shell/ folder.")

(defvar +my/agent-shell-excalidraw-mode-map (make-sparse-keymap)
  "Keys of a drawing for the agent (see DRAWINGS FOR THE AGENT above).")

;; ISSUES FOR THE AGENT
;; In a project tracking its issues with Beads (config/beads.el: a .beads/
;; folder, SPC o i), the agent works with them through bd, its command line:
;; - a session started there is told so (`+my/agent-shell-beads-context'),
;;   with Beads' own guide for agents (`bd prime': finding work, claiming,
;;   creating, closing issues, dependencies), with what it's told; the guide
;;   left out for Claude Code where the project's Claude Code settings give
;;   it already (a SessionStart hook running bd prime, as this config's has);
;;   a crew's agent has a guide of its own (scripts/beads-prime.sh);
;; - each bd command the agent runs refreshes the issue lists and issues open in
;;   Emacs for that project, so its changes show as it makes them;
;; - C-c C-i (SPC m i) in agent-shell picks one of the project's open issues
;;   (ready ones first) and puts it in the prompt, as its id and title;
;;   C-c C-a (SPC m a) on an issue, in the list or its own buffer, puts it in
;;   the prompt of the project's session.
;; TELEGRAM FOR THE AGENT
;; C-c C-t (SPC m a) on a message in a Telegram chat (config/telegram.el), or
;; with messages marked there, puts them in the prompt of the project's
;; session, else the one used last, not sent: who, where, when, its link
;; (a group's or channel's), its text quoted, its file's path once it's
;; downloaded, the message it replies to. (C-c C-a there is telega's: attach.)

(defvar +my/agent-shell-beads-context
  "This project tracks its issues with Beads: the bd command line, its \
.beads/ folder. Use bd for the project's tasks. The user \
sees the same issues in Emacs (SPC o i): the issue lists and issues they \
have open there refresh after each bd command you run, so they follow your \
changes. They may hand you an issue as \"Beads issue ID: title\": read it \
with bd show ID. Add --json when you read bd's output. Never run bd edit: it \
opens an editor and waits."
  "Told to a session in a project tracking its issues with Beads (see ISSUES
FOR THE AGENT above), before `bd prime''s guide.")

(defvar +my/agent-shell-beads-prime t
  "Non-nil: Beads' guide for agents (`bd prime') follows
`+my/agent-shell-beads-context' in what a session is told, unless it's Claude
Code's and the project's Claude Code settings run it as a session starts.")

;; DIAGRAMS IN REPLIES
;; ```mermaid blocks in an agent's replies are drawn as diagrams, in the theme's
;; colours (config/mermaid.el: mmdc, in the background), once a block is
;; closed; meanwhile, or for an error (its message under it) or without mmdc,
;; its source. Copying as Markdown, and the transcript, keep the block's
;; source. A theme switch draws them again; they resize with the window, as
;; images do, no taller than it; RET or a click opens one at full size, as an
;; image. Sessions are told so (below), where config/mermaid.el is loaded.
(defvar +my/agent-shell-mermaid-context
  "Diagrams: fenced mermaid blocks (```mermaid) are drawn as diagrams in \
your replies, in the user's theme's colours: use them for flowcharts, \
sequence, state, class and ER diagrams, Gantt charts, mind maps and the \
like, in reports too, instead of rendering diagram code to an image. Mermaid \
11's syntax; keep labels short. A diagram is shrunk to the width of the \
user's pane, often narrow: prefer top-down layouts (flowchart TD) to wide \
left-to-right ones."
  "Told to every session where diagrams are drawn (see
DIAGRAMS IN REPLIES above).")

;; NYAN CAT
;; A session's mode line shows Nyan Cat, animated, for where you are in the
;; conversation (config/agent-shell/nyan.el); other buffers' don't.
(defvar +my/agent-shell-nyan-bar-length 16
  "Nyan Cat's width in a session's mode line, in 8-pixel units (3 for the cat
alone): half of nyan's own (`nyan-bar-length', 32).")

;; BUSY INDICATORS
;; While its agent works, a session shows agent-shell's own spinners, in its
;; header line and before its prompt, moving
;; `+my/agent-shell-busy-frames-per-second' frames a second, not agent-shell's
;; 10 (config/agent-shell/busy.el): each frame redraws the session's window
;; where it shows, so 10 a second kept Emacs redrawing all through a turn.
(defvar +my/agent-shell-busy-frames-per-second 5
  "How many frames a second a working session's busy indicators (agent-shell's
spinners, in its header line and before its prompt) move, a positive number:
agent-shell's own is 10. See BUSY INDICATORS above.")

;; THIS CONFIG'S SKILLS
;; A session's / menu has this config's skills (skills/NAME/SKILL.md) after
;; the agent's commands, each as /doom-NAME (config/agent-shell/skills.el).
;; Read once, not on each / completion: again when a folder is added to
;; skills/ or .agent-skills/, after a sync, and with M-x
;; +my/agent-shell-skills-refresh.
(defvar +my/agent-shell-skills-directory (expand-file-name "skills/" doom-user-dir)
  "Where this config's skills are: a folder each, its SKILL.md in it.")

(defvar +my/agent-shell-skills-prefix "doom-"
  "What this config's skills start with in a session's / menu:
/doom-brainstorming for skills/brainstorming. nil or \"\": their names alone.
Letters, digits, _ and - only: agent-shell completes no other after a /.")

;; SKILLS FROM OTHER REPOSITORIES
;; Other people's skill repositories, each a folder of .agent-skills/ (kept
;; out of git but for its manifest, .agent-skills/skills.eld), join the /
;; menu after this config's: a folder's skills (every SKILL.md under its
;; skills/, at any depth) as /FOLDER-NAME, or its manifest's :prefix and
;; NAME (/matt-tdd). Your own .local/skills.eld adds repositories, or
;; replaces the committed entry of its name. M-x
;; +my/agent-shell-skills-sync (or cmd/skills sync, from a shell) clones
;; the manifests' missing repositories and pulls the others, fast-forward
;; only, in the background, then shows each one's new commits
;; (config/agent-shell/skills-sync.el).
(defvar +my/agent-shell-skill-repositories-directory (expand-file-name ".agent-skills/" doom-user-dir)
  "Where other people's skill repositories are: a folder each, and the
manifest, skills.eld (see SKILLS FROM OTHER REPOSITORIES above). In the
main checkout: agents' worktrees have no .agent-skills/ but its manifest.")

(defvar +my/agent-shell-skill-repositories-local-manifest
  (expand-file-name ".local/skills.eld" +my/local-root)
  "Your own manifest of skill repositories, read after
.agent-skills/skills.eld, in its format: an entry with a name the committed
one has replaces that whole entry, one with a new name adds a repository.
Missing: skipped; nil: none. See SKILLS FROM OTHER REPOSITORIES above.")

;; EVIL KEYS
;; With Evil, RET sends the prompt in normal state too (it only moved down a
;; line there), and in insert state as before, S-RET a newline. Or, with
;; `+my/agent-shell-insert-ret-newline' set in config.el, RET in insert state
;; is a newline, the prompt sent from normal state (agent-shell's README,
;; evil-collection's REPLs). In a diff the agent shows (*agent-shell-diff*), the
;; keys its header line names work in normal state, where it opens: n / p the
;; next / previous hunk, y accept, RET open the file (C-c C-c reject and q
;; quit already did). evil-collection's own keys stay: in normal state, while
;; the agent waits for a permission, y allows it, n rejects it (and interrupts
;; it), ! always allows, v views its diff.
(defvar +my/agent-shell-insert-ret-newline nil
  "With Evil, RET in insert state in agent-shell: nil sends the prompt (S-RET
a newline), non-nil inserts a newline (RET in normal state sends). See EVIL
KEYS above.")

(defvar +my/more-agents nil
  "The agents you use beside yours (`agent-shell-preferred-agent-config'), by
agent-shell's identifiers: SPC o C starts one, scripts/tools.sh installs
their adapters. Set in config.el, or in .local/init.el.")

;; ====== KEY BINDINGS ======

;; YOUR AGENT HERE (config/agent-shell/here.el): SPC o c starts a session with
;; your agent (`agent-shell-preferred-agent-config', chosen in config.el;
;; none: agent-shell asks which), agent-shell asking which session (a new
;; one, one to resume), shown in the window you're in, what it showed kept as
;; a tab. SPC o C: the same with another agent you use (`+my/more-agents'),
;; asking which when there are several.
(map! :leader
      :desc "Agent (agent-shell)" "o c" #'+my/agent-shell-here
      :desc "Another agent (agent-shell)" "o C" #'+my/agent-shell-more-here)

;; COMMENTS FOR THE AGENT: agent-shell's annotations, comments on lines of a
;; file, a diff (Magit's too) or any other buffer, shown under them. SPC o c
;; offers to put them in the new session's prompt (`annotations' in
;; `agent-shell-context-sources', config.el), SPC o n s submits them to the
;; project's session, or, with agents of its crew live, to who you pick
;; (config/agent-shell/comments.el); sent, they're gone from the buffer.
(map! :leader
      (:prefix ("o n" . "comments for the agent")
       :desc "Comment / edit the comment" "n" #'agent-shell-annotate
       :desc "Send them all"              "s" #'+my/agent-shell-comments-send
       :desc "Delete the one here"        "d" #'agent-shell-annotation-delete
       :desc "Delete them all"            "D" #'agent-shell-annotation-clear-all
       :desc "Next comment"               "]" #'agent-shell-annotation-next
       :desc "Previous comment"           "[" #'agent-shell-annotation-previous))

;; DRAWINGS FOR THE AGENT (see above): C-c C-d next to agent-shell's own C-c keys.
(map! :after agent-shell
      :map agent-shell-mode-map
      "C-c C-d" #'+my/agent-shell-excalidraw
      :localleader
      :desc "Draw for the agent" "d" #'+my/agent-shell-excalidraw)

;; ISSUES FOR THE AGENT (see above): an issue into the prompt, from agent-shell
;; or from Beads' list and issues.
(map! :after agent-shell
      :map agent-shell-mode-map
      "C-c C-i" #'+my/agent-shell-beads-insert
      :localleader
      :desc "Issue for the agent" "i" #'+my/agent-shell-beads-insert)

(map! :after beads-list
      :map beads-list-mode-map
      "C-c C-a" #'+my/agent-shell-beads-send
      :localleader
      :desc "To the agent" "a" #'+my/agent-shell-beads-send)

(map! :after beads-detail
      :map (beads-detail-mode-map beads-detail-vui-mode-map)
      "C-c C-a" #'+my/agent-shell-beads-send
      :localleader
      :desc "To the agent" "a" #'+my/agent-shell-beads-send)

;; TELEGRAM FOR THE AGENT (see above): a message into the prompt. Not with
;; Telegram turned off (`+my/features-off', config.el).
(when (+my/feature-p 'telegram)
  (map! :after telega-chat
        :map telega-chat-mode-map
        "C-c C-t" #'+my/agent-shell-telegram-send
        :localleader
        :desc "To the agent" "a" #'+my/agent-shell-telegram-send))

(map! :map +my/agent-shell-excalidraw-mode-map
      "C-c C-c" #'+my/agent-shell-excalidraw-insert
      "C-c C-k" #'+my/agent-shell-excalidraw-discard
      "M-p"     #'+my/agent-shell-excalidraw-previous
      "M-n"     #'+my/agent-shell-excalidraw-next)

;; EVIL KEYS (see above).
(map! :after agent-shell
      :map agent-shell-mode-map
      :n "RET" #'agent-shell-submit
      (:when +my/agent-shell-insert-ret-newline
       :i "RET" #'newline))

(map! :after agent-shell-diff
      :map agent-shell-diff-mode-map
      :n "n"   #'diff-hunk-next
      :n "p"   #'diff-hunk-prev
      :n "y"   #'agent-shell-diff-accept-all
      :n "RET" #'agent-shell-diff-open-file)

;; ====== CODE ======

;; AGENT-SHELL (coding agents via ACP): which agent, and its login, are
;; chosen in config.el.
(use-package! agent-shell
  :commands (agent-shell)
  :config
  ;; AGENT BUFFERS: a session's buffer is named after its agent alone
  ;; (config/agent-shell/name.el): "Claude", a second one "Claude<2>" (in any
  ;; project: buffer names are Emacs's, not a project's), and so every agent
  ;; ("Codex", "Gemini"...), not agent-shell's "Claude @ doom: <its title>".
  ;; A session keeps its name: no title added, "Claude<2>" once "Claude" closes.
  (setq agent-shell-buffer-name-format #'+my/agent-shell-buffer-name
        ;; Images (screenshots, charts) as wide as the window (beside a
        ;; reply's indent: config/agent-shell/images.el): agent-shell shrinks
        ;; them to 40% of it. Smaller ones keep their own size.
        ;; One image only: {width=100%} after its link; the ones on screen:
        ;; M-x agent-shell-markdown-image-scale-increase / -decrease.
        agent-shell-markdown-image-max-width 1.0
        ;; How agent-shell shows paths (links, previews) is in what this
        ;; config tells every session (INSIDE EMACS above: also the agents
        ;; that take no system prompt), not agent-shell's built-in prompt
        ;; too, which would say it twice.
        agent-shell-builtin-system-prompt nil))

;; COMMENTS FOR THE AGENT (see above): agent-shell autoloads only the command
;; that adds one; the others' keys work before it too (there's no comment
;; yet, they say).
(use-package! agent-shell-annotation
  :commands (agent-shell-annotate
             agent-shell-annotation-submit-all
             agent-shell-annotation-delete
             agent-shell-annotation-clear-all
             agent-shell-annotation-next
             agent-shell-annotation-previous))

;; In config/agent-shell/, in this order: each part can use what the ones
;; before it define.
(load! "agent-shell/name")
(load! "agent-shell/context")
(load! "agent-shell/images")
(load! "agent-shell/excalidraw")
(load! "agent-shell/beads")
(load! "agent-shell/telegram")
(load! "agent-shell/presence")
(load! "agent-shell/mermaid")
(load! "agent-shell/prompt")
(load! "agent-shell/indent-guides")
(load! "agent-shell/nyan")
(load! "agent-shell/busy")
(load! "agent-shell/here")
(load! "agent-shell/comments")
(load! "agent-shell/permissions")
(load! "agent-shell/skills")
(load! "agent-shell/skills-sync")
(when +my/neomacs-p
  (load! "agent-shell/neomacs"))
