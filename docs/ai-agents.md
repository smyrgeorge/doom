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
| [`calendar`](../skills/calendar/SKILL.md) | Reading your [calendar](calendar.md#your-agent) with `cmd/calendar`; adding, changing, deleting and answering events once you approve them |
| [`applescript`](../skills/applescript/SKILL.md) | Your Mac's Notes, Reminders, Shortcuts, Voice Memos and Chrome, and any scriptable app, with AppleScript |
| [`agent-libraries`](../skills/agent-libraries/SKILL.md) | Changing agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote and agent-panel from here: their checks, pushing what they passed on, loading them into your Emacs |
| [`writing-style`](../skills/writing-style/SKILL.md) | How every agent writes the issues it files and its replies to you |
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
- A new skill folder in `skills/` is in the menu at once. You don't need to install anything. A change inside a
  skill's `SKILL.md` shows after `M-x +my/agent-shell-skills-refresh`.

| Setting | Default | What |
|---|---|---|
| `+my/agent-shell-skills-prefix` | `"doom-"` | What the skills' names start with in the menu. `nil` names them alone. Letters, digits, `_` and `-` only |

## Skills from other repositories

Other people's skill repositories can join the `/` menu too, after this config's skills. Each is a folder of
`.agent-skills/`, and its skills' names start with its `:prefix`, else with the folder's name and `-`: `/matt-tdd` for
Matt Pocock's `tdd`, in `.agent-skills/mattpocock/`. Their descriptions end with the folder's name. Git ignores
`.agent-skills/`, except its manifest, `.agent-skills/skills.eld`, which lists the repositories to clone and pull:

```lisp
((mattpocock
  :url "https://github.com/mattpocock/skills"
  :branch "main"                                     ; optional: else the default branch
  :prefix "matt-"                                    ; optional: else the name and -, in the / menu
  :exclude ("in-progress/" "misc/" "deprecated/")))  ; optional: folders not to load
```

| Property | What |
|---|---|
| `:url` | Where to clone it from |
| `:branch` | The branch to clone. Without it, the repository's default branch |
| `:prefix` | What its skills' names start with in the menu. Without it, the folder's name and `-`. `nil` names them alone |
| `:exclude` | Folders not to load, relative to its `skills/` |

- `M-x +my/agent-shell-skills-sync` clones the repositories that are missing and pulls the others. It runs in the
  background. A pull only fast-forwards: a repository that can't is left as it is, and the summary says why.
- When it's done, a summary lists each repository's new commits, the ones cloned and the ones that failed.
  `cmd/skills sync` does the same from a shell, for your agents and from [Telegram](telegram.md)
  ([cmd/skills](cmd.md#cmdskills)).
- Every `SKILL.md` under a repository's `skills/` is a skill, at any depth, except in its `:exclude` folders. Its name
  is its frontmatter's `name`.
- A repository you clone into `.agent-skills/` yourself is in the menu too, without being in the manifest. The sync
  leaves it alone.
- Picking one, `/matt-tdd add a parser`, tells the agent to read that `SKILL.md` first, by its path in
  `~/.config/doom/.agent-skills/`. Agents' worktrees have no `.agent-skills/`. The agent is also told where the
  repository's other skills are, as its skills name each other by name alone.
- The skills are read once. A folder added to `.agent-skills/` or `skills/`, a manifest saved, a sync and
  `M-x +my/agent-shell-skills-refresh` read them again.

Read a repository's skills before you add it, and its new commits after each sync. A skill is instructions your agent
follows with your permissions.

### Your own skill repositories

To add a repository, or change one of `.agent-skills/skills.eld`'s, without changing that file, use
[`.local/skills.eld`](local.md), which git ignores. It has the same format, and is read after
`.agent-skills/skills.eld`:

- An entry with a name `.agent-skills/skills.eld` has replaces that whole entry: its `:url`, `:branch`, `:prefix` and
  `:exclude` are the ones used.
- An entry with a new name adds a repository, cloned into `.agent-skills/NAME/` by the sync.
- The entries it doesn't name stay as they are.

```lisp
;; .local/skills.eld
((mattpocock                                  ; replaces the committed entry
  :url "https://github.com/mattpocock/skills"
  :prefix "matt-"                              ; without it, /mattpocock-NAME
  :exclude ("in-progress/" "deprecated/"))     ; misc/ loaded for you
 (mine
  :url "git@github.com:jo/skills.git"))        ; your own, cloned into .agent-skills/mine/
```

The sync, `cmd/skills sync` and the `/` menu all read both files. A repository is cloned on its `:branch` once: to move
one already cloned to another branch, delete its folder and sync again. If `.local/skills.eld` can't be read, the
sync stops and says why, and the menu keeps `.agent-skills/skills.eld`'s entries.

| Setting | Default | What |
|---|---|---|
| `+my/agent-shell-skill-repositories-directory` | `~/.config/doom/.agent-skills/` | Where the repositories and their manifest are |
| `+my/agent-shell-skill-repositories-local-manifest` | `~/.config/doom/.local/skills.eld` | Your own manifest. `nil`: none |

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

## agent-libraries

`agent-libraries` is for changing [Agent UI](agent-ui.md), [Agent workflow](agent-workflow.md), [Agent
workspace](agent-workspace.md), [Agent workspace Telegram](https://github.com/smyrgeorge/agent-workspace-telegram),
[Agent workspace remote](https://github.com/smyrgeorge/agent-workspace-remote) (being built) and
[Agent panel](agent-panel.md) themselves, from a session here. Their working copies are in `~/dev`, and this config
loads them from there.

- **Where a change goes:** in the library when any user of it would want it, here when it's this config's.
- **Its issue:** in this project's Beads, labelled with the library. Its id never goes in the library's commits.
- **Pushed once the checks pass:** an agent commits, runs `scripts/lib-check.sh` on that commit, then
  `scripts/lib-push.sh` pushes it to the library's `main` without asking. melpazoid must report no finding.
  `lib-push.sh` pushes only the commit every check passed on: never `git push` by hand.
- **A big change on a branch of its own:** switch the library's working copy to it (`git -C ~/dev/NAME switch -c
  feat/big`). From then on, agents start from that branch, and `lib-push.sh` lands each approved commit on it and loads
  it, pushing nothing. Merge it into `main` when it's complete, then check and push it with the same scripts. Back on
  `main`, `lib-push.sh` pushes again.
- **Into your Emacs:** `lib-push.sh` then runs `scripts/lib-reload.sh`, which loads the change into your running Emacs,
  without a restart.
- **In the crew:** a [builder](agent-workspace.md#this-projects-builder) is given a library's issue and works in its own
  worktree of it, then the [reviewer](agent-workspace.md#this-projects-reviewer) reviews it. Once approved, it's
  pushed and loaded [with no agent](agent-workspace.md#once-its-approved). Neither agent edits `~/dev`: `lib-push.sh`
  moves a library's branch there to what it pushed or landed.
- **How:** the agent reads the skill on its own (this config's `AGENTS.md` points to it), or start it in a session
  with `/doom-agent-libraries` and the change ([the / menu](#in-a-sessions--menu)).

You can run the three scripts yourself too:

```sh
scripts/lib-check.sh agent-workflow              # every check, as its CI runs them
scripts/lib-check.sh agent-workflow --from test  # from that check on
scripts/lib-check.sh agent-workflow --no-wait    # fail if another check runs
scripts/lib-check.sh agent-workflow --docker     # its tests in Docker, or not at all
scripts/lib-check.sh agent-workflow --link-deps  # an agent's worktree's .deps/ set up, no check run
scripts/lib-check.sh agent-workflow --quick      # only the tests that cover the change, not enough to push
scripts/lib-push.sh agent-workflow               # the commit they passed on pushed, then reloaded
scripts/lib-reload.sh agent-workflow             # your Emacs runs the working copy's code
scripts/lib-reload.sh agent-workflow --sync      # and doom sync, for the next start
```

| Check | What it is |
|---|---|
| `deps` | Its dependencies in `.deps/` at their latest commit, as its CI tests against them (`--no-update`: as they are) |
| `compile` | `make compile`: the package and its tests, a warning an error. On a Mac, in Docker when it's running |
| `alone` | Each file of the package compiled alone, as melpazoid compiles it. On a Mac, in Docker when it's running |
| `lint` | `make lint`: package-lint and checkdoc |
| `test` | `make test`, on a Mac in Docker when it's running |
| `melpazoid` | `make melpazoid` (Docker), and no finding in its report |

- `lib-check.sh` runs the checks in order and stops at the first that fails, showing its log's end. `test` and
  `melpazoid` run at once (`--from test`: both; `--from melpazoid`: it alone), each said as it ends; the run fails if
  either does, each failure shown. Its logs are in `$TMPDIR/lib-check/NAME/`.
- `test` can run on [another machine](#the-tests-on-another-machine), to spare yours.
- On a Mac with Docker running, `compile`, `alone` and `test` (and `make test` alone) of Agent UI, Agent workflow,
  Agent workspace and its Telegram part run in a Linux container, in the image of [this config's tests](tests.md) when
  it's there. Without Docker they run on the Mac, their result counting as usual. `lib-check.sh` says where each ran
  once it ended.
- Nothing else runs their tests on macOS (GitHub runs them on Ubuntu): `TESTS_ON=local` does, before `make test` or
  `lib-check.sh`.
- `lib-check.sh NAME --docker` runs `compile`, `alone` and `test` in Docker or not at all, on Linux too, and with
  `--quick`. `TESTS_ON=docker` is the same, and works before `make test`. It stops before the first check, saying why,
  when Docker isn't running, or for Agent workspace's remote part and Agent panel, which don't run in Docker.
- Agent workflow and Agent workspace are checked against Agent UI's working copy.
- Before a new library's first push, melpazoid's "Add a LICENSE file" is information, and said, when it's its only
  error or warning and the `LICENSE` is committed: GitHub, which melpazoid asks, sees no license in an empty repository.
- Run by an agent with its own worktree of the library (a builder's or the reviewer's, on its issue's
  branch), `lib-check.sh` and `lib-push.sh` work there, not in `~/dev`. `lib-check.sh` links the working copy's `.deps/` into the worktree, and
  checks against the agent's worktree of Agent UI when it's on the same branch (the issue changes Agent UI too).
- `--link-deps` only links those, for an agent to run a few tests before the checks. A worktree's `.deps` that is
  itself a link is replaced with a real folder, by `--link-deps` or a check. In `~/dev`, `.deps` is left as it is.
- `--quick` runs `compile`, `lint`, `alone`, and only the test files that cover the files changed since the branch the
  working copy is on: `X.el`'s are `tests/X-tests.el`, a test helper's are those that require it, and
  `scripts/lib-tests.sh` has a table for the rest. Name more after it (`--quick minimap room`). It says which test files
  it ran, and each changed file that no test covers. It fetches nothing and runs no melpazoid. The crew's builders run
  it, and `flow-publish.sh` runs the full check, once for the issues it publishes together.
- A quick pass is recorded apart, with its test files, for the reviewer: `lib-push.sh` refuses a commit that has only
  that. In an agent's worktree, a quick check doesn't wait for a full one, nor for a place.
- One full check runs at a time on your machine, whoever starts it (you, an agent, the crew's): the libraries' tests
  time their agents. When `test` runs on [another machine](#the-tests-on-another-machine), full checks of different
  libraries overlap. `deps` and `melpazoid` still take turns, and each check has a copy of its dependencies.
- A check that waits says for what (the tests on this machine, its library, `deps` or `melpazoid`), and which check it
  waits for. Those that wait run in the order they arrived, a publish's check too. One that's stopped or killed loses
  its turn. `--no-wait` fails at once instead, when a check runs or waits. A lock left by a check that died is taken
  over, by the first that waits.
- Run by an agent of the crew, a full check is also one of the crew's
  [test suites](agent-workspace.md#test-suites-at-once): it waits for a place too.
- `lib-check.sh` checks a commit: commit first. Each check passing on it, nothing uncommitted before and after, is
  recorded. Once every check passed on the same commit (a `--from` run's skipped ones in a run before), it says
  `for lib-push.sh: every check passed on COMMIT`. Uncommitted changes, a change while it checks, and `--no-update`'s
  deps aren't recorded. What passed on each commit is kept: a check of another commit of the library after it leaves
  it passed. A check failing takes back what passed on its commit, on no other. A commit's record untouched for 30
  days goes.
- `lib-push.sh` pushes the library's `main`, or an agent's worktree's branch, only when nothing there is uncommitted
  and every check passed on its commit. The working copy must have nothing uncommitted, and its `main`
  can't have a commit the pushed one hasn't. For Agent workflow and Agent workspace, the commits of the Agent UI they
  were checked against must be on its GitHub first. If GitHub's `main` moved, it rebases on it and stops: check the
  new commit, then push. Otherwise it pushes that commit, lists the commits, moves the working copy's `main` to it,
  then runs `lib-reload.sh` (`--sync` passed on). Refusing, it says why and pushes nothing. Its exit status: 0 pushed
  and loaded, 1 refused or failed, 2 a wrong use, 3 pushed but no Emacs to load it into, 4 pushed but Emacs is to
  restart.
- With the working copy on another branch, `lib-push.sh` moves that branch to the commit instead, and doesn't ask GitHub
  anything. Nothing uncommitted and every check passed still hold. If that branch moved, it rebases on it and stops, as
  for GitHub's `main`. On a detached HEAD, it refuses.
- `scripts/flow-publish.sh` publishes an issue's branch of every library that has it, with these scripts, as the step
  `publish` of the crew's [flow](agent-workspace.md#once-its-approved), with no agent in it. It checks again what it had
  to rebase. Its exit status: 0 published (or nothing to), 1 the change's fault, anything else a question for you.
- It publishes up to 4 issues together: their branches on top of each other, one full check of each library, one push
  and one load. Each branch then moves to its own last commit there. If it fails, every branch stays as it was.
- Publishes of different libraries run at the same time, each in a folder of its own. Their full checks take turns,
  unless their tests run on another machine.
  A publish of a library that another one publishes waits, and says which.
- One load into your Emacs runs at a time, `lib-reload.sh`'s or `config-reload.sh`'s, whoever starts it. Another waits,
  and says which.
- `lib-reload.sh` links what straight's build folder lacks, compiles there in a process of its own, then loads what
  your Emacs has loaded of the library (what it loads on first use too: agent-ui's types) and empties its caches.
- A variable whose default changed in the library (a table's new entry, a new default) gets its new one, as a restart
  would give it, when its value is still the library's old default. `lib-reload.sh` names each. One you customized or
  set, and what the library has going, stay as they are.
- A face whose spec changed in the library (a new colour) gets its new look, as a restart would give it.
  `lib-reload.sh` names each. One you customized, a theme's, or this config's (`custom-set-faces!`) stays as it is.
- What's running (a workflow's runs, a crew, a canvas) goes on. Only the code changes.
- A change to the slots of a struct (`cl-defstruct`) or a class (`defclass`) that your Emacs holds records of, such as a running crew's agents,
  needs a restart. `lib-reload.sh` then loads nothing, names the struct and its slots, and exits with 4. [Restart
  Emacs](config-reload.md#restarting-emacs): it starts with the new code. If a flow's step asked, run the step again
  after.

| Setting | Default | What |
|---|---|---|
| `AGENT_LIBS` | `~/dev` | Where the working copies are |
| `AGENT_REPOSITORIES` | `.agent-shell/repositories` in the main checkout | Where a crew's agents have their worktrees of the libraries |
| `EMACSCLIENT` | `emacsclient` | How `lib-reload.sh` reaches your Emacs |
| `JOBS` | 4 | Test files `lib-check.sh --quick` runs at once, for the libraries that run several |
| `LOG_DIR` | `$TMPDIR/lib-check/NAME` | Where `lib-check.sh` writes its logs. A quick check's are in its `quick-AGENT/`, or `quick/` in `~/dev` |
| `LIB_CHECK_ON` | not set | `local`: `lib-check.sh` runs `test` on your machine (on a Mac, in Docker when it's running), even with [another one](#the-tests-on-another-machine) listed |
| `TESTS_ON` | not set | `local`: `compile`, `alone` and `test` run on the Mac itself, not in Docker. `docker`, or the flag `--docker`: in Docker, on Linux too, or not at all |
| `LIB_CHECK_LOCK` | `~/.cache/agent-libraries/lib-check.lock` | The lock of the tests on this machine. Beside it: the other locks (`.deps`, `.melpazoid`, `.NAME`), the turns of those that wait for each (`.queue`), and the checks' copies of their dependencies (`.copies`) |
| `LIB_CHECK_STAMPS` | `~/.cache/agent-libraries/checked` | Where `lib-check.sh` records the commits it passed on, for `lib-push.sh` |
| `LIB_CHECK_TIMES` | `~/.cache/agent-libraries/times` | Where the times of a library's tests are kept, a file a library, for `test` to start the slowest first in any checkout |
| `LIB_PUBLISH_DIR` | `~/.cache/agent-libraries/publish` | Where `flow-publish.sh` makes its worktrees, in a folder for each run (`run.PID`), removed as it ends. A library being published has its lock there (`NAME.lock`) |
| `LOAD_LOCK` | `~/.cache/agent-libraries/load.lock` | The lock that keeps loads into your Emacs one at a time |
| `LOCK_POLL` | 1 | Seconds between two looks at one of these two locks, for a script that waits |

### The tests on another machine

A full `lib-check.sh` runs its check `test` over SSH on a machine labelled `heavy`, when this project lists one. The
other checks stay on your machine, and `--quick` whole. List yours in `.agent-shell/agent-workspace/crew.json`, which
isn't committed:

```json
"settings": {
  "remote": {
    "machines": {"buildbox": {"host": "buildbox", "labels": ["heavy"], "timeout_minutes": 30}},
    "needs": ["emacs", "make", "git", "bd", "perl"]
  }
}
```

- **On the machine:** `sh`, `rsync`, `ps`, and the commands in `needs`, Emacs 31 among them.
  `cmd/agent-workspace-remote check` says what's missing, not that one is too old. `bd` and `perl` are for Agent
  workspace's tests. `ssh HOST env` must show a UTF-8 locale (`LANG=C.UTF-8`), else tests with accents in them fail.
  Agent workspace remote's also need Docker: those that do are skipped without it.
- **In its Docker:** with `lib-check.sh --docker`, `test` runs in a container there, so the machine needs only `make` and
  Docker besides `sh`, `rsync` and `ps`. The first run builds the tests' image, in two minutes or so. Without Docker
  there, it ends with 3, as when the machine fails.
- **Its keys, and trusting it:** see Agent workspace remote's
  [machines](https://github.com/smyrgeorge/agent-workspace-remote/blob/main/docs/machines.md). Emacs asks you before
  the first run there.
- **How many at once:** the machine's `max_jobs`, 1 without it. Full checks of different libraries then overlap, their
  tests taking turns there. With 2, or with two machines, their tests overlap too. Tests that time their agents may miss
  beside others: give a machine 2 only if it has the processors for both.
- **Where `test` runs** is said as the check starts. Which machine it was is said once `test` ended, and in `test.log`.
- **The tests then run on that machine's system,** Linux for example, and no longer on macOS.
- **A test that fails there** fails the check, its output shown.
- **The machine failing isn't a failed check:** it's not reached, not trusted, or past its `timeout_minutes`, or your
  Emacs doesn't answer. `lib-check.sh` then ends with 3, and what passed on the commit stays recorded. `test` doesn't
  run on your machine instead. In the crew, the step `publish` asks you.
- **`LIB_CHECK_ON=local`** runs `test` on your machine for that run. To go back to it for good, take the machine out of
  the list.

## writing-style

`writing-style` is how every agent here writes its issues (`bd create`, `bd update`, notes and comments) and its
replies to you, adapted from the [Google developer documentation style guide](https://developers.google.com/style):
the answer first, "you", active voice and present tense, British spelling, code font for what you type or see.

- **Every agent:** this config's `AGENTS.md` sends every agent to it, so you don't start it yourself.
- **Issues:** the area first in the title, then the change or the problem; the problem or the goal in the
  description's first sentence; acceptance criteria an agent can check.
- **Replies read in [Telegram](telegram.md#a-crew-in-a-group):** to a message that starts with `[Telegram]`, the answer
  first, about five short lines, no tables, diagrams or canvas.
- **Not for:** commit messages, docs and code comments, which keep this repository's own style.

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
