# Agent workflow

> **Status:** working, a run starting only when you start it: there are no other triggers yet. Its own package now:
> [agent-workflow](https://github.com/smyrgeorge/agent-workflow), from its working copy in `~/dev/agent-workflow` while
> it settles (`packages.el`), built on [Agent UI](agent-ui.md) and agent-shell.

A **workflow** describes the work on an issue the way GitHub Actions does: jobs, the order they run in, which run in
parallel, and their steps. A step is a script, Lisp, a built-in, or an **agent**: an LLM in agent-shell with its own
tools, permissions and instructions. Each run has its pane, where you follow it and answer what it asks.

![A run's pane: how it stands, its branch, its flow and jobs; beside it, what its jobs run now, its agents' notes, its Log](../examples/agent-workflow.png)

Try it: `M-x +my/example-agent-workflow`, a run's pane as it runs, offline ([Examples](examples.md)).

What it is and how it works (the workflow format, agents, running, the pane, the command line) is in the package's own
docs:

- [Getting started](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/getting-started.md)
- [Workflows](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/workflows.md)
- [Agents](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/agents.md)
- [Running](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/running.md)
- [The command line](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/command-line.md)
- [Customization](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/customization.md)
- [Issue trackers](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/trackers.md)

This page is what this config adds on top of it (`config/agent-workflow.el`).

## Keys

| Key | What it does |
|---|---|
| `M-x agent-workflow-run-ticket` | Start runs on issues, each with its workflow (picked in columns, those that fit first). In a project without Beads: on a task you type |
| `M-x agent-workflow-run-task` | Start a run on a task you type: its first line its title, the rest its description |
| `M-x agent-workflow-run` | Start a workflow that takes no ticket |
| `M-x agent-workflow-list` | Every run of the project; `RET` opens its pane, `gr` reads them again, `q` closes it |
| `M-x agent-workflow-check` | Every workflow and agent of the project checked, each problem taking you to its line |

`cmd/agent-workflow` is the package's command line (its `bin/agent-workflow`), for this config's docs, scripts and
workflows ([cmd/agent-workflow](cmd.md#cmdagent-workflow)).

## Beads, its issue tracker

The package reads and writes issues through a tracker of yours. Here it's [Beads](issues.md): a project with `.beads/`
has its runs on its issues, read and written with `bd` (`config/agent-workflow/beads.el`). In a project without Beads, a
run is on a task you type (its id `task-1`, kept in its run), or a workflow's own.

On a Beads issue, a run:

- sets it in progress as it starts, and open again if it's cancelled or fails;
- writes its state in the issue's metadata (`workflow`, `workflow_run`, `workflow_state`, `workflow_jobs`) and the job
  running as a label (`job:build`);
- adds what each job said to its notes;
- closes it once its branch is merged (or its run is done in your checkout).

These writes go in the background, one after another, so Emacs never waits on `bd`. A newer run state replaces one not
written yet. Emacs quitting writes what's left first. They're made as `agent-workflow` in Beads' history
(`+my/agent-workflow-bd-actor`). The issue each run reads every 30 s, to see what you changed by hand, is read in the
background too, after the writes before it.

An agent of a run, and its scripts, run `bd` as `ISSUE/JOB` (`BEADS_ACTOR`), on the project's issues (`BEADS_DIR`: they
work in a worktree). An agent may run `bd show` without asking, and is told it reads its issue.

A workflow's `for:` names Beads' types (`bug`, `feature`, `task`, `epic`, `chore`, `decision`, `spike`, `story`,
`milestone`): another is warned about. An epic stands for its open issues.

## The issue picker

`M-x agent-workflow-run-ticket` offers the project's open issues as the [issue list](issues.md) draws them: a status
icon (blocked by an open issue: `⊘1`), a priority badge and a type icon before each, its labels as tags after
(`agent-workflow-issue-affixes-function`). An epic stands for its open issues.

## What the agent is told

Every session is told about Emacs by this config ([agent-shell](agent-shell.md)), for any agent, including the ones that
take no system prompt. Agent workflow's lines are part of that, so the package's own are off
(`agent-workflow-system-prompt`): every session is told where the `agent-workflow` skill is, and an agent of a run its
job, how it ends its step and its agent's instructions.

## Agents other than Claude Code

Claude Code takes an agent's tools and deny as its options. Another agent's permission requests are answered by the same
rules, in Claude Code's syntax, as an agent workspace's role's are (`config/agent-shell/permissions.el`,
`agent-workflow-session-rules-function`).

## The agent workspace

Workflows run beside a project's [agent workspace](agent-workspace.md) crew. Only a run on an issue one of its agents
holds is refused, saying whose it is: both would work on it. A run on no ticket takes no issue, and one on an issue no
agent holds marks it in progress, which the crew gives to no agent.

## Trust

A project's own workflows run once you trust it. The trust is Agent UI's: one per project, for its dashboards and its
workflows, kept in Doom's data folder (`agent-ui-trust-file`). `M-x agent-ui-trust-project` trusts the current project,
`M-x agent-ui-forget-project` forgets one.

## Notifications

A run that waits for you, or fails, sends a [notification](notifications.md) while Emacs isn't in front, however it was
started. Clicking it opens the run's pane. Its agents' sessions don't notify on their own (a turn over, a permission, a
question): their run says what needs you.

