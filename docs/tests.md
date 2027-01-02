# Tests

This config's tests, on macOS and Linux. Each test file runs in a throwaway Emacs, so your Emacs and its files are never
touched. The end-to-end tests are [disabled](#the-end-to-end-tests-are-disabled).

```sh
tests/run.sh               # unit tests
tests/run.sh all           # the same: the whole suite, saying the end-to-end tests are disabled
tests/run.sh unit tiling   # one file: tests/unit/test-tiling.el

tests/linux/run.sh all             # the same on Linux, in Docker (from macOS too)
XWIDGETS=no tests/linux/run.sh all # on an Emacs without xwidgets, as most distributions'
```

A failing or flaky test is a bug to fix in the config, not a test to relax.

## The end-to-end tests are disabled

The end-to-end tests (`tests/e2e/`, in a GUI Emacs) run nowhere by default, so merges, upgrades and GitHub don't wait
for them. Their files stay, to come back later. Don't write new ones, or update them with a change: test it with unit
tests.

- `tests/run.sh all` and `tests/run.sh NAME` run the unit tests only, and say so in a line.
- `tests/run.sh e2e` runs nothing, says how to run them, and exits 2. `tests/linux/run.sh e2e` does the same.

`E2E_TESTS=1` runs them by hand. Nothing in the repository sets it:

```sh
E2E_TESTS=1 tests/run.sh e2e        # all of them
E2E_TESTS=1 tests/run.sh e2e tabs   # one file: tests/e2e/test-tabs.el
E2E_TESTS=1 tests/run.sh all        # after the unit tests
```

What this page says of the end-to-end tests is about these runs.

## Where they run

| Tests | On a Mac | On Linux |
|---|---|---|
| Unit | In Docker, in the [Linux image](#on-linux), where programs start faster | Directly |
| Unit, those only a Mac can run | On the Mac, after the others, in the same command | Skipped, or directly if they can run |
| End-to-end | On the Mac, in its GUI Emacs | Directly |

- Without Docker (not installed, or not running), the unit tests run on the Mac, and a line says so.
- `TESTS_ON=local tests/run.sh` runs them on the Mac when Docker is there. So does an `EMACS` of your own.
- `tests/run.sh --docker` runs them in Docker or not at all, on Linux too. `TESTS_ON=docker` is the same, for a script
  that calls `tests/run.sh`.
  - Without Docker, no test runs: it says why and exits with 1.
  - On a Mac, those only a Mac can run still run there. On Linux, they're in the container with the others, and skip what
    only a Mac has.
  - It's refused with an `EMACS` of your own, as the container has its own, and with `TESTS_ON=local`.
  - The end-to-end tests stay as they are.
- The image is built when it's missing, or when what it's made from changed (`tests/linux/Dockerfile`, the install
  scripts, `init.el`), before any test starts. The first build takes about 15 minutes.
- A test that fails in Docker is a failure. It isn't run again on the Mac.
- An image that doesn't build stops the run.

## Running them

`tests/run.sh all` run by an agent of a crew first waits for one of the crew's
[places for test suites](agent-workspace.md#test-suites-at-once). Yours never waits.

Test files run several at once, the longest first, and each result shows as soon as its file ends. In a terminal, a line
under the results says how many files are done and running. `Ctrl+C` stops them all. These variables change how they
run:

| Setting | Default | What |
|---|---|---|
| `E2E_TESTS` | Not set | `1`: the end-to-end tests are enabled |
| `TESTS_ON` | Not set | `local`: the unit tests run on the Mac, not in Docker. `docker`, or the flag `--docker`: in Docker, on Linux too, or not at all |
| `JOBS` | The number of CPUs (in Docker, the container's) | How many unit test files run at once (`1`: one at a time) |
| `E2E_JOBS` | 8, at most `JOBS` | How many end-to-end test files run at once (`1`: one at a time) |
| `EMACS` | `emacs` | The Emacs for the unit tests. On a Mac, they then run there, not in Docker |
| `EMACS_GUI` | macOS's `/Applications/Emacs.app`, else `emacs` | The GUI Emacs for the end-to-end tests |
| `E2E_TIMEOUT` | 180 | Seconds each end-to-end test file may take, not counting those its page was hidden |
| `E2E_WINDOW` | Off screen | `front`: show the end-to-end tests' frames whole, each a step down and right of the one before |
| `NICE` | 10 | How nice the tests' Emacsen are: they keep every CPU busy, so your apps go first (`0`: as any other) |
| `RAM_DISK` | 4096 | On macOS, the size in MB of the RAM disk for the unit tests' folders (`0`: on the disk) |
| `TEST_LOGS` | None | A folder: each failed file's log is copied there, as `KIND-NAME.txt` (`unit-test-tabs.txt`) |

- On Linux without a display, run the end-to-end tests under Xvfb, one at a time:
  `E2E_TESTS=1 E2E_JOBS=1 xvfb-run -a tests/run.sh e2e`.
- A failed file's log is in the run's folder: the path after `full log:`, on the Mac too when it ran in Docker.
- A run stopped or killed removes its container.
- An end-to-end file still running at `E2E_TIMEOUT` is asked where it's stuck before it's stopped. Its backtrace goes
  in its log and under its result, then `TIMED OUT after 180s`. One stuck in a Lisp loop may have its test reported as
  `QUIT` instead, with the test's backtrace, and its next tests run. A file that doesn't answer within 5 seconds is
  killed.
- An end-to-end file whose Emacs crashes fails, showing its exit status. On macOS, its result also shows what crashed,
  from macOS's crash report (in `~/Library/Logs/DiagnosticReports`, which can take up to 30 seconds to appear): the
  thread, its top frames, and the report's path.
- One crash runs the file once more: a crash in WebKit's display link (the `CVDisplayLink` thread, in CoreVideo's
  `CVHWTime::reset()`). It comes from a race in macOS, not this config, and full runs make it likelier. A line under the
  file's result says so (`run again: WebKit's display link crashed Emacs (CoreVideo), see REPORT`). The second run's
  result is the file's, and the first run's log is kept beside the second's, as `log.1.txt`. Any other crash fails the
  file at once.
- Each end-to-end Emacs starts with `-ApplePersistenceIgnoreState YES`, and so does `scripts/screenshots.sh`'s. After
  an Emacs.app crashes (a test's or yours), macOS asks the next one, as it starts, whether to reopen its windows, and
  that Emacs waits until someone answers at the Mac. Without the flag, every end-to-end file after a crash timed out on
  that alert. With it, macOS doesn't ask, and leaves the windows it saved alone. Your own Emacs still asks, the next
  time it starts.
- `TEST_LOGS` works in `tests/linux/run.sh` too: the folder is mounted in its container.
- On a Mac without Docker, the unit tests' folders (their Emacs's init folder, what their tests write) are on a RAM disk
  made for the run. It takes memory only as it's written, and is hidden from the Finder. It's gone once the unit tests
  end, however the run ends (`Ctrl+C`, killed, even with `kill -9`); a failed file's folder is copied beside its log
  first. A disk an earlier run left is detached as the next one starts.
- The end-to-end tests' folders stay on the disk, as WebKit reads no page from another volume.
- Each test Emacs has a folder of its own for Emacs servers' sockets (`XDG_RUNTIME_DIR`), and so do the Emacsen,
  daemons and `emacsclient` it starts: no test reaches your Emacs's server or deletes its socket. Your
  `EMACS_SOCKET_NAME` isn't passed on.
- After the run, `tests/run.sh` checks your Emacs's server sockets (in `$TMPDIR/emacsUID`, and `$XDG_RUNTIME_DIR/emacs`
  if you have one). If one was deleted while its Emacs still serves it, or made again, the run fails and says which,
  even when every test passed. Restarting Emacs or its server while the tests run does that too. `M-x server-start`
  brings a deleted socket back.
- Each run writes how long each file took to `tests/.durations` (kept out of git), and the next run starts the longest
  first: the run ends once its longest file does, the short ones filling in beside it. With 4 or more at once, one of
  them takes the shortest first for the first 30 seconds, so results show from the start.

## The end-to-end tests' frames

Each end-to-end Emacs's frame sits off the screen, at the bottom right, with only its top left corner showing. The
corners form a staircase, each a step right of and above the one before, so no frame covers another. PDF.js draws no
page in a covered frame.

- Keep that corner clear while they run. A window over it (a video call's picture in picture) hides the frames too, and
  so does another Space shown (a video full screen, a desktop of its own).
- Another desktop shown leaves the frames on the one before. A wait whose page has been hidden 5 seconds in a row brings
  its frame over to the desktop shown, once, without taking the keyboard.
- While WebKit says a frame's page is hidden, its tests' waits stop their clock, for 2 minutes at most. The file's
  `E2E_TIMEOUT` doesn't count those seconds either; a file stuck still ends at it.
- With the screen locked, no page draws at all. A test that waits on one is skipped at once, saying "The screen is
  locked", and the file's line counts it: `34 tests, 33 skipped (the screen locked)`. The run still passes; run them
  again with the screen unlocked to test them.
- The PDF tests' log says how long each page took, and how long it was hidden.
- `E2E_WINDOW=front` shows the frames whole instead.

## What tests need

- The PDF and drawing tests copy PDF.js and Excalidraw from Doom's data folder, and skip without them. Opening a PDF or
  a drawing once downloads them, or run `E2E_TESTS=1 emacs --batch -l tests/helper.el -l tests/assets.el`. Without
  `E2E_TESTS`, it downloads PDF.js alone, all the unit tests need.
- The Mermaid end-to-end tests draw with the real `mmdc`, and skip without it. If it can't draw, they fail at once with
  its message: its headless Chrome missing, `scripts/tools.sh` installs it again. The unit tests use a stand-in.
- The tests don't see your shell's Beads settings: every `BEADS_` and `BD_` variable, and `AGENT_WORKSPACE_AGENT`. Run
  by an agent of a crew, their `bd` never reaches the project's issues. Their `bd` sends no usage metrics either
  (`DO_NOT_TRACK`).

## Writing tests

| Path | What |
|---|---|
| `tests/unit/test-NAME.el` | Tests `config/NAME.el` or a part of it (`test-tabs.el`: `config/editor/tabs.el`) |
| `tests/unit/test-lsp-LANGUAGE.el` | A language server's settings (`test-lsp-rust.el`: `config/lsp/rust.el`), sharing `tests/helper-lsp.el` |
| `tests/e2e/test-NAME.el` | What needs a GUI: WebKit pages, child frames, the merge on screen ([disabled](#the-end-to-end-tests-are-disabled)) |
| `tests/linux/` | The same tests on Linux, in Docker |
| `tests/github/` | What only GitHub's runs use |
| `tests/fixtures/` | What tests load: `diff-emacs.el` is the Emacs that `cmd/diff` starts in `test-cmd.el` |

- `test-keys.el` checks the keys of both systems. `+test-on-macos` and `+test-on-linux`, in `tests/helper.el`, run code
  as on either.
- No test opens another app: the apps of `config/emacs/os.el` are recorded instead.
- A test of `emacsclient` (`cmd/calendar`, `cmd/telegram`) serves it from its own Emacs with `+test-with-server`
  (`tests/helper.el`): its server gets a socket folder of its own, and is stopped after. Don't call `server-start`
  yourself: a test Emacs that ran a server can delete your Emacs's socket as it exits.
- A test needing a `bd` project calls `+test-bd-init` (`tests/helper.el`). `bd init` runs once per test file, and its
  project is copied after.
- That project's repository commits as a test user (`+test-git-user`), and the tests read no `~/.gitconfig`. A `bd init`
  that leaves anything uncommitted stops the test there.
- The agent workspace's and agent workflow's tests run real sessions with `examples/agent-workspace/stand-in.el`, a
  stand-in coding agent run by a batch Emacs. It speaks ACP as Claude Code's adapter does: a system prompt from Emacs,
  its modes and effort. With `MOCK_ACP_NO_SYSTEM_PROMPT`, it acts as an agent taking no system prompt. The tests run it
  as Claude Code, or as another kind of agent.
- Telegram's tests run on a stand-in Telegram, with no network and no account. `tests/helper-telegram.el` answers the
  bot's Bot API calls: a message or a button press from you is fed in, and what the bot sent is recorded. telega runs
  as it is, on `examples/telegram/stand-in.el`'s server, answering as TDLib would: the login's steps, the chats, a
  message coming in or sent. The Telegram example runs on it too. `+test-telegram-with` runs a test with both.

A test that only a Mac can run (a RAM disk, native compilation, a program built there) has the tag `mac`
(`:tags '(mac)`), and its file the line `;; run.sh: mac`. The other tests of the file run in Docker.

A line in a test file changes how it runs:

| Line | What |
|---|---|
| `;; run.sh: mac` | Its tests tagged `mac` run on the Mac when the others run in Docker |
| `;; run.sh: alone` | It runs before the others, with none beside it: for a test timing itself by the clock (`test-large-files.el`) |
| `;; run.sh: slow` | It starts before the rest when no run has timed it yet (a new clone, CI), so its time runs beside theirs rather than after |
| `;; run.sh: split N` | It runs in N Emacsen at once, each running every Nth of its tests by name, started first as a slow one is. Its result is still one line (`21 tests · 44.4 s, in 3 parts`) |

## On Linux

`tests/linux/run.sh` runs the tests in a Debian image, set up by `scripts/emacs.sh` and `scripts/tools.sh`, with or
without xwidgets. `tests/linux/image.sh` builds the image if it isn't there, and prints its name. Scripts that need it
use that command. It exits 3, printing why, when Docker isn't there.

- The image's tag is a hash of what it's made from, so checkouts that differ each have theirs. The 3 newest are kept.
- It has what the tests need beyond the config's tools: a newer pandoc than Debian's, `dolt`, and Tree-sitter grammars
  built for Linux (`tests/linux/grammars.el`).
- The config, Doom's folder and `~/dev` (the agent libraries' working copies) are mounted read-only. So is a worktree's
  Git folder, in the main checkout.
- The end-to-end tests run under Xvfb, one at a time, as they share one X server.
- The container's temp folder, where the tests' folders are, is in memory, as macOS's RAM disk is (`RAM_DISK`).
- Tests needing what only the host built (ghostel's native module) skip there.

## On GitHub

Each push and pull request runs the unit tests (`.github/workflows/tests.yml`). Each machine is set up the way the
README sets up yours, so every push tests the installers too. There are three jobs:

| Job | What it runs |
|---|---|
| Linux, with xwidgets | `tests/linux/run.sh`, in its Docker image |
| Linux, without xwidgets | The same, on an Emacs without xwidgets (`XWIDGETS=no`) |
| macOS | `tests/run.sh`, after `scripts/emacs.sh` and `scripts/tools.sh` set the machine up, on GitHub's default macOS image (`macos-latest`) |

- The Docker image's layers are cached between runs. Emacs is built again only when `emacs.sh` changes.
- Doom is cloned at the commit in the workflow's `DOOM_REF`, the one the config is used with. Bump it after updating
  Doom.
- `emacs.sh` syncs Doom. Its packages are cached until `init.el`, `packages.el` or `DOOM_REF` change. On macOS,
  Homebrew's downloads are cached too, a week at a time. Each macOS version has its own caches, so nothing is restored
  from another one when GitHub moves `macos-latest`.
- `packages.el` pins its packages, so GitHub tests with the commits you use. The packages those depend on aren't pinned:
  when `init.el` or `packages.el` change, `doom sync -u` updates them, as a cache from before holds older ones.
- Agent UI, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote and agent-panel aren't
  pinned: each run clones their latest commits, as a fresh install does, never the cached ones. agent-workspace-remote
  isn't installed there yet: its GitHub is empty.
- A package host that's down for a few minutes doesn't fail a job. When `emacs.sh` (or `tools.sh`, on macOS) fails and
  its output says a host didn't answer, `tests/github/retry.sh` runs it again, up to 4 times over 18 minutes. Any other
  failure ends the job at once.
- "The job was not acquired by Runner" on a macOS job, cancelled after 15 minutes, means GitHub had no Mac free. Nothing
  ran: `gh run rerun RUN_ID --failed` starts it again.
- PDF.js is downloaded (`tests/assets.el`), so no unit test skips for want of it.
- A newer push to a branch cancels the run still going there.
- When a job fails, its failed test files' logs (`TEST_LOGS`) are kept with the run for 14 days, an artifact per job:
  `test-logs-macos`, `test-logs-linux-with-xwidgets` and `test-logs-linux-without-xwidgets`. They show what a test saw
  where it fails only on GitHub. `gh run download RUN_ID` fetches them.
