# doom

[![Tests](https://github.com/smyrgeorge/doom/actions/workflows/tests.yml/badge.svg)](https://github.com/smyrgeorge/doom/actions/workflows/tests.yml)

My Emacs configuration, built on [Doom Emacs](https://github.com/doomemacs/core) with Vim keys. It runs on **macOS**
and **Linux** with **Emacs 31**, as a GUI app or in a terminal (`emacs -nw`).

> [!NOTE]
> This project is still under development. Features change, and some are still being built (the agent workspace, the
> agent workflow).

On top of Doom it adds:

- your coding agent in a pane of its own, with what it shows you under its conversation;
- tiling panes, with tabs in each;
- a three-way merge for Git conflicts;
- PDFs, images, Excalidraw drawings and a live Markdown preview, inside Emacs;
- language servers for each language `init.el` enables.

Keys use `Cmd` on macOS and `Ctrl` on Linux, as each system's apps do.

## Why Emacs

Coding agents mostly come with an app or a terminal of their own. Here they work inside the editor, next to everything
else:

- **One place.** The agent's conversation, what it shows you, the project's issues, Git, the terminal, PDFs and
  previews share one window and one set of keys. There's nothing to switch to.
- **Everything is text.** A session, a canvas, a run's pane, an issue: each is a buffer you search, copy and move
  through like any file.
- **A dynamic environment.** Emacs is less an editor than a Lisp environment that happens to edit text: every part of
  it can be changed while it runs, and almost anything can be built in it. This config builds a window manager, a
  three-way merge, a canvas for your agent and a crew of agents, all in Lisp. The agent works the same way: a project
  dashboard is a Lisp file it can write and open at once, and a new kind of component it makes is loaded without a restart.
- **A harness.** Emacs runs and talks to anything: processes, scripts, servers, agents over ACP. And the agents reach
  back into it, through MCP tools and shell commands (`cmd/agent-ui`). So it can be the glue between your agents, your
  code, your workflows and your tools, and what's built for one generalizes to the others. Agent UI gives any agent a
  UI, Agent workflow runs agents as steps beside scripts and Lisp, and Agent workspace has several of them work
  together, each built from the same parts.
- **A server.** Emacs runs as a server, and `emacsclient` controls it from anywhere: a terminal, a script, an agent
  (that's how `cmd/agent-ui` reaches it), or another machine, over SSH or Emacs's TCP server. Your editor, its sessions
  and their agents keep running, and you reach them from where you are.
- **Any agent.** agent-shell speaks ACP, so Claude Code, Codex or Gemini run the same way, with the same views
  ([Your agents](#your-agents)).
- **Yours.** Free software: a config in Git, tested on every push, on macOS and Linux, in a GUI or a terminal.

## A tour

Every feature has an example on files of its own: `M-x +my/example-NAME` ([Examples](docs/examples.md)). `SPC` is the
leader key, and `SPC m` holds the current mode's keys.

### Your agents

`SPC o c` starts your agent, Claude Code here. If you use others too, list them in `.local/init.el`, on one line:

```elisp
(setq +my/more-agents '(codex))   ; or '(codex gemini-cli)...
```

`SPC o C` then starts Codex. With several in the list, it asks which. `scripts/tools.sh` installs the adapter of each
agent in the list, so run it again after you change the list, and log in to each agent once
([more](docs/agent-shell.md#other-agents-beside-yours)).

| Key | Action |
|---|---|
| `SPC o c` | Start your agent in the current window |
| `SPC o C` | Start another agent you use |

![The list in .local/init.el; SPC o C starts Codex; with Gemini added, it asks which](examples/more-agents.gif)

### Agent UI

> [!NOTE]
> Agent UI has moved to a repository of its own: [smyrgeorge/agent-ui](https://github.com/smyrgeorge/agent-ui), an
> Emacs package that works without this config (its code, tests and docs are there now). This config installs it
> (`packages.el`) and adds its own layer on top: Vim's keys, Doom's mode line, bugs filed in its Beads issues
> (`config/agent-ui.el`).

Your agent shows its work under its conversation: a checklist of its steps, test results filling in, a build's
progress, charts. Each view is updated in place as the agent works, whichever agent it is. It's built on top of
[agent-shell](https://github.com/xenodium/agent-shell), which runs the agent in Emacs ([more](docs/agent-ui.md)).

| Key | Action |
|---|---|
| `SPC o c` | Start your agent in the current window |
| `SPC m u` | Hide or show Agent UI under the session |
| `C-c C-q` | Go to the question the agent is waiting on |
| `q` (in a view) | Close the view |
| `M-x +my/example-agent-ui` | Try it: an offline agent releasing a project |

![Agent UI: an agent's views under its conversation](examples/agent-ui.png)

### Agent workflow

> [!NOTE]
> Agent workflow has moved to a repository of its own: [smyrgeorge/agent-workflow](https://github.com/smyrgeorge/agent-workflow),
> an Emacs package built on Agent UI and agent-shell (its code, tests and docs are there now). This config installs it
> (`packages.el`) and adds its own layer on top: Beads as its issue tracker, what a session is told, the issue picker's
> look, the crew's check, its own workflows (`config/agent-workflow.el`).

A workflow describes the work on an issue the way GitHub Actions does: jobs, the order they run in, and their steps. A
step is a script, Lisp, or an agent with its own instructions. Each run works in its own worktree, and its pane follows
it live. Its agents are [agent-shell](https://github.com/xenodium/agent-shell) sessions
([more](docs/agent-workflow.md)).

| Key | Action |
|---|---|
| `M-x agent-workflow-run-ticket` | Run a workflow on one or more issues |
| `M-x agent-workflow-list` | The project's runs (`RET` opens one) |
| `cmd/agent-workflow run ISSUE` | Start a run from the shell |
| `TAB` / `RET` (in a run's pane) | Fold a section / open the file, commit or session at point |
| `M-x +my/example-agent-workflow` | Try it: a run's pane, offline |

![A run's pane: how it stands, its flow and jobs; beside it, what its jobs run now and its Log](examples/agent-workflow.png)

### Agent workspace

> [!NOTE]
> Agent workspace has moved to a repository of its own: [smyrgeorge/agent-workspace](https://github.com/smyrgeorge/agent-workspace),
> an Emacs package built on Agent UI and agent-shell (its code, tests and docs are there now). This config installs it
> (`packages.el`) and adds its own layer on top: Doom's leader keys and Vim's, what a session is told, another agent's
> permissions, Beads' issue view, its notifications (`config/agent-workspace.el`).

Several agents work on one project at once, as a crew. Each has a name, a role and a colour, and works in its own git
worktree. The crew's app shows the project's issues, the stage where the agents work, and the Activity panel where
they talk. Each agent is an [agent-shell](https://github.com/xenodium/agent-shell) session
([more](docs/agent-workspace.md)).

| Key | Action |
|---|---|
| `SPC o w` | Open the project's crew |
| `c` (in the crew's app) | Add an agent, or a whole crew |
| `t` (on an issue) | Give the issue to an agent |
| `#` | Talk to an agent in the Activity panel |
| `?` | The keys of where you are |
| `M-x +my/example-agent-workspace` | Try it: three offline agents |

![The crew's app: the issues and the minimap, the stage, the Activity panel](examples/agent-workspace.png)

### Project dashboards

A dashboard kept in the project's repository, `.agent-ui/dashboards/NAME.el`: what it shows and the Lisp that fills it, in
one file. Slow queries load on their own without freezing Emacs. Your agent can write, check and open them too
([more](docs/agent-ui.md#project-dashboards)).

| Key | Action |
|---|---|
| `SPC o u` | Open one of the project's dashboards, in the current window |
| `gR` | Read its file again and run it anew |
| `S` (on a canvas) | Save the component at point as a dashboard |
| `q` | Close it |
| `M-x +my/example-dashboard` | Try it: the CPU, every second |

![A project dashboard: this Mac's CPU, every second](examples/dashboard.png)

### Databases

PostgreSQL, MySQL and SQLite in Emacs, through [usql](https://github.com/xo/usql). A project lists its connections in
`.databases.eld`, passwords in the system's keyring. An explorer shows the schemas, tables, functions and triggers, opens a table's
rows a page at a time and draws an ER diagram; `.sql` files run their statements into a results grid, beside a session. Your agent reads the databases
too, read only, its schema cached ([more](docs/database.md)).

| Key | Action |
|---|---|
| `SPC o Q` | The explorer: schemas, tables, a table's columns; `RET` a table's rows, `E` an ER diagram |
| `SPC o q` | A usql session on one of the project's connections |
| `C-c C-c` (in a `.sql` file) | Run the statement at point: its rows in the grid |
| `SPC m e` (in a grid) | Export its rows: CSV, JSON or INSERT statements |
| `M-x +my/example-database-explorer` | Try the explorer on a shop's database |
| `M-x +my/example-database` | Try a `.sql` file, its session and the grid |

![The explorer on the right, orders opened to its columns; orders' paid rows on the left, the latest first](examples/database-explorer.png)

![A query's rows in the results grid at the bottom of its file's pane, a usql session beside them](examples/database.png)

### Mail

Your Google accounts' mail in Emacs: [notmuch](https://notmuchmail.org) indexes it, and
[lieer](https://github.com/gauteh/lieer) keeps each account in step with Gmail, labels both ways. A panel holds every
account's searches and its sync; threads show each message on a card, HTML first, a reply's quoted original folded.
Your agent reads it too, and drafts replies it sends only once you approve them ([more](docs/email.md)).

| Key | Action |
|---|---|
| `SPC o e` | Mail: its panel, every account's inbox |
| `SPC m u` | Sync every account (by itself every 5 minutes while mail's open) |
| `RET` or a click (on a subject) | Open its thread |
| `SPC m q` | Quit mail |
| `M-x +my/example-email` | Try it on a made-up mailbox |

![Mail's panel on the left, every account's searches and their counts; every account's inbox beside it](examples/email.png)

![A thread: three messages on their cards, the first's HTML, each reply's original folded behind See more from NAME, an attachment](examples/email-thread.png)

### Tiling window management

Applications (your agent, the terminal, drawings) open in a new pane: the main one on the left, the others
stacked on the right. Files open as tabs in the current pane, and a pane closes with its last tab
([more](docs/editor.md#tiling)).

| Key | Action |
|---|---|
| `SPC w SPC` | A new pane |
| `SPC w a` | Arrange the panes again |
| `SPC w RET` | Swap the pane with the main one |
| `SPC w e` | Choose the layout: tall, wide, fullscreen, bsp... |
| `Cmd+1`..`Cmd+9` / `Cmd+W` | Pick a tab / close it (Linux: `Ctrl+1`..`Ctrl+9` / `Ctrl+Shift+W`) |
| `M-x +my/example-tiling` | Try it |

![Tiling](examples/tiling.png)

### Issues

The project's issues, tracked with [Beads](https://github.com/gastownhall/beads): the same ones your agent reads and
writes. Filter them, preview them as you move, edit them, and follow their dependencies ([more](docs/issues.md)).

| Key | Action |
|---|---|
| `SPC o i` / `SPC o I` | The project's issues / a new one |
| `RET` / `P` | Open an issue / preview it as you move |
| `f` / `/` | Filter / search |
| `C-c C-a` (on an issue) | Put it in your agent's prompt |
| `?` | Every command |
| `M-x +my/example-issues` | Try it |

![A project's issues in their list](examples/issues.png)

### Mermaid diagrams

`.mmd` files open with their diagram beside them, redrawn as you type, in the theme's colours. ```` ```mermaid ````
blocks are drawn too: in the Markdown preview, in your agent's replies and on its canvas ([more](docs/mermaid.md)).

| Key | Action |
|---|---|
| `SPC m p` | The diagram beside the file |
| `SPC m c` | Draw the file as an SVG |
| `SPC m o` | Open it in Mermaid's Live Editor |
| `M-x +my/example-mermaid` | Try it |

![A Mermaid file beside its preview](examples/mermaid.png)

### Excalidraw drawings

`*.excalidraw.svg` files open in Excalidraw, inside Emacs. They're saved as images, so Markdown and GitHub show them
([more](docs/drawings.md)).

| Key | Action |
|---|---|
| `Cmd+S` | Save (Linux: `Ctrl+S`) |
| `SPC m d` | Dark canvas |
| `C-c C-d` (in your agent's session) | Draw something for the agent to see |
| `M-x +my/example-excalidraw` | Try it |

![Excalidraw](examples/excalidraw.png)

### Markdown preview

The rendered file in its pane, beside it or below it as the pane's width allows, in GitHub's style, updated as you type
and following the cursor ([more](docs/markdown.md)).

| Key | Action |
|---|---|
| `SPC m p` | Open or close the live preview |
| `SPC m P` | Open the page in the browser |
| `SPC m e` | Export it to PDF |
| `M-x +my/example-markdown` | Try it |

![Markdown live preview](examples/markdown.png)

### PDFs

PDFs open in a tab, drawn by PDF.js: sharp at any zoom, with Vim keys, search and an outline. Pages are dark, keeping
their colours' hues ([more](docs/pdf.md)).

| Key | Action |
|---|---|
| `J` / `K` | Next / previous page |
| `/` | Search |
| `o` / `O` | Go to a heading / the outline in a sidebar |
| `Cmd+=` / `Cmd+-` | Zoom in / out (Linux: `Ctrl`) |
| `SPC m d` | Dark or light pages |
| `M-x +my/example-pdf` | Try it |

![PDF with dark pages](examples/pdf.png)

### Images

Images open with a toolbar: the folder's other images, zoom, rotate, flip, crop and copy. The image's version in Git's
HEAD can be shown beside it ([more](docs/images.md)).

| Key | Action |
|---|---|
| `J` / `K` | Next / previous image in the folder |
| `+` / `-` | Zoom in / out |
| `r` / `c` | Rotate / crop |
| `y` | Copy the image |
| `SPC m g` | Beside its version in Git's HEAD |
| `M-x +my/example-image` | Try it |

![A picture beside its version in git's HEAD](examples/image.png)

### Commit panel

The repository's changed files in the sidebar's place, as a tree: Staged, Unstaged and Untracked, with checkboxes to
stage a file or a group. A file's diff opens in Magit, with its keys. Under the tree, a message box with Commit and
Commit and Push. It follows git's changes made outside Emacs too ([more](docs/git.md#committing)).

| Key | Action |
|---|---|
| `SPC o g` | The commit panel; again, the project tree |
| `RET` | Magit's diff of the file |
| `s` / `u` / `x` | Stage / unstage / revert the file, or the group's files |
| `c`, then `C-c C-c` / `C-c C-p` | Write the message, then commit / commit and push |
| `M-x +my/example-commit` | Try it |

![The commit panel](examples/commit.png)

### Three-way merge

Resolve Git conflicts with Yours, the Result and Theirs side by side, lined up and scrolling together. Take a change
from either side, ignore it, or let the ✨ wand merge the words of both. It works in a terminal too, and from the shell
with `cmd/diff` ([more](docs/git.md#resolving-conflicts)).

| Key | Action |
|---|---|
| `e` (in Magit, on a conflicted file) | Resolve its conflicts |
| `]c` / `[c` | Next / previous change |
| `SPC m l` / `SPC m r` / `SPC m x` | Take the change from Yours / Theirs / ignore it |
| `SPC m w` | Merge it word by word |
| `C-c C-c` / `C-c C-k` | Done / abort |
| `M-x +my/example-merge` | Try it |

![Three-way merge](examples/merge.png)

## Installation

| | macOS | Linux |
|---|---|---|
| System | Apple Silicon, macOS 15 or later | Debian, Ubuntu or Fedora; X11 or Wayland |
| Needs first | [Homebrew](https://brew.sh), `git` | `git`, `curl`, `sudo` |
| Emacs | emacs-plus's prebuilt Emacs.app | GNU's release, built from source |

```sh
# 1. This config, and Doom
git clone git@github.com:smyrgeorge/doom.git ~/.config/doom
git clone --depth 1 --recurse-submodules https://github.com/doomemacs/core ~/.config/emacs

# 2. Emacs, then Doom synced against it
~/.config/doom/scripts/emacs.sh

# 3. Everything init.el and this config need outside Emacs
#    (you use another agent beside Claude Code? List it first: "Your agents")
~/.config/doom/scripts/tools.sh

# 4. Let the GUI app see your shell's PATH, then check the setup
~/.config/emacs/bin/doom env
~/.config/emacs/bin/doom doctor
```

- **`emacs.sh`** installs Emacs 31, or updates it, then runs `doom sync`. On macOS it's emacs-plus's Emacs.app. On
  Linux it builds GNU's latest release into `/usr/local`, with WebKit for PDFs, drawings and the preview
  (`XWIDGETS=no` builds without it).
- **`tools.sh`** installs the language servers, formatters and linters of the modules `init.el` enables, the fonts, and
  your agents' adapters: Claude Code's, and those of the others you list ([Your agents](#your-agents)). It stops on a
  module it doesn't know, so no language goes without its tools. `--check` only reports what's missing, and what's
  broken: a tool whose shared library is gone, because Homebrew upgraded the library but not what was built against it.
  Run `emacs.sh` first.

### Keeping it up to date

| After | Run |
|---|---|
| Any time | `scripts/emacs.sh` and `scripts/tools.sh`: each updates what it installs (`tools.sh`: on macOS, the Homebrew libraries its tools use too) |
| Doom's packages | `scripts/upgrade.sh`; restart Emacs only if its last line says so ([more](docs/config-reload.md#after-an-upgrade)) |
| Changing `init.el` or `packages.el` | `scripts/sync.sh` (pulls this config's repository, then the `~/dev` working copies of agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote and agent-panel, then Doom's `doom sync -u` for this config, which updates the packages too); restart if its last line says so, or if you changed `init.el` (and `tools.sh` for a new module) |
| Changes on GitHub, from another machine | `scripts/sync.sh` too: after `doom sync -u`, it loads what it pulled and the packages that changed into your running Emacs, and its last line says if a restart is needed, and why ([more](docs/config-reload.md#after-a-pull)) |
| Changing `config.el` or `config/*.el` | `scripts/config-reload.sh` loads the change into your running Emacs ([more](docs/config-reload.md)); what it can't, it names, for `scripts/restart.sh`, which brings back what was open ([more](docs/restart.md)) |
| Changing `.local/init.el` or `.local/config.el` | `scripts/config-reload.sh .local/init.el` (or `.local/config.el`) loads it into your running Emacs ([more](docs/local.md)) |

`packages.el` pins every package it adds but the agent libraries, so the tests on GitHub run with the commits you use.
`upgrade.sh` moves each pin to its package's latest commit and runs the tests. If they pass, it commits `packages.el`
and loads every package that changed into your running Emacs. If a test fails it loads nothing and puts the old pins
back; `--keep` keeps the new ones, to fix the config for them.

### Once, by hand

- **Your agent**, and [each other you use](#your-agents): install its command line, run it once in a terminal and log
  in. Emacs uses that login.
- **Kotlin:** accept kotlin-lsp's licence: read it with `kotlin-lsp --show-eula`, then run `kotlin-lsp --stdio`.
- **Linux:** run `M-x nerd-icons-install-fonts` for the icons. `tools.sh` lists the few servers no distribution
  packages (marksman, kotlin-lsp, ktlint, lua-language-server), and where to get them.
- **iTerm** (terminal Emacs on macOS): in *Settings → Profiles → Text*, pick a Nerd Font (e.g. *JetBrainsMono Nerd
  Font*) and tick *Use ligatures*. In *Profiles → Keys*, set the left Option key to *Esc+* so `M-` keys work.

### Your own settings

The first time Emacs starts, it makes `.local/` from `templates/local/`. Git ignores it. Put your name and email in
`.local/init.el`, and anything else of `config.el` you want otherwise ([more](docs/local.md)). A feature you don't
use, such as mail, Telegram or the calendar, can be turned off there too
([more](docs/local.md#turning-a-feature-off)).

### On Linux

- **Without WebKit:** most distributions' Emacs has no xwidgets, which PDFs, drawings and the live preview need
  (`emacs.sh` builds it in). Without it, PDFs open in DocView, drawings as their file, and the preview is
  markdown-mode's.
- **Other apps:** the file's default app and your file manager stand in for macOS's Preview and Finder. Printing uses
  `lp`, copying images `wl-copy` (Wayland) or `xclip` (X11), rotating images ImageMagick.
- **Keys:** Linux desktops keep many `Super` keys for themselves, so this config's keys there are `Ctrl` and
  `Ctrl+Shift` ones ([Key bindings](docs/keybindings.md)).

## Documentation

- [The editor](docs/editor.md): tabs per window, tiling, the error stripe, notices, the sticky header, code
- [Key bindings](docs/keybindings.md): this config's own keys, on macOS and Linux
- [Project sidebar](docs/sidebar.md): treemacs following the current file
- [Search](docs/search.md): Search Everywhere, find in files, projects
- [Git](docs/git.md): Magit additions, a file's diff, resolving conflicts in three panes
- [Databases](docs/database.md): PostgreSQL, MySQL and SQLite through usql, a session per connection
- [PDFs](docs/pdf.md), [Images](docs/images.md), [Drawings](docs/drawings.md), [Markdown](docs/markdown.md),
  [Mermaid](docs/mermaid.md)
- [Your agent](docs/agent-shell.md): its sessions, drawing for it, profiling Emacs
- [Agent UI](docs/agent-ui.md): what your agent shows under its session, and `cmd/agent-ui` (its own package,
  [agent-ui](https://github.com/smyrgeorge/agent-ui))
- [Agent workspace](docs/agent-workspace.md): a crew of agents on one project, each in its own worktree (being built)
- [Agent workspace remote](https://github.com/smyrgeorge/agent-workspace-remote): remote machines for a crew (being
  built, its package not there yet)
- [Agent panel](docs/agent-panel.md): a session's running subagents and background shells, a strip under its input and
  live views beside it (its own package, [agent-panel](https://github.com/fpaschos/agent-panel))
- [Agent workflow](docs/agent-workflow.md): the work on an issue as GitHub Actions describes it, some steps an agent
  (being built)
- [Telegram](docs/telegram.md): telega.el in Emacs
- [Email](docs/email.md): your Google accounts' mail, through notmuch and lieer; your agent reads it and drafts replies
- [Calendar](docs/calendar.md): your Org agenda and your Google calendars as a month's calendar; events added, changed
  and deleted from Emacs; your agent reads it, and changes it only once you approve
- [Presence](docs/presence.md): here, away or quiet; what needs you goes elsewhere while you're away
- [Voice input](docs/voice.md): speak instead of typing (`SPC i v`), transcribed on this machine
- [Notifications](docs/notifications.md): on the desktop while you're in another app (your agent finished, needs you)
- [Issues](docs/issues.md): the project's Beads issues
- [AI agents](docs/ai-agents.md): this config's skills for agents (profiling Emacs, brainstorming, databases, email,
  calendar, AppleScript, changing the agent libraries), and skills from other repositories in `.agent-skills/`
- [Restarting Emacs](docs/restart.md): `scripts/restart.sh`, what was open brought back
- [Reloading the config](docs/config-reload.md): `scripts/config-reload.sh`, a change (a merge) loaded without a restart
- [Terminal](docs/terminal.md): what differs in `emacs -nw`
- [Neomacs](docs/neomacs.md): what differs in it, settings for it only
- [Examples](docs/examples.md): each feature on files of its own, with screenshots
- [Shell commands](docs/cmd.md): `cmd/diff`, `cmd/agent-ui`, `cmd/agent-workspace`, `cmd/agent-workspace-remote`, `cmd/agent-workflow`, `cmd/database`,
  `cmd/calendar`, `cmd/skills`, `cmd/telegram`
- [Tests](docs/tests.md): the unit tests, on macOS and Linux, on each push (GitHub Actions)
- [Your own settings](docs/local.md): `.local/`, kept out of git, over `config.el`'s
- [Repository layout](docs/layout.md): what each file is for

## Attributions

This config builds on the work of others:

- [GNU Emacs](https://www.gnu.org/software/emacs/), and everyone who has made it what it is.
- [Doom Emacs](https://github.com/doomemacs/core): the framework under it.
- [agent-shell](https://github.com/xenodium/agent-shell), with [acp.el](https://github.com/xenodium/acp.el) and
  [shell-maker](https://github.com/xenodium/shell-maker): your agent in Emacs. Agent UI, Agent workflow and Agent
  workspace are built on it.
- [Beads](https://github.com/gastownhall/beads): the issue tracker. [beads.el](https://codeberg.org/ctietze/beads.el)
  and [vui.el](https://github.com/d12frosted/vui.el) show its issues in Emacs.
- [Excalidraw](https://github.com/excalidraw/excalidraw) for drawings, [PDF.js](https://github.com/mozilla/pdf.js) for
  PDFs, [Mermaid](https://github.com/mermaid-js/mermaid) and [mermaid-cli](https://github.com/mermaid-js/mermaid-cli)
  for diagrams, [MathJax](https://www.mathjax.org) for Agent UI's formulas, and
  [highlight.js](https://github.com/highlightjs/highlight.js) for code in the Markdown preview.
- [yaml.el](https://github.com/zkry/yaml.el) reads the workflows' files. [delta](https://github.com/dandavison/delta)
  and [magit-delta](https://github.com/dandavison/magit-delta) draw diffs.
  [nyan-mode](https://github.com/TeMPOraL/nyan-mode) puts the cat in a session's mode line.
- The packages Doom's modules bring: Magit, Vertico, Treemacs, nerd-icons and many more.
