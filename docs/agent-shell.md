# Your agent

A coding agent runs in an Emacs buffer through [agent-shell](https://github.com/xenodium/agent-shell). Yours is chosen
in `config.el`, Claude Code here. It can be any agent agent-shell speaks to over ACP: Codex, Gemini CLI, OpenCode, Qwen
Code, GitHub Copilot's CLI, Goose, Cursor's agent...

```elisp
(setq agent-shell-preferred-agent-config 'claude-code)   ; or codex, gemini-cli...; nil: asked each time
```

| Key | Action |
|---|---|
| `SPC o c` | A session with your agent, in the window you're in. It asks for a new one or one to resume. The file there stays as a tab |
| `SPC o C` | The same with [another agent you use](#other-agents-beside-yours) |
| `RET` | Send the prompt, in insert and normal state |
| `S-RET` | A newline in the prompt |
| `Option+Enter` (Linux: `Alt+Enter`) | Send the error at point or the selection to the agent |
| `M-x agent-shell` | Start any other agent, picked from agent-shell's list |

## Setting it up

- `scripts/tools.sh` installs your agent's adapter, or its CLI.
- It installs those of the [other agents you use](#other-agents-beside-yours) too.
- To install only some, once, name them in `AGENTS`: `AGENTS="codex gemini-cli" scripts/tools.sh`.
- Claude Code logs in with the `claude` CLI's login. Run `claude` once in a terminal.

Set these in `config.el`:

| Setting | Default | What |
|---|---|---|
| `agent-shell-preferred-agent-config` | `'claude-code` | Your agent. `nil` asks each time |
| `+my/more-agents` | `nil` | The [other agents you use](#other-agents-beside-yours), a list |
| `+my/agent-shell-insert-ret-newline` | `nil` | `t` makes `RET` in insert state a newline. The prompt is then sent with `RET` from normal state |
| `agent-shell-context-sources` | `'(annotations files region)` | What a new session's prompt starts with: the buffer's [comments](#comments-for-the-agent), or else files or the selection. Add `error` and `line` for the error at point, or else the line you're on |
| `agent-shell-remember-sessions` | `t` | Offer to [restore the sessions that were open](#sessions) when Emacs closed. `nil` turns this off |
| `+my/agent-shell-nyan-bar-length` | `16` | The width of Nyan Cat in a session's mode line, in 8-pixel units. nyan's own is 32 |
| `+my/agent-shell-busy-frames-per-second` | `5` | How many frames a second a working session's spinners move. agent-shell's own is 10 |

## Other agents beside yours

List them in [`.local/init.el`](local.md), by agent-shell's names (`codex`, `gemini-cli`, `opencode`, `qwen-code`,
`copilot`, `goose`, `cursor`...):

```elisp
(setq +my/more-agents '(codex gemini-cli))
```

- `SPC o C` starts the one in the list, in the window you're in. With several, it asks which.
- `scripts/tools.sh` installs their adapters beside your agent's. It reads the list as text: keep it on one line that
  starts with `(setq`.
- `scripts/config-reload.sh .local/init.el` loads a change to the list into your running Emacs.
- On a new machine, write `.local/init.el` before you run `scripts/tools.sh`.
- `agent-shell-preferred-agent-config`, set there on a line of its own, changes your agent, for `scripts/tools.sh` too.

## Sessions

- A session's buffer is named after its agent: `Claude`, then `Claude<2>` and `Claude<3>`, in whichever project they
  run. Other agents' are named the same way (`Codex`, `Gemini`...). A session keeps its name: no title is added to it,
  and `Claude<2>` stays `Claude<2>` once `Claude` is closed.
- A session starts in insert state. Its prompt is empty but for what you chose: the buffer's
  [comments](#comments-for-the-agent), the selection, dired's marked files (or those in the selection there), or the
  image you're on.
- After Emacs restarts, the first session you start asks whether to restore those that were open ("Restore 3
  agent-shell sessions?"). Answer no, and it doesn't offer them again. It asks only while no session is open, a crew's
  agents included. `agent-shell-remember-sessions` set to `nil` [turns this off](#setting-it-up).
- A session's mode line shows an animated Nyan Cat for where you are in the conversation. Other buffers' mode lines
  don't.
- While its agent works, a session shows agent-shell's own spinners, in its header line and before its prompt. They
  move 5 frames a second, not agent-shell's 10, so a working session you can see isn't redrawn 10 times a second.
- Sessions are told they run in Emacs. `path:line` references and paths alone on a line become links (PDFs and
  documents with a preview), images show inline in the theme's colours, and the agent can ask Emacs what you're
  looking at.
- Every agent is told the same. It's in the agent's system prompt where it takes one from Emacs, as Claude Code does.
  Otherwise it comes before the first message of a new session.
- `/` at the start of the prompt shows the agent's commands, then this config's skills
  ([In a session's / menu](ai-agents.md#in-a-sessions--menu)) and
  [other repositories'](ai-agents.md#skills-from-other-repositories).
- While you're in another app, a [notification](notifications.md) says when a session finished its turn, stopped on an
  error, or asks for your permission. It's titled by the session's agent.
- Several sessions can work on one project at once, as a crew. Each is an agent with a name, a role and its own git
  worktree, run from one app (`SPC o w`, [Agent workspace](agent-workspace.md)).

## What the agent shows you

The agent shows you information under its conversation, each kind as the element that fits it: figures, tables,
charts, diagrams, plans, changes. Its reply keeps the words ([Agent UI](agent-ui.md)).

- Its questions come there too, as interactive elements: a list to pick from, options side by side, a yes or no, a
  form. Your answer becomes its next prompt.
- Only a quick question, with 2 to 4 short options, comes as a form in the conversation. The agent waits for your
  answer.
- The form is Claude Code's `AskUserQuestion`, or another agent's own tool if it has one.

## Diagrams in replies

The agent's ```` ```mermaid ```` blocks are drawn as diagrams in its replies, in the theme's colours
([Mermaid](mermaid.md)). The agent is told to use them for diagrams.

| Key | Action |
|---|---|
| `RET` or a click, on a diagram | Open it at full size |

- A block is drawn once it's complete. Until then, its source shows.
- With an error, Mermaid's message shows under the source.
- A diagram is no taller than the window.
- Copying a reply as Markdown keeps the source, and so does the transcript.

## The agent's diffs

A change the agent asks permission for opens as a diff. The keys its header line names work in normal state.

| Key | Action |
|---|---|
| `v` (in the session) | Open the change as a diff, while the agent waits for your permission |
| `n` (in the session) | Reject the change, and interrupt the agent |
| `n` / `p` (in the diff) | The next / previous hunk |
| `y` (in the diff) | Accept the change |
| `RET` (in the diff) | Open the file at the change |

## Secrets always asked

Your agent always asks you before it reads the system's keyring: `security find-internet-password`,
`find-generic-password` and `dump-keychain`, `secret-tool lookup`, or an `emacsclient` call naming `auth-source`,
`secrets`, the keyring or a password. Even where a session allows every command. Claude Code's sessions get these as
their settings' `permissions.ask` ([Databases](database.md#your-agent-and-the-keyring)).

## Comments for the agent

Comment on lines of a file or a diff, Magit's too, then send the comments to an agent with the lines they're about.
Most other buffers work as well, but not a session's.

| Key | Action |
|---|---|
| `SPC o n n` | Comment on the line, or the selected lines. On a line with a comment, edit it |
| `SPC o n s` | Send the buffer's comments to the project's session, or [ask who gets them](#who-gets-the-comments) |
| `SPC o n ]` / `SPC o n [` | The next / previous comment |
| `SPC o n d` | Delete the comment on the line |
| `SPC o n D` | Delete all the buffer's comments |
| `SPC o c` | A new session. It offers to put the buffer's comments in its prompt, not sent |

- A comment shows under its lines, and follows them when the file is reverted or the diff refreshed.
- It's marked `stale` when its lines changed, or may be others with the same text. It's still sent, with the lines as
  they were.
- Each comment is sent with its file and line numbers, and the commit in a commit's diff. Once in the prompt, comments
  are gone from the buffer.
- `SPC o n s` only adds them to the prompt if you had typed something there. While the agent works, they wait for its
  turn to end.
- Comments aren't saved. Closing their buffer, or Emacs, asks first.

### Who gets the comments

When agents of the project's [crew](agent-workspace.md) are running, `SPC o n s` asks who gets the comments, in this
order:

1. **New session**
2. **The crew's running agents**, each with its name in its colour, `crew`, its role and what it's doing
3. **The project's other running sessions**
4. **Resume an earlier session**, which then asks which one. Conversations already open in a running session aren't
   listed.

- Quit the question, and the comments stay in the buffer.
- An agent still waking up can't take them yet. The comments stay, to send again in a moment.
- In a file of an agent's own worktree, `SPC o n s` asks nothing: they go to that agent.

## Drawing for the agent

In a session's buffer, `C-c C-d` opens a new [drawing](drawings.md) in a new pane. It's saved in the project's
`.agent-shell/drawings/`.

| Key | Action |
|---|---|
| `C-c C-d` (`SPC m d`), in a session | A new drawing for the agent |
| `C-c C-c` | Insert it into the prompt as an image, and close it |
| `C-c C-k` | Discard it |
| `M-p` / `M-n` | An earlier drawing instead, to change and insert again |

- The image is a PNG beside the drawing.
- An agent that takes no images gets the drawing's file instead, to read itself.

## Telegram messages for the agent

`C-c C-t` (`SPC m a`) on a message in a [Telegram](telegram.md#for-your-agent) chat puts it in the prompt of the
project's session, else the one you used last, not sent.

## Issues for the agent

In a project that tracks its [issues](issues.md) with Beads, the agent works with them through `bd`. Each `bd` command
the agent runs refreshes the issue lists and issues you have open, so its changes show as it makes them.

| Key | Action |
|---|---|
| `C-c C-i` (`SPC m i`), in a session | Pick one of the project's open issues for the prompt, drawn as the issue list draws them |
| `C-c C-a` (`SPC m a`), on an issue | Put it in the prompt of the project's session, from the list or the issue's own buffer |

- The picker draws each issue as the [issue list](issues.md) does: its status, priority and type, its id and title,
  an epic's progress, its labels as tags, and who has it. They're grouped as you'd take them: Ready (nothing open
  blocks it), In progress, Blocked, Deferred, P0 first in each. A long title is cut to fit, so what follows it shows.
- An issue goes into the prompt as `Beads issue ID: title`, for you to say what to do with it on the empty line
  above it.
- A session started in the project is told it uses Beads, with Beads' own guide for agents (`bd prime`).
- Some projects' Claude Code settings run `bd prime` as a session starts, with a SessionStart hook. This config's
  `.claude/settings.json` does. Claude Code then gets the guide from there, not twice.
- An agent of a [crew](agent-workspace.md) gets another guide, `scripts/beads-prime.sh`: it moves issues with the crew's
  commands, never with `bd`. This config's hook runs the script, which gives any other session `bd prime`'s guide.
- Another agent reads none of those settings, and is given the guide.

## Profiling Emacs

When Emacs is slow, record a profile and hand it to your agent.

| Key | Action |
|---|---|
| `SPC h T` | Start the profiler. Do what's slow, then press it again to stop |

- The profile is written as text under `~/.config/emacs/.local/cache/profiles/`.
- A message says where it is, and tells the agent to read the [`emacs-profiling` skill](ai-agents.md) first. The
  message is also copied, to paste to your agent.
