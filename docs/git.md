# Git

Magit with a few additions, a file's diff in a pane of its own, a gutter that follows git outside Emacs, a commit
panel to stage files from, a three-way merge for conflicts, and any repository on GitHub or Codeberg opened without
cloning it.

## Magit

- It opens in the window you're in, in place of what it shows: the status (`SPC g g`), a log, a diff, a commit. `q`
  brings back what the window showed. It isn't one of tiling's applications, so it never gets a pane of its own. Its
  process log, and the diff shown while you write a commit message, open below as in Doom.
- Diffs are rendered by `git-delta`.
- The status buffer lists the repository's TODO comments.
- The log draws the branch graph with lines, a colour per lane. The author and date are in the margin, hidden in a pane
  too narrow for them.

## File diff

`SPC g d` shows the current file's changes in a new pane, at the hunk of the line you're on. Pressed in another file,
the pane shows that file's changes. It refreshes when the file is saved.

| Key | Action |
|---|---|
| `SPC g d` | The file's diff in a pane |
| `s` / `u` / `x` | Stage, unstage or discard the hunk |
| `RET` | Go to the line |
| `SPC g d` / `q` / `Esc` | Close the diff, and its pane unless it has other tabs |

## The gutter

The fringe marks a file's lines added, changed and deleted since its last commit (diff-hl), and the [error
stripe](editor.md#error-stripe) shows them too. They follow git when it changes outside Emacs: a commit, `git add`, a
reset or a checkout made by your agent or in a terminal, the file itself unchanged.

- Each repository a file is open in has its git folder watched (its index, `HEAD`, `ORIG_HEAD`, `packed-refs`). When
  one changes, its buffers read their git state again (the mode line's branch and state too) and redraw their marks.
- A buffer on screen is redrawn at once. A hidden one waits until it's shown (a workspace switched to), so no git runs
  for buffers you can't see.
- A buffer with unsaved changes is left alone: its marks follow its text.
- Without it, Doom redraws the gutter only on `Esc` or when you switch windows: a commit made outside left the marks
  of changes already committed.

## Committing

`SPC o g` shows the commit panel in the sidebar's place: the repository's changed files, by their state in git. It's a
tree as the sidebar is, with its keys and clicks, as wide as the project tree, wider only if its files need it, up to
60 columns (`+my/commit-max-width`).
`SPC o g` again, `q` or `SPC o p` brings the project tree back, at its width. Pressed in a changed file, the panel
opens on that file. It follows the repository of the file you're in, and git's changes made outside Emacs, as the
gutter does. Try it: `M-x +my/example-commit`.

![The commit panel in the sidebar's place, Magit's diff of a file beside it](../examples/commit.png)

- The groups are **Staged**, **Unstaged** and **Untracked** (and **Conflicts** during a merge or a rebase). A file
  staged in part is in Staged and in Unstaged.
- Each file shows its icon, its folder and its lines added and removed. A folder too long for its line is shortened to
  its end, `…/common/entities/jsonb`; drag the panel's edge wider to see more of it, or hover over it to see all of it.
- A checkbox says whether a file or a group is staged. Click it to stage or unstage.
- `RET` on a file opens Magit's diff of it beside the panel, with Magit's keys: its changes not staged, or from Staged,
  its staged ones.
- Under the tree, the message box. A message you write stays in the box while the panel is closed.
- Under the box, a bar: on its left what the commit takes (**3 staged +42 −7**, or **Nothing staged**), on its right a
  button: **✓ Commit**, and its **↑** half, **Commit and Push**. A half that can't be used now is dimmed; hover over it
  to see why (nothing staged, no message yet).
- The commit runs in the background, with git's hooks: the bar says **Committing…**, then the new commit's hash for a
  few seconds. If it fails, Magit's log shows why and the message stays.
- The push goes to the branch's push remote, else its upstream; with neither, it asks. With nothing to commit and the
  branch ahead of its upstream, the **↑** half says how many commits (**↑2**) and pushes them alone.

| Key | Action |
|---|---|
| `SPC o g` | The commit panel; in it, the project tree back |
| `RET`, double click | Magit's diff of the file (an untracked file: the file) |
| `s` / `u` | Stage / unstage the file, or the group's files |
| `x` | Revert the file (asked first): an untracked file is deleted, a staged one goes back to its last commit |
| `e` | Resolve a file in conflict, in three panes |
| `gr` | Read the changes again |
| `F` | The files under their folders, or not (kept for the repository) |
| `=` | Fit the panel to its files again, up to 60 columns |
| `Cmd+C` / `Option+Cmd+C` (Linux: `Ctrl+Shift+C` / `ya`) | Copy the file itself / its path |
| `c` | Go to the message box |
| `C-c C-c` / `C-c C-p` (message box) | Commit / commit and push |
| `M-x +my/commit-push` | Push the branch, nothing committed (the bar's **↑2**) |
| `M-p` / `M-n` (message box) | The previous / next message |
| `q` | The project tree back |

## Resolving conflicts

`e` on a conflicted file in Magit opens three panes: **Yours**, the **Result** and **Theirs**. They're lined up and
scroll together. Try it: `M-x +my/example-merge`.

![Yours, the Result and Theirs side by side](../examples/merge.png)

| Key | Action |
|---|---|
| `e` (in Magit, on a conflicted file) | Resolve its conflicts |
| `M-x +my/merge-all` | Resolve every conflicted file of the repository, one after the other |
| `]c` / `[c` | Next / previous change |
| `SPC m l` / `SPC m r` / `SPC m x` | Take the change from Yours / Theirs / ignore it |
| `SPC m w` | Merge the change word by word |
| `SPC m L` / `SPC m R` / `SPC m a` | Every change left from Yours / from Theirs / every non-conflicting one |
| `C-c C-c` / `C-c C-k` | Done (save and stage) / Abort |

- Each change has buttons in its margin. `>>` / `<<` put it in the Result, and `x` ignores it: the Result keeps what it
  has there. `✨` merges both sides word by word.
- A change you edit by hand in the Result is done too.
- The bar at the top takes the rest from one side, or every non-conflicting change. It ends with **Done** (save and
  stage) and **Abort**.
- In a frame under 120 columns, Yours and Theirs are above the Result. `+my/merge-side-by-side-width` sets that width.
- It works for merges, rebases, cherry-picks and stash pops, and in a terminal too.
- From the shell, use [`cmd/diff`](cmd.md).

## Repositories without cloning

Any repository on GitHub or Codeberg, and gists, open as files: you read them, complete their names and browse them in
Dired without cloning them ([El Remoto](https://github.com/agzam/remoto.el)). Their files are read-only, your own
gists aside.

| Type at a file prompt (`C-x C-f`, `SPC .`, `:e`) | Opens |
|---|---|
| `/gh:OWNER/REPO` | The repository on its default branch, in Dired |
| `/gh:OWNER/REPO/PATH` | A file or a folder of it |
| `/gh:OWNER/REPO@`, then `TAB` | Its branches and tags; `/gh:OWNER/REPO@REF:/PATH`, a file at one |
| `/gh:OWNER/REPO#42` | An issue or a pull request |
| `/gh:OWNER/` | An account's repositories |
| `/cb:OWNER/REPO` | The same on Codeberg |
| `/gist:`, then `TAB` | Your gists and the ones you starred |
| A `https://github.com/...` link | What it points to |

- On GitHub it signs in with the token of [`gh`](https://cli.github.com), GitHub's command line tool, once you've run
  `gh auth login`: your private repositories and organizations, and your gists, which you can edit and save. Without
  it, public repositories only, 60 requests an hour, or `M-x remoto-login`. Codeberg: `M-x remoto-login`.
- Its folders open in Dired as your others do. Its files get no language server and no Flycheck.
- `M-x remoto-browse` takes a repository's link, its `OWNER/REPO` or its clone address.

| Setting | Default | What |
|---|---|---|
| `+my/remoto-gh-token` | `t` | Sign in to GitHub with `gh`'s token. `nil`: remoto looks its own up |
