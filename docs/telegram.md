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
   Topics** comes ticked.

The crew is linked there at once. The link is good for 10 minutes. A group that isn't ready (its topics off, the bot
not its admin) says what to turn on, with a **Check again** button. The group's name is yours: the bot never changes
it.

By hand instead: add the bot to the group, make it an admin with **Manage Topics**, then send `/link` there. The crews open in Emacs come as buttons: press the one to link.

The bot hears you there, and you alone. Added to a group by anyone else, it leaves. @BotFather must let your bot join
groups (`/setjoingroups`: Enable, its default).

Each computer needs a bot of its own: Telegram gives a bot's messages to one program only, so two Emacs sharing a bot
lose messages to each other.

Each agent of the crew gets a topic of its own, named by its name and role (`ada · builder`), in its colour. An agent
renamed renames its topic. One that leaves the crew, or a crew closed, closes its topics, and they open again when it's
back: the same topics, after Emacs restarts too. A big crew can open them [on demand](#an-agents-thread-on-demand)
instead. The group has six more topics: [Agents](#the-agents-topic), [Monitors](#the-monitors-topic),
[Activity](#the-activity-topic), [Requests](#the-requests-topic), [Issues](#the-issues-topic) and
[Pulse](#the-pulse-topic).

| Where | What goes there |
|---|---|
| General | Talking to the crew: `#ada`, `#all`, voice notes, replies. `/status` sends the [crew's board](#the-crews-board) |
| An agent's topic | What you write it, its answers, its raised hands, its [live message](#an-agent-at-work), its [card](#an-agents-card) |
| Agents | A message per agent: the whole crew at a glance, and the last answer of one without a topic |
| Monitors | A message per monitor, if the crew has any |
| Activity | The crew's feed while you're away: what its agents did, a line each |
| Requests | What an agent without a topic asks you, a request each, answered there |
| Issues | The work in progress and next up, if the crew's project tracks its issues with Beads |
| Pulse | How the crew is doing as a whole: what it closed, what it costs, where work waits, who has stalled |

What you write in an agent's topic goes to it, as from the crew's room: a 👀 on your message says it went, queued while
the agent works. The Activity panel shows it, from Telegram. In General, start with `#ada`, `#builder` (its first free
one) or `#all`. A reply to an agent's message goes to that agent, wherever it is.

The agent gets your message starting with `[Telegram]`, so it knows you read its answer on a phone, and keeps it short:
the answer first, about five lines, no tables, diagrams or canvas. Your answers to its questions go as you wrote them,
and so does a command for it (`#ada /compact` in General).

While you're [away](presence.md), each agent answers you in its topic after each turn, whoever started it: what it
said after its last tool call. Its raised hands come there with their buttons, and what it sends you with
`cmd/telegram`. An agent without a topic of its own answers on its message in the [Agents topic](#the-agents-topic)
instead. A turn you started from Telegram answers you there even while you're at Emacs, in full, its answer a
reply to your message. If it ends with the agent waiting on its background work ("I'll pick it up when it finishes"),
the turn the agent starts by itself when that work ends answers you there too, in full, a reply to the same message:
the result you asked for reaches you. So on, until a turn ends with nothing left running, or you write to the agent
from Emacs. While the turn runs, a [live message](#an-agent-at-work) says what the agent is doing. Meanwhile, the
[Activity topic](#the-activity-topic) gets what the crew's room says: agents joining, leaving or stuck, what they did
to issues, their messages to each other, and what a crew's monitor tells you.

A turn you didn't start from Telegram (an issue's report, a loop's turn) answers you in short, to read on your phone:
its first paragraph, with a **More** button under it. **More** sends the rest as a reply to it, in several messages if
long, and the button goes. A first paragraph longer than 600 characters is cut after its last sentence before them;
a heading alone takes the paragraph under it along. An answer that short comes as it is, without the button. A turn
that was cancelled or stopped on an error says so under its first paragraph. The whole answer stays in Emacs. While
the bot has many messages waiting to go, an agent's answers wait and come together in one message, each cut on its
own, their rests behind one **More**. A **More** sent before Emacs restarted no longer works: read the answer in
Emacs.

| Setting | Default | What |
|---|---|---|
| `+my/telegram-crew-forward-brief` | `t` | Answer in short the turns you didn't start from Telegram. `nil`: every answer in full |
| `+my/telegram-crew-forward-brief-max` | `600` | Characters of a first paragraph beyond which it's cut at a sentence's end |

A raised hand's buttons go as many in a row as a phone shows them uncut: three when each is 7 characters at most, two
when 14, else one. An option too long for a button of its own (Claude Code's "don't ask again" ones, with the command
or folder in it) is cut there, and comes whole in the message, above the buttons:

```text
ada (builder) wants to run git log

• Yes, and don't ask again for…: Yes, and don't ask again for git log commands (!)

[Yes (y)]
[No (C-c C-c)]
[Yes, and don't ask again for…]
```

Its button answers with the whole option. Two options cut alike are numbered first (`2. Yes, and always allow acce…`).
The same in the [Requests topic](#the-requests-topic) and in General.

While an agent asks you something in its session (Claude Code's questions, Qwen Code's), what you write in its topic is
its answer, in your own words, not a new message queued behind it. Its question comes with its options as buttons, and
says when your own words answer it. A 👀 on your message says it went, its question's message shows what you answered,
and the rest of its turn answers you there. In General, a reply to its question does the same. A question your words
can't answer (one without a free answer, another kind of field) says so: answer it with its buttons, or in Emacs.
Nothing is sent then.

When it asks several questions at once (or one picking several options), each comes as its own message under its
raised hand's, with its options as buttons, the recommended one marked ⭐:

```text
❓ 1/2 · Next
Restore or rebuild?

• Restore: from the last backup
• Rebuild (Recommended): from scratch

Pick one, or reply to this with your own answer.

[Restore]
[⭐ Rebuild]
```

A button picks that answer without sending it yet, and shows ✓. On a question picking several, each press picks or
unpicks one. A reply to a question's message is your own answer to it, if it takes one: a ✍ on your reply, and the
message shows it. The last question has **Submit** and **Decline** under it. **Submit** sends every answer at once, and
says so if one is left without an answer: nothing is sent then. **Decline** answers none. Once answered, each question's
message shows its answer and its buttons go. Answered in Emacs first, each says so. What you write in the agent's topic
without replying to a question isn't sent: the bot tells you how to answer.

Send a voice note instead of typing: it's transcribed on this machine, as [voice input](voice.md) does, and heard back
("Heard: ...") with what to do. In an agent's topic, Send (its answer, while it asks you). In General, a button per
agent and All. A reply to a raised hand that names one of its options ("allow it") offers that option, and a reply to
one of several questions keeps it as your answer to that one, until you **Submit**. Nothing goes before you press.
Notes are at most 5 minutes.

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
| `/status` | In General, the [crew's board](#the-crews-board). In an agent's topic, [its card](#an-agents-card), with its buttons |
| `/sleep` | Put the agent to sleep. While it works, waits on its background work or asks you, the bot asks first |
| `/wake` (or `/wakeup`) | Wake it, with a fresh session. With its role at its max, the bot says so and does nothing |
| `/loop on`, `/loop off` | Turn its loop on or off. `/loop` alone says whether it's on, with a button to turn it |
| `/reset` | Start it fresh, its conversation gone. Its worktree, branch and issue stay. While it works, asked first |
| `/stop` | Stop its turn: its context is kept |
| `/show ID` | Anywhere in the group: issue `ID` in full, a reply to it (see [the Issues topic](#the-issues-topic)) |
| `/pulse` | Anywhere in the group: the crew's pulse now, new messages, a reply to it (see [the Pulse topic](#the-pulse-topic)) |
| `/chat NAME` | [On demand](#an-agents-thread-on-demand): open the agent's thread |
| `/close` | On demand, in an agent's thread: close it (`/close NAME` elsewhere) |

Telegram gives a group one command menu, shared by General and every topic. A linked group's menu lists `/status`,
`/sleep`, `/wake`, `/loop`, `/reset`, `/stop`, `/show`, `/pulse`, `/chat` and `/close`. A group not linked lists
`/link`. `/link` and `/unlink` still work when typed.

### An agent's thread, on demand

A crew's agents get their topics one of two ways:

| Mode | What |
|---|---|
| Per agent (the default) | Each agent has a topic of its own, always, as above |
| On demand | An agent has no topic until you open its thread. Its leads keep their own topics |

On demand, the group shows General, a topic per lead, Agents, Monitors, Activity, Requests, Issues and Pulse, and
nothing else until you open an agent's thread: press **💬 Chat** on its message in the [Agents topic](#the-agents-topic)
(or on its [card](#an-agents-card)), or send `/chat ada`. Its thread is made, named and coloured as a topic is, and
says what it's for, with a **✕ Close chat** button. From then on, what you write there goes to the agent, and its
answers, its questions and its [live message](#an-agent-at-work) come there. Its message in Agents links the thread,
and its **💬 Chat** button becomes **✕ Close chat**:

```text
🔵 ada · builder
🪑 at the desk · 3m
📋 shop-7 Fix the parser's last token
loop off
💬 its chat is open

[✕ Close chat]
[💤 Sleep] [🔁 Loop on]
[↺ Reset]
```

Until then, its answers go on its message in Agents and its questions to [Requests](#the-requests-topic). A turn you
start in General (`#ada`) answers you there, its live message too, the agent's name on top. A question asked first
from its message's buttons (**Sleep** while it works) comes to General.

**✕ Close chat** (in the thread, or on its message in Agents), or `/close` in the thread, closes it: its topic is
deleted, with its messages (a closed topic would stay in Telegram's list). The agent is back to its message in Agents
and to Requests. A raised hand still waiting in the thread is asked again in Requests; anything else waiting there (a
question it sent you with `cmd/telegram`) comes again in General, its name on top. Its conversation stays in Emacs, in
its session. An open thread closes with the crew and opens again when it's back; an agent that leaves the crew has its
thread deleted.

Each crew says its mode in its `crew.json`
([the saved crew](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/agents.md#the-saved-crew)), under
`settings`:

```json
{
  "settings": {
    "telegram": { "threads": "on-demand" }
  }
}
```

`"per-agent"` for the default. Edit it by hand, then press `gR` in the crew's workspace to read it again. A crew whose
`crew.json` doesn't say takes `+my/telegram-crew-threads`:

| Setting | Default | What |
|---|---|---|
| `+my/telegram-crew-threads` | `per-agent` | The mode of the crews whose `crew.json` doesn't say: `per-agent` or `on-demand` |

Switched on demand in a linked crew, each agent's topic is deleted but a lead's, and but one where something waits for
you (a raised hand, a question, a turn you started from Telegram): that one stays as its thread, until you close it.
The closed topics of agents no longer in the crew go too.
Switched back per agent, each agent gets its topic again. General says which. A crew switched while it was closed is
laid out as it opens.

### The crew's board

`/status` in the group's General sends the crew's board: a new message saying what each agent is doing now.

```text
crew · shop · updated 14:32

🔵 ada · builder
⚙️ working · 12m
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
shows ✋, what it asks and a link to its topic (to its request, when it's in [Requests](#the-requests-topic)); a stuck
agent ⛔ and why. Under the agents, the issues ready for the crew's roles. Each issue shows its full title. A board too
long for one message cuts the titles; still too long, it shows each agent's name and state only.

It isn't pinned or updated after: send `/status` again for the latest. In your chat with the bot, `/status` sends
each linked crew's board.

### An agent's card

`/status` in an agent's topic (or `/status ada` anywhere in the group) sends its card: a new message saying what the
agent is doing now, with its buttons.

```text
⚙️ working · 12m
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
its issue with its full title, its branch, the file and line it's in, the files it changed, its loop, and the events
waiting for it.

| Button | What |
|---|---|
| **Sleep** / **Wake** | Put it to sleep, or wake it (whichever applies) |
| **Loop on** / **Loop off** | Turn its loop on or off |
| **Reset** | Start it fresh |
| **Stop** | Stop its turn (only while it works) |

They do what the commands do. An agent at rest (at the desk, done, napping) sleeps or resets at once. One working,
waiting on its background work or asking you gets a question first (**Sleep** / **Cancel**, **Reset** / **Cancel**),
and its turn is cut only then. Each action is said in its topic and in the crew's room, as yours from Telegram. The
buttons work on any card, after Emacs restarts too. Like the board, a card isn't pinned or updated after: send
`/status` again for the latest.

In a group linked when the board and the cards were pinned and kept up to date, the bot deletes them once as it
starts. One Telegram won't let it delete is unpinned and left saying it's no longer updated.

### An agent at work

A turn that answers you in Telegram (one you started there, or any while you're away) gets a live message in the
agent's topic as it starts, without a notification. For a prompt you wrote in its topic, it's a reply to it, right
under your message. It's edited in place as the agent works, never a new message:

```text
⚙️ working · 3m
▶️ Run the unit tests
📍 src/lexer.rs:120
[⏹ Stop]
```

It shows the agent's state and for how long (a raised hand: what it asks), the tool it runs now, and the file and line
it's in. The raised hand's own message, with its buttons, still comes as a message of its own, and notifies.

Its **Stop** button stops the turn as `/stop` does, without asking first: the agent keeps its context, and the bot says
so in its topic. It stays on the message as it's edited, and is gone once the turn ends. Pressed when the agent no
longer works, it stops nothing and says so.

When the turn ends, the live message is deleted and the answer comes as a new message, a reply to your prompt, so your
phone notifies: Telegram never notifies for an edit. A cancelled turn, or one stopped on an error, says so the same
way. A prompt you send while the agent works gets its 👀, and its own live message when its turn starts. A turn the
agent starts by itself (woken by its background work) gets one too while you're away, or when it carries on a turn
you started from Telegram, and so does a turn already running when you go away.

It's edited at most once every 10 seconds (`+my/telegram-crew-live-interval`), only when something changed, and not
at all while the bot has messages waiting to go (`+my/telegram-crew-backlog`): answers and questions go first. If you
delete it, it's no longer edited, and isn't posted again for that turn. When Emacs quits, the crew closes or the
agent's session ends mid-turn, it says so and stays.

`(setq +my/telegram-crew-live nil)` in `config.el`: no live messages.

### The Agents topic

A linked crew's group has a topic named **Agents**, its icon 🤖, with one message per agent of the crew: the whole crew
at a glance on your phone. Each message is the agent's [card](#an-agents-card) under its name, with the card's buttons:

```text
🔵 ada · builder
⚙️ working · 12m
📋 shop-7 Fix the parser's last token
⑂ feat/shop-7-parser
📍 src/lexer.rs:120
🔁 loop on

[💤 Sleep] [⏸ Loop off]
[↺ Reset] [⏹ Stop]
```

The buttons work as on a card, but the topic holds only the agents' messages: what a button did shows as a short popup
on your phone ("ken is asleep now."), and so does an error. A question asked first (**Reset** or **Sleep** while the
agent works) goes to the agent's own topic, with its buttons, and the popup says so ("Asked in ada's topic."); on
demand, its thread closed, to General. The crew's room still says what was done, as yours from Telegram. On demand,
an agent's message has **💬 Chat** or **✕ Close chat** on top (see [on demand](#an-agents-thread-on-demand)).

A raised hand links to the agent's topic. The messages aren't pinned, and come without a notification. An agent that
joins the crew gets a message; one that leaves has its message deleted.

While you're [away](presence.md) (or quiet), each message is edited in place as its agent changes: its state, its
issue, where it is, its loop. Telegram never notifies for an edit. When you're back at Emacs, each message is edited
once more to end with "not updated since 14:32: you're at Emacs", and stays so. When you're away again, they're
brought up to date at once.

A message is edited at most once every 30 seconds (`+my/telegram-crew-agents-interval`), only when it changed, and not
at all while the bot has messages waiting to go (`+my/telegram-crew-backlog`). While nothing happens, it's looked at
every 5 minutes, for how long the agent has been in its state.

An agent without a topic of its own (on demand, its thread closed) has nowhere else to answer you, so its message
here ends with its last answer,
in short as in a topic: its first paragraph, cut at a sentence's end, and whether it was cancelled or stopped on an
error. The message is edited as soon as the turn ends, without a notification:

```text
🔵 ada · builder
🪑 at the desk · just now
📋 shop-7 Fix the parser's last token
loop off

💬 Fixed the parser test: the lexer dropped its last token.
```

It's the answer of the agent's last turn you didn't start from Telegram (an issue's report, a loop's turn), even one
that ended while you were at Emacs: you see it once you're away. A turn you started from Telegram answers you where
you wrote, and leaves the message as it was. When the
agent's topic opens, the answer comes there in full, so nothing is lost, and the message no longer shows it. Emacs
keeps it until it restarts.

When the crew closes, each message says so, its buttons gone, and the topic closes. When the crew is back, the topic
opens again and the same messages are brought up to date, after Emacs restarts too. A message you delete there is
posted again; a deleted topic is made again.

When an update of this config changes a message's buttons (new ones, or laid out in other rows), the messages already
in the topic get them too, their text as it is: as the bot starts or the config is loaded again, or, while you're at
Emacs, once you're away.

In the Agents topic, a reply to an agent's message goes to that agent, and `#ada`, `#builder` or `#all` work as in
General.

`(setq +my/telegram-crew-agents nil)` in `config.el`: no Agents topic.

### The Monitors topic

A linked crew that has [monitors](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) gets a topic
named **Monitors** in its group, its icon 👀, with one message per monitor, so you can see on your phone what they did
while you were away. A crew without monitors has no such topic. Each message has the monitor's name and whether it's on,
then when it fires and what it does, its last firing and its outcome, and when it fires next:

```text
⏲ unstick · on
When: an agent stalled 20m · Do: message it (3 tries)
Last: 08:52 → linus, try 1 of 3: linus moved ✓
Next: 09:10

no change since 08:53

[⏸ Pause] [⚡ Run now]
[🕘 Firings]
```

A paused monitor shows ⏸. One that doesn't run says why: 🔒 not trusted yet, or ⛔ refused. A firing shows up once its
outcome is known: whether the agent moved within the monitor's cooldown, or what its action did. The messages aren't
pinned, and come without a notification. A monitor added to `.agent-workspace/monitors/` gets a message; one removed
has its message deleted.

A temporary monitor (one an agent or a script made with `agent-workspace monitor add`, which ends by itself) shows ⏳
on its first line, with how it ends and who made it ("the shell" when no agent did):

```text
⏲ wait-barbara · on · ⏳ once, until 18:30 · made by ada
When: barbara at rest · Do: message ada
```

When it ends (it fired once, its time is up, or someone removed it), its message says why at once, even while you're at
Emacs, and loses its buttons. It stays for half an hour (`+my/telegram-crew-monitors-ended-shown`, in seconds) so you
can see it ended, then it's deleted, even if Emacs restarted meanwhile:

```text
⌛ wait-barbara · ended: it fired once · made by ada
When: barbara at rest · Do: message ada
Last: 18:02 → ada: sent ada: barbara is at rest. ✓

this message is deleted at 18:32
```

A temporary monitor made again with the same name before then takes that message back.

| Button | What |
|---|---|
| **Pause** / **Resume** | Pause the monitor, or resume it (whichever applies), as `p` does in the app |
| **Run now** | Fire it once now, as `x` does in the app, after asking **Run** / **Cancel** |
| **Firings** / **Hide firings** | Show its recent firings in its message, or hide them |

The topic holds only the monitors' messages: what a button did shows as a short popup on your phone ("Monitor unstick
paused."), and so does an error. Pausing and resuming show on the monitor's message at once, even while you're at
Emacs, and the monitor stays paused after Emacs restarts. **Run now** asks first, on the message itself: its buttons
become **Run** and **Cancel**, and come back once you press one. A monitor that's paused, not trusted yet or refused
says why instead. Once it ran, the popup says what it did:

```text
⚡ Ran unstick now: 09:12 → linus, try 1 of 3: sent linus: You've shown no progress… · ⏳ waiting for linus to move
```

Its outcome shows in **Firings** once it's known, and on the monitor's message while you're away. **Firings** adds the
monitor's last 10 firings to its message, under its status, the newest first: when, to whom, what it did and its
outcome, or that it's still waiting for it. They stay until you press **Hide firings**, or until the message's first
update ten minutes later:

```text
⏲ unstick · on
When: an agent stalled 20m · Do: message it (3 tries)
Last: 09:12 → linus, try 1 of 3: linus moved ✓

🕘 Its last 2 firings, the newest first:
09:12 → linus, try 1 of 3 (by you): sent linus: You've shown no progress… · linus moved ✓
08:52 → ada, try 1 of 3: sent ada: You've shown no progress… · ada moved ✓

[⏸ Pause] [⚡ Run now]
[🕘 Hide firings]
```

Each action is said in the crew's room, as yours from Telegram. The buttons work after Emacs restarts too. A monitor
removed meanwhile, or a crew closed in Emacs, says so. Trusting a monitor stays in Emacs, where you can read its file
first.

The messages follow the same rules as the [Agents topic](#the-agents-topic). While you're away (or quiet), each is
edited as its monitor changes and ends with "no change since 08:53": when its monitor's part of the message last
changed. A monitor that hasn't fired keeps that time, with its day if it wasn't today ("no change since 18 Dec 15:08").
Back at Emacs, each ends with "not updated since 14:32: you're at Emacs", until you're away again, and its time stays
as it was. A message is edited at most once every 30 seconds (`+my/telegram-crew-monitors-interval`), only when it
changed. The topic closes with the crew and opens again when the crew is back, with the same messages, after Emacs
restarts too. A monitor removed while Emacs wasn't running has its message deleted when its crew opens.

In the Monitors topic, `#ada`, `#builder` or `#all` work as in General.

`(setq +my/telegram-crew-monitors nil)` in `config.el`: no Monitors topic.

### The Activity topic

A linked crew's group has a topic named **Activity**, its icon 📰: the crew's feed, to scroll through on your phone.
General stays for talking to the crew. While you're [away](presence.md), what the crew's room says goes there, a line
each:

```text
🔵 ada: claimed shop-7 · Fix the parser's last token
🟣 ken → ada: What does the lexer return? · 📋 shop-7 Fix the parser's last token
🟢 eve (tester) joined · worktrees/tester-eve ⑂ agent/eve
🟣 ken: ⚠ stuck: rate limited
⏲ Monitor unstick: linus stalled 1h, after 3 tries
```

Agents joining, going home, started again, renamed, leaving or stuck; what they did to issues (claimed, handed on,
closed); their messages to each other; and what a crew's
[monitor](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/monitors.md) tells you (after its last try),
instead of a notification. Each line has the agent's colour and name, what happened, and the issue's id and title when
there is one. Nothing there asks you anything: an agent's answers and raised hands come in its own topic (its raised
hands in [Requests](#the-requests-topic) when it has none).

The lines come without a notification. The first goes at once. Those of the next minute
(`+my/telegram-crew-room-batch`) come together, in one message, and so do all of them while the bot has many messages
waiting to go (`+my/telegram-crew-backlog`).

The topic is made as the group is linked (a group linked before gets it as the bot starts). It closes with the crew,
after its last lines, and opens again when the crew is back: the same topic, after Emacs restarts too. A deleted topic is made again with its next line. While the bot
can't make it (not an admin with **Manage Topics**), the lines go to General.

In the Activity topic, `#ada`, `#builder` or `#all` work as in General.

`(setq +my/telegram-crew-activity nil)` in `config.el`: no Activity topic, the feed in General.

### The Requests topic

A linked crew's group has a topic named **Requests**, its icon ❓. What an agent asks of you (a permission, a question,
a decision: its raised hand) comes there when the agent has no topic to ask in: [on demand](#an-agents-thread-on-demand),
its thread closed, or Telegram refused to make one. An agent with its topic asks there, as above.

Each request says who asks, in the agent's colour, and its issue, then what it asks, with its options as buttons:

```text
🔵 ada · builder
📋 shop-7 Fix the parser's last token

✋ asks: Restore or rebuild?

Or reply to this with your own answer.

[Restore] [Rebuild]
```

A button answers it. A question that takes your own words is answered by a reply to its request, in your words. Several
questions come each as its own message under the request, answered as in an agent's topic, then **Submit**. What you
write there without replying gets told how; `#ada`, `#builder` or `#all` work as in General.

Once a request is answered, its message says what was chosen and by whom, its buttons gone, so what still waits shows
at a glance:

| How | Its message ends |
|---|---|
| A button, from Telegram | ✓ Rebuild · you, from Telegram |
| Your words, a reply | ✓ answered: rebase it first · you, from Telegram |
| Several questions, Submit | ✓ Next: Rebuild; Branches: main, next · you, from Telegram |
| Several questions, Decline | ✓ declined · you, from Telegram |
| In Emacs | ✓ answered in Emacs |
| The agent went on without it | — no longer asked: ada is at the desk now |
| A button pressed after its hand changed | — not answered: ada no longer asks that |
| The crew closed in Emacs | — no longer asked: its crew closed in Emacs |

The topic is made as the group is linked, closes with the crew (what still waits saying so) and opens again when it's
back: the same topic, after Emacs restarts too. Deleted in Telegram, it's made again with the next request, which goes
to General meanwhile.

`(setq +my/telegram-crew-requests nil)` in `config.el`: no Requests topic. An agent without a topic then asks in
General, its name on top.

### The Issues topic

A linked crew whose project tracks its issues with [Beads](issues.md) has a topic named **Issues** in its
group, its icon 📝: what's being done and what comes next, to see on your phone while you're away. It has two messages:

```text
🛠 In progress · 2

• shop-7 Fix the parser's last token
🔵 ada · 25m
• shop-9 Review the lexer
🟣 ken · 1h 5m

[shop-7] [shop-9]
```

```text
⏭ Next up · 14

1. shop-12 · builder: Escapes in strings
2. shop-15 · reviewer: Review the docs
3. shop-11 · no role: A label to pick
...
… and 4 more

✅ 5 closed today · ⛔ 3 blocked

[shop-12] [shop-15] [shop-11]
...
```

**In progress**: each issue in progress, its id and title, the agent holding it (its colour and name; someone not in
the crew, their name) and for how long. **Next up**: the ready issues in the order the roles' loops take them, the
highest priority first, each with the role its labels go to; the first 10, then how many more. Under them, how many
issues were closed today and how many are blocked. The ids are as the crew's issue list shows them, without the
project's prefix.

Each issue listed has a button, its id as the message shows it: pressed, the issue comes in full as a reply to that
message: its title, type, priority, status and who has it, its labels, its epic, its description, design, acceptance
criteria and notes. The buttons go in the issues' order, as many in a row as a phone shows uncut: three when each id
is 7 characters at most (`shop-12`), two when 14 (`shop-12.10`), else one. `/show shop-12`, anywhere in the group,
does the same as a reply to your command, with the crew closed in Emacs too. Both work after Emacs restarts. An id
with no issue says so.

The messages follow the issues as the crew's app fetches them (as it opens, after an agent's `bd` command, at the end
of each turn, as `.beads` changes). As in the [Agents topic](#the-agents-topic), they're edited only while you're
[away](presence.md) (or quiet): at most once every 30 seconds (`+my/telegram-crew-issues-interval`), only when they
changed, never while the bot has many messages waiting to go. Back at Emacs, each ends with "not updated since 14:32:
you're at Emacs"; away again, they're brought up to date at once. While nothing changes, they're looked at every 5
minutes, for how long each issue has been in progress. The messages aren't pinned, and come without a notification.

The topic is made as the group is linked; its messages come with the crew's first fetch. It closes with the crew, each
message saying so, and opens again when the crew is back: the same messages, after Emacs restarts too. What you write
there without a command gets told how to see an issue; `#ada`, `#builder` or `#all` work as in General.

`(setq +my/telegram-crew-issues nil)` in `config.el`: no Issues topic.

### The Pulse topic

A linked crew has a topic named **Pulse** in its group, its icon 📈: how the crew is doing as a whole, as the crew's
pulse shows it in Emacs, to see on your phone while you're away. It has three messages:

```text
📈 Now

✅ 12 closed today · 64 in 7 days · busiest Tue 15: 18
⏱ Claimed → closed: 25m (p90 2h 10m)
📥 Filed → closed: 3h (p90 1d 2h)

▶️ 4 working · 💤 1 napping · ✋ 1 with a hand raised

⚠️ Bottleneck · reviewers: 5 waiting, oldest 2h, clears in ~1h 10m, ~35m with 2

🚧 Stalled · 1 agent
🔵 ada · shop-7 · 22m
↳ tests/run.sh all · usually 8m

✋ Waiting on you · 1 · longest 12m
🟣 ken · 12m: wants to run npm install
```

```text
🔀 Flow by role · 2 roles

builder · 🔵🟢 1/2 busy · 0 ready · 1 working · 10 done today · median 25m

reviewer ⚠️ · 🟣 1/1 busy · 5 ready · 1 working · 2 done today · median 18m · oldest waiting 2h 2m
· clears in ~1h 10m, ~35m with 2
```

```text
💰 Cost

Today: $12.40 · 3.2M tokens

By role · today · 7 days
builder 🔵🟢: $8.10 (2.1M) · $40.20 (11.0M)
reviewer 🟣: $4.30 (1.1M) · $19.80 (4.0M)
all: $12.40 (3.2M) · $60.00 (15.0M)

Costliest issues · 7 days
1. shop-7 · $5.20 · 1.2M · 🔵🟣 Fix the parser's last token
2. no issue · $1.10 · 300k · 🔵

14 days · Mon 7 → Sun 20
💵 ▁▁▂▃▂▁▁▃▄▃▂▃█▄ $120.00
✅ ▂▃▃▄▃▁▁▄▅▅▃▄█▅ 140 closed

Sent back · 7 days · 1
• Sat 14:20 · shop-9 reviewer → builder: Review the lexer
```

**Now**: the issues closed today and over the last 7 days, the busiest day, and how long issues take from claimed to
closed and from filed to closed (the median, and the p90 under which 9 in 10 fall). The agents working, napping and
with a hand raised. The worst bottleneck: the role whose ready issues wait longest with none of its agents free, and
when they clear at its pace (with one more agent too). Each agent stalled: its issue, for how long, what it's on and
how long that usually takes. The hands waiting on you, the longest first.

**Flow by role**: a line per role, its agents (their colours) and how many are busy, its issues ready, in progress and
closed today, its median from claimed to closed, its oldest issue waiting, and when its issues clear.

**Cost**: what the agents' turns cost today, by role today and over 7 days, the issues that cost the most over 7 days
(their titles whole, cut only if the message would be too long), the cost and the issues closed each day over 14 days
as a line of bars, and the issues sent back to a role that had them before over 7 days.

A part with nothing in it says so ("No stalls"). The ids are as the crew's issue list shows them, without the
project's prefix. The pulse's figures need the crew's app open in Emacs: until it is, the topic is empty. The cost and
what was sent back, which the pulse reads only while its pane is shown, are read for the topic too, in the background,
so they're there even if you never open the pulse in Emacs.

The messages follow the crew: its issues fetched, an agent changing its state, joining, leaving or renamed. As in the
[Issues topic](#the-issues-topic), they're edited only while you're [away](presence.md) (or quiet): at most once every
30 seconds (`+my/telegram-crew-pulse-interval`), only when they changed, never while the bot has many messages waiting
to go. Back at Emacs, each ends with "not updated since 14:32: you're at Emacs"; away again, they're brought up to date
at once. While nothing changes, they're looked at every 5 minutes, for how long things have waited. The messages aren't
pinned, and come without a notification.

`/pulse`, anywhere in the group, sends the pulse as it is now as new messages, the first a reply to your command, even
while you're at Emacs. In the bot's chat, `/pulse` sends each linked crew's.

The topic is made as the group is linked (a group linked before gets it as the bot starts). It closes with the crew,
each message saying so, and opens again when the crew is back: the same messages, after Emacs restarts too. A message
you delete is posted again, and a deleted topic is made again. What you write there without a command gets told how to
see the pulse; `#ada`, `#builder` or `#all` work as in General.

`(setq +my/telegram-crew-pulse nil)` in `config.el`: no Pulse topic.

## The bot's commands

From your phone, in the bot's chat (its menu lists them):

| Command | What |
|---|---|
| `/status` | What waits for you (each sent again, with its buttons), your crews and whether you're away, then each linked crew's board |
| `/pulse` | Each linked crew's [pulse](#the-pulse-topic), as new messages |
| `/away [note]` | You're away: your crews' agents answer you in their topics |
| `/quiet [08:00 or 2h]` | Nothing reaches you until then (08:00 by default) |
| `/here` | You're back: nothing comes, but answers to what you wrote from Telegram |
| `/help` | The commands |

Sessions outside a crew, and workflows' runs, don't reach Telegram: answer them in Emacs.
