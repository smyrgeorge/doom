# Repository layout

What each file and folder of this config is for.

| Path | What |
|---|---|
| `init.el`, `packages.el` | Doom modules and extra packages |
| `config.el` | The main config; loads `config/` |
| `templates/` | What Emacs copies when it's missing: `templates/local/` as `.local/` |
| `.local/` | [Your own settings](local.md), over `config.el`'s; kept out of git |
| `config/agent-shell.el`, `agent-shell/` | [Your agent](agent-shell.md) (Claude Code, Codex...), drawing for it, its issues, this config's skills and other repositories' in its `/` menu |
| `config/agent-ui.el` | [Agent UI](agent-ui.md): this config's layer over the agent-ui package (what the agent shows beyond its replies) |
| `config/agent-workspace.el`, `agent-workspace/` | [Agent workspace](agent-workspace.md): a crew of agents on one project, each in its own worktree (being built) |
| `config/agent-workflow.el` | [Agent workflow](agent-workflow.md): this config's layer over the agent-workflow package (the work on an issue in jobs and steps, some an LLM) |
| `config/voice.el`, `voice/` | [Voice input](voice.md): whisper.el on the whisper.cpp `scripts/whisper.sh` builds, a file transcribed for the rest of the config |
| `config/notify.el`, `notify/` | [Notifications](notifications.md) on the desktop while Emacs isn't in front |
| `config/banner.el`, `banner/` | [Notices](editor.md#notices) |
| `config/beads.el`, `beads/` | [Issues](issues.md): Beads, mended for bd 1.x |
| `config/editor.el`, `editor/` | [The editor](editor.md): tabs, `Option+Enter`, `Cmd+B`, a column of cursors, the sticky header, spelling |
| `config/database.el`, `database/` | [Databases](database.md): PostgreSQL, MySQL and SQLite through usql, a session per connection, statements sent from `.sql` files, an explorer of the schemas and tables, ER diagrams |
| `config/emacs.el`, `emacs/` | Emacs itself: what differs between macOS and Linux ([the keys](keybindings.md), other apps, the clipboard's images, notifications), the frame, focus of new windows, previews attached to their file's pane, frames laid over a window (notices, the error stripe), [the menu bar's menus](editor.md#behaviour), Emacs [in a terminal](terminal.md), garbage collection, [profiling](agent-shell.md#profiling-emacs), secrets in the system's keyring, this config byte-compiled when Emacs is idle, [restarted](restart.md) with what was open brought back, a change [loaded](config-reload.md) without a restart, [features turned off](local.md#turning-a-feature-off) |
| `config/examples.el`, `examples/` | [Examples](examples.md) and their screenshots |
| `config/excalidraw.el`, `excalidraw/` | [Drawings](drawings.md) |
| `config/git.el`, `git/` | [Magit](git.md#magit), [a file's diff](git.md#file-diff), [the gutter following git outside Emacs](git.md#the-gutter) |
| `config/lsp.el`, `lsp/` | [Language servers](editor.md#language-servers) (each language's settings: `lsp/LANGUAGE.el`), the usages peek |
| `config/markdown.el`, `markdown/` | [Live preview](markdown.md), its toolbar, export to PDF |
| `config/mermaid.el`, `mermaid/` | [Mermaid](mermaid.md): mermaid-mode, diagrams in the theme's colours |
| `config/html.el` | HTML files: a [notice](editor.md#notices) to open them in the browser; a page in WebKit (`+my/html-open-in-emacs`) |
| `config/image.el`, `image/` | [Images](images.md): the viewer, its toolbar, an image beside its version in Git's HEAD |
| `config/merge.el`, `merge/` | [Resolving conflicts](git.md#resolving-conflicts) |
| `config/commit.el`, `commit/` | [Committing](git.md#committing): the changed files in the sidebar's place, staged from there, a message box to commit them, a file's diff Magit's; loaded with Magit |
| `config/pdf.el`, `pdf/` | [PDFs](pdf.md) |
| `config/projectile.el`, `projectile/` | [Projects](search.md#projects) |
| `config/search.el`, `search/` | [Search](search.md) |
| `config/presence.el`, `presence/` | [Presence](presence.md): here, away or quiet |
| `config/telegram.el`, `telegram/` | [Telegram](telegram.md): telega.el, its server installed by `scripts/telega.sh` |
| `config/email.el`, `email/` | [Email](email.md): notmuch, each Google account synced by lieer, drafts for your agent |
| `config/calendar.el`, `calendar/` | [Calendar](calendar.md): Doom's calendar, your Org agenda and Google Calendar in calfw's grid; its events synced both ways (org-gcal); for your agent, read with `cmd/calendar`, changed as drafts once you approve |
| `config/stripe.el`, `stripe/` | [Error stripe](editor.md#error-stripe) |
| `config/tiling.el`, `tiling/` | [Tiling](editor.md#tiling) |
| `config/treemacs.el`, `treemacs/` | [Sidebar](sidebar.md) |
| `config/webkit.el`, `webkit/` | Web pages in Emacs: PDFs, drawings, the Markdown preview |
| `skills/` | [Agent skills](ai-agents.md): `emacs-profiling` reads a profile, `brainstorming` keeps a brainstorm's notes, `databases` writes a project's `.databases.eld`, `email` reads your mail and drafts replies, `calendar` reads your calendar and drafts events, `applescript` drives Notes, Reminders and Shortcuts, `agent-libraries` changes the agent libraries from here, `writing-style` is how agents write issues and replies |
| `.agent-skills/` | [Skills from other repositories](ai-agents.md#skills-from-other-repositories): their manifest, `skills.eld`; the repositories, kept out of git |
| `cmd/` | [Shell commands](cmd.md) |
| `dict/tech.txt` | Programming words for spelling, built by `scripts/dict.sh` |
| `scripts/` | Installers (`emacs.sh`; `tools.sh`: what `init.el` and this config need; `os.sh`: Homebrew, apt or dnf), `telega.sh` (Telegram's server: [TDLib prebuilt, telega-server built](telegram.md#installing)), `upgrade.sh` (Doom's packages, the pinned ones too, [tested](../README.md#keeping-it-up-to-date), then [loaded](config-reload.md#after-an-upgrade) into your Emacs), `sync.sh` (`doom sync` for this config, its repository and the `~/dev` working copies pulled first, the packages updated and [what changed loaded](config-reload.md#after-a-pull) into your Emacs after), `load-changed.sh` (that load, for `sync.sh` and `upgrade.sh`), `packages-reload.sh` (the packages a sync updated loaded into your Emacs), `restart.sh` (Emacs [restarted](restart.md), what was open brought back), `config-reload.sh` (a change to this config [loaded into your Emacs](config-reload.md), without a restart), `flow-publish.sh` and `flow-load.sh` (an issue's libraries published and its change loaded, as steps of a flow), `lock.sh` (the locks these and the reloads take), `dict.sh`, `screenshots.sh`, `whisper.sh` (whisper.cpp and its models, for [voice input](voice.md#setting-up)), `lib-check.sh`, `lib-push.sh` and `lib-reload.sh` (an agent library's checks before a push, the commit they passed on pushed, and it loaded into your Emacs: [agent-libraries](ai-agents.md#agent-libraries)) |
| `tests/` | [Tests](tests.md); `tests/linux/`: the same on Linux, in Docker |
| `.github/workflows/tests.yml` | The tests on each push, on Linux and macOS ([Tests](tests.md#on-github)) |
| `.beads/` | This config's own [issues](issues.md); `hooks/post-commit` syncs them with their Dolt remote (`sync.remote` in `config.yaml`) on each commit |
| `.agent-workflow/` | This config's own [agent workflows](agent-workflow.md#this-configs-own) (`screenshots`, `github`, `leaks`, `publish`), their profiles and scripts |
| `.agent-workspace/` | This config's own crew: its roles ([its builder](agent-workspace.md#this-projects-builder), for every change, [its reviewer](agent-workspace.md#this-projects-reviewer), approving a change or returning it, [its planner](agent-workspace.md#this-projects-planner), completing a rough issue for a builder, [its investigator](agent-workspace.md#this-projects-investigator), finding a fault's cause, and [its lead](agent-workspace.md#this-projects-lead), acting on the `stuck-on-issue` monitor's reports), its [flows](agent-workspace.md#this-projects-flows); its [monitor](agent-workspace.md#this-projects-monitors) `beads-too-big`, cleaning up the Beads database when its journal has grown, beside the package's starters `stuck-on-issue`, `stuck-on-leftover` and `idle-too-long` |
| `.whisper/` | whisper.cpp and its models, for [voice input](voice.md), put there by `scripts/whisper.sh`; kept out of git |

A large feature is a file and a folder. `config/NAME.el` holds its settings and keys, and loads its code from
`config/NAME/`. What it does differently in neomacs is in `config/NAME/neomacs.el` ([Neomacs](neomacs.md)).
