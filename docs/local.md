# Your own settings

Your own settings, without changing this config's files: they go in `.local/`, in this config's folder, which git
ignores. A colleague using this config sets their name and email there, or changes what `config.el` sets.

| File | What | Loaded |
|---|---|---|
| `.local/init.el` | Your values: a `setq` there wins over `config.el`'s | From `config.el`, after its settings and before any feature, so every feature sees them |
| `.local/config.el` | Your code: a key this config binds, a hook | Last, after every feature |

```elisp
;; .local/init.el
(setq user-full-name "Jo Doe"
      user-mail-address "jo@example.com")
(setq +my/tiling-strategy 'wide)
(setq-default fill-column 100)
```

Emacs makes `.local/` from `templates/local/` when it starts without it: `init.el` with the name and email commented
out, `config.el` with only a comment. When `.local/` is there, it copies nothing: a file you delete stays deleted. A
missing file is skipped.

`scripts/config-reload.sh .local/init.el` (or `.local/config.el`) loads a change into your running Emacs: `config.el`
loaded again, which loads each in its place ([more](config-reload.md)).

## What they can't change

The modules (`init.el`) and the packages (`packages.el`): `doom sync` reads those files, not `.local/`.
