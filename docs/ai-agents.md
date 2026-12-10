# AI agents

This config ships [Agent Skills](https://agentskills.io/) that teach a coding agent about this Emacs. They're in
`skills/`, in the open `SKILL.md` format. An agent reads a skill's `SKILL.md` first, and its reference files only when
it needs them.

| Skill | What it teaches |
|---|---|
| [`emacs-profiling`](../skills/emacs-profiling/SKILL.md) | Reading a profile recorded with `SPC h T`, to find what makes Emacs slow |
| [`brainstorming`](../skills/brainstorming/SKILL.md) | Keeping a board of notes beside the conversation while you brainstorm |
| [`databases`](../skills/databases/SKILL.md) | Writing a project's `.databases.eld`, the connections of the [database client](database.md) |
| [`email`](../skills/email/SKILL.md) | Reading your [mail](email.md) with notmuch; writing mail and sending it once you approve it |
| [`applescript`](../skills/applescript/SKILL.md) | Your Mac's Notes, Reminders, Shortcuts, Voice Memos and Chrome, and any scriptable app, with AppleScript |
| [`agent-ui`](https://github.com/smyrgeorge/agent-ui/blob/main/skills/agent-ui/SKILL.md) | Showing things on its session's canvas (shipped with the agent-ui package) |
| [`agent-workflow`](https://github.com/smyrgeorge/agent-workflow/blob/main/skills/agent-workflow/SKILL.md) | Writing, checking and running agent workflows (shipped with the agent-workflow package) |
| [`agent-workflow-step`](https://github.com/smyrgeorge/agent-workflow/blob/main/skills/agent-workflow-step/SKILL.md) | Doing a job of a workflow's run (shipped with the agent-workflow package) |

## In a session's / menu

This config's skills (`skills/`) are in the `/` menu of every [agent-shell](agent-shell.md) session, whatever its
agent, after the agent's own commands. Each is named with `doom-` first, `/doom-brainstorming` for
`skills/brainstorming`, and its description ends with "(this config)". Type `/doom-` to list only them, or part of a
skill's name to find it.

- `/doom-brainstorming offline sync for the notes app` tells the agent to read the skill's `SKILL.md` first and follow
  it, then gives it the rest of your message. The conversation keeps what you typed.
- A command the agent has of the same name is the agent's. The menu has it once.
- A new skill folder in `skills/` is in the menu at once. You don't need to install anything.

| Setting | Default | What |
|---|---|---|
| `+my/agent-shell-skills-prefix` | `"doom-"` | What the skills' names start with in the menu. `nil` names them alone. Letters, digits, `_` and `-` only |

## emacs-profiling

`emacs-profiling` teaches an agent to read a profile recorded with `SPC h T`, and find what makes Emacs slow. Once it's
installed, the agent uses it on its own when you ask why Emacs is slow or hand it a profile.

### Installing

Install it with the [skills](https://github.com/vercel-labs/skills) command-line tool. It detects your agents and asks
which ones to install it for. `-g` installs it for all your projects, as Emacs is the same in each.

```sh
npx skills add smyrgeorge/doom -g
```

Or link the folder into your agent's skills directory, so it changes with this config:

```sh
ln -s ~/.config/doom/skills/emacs-profiling ~/.claude/skills/emacs-profiling
```

- Claude Code's skills directory is `~/.claude/skills/`.
- Another agent's is where it reads them, such as Codex's `~/.codex/skills/`.
- For an agent with none, name the folder in its `AGENTS.md`.

### Without installing

When `SPC h T` stops the profiler, its message says where the profile and the skill are. The message is also copied.
Paste it to any agent, and it reads the skill first ([Profiling Emacs](agent-shell.md#profiling-emacs)).
In a session, `/doom-emacs-profiling` and the profile's folder does the same ([the / menu](#in-a-sessions--menu)).

## brainstorming

`brainstorming` has the agent keep a board beside the conversation while you work an idea, a design or a plan out
with it: your ideas, open questions and decisions as cards on a canvas of its own ([Agent UI](agent-ui.md)), updated
every turn and saved in the project (`.agent-ui/boards/TOPIC.json`), so it comes back with the topic.

- Lanes of cards: 💡 Ideas, ❓ Open questions, ✅ Decided (⚠ Risks and 🅿 Parked once they hold something). The cards
  your last message added or changed are marked ✦. A card goes to Decided only once you decided it.
- An appendix at the end holds the detail a card has no room for, a numbered section each (A1, A2...): how a thing
  would work, the reasons, the options weighed. A card's `→ A1` jumps to its section; Expand writes it.
- Each card has its buttons: Comment (Answer, on a question) puts it into your prompt for you to finish; Expand, Go
  with it, Drop, Suggest one, Reopen and Bring back go at once.
- Start it in a session with `/doom-brainstorming` and the topic ([the / menu](#in-a-sessions--menu)). Outside Emacs,
  install it as above, with `brainstorming` instead of `emacs-profiling`.

## databases

`databases` teaches an agent to write a project's `.databases.eld`, the connections the [database client](database.md)
reads: its format, where the passwords go, how much an agent may do on each.

- It finds the project's databases itself: compose files, `.env`, the framework's settings (Spring Boot, Rails,
  Django, Prisma...), SQLite files. It asks you what it can't find out, and which databases are production.
- It never writes, reads or passes a password. It tells you which connections need one, for you to save with `M-x
  +my/database-set-password`.
- Production gets `:agent nil` unless you say otherwise. `:agent-write t` only if you ask.
- It checks the file: the names the client kept, and `cmd/database` connecting.
- Start it in a session with `/doom-databases`, and what you want: `/doom-databases add the staging database, it's
  reached through a tunnel on port 6543` ([the / menu](#in-a-sessions--menu)). Outside Emacs, install it as above, with
  `databases` instead of `emacs-profiling`.

## applescript

`applescript` teaches an agent to drive your Mac's apps with AppleScript (`osascript`): Notes and Reminders (list,
read, find, create, change, complete, delete), Shortcuts (list, see what one does, run), Voice Memos (its recordings,
read from its database), Google Chrome (its tabs; opening, reading and using a page), and any other app that can be
scripted.

- It asks you first before deleting a note or a reminder, replacing a note's text, running a shortcut or changing
  many items at once, with what it will do.
- The first time it talks to an app, macOS asks you to let Emacs control it (Privacy & Security > Automation).
- Voice Memos, and what a shortcut's actions are, need Full Disk Access for Emacs. The agent tells you when it lacks
  it; granting it is your choice.
- In Chrome it works in a tab of its own and leaves yours alone. It opens pages in the background, so Emacs keeps
  your keyboard. Reading a page, clicking and filling need View > Developer > Allow JavaScript from Apple Events in
  Chrome.
- Start it in a session with `/doom-applescript` and what you want: `/doom-applescript what's due this week in my
  Work list?` ([the / menu](#in-a-sessions--menu)). Outside Emacs, install it as above, with `applescript` instead
  of `emacs-profiling`.

## agent-ui

`agent-ui` teaches an agent running in Emacs (agent-shell) to show things on its session's canvas: progress bars,
checklists, tables, text, Markdown, updated as it works ([Agent UI](agent-ui.md)).

- Any agent in agent-shell is told where the skill is, and reads it from there. You don't need to install it.
- Install it as above, with `agent-ui` instead of `emacs-profiling`, for an agent outside Emacs. Install it also to
  have it in Claude Code's list of skills.

## agent-workflow

`agent-workflow` teaches an agent to write, check and run [agent workflows](agent-workflow.md): the project's
`.agent-workflow/` workflows and agents, and the package's `bin/agent-workflow` (`cmd/agent-workflow` here).

- Any agent in agent-shell is told where the skill is. You don't need to install it.
- Install it as above, with `agent-workflow` instead of `emacs-profiling`, for an agent outside Emacs.
- `agent-workflow-step` is for the agent doing a job of a run, which is told of it.

## A crew of agents

Several agents can work on one project at once, each with a role and its own worktree. That's the
[agent workspace](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/roles.md). A role is a Markdown file, as Claude Code's own agents are. It gives the
agent, its instructions, its tools and its permission mode.
