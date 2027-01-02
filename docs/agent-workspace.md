# Agent workspace

> **Status:** being built. Its own package now: [agent-workspace](https://github.com/smyrgeorge/agent-workspace), from
> its working copy in `~/dev/agent-workspace` while it settles (`packages.el`), built on [Agent UI](agent-ui.md) and
> agent-shell. For now, events from outside are off ([The inbox](#the-inbox)).

Several coding agents work on one project at once, as a **crew**. Each has a name, a role and a colour, and works in its
own git worktree, so agents don't get in each other's way or touch your checkout. The crew's coordinator, code and no
agent, gives them the project's ready [issues](issues.md) and moves each to its next step. They ask each other
questions, as their roles say. One app shows the issues, a stage with a pane per agent, and an Activity panel: the crew
talking to you, and all it does.

![The crew's app: the issues and the minimap, the stage, the Activity panel](../examples/agent-workspace.png)

Try it: `M-x +my/example-agent-workspace`, a crew of three stand-in agents, offline ([Examples](examples.md)).

What it is and how it works (the app and its keys, agents and their branches, roles and crews, loops, handing work on,
the inbox, the command line) is in the package's own docs:

- [Getting started](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/getting-started.md)
- [The app](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/the-app.md): the issues, the stage, the
  crew's pulse, every key, the minimap, the Activity panel, raised hands, the branches to merge
- [Agents](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md): making one, its worktree, its
  states, its branches, its panels, the saved crew
- [Roles and crews](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/roles.md)
- [Working together](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md): loops, work
  handed on through issues, agents asking each other, the lead, the inbox
- [The command line](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/command-line.md)
- [Customization](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/customization.md)

This page is what this config adds on top of it (`config/agent-workspace.el`).

## Keys

| Key | Action |
|---|---|
| `SPC o w` | Open the project's crew, in a workspace of its own, `crew · doom` (outside a project, it asks which) |
| `SPC TAB d` (in its workspace) | Close the crew at once, as `Q` |
| `SPC m w` + a key (`C-c w` in insert state) | In an agent's session: the app's key, for this agent |
| `SPC m w ]` / `SPC m w [` | In an agent's session: the next / previous agent |
| `M-]` / `M-[` | Anywhere in the app, an agent's session too (insert state as well): the next / previous agent on the stage. Elsewhere the next / previous buffer as always; in a terminal neither (`SPC m w ]` / `[` there) |
| `` M-` `` | Anywhere in the app: the agent you were on before; again, back |
| `M-*` | Anywhere in the app, an agent's session too (insert state as well), in a terminal too: the next [favourite](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/the-app.md#favourites); again, the one after |
| `*` (on an agent's bar), `SPC m w *` (in its session) | Mark the agent a favourite, first on the stage, or unmark it. The lead is one until you mark or unmark one |
| `M-x +my/example-agent-workspace` | Try it: three offline agents |

The app opens in a workspace of its own, one of Doom's. The package binds its keys in its buffers as plain Emacs keys
([The app's keys](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/the-app.md#keys)). This config binds them
in evil's normal and motion states too, over evil's own: `c` makes an agent rather than change text, `q` leaves the app
rather than record a macro, and `j` / `k` go from issue to issue and from agent to agent.

The Activity panel's compose line is typed in insert state, and opens in it:

| Key | Action |
|---|---|
| `RET` (normal or insert state) | Send |
| `M-p` / `M-n` (normal or insert state) | Your previous / next message |
| `TAB` (insert state) | Complete a `#` name, role or `all` |
| `q` / `Q` (normal state) | Leave / close the app, as anywhere in it |

## What the agent is told

Every session is told about Emacs by this config ([Your agent](agent-shell.md)), for any agent, including the ones that
take no system prompt (`config/agent-shell/context.el`). A crew's agent's lines are part of that, so the package's own
system prompt is off (`agent-workspace-system-prompt`): who the agent is and how it works in its crew, the project's
roles and how it hands an issue on, where [the package's skill](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/getting-started.md#the-skill)
on how a crew works is, its crew and how to message, then its role's instructions.

## Agents other than Claude Code

Claude Code takes a role's tools and deny as its options. Another agent's permission requests are answered by the same
rules, in Claude Code's syntax, as an agent workflow's are (`config/agent-shell/permissions.el`,
`agent-workspace-session-rules-function`):

- one matching a `deny` rule is refused; else one matching a `tools` rule is allowed; else it's asked of you;
- a command line is matched by its commands: `a && b` is allowed if each is, and refused if any is. One with a command
  inside (`$(...)`) is asked;
- this is weaker than Claude Code's: nothing is hidden from the agent, and in a mode that asks nothing, nothing is
  refused.

## Issues, for the crew's agents

Only the crew's commands move an issue: `agent-workspace finish`, `take` and `repository`. Every role but the lead's is
[denied](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/roles.md#issues-moved-by-the-crews-commands-alone)
`bd close`, `bd label`, `bd update --claim` and the other `bd` commands that change an issue's labels, status or assignee.
This project's `AGENTS.md`, and the guide on Beads its sessions start with (`scripts/beads-prime.sh`), say the same. Your
shell, your keys, and an agent outside the crew use `bd` as before.

## No crew here

A project that isn't a git repository, or has no commit yet, can't have a crew. `SPC o w` there says so and offers a
terminal with `git init` typed in it (`git add -A && git commit -m 'First commit'` when there's no commit yet). Run it
(`RET`), then `SPC o w` again.

## Beads

The crew's issues are the project's [Beads](issues.md) issues.

- `I` (an agent's issue) opens it in Beads' issue view. `RET` on an issue in the list reads it below the list, in the
  app (`o` moves it to the stage's place and back, `q` closes it); `e` there opens it in Beads' issue view, to edit it.
- The issue list draws each issue's type as the [issue list](issues.md#the-list) does: its icon in its colour, its
  first letter in a terminal (`config/beads/look.el`).
- Under WAITING FOR YOU, each step's badge has a colour of the theme's: yellow, orange, violet, green, and teal for
  `to do`.

## This project's crew

[Scaling](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#scaling) is on here, as it is by
default. The committed crew, `.agent-workspace/crew.json`, is where it starts: one agent, the lead, ada. The lead keeps
its name, its role and its conversation, and always stays. Scaling adds
[workers](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#workers) when issues wait and no worker
is free, and removes each again once it has been idle for long enough. A worker takes the next ready issue, whatever its
role: it builds one, then reviews another, in a fresh session each time.

- Up to 7 workers with the lead (`max_agents` is 8), and at most 3 at once in one role (`max_per_role`): the
  default limits.
- The last place is kept for a role with no worker busy: with builds waiting, a review still gets a worker at once.
- An issue that waits for a limit says which in the flow's pane.

Workers are added sooner here than by default; the options not named here are at their defaults:

| Option | Here | Default | What it does |
|---|---|---|---|
| `add_after_minutes` | 5 | 10 | How long a role's issues wait before one more worker is added for it. Its first comes at once |

- **An idle worker goes after 1 minute,** the last one too: the defaults of `down_to_one_after_minutes` and
  `down_to_zero_after_minutes`. It has nothing worth keeping, as its next issue starts it in a fresh session. To keep
  idle ones longer, set either under `scaling` in `.agent-workspace/crew.json`.
- **Builders come sooner:** a role's own options are under `roles`. The builder's `add_after_minutes` is 2: issues
  to build wait 2 minutes for one more worker, up to the default limit of 3 building at once.
- **Turn it off for everyone:** set `"enabled": false` under `scaling`, in the `settings` of
  `.agent-workspace/crew.json`.
- **Turn it off on your machine alone:** add `"scaling": {"enabled": false}` to the `settings` of your own
  `.agent-shell/agent-workspace/crew.json`. Yours wins.
- Press `gR` in the app after an edit of either file: the crew reads them only then, and as it opens.
- **With scaling off, nobody builds, reviews or investigates** until you add a worker (`c`, then Worker, in the app). The
  workers scaling added before stay.
- Your own `crew.json` keeps the agents it has: one that's no longer in the committed crew stays in yours until scaling
  removes it or you forget it.

The options, what scaling adds and removes, and pinning an agent to keep it are in the
[package's docs](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#scaling).

## This project's builder

Every change, to this config or to the agent libraries (Agent UI, Agent workflow, Agent workspace, Agent workspace
Telegram, in `~/dev`: [agent-libraries](ai-agents.md#agent-libraries)), is built by a builder,
`.agent-workspace/roles/builder.md`, then reviewed by [the reviewer](#this-projects-reviewer), and merged or pushed
[with no agent](#once-its-approved). It takes the package's builder's place. A free [worker](#this-projects-crew) is
given the next ready `build` issue as the builder. How many build at once is [scaling](#this-projects-crew)'s to say: no
role file here has a limit.

- It makes the change with its tests (a fix with a test that fails without it, a feature with its doc), commits it in
  small commits, and reviews its own diff against the issue: bugs first, then what's missing, then what could be simpler.
- For this config, it works on its branch and runs the tests that cover the change (`tests/run.sh unit NAME`), which it
  names in its notes. The whole suite runs once the change is approved, on the merged code.
- For a library, it works in its own worktree of it: its role lists the five as its
  [repositories](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/roles.md#other-repositories), each
  selected by its label. An issue labelled `agent-ui` gets it a worktree of `~/dev/agent-ui` on the issue's branch, in
  `.agent-shell/repositories/NAME/agent-ui`, NAME the agent's. It runs the
  [quick check](ai-agents.md#agent-libraries) on its commit (`scripts/lib-check.sh NAME --quick`): the tests that cover
  the change, which it names in its notes. The full check runs at the step `publish`.
- An issue that changes both keeps both, under the one issue.
- Then it hands the issue to the reviewer, with everything committed and what it started in the background stopped, and
  ends its turn.
- An issue returned, by the reviewer or by a step that failed after it, goes to the first builder free, not always the
  one who built it. Its notes say what to change. The builder adds commits on top of those reviewed.
- It can't merge into your checkout, run `scripts/lib-push.sh` or `scripts/config-reload.sh`, or push: its role denies
  them. `~/dev` stays yours: it never edits there, nor in `~/.cache/agent-libraries/`, where `lib-check.sh` records what
  it passed on.
- Git in its worktrees of the libraries is allowed one subcommand at a time (`git -C WORKTREE commit`), a rebase only on
  `origin/main` or on the branch `~/dev/NAME` is on (`{branch:NAME}` in its role, as its session starts): a `*` before
  the subcommand would allow git's `-c`, which runs anything without asking. Everything else it runs is checked first,
  as any agent's.

## This project's reviewer

The reviewer, `.agent-workspace/roles/reviewer.md`, starts from the package's. Any free [worker](#this-projects-crew) is
given a ready `review` issue as the reviewer, in a fresh session. It checks a change against its issue, then approves it
or returns it to the builders, without asking you. It can't edit files, and it doesn't merge, push or load anything: its
role denies it. What it approves goes on [with no agent](#once-its-approved).

- It looks at the checks first:
  - for this config, the builder's notes name the tests that cover the change. The whole suite runs later, on the merged
    code.
  - for a library, the quick check passed on its commit, as recorded with the test files it ran. The reviewer judges
    whether they cover the change. With no pass recorded, it runs the quick check. The full one runs later, at
    `publish`.
- Only a real problem returns an issue: a bug, an acceptance criterion that isn't met, a missing test or doc, or a
  failing check. A matter of taste goes in the issue's notes, and the change is approved.
- Its notes say which commit it reviewed. A return says what to change and why too. The next review covers what changed
  since then. After two returns of an issue, it asks you instead of returning it a third time.

Both read the libraries' skill and run the scripts from your main checkout. A change to a role reaches a worker with its
next issue, and the session it's in as that starts again (`r`). The [lead](#this-projects-lead) changes nothing itself:
a change you give it goes to a builder, through an issue.

## This project's investigator

The investigator, `.agent-workspace/roles/investigator.md`, is the package's starter with one thing more: how one
investigation leads to several fixes, each an issue that waits for your OK ([investigate](#investigate)). It finds a
fault's cause and writes it into the issue. It can't edit files.

The file starts as a copy of the starter's, but for how it hands its issue on: that's the flow's. A test checks the
rest, as for the [lead](#this-projects-lead).

## This project's planner

The planner, `.agent-workspace/roles/planner.md`, takes the place of the package's. It does the step `plan` of the flow
[build](#build), where it turns a rough issue into one a builder can work from alone. It can't edit files.
A free [worker](#this-projects-crew) is given it, as any other.

- It reads the issue and the code it touches, then rewrites the title, the description, the design and the acceptance
  criteria. Your own words stay in the issue, unchanged, under "Original request".
- It adds the library's label when the issue changes an agent library.
- The issue is clear: it goes to a builder, without asking you.
- A decision is yours: it raises its hand and asks. It adds no scope and fills no gap with a guess. The issue stays at
  `plan` until you answer.
- The issue is too big for one branch, an epic say: it proposes a split. Once you agree, it files each part at `build`,
  linked and in the order they need, and closes the original.

Its tools and denied tools are the starter's. Its instructions are its own: the starter's split an epic into children,
outside any flow. A test fails when the starter's change, as for the [lead](#this-projects-lead).

## This project's lead

This config's lead, `.agent-workspace/roles/lead.md`, is the package's starter lead, which acts on the
[`stuck-on-issue` monitor](#this-projects-monitors)'s reports of a stalled agent without waiting for your word, with
one thing more: its answer on one reaches you in Telegram while you're away. Everything else it does only when you say
so, as the starter's does.

- Only a message from the `stuck-on-issue` monitor about a stalled agent. Not one another agent sends or passes on, not
  another monitor's, not a stall it notices itself.
- Without asking, it checks the agent (its state, its command and how long it has run against its usual time, the crew's
  and the Activity panel's logs), and nudges it: a message saying what looks wrong and what to do, steered into its turn
  when it's in one.
- It stops the agent's command when it's clearly hung: running more than 3 times its usual time, with no output
  meanwhile. It kills that command's process only, never the agent's session, then tells the agent it was stopped and
  why.
- It always tells you what it found and what it did: in Telegram while you're away.
- Resetting an agent, putting it to sleep or waking it, giving or taking an issue, or anything else waits for your
  word.
- Its tools are the starter lead's, `ps`, `pgrep`, `lsof` and `kill` among them. Editing stays denied.

The file starts as a copy of the starter's, without its rule on moving a crew to flows (done here). Asked to move an
issue on or back, it uses `cmd/agent-workspace move`, by an outcome of the issue's step, never its labels. A test checks
that it keeps every other line, tool and denied tool of the starter's. When the starter lead changes, that test fails
until its change is brought into this file by hand.

## This project's flows

Two [flows](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#flows), in
`.agent-workspace/flows/`, for this config's issues and the agent libraries': `build`, for a change, and `investigate`,
for a fault whose cause isn't known.

The crew's issues move by these alone. An agent given an issue in no flow (no `flow:` label) doesn't start on it: it
leaves it as it is and tells you. Give the issue the labels of a flow's step, and it goes on from there.

### build

A step has
[what's inside it](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#whats-inside-a-step):
its agent's commands say which part it's in, with nothing to report.

| Step | Whose | Its outcomes | The parts |
|---|---|---|---|
| `open` | Yours | You open the fix: on to `build` | |
| `plan` | A planner's | `clear`: on to `build`. `split`: its parts are filed at `build`, and the issue closes | |
| `build` | A builder's | Done: on to `review` | `check` (`scripts/lib-check.sh`) |
| `review` | The reviewer's | `approved`: on to `publish`. `changes`: back to `build`, to the first builder free | `check` (`scripts/lib-check.sh`) |
| `publish` | Nobody's: runs `scripts/flow-publish.sh` | Done: on to `merge`. Failed: back to `build` | |
| `merge` | Nobody's: merges the branch, once `tests/run.sh all` passes on the merge | Done: on to `load`. Failed: back to `build` | |
| `load` | Nobody's: runs `scripts/flow-load.sh` | Done: the issue closes. Failed: back to `build` | |

- A fix found by an investigation starts at `open`, `blocked`, and is given to no builder. The flow's pane lists it
  under "Waiting for you". Press `x` on it to open it: it goes to a builder next, never to `plan`.
- An issue filed to be built starts at `plan` or at `build`, as whoever files it chooses:
  - at `build` when it's complete: a builder can work from it alone. It waits for nobody. Agent UI's bug reports start
    there.
  - at `plan` when it's a rough idea, it looks too big for one branch, or nobody has read the code yet. A
    [planner](#this-projects-planner) completes it first. With no worker free, [scaling](#this-projects-crew) adds
    one.
- Such an issue has the labels `build` (or `plan`) and `flow:build`, and the library's when it changes one (`agent-ui`,
  `agent-workflow`, `agent-workspace`, `agent-workspace-telegram`, `agent-workspace-remote`, `agent-panel`). The
  library's label is no role's: it stays on the issue through every step and gets the builder and the reviewer their
  worktrees. Without `build` or `plan`, the issue is given to no agent.
- The issue reader's Flow section lists the parts with how long each took, a check that failed and ran again both times.
  The flow's bar, on the app's stage, shows once the file is there.

#### Once it's approved

The crew's
[coordinator](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#a-step-that-code-does)
does the last three steps itself, in your main checkout, for several issues at once when they
[don't get in each other's way](#several-issues-at-once):

1. **`publish`:** each agent library the issue changed is pushed to its GitHub's `main`, `~/dev/NAME` moved to it, and
   loaded into your Emacs. With `~/dev/NAME` on another branch (you build a big change there), it lands on that branch
   and is loaded, and nothing is pushed: you merge that branch into `main` and push it when it's complete. If that
   branch or `main` moved meanwhile, the change is rebased and checked again first. The libraries go first because this
   config's tests load them from `~/dev`. See [agent-libraries](ai-agents.md#agent-libraries).
2. **`merge`:** the issue's branch is merged into `main` in your checkout, once the whole suite passes on the merged
   code, tried in a worktree of its own. It's never pushed: that's yours.
3. **`load`:** the merge is loaded into your Emacs ([Reloading the config](config-reload.md)). The step's log says what
   waits for a restart, which is yours too.

- An issue that changes only this config passes `publish`, and one that changes only a library passes `merge` and
  `load`: there's nothing to do there.
- **A step that fails** sends the issue back to `build`, with what failed in its notes: a check, a conflict, the suite,
  a file that doesn't load. What the steps before it did stays: a library already pushed is fixed with commits on top.
  The third time the same step fails for an issue, you're asked.
- **You're asked** in the Activity panel when it isn't the change's fault: uncommitted changes in `~/dev/NAME` or in the
  merge's way, no network, no Docker, the [tests' other machine](ai-agents.md#the-tests-on-another-machine) failing.
  `Try again` runs the step again.
- **The first time, and after each change of `build.yml`,** you're asked before a step runs what the file names: `Run
  it` trusts the file as it is.
- Each command's output is in `.agent-shell/agent-workspace/steps/ISSUE.STEP.log`.

#### Several issues at once

Each repository has its own queue, so a change waits only for those that touch the same code. Up to 4 steps run at once.

| Step | Waits for |
|---|---|
| `publish` | Steps on the same libraries, on those they're built on, or on those built on them, and a merge whose suite runs. With no library changed: nothing |
| `merge` | Another merge, a `load`, and every publish of a library, as its suite loads the libraries. With nothing to merge: nothing |
| `load` | A merge, or another `load` |

- So `agent-workflow` and `agent-workspace` are published side by side, `agent-workspace` and `agent-workspace-remote`
  one after the other.
- The full checks of two publishes [take turns](ai-agents.md#agent-libraries), unless their tests run on
  [another machine](ai-agents.md#the-tests-on-another-machine). Their loads into your Emacs
  always do. The log of the one that waits says for which.
- The [flow's pane](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/the-app.md#the-coordinator-in-the-flows-pane)
  names the issue that a waiting one waits for.
- `crew.json` has the limit and what each repository's tests read, under `coordinator`: `steps_at_once` and `reads`
  ([its options](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#the-coordinators-options)).
  After an edit, `gR` in the app reads it.

#### Several issues with one check

Issues that wait at `publish` for the same library, or at `merge`, go together, up to 4 (`batch` in `build.yml`). So the
long part runs once for all of them: a library's full check, or the whole suite.

- **`publish`** puts their branches on top of each other, checks the result, pushes it and loads it once. Each issue's
  branch then points at its own last commit in the library.
- **`merge`** gives each issue a merge commit of its own, then runs the suite once. `load` is done for each issue, with
  its own files.
- An issue never waits for others to come: alone, it goes at once.
- **When it fails,** each half is tried again, down to one issue alone. Only an issue that fails alone goes back to
  `build`. Until then, its branch has no commit of another issue.
- The step's log names each issue, and what was published for it.

### investigate

| Step | Whose | Its outcomes |
|---|---|---|
| `investigate` | The investigator's | `fix`: its fixes are filed at `open` of `build`, and the investigation closes. `nothing`: it closes |

- A new investigation has the labels `investigation` (or `incident`) and `flow:investigate`.
  A free [worker](#this-projects-crew) is given it, as the investigator.
- The investigator files an issue for each separate piece of work, linked to the investigation, and tells you which
  wait for you.

## This project's monitors

A [monitor](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) acts on the crew by itself, when
something happens to an agent or on a schedule. Every crew has the package's three
[starters](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md#the-starters), `stuck-on-issue`,
`idle-too-long` and `stuck-on-leftover`, and this project adds one of its own, in `.agent-workspace/monitors/`:

| Monitor | When | What it does |
|---|---|---|
| `stuck-on-issue` (a starter) | An agent holding an issue has shown no progress for 20 minutes (no tool call, no change of state, no commit), or its command has run 3 times as long as it usually takes | Reports it to the crew's lead, ada: the agent's name and role, its issue, the stall, the try. The lead checks the agent, nudges it or stops its hung command, and tells you ([This project's lead](#this-projects-lead)). Again every 15 minutes while the agent stays stalled, 3 times in all, then you're told |
| `beads-too-big` | Every 30 minutes, if the Beads database's journal is 150 MB or more | Cleans up the project's Beads database with `bd gc --skip-decay --full`, so that `bd` answers faster: every issue and the whole history stay. Not while an agent works (or waits on its background work) or a `bd` command runs: then it tries again the next time. The Activity panel says the size before and after, or why it failed; with nothing to do, nothing: its firing is only in the crew's log |
| `stuck-on-leftover` (a starter) | A worker, its loop on, holding no issue, its turn over, has waited 5 minutes on something it left running in the background (a command, a watcher): it's given no issue until it's stopped | Asks the agent to stop it unless it's still needed, and say which. Again once it has waited 5 minutes after the turn that ask starts, 10 minutes apart at the soonest, 3 times in all; then you're told, and it's asked no more until it rests. It never stops a process itself |
| `idle-too-long` (a starter) | The lead or the scribe (the roles with no labels, never given an issue by themselves) has been at the desk or done for 10 minutes since its last turn ended | Starts it again, fresh, as `r` does: its worktree, branch and issue stay, its conversation goes, so its next turn doesn't read a long one again. The Activity panel (and the Telegram Activity topic) says it: `ada started again, fresh: 10m idle`. Not while its hand is raised, an event or a prompt is queued for it, it waits on its background work or its prompt has text typed in it: then it waits for its next rest |

A file of a starter's name in `.agent-workspace/monitors/` changes it for the team (`:extends t` and only the keys to
change), replaces it, or turns it off (`:off t`); one in `.agent-shell/agent-workspace/monitors/`, for you alone
([A file of the same name](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md#a-file-of-the-same-name)).

The starters run without asking: they're the package's own. A monitor's file comes from the repository and makes the
crew act, so it runs only once you trust it. Until then the Activity panel says it isn't run.

| Command | What it does |
|---|---|
| `M-x agent-workspace-trust-monitor` | Pick a monitor not trusted yet: `y` lets it run (until its file changes), `v` shows its file first |
| `M-x agent-workspace-monitor-pause` | Pause a monitor; it stays paused after a restart |
| `M-x agent-workspace-monitor-resume` | Resume a paused monitor |

The crew's app shows the monitors in a bar on the stage, after the pulse's
([The monitors](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/the-app.md#the-monitors)).

## Test suites at once

The crew's agents run at most 2 heavy test suites at once, so your machine stays usable: the full
`scripts/lib-check.sh` and `tests/run.sh all`. A third waits, saying who holds the places, and starts once one is free.
A suite that ends or is killed gives its place back.

- The limit is `max_test_suites` in `crew.json`'s settings (`"settings": {"scaling": {"max_test_suites": 2}}`), yours
  in `.agent-shell/agent-workspace/` over the project's in `.agent-workspace/`, or
  `agent-workspace-scaling-max-test-suites` in your `config.el`. After an edit of `crew.json`, `gR` in the app reads
  it.
- One full `lib-check.sh` still runs its tests on your machine at a time, the others in the order they arrived. One
  waiting for that holds no place.
- A quick one (`--quick`) takes no place, and doesn't wait for a full one.
- What you run yourself never waits for a place, and takes none. Neither do the flow's own steps
  ([publish and merge](#once-its-approved)). Of theirs, one full check or suite runs its tests on
  your machine at a time.
- `tests/run.sh` with a test's name or `unit` takes no place.

## On its worktree's files

- A file of an agent's worktree has the agent's avatar at the start of its tab, `▌A` ([Tabs per window](editor.md#tabs-per-window)).
- [Tiling](editor.md#tiling) leaves the app's frame alone: its stage arranges itself. Tiling neither redirects what's
  shown there, nor evens its panes, nor closes a pane with its last tab.
- A file opened from the app goes where you came from, the app left. Doom's popups set the app's rule for that aside
  when they turn on; this config keeps it among Doom's popup rules too.

## The inbox

Scripts, CI or a timer can send the crew an event, delivered when its agent is free
([The inbox](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#the-inbox)). For now,
`config.el` sets `agent-workspace-outside-events` to `nil`, so no event from outside reaches the crew:
`cmd/agent-workspace send --from ci ...` is refused, saying why. `t` turns it on. Agents still message each other.

## Notifications

While you're in another app, a [notification](notifications.md) names the agent. It comes when the agent raises its hand
("ada (builder) wants to run npm install"), finishes a turn, gets stuck, naps (its loop on, no issue ready for it), or
sends a message of its own. A click opens its crew with that agent selected. A crew's
[monitor](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) telling you something (after its
last try) comes as one too, or, while you're away, in the crew's Telegram group. The crew's own question comes as a
notification: an agent ended its turn twice with [no outcome of its
issue](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#no-outcome-reported), or a step
that no agent does [waits for you](#once-its-approved). A click opens the Activity panel, where the answers are. The
same agent's notification of one kind doesn't come again within 10 seconds, and agent-shell's own notifications leave a
crew's sessions to these.

| Key | Action |
|---|---|
| `SPC t N` | Turn each kind on or off: `agent-workspace-hand`, `agent-workspace-done`, `agent-workspace-stuck`, `agent-workspace-napping`, `agent-workspace-message`, `agent-workspace-monitor`, `agent-workspace-question` |

## cmd/agent-workspace

`cmd/agent-workspace` is the package's command line (its `bin/agent-workspace`, as Doom built it), for this config's
docs and scripts ([cmd/agent-workspace](cmd.md#cmdagent-workspace)): the same operations, replies and exit statuses.

## Files

| File | What it is |
|---|---|
| `packages.el` | The `agent-workspace` package, from `~/dev/agent-workspace` |
| `config/agent-workspace.el` | This config's layer over it: settings, keys, hooks |
| `config/agent-workspace/doom.el` | Its keys in evil's states, what a session is told, a terminal for `git init`, its rule under Doom's popups |
| `.agent-workspace/roles/builder.md` | [This project's builder](#this-projects-builder): builds every change, this config's and the agent libraries' |
| `.agent-workspace/roles/reviewer.md` | [This project's reviewer](#this-projects-reviewer): reviews a change, then approves it or returns it |
| `.agent-workspace/roles/lead.md` | [This project's lead](#this-projects-lead): the starter lead, acting on the `stuck-on-issue` monitor's reports, its answer reaching you in Telegram |
| `.agent-workspace/roles/investigator.md` | [This project's investigator](#this-projects-investigator): the starter investigator, filing each fix as an issue of its own |
| `.agent-workspace/roles/planner.md` | [This project's planner](#this-projects-planner): completes a rough issue for a builder, or splits it |
| `.agent-workspace/flows/build.yml` | [build](#build): your step, where a fix waits, then the builder's and the reviewer's, their parts, then those that no agent does |
| `.agent-workspace/flows/investigate.yml` | [investigate](#investigate): the investigator's step, its fixes sent to `build` |
| `.agent-workspace/monitors/beads-too-big.el` | [This project's monitors](#this-projects-monitors): the Beads database cleaned up when its journal has grown, while the crew is idle |
| `.agent-workspace/crew.json` | [This project's crew](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#the-projects-crew), committed: the lead, which a fresh clone starts, the layout and the settings, [scaling](#this-projects-crew)'s, [the coordinator's](#several-issues-at-once); each machine's own `.agent-shell/agent-workspace/crew.json` read over it. Written by `c`'s Save as the project's crew |
| `config/agent-shell/context.el` | What every session is told, a crew's agent's lines among them |
| `config/agent-shell/permissions.el` | Another agent's permission requests, answered by its role's rules |
| `config/beads/look.el` | An issue type's look, the issue list's too |
| `config/agent-ui.el` | An issue shown in Beads' issue view |
| `config/editor/tabs.el` | The agent's avatar on its worktree's tabs |
| `config/tiling.el` | The app's frame left alone |
| `config/notify/agent-workspace.el` | Its notifications |
| `config.el` | Events from outside off, for now |
| `cmd/agent-workspace` | The package's command line (its `bin/agent-workspace`), for this config's docs and scripts |
| `examples/agent-workspace.el` | `M-x +my/example-agent-workspace`, with its stand-in agents |
| `scripts/flow-publish.sh`, `scripts/flow-load.sh` | What the flow's steps `publish` and `load` run ([Once it's approved](#once-its-approved)) |
| `scripts/lock.sh` | Their locks: one publish at a time on a library, one load at a time into your Emacs |
| `tests/unit/test-agent-workspace-config.el` | Tests of this config's layer (the package has its own) |
| `tests/unit/test-agent-workspace-flow.el` | Tests of what comes once a change is approved, on the flow's own file |
| `tests/e2e/test-agent-workspace.el`, `tests/e2e/test-agent-workspace-sidebar.el` | The app and the crew under treemacs in a GUI Emacs, with this config |
