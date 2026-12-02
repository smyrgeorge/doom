# Telegram

Telegram in Emacs, through [telega.el](https://github.com/zevlg/telega.el): your chats, groups and channels, as in
Telegram's own apps.

## Installing

telega talks to Telegram through TDLib, Telegram's own library, run by `telega-server`, a small program of telega's.
`scripts/tools.sh` installs both, through `scripts/telega.sh`:

- **TDLib comes prebuilt**, never compiled here: [prebuilt-tdlib](https://www.npmjs.com/package/prebuilt-tdlib)'s
  build for macOS (Apple Silicon, Intel) or Linux (x64, ARM). Homebrew's is too old for telega, and building TDLib
  takes half an hour.
- **`telega-server` is built against it**, in seconds, with Xcode's command-line tools on macOS, or gcc on Linux.

Both go in Doom's data folder (`~/.config/emacs/.local/etc/telega/`), with your session: never in this repository.

| Command | What |
|---|---|
| `scripts/telega.sh` | Install them, or update them after telega's version changes in `packages.el` (nothing done when they're up to date) |
| `scripts/telega.sh --check` | Only check |
| `M-x +my/telegram-doctor` | What telega needs here: there or not, and how to get it |

Starting telega before they're installed says to run `scripts/telega.sh`.

ffmpeg plays and records voice and video notes, and `dwebp` draws stickers. `scripts/tools.sh` installs both.

### With Docker instead

Docker runs telega's own image of `telega-server`, with TDLib in it. Nothing is built, but Docker has to be running
whenever telega is. In `config.el`:

```emacs-lisp
(setq telega-use-docker t)
```
