# Shell commands

The commands in `cmd/` work with Emacs from a shell, for you, your scripts and your agents.

`cmd/agent-ui`, `cmd/agent-workspace` and `cmd/agent-workflow` talk to your running Emacs, which must be a server. They
reply with JSON on stdout, and exit with these codes:

| Exit code | Meaning |
|---|---|
| 0 | Done |
| 1 | Not done. The reply says why |
| 2 | A wrong use |
| 3 | No Emacs server to talk to |

## cmd/diff

`cmd/diff` resolves Git conflicts in the [three-pane merge](git.md#resolving-conflicts), one file after the other. It
uses your running Emacs if it's a server, or else starts a new one.

```sh
cmd/diff                 # every conflicted file of the repository
cmd/diff a.txt src/b.py  # those files
cmd/diff example         # the merge example
cmd/diff --list          # list the conflicted files
```

| Option | What |
|---|---|
| `-g`, `--gui` | Open a GUI frame |
| `-n`, `--new` | Always start a new Emacs |
| `-s NAME`, `--socket NAME` | Use the Emacs server NAME |
| `-l`, `--list` | List the conflicted files |

It exits with 0 when every file is resolved, 1 when files are still in conflict, and 2 for a wrong use.

To use it as Git's merge tool, run this once:

```sh
git config --global mergetool.doom.cmd '~/.config/doom/cmd/diff "$MERGED"'
git config --global mergetool.doom.trustExitCode true
```

Then `git mergetool -t doom` runs it.

## cmd/database

`cmd/database` lets your agent read the project's [databases](database.md): its tables, a table's columns, a query's
rows, as CSV. The project is the folder it runs in, with its `.databases.eld`.

```sh
cmd/database schema --connection dev            # every table's columns, keys, indexes (cached)
cmd/database connections                        # name, backend, access
cmd/database tables --connection dev
cmd/database describe users
cmd/database query "select id, email from users where created_at > now() - interval '1 day'"
echo "select count(*) from orders" | cmd/database query --connection dev --show
cmd/database exec --connection dev "update users set plan = 'pro' where id = 42"
```

| Option | What |
|---|---|
| `--connection NAME` | Which connection. The project's only one needs none |
| `--max N` | The most rows, 200 by default. When it cuts some, it says so on stderr |
| `--show` | Also show the rows on the agent's [Agent UI](agent-ui.md) canvas, as a table |
| `--refresh` | `schema`: read it from the database again, not the cache |

- It only reads, and the database enforces it: a connection of its own, opened read only. It runs one statement at a
  time: a `;` only at its end, and no `\`.
- `schema` is the connection's every table at once, as text: columns (type, primary key, `not null`, a foreign key's
  target) and indexes. It's cached, and read again when it may have changed ([its schema](database.md#its-schema)).
- `exec` changes data, only on a connection with `:agent-write t`, and only once you confirm it in Emacs. It waits for
  your answer, 5 minutes at most. Unanswered or cancelled, nothing runs.
- A connection with `:agent nil` isn't there for it.
- It never sees a password: usql gets it from the keyring.
- Errors go to stderr. It exits with 0 when done, 1 when not (the database refused it, or it isn't allowed), 2 for a
  wrong use, 3 when no Emacs server answers.
- A session in a project with connections is told their names and this command.

## cmd/calendar

`cmd/calendar` lets your agent read your [calendar](calendar.md#your-agent) and change it once you approve. It asks
Emacs, which answers from its copy of your Google calendars, as JSON.

```sh
cmd/calendar day tomorrow                      # a day's events
cmd/calendar week                              # this week's
cmd/calendar range 2026-12-20 2026-12-31
cmd/calendar search dentist                    # title, place, description, guests
cmd/calendar event 'ID'                        # one event, its description too
cmd/calendar free today +5 --hours 9:00-18:00  # the free slots
cmd/calendar calendars
cmd/calendar new --title 'Lunch' --start 'fri 13:00' --duration 1:30 --invite ann@example.com --show
cmd/calendar change 'ID' --start 'mon 15:00' --show
cmd/calendar delete 'ID' --show
cmd/calendar answer 'ID' accepted --show
cmd/calendar push 'DRAFT'                      # once you approved it
cmd/calendar discard 'DRAFT'
cmd/calendar open 'DRAFT'                      # the draft in Emacs, for you to change
```

| Option | What |
|---|---|
| `--calendar NAME` | A calendar's name or id: reading, only those; `new`, the calendar it goes to |
| `--hours 9:00-18:00` | `free`: within each day's hours |
| `--min N` | `free`: the shortest slot, in minutes (30) |
| `--title`, `--start`, `--end`, `--duration`, `--days`, `--where`, `--description`, `--description-file` | A new or changed event |
| `--invite ADDRESS`, `--uninvite ADDRESS` | Its guests: Google tells them |
| `--show` | A draft's confirm on the agent's [Agent UI](agent-ui.md) canvas |

- Dates as Org reads them (`2026-12-20`, `fri`, `+1`, `tomorrow`), a time after them (`14:30`, `2pm`).
- `new`, `change`, `delete` and `answer` make a draft in Emacs: nothing reaches Google until `push`.
- It never reads the calendars' files itself, nor calls Google but to push a draft. Every reply says when the
  calendars were last synced.
- Exit codes: 0 done, 1 not done (why on stderr), 2 a wrong use, 3 no Emacs.

## cmd/skills

`cmd/skills sync` clones the [skill repositories](ai-agents.md#skills-from-other-repositories) of
`.agent-skills/skills.eld` and [your `.local/skills.eld`](ai-agents.md#your-own-skill-repositories) that are missing,
and pulls the others, fast-forward only. It prints each repository's new commits, the ones cloned and the ones that
failed. It runs without Emacs, then tells your Emacs, if it runs, to read the skills again.

```sh
cmd/skills sync
```

- From an agent's worktree, it syncs the main checkout's `.agent-skills/`, with its `.local/skills.eld`.
- Exit codes: 0 done, 1 a repository failed, 2 a wrong use.

## cmd/agent-ui

`cmd/agent-ui` shows things in a coding agent's session, on its canvas: progress bars, checklists, tables. It's made for
agents, to run from their shell. It runs the [agent-ui](https://github.com/smyrgeorge/agent-ui) package's own command
(its `bin/agent-ui`, as Doom built it); [Agent UI](agent-ui.md) has the details.

```sh
cmd/agent-ui show '{"id":"build","type":"progress","title":"Build","max":12}'
cmd/agent-ui update build '{"value":5,"label":"linking"}'
cmd/agent-ui types           # what it can show
cmd/agent-ui show --canvas tests '{"id":"t","type":"table","columns":["Test","Result"]}'
                             # another canvas of the session, its own pane
```

The agent-ui package's `agent-ui-mcp.el` serves the same operations as MCP tools. Each agent-shell session starts it this way:
`emacs --batch -Q -l agent-ui-mcp.el -f agent-ui-mcp-main`.

## cmd/agent-workspace

`cmd/agent-workspace` works with the crew of this folder's project, or of another folder's with `--project DIR`, for
your scripts ([Agent workspace](agent-workspace.md)). It makes agents, sends them events, shows the crew and runs it.

```sh
cmd/agent-workspace new --worker                        # takes the ready issues, of any role; a name made for it
cmd/agent-workspace new --role investigator --name sam --prompt "Look into doom-a1b"   # keeps its role
cmd/agent-workspace crew full                           # the crew file full's agents the crew lacks
cmd/agent-workspace send --to ada --from ci "The build broke on main"
cmd/agent-workspace send --to '#builder' --from cron - < triage.txt   # a role's first free agent; - reads stdin
cmd/agent-workspace send --project ~/.config/doom --to ada --from cron "Nightly run failed"   # from any folder
cmd/agent-workspace status                              # the crew as it is
cmd/agent-workspace give doom-a1b --to grace            # as t: claimed as grace, sent now or after her turn
cmd/agent-workspace move doom-a1b --outcome approved     # as x: an issue nobody works on, moved on
cmd/agent-workspace sleep linus                         # as Z
cmd/agent-workspace wake linus
cmd/agent-workspace loop linus on                       # a worker's, as L; off turns it off
```

| Command | Reply |
|---|---|
| `new` | `{"ok":true,"name":"sam","role":"investigator","worktree":...,"branch":"agent/sam",...}`. A worker's has `"role":null` and `"worker":true` |
| `crew` | `{"ok":true,"made":[{"name":"ken","role":"reviewer",...}]}`, or `"made":[]` when the crew lacks nothing |
| `send` | `{"ok":true,"events":[{"id":1,"to":"ada","state":"queued"}]}` |
| `status` | `{"ok":true,"agents":[...],"conflicts":[...],"offers":[...],"talk":"on","pause":null,"scaling":{"on":true,...}}` |
| `move` | `{"ok":true,"issue":"doom-a1b","state":"moved","from":"review","to":"build","role":"builder","assignee":null,...}` |
| `give`, `wake`, `sleep`, `loop` | The agent, as `new` has it. `give` adds `"prompt":"sent"` or `"queued"`, and `loop` adds `"loop":true` |

- With `--project DIR` (every command takes it; `send` before its text), the reply says the project it used:
  `{"ok":true,"project":"/home/you/.config/doom",...}`. DIR is any folder of the project, an agent's worktree too.
- `crew` lists the agents it couldn't make in `"failed":[{"role":"reviewer","error":...}]`. For an unknown crew, it
  names the crews there are.
- `give`, `wake`, `sleep` and `loop` are said in the Activity panel, with who did them (`shell gave doom-a1b to grace`).
- From an agent's session, `give`, `wake`, `sleep`, `loop`, `new` and `crew` are refused unless the agent's role leads
  ([The lead](https://github.com/smyrgeorge/agent-workspace/blob/main/docs/working-together.md#the-lead)). This holds whatever its `AGENT_WORKSPACE_AGENT` says. `status` works from
  any session.
- An event is queued, and delivered when its agent is free, as data from its source
  ([The inbox](agent-workspace.md#the-inbox)).
- `send` is refused for now, because `config.el` turns events from outside off:
  `(setq agent-workspace-outside-events nil)`. `t` turns them on.

## cmd/agent-workspace-remote

`cmd/agent-workspace-remote` runs a command on another machine over SSH, on a copy of a folder
([Agent workspace remote](https://github.com/smyrgeorge/agent-workspace-remote)). The machines are those this folder's
project lists in its `crew.json`. `scripts/lib-check.sh` uses it for
[the tests on another machine](ai-agents.md#the-tests-on-another-machine).

```sh
cmd/agent-workspace-remote machines                        # those the project lists, as JSON
cmd/agent-workspace-remote check                           # whether each is reached, and what it lacks
cmd/agent-workspace-remote run --on heavy -- make test     # on the first one labelled heavy with a free place
```

It ends with the command's own exit status, 124 when the machine's time limit passed, 125 when the machine or
`agent-workspace-remote` itself failed, and 127 when the package isn't installed. Your Emacs must be a server.

## cmd/agent-workflow

`cmd/agent-workflow` starts the runs of [agent workflows](agent-workflow.md), and checks the workflows and agents of
this folder's project. It's for you and your scripts. An agent of a run ends its step with it. It runs the
[agent-workflow](https://github.com/smyrgeorge/agent-workflow) package's own command (its `bin/agent-workflow`, as Doom
built it); its [docs](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/command-line.md) have the details.

```sh
cmd/agent-workflow run doom-a1b doom-c3d          # runs on these issues, each with its own workflow, followed
cmd/agent-workflow run doom-epic --workflow quick --detach  # an epic's open issues, with quick: started only
cmd/agent-workflow logs doom-a1b -f               # its run's log, followed until it ends (--json: its journal)
cmd/agent-workflow status                         # every run not over (status ISSUE: its latest)
cmd/agent-workflow done changes "notes"           # from an agent of a run: its step is done
cmd/agent-workflow back doom-a1b build "note"     # a run sent back to a job, the work kept
cmd/agent-workflow confirm doom-a1b go           # a run's question answered: go, accept, skip or stop
cmd/agent-workflow approve doom-a1b              # the result waiting for your OK: on (reject ISSUE "note": back)
cmd/agent-workflow continue                       # interrupted runs on again (cancel ISSUE, pause, unpause)
cmd/agent-workflow dry-run feature --outcome review=changes,approved   # nothing run: what would happen
cmd/agent-workflow check                          # every workflow and profile of the project
cmd/agent-workflow check draft.yml                # one file: a workflow (.yml) or a profile (.md), anywhere
```

| Command | Reply |
|---|---|
| `run --detach` | The runs started, and the issues refused |
| `done` | The step done |
| `status` | The runs' state, and their jobs |
| `check` | The project's workflows and agents, and each problem's level, file, line and message. It exits with 0 when there's no error |

- `run` and `logs -f` print a run's log instead, a line per event, until the runs end. A line says the time, the issue,
  the job and what happened. What needs you comes with the command that answers it.
- `run` exits with 0 when all its runs are done, and 1 when one was cancelled.
- Ctrl-C stops following the log, never the runs.
- With `--json`, they print the reply, then the journals' lines, each with its `issue`.

## cmd/telegram

`cmd/telegram` lets a [crew](agent-workspace.md)'s agent reach you on [Telegram](telegram.md#a-crew-in-a-group),
in its crew's group (its own topic when it has one, else General, its name on top), through your bot:
Agent workspace Telegram's [agent command](https://github.com/smyrgeorge/agent-workspace-telegram/blob/main/docs/the-bot.md#the-agent-command).
Its token stays in Emacs.

```sh
cmd/telegram send "The deploy is done"
cmd/telegram send "What I see" --photo /tmp/shot.png     # a file of the project, the temp folder or /tmp
cmd/telegram ask "Deploy now?" --option yes --option later   # waits, prints your answer
cmd/telegram ask "Which checks?" --option lint --option tests --multiple
cmd/telegram ask "What should the release be called?"   # your reply's text
cmd/telegram presence                                     # here, away or quiet
```

- `ask` works while you're [away](presence.md). At Emacs, it's refused: your agent asks you the usual way.
- `ask` waits 10 minutes for your answer (`--timeout SECONDS`). Unanswered, it exits with 1, and the message says so.
- Nothing goes while you're quiet, and at most 5 messages a minute.
- Your reply to its message, or what you write in its topic when it has one, goes to that agent.
- Only a crew's agent sends or asks, its crew linked to a group: anything else (another session, a script) is refused.
  `presence` answers anyone.
- Exit codes: 0 done, 1 not done (why on stderr), 2 a wrong use, 3 no Emacs.
- A crew's agent is told about it while your bot is set up and its crew has a group.
