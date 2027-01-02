# Telegram

Telegram in Emacs, through [telega.el](https://github.com/zevlg/telega.el): your chats, groups and channels, as in
Telegram's own apps. And a bot of yours, through which your [crews](agent-workspace.md)' agents reach you on your
phone, each crew in a group of its own, and you talk to them.

![The chat list and, beside it, a crew's group: what you wrote ada, its answer, then its raised hand, with Allow and Reject](../examples/telegram.png)

Try it offline, no login: `M-x +my/example-telegram`.

## Installing

telega talks to Telegram through TDLib, Telegram's own library, run by `telega-server`, a small program of telega's.
`scripts/tools.sh` installs both, through `scripts/telega.sh`:

- **TDLib comes prebuilt**, never compiled here: [prebuilt-tdlib](https://www.npmjs.com/package/prebuilt-tdlib)'s
  build for macOS (Apple Silicon, Intel) or Linux (x64, ARM). Homebrew's is too old for telega, and building TDLib
  takes half an hour. Pinned: an exact release, none of its install scripts run, its library checked against the
  sha256 `scripts/telega.sh` keeps for it; another is refused, and `--check` says when the one installed has changed.
- **`telega-server` is built against it**, in seconds, with Xcode's command-line tools on macOS, or gcc on Linux.

Both go in Doom's data folder (`~/.config/emacs/.local/etc/telega/`), with your session: never in this repository.

| Command | What |
|---|---|
| `scripts/telega.sh` | Install them, or update them after telega's version changes in `packages.el` (nothing done when they're up to date) |
| `scripts/telega.sh --check` | Only check |
| `M-x +my/telegram-doctor` | What telega needs here: there or not, and how to get it |

Starting telega before they're installed says to run `scripts/telega.sh`.

ffmpeg plays and records voice and video notes, `dwebp` draws stickers, and `qrencode` draws the QR codes you log in
and pair your bot with. `scripts/tools.sh` installs them.

### With Docker instead

Docker runs telega's own image of `telega-server`, with TDLib in it. Nothing is built, but Docker has to be running
whenever telega is. In `config.el`:

```emacs-lisp
(setq telega-use-docker t)
```

## Logging in

The first `M-x telega` logs you in, by either:

- **A QR code:** scan it with Telegram on your phone (Settings → Devices → Link Desktop Device).
- **Your phone number:** then the code Telegram sends, and your two-step password if you have one. It's asked each
  time, and never saved.

After that, telega starts logged in.

Your session is kept in TDLib's database, in Doom's data folder, which only you can read. Whoever copies it is you on
Telegram, so it's encrypted, and its key is in your system's keyring (macOS's Keychain, or GNOME Keyring / KWallet on
Linux), never in a file. The key is made once you're logged in, and a session from before is encrypted then.

| Command | What |
|---|---|
| `M-x +my/telegram-logout` | Log out: your session ends, on Telegram's side too, and its key and files are deleted |
| `M-x +my/telegram-own-app-save` | Log in as your own app ([my.telegram.org](https://my.telegram.org)'s `api_id` and `api_hash`), not telega's: they go in the keyring, then `(setq +my/telegram-own-app t)` in `config.el` |

If your session's key is no longer in the keyring, telega says so: log out, then log in again.

telega starts when you open it. To start it once Emacs is up and idle, put this in `config.el`:

```emacs-lisp
(setq +my/telegram-connect-at-start t)
```

## Chats

`SPC o m` opens your chat list in a new pane, starting telega if it isn't running. `RET` on a chat opens it in a pane
of its own beside the list. The next chat you open takes that pane, and the ones before it are its tabs. `SPC o M`
picks a chat by name.

Vim's keys work as in other apps:

| Key | Where | Action |
|---|---|---|
| `j` / `k`, `RET` | The list | Move, open a chat |
| `s` / `S` | The list | Filter / sort the chats |
| `ga` | Anywhere | telega's menu |
| `C-j` / `C-k` | A chat | The next / previous message |
| `i` / `A` | A chat | Write at the prompt (`A` from anywhere in the chat); `RET` there sends |
| `r` / `i` / `dd` | A message | Reply / edit yours / delete |
| `R` / `Zy` / `Zl` | A message | Forward / copy its text / copy its link |
| `S` | A message | Save its file, to Downloads |
| `Za` / `Zf` / `Zv` | A chat | Attach a file / a photo or video / the clipboard's image |
| `q` | A chat | Close its pane |

Photos and stickers show in the chat, and `RET` plays a voice or video note. In Org, `SPC n l` in a chat stores a link
to it, or to the message at point.

## Notifications and the mode line

While you're in another app, a [desktop notification](notifications.md) says who wrote, where and what. A click shows
the message in its chat. You're notified of:

- a message in a private chat;
- a message mentioning you, or replying to you, in a group;
- any other message in a group or channel you haven't muted.

Telegram's own mutes decide, so the chats you muted on your phone stay quiet here too, unless they mention you. Nothing
comes for a message you've already read, on any device, or for one in the chat you're looking at. `SPC t N` turns each
kind off.

While telega runs, the mode line says what's unread: `@1` the chats mentioning you, then the chats with unread messages
(not muted). A click opens the chat list. Set `+my/telegram-mode-line` to `nil` to hide it.

## For your agent

`C-c C-t` (or `SPC m a`) on a message puts it in your agent's prompt, not sent: who, where, when, its link (a group's or
a channel's), its text, and the message it replies to. With messages marked in the chat (`a` on each), all of them go,
oldest first. They go to the project's session, else the one you used last.

## A crew in a group

Your [crews](agent-workspace.md)' agents reach you on Telegram through a bot of yours, each crew in a group of its own.
A lead has its own topic there. Any other agent gets one when you open it: **💬 Chat** on its message in the Agents
topic, or `/chat NAME`. What you write in an agent's topic goes to it, and its answers and raised hands come back there,
with their buttons. Until you open one, its answers go on its message in Agents, and its raised hands to Requests.

It's [Agent workspace Telegram](https://github.com/smyrgeorge/agent-workspace-telegram), an agent library of its own,
loaded from its working copy in `~/dev/agent-workspace-telegram` ([agent libraries](ai-agents.md#agent-libraries)). Its docs say all it does: [the bot](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/the-bot.md) (its commands,
how an agent's Markdown shows), [a crew in a group](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/groups.md) (talking to an agent, its raised hands, the crew's
board, an agent's card and live message, its thread) and [the crew's topics](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/topics.md) (Agents, Monitors,
Activity, Requests, Issues, Pulse).

Set it up once, then once per crew:

1. In Telegram, open [@BotFather](https://t.me/BotFather), send `/newbot`, and follow its steps: it gives you a token.
   Then `M-x agent-workspace-telegram-bot-setup`, paste the token, scan the QR code it shows with your phone and press
   **Start**: you're paired.
2. For a crew: in Telegram, make a group and turn its **Topics** on. In Emacs, in the crew's project,
   `M-x agent-workspace-telegram-crew-link`, scan its QR code, pick the group and confirm the bot as its admin.

This config turns its mode on, and the bot runs while a crew is open, in one Emacs at a time ([when it
runs](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/the-bot.md#when-it-runs)). It sets:

| What | Here |
|---|---|
| The bot's token | In your system's keyring (`config/emacs/keyring.el`), not auth-source |
| Your presence | [Presence](presence.md)'s: away, your agents' answers and raised hands reach you there by themselves, a hand raised before you went away too, if it still waits; the crew's coordinator's questions the same way; `/away`, `/quiet` and `/here` from your phone set it |
| Voice notes | Transcribed here by [voice input](voice.md) |
| Images and PDFs you send an agent | As by default: PNG, JPEG, WebP and PDF, at most 20 MB, kept 7 days in the project's `.agent-shell/telegram/` (`agent-workspace-telegram-files-types`, `-max-size`, `-keep-days`) |
| What your agents run to reach you | [`cmd/telegram`](cmd.md#cmdtelegram), a file of their project, of the temp folder or of `/tmp` |
| How they answer you there | The writing style's section Replies read in Telegram: short, for a phone |
| Its files | Doom's data folder: `telegram-bot.eld` (who the bot talks to), `telegram-bot.lock` (the Emacs that runs it) and `telegram-groups.eld` (the crews' groups) |

Its other options keep its defaults: set them in `config.el` ([its options](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/customization.md)), as
`(setq agent-workspace-telegram-crew-forward-brief nil)`.

Sessions outside a crew, and workflows' runs, don't reach Telegram: answer them in Emacs.
