# Examples

Each example shows a feature on files of its own, deleted when you close them. The echo area says what to try first.

| Key | Action |
|---|---|
| `M-x +my/example` | Pick an example from a list |
| `M-x +my/example-NAME` | Run one by name |

The examples, and what to try in each:

| Example | What it shows | Try |
|---|---|---|
| `merge` | [Resolving conflicts](git.md#resolving-conflicts) | The margins' `>>` `<<` `x`, the ✨ wands on `discount()` and `tax()`, the bar's buttons; Done or Abort |
| `commit` | [The commit panel](git.md#committing): a repository with changes of each kind, Magit's diff of a file staged in part | `s` / `u` and the checkboxes in the tree, `RET` on a file for its diff (`s` / `u` / `x` on a hunk there), `c` then a message and `C-c C-c` |
| `pdf` | [A PDF](pdf.md) with dark pages | `j` / `k`, `J` / `K` pages, `/` searches, `O` the outline, `SPC m d` light pages |
| `image` | [The image viewer](images.md), a picture beside its version in git's HEAD | `J` / `K` the folder's images, `+` / `-` zoom, `r` rotates, `y` copies; `SPC m g` closes the diff |
| `markdown` | [The live preview](markdown.md) | Type, move down the file, click a link in the preview; `SPC m p` closes it |
| `mermaid` | [A Mermaid diagram](mermaid.md) and its preview | Change a label, add a node, break a line; `SPC m p` closes the preview |
| `excalidraw` | [A drawing](drawings.md) | Draw with the mouse: `r` a rectangle, `a` an arrow, `t` text, `?` the keys; `SPC m d` the dark canvas |
| `stripe` | [The error stripe](editor.md#error-stripe) | Errors red, warnings yellow, TODOs blue, git's changes as in the gutter: click the strip to jump, drag to scroll |
| `tiling` | [Tiled panes](editor.md#tiling) | `SPC w SPC` another pane, `SPC w a` arranges them |
| `banner` | [Notices](editor.md#notices) | A notice's actions, its ✕ |
| `agent-ui` | [An agent's Agent UI](agent-ui.md) under its conversation, a stand-in agent (offline) releasing a project: its canvas, its tests and a question filled in as it works | `q` closes a view, `SPC m u` hides Agent UI |
| `issues` | [A project's issues](issues.md) in their list (needs `bd`) | `RET` opens one, Show closed shows the closed ones |
| `dashboard` | [A project dashboard](agent-ui.md#project-dashboards), this config's CPU dashboard, filled every second | `gR` reads it again, `q` closes it |
| `agent-workspace` | [An agent crew](agent-workspace.md) in its app: three stand-in agents, offline, each in its worktree | `a` then `A` answers sam's hand, `#ken` in the Activity panel, `j` / `k` on the bars, `Q` closes it |
| `database` | [A database](database.md): a small shop's SQLite file, its queries, a usql session, a query's rows in the results grid (needs usql) | `C-c C-c` on another query, `S` sorts a column, `RET` a value, `M-p` / `M-n` the previous results, `SPC m s` to the session |
| `database-explorer` | [The database explorer](database.md#explorer): a shop's tables in its tree, `orders` opened, its paid orders a page at a time (needs usql) | `]` / `[` the pages, `S` sorts on a column, `/` another condition, `e` its SELECT, `TAB` on a table in the tree |
| `telegram` | [Telegram](telegram.md) on a made-up account, offline: the chat list, a crew's group with its agent's answer and raised hand, its buttons, a message arriving | `RET` on another chat, `C-j` / `C-k` its messages, `r` on one to reply, `i` to write |
| `email` | [Mail](email.md) on a made-up mailbox (none of yours read): its panel, every account's inbox (needs notmuch) | Click a subject for its thread, a search in the panel, Labels |
| `email-thread` | [A thread](email.md#reading-and-writing) of that mailbox: its messages on their cards, the replies' originals folded, an attachment (needs notmuch) | `RET` on See more from..., Dark and Browser in the toolbar, `q` back to the inbox |
| `agent-workflow` | [A run's pane](https://github.com/smyrgeorge/agent-workflow/blob/main/docs/running.md) as it runs: its tiles, branch, flow, jobs, live boxes and Log, from its journal (no agent runs: its e2e script does) | `TAB` on a divider folds its section, `RET` on a commit or a file opens it, Show output, `q` closes it |

`scripts/screenshots.sh [NAME...]` takes the screenshots. It runs on macOS only, with macOS's `screencapture`, and the
terminal it runs from needs the Screen Recording permission. Leave the screen alone while it runs: macOS gives its Emacs
the focus only while no other app is in use. Waiting for it, its window's title asks you to click it; the run waits 5
minutes at most in all, then an example it can't focus isn't captured. The examples themselves work on Linux too.

To add an example:

1. Write `examples/NAME.el` with a `+my/example-NAME` command.
2. List it here and in `config/examples.el`.
3. Test it in `tests/unit/test-examples.el`.
4. Show its screenshot in the feature's doc.

What it says in the echo area fits 80 columns. The full keys go in its commentary and in the table above.