| Key | Action |
|---|---|
| `SPC t N` | Turn one kind of notification on or off: this one is `agent-workflow-needs-you` |

## This config's own

This config has three workflows of its own in `.agent-workflow/`, samples to start a project's from. They take no ticket
(`ticket: false`). They run once you trust this config (`M-x agent-ui-trust-project` in it, or asked as one first runs).

| Key | Action |
|---|---|
| `M-x agent-workflow-run` | Pick one and start it |
| `cmd/agent-workflow run --workflow screenshots` | Start screenshots from the shell |
| `cmd/agent-workflow run --workflow github` | Start github from the shell |
| `cmd/agent-workflow run --workflow leaks` | Start leaks from the shell (`--input pushed=20`: more pushed commits) |
| `cmd/agent-workflow dry-run screenshots` | What it would do, nothing run |

| Workflow | Jobs |
|---|---|
| screenshots | **capture**: its script takes the examples' screenshots again (`.agent-workflow/scripts/screenshots.sh`), then the `screenshots` agent looks at each changed one, commits the good ones and fixes what makes a wrong one so; those are taken again (`screenshots-retake.sh`) and looked at again. **review** (changes: capture again). **merge** |
| github | Runs in your checkout (`runs-in: checkout`). **check**: gh is logged in and your checkout is on main (`.agent-workflow/scripts/github-check.sh`). **all-green**, after it: push your main (`github-push.sh`), then watch its GitHub Actions until they're done (`github-watch.sh`) |
| leaks | Runs in your checkout. **audit**: a script scans your last commits and your Beads (`.agent-workflow/scripts/leaks-scan.py`; a credential fails the run there), then the `leaks` agent reads each. **fix**: the `leaks-fix` agent makes each leak up, `leaks-rewrite.py` rewrites what isn't pushed, the scan checks again. **history**, if some is pushed: it asks you. **rewrite**: if you said so, the pushed history rewritten and force-pushed |

**screenshots:**

