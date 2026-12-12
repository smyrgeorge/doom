# Telegram

Telegram in Emacs, through [telega.el](https://github.com/zevlg/telega.el): your chats, groups and channels, as in
Telegram's own apps. And a bot of yours, through which your [crews](agent-workspace.md)' agents reach you on your
phone, each in a topic of its crew's group, and you talk to them.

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

## The bot: your agents reach you

Your crews' agents don't use your account. They reach you through a bot you make, which Emacs runs:

- Telegram notifies your phone of a bot's messages (not of your own, sent to Saved Messages).
- A bot's message can carry buttons: Allow / Reject, a question's options.
- Your agents never touch your account, and a bot's token is revoked in a minute.
- It works without telega running.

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

### How an agent's Markdown shows

Agents write Markdown. The bot shows it in Telegram's own formatting, in everything it sends: an agent's answer, a
raised hand, `cmd/telegram send` and `ask`.

| Markdown | In Telegram |
|---|---|
| `**bold**` | Bold |
| `` `code` `` | Code |
| A code block, between ```` ``` ```` | A monospace block, exactly as typed: nothing in it is converted |
| `# Heading` to `###### Heading` | Its text in bold, on its own line. A `#hashtag` (no space) stays as typed |
| A table | Aligned columns in a monospace block, a line under its header. A `---:` column is right-aligned, a `:---:` one centred. Its cells' `code` and **bold** show as plain text |

Anything else shows as typed. A message too long for one comes in several, cut between lines. A table or a code block
cut in two shows the same in each: the table keeps its columns.

## A crew in a group

A [crew](agent-workspace.md) can have a Telegram group of its own, where you talk to its agents. Set it up once per
crew:

1. In Telegram, make a group and turn its **Topics** on (its settings).
2. In Emacs, in the crew's project, `M-x +my/telegram-crew-link`. It shows a QR code and a link, and sends the link to
   your chat with the bot too.
3. Scan the code with your phone, or open the link. Pick the group, then confirm the bot as its admin: **Manage
   Topics** and **Pin Messages** come ticked.

The crew is linked there at once. The link is good for 10 minutes. A group that isn't ready (its topics off, the bot
not its admin) says what to turn on, with a **Check again** button. The group's name is yours: the bot never changes
it.

