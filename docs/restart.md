# Restarting Emacs

`scripts/restart.sh` restarts Emacs and brings back what was open. Use it for a change that only takes effect on a
restart (a package, `init.el`) without losing your place. A change to `config.el` or `config/` loads without one:
[Reloading the config](config-reload.md).

| Command | What |
|---|---|
| `scripts/restart.sh` | Restart Emacs, what was open brought back |
| `scripts/restart.sh --check` | Say what would come back, and what wouldn't. Nothing is done |

It says what comes back and what doesn't, restarts Emacs, then says what came back.

## What comes back

- Its frames, where they were and their size (or maximized, full screen).
- Its workspaces, each in the frame that showed it.
- Each frame's panes, their tabs in their order, the tab shown, point and scroll.
- Its files and folders, each where point was.
- Its crews: their app opens again, and each crew starts again from its `crew.json`, as opening the app does.
- The sidebar, where it was open.

## What doesn't

What lives only in Emacs: an agent's session, a terminal and its shell, mail, Telegram, a database's session. Their
panes show the tab before them, or close. A crew's agents start fresh: their conversation, a turn they were in, a hand
they raised, don't come back. The script lists all of these before restarting.

The restart doesn't bring an agent's session back itself, but agent-shell offers to when you next start one, if none is
open by then, a crew's agents included ([Sessions](agent-shell.md#sessions)).

## Before it restarts

- **A buffer it would lose** (a file not saved, a new buffer with text in it): it stops and says which. Save or close
  them, then run it again.
- **No Emacs running:** it says so and starts the one you used last, Emacs or [neomacs](neomacs.md).
- **Emacs quits but doesn't start again:** it starts the same one, Emacs or neomacs.
- **Run from Emacs's own terminal:** the script ends with Emacs. Emacs still comes back, with what was open.

Emacs quits as it does when you quit it (Telegram says Emacs closed), and starts again the way it was started (macOS's
app as it was opened).

| Setting | Default | What |
|---|---|---|
| `EMACS_SOCKET_NAME` | Your Emacs's server | Another Emacs server to restart |
| `EMACS_START` | The one that was running, or used last. If it's not known or no longer there: `open -a Emacs` on macOS, else `emacs` | The command that starts Emacs, when it doesn't start again by itself |
| `QUIT_TIMEOUT` | `60` | Seconds for Emacs to quit |
| `START_TIMEOUT` | `180` | Seconds for Emacs to be back |