- On macOS, Emacs needs the Screen Recording permission. Without it, the script breaks and the run asks you.
- The `screenshots` agent (`.agent-workflow/agents/`) may read, look at images, edit, run the tests and commit. A
  wrong screenshot, it fixes where it goes wrong (its example, the screenshots' driver, the config), a commit each, and
  lists it in `.agent-shell/screenshots-retake`. It never takes the screenshots itself.
- The retake step takes again only those listed, and the agent looks at them. Still wrong, it fixes and lists them
  again, 3 rounds at most; then the run asks you. One it can't fix stays out, said in its notes.

**github:**

- It needs gh, logged in (`brew install gh`, `gh auth login`). Without it, the run fails at once (✗ failed) and says
  why. It fails the same way when your checkout isn't on main.
- It starts once your checkout has no uncommitted changes.
- The push sends your main's HEAD, so your own commits go too.
- When an Action fails, the `ci` agent reads its logs, fixes the code or its test, and commits on your main. The
  all-green job then runs again from its push (`retry-from`), 5 times at most.
- The `ci` agent may read, edit, run the tests and commit. It commits only the files it changed, since your checkout may
  have yours. It never pushes (the script does), and never runs the Actions again.
- With nothing to push (origin has your main already), it watches the Actions of origin's main. If they're done already,
  their verdict comes at once.
- If none show up within 5 minutes, it says so and goes on only when none was to run: the commit's message asks GitHub
  to skip them (`[skip ci]`...), or none of its `.github/workflows/` runs on a push. Otherwise GitHub didn't start one
  that should have run, and the run asks you, rather than passing with nothing checked.
- The run asks you when a run is cancelled on GitHub, when a push is refused (origin has commits you don't), when your
  checkout is off main at a push, or when no Actions run started for a push that should have started one.

Its scripts read these from Emacs's environment (`(setenv "GITHUB_POLL" "60")`):

| Variable | Default | What |
|---|---|---|
| `GITHUB_REMOTE` | `origin` | Where it pushes |
| `GITHUB_POLL` | 30 | Seconds between looks at the Actions |
| `GITHUB_APPEAR` | 300 | Seconds a pushed commit's Actions have to show up |
| `GITHUB_LOG_LINES` | 150 | How many of a failed job's last lines the agent gets |


**leaks:**

The repository is public, and so are its Beads issues if their Dolt remote is: anything pushed is anyone's, forever.
leaks audits your commits and issues before you push them, and makes up what mustn't be there.

- It audits the commits not pushed yet (ahead of your main's upstream, else `origin/main`; nothing pushed: all of
  them), then the last few pushed before them: 5 by default, its `pushed` input (asked as it starts; 0: none).
- It audits Beads too: every text of its database (issues, comments, config), now and every version it has had
  (Dolt's history), each said pushed to its Dolt remote or not. Not the tables Dolt ignores (events, wisps): they're
  never pushed. It needs the `dolt` command. This config's git hook pushes Beads with each of your commits
  (`.beads/hooks/post-commit`; `BEADS_NO_COMMIT_SYNC=1`: not), so an issue's leak is on its remote once you commit.
- The scan looks for credentials first: tokens and keys by their shape (GitHub, Google, Anthropic, OpenAI, Slack,
  Telegram bots, AWS...), a password, secret or token given a value, a URL with a password, a private key, a file
  that holds them (`.authinfo`, `.netrc`, `.env`, lieer's credentials). Then personal data: an address other than
  yours, a commit's author not you, a phone number, an IBAN, a card's number, mail files, and each image added (for
  the agent to look at).
- **A credential fails the run at once** (✗ failed, with a notification while Emacs isn't in front), before any agent
  reads it: revoke it where it's issued, then take it out. So does one the `leaks` agent finds and the scan missed.
- Yours, and never a finding: the name and address `config.el` sets, git's `user.email`, the names on your commits.
- With notmuch, the scan also watches your other addresses (notmuch's `user.other_email`) and their domain, and the full
  names of the people you mail. Their list stays on your machine, never in the repository.
- The `leaks` agent reads the scan's report, every commit (its message, its diff, its images) and the issues changed
  since the oldest of them. It finds what has no pattern: a first name, a mail's subject or attachment in a test, a
  screenshot showing your inbox. It may only read: no edits, no commits, no web.

What it finds is then fixed, as you would by hand:

- The `leaks-fix` agent makes up each leak: a list of replacements (`.agent-shell/leaks/replace.json`: each leak as
  written, and a made-up name, address, path or text), checked against the tests of every file it changes. What isn't
  a leak goes in your `leaks-allow`. It never commits, rewrites or pushes.
- A script then rewrites what isn't pushed (`leaks-rewrite.py local`). Your commits not pushed get every replacement,
  in their files and messages, each still changing only what it did. What they had from pushed commits is made up in
  one commit put first, after `origin/main`. Beads' commits not pushed get the same, and its text now.
- Everything is verified before main moves: every commit's author, dates and parents kept, its files and message changed
  only by the replacements, no leak left. Your checkout is left clean.
- Your other branches holding a commit main's rewrite replaced move with it (an agent's resting branch, an issue's): one
  at such a commit to its rewrite; one with commits of its own after, those rebased onto it. One checked out in a
  worktree moves there, unless it has changes not committed. One whose rebase conflicts, or with such changes, is left
  as it was: the run's log names each branch, moved, rebased or skipped and why.
- The scan then checks again. A finding left in what isn't pushed goes back to the agent, then the rewrite and the check
  run again, twice at most; then the run asks you.
- It edits your checkout, so the fix starts once you have no changes not committed.

Some of it pushed already (in your commits on GitHub, on Beads' Dolt remote): the run asks you.

| Answer | What happens |
|---|---|
| Rewrite and force-push | Beads' whole history, then main from the first commit holding one, rewritten and verified (the commit put first dropped: nothing left to fix), each force-pushed (git with a lease). Every commit after gets a new id; other clones must reset |
| Keep the pushed history | What's pushed stays as it is. What isn't is fixed already |

- Before anything is rewritten, what it was is kept: `refs/backup/leaks/STAMP/` (main, origin's main, and each branch
  moved with it under `heads/`), and a copy of Beads' database in `.agent-shell/leaks/backup/STAMP/`.
- Your other branches move with main here too, as after the rewrite of what isn't pushed.
- Stopped between a rewrite and its push (Dolt busy, a push refused), the run asks you; **Go on** runs it again, and it
  pushes what it rewrote, if the remote is still where the backup saw it (else it stops, and the push is yours). Until
  then, don't commit here: your commit's hook runs `bd sync`, whose pull would bring Beads' old history back.
- A force-push doesn't unpublish: GitHub keeps serving the old commits by their id until its support purges them, and a
  fork keeps its own copy. Other remote branches holding the old history are named in the run's log, to delete.

Two files of yours, in `.agent-shell/` (kept out of git), a regexp a line, `#` a comment:

| File | What |
|---|---|
| `.agent-shell/leaks-watch` | Words never to publish: a colleague's name, a client's, an internal host. Each found is a finding |
| `.agent-shell/leaks-allow` | Findings you've looked at: one whose value matches is dropped |

## Files

| File | What it is |
|---|---|
| `packages.el` | The `agent-workflow` package, from `~/dev/agent-workflow` |
| `config/agent-workflow.el` | This config's layer over it: settings, hooks, keys |
| `config/agent-workflow/beads.el` | Beads as its issue tracker; the picker's look |
| `config/agent-workflow/context.el` | What an agent of a run is told |
| `config/agent-workflow/crew.el` | No run on an issue an agent of the agent workspace's crew holds |
| `cmd/agent-workflow` | The package's command line (its `bin/agent-workflow`), for this config's docs and scripts |
| `.agent-workflow/` | This config's own workflows, agents and scripts |
| `config/notify/agent-workflow.el` | Its notifications |
| `tests/unit/test-agent-workflow-config.el` | Tests of this config's layer and its own workflows (the package has its own) |
| `tests/unit/test-agent-workflow-beads.el` | Tests of Beads as its tracker (the real `bd`, and a stand-in) |
