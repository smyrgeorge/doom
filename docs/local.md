# Your own settings

Your own settings, without changing this config's files: they go in `.local/`, in this config's folder, which git
ignores. A colleague using this config sets their name and email there, or changes what `config.el` sets.

| File | What | Loaded |
|---|---|---|
| `.local/init.el` | Your values: a `setq` there wins over `config.el`'s | From `config.el`, after its settings and before any feature, so every feature sees them |
| `.local/config.el` | Your code: a key this config binds, a hook | Last, after every feature |
| `.local/skills.eld` | Your [skill repositories](ai-agents.md#your-own-skill-repositories): one added, or one of `.agent-skills/skills.eld` changed | With `.agent-skills/skills.eld`, by the `/` menu and the sync |

```elisp
;; .local/init.el
(setq user-full-name "Jo Doe"
      user-mail-address "jo@example.com")
(setq +my/more-agents '(codex))   ; SPC o C, scripts/tools.sh
(setq +my/tiling-strategy 'wide)
(setq-default fill-column 100)
```

Emacs makes `.local/` from `templates/local/` when it starts without it: `init.el` with the name and email commented
out, `config.el` with only a comment. When `.local/` is there, it copies nothing: a file you delete stays deleted. A
missing file is skipped.

`scripts/config-reload.sh .local/init.el` (or `.local/config.el`) loads a change into your running Emacs: `config.el`
loaded again, which loads each in its place ([more](config-reload.md)).

## Turning a feature off

A feature you don't use stays out: name it in `.local/init.el`.

```elisp
;; .local/init.el
(setq +my/features-off '(email telegram calendar))
```

Its keys, its settings, and what it adds to the other features aren't loaded. The other features do without it. Its
packages stay installed, but nothing sets them up.

| Feature | What |
|---|---|
| `agent-panel` | [The agent panel](agent-panel.md): a session's subagents and shells, `SPC m p` |
| `agent-workflow` | [Agent workflows](agent-workflow.md) |
| `agent-workspace` | [The agent workspace](agent-workspace.md): a crew of agents, `SPC o w` |
| `agent-workspace-remote` | Agent workspace remote (being built): remote machines for a crew. Nothing until its package is in `~/dev` |
| `calendar` | [The calendar](calendar.md), `SPC o k` |
| `database` | [Databases](database.md), `SPC o q` |
| `email` | [Mail](email.md), `SPC o e` |
| `notify` | [Desktop notifications](notifications.md), `SPC t n` |
| `presence` | [Your presence](presence.md): here, away, quiet, `SPC t a` |
| `telegram` | [Telegram](telegram.md), `SPC o m` |
| `voice` | [Voice input](voice.md), `SPC i v` |

The others can't be off, because the rest need them. If you name one, it loads all the same, and a warning says so.
The same warning names anything that isn't a feature.

With Telegram on and presence off, nothing reaches you there by itself. With voice input off, your voice notes there
aren't transcribed.

`scripts/config-reload.sh .local/init.el` loads a feature you turned back on. What the other features add for it, such
as its notifications, comes when Emacs restarts (`scripts/restart.sh`). A feature you turned off stays loaded until
then, and the script says so.

## In neomacs only

`+my/neomacs-p` is non-nil in [neomacs](neomacs.md#telling-them-apart), which loads the same `.local/`:

```elisp
;; .local/init.el
(when +my/neomacs-p
  (setq +my/features-off '(telegram email)))
```

## What they can't change

The modules (`init.el`) and the packages (`packages.el`): `doom sync` reads those files, not `.local/`.
