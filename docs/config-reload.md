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

The script names these, then the commands for you to run. It never restarts Emacs or runs `doom sync` itself: a restart
ends every agent's session.

- `packages.el` and `init.el`: `scripts/sync.sh`, then `scripts/restart.sh`.
- A file deleted: what it defined stays until a restart.
- A feature you turned off in `.local/init.el` ([more](local.md#turning-a-feature-off)): it stays loaded until a
  restart.
- A setting or a face kept as you had it.
- A struct (`cl-defstruct`) whose slots changed while your Emacs holds records of it: the new code would read them in
  the wrong places. The script names the struct and its slots, and loads nothing.
- A key the change binds to a command Emacs doesn't have until a restart, such as one of a module just turned on in
  `init.el` (Doom loads modules as Emacs starts). Until then, the key says that it needs a restart of Emacs and names
  `scripts/restart.sh`, instead of failing with `commandp`. If the command comes before that, the key runs it.

A function or a key binding a file no longer has stays until a restart too, and so does code a file runs once a package
loads, changed before that package loaded.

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

`scripts/sync.sh` pulls this config and the `~/dev` working copies of the agent libraries, runs `doom sync`, then loads
what it pulled into your running Emacs: each library that got new commits (`scripts/lib-reload.sh`), then the config's
new commits. Its last line says if a restart is needed, and why.

| Command | What |
|---|---|
| `scripts/sync.sh` | Pull, `doom sync`, load what was pulled |
| `scripts/sync.sh --no-reload` | The same, loading nothing |

Other options go to `doom sync` (`-u`, `--rebuild`).

It asks for a restart when:

- `init.el` or `packages.el` changed;
- a struct's slots changed, so a library or the config wasn't loaded. The pulled libraries built on that library aren't
  loaded either: each is named;
- a reload failed. It's named, and the others still run;
- you ran it with `-u` or `--rebuild`, or `--no-reload` kept what it pulled from loading.

With nothing pulled, it loads nothing: restart Emacs if you changed `init.el` or `packages.el` yourself. With no Emacs
running, it skips the load and says so.

Exit status: 0 synced, even if a restart is needed, 1 no Doom, 5 synced but a reload failed. If `doom sync` fails, it
loads nothing and exits with `doom sync`'s status.
