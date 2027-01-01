# Key bindings

The keys this config adds or changes, on macOS and Linux. PDFs, images, drawings and the merge have their own keys: see
[PDFs](pdf.md), [Images](images.md), [Drawings](drawings.md) and [Resolving conflicts](git.md#resolving-conflicts).

On macOS the keys use `Cmd`, as macOS's apps do. Linux desktops keep most `Super` keys for themselves, and a terminal
can't send `Super`. So on Linux each `Cmd` key is a `Ctrl` key, as Linux's apps have them:

- `Ctrl` where Vim and Emacs leave it free: `Ctrl+1`..`Ctrl+9`, `Ctrl+=` / `Ctrl+-` / `Ctrl+0`, `Ctrl+P`, `Ctrl+S`.
- `Ctrl+Shift` where `Ctrl` is Vim's (`Ctrl+B`, `Ctrl+W`, `Ctrl+C`, `Ctrl+V`...), as Linux terminals copy with
  `Ctrl+Shift+C`.
- `Alt+←` / `Alt+→` for back and forward, as in browsers.

The `Cmd` keys also work on Linux as `Super` keys, where the desktop lets them through. macOS gets none of the Linux
keys, so Vim's and Doom's keys stay as they are there. The rules are in `config/emacs.el`.

| macOS | Linux | Action |
|---|---|---|
| `Cmd+B` | `Ctrl+Shift+B` | Go to the declaration, or list the usages |
| `Cmd+[` / `Cmd+]` | `Alt+←` / `Alt+→` | Back / forward (`C-o` / `C-i` on both) |
| `Option+Enter` | `Alt+Enter` | Spelling fixes, code actions and your agent |
| `SPC c ~` | `SPC c ~` | Cycle the word's case style |
| `gz j` / `gz k` | `gz j` / `gz k` | A [column of cursors](editor.md#a-column-of-cursors) down / up (`j` / `k` go on) |
| `Cmd+W` | `Ctrl+Shift+W` | Close the tab and its buffer |
| `SPC b z` | `SPC b z` | Hide the tab's buffer (kept open); its window closes with its last tab |
| `Cmd+1`..`Cmd+9` | `Ctrl+1`..`Ctrl+9` | Pick a tab (`9`: the last) |
| `gt` / `gT` | `gt` / `gT` | Next / previous tab |
| `M-[` / `M-]` | `Alt+[` / `Alt+]` | Previous / next buffer |
| `SPC w SPC` / `SPC w a` | `SPC w SPC` / `SPC w a` | A new tiled pane / arrange the panes |
| `SPC w RET` | `SPC w RET` | Swap the pane with the main one (focus follows) |
| `SPC w ]` / `SPC w [` | `SPC w ]` / `SPC w [` | The main pane bigger / smaller (`]` / `[` repeat) |
| `SPC w }` / `SPC w {` | `SPC w }` / `SPC w {` | The current pane taller / shorter, the others of the stack even (`}` / `{` repeat) |
| `SPC w e` | `SPC w e` | Choose the tiling strategy |
| `SPC w TAB` / `SPC w S-TAB` | `SPC w TAB` / `SPC w S-TAB` | The next / previous tiling strategy (`TAB` / `S-TAB` repeat) |
| `SPC w S` / `SPC w V` | `SPC w S` / `SPC w V` | Split, the cursor staying |
| `SPC o t` | `SPC o t` | The terminal, in a new tiled pane |
| `q` (transient menus) | `q` (transient menus) | Close |
| `SPC s a` | `SPC s a` | Search Everywhere |
| `Cmd+Shift+F` | `Ctrl+Shift+F` | Find in files (on Linux full screen is `F11`) |
| `←` / `→`, `zR` / `zM` (sidebar) | the same | Collapse / expand; everything |
| `Cmd+C` (sidebar) | `Ctrl+Shift+C` (sidebar) | Copy the file itself, to paste into other apps |
| `Option+Cmd+C` (sidebar) | `ya` (sidebar) | Copy the file's path |
| `SPC g d` | `SPC g d` | The file's git diff in a pane |
| `SPC o g` | `SPC o g` | The [commit panel](git.md#committing) in the sidebar's place; again, the project tree |
| `e` (Magit, on a conflicted file) | the same | Resolve its conflicts |
| `SPC m p` / `SPC m P` (Markdown) | the same | Live preview / in the browser |
| `SPC m e` (Markdown), `e` (its preview) | the same | Export to PDF |
| `Cmd+C` (Markdown preview) | `Ctrl+Shift+C` | Copy the selection |
| `SPC m p` (Mermaid) | the same | The diagram beside the file, redrawn as you type |
| `SPC m c` / `SPC m b` / `SPC m r` (Mermaid) | the same | Draw the file / buffer / region as an SVG |
| `SPC m o` (Mermaid) | the same | Open in Mermaid's Live Editor |
| `h` / `l` (Mermaid preview) | the same | Scroll sideways |
| `+` / `-` / `0`, `W`, `g r` (HTML page) | the same | Zoom in / out / its own size, as wide as the pane, reload |
| `Cmd+C` (HTML page) | `Ctrl+Shift+C` | Copy the selection |
| `SPC o c` | the same | Your agent (Claude Code) in the window you're in |
| `SPC o C` | the same | [Another agent you use](agent-shell.md#other-agents-beside-yours) in the window you're in |
| `SPC o n n` / `SPC o n s` | the same | [Comment on lines](agent-shell.md#comments-for-the-agent) / send the comments to your agent |
| `SPC o n ]` / `SPC o n [` | the same | The next / previous comment |
| `SPC o n d` / `SPC o n D` | the same | Delete the comment on the line / all of them |
| `RET` (a session, normal state) | the same | Send the prompt |
| `n` / `p`, `y`, `RET` (the agent's diffs) | the same | The next / previous hunk, accept, open the file |
| `C-c C-d`, `SPC m d` (a session) | the same | Draw for the agent |
| `SPC i v` (`M-SPC i v` while typing) | the same | [Voice input](voice.md): record; again, transcribe where the cursor was (your agent's prompt: not sent; `SPC u` first: sent) |
| `SPC m u` (a session, or its [Agent UI](agent-ui.md#in-the-sessions-pane)) | the same | Hide Agent UI in the session's pane / show it again |
| `SPC m e` ([Agent UI](agent-ui.md#the-canvas), a [project dashboard](agent-ui.md#project-dashboards)) | the same | Save what it shows as a PDF: in the session's `.agent-shell/pdf/`, a panel's beside its file |
| `SPC o i` / `SPC o I` | `SPC o i` / `SPC o I` | The project's [issues](issues.md) / a new one |
| `SPC o q` | `SPC o q` | A [database](database.md) session on one of the project's connections |
| `SPC o Q` | `SPC o Q` | The [database explorer](database.md#explorer): the project's schemas, tables, functions and triggers, a table's rows, an ER diagram (`E`) |
| `SPC o m` / `SPC o M` | `SPC o m` / `SPC o M` | [Telegram](telegram.md): its chat list in a new pane / a chat picked by name |
| `SPC o e` | `SPC o e` | [Email](email.md): every account's mail |
| `SPC o k` | `SPC o k` | The [calendar](calendar.md): your Org agenda, a month at a time, as a tab in the window you're in |
| `C-c C-c`, `SPC m r` (a `.sql` file) | the same | Run the statement at point: its rows in a grid at the bottom of its pane |
| `SPC m s` / `SPC m b` (a `.sql` file) | the same | Send the statement at point / the file to its connection's session |
| `SPC o w` | `SPC o w` | The project's [agent crew](agent-workspace.md), in its own workspace |
| `C-c C-i` (a session), `C-c C-a` (an issue) | the same | An issue into the agent's prompt |
| `C-c C-a`, `SPC m a` (a `.sql` file, its results) | the same | A statement and its result into the agent's prompt |
| `SPC h T` | `SPC h T` | Start / stop the profiler |
| `SPC t n` / `SPC t N` | the same | All [notifications](notifications.md) on / off; one kind |
| `SPC t a` | the same | [Here / away](presence.md) |

On Linux, `Alt+1`..`Alt+9` stay Doom's workspace keys, and `Alt+←` / `Alt+→` still move by words in insert state. In a
terminal (`emacs -nw`), the `Cmd` keys and most `Ctrl+Shift` and `Ctrl+digit` keys don't reach Emacs. Use the `SPC` and
Vim keys there.
