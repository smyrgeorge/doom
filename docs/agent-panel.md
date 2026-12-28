# Agent panel

> **Status:** working in agent-shell's sessions, Claude Code's and Codex's. Its own package:
> [agent-panel](https://github.com/fpaschos/agent-panel), from its working copy in `~/dev/agent-panel` where there's
> one, else from GitHub (`packages.el`).

What an [agent-shell](agent-shell.md) session runs in the background, while it runs: its subagents, its background
shells, any tool call running over 10 seconds. A one-line **strip** under the session's input names them with their
time; a **panel** beside the session lists them, then shows each one's output live, read-only.

What it shows and every key of its list and live views are in the package's
[README](https://github.com/fpaschos/agent-panel#readme). This page is what this config adds on top of it
(`config/agent-panel.el`).

## Keys

| Key | Action |
|---|---|
| `C-c C-j` | In a session: open the panel (the package's own key) |
| `SPC m p` | In a session: the same, under Doom's leader |
| `q` | In the panel: up a level, live view to list, list back to the session |

## What this config sets

- **Its pane:** a tiling pane beside the session ([tiling](editor.md#tiling), set in `config/tiling.el`), as a raw split
  would copy the session's tabs. The session keeps the focus while it opens.
- **The mode line** names `SPC m p` after its count (`agent-panel-key-hint`).
- **On in every session**, once agent-shell loads (`agent-panel-mode`). Nothing of it loads before.
- **evil-snipe off** in its list and its live views, whose `s` asks the agent to stop an item.

Turn it off whole in `.local/init.el`: `(setq +my/features-off '(agent-panel))` ([Your own](local.md)).

## Changing it

It's one of the [agent libraries](ai-agents.md#agent-libraries) developed from here: its checks
(`scripts/lib-check.sh agent-panel`), pushing what they passed on (`scripts/lib-push.sh agent-panel`) and loading it
into your Emacs (`scripts/lib-reload.sh agent-panel`). It's built on agent-shell alone, not Agent UI.
