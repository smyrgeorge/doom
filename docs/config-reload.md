# Reloading the config

`scripts/config-reload.sh` loads what a change did to this config into your running Emacs, without a restart. The
crew's flow runs it after each merge, so the merge is in your Emacs as it lands.

| Command | What |
|---|---|
| `scripts/config-reload.sh` | The last commit's changes (a merge's: what it brought into `main`) |
| `scripts/config-reload.sh BRANCH` | The changes of the merge that brought `BRANCH` in |
| `scripts/config-reload.sh COMMIT` | That commit's changes |
| `scripts/config-reload.sh OLD..NEW` | The changes of every commit from `OLD` to `NEW`, such as a pull's |
| `scripts/config-reload.sh FILE...` | Those files, as they are now. [Your own](local.md) `.local/init.el` or `.local/config.el`: `config.el`, which loads them |

It says each file it loaded, and what waits for a restart.

## What it loads

- `config.el` and the files of `config/`, in the order Emacs loads them as it starts. A new file loads with the file
  that loads it. A file Emacs loads only when first used (`config/commit/`, with Magit) waits for that.
- A file that fails to load is named with its error. The others still load, and the script exits with 1.
- A file loaded again leaves Emacs as loading it once:
  - a setting whose default changed gets its new one, unless you changed it since (then it's kept, and named);
  - a face whose look changed gets its new one, unless you customized it or a theme sets it;
  - a hook or an advice the file no longer adds is taken off;
  - a timer isn't started twice, and keys aren't bound twice into evil's states.

## What waits for a restart

The script names these, and asks for a restart. It never restarts Emacs or runs `doom sync` itself: a restart ends every
agent's session.

- `packages.el`: `scripts/sync.sh`, which loads what changed ([After a pull](#after-a-pull)).
- `init.el`: `scripts/sync.sh`, then a restart.
- A file deleted: what it defined stays until a restart.
- A feature you turned off in `.local/init.el` ([more](local.md#turning-a-feature-off)): it stays loaded until a
  restart.
- A setting or a face kept as you had it.
- A struct (`cl-defstruct`) or a class (`defclass`) whose slots changed while your Emacs holds records of it: the new code would read them in
  the wrong places. The script names the struct and its slots, and loads nothing.
- A key the change binds to a command Emacs doesn't have until a restart, such as one of a module just turned on in
  `init.el` (Doom loads modules as Emacs starts). Until then, the key says that it needs a restart of Emacs,
  instead of failing with `commandp`. If the command comes before that, the key runs it.

A function or a key binding a file no longer has stays until a restart too, and so does code a file runs once a package
loads, changed before that package loaded.

### Restarting Emacs

| Key | Command | What |
|---|---|---|
| `SPC q r` | `doom/restart` | Restart Emacs |
| `SPC q l` | `doom/quickload-session` | Once it's back: the workspaces saved as Emacs quit, with their files and panes, in place of those open |

Crews, agents' sessions and terminals end with Emacs, and don't come back with the workspaces. Open a crew's app again to
start it.

| Setting | Default | What |
|---|---|---|
| `EMACSCLIENT` | `emacsclient` | How it reaches your Emacs |
| `LOAD_LOCK` | `~/.cache/agent-libraries/load.lock` | The lock that keeps loads into your Emacs one at a time, `scripts/lib-reload.sh`'s too. A second one says which it waits for |

It loads from the checkout your Emacs loads its config from, and refuses to run from another. Exit status: 0 loaded (or
nothing to load), 1 a file failed, 2 a wrong use (from another checkout too), 3 no Emacs running, 4 nothing
loaded, as a struct's slots changed: restart Emacs.

`scripts/flow-load.sh` runs it on the merge of an issue's branch (`AGENT_WORKSPACE_BRANCH`), as the last step of
the crew's flow, with no agent in it ([Once it's approved](agent-workspace.md#once-its-approved)). An issue with no
change to this config passes.

## After a pull

`scripts/sync.sh` pulls this config and the `~/dev` working copies of the agent libraries, and runs `doom sync -u`, which
updates Doom's packages too. Then it loads what changed into your running Emacs, in this order:

1. **The packages** your Emacs has loaded whose commit changed (a pin moved in `packages.el` or in Doom, an update), and
   every loaded one built on them (`scripts/packages-reload.sh`). A package it hasn't loaded stays so: its new version
   loads when first used.
2. **The agent libraries** with new commits, or built on a package or a library that changed (`scripts/lib-reload.sh`).
3. **This config**: its new commits, and its files that advise or configure a package loaded again.

Its last line says if a restart is needed, and why.

| Command | What |
|---|---|
| `scripts/sync.sh` | Pull, `doom sync -u`, load what changed |
| `scripts/sync.sh --no-reload` | The same, loading nothing. The next `scripts/sync.sh` loads the packages |

Other options go to `doom sync` (`--rebuild`). `-U` updates no package.

With no network, it syncs without updating the packages, and says so.

It asks for a restart when:

- `init.el`, `early-init.el` or `modules` changed, or Doom itself since your Emacs started;
- a package, a library or the config was held back (below);
- a package was removed from `packages.el` while your Emacs has it loaded;
- a reload failed. It's named, and the others still run;
- you ran it with `--rebuild`, or `--no-reload` kept what changed from loading.

It holds back these, and the packages and libraries built on them:

- Org and evil;
- a package whose native module is loaded, such as ghostel;
- one with a struct or a class whose slots changed while your Emacs holds records of it.

Each is named, with why. A package held back, and what is built on it, is named again by every run until you restart. An
agent library held back for its own structs is named only by the run that pulled it.

When `acp`, `shell-maker` or `agent-shell` is loaded again, it says so, with the number of open sessions: what they set
up before keeps the old code. When telega changed, it names `scripts/telega.sh`, as telega can need another TDLib.

With nothing changed, it loads nothing: restart Emacs if you changed `init.el` yourself. With no Emacs running, it skips
the load and says so.

Exit status: 0 synced, even if a restart is needed, 1 no Doom, 5 synced but a reload failed. If `doom sync` fails, it
loads nothing and exits with `doom sync`'s status. The next run loads what that one updated. So it does when the packages'
reload stopped before it loaded them all.

## After an upgrade

`scripts/upgrade.sh` loads what it updated in the same way, once its tests pass and the new pins are committed: the
packages that changed (one without a pin too), the agent libraries built on them, and the config's files that configure
them. It holds back the same ones. Its last line says if a restart is needed, and names each package held back or
failed, with why.

| When | What |
|---|---|
| A test fails, with `--keep` or not | Nothing is loaded. It names the packages updated that your Emacs doesn't run: the next `scripts/sync.sh` loads them |
| No Emacs is running | The load is skipped. The next Emacs has it all |
| A reload fails | It's named, and the commit stays |

Exit status: 0 done, even if a restart is needed, 1 a step failed and nothing was loaded, 2 a wrong use, 5 done and
committed but a reload failed.

## After another update

`scripts/packages-reload.sh` can run around any other update of the packages: `--note DIR` before it, `--noted DIR`
after.