By hand instead: add the bot to the group, make it an admin with **Manage Topics** (and **Pin Messages**, for the
crew's board), then send `/link` there. The crews open in Emacs come as buttons: press the one to link.

The bot hears you there, and you alone. Added to a group by anyone else, it leaves. @BotFather must let your bot join
groups (`/setjoingroups`: Enable, its default).

Each computer needs a bot of its own: Telegram gives a bot's messages to one program only, so two Emacs sharing a bot
lose messages to each other.

Each agent of the crew gets a topic of its own, named by its name and role (`ada · builder`), in its colour. An agent
renamed renames its topic. One that leaves the crew, or a crew closed, closes its topics, and they open again when it's
back: the same topics, after Emacs restarts too.

What you write in an agent's topic goes to it, as from the crew's room: a 👀 on your message says it went, queued while
the agent works. The room shows it, from Telegram. In General, start with `#ada`, `#builder` (its first free one) or
`#all`. A reply to an agent's message goes to that agent, wherever it is.

While you're [away](presence.md), each agent answers you in its topic after each turn, whoever started it: what it
said after its last tool call, in full. Its raised hands come there with their buttons, and what it sends you with
`cmd/telegram`. A turn you started from Telegram answers you there even while you're at Emacs, its answer a reply to
your message. While the turn runs, a [live message](#an-agent-at-work) says what the agent is doing. Meanwhile,
General gets what the crew's room says: agents joining, leaving or stuck, what they did to issues, their messages to
each other.

While an agent asks you something in its session (Claude Code's questions), what you write in its topic is its answer,
in your own words, not a new message queued behind it. Its question comes with its options as buttons, and says when
your own words answer it. A 👀 on your message says it went, its question's message shows what you answered, and the
rest of its turn answers you there. In General, a reply to its question does the same. A question your words can't
answer (several at once, or one without a free answer) says so: answer it with its buttons, or in Emacs. Nothing is
sent then.

Send a voice note instead of typing: it's transcribed on this machine, as [voice input](voice.md) does, and heard back
("Heard: ...") with what to do. In an agent's topic, Send (its answer, while it asks you). In General, a button per
agent and All. A reply to a raised hand that names one of its options ("allow it") offers that option. Nothing goes
before you press. Notes are at most 5 minutes.

| Command | What |
|---|---|
| `M-x +my/telegram-crew-link` | Link the crew to a group: a QR code and a link adding the bot to the one you pick |
| `/link` (in the group) | Link it to a crew, by hand: a crew has one group, a group one crew |
| `/unlink` (in the group) | Unlink it |
| `M-x +my/telegram-crew-unlink` | Unlink a crew from its group, in Emacs |

The commands for an agent act on the agent whose topic you send them in. In General, add its name (`/sleep ada`);
without one, the bot asks you to.

| Command | What |
|---|---|
| `/status` | In an agent's topic, its card, as a new message with its buttons. In General, the crew's board |
| `/sleep` | Put the agent to sleep. While it works, waits on its background work or asks you, the bot asks first |
| `/wake` (or `/wakeup`) | Wake it, with a fresh session. With its role at its max, the bot says so and does nothing |
| `/loop on`, `/loop off` | Turn its loop on or off. `/loop` alone says whether it's on, with a button to turn it |
| `/reset` | Start it fresh, its conversation gone. Its worktree, branch and issue stay. While it works, asked first |
| `/stop` | Stop its turn: its context is kept |

Telegram gives a group one command menu, shared by General and every topic. A linked group's menu lists `/status`,
`/sleep`, `/wake`, `/loop`, `/reset` and `/stop`. A group not linked lists `/link`. `/link` and `/unlink` still work
when typed.

### The crew's board

The group's General has a board, pinned: one message saying what each agent is doing now, edited in place as the
crew changes, never a new message. Open the group and it's at the top, whether you're away or not.

```text
crew · shop · updated 14:32

🔵 ada · builder
⚙️ building · 12m
📋 shop-7 Fix the parser's last token
📍 src/lexer.rs:120
📝 2 files changed · 🔁 loop on

🟣 ken · reviewer
✋ wants to run npm install · 2m · its topic
loop off

Ready (1)
• shop-9 · reviewer: Review the lexer
```

Each agent, in its colour: its state and for how long (working, waiting on its background work, napping, done, at the
desk, asleep, gone home), its issue, the file and line it's in, its changed files, its loop on or off. A raised hand
shows ✋, what it asks and a link to its topic; a stuck agent ⛔ and why. Under the agents, the issues ready for the
crew's roles.

It's edited at most once every 20 seconds (`+my/telegram-crew-board-interval`), always showing the latest. After Emacs
restarts, the bot edits the same board. When Emacs quits, the board says when. Deleted, it's posted again; unpinned,
the bot pins it again when it starts and on `/status` in General. Without **Pin Messages**, the bot says so once and
leaves it unpinned. Once the group's unlinked, the board says it's no longer updated.

`(setq +my/telegram-crew-board nil)` in `config.el`: no board.

### An agent's card

Each agent's topic has a card, pinned at its top: one message saying what the agent is doing now, edited in place as
it changes.

```text
⚙️ building · 12m
📋 shop-7 Fix the parser's last token
⑂ feat/shop-7-parser
📍 src/lexer.rs:120
📝 lexer.rs, lexer_test.rs and 2 more
🔁 loop on
✉ 1 event waiting

updated 14:32

[💤 Sleep] [⏸ Loop off]
[↺ Reset] [⏹ Stop]
```

It shows the agent's state and for how long, what it asks when its hand is raised, or what it waits on. Then come
its issue, its branch, the file and line it's in, the files it changed, its loop, and the events waiting for it.

| Button | What |
|---|---|
| **Sleep** / **Wake** | Put it to sleep, or wake it (whichever applies) |
| **Loop on** / **Loop off** | Turn its loop on or off |
| **Reset** | Start it fresh |
| **Stop** | Stop its turn (only while it works) |

They do what the commands do. An agent at rest (at the desk, done, napping) sleeps or resets at once. One working,
waiting on its background work or asking you gets a question first (**Sleep** / **Cancel**, **Reset** / **Cancel**),
and its turn is cut only then. Each action is said in its topic and in the crew's room, as yours from Telegram. The
card updates to match. The buttons work after Emacs restarts too.

Like the board, a card is edited at most once every 20 seconds (`+my/telegram-crew-board-interval`), and the same card
is edited after Emacs restarts. When Emacs quits, it says when, and its buttons go. If you delete it, the bot posts it
again. If you unpin it, the bot pins it again when it starts and on `/status` in the topic. An agent leaving the crew
leaves its card saying so, without buttons. A new agent gets its card in its new topic. Once the group's unlinked, each
card says it's no longer updated.

`(setq +my/telegram-crew-cards nil)` in `config.el`: no cards.

### An agent at work

A turn that answers you in Telegram (one you started there, or any while you're away) gets a live message in the
agent's topic as it starts, without a notification. For a prompt you wrote in its topic, it's a reply to it, right
under your message. It's edited in place as the agent works, never a new message:

```text
⚙️ building shop-7 · 3m
▶️ Run the unit tests
📍 src/lexer.rs:120
```

It shows the agent's state and for how long (a raised hand: what it asks), the tool it runs now, and the file and line
it's in. The raised hand's own message, with its buttons, still comes as a message of its own, and notifies.

When the turn ends, the live message is deleted and the answer comes as a new message, a reply to your prompt, so your
phone notifies: Telegram never notifies for an edit. A cancelled turn, or one stopped on an error, says so the same
way. A prompt you send while the agent works gets its 👀, and its own live message when its turn starts. A turn the
agent starts by itself (woken by its background work) while you're away gets one too, and so does a turn already
running when you go away.

It's edited at most once every 10 seconds (`+my/telegram-crew-live-interval`), only when something changed, and not
at all while the bot has messages waiting to go (`+my/telegram-crew-backlog`): answers and questions go first. If you
delete it, it's no longer edited, and isn't posted again for that turn. When Emacs quits, the crew closes or the
agent's session ends mid-turn, it says so and stays.

`(setq +my/telegram-crew-live nil)` in `config.el`: no live messages.

## Back at Emacs

Back from [away](presence.md), a notice says how much went to Telegram, how much you answered there, and what still
waits. "Show" lists them, and `RET` on one opens what it's about. `M-x +my/telegram-away-show` shows the list again.

## The bot's commands

From your phone, in the bot's chat (its menu lists them):

| Command | What |
|---|---|
| `/status` | What waits for you (each sent again, with its buttons), your crews and whether you're away, then each linked crew's board |
| `/away [note]` | You're away: your crews' agents answer you in their topics |
| `/quiet [08:00 or 2h]` | Nothing reaches you until then (08:00 by default) |
| `/here` | You're back: nothing comes, but answers to what you wrote from Telegram |
| `/help` | The commands |

Sessions outside a crew, and workflows' runs, don't reach Telegram: answer them in Emacs.
