# Telegram

Telegram in Emacs, through [telega.el](https://github.com/zevlg/telega.el): your chats, groups and channels, as in
Telegram's own apps. And a bot of yours, through which your agents reach you on your phone while you're
[away](presence.md), and you answer them.

![The chat list and, beside it, the bot's chat: an agent's permission waiting, with Allow, Always and Reject](../examples/telegram.png)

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

## The bot: your agents reach you

Your agents don't use your account. They reach you through a bot you make, which Emacs runs:

- Telegram notifies your phone of a bot's messages (not of your own, sent to Saved Messages).
- A bot's message can carry buttons: Allow / Reject, a question's options.
- Your agents never touch your account, and a bot's token is revoked in a minute.
- It works without telega running. Its chat shows in telega too, and is never notified there.

To set it up:

1. In Telegram, open [@BotFather](https://t.me/BotFather), send `/newbot`, and follow its steps. It gives you a token.
2. `M-x +my/telegram-bot-setup` and paste the token. It's checked with Telegram, then kept in your system's keyring.
3. Emacs shows a QR code and a link. Scan the code with your phone, or open the link, then press **Start** in
   Telegram. Its code is good for 10 minutes, and for 5 wrong tries: Emacs says who sent them.

You're paired: the bot talks to you alone, and ignores anyone else. It runs while Emacs does.

| Command | What |
|---|---|
| `M-x +my/telegram-bot-setup` | Set the bot up, or again (a new token) |
| `M-x +my/telegram-bot-forget` | Forget it: its token leaves the keyring. Revoke it in Telegram too (@BotFather: `/revoke`) |

Its token is on no command line and in nothing Emacs says (`[redacted]`). It sends at most 20 messages a minute; more
wait their turn.

## A crew in a group

A [crew](agent-workspace.md) can have a Telegram group of its own, where you talk to its agents. Set it up once per
crew:

1. In Telegram, make a group and turn its **Topics** on (its settings).
2. Add your bot to it, and make it an admin with **Manage Topics**.
3. Send `/link` there. The crews open in Emacs come as buttons: press the one to link.

The bot hears you there, and you alone. Added to a group by anyone else, it leaves. @BotFather must let your bot join
groups (`/setjoingroups`: Enable, its default).

Each agent of the crew gets a topic of its own, named by its name and role (`ada · builder`), in its colour. An agent
renamed renames its topic. One that leaves the crew, or a crew closed, closes its topics, and they open again when it's
back: the same topics, after Emacs restarts too.

What you write in an agent's topic goes to it, as from the crew's room: a 👀 on your message says it went, queued while
the agent works. The room shows it, from Telegram. In General, start with `#ada`, `#builder` (its first free one) or
`#all`. A reply to an agent's message goes to that agent, wherever it is.

While you're [away](presence.md), each agent answers you in its topic after each turn, whoever started it: what it
said after its last tool call, in full. Its raised hands come there with their buttons, and what it sends you with
`cmd/telegram`. A turn you started from Telegram answers you there even while you're at Emacs. Meanwhile, General gets
what the crew's room says: agents joining, leaving or stuck, what they did to issues, their messages to each other.

Send a voice note instead of typing: it's transcribed on this machine, as [voice input](voice.md) does, and heard back
("Heard: ...") with what to do. In an agent's topic, Send. In General, a button per agent and All. A reply to a raised
hand that names one of its options ("allow it") offers that option. Nothing goes before you press. Notes are at most 5
minutes.

| Command | What |
|---|---|
| `/link` (in the group) | Link it to a crew: a crew has one group, a group one crew |
| `/unlink` (in the group) | Unlink it |
| `M-x +my/telegram-crew-unlink` | Unlink a crew from its group, in Emacs |

## Which agent

All your agents share the bot's chat. Every message from or about a session starts with its label, in bold:

```text
🟣 Claude · doom
Wants your permission: Bash
```

| Part | What |
|---|---|
| Marker | A colour of its own among the sessions running, kept until the session ends |
| Title | The session's name, or a workflow run's run and job |
| Project | Its folder's git repository, left out when the title already says it |

A message from a script (`cmd/telegram` run outside a session) says its project instead: `doom (a script)`. `/status`
numbers the sessions, and `/to 2 TEXT` reaches the second.

Set the markers in `config.el`:

```emacs-lisp
(setq +my/telegram-markers '("🟣" "🔵" "🟢" "🟡" "🟠" "🔴" "🟤" "⚫" "⚪"))
```

### A topic per session

Each session gets a topic of its own in the bot's chat, named by its label. Topics are on by default: the bot turns
them on for itself when it starts, listed on the side of its chat, so there's nothing to set.

- Its messages go there, without the label.
- What you write there goes to that session, no swipe-reply needed: as its next prompt with `prompt` (a 👀 on your
  message says it went), or as the answer to its question while one waits for text.
- The bot's chat itself keeps the commands and what comes from no session. The bot answers in the topic you wrote in.
- A session that ends: its topic is renamed `🟣 Claude · doom (ended)`. Topics left when Emacs quit are renamed so the
  next time it starts.
- Ended topics are deleted, their messages too, 7 days after their session ended. `/clean` in the bot's chat deletes
  them all now, after asking.

| Command | What |
|---|---|
| `M-x +my/telegram-topics-enable` | Turn topics on again now: after Telegram refused them, or once you turned them on in @BotFather |
| `M-x +my/telegram-topics-clean` | Delete every ended session's topic now, after asking |

Keep ended topics longer, or for good (`nil`), in `config.el`:

```emacs-lisp
(setq +my/telegram-topics-delete-after 30)
```

Forgetting the bot forgets its topics too.

If Telegram refuses to turn topics on, Emacs says so, and messages stay in the bot's chat itself, labelled. If it
refuses a topic twice, messages go back there until Emacs restarts. To keep one chat for everything:

```emacs-lisp
(setq +my/telegram-topics nil)
```

## While you're away

While you're [away](presence.md) (`SPC t a`, or by itself when you leave Emacs), what needs you reaches you through the
bot: a session's permission or question, a crew's raised hand, a workflow run waiting for you, an agent's own message.
The first comes at once; more within a minute come together, a line each.

Back at Emacs, a notice says how much went, how much you answered there, and what still waits. "Show" lists them, and
`RET` on one opens what it's about. `M-x +my/telegram-away-show` shows the list again.

Set which kinds go in `config.el`, from [the notifications' kinds](notifications.md#kinds):

```emacs-lisp
(setq +my/notify-relay-kinds '(agent-shell-permission agent-shell-question agent-workspace-hand))
```

Turns done aren't sent by default: add `agent-shell-turn-done` to be told when each session finishes.

## Answering from Telegram

While you're away, a session waiting on you reaches you with buttons, and what you press answers it in Emacs, as at its
pane:

| It asks | On Telegram |
|---|---|
| Your permission | Its options: Allow, Always, Reject |
| A question (AskUserQuestion) | One part at a time: its options as buttons, several picked then Done; Other or free text by replying to the message |
| A choice or a confirm on its canvas | Its options; Proceed / Cancel. Other questions on a canvas: answer them in Emacs |

A [workflow](agent-workflow.md)'s run waiting for you comes with the same choices as its pane:

| It waits for | On Telegram |
|---|---|
| Your approval | Approve / Reject…: reply to the next message with why (its agent is told) |
| An `ask:` step | Its options; several picked, then Done |
| A step that broke, its retries used up, a merge | Go on / Skip its step / Stop |
| Its budget | Answer it in Emacs |

A run that failed is told. A run's agent asking in its session comes as a session's, titled by its run and job.

A [crew](agent-workspace.md)'s agent raising its hand comes as "ada (builder) wants to run npm install", with its
options (Allow, Reject, a choice's). One whose only option is to go to it: answer it in Emacs. With `prompt`, your
reply to a hand goes to that agent, as yours, and the room says it came from Telegram.

Answered in Emacs first, the message says so and its buttons go.

What Telegram may do with your agents, in `config.el`:

| `+my/telegram-control` | What |
|---|---|
| `tell` | Only tell you: permissions and questions come as plain messages |
| `answer` | Also answer what asks you (the default) |
| `prompt` | Also send a session a new prompt: your reply to one of its messages, queued while it works. Its answer comes back to Telegram |

Its answer to that prompt comes back to you on Telegram, from the session: what it said last, after its last tool call.
Stopped (cancelled, an error), it says so. What you type in Emacs isn't sent.

A session's messages are the ones it sent with `cmd/telegram send` and its notifications. With `answer`, a reply to
one gets you a line saying it can't reach the session. A reply to a message that takes no answer, or to one from before
Emacs started, is told so too.

Telegram is then a second way into the agents on this machine. Only your account is heard, so keep Telegram's
two-step verification on.

## The bot's commands

From your phone, in the bot's chat (its menu lists them):

| Command | What |
|---|---|
| `/status` | What waits for you (each sent again, with its buttons), then what your sessions, workflow runs and crews are doing, and whether you're away |
| `/away [note]` | You're away: what needs you comes here |
| `/quiet [08:00 or 2h]` | Nothing reaches you until then (08:00 by default) |
| `/here` | You're back: nothing comes here until you're away again |
| `/to NAME TEXT` | A message to an agent: a session's number in `/status`, a crew's agent or role, else the session whose name has NAME (with `prompt`) |
| `/clean` | Delete the ended sessions' topics, their messages too (asked first) |
| `/help` | The commands |
