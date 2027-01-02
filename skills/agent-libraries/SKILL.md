---
name: agent-libraries
description: >-
  Develop and maintain agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote and
  agent-panel, the Emacs packages this Doom config loads from their working copies in ~/dev, from a session in this
  config: where a change goes (the library or this config), each library's own rules, its checks before a push
  (scripts/lib-check.sh, melpazoid clean), committing and pushing what they passed on (scripts/lib-push.sh), its Beads
  issue, bringing the change into the running Emacs (scripts/lib-reload.sh). Use when a task changes or fixes one of
  them, or something of this config that is really theirs.
---

# The agent libraries

Six Emacs packages are developed from this config, where they're used: the user opens an agent here and changes
them in their working copies, and the session here runs them.

| Library | What it is | Built on | Its layer in this config |
|---|---|---|---|
| `agent-ui` | The canvas agents show things on and ask on; `bin/agent-ui` | agent-shell | `config/agent-ui.el`, `cmd/agent-ui`, `.agent-ui/` |
| `agent-workflow` | An issue's work as jobs and steps, some an agent's, run on a pool | agent-ui, agent-shell, yaml | `config/agent-workflow.el` and `config/agent-workflow/` (its Beads tracker), `.agent-workflow/` (this config's own workflows), `cmd/agent-workflow` |
| `agent-workspace` | A crew of agents on one project, each in its worktree | agent-ui, agent-shell | `config/agent-workspace.el` and `config/agent-workspace/`, `cmd/agent-workspace` |
| `agent-workspace-telegram` | A crew in a Telegram group, through a bot Emacs runs | agent-workspace | `config/telegram.el` (YOUR AGENTS ON TELEGRAM) and `config/telegram/crew.el`, `cmd/telegram` |
| `agent-workspace-remote` | Remote machines for a crew's jobs, over SSH (being built) | agent-workspace, agent-ui | `config/agent-workspace-remote.el`, `cmd/agent-workspace-remote` |
| `agent-panel` | A session's running subagents and shells: a strip under its input, a panel of live views | agent-shell | `config/agent-panel.el` |

- **Working copies:** `~/dev/NAME`, branch `main`, `origin` its GitHub repository (`smyrgeorge/NAME`; agent-panel's
  `fpaschos/agent-panel`). `packages.el` installs each from there (`:local-repo`) when the folder exists;
  agent-workspace-remote only once its main file is there, and from nowhere else while its GitHub is empty.
- **On another branch than `main`:** the user builds a big change there, and merges it into `main` and pushes it
  themselves once it's complete. Until then every approved change of that library lands on that branch, and nothing of
  it goes to GitHub ([On another branch](#on-another-branch)). Below, BASE is the branch the working copy is on.
- **A crew's agent's own worktrees:** a builder, then a reviewer, gets a worktree of a library for an issue
  labelled with it, on the issue's branch, in `.agent-shell/repositories/AGENT/LIBRARY` of the main checkout, AGENT its
  name. It works there, never in `~/dev`: `lib-check.sh` finds its worktree by its name (`AGENT_WORKSPACE_AGENT`). Once it's
  approved, the flow's step `publish` moves `~/dev/NAME`'s BASE to what it pushed or landed ([In a crew](#in-a-crew)).
- **What Emacs loads:** straight's build folder, `~/.config/emacs/.local/straight/build-VERSION/NAME/`: links to the
  working copy's files and `.elc` compiled there. The working copy's own `.elc` (from `make`) aren't loaded. A new file
  isn't there until it's linked.
- **Each library's rules:** its `AGENTS.md` and `CONTRIBUTING.md`. Read them before changing it: its style (structs
  and plists, kebab-case keys, flat `when-let*`), its tests (`tests/NAME-AREA-tests.el`), its docs and the skills it
  ships updated with what users or agents do, no new dependency, Emacs 29.1, its commit subjects. This skill adds only
  what lies between them and this config.

## Where a change goes

- **In the library:** what any user of it would want. A bug, a feature, its docs, its skills.
- **In this config:** what is this config's. Keys, settings, Doom and its look, the Beads tracker
  (`config/agent-workflow/beads.el`), this project's workflows and agents (`.agent-workflow/`), presence and Telegram.
- **Never a workaround here for a library's bug:** fix the library.
- **The libraries use each other's public functions only** (`agent-ui-`, never `agent-ui--`). Needing another's
  internals means changing that library.
- **Several at once: agent-ui first.** The others but agent-panel are built on it, and their CI tests its latest pushed
  commit. Then agent-workflow or agent-workspace, agent-workspace-telegram and agent-workspace-remote after
  agent-workspace (they're built on it), then this config. agent-panel stands alone (agent-shell only): any time.

## Its issue: in Beads, here

- **Filed here:** this project's Beads (`bd`), labelled with the library, and `build` and `flow:build` for the
  crew to take it: `bd create ... --labels agent-workflow,build,flow:build`. One spanning several gets each library's
  label. The user may say not to open one; then don't.
- **A rough one** (an idea, too big for one branch, the code not read yet) gets `plan` in place of `build`: a planner
  completes it first, then it goes to a builder.
- **Its id stays out of the library's commits:** never in their messages. They're public repositories with their
  own history. This config's commits name it as they always do.
- **A fault whose cause isn't known** is an investigation first: the library's label, `investigation` (or `incident`)
  and `flow:investigate`. Its fixes are filed in the flow `build` at its step `open` (`flow:build,step:open`,
  `blocked`), the library's label on each, and wait there for the user's OK.
- **Closed** once the change is pushed (or landed on BASE) and in the user's Emacs.
- **Agent UI's own bug reports** (`agent-ui bug`, `b` on a component) land here too, labelled `agent-ui`, `build` and
  `flow:build`.

## Making the change

- **Where:** in your own worktree of the library when you have one (a crew's builder), else in `~/dev/NAME`.
  Never in straight's build folder: its files are links to the working copy.
- **Tests come with it.** A fix comes with a test that fails without it: make sure it does.
- **Docs and skills:** its `docs/`, `README.md` and its skills (`skills/`) change with what users or agents do. The
  skill tests check the skills' workflows and commands.
- **Upstream internals change without notice:** agent-shell's and acp's `--` functions. agent-shell's #797 removed
  `agent-shell-elicitation--clearing`, which agent-workflow's pane called, a day before it broke it.
  - Call one under `(fboundp '...)`, the older behaviour kept beside the newer.
  - Declare none: melpazoid checks a declaration against the latest file.
  - Your Emacs runs straight's agent-shell (often older); CI and MELPA run the latest. The code works with both.
- **A file calling another file's function** it doesn't require gets a `declare-function`: melpazoid compiles each
  file alone.

## The checks: `scripts/lib-check.sh NAME`

```sh
scripts/lib-check.sh agent-workflow              # every check
scripts/lib-check.sh agent-workflow --from test  # from that check on
scripts/lib-check.sh agent-ui --no-update        # its .deps/ as they are (offline)
scripts/lib-check.sh agent-ui --no-wait          # fail if another check runs
scripts/lib-check.sh agent-ui --docker           # its tests in Docker, or not at all
scripts/lib-check.sh agent-ui --link-deps        # set up your worktree's .deps/, and run no check
scripts/lib-check.sh agent-ui --quick            # only the tests that cover the change: what a builder runs
```

- **The full check** (without `--quick`) is what a push needs. In the crew, the step `publish` runs it, once for up
  to 4 issues.
  Outside the crew, run it before `lib-push.sh`.
- **The quick check** ([below](#the-quick-check---quick)) is what the crew's builder runs before handing over.

| Check | What | What it catches |
|---|---|---|
| `deps` | `make deps`, then each `.deps/` clone at its latest commit (a link to a working copy, `~/dev/agent-ui`, or to straight's repository, left as it is) | CI tests against the latest agent-shell, acp, vertico... |
| `compile` | `make compile`, a warning an error, on a Mac in Docker when it's running | The package and its tests |
| `alone` | Each package file compiled alone, as many at once as CPUs (`JOBS`), on a Mac in Docker when it's running | A function of another file without its `declare-function` |
| `lint` | `make lint` | package-lint, checkdoc (docstrings within 80 columns) |
| `test` | `make test`, on a Mac in Docker when it's running | Its tests |
| `melpazoid` | `make melpazoid` (Docker) | MELPA's review. A section "with ..." in its report is a finding. Its forward declarations, package and layout are information |

- **In order, stopping at the first that fails**, its log's end shown. But `test` and `melpazoid` run at once, as
  melpazoid needs nothing of the tests: each said as it ends, with its time; both waited for, the run failing if either
  does, each failure shown (both, when both fail).
- **Everything passes before a push**, melpazoid with no finding. Its exit status alone doesn't say: the script reads
  the report.
- **`test` on a remote machine:** when this project's `crew.json` lists one labelled `heavy`, a full check runs `test`
  there (`cmd/agent-workspace-remote run --on heavy`), its dependencies sent too. The other checks stay here, and `--quick`
  whole. The run says where as it starts, then which machine it was; so does `test.log`.
  - Exit status 3: the machine failed (not reached, not trusted, its time passed, no `make` there), or the user's Emacs,
    which reads the list, didn't answer. No check failed, and what passed on the commit stays. It isn't the change's
    fault: tell the user. `test` never runs here instead.
  - `LIB_CHECK_ON=local` runs it here, whatever the list says.
  - `make` gets no `AGENT_UI`, `EMACS`, `JOBS` or test times there: they're this machine's. It runs the tests directly,
    not in Docker (`TESTS_ON=local`), unless you ask for Docker (`--docker`, below).
- **`compile`, `alone`, and `test` on this machine, a Mac, run in Docker** when it's running, in a full check and with
  `--quick`, for `agent-ui`, `agent-workflow`, `agent-workspace` and `agent-workspace-telegram`. So does `make test`
  alone, but not `make compile`. It's their `scripts/test-docker.sh`, the same file in the four, as is
  `scripts/test.Dockerfile` (change them together). On Linux, directly.
  - Once each ended, `lib-check.sh` says where it ran, from the line that script prints (change both together):
    `test ran in Docker, on this machine (IMAGE)`.
  - Without Docker (not installed, or not running), they run on the Mac, and the check says so. Their result counts
    as usual. An `EMACS` of your own does the same.
  - The `.elc` files that `compile` makes in its container are put in the checkout, for `alone` and `test` to load.
  - `lint` runs on the Mac.
  - It takes this config's tests' image, `doom-config-tests`, when it's there, else builds the library's own.
  - `TESTS_ON=local`, before `make test` or `lib-check.sh`, runs them on the Mac. Do it for a change to what differs
    there (processes, files, sockets, the display): nothing else runs them on macOS.
  - `agent-workspace-remote`'s and `agent-panel`'s run on the Mac, as ever, and the check says why.
- **`--docker`, or `TESTS_ON=docker`:** `compile`, `alone`, and `test` run in Docker or not at all, on Linux too, in a full
  check and with `--quick`. `TESTS_ON=docker make test` does it for the tests alone. `lint` and `melpazoid` are as ever.
  - On a remote machine, `test` runs in the Docker there, which then needs only `make` and Docker. No Docker there is
    the machine's failure (exit status 3), not the change's.
  - Refused before the first check (exit status 2), saying why: Docker not installed or not running here, a library
    without `scripts/test-docker.sh` (`agent-workspace-remote`, `agent-panel`), an `EMACS` of your own, or
    `TESTS_ON=local` beside `--docker`.
  - On Linux the container runs as your user, so that the logs and the tests' times it writes are yours.
- **What it checks:** your own worktree of the library, when you're a crew's agent with one; else `~/dev/NAME`. Its
  first line says which: `agent-workflow: PATH (BRANCH COMMIT, N files changed)`.
  - A new worktree has no `.deps/` (git ignores it): the `deps` check links the working copy's into it, not cloned
    again.
- **A few tests alone,** in your worktree: set up its `.deps/` first, then name the test files, the
  library's test helper before them.

  ```sh
  scripts/lib-check.sh agent-workspace --link-deps
  make -C WORKTREE test TEST_FILES="tests/agent-workspace-test-helper.el tests/NAME-tests.el"
  ```

  - `--link-deps` runs no check, fetches and records nothing, and doesn't wait for a check that runs.
  - **Never link the whole `.deps`** (`ln -s ~/dev/NAME/.deps .deps`). Git ignores the folder, not a link: the link
    counts as uncommitted, so no pass is recorded. What writes in `.deps/` then writes in the user's own, and your
    tools refuse to remove the link.
  - Such a link there already: `--link-deps`, or a run of the checks, replaces it with a real folder, and says so.
- **It checks a commit:** commit first, then check. A check passing on a commit, nothing uncommitted before and after
  it, is recorded in `~/.cache/agent-libraries/checked/NAME/COMMIT/`. Once every check passed on the same commit, it
  says `for lib-push.sh: every check passed on COMMIT`, and `lib-push.sh` may push it.
  - A folder a commit: a check of another commit after it (another agent's, of the same library) leaves it
    passed.
  - Not recorded: uncommitted changes (`not for lib-push.sh: uncommitted changes`), the working copy changed while
    checked, `--no-update`'s deps (not CI's dependencies).
  - A `--from` run counts once the checks it skipped passed on the same commit, in a run before.
  - A check failing takes back what passed on its commit, on no other.
  - A commit's folder untouched for 30 days goes, as a check starts.
- **agent-workflow, agent-workspace, agent-workspace-telegram and agent-workspace-remote use `~/dev/agent-ui`,** or your
  worktree of agent-ui when it's on the same branch (the issue changes agent-ui too); `.deps/agent-ui` links to it. A
  change of agent-ui they need is pushed before them.
- **agent-workspace-telegram and agent-workspace-remote use `~/dev/agent-workspace` too,** likewise (`AGENT_WORKSPACE`,
  `.deps/agent-workspace`). A change of agent-workspace they need is pushed before them.
- **Timing:** agent-workflow takes about 4 to 6 minutes: `deps` to `lint` about one, then its tests (about 3) and
  melpazoid (1.5 to 5, in Docker) at once. Run it in the background, then read its output.
  - Docker shortens the tests that start programs: 8 test files of agent-workspace take 18 s there, 43 s on the Mac.
  - A late check failing: fix it. `--from compile`, `--from test` (the tests and melpazoid), or `--from melpazoid` (it
    alone, for a change that touches no code) tries the fix quicker, committed or not. Then commit it and run every
    check on that commit: a `--from` run counts only on a commit the checks it skips passed on, and the fix's commit is
    a new one.
  - Its logs: `$TMPDIR/lib-check/NAME/CHECK.log`.
- **The tests' times:** agent-workspace's and agent-workspace-telegram's `make test` starts its slowest files first and
  splits a long one, by the times of earlier runs. `lib-check.sh` keeps them in `~/.cache/agent-libraries/times/NAME`
  (`LIB_CHECK_TIMES`, given to the tests as `TEST_TIMES`), so a new worktree's run has them too.
  - `make test` without `lib-check.sh` keeps its own, in `.test-times` in the checkout.
  - A run of a few files updates theirs alone.
- **Full checks at once:** the libraries' tests time their agents, and miss when two suites run side by side.
  melpazoid's Docker runs beside them all the same: a test it makes miss is a bug to fix, in the test's timing.
  - `test` on this machine: one full check at a time, whoever starts it: you, the user, the crew's agents.
  - `test` on a remote machine: it doesn't wait for those. As many run there as the machine's `max_jobs` in `crew.json`
    (1 by default), so with 1 the tests take turns and the rest overlaps.
  - Two full checks of the same library never overlap.
  - `deps` takes turns, then copies the clones into a folder of the check's own, which the later checks read: another
    check's `deps` changes nothing under it. `melpazoid` takes turns too, the tests beside it going on.
  - A check that waits says for what, and which check has it. Those waiting go in the order they arrived.
  - `--no-wait` fails at once instead. A lock left by a check that died is taken over.
  - Run by an agent of the crew, a full check waits for one of the crew's places for test suites too, which it shares with
    `tests/run.sh all`: 2 at once (`max_test_suites`), those holding them named.
- **A test failing is a bug to fix,** in the code or in the test's timing. Never skip it, and never relax it to pass.

### The quick check: `--quick`

```sh
scripts/lib-check.sh agent-workspace --quick                # the tests that cover the change
scripts/lib-check.sh agent-workspace --quick room messages  # and these test files too
```

- **What it runs:** `compile` and `lint` at once, `alone`, then `test` with only the test files that cover the change.
  No `deps` (nothing is fetched: your worktree's `.deps/` is set up as `--link-deps` does) and no melpazoid.
- **The tests that cover the change** come from the files changed since BASE, committed or not:

  | Changed | Test files run |
  |---|---|
  | `X.el` | `tests/X-tests.el`, and those the table names |
  | `tests/X-tests.el` | Itself |
  | A test helper (`tests/*.el`) | Each one that requires it, or requires a helper that does |
  | Anything else (`bin/`, `skills/`, `starters/`, fixtures...) | Those the table names |

  - The table is `lib_tests_table`, in this config's `scripts/lib-tests.sh`. A library's new file with no test file of
    its own needs a line there.
  - Name more test files after `--quick`: a path, a name, or short (`minimap`).
- **It says** which test files it ran, for your notes, and each changed file that no test covers.
- **Its pass is recorded apart,** in `~/.cache/agent-libraries/checked/NAME/COMMIT/quick`: the test files it ran, and
  `not covered: FILE` lines. The reviewer reads it. `lib-push.sh` never takes it for a full pass.
- **It doesn't wait for a full check,** nor for a place for test suites: it runs 4 test files at once at most (`JOBS`),
  and the rest at a low priority. Two in the same worktree run one after the other. In `~/dev/NAME`, it waits as a full
  one does.
- **What it can miss:** a break elsewhere in the library. That shows at the step `publish`, after the review, and
  returns the issue to the builders. The user accepted this, so that a builder doesn't wait for every test.
- Its logs: `$TMPDIR/lib-check/NAME/quick-AGENT/CHECK.log`.

## Committing and pushing: `scripts/lib-push.sh NAME`

```sh
git -C WORKTREE add agent-workflow-pane.el tests/agent-workflow-pane-tests.el   # WORKTREE: yours, or ~/dev/NAME
git -C WORKTREE commit -m "Pane: ..."
scripts/lib-check.sh agent-workflow   # in the background: it records the commit it passed on
scripts/lib-push.sh agent-workflow    # that commit pushed, ~/dev/NAME's main moved to it, then lib-reload.sh
```

- **No asking:** once `lib-check.sh` passed on the commit, push it with `lib-push.sh`. That's the user's standing
  decision. In the crew, no agent pushes: a builder stops at `lib-check.sh NAME --quick`, and the flow checks in
  full and pushes once the reviewer approved ([In a crew](#in-a-crew)).
- **Commit, check, push, in that order,** each a command alone, never chained (`&&`, `;`, a pipe).
- **Never `git push`:** `lib-push.sh` pushes, and only when all of these hold. Else it refuses, saying why, nothing
  pushed:
  - Your worktree, when you push from one: on its branch, nothing uncommitted.
  - The working copy is on `main`, nothing uncommitted (untracked files git ignores aside). From your worktree, that's
    the user's to fix: ask them. On another branch, it lands there instead ([On another branch](#on-another-branch)); on
    a detached HEAD, it refuses.
  - For agent-workflow, agent-workspace, agent-workspace-telegram and agent-workspace-remote: the commits of the
    agent-ui they were checked against are all on its GitHub; for the last two, agent-workspace's too. Their CI tests
    them against their GitHub's. Push agent-ui first, then agent-workspace.
  - Its GitHub's `main` hasn't moved. Moved: it rebases your branch (or the working copy's `main`) on it
    (`git rebase origin/main`) and refuses: `lib-check.sh` again, on the new commit, then `lib-push.sh`. Conflicts: it
    leaves it as it was, for you to rebase (`git -C WORKTREE rebase origin/main`, fix, `add`, `rebase --continue`).
  - The working copy's `main` has no commit the pushed one hasn't: one made there, not on its GitHub, isn't lost. The
    user's: ask them.
  - `lib-check.sh` passed on that very commit, every check. A `--quick` pass isn't enough.
  - Its GitHub empty (a new library's repository, no branch yet): its first push, every commit of `main`. A GitHub
    with branches but no `main`: refused.
- **Then:** it pushes that commit (`git push origin COMMIT:main`: one made since isn't pushed), says the commits pushed,
  moves the working copy's `main` to it (`git merge --ff-only`: your branch is then in `main`), and runs
  `lib-reload.sh NAME` (`--sync`: `lib-reload.sh --sync`). Nothing to push: `main` moved to it, and the reload.
- **Exit status:** 0 pushed or landed (or nothing to) and loaded, 1 refused or failed, 2 a wrong use, 3 no Emacs to
  load it into (`lib-reload.sh NAME` once there's one).
- **Git in a library as `git -C WORKTREE …`**, from this config's folder: `git -C WORKTREE commit ...`, WORKTREE as
  your role's instructions write it (`~/` for the home folder). That's the form the crew's builders are allowed.
  `make` likewise: `make -C WORKTREE test`.
- **A commit per concern.** A fix found along the way gets its own commit; `git apply --cached` on a hunk splits a
  file between two.
- **Messages in the library's style:**
  - Subject: its area, then what's true after (`Pane: an agent's form answered there with agent-shell's forms since
    #797 too`).
  - Body: why, then what changed, then its test.
  - No Beads id.
- **This config's own changes** (its scripts, workflows, docs) are committed here only when the user asks, as this
  repository's `AGENTS.md` says.

### On another branch

`~/dev/NAME` on another branch than `main` (`feat/coordinator`, say): the same command, `scripts/lib-push.sh NAME`, lands
the commit there. It reads the branch from the working copy: back on `main`, it pushes again.

- **What it does:** moves that branch to the commit (`git merge --ff-only`), then runs `lib-reload.sh NAME`. It pushes
  nothing, neither `main` nor that branch, and says so. It doesn't ask GitHub anything.
- **What it still wants:** your worktree on its branch, nothing uncommitted there or in the working copy, and
  `lib-check.sh` passed on that very commit. The commits of agent-ui and agent-workspace needn't be on their GitHub.
- **That branch moved:** it rebases yours on it (`git rebase BASE`) and refuses: `lib-check.sh` again, on the new commit,
  then `lib-push.sh`. Conflicts: it leaves it as it was, for you to rebase (`git -C WORKTREE rebase BASE`, fix, `add`,
  `rebase --continue`).
- **Compare with BASE, not `main`:** `git -C WORKTREE diff BASE...HEAD`, `log BASE..HEAD`.
- **Never merge it into `main`, nor push it:** the user does both. Once they have merged it, `lib-push.sh` on `main`
  pushes it as any commit.
- **The working copy back on `main` with that branch not merged:** a worktree made from the branch still has its commits,
  and `lib-push.sh` would push them. `log main..HEAD` shows them: ask the user first.

## Into the user's Emacs: `scripts/lib-reload.sh NAME`

`lib-push.sh` runs it after a push or a landing. Alone, it loads the working copy as it is, pushed or not.

```sh
scripts/lib-reload.sh agent-workflow         # the working copy's code in the running Emacs
scripts/lib-reload.sh agent-workflow --sync  # and doom sync, for the next start
```

`scripts/sync.sh` runs it too, after `doom sync`, for each library it pulled, and for those built on a package or a
library that changed. `doom sync` compiles the library, so
`sync.sh` runs `lib-reload.sh NAME --note FILE` before it and `--noted FILE` after: the defaults that changed are told by
what was compiled before.

- **What it does:**
  - Makes straight's build folder match the working copy: a new file linked (its recipe's `bin/`, `skills/`...
    too), a link to a file gone removed.
  - Compiles it there with the Emacs's own program, in a process of its own.
  - Compares the library's structs with Emacs's, and loads nothing if one can't be changed in place
    ([A struct's slots changed](#a-structs-slots-changed)).
  - Loads into Emacs the files it had loaded, in its `-parts.el` order, then those it loaded on first use (agent-ui's
    types), and empties its caches.
  - Sets a `defvar` or `defcustom` whose default changed (a table's new entry, a new default) to its new one, as a
    restart would. Only if its value is still what its load gave it: a fresh Emacs loads the files before and after
    compiling to tell. It names them: `set again to its new default: agent-workspace-glyphs`.
  - Sets a `defface` whose spec changed (a new colour, a new attribute) to its new one, as `eval-defun` does. Named
    `face set again to its new spec`.
  - About 3 seconds; Emacs waits a tenth of one.
- **One load at a time,** this script's or `config-reload.sh`'s, whoever starts it: another waits, saying which it waits
  for (`LOAD_LOCK`, `~/.cache/agent-libraries/load.lock`).
- **What keeps running:** runs, crews and canvases. Their functions change, their state doesn't.
  - If the shape of a file a library saves changed: check that its saved state still reads back, or tell the user to
    restart.
- **What it keeps, its default changed:** a variable the user customized or this config sets, and one the library set
  since it loaded (its state). Named `its default changed, kept as it is`. A buffer-local one gets its new default; its
  buffers keep their own values.
- **What it keeps, its face spec changed:** a face the user customized, a theme's or this config's
  (`custom-set-faces!`), and one set with `set-face-attribute`. Named `its face spec changed, kept as it is`.
- **agent-ui changed a macro the others use:** reload them too. They're compiled against it.
- **Then check a canvas still opens:** `cmd/agent-ui show` a line of text, and see no `hidden` in its reply.
  - A crew's agent's canvas goes to the stage (its pane, when open), not a window of its own: that's not hidden.
  - agent-workflow and agent-workspace show their canvases through Agent UI's hook, `agent-ui-display-functions`,
    never by wrapping `agent-ui-display-function`.
  - A hook a mode adds as it starts (agent-workspace's `agent-workspace--mode-hooks`) isn't added by a reload:
    add a new one by hand (`add-hook` with `emacsclient --eval`).
- **`--sync`** when an autoload cookie (`;;;###autoload`) was added or changed: the next start sees it only after
  `doom sync`.
- **Never:**
  - `M-x straight-rebuild-package`: it compiles inside Emacs, which freezes.
  - `doom sync` alone: it doesn't load into the running Emacs.
  - Loading a library's `.el` from `~/dev`, or its tests, into Emacs: the tests rebind its folders.
- **Then see it work** in the user's Emacs: `emacsclient --eval`, each eval quick, nothing that waits for input.

### A struct's slots changed

A struct's accessors are compiled to fixed positions. So new code reads the records made before it in the wrong places,
and so do the running sessions' handlers the new ones. `lib-reload.sh` checks this itself, with
`config/emacs/structs.el`, before it loads anything:

- **Refused:** slots were added, removed or reordered (or the struct is gone), and Emacs holds a record of it. For
  agent-workspace, a crew is there. It loads nothing, names each struct and its slots
  (`agent-workspace-agent: added effort`), and exits with 4.
- **Loaded as usual:** no struct changed, or Emacs holds no record of one that did. A default or a docstring isn't a
  change.
- **Where it looks for records:** the variables of the agent packages and of this config, and what buffers, timers and
  processes have. After 3 seconds (`+my/structs-seconds`), it takes the record as held.
- **What to do:** nothing in the code. Tell the user to restart Emacs (`scripts/restart.sh`). Never run it yourself: it
  ends every agent's session.
- **Already compiled for that restart:** the library, and the libraries built on it, which have its slots' places
  compiled in. Until then, a file of theirs that Emacs loads for the first time comes new: restart soon.
- **The other scripts:** `lib-push.sh` exits with 4 (pushed or landed), and so does `flow-publish.sh`. `config-reload.sh`
  checks this config's own structs the same way, and `flow-load.sh` exits with 4 (nothing loaded). Run a flow's step
  again after the restart: it passes.

## In a crew

This project's builders (`.agent-workspace/roles/builder.md`) change the libraries as they change this config, and its
reviewer (`.agent-workspace/roles/reviewer.md`) reviews. An issue goes through the flow `build`: its step `build`, then
`review`, which approves it or returns it to the builders. Once approved, no agent has it: the crew's coordinator does
the steps `publish` (the libraries pushed or landed, and loaded), `merge` (this config's branch) and `load` (that merge,
in the user's Emacs), and closes it ([Steps of a flow](#steps-of-a-flow-scriptsflow-publishsh-and-scriptsflow-loadsh)).
A fix found by an investigation starts earlier, at `open`, until the user opens it, and a rough issue at `plan`, until a
planner has completed it.

- **Its labels:** the library's, `flow:build`, and its step's: `build` or `review` (or `plan`), a role's, or
  `step:publish`, `step:merge` or `step:load`, no agent's. The library's label is no role's: it stays through every
  step, and gets the builder and the reviewer their worktrees. `agent-ui` alone, without a step's label, is given to
  nobody.
- **Their worktrees:** both roles list the six libraries as their `repositories`. An issue labelled `agent-ui` gets its
  builder a worktree of `~/dev/agent-ui`, on the issue's branch, from BASE, in
  `.agent-shell/repositories/AGENT/agent-ui`, AGENT the builder's name. The issue's first prompt names it.
  - Handed over, the branch goes to the reviewer's worktree (in its own folder), the builder's removed. Only once
    the builder has ended its turn or works on another issue, nothing uncommitted there and no command running in it:
    commit everything, stop your commands, then hand over and end your turn. Until then a reviewer isn't given the
    issue: it waits, and the reviewer is given the next.
  - Returned, it goes the same way to the worktree of the builder who's given it: the first one free, not always the
    one who built it.
  - agent-workspace removes it once the issue is closed and its branch is in the library's BASE, which the step
    `publish` sees to.
- **The builder:** changes, tests, commits, runs `lib-check.sh NAME --quick`, and hands over: the commit it passed
  on, the test files it ran and the files no test covers in the notes. It doesn't run the full check. It can't push or
  load (`lib-push.sh` is denied it).
- **The reviewer:** reviews the commits, and judges whether the tests that ran cover the change. It runs
  `lib-check.sh NAME --quick` only when the commit has no pass recorded (the builder's run counts), or to run a test file
  that's missing. It doesn't run the full check. Then it approves or returns the issue. It can't edit, push or load
  (`lib-push.sh` and `lib-reload.sh` are denied it).
- **The step `publish`:** on each library of the issue, the full check, then `lib-push.sh`, which pushes (or lands on
  BASE) and loads. A conflict or a failing check returns the issue to the builders, why in its notes.
- **Several at once:** on different libraries, or the same one.
  - The step `publish` runs for several issues at once when their libraries are unrelated. The same library, or one and a
    library it's built on: one after the other ([Steps of a flow](#steps-of-a-flow-scriptsflow-publishsh-and-scriptsflow-loadsh)).
  - Their full checks take turns, in the order they arrived, unless `test` runs on a remote machine
    ([Full checks at once](#the-checks-scriptslib-checksh-name)). Quick ones don't wait.
  - Issues that wait for the same library are published together, up to 4, with one full check
    ([A batch](#a-batch-several-issues-at-once)).
  - An issue published after another on the same library: GitHub's `main` (or BASE) has moved. The step `publish` rebases
    its branch on it, runs `lib-check.sh` again, then pushes. Its commits conflicting: the issue goes back to `build`,
    and the builder who's given it rebases them.
  - `lib-check.sh` records what passed on each commit: a check of another commit of the same library leaves it passed.
- **`~/dev` is the user's:** what their Emacs loads. No agent of the crew edits there (their roles deny it); only
  `lib-push.sh` changes it, moving a library's BASE to what it pushed or landed. Uncommitted changes there, or a commit
  of its own on `main`, make `lib-push.sh` refuse: the step asks the user, whose it is to sort out.
- **An issue that changes this config too** (a library's users here: `.agent-workflow/`, `config/agent-*.el`, docs)
  stays one issue: the builder commits that part on its branch here, and the flow publishes the libraries first, then
  merges it.
- **A bug filed with `build` and a library's label** is a builder's next work: file one only when it should be fixed.
- **Their tools:**
  - The builder's: reading and editing its worktrees of the libraries (`{worktree:agent-ui}`... in its role), `make -C`
    there, `lib-check.sh`, and git there, a rule per subcommand: status, diff, log, show, add, commit,
    `apply --cached`, and `rebase` only as `rebase origin/main`, `rebase BASE`, `--continue` or `--abort`. BASE is
    `{branch:NAME}` in its role: the branch `~/dev/NAME` is on as its session starts (`config/agent-workspace/doom.el`).
    The working copy moved to another branch since: its sessions see it as they start again. A `*` before the subcommand
    would allow git's `-c`, which runs anything unasked; `rebase --exec` too.
  - The reviewer's: reading its worktrees, git's status, diff, log and show there, and `lib-check.sh`.
  - The scripts run from the main checkout's `scripts/`.
  - Denied to both: `git push` in every form (`git push`, `git -C * push`...), `lib-push.sh`, a merge into the main
    checkout and `config-reload.sh`: the flow's steps do those. Editing `~/dev/NAME`, and `~/.cache/agent-libraries/`,
    where `lib-check.sh` records what it passed on.
  - Anything else they run is checked before running, as anyone's: `emacsclient` included.
- **They read this skill from the main checkout** (`{main}` in their roles), so an issue's branch needn't have it.
- **The other agents, the lead included,** change nothing in `~/dev`. They file a library's bug in Beads with its labels,
  or the lead gives a builder an issue on the user's word.
- **A change to a role's tools** reaches a worker with its next issue, and the session it's in as that starts again (`r`
  in the crew app).

## Steps of a flow: `scripts/flow-publish.sh` and `scripts/flow-load.sh`

Two scripts for a flow's `run:` steps, which agent-workspace's coordinator runs in the main checkout once a change is
approved: this project's `build` runs them at `publish` and `load`, its step `merge` between them. You don't run them:
an agent of the crew uses `lib-check.sh`, any other `lib-push.sh` too.

| Script | What it does | Nothing to do (exit 0) |
|---|---|---|
| `flow-publish.sh` | `lib-push.sh` on each library that has the issue's branch, agent-ui first, agent-workspace before agent-workspace-telegram and agent-workspace-remote: pushed, or landed on BASE when that isn't `main`, then loaded | No library has the branch |
| `flow-load.sh` | `config-reload.sh` on the merge that brought the issue's branch into this config; says what waits for a restart | No such branch, or nothing of its own in it |

- **The issue's branch** is `AGENT_WORKSPACE_BRANCH` in their environment, never an argument. Empty: the issue has none.
  `flow-publish.sh` reads `AGENT_WORKSPACE_BATCH` first, a line for each issue: its id, a space, its branch.
- **Their exit status:**

  | Status | Means | `flow-publish.sh` | `flow-load.sh` |
  |---|---|---|---|
  | 0 | Done, or nothing to do | | |
  | 1 | The change's fault: back to its builder | A check fails, its commits conflict with BASE's, it doesn't compile or load in Emacs | A file fails to load |
  | 3 | No Emacs to load it into: ask the user | Published all the same | Nothing loaded |
  | 4 | A struct's slots changed, and Emacs holds records of it: ask the user to restart it, then run the step again | Published all the same | Nothing loaded |
  | 2, any other | Ask the user | Uncommitted changes or a commit of its own in `~/dev/NAME`, no network, no Docker, the tests' remote machine failing | The branch isn't merged, Emacs loads another config |

- **Run twice, they pass:** what's published or merged already is only loaded again.
- **`flow-publish.sh` works in worktrees of its own,** in `~/.cache/agent-libraries/publish/run.PID/`
  (`LIB_PUBLISH_DIR`), removed as it ends. The scripts find them by `LIB_ISSUE_WORKTREES` and `LIB_ISSUE_BRANCH`, which
  it alone sets. What a killed run left there, the next one removes. It leaves alone that of a run that goes on.
- **Which run at once:** the flow says what each step holds, and `.agent-workspace/crew.json` the rest
  (`settings.coordinator`).
  - `publish` has `holds: changed`: the libraries that have the issue's branch, none for an issue that changes none.
    `load` has `holds: project`. `merge` holds this config when there's something to merge.
  - `reads` lists the libraries that each repository's tests read. A step that changes one of them waits for the check to
    end, and the check for it. So a merge's suite, which loads all six from `~/dev`, never sees one change.
  - `steps_at_once` is 4.
  - Run by hand, the scripts have their own locks (`scripts/lock.sh`): one publish at a time on a library, one load at a
    time into Emacs. A library and one it's built on aren't kept apart then: don't publish the two by hand at once.
  - The full checks take turns, or overlap, by `lib-check.sh`'s own locks.
- **BASE moved, or no pass recorded:** it runs `lib-check.sh`, then `lib-push.sh` again, 3 checks of a library at most.
  A rebased branch is moved to its new commits, in the agent's worktree that has it too. In a batch, only once its
  library is published.
- **It stops at the first library that fails,** and says which were published before it: they stay so, and the builder
  fixes the rest with commits on top.
- **BASE is `main`, but the branch has commits of another branch not merged into `main`** (it was made while
  `~/dev/NAME` was on a big change's): it pushes nothing, and asks. Another issue's of the same batch doesn't count.

### A batch: several issues at once

`publish` and `merge` have `batch: 4` in the flow: up to 4 issues that wait there for the same repository go in one run.
`load` has none: it takes no time.

- **`flow-publish.sh` with several issues,** for each library that one of them changes:
  1. It puts their branches on top of each other on BASE, in the queue's order, in its own worktree. It does this for
     every library before the first check.
  2. It runs the full check once, on the last commit, then pushes (or lands) it and loads the library once.
  3. It moves each issue's branch to that issue's own last commit there, with the worktree that has it.
- **Branches that conflict,** with each other or with BASE: 1, before any check.
- **BASE moved during the check:** it puts them together again on it, from the branches as they were, and checks again.
- **A run that fails** leaves every branch of the library as it was. A library published before it stays so.
- **A commit made on a branch during the run** stays there. The rest is published, and it asks the user: run again, it
  publishes that commit too.
- **Killed between the push and the moves:** `NAME.moves`, beside the library's lock, says where the branches go. The
  next run on that library moves them first.
- **It never says which issue is at fault.** On 1, the coordinator runs it again on each half, down to one issue alone,
  and returns only that one.
- **A library that doesn't load in Emacs** is pushed by then, so each issue fails alone too, and all are returned.
- **`merge`** gives each branch a merge commit of its own and runs the suite once, on all of them. So `flow-load.sh`
  finds each issue's merge, and loads its files alone.

## A new library

Laid out as the others (README, LICENSE, `Makefile` with `deps`, `compile`, `lint`, `test` and `melpazoid`, `scripts/`,
`tests/`, `docs/`, CI, `AGENTS.md`, `CLAUDE.md`, `CONTRIBUTING.md`), its working copy cloned into `~/dev/NAME`. Then
this config lists it wherever the others are:

- `scripts/lib-check.sh`, `lib-push.sh`, `lib-reload.sh`, `flow-publish.sh` (`LIBS`) and `sync.sh` (`DEV_REPOS`),
  with their headers.
  Its files with no test file of their own: `lib-tests.sh` (`lib_tests_table`).
  A library built on agent-ui or agent-workspace: `lib_on_agent_ui` and `lib_on_agent_workspace` in `lib-where.sh`
  name it, so `lib-check.sh` gives that one's checkout to `make`, and `lib-push.sh` wants its commits on its GitHub
  first. On another: `lib-where.sh` finds its checkout too.
- `.agent-workspace/crew.json`'s `reads`: a line with the libraries it's built on, and itself in `project`'s.
- `packages.el` (from `~/dev/NAME` when it's there; while its repository is empty, only once `NAME.el` is in it, as
  agent-workspace-remote), the repos dashboard (`.agent-ui/dashboards/repos.el`), CI's
  unpinned packages (`.github/workflows/tests.yml`).
- The builder and reviewer roles (`.agent-workspace/roles/`): their `repositories`, their worktrees' tools,
  `~/dev/NAME` denied. The library's label is neither's `labels`.
- This skill, `AGENTS.md`, `README.md` and `docs/` where they name the libraries; their tests.

Its first push goes through `lib-push.sh` too, once `lib-check.sh` passed: an empty GitHub gets every commit of `main`.
melpazoid asks GitHub's API for the license, which sees none before that push: `lib-check.sh` takes its "Add a LICENSE
file" as information, and says so, while the GitHub is empty, the LICENSE committed, and it's melpazoid's only error or
warning.

An agent gets a worktree of it only once its repository has a commit: the user makes the first, an empty one will do.

Its first push isn't loaded: your Emacs hasn't the package yet, which `lib-reload.sh` says, and the step `publish` asks
the user. They run `scripts/sync.sh`, restart Emacs, then have the step tried again.

## Shell traps

- **zsh doesn't split a variable's value into words**: `$FLAGS` holding `-L a -L b` is one argument. Use a bash
  script, or an array.
- **`cp`, `rm` and `mv` are aliased to their `-i`**: use `/bin/cp -f`, `/bin/rm -f`. A command waiting on a prompt
  hangs the shell: give it `< /dev/null`.
- **macOS's bash is 3.2:** no `mapfile`, no associative arrays. A here-document inside `$(...)` holding a backquote is
  misread: put it in a function.
- **Long runs go in the background**, `lib-check.sh` above all, then read their output.

## Done

- [ ] Its tests with it; a fix's failing without it
- [ ] Its docs and skills, if users or agents do something new
- [ ] Committed in your worktree of it (or `~/dev/NAME`), a concern each, no Beads id
- [ ] In the crew: `scripts/lib-check.sh NAME --quick` passed on that commit, its test files and what they don't cover
  in the notes. The step `publish` runs the full check
- [ ] Outside the crew: `scripts/lib-check.sh NAME` passed on that commit, melpazoid without a finding
- [ ] `scripts/lib-push.sh NAME` (in the crew, the flow's step `publish`, as all that follows): pushed (or landed),
  `~/dev/NAME`'s BASE moved to it, reloaded, its effect checked in the user's Emacs, a canvas still opening
- [ ] This config's users of it updated: `.agent-workflow/`, `config/agent-*.el`, its docs here
- [ ] Its Beads issue closed
- [ ] Told the user: the commits pushed, or landed and where (hashes), what's in their Emacs now, what's left
