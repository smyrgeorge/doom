---
name: applescript
description: >-
  Control the user's Mac apps from the shell with AppleScript (osascript): Apple Notes, Reminders, Shortcuts and
  Google Chrome (its windows, tabs and pages: open, read, click, fill), and read what AppleScript can't reach (Voice
  Memos, a shortcut's actions) from the apps' own databases. Use when the user asks about their notes, reminders,
  voice memos or shortcuts (list, read, find, create, change, complete, delete, run), their Chrome tabs or a page in
  their Chrome, or to automate any scriptable macOS app with AppleScript.
---

# AppleScript: the user's Mac apps

`osascript` runs AppleScript from the shell. Notes, Reminders and Shortcuts (through Shortcuts Events) have an
AppleScript dictionary: you drive them with it. Voice Memos has none: you read its database. Google Chrome: read
[references/chrome.md](references/chrome.md) first. Any other app: see [Any other app](#any-other-app).

These apps hold the user's private data: read what the task needs, quote only what matters, and don't copy it into
files, issues or other services unless asked.

## Permissions

- The first script to an app makes macOS ask the user to let the app running you (Emacs, a terminal) control it.
  Error `-1743` ("Not authorized to send Apple events") means they said no, or haven't been asked yet: tell them
  it's in System Settings > Privacy & Security > Automation, and don't retry.
- The databases (Voice Memos, Shortcuts) are behind Full Disk Access: `authorization denied`, `Operation not
  permitted`, or a folder that seems missing, means the app running you doesn't have it. Say so and stop there:
  granting it lets everything that runs in that app read every file, so it's the user's choice. Don't look for a way
  around it.
- A password protected note (`password protected`) can't be read.

## Writing a script

- **Pass values as arguments, never paste them into the script.** `osascript - ARG...` reads the script from stdin,
  its `on run argv` gets the arguments: a title with a quote in it can't break the script or run code.

  ```sh
  osascript - "A title with \"quotes\"" <<'EOF'
  on run argv
    tell application "Notes" to return id of every note whose name is (item 1 of argv)
  end run
  EOF
  ```

- **Return lines, tab-separated,** joined in the script (`linefeed`, `tab`). AppleScript's own list output
  (`a, b, c`) can't tell a comma in a name from a separator.
- **Refer to an item by its `id`,** taken from a list you just got: titles repeat. A note's is
  `x-coredata://.../ICNote/p123`, a reminder's `x-apple-reminder://...`.
- **Dates:** `d as «class isot» as string` gives `2026-12-10T09:30:00`, local time. Build a date from its parts (as
  [Reminders](#reminders) does), never with `date "..."`, which reads the string in the system's language and format.
- **Many items:** each `get` is a round trip to the app. Get a property of every item at once (`name of every note of
  f`), not item by item. A long one: `with timeout of 300 seconds ... end timeout`.
- **Check a script without running it:** `osacompile -o "$(mktemp -d)/x.scpt" script.applescript` (the app's terms
  are checked, nothing is run).
- Errors: `-1728` no such item (a wrong id, name or folder), `-1712` it timed out, `-1743` not allowed (above).

## Asking first

Show the user what will happen and wait for their answer before: deleting a note or a reminder, running a shortcut,
replacing a note's text, or changing more than a few items at once. Creating the note or reminder they asked for,
reading, and completing the one they named need no question.

On your Agent UI ask canvas, a `confirm`: what, which items (their names, where they are), what it does; then end your
turn, the answer comes as your next prompt. Without Agent UI: in your reply, and ask.

```sh
agent-ui show --canvas ask '{"id":"delete-notes","type":"confirm","question":"Delete these 2 notes?","details":["iCloud / Notes: Shopping list","iCloud / Notes: Old ideas","They go to Recently Deleted, kept 30 days."],"proceed":"Delete","cancel":"Keep them"}'
```

## Notes

```sh
# Its accounts and folders, and how many notes each has
osascript <<'EOF'
set out to {}
tell application "Notes"
  repeat with a in accounts
    repeat with f in folders of a
      set end of out to (name of a) & tab & (name of f) & tab & (count of notes of f)
    end repeat
  end repeat
end tell
set AppleScript's text item delimiters to linefeed
return out as text
EOF

# A folder's notes: id, modified, title
osascript - "iCloud" "Notes" <<'EOF'
on run argv
  set {acct, fname} to argv
  tell application "Notes"
    set f to folder fname of account acct
    set ids to id of every note of f
    set names to name of every note of f
    set dates to modification date of every note of f
  end tell
  set out to {}
  repeat with i from 1 to count of ids
    set end of out to (item i of ids) & tab & ((item i of dates) as «class isot» as string) & tab & (item i of names)
  end repeat
  set AppleScript's text item delimiters to linefeed
  return out as text
end run
EOF

# Notes whose title contains a word, in every folder: id, folder, title
osascript - "invoice" <<'EOF'
on run argv
  set out to {}
  tell application "Notes"
    repeat with n in (every note whose name contains (item 1 of argv))
      set end of out to (id of n) & tab & (name of container of n) & tab & (name of n)
    end repeat
  end tell
  set AppleScript's text item delimiters to linefeed
  return out as text
end run
EOF
```

A note, by its id (`ID` below):

| Do | Script, in `tell application "Notes"`, `argv` as above |
|---|---|
| Read its text | `return plaintext of note id ID` |
| Read its HTML | `return body of note id ID` |
| Create one | `return id of (make new note at folder FOLDER of account ACCOUNT with properties {body:HTML})` |
| Add to its end | `set body of note id ID to (body of note id ID) & HTML` |
| Move it | `move note id ID to folder FOLDER of account ACCOUNT` |
| Delete it (ask first) | `delete note id ID` |
| Show it to the user in Notes | `show note id ID` (only when they ask) |

- A note's body is HTML: `<h1>`, `<p>`, `<br>`, `<ul><li>`, `<b>`. Its title is its first line: begin the body with
  `<h1>Title</h1>`. Escape `&`, `<` and `>` in the text you put in.
- Replacing a note's whole body (`set body of note id ID to HTML`) loses what was there, its pictures too: ask first.
- A deleted iCloud or On My Mac note goes to Recently Deleted, kept 30 days; another account's (Gmail, Exchange)
  is gone.
- Folder names are case-sensitive, and the same name can be in two accounts (iCloud, On My Mac): name the account.
  A folder's subfolders are `folders of f`.

## Reminders

```sh
# Its lists, and how many open reminders each has
osascript <<'EOF'
tell application "Reminders"
  set names to name of every list
  set counts to {}
  repeat with l in lists
    set end of counts to count of (reminders of l whose completed is false)
  end repeat
end tell
set out to {}
repeat with i from 1 to count of names
  set end of out to (item i of names) & tab & (item i of counts)
end repeat
set AppleScript's text item delimiters to linefeed
return out as text
EOF

# A list's open reminders: id, due (empty if none), title
osascript - "Reminders" <<'EOF'
on run argv
  tell application "Reminders"
    set l to list (item 1 of argv)
    set ids to id of (every reminder of l whose completed is false)
    set names to name of (every reminder of l whose completed is false)
    set dues to due date of (every reminder of l whose completed is false)
  end tell
  set out to {}
  repeat with i from 1 to count of ids
    set d to item i of dues
    if d is missing value then
      set d to ""
    else
      set d to d as «class isot» as string
    end if
    set end of out to (item i of ids) & tab & d & tab & (item i of names)
  end repeat
  set AppleScript's text item delimiters to linefeed
  return out as text
end run
EOF

# A new reminder, due at a local time (YYYY-MM-DDTHH:MM): prints its id
osascript - "Reminders" "Call Ann" "2026-12-12T09:30" <<'EOF'
on run argv
  set {listName, title, due} to argv
  set d to current date
  set day of d to 1
  set year of d to (text 1 thru 4 of due) as integer
  set month of d to (text 6 thru 7 of due) as integer
  set day of d to (text 9 thru 10 of due) as integer
  set time of d to ((text 12 thru 13 of due) as integer) * hours + ((text 15 thru 16 of due) as integer) * minutes
  tell application "Reminders"
    tell list listName to set r to make new reminder with properties {name:title, due date:d}
    return id of r
  end tell
end run
EOF
```

- Complete one: `set completed of reminder id ID to true`. Delete one (ask first): `delete reminder id ID`.
- Its other properties: `body` (its notes), `allday due date` (a day, no time: set it instead of `due date`),
  `remind me date`, `priority` (`1` high, `5` medium, `9` low, `0` none), `flagged`, `completion date`.
- A day only: build the date as above, without the time line, and set `allday due date`.
- Repeating reminders, tags, subtasks and locations can't be set with AppleScript: say so; the user sets them in
  Reminders.
- `whose` on a long list takes seconds.

## Shortcuts

```sh
shortcuts list                                  # their names
shortcuts list --folders                        # their folders
shortcuts list -f "FOLDER" --show-identifiers   # a folder's, with their ids
shortcuts view "NAME"                           # opens it in Shortcuts, for the user to see
```

```sh
# What it takes: name, action count, accepts input, subtitle
osascript - "NAME" <<'EOF'
on run argv
  tell application "Shortcuts Events"
    set s to shortcut (item 1 of argv)
    return (name of s) & tab & (action count of s) & tab & (accepts input of s) & tab & (subtitle of s)
  end tell
end run
EOF
```

**Running one (ask first):** a shortcut can do anything the user can: send messages, delete files and photos, pay,
reach other devices. Say what it does (its actions, below, when you can read them) before you ask.

```sh
shortcuts run "NAME"                                        # its output, if any, on stdout
shortcuts run "NAME" -i input.txt -o "$(mktemp -d)/out"     # a file in, its output to a file
```

Or with AppleScript, with text as its input: `tell application "Shortcuts Events" to run shortcut NAME with input
TEXT`.

### What a shortcut does: its actions

No command lists a shortcut's actions: they're in Shortcuts' database (Full Disk Access, see
[Permissions](#permissions)), a binary plist per shortcut. Read only, never written:

```sh
python3 -I - "NAME" <<'EOF'
import os, pathlib, plistlib, sqlite3, sys
db = pathlib.Path(os.path.expanduser('~/Library/Shortcuts/Shortcuts.sqlite'))
con = sqlite3.connect(db.as_uri() + '?mode=ro', uri=True)
row = con.execute('SELECT a.ZDATA FROM ZSHORTCUT s JOIN ZSHORTCUTACTIONS a ON a.ZSHORTCUT = s.Z_PK'
                  ' WHERE s.ZNAME = ?', (sys.argv[1],)).fetchone()
if row is None:
    sys.exit(f'No shortcut named {sys.argv[1]!r}')
for i, action in enumerate(plistlib.loads(row[0]), 1):
    ident = action.get('WFWorkflowActionIdentifier', '').removeprefix('is.workflow.actions.')
    params = action.get('WFWorkflowActionParameters', {})
    app = params.get('WFSelectedApp')
    detail = params.get('WFWorkflowName') or (app.get('Name') if isinstance(app, dict) else '') or ''
    print(i, ident, detail, sep='\t')
EOF
```

It prints a line per action: its number, its identifier, and the shortcut it runs or the app it opens. An action's
other settings are in `params`, keys starting `WF`. Identifiers say what they do (`gettext`, `delay`,
`conditional`, `repeat.each`, `choosefrommenu`, `openapp`); `runworkflow` runs another shortcut (read it too);
`file.delete`, `deletephotos`, `sendmessage`, `sendemail` and `downloadurl` are the ones to name when you ask. An
app's own actions have its id (`com.example.App.Intent`).

The tables, if you need more: `ZSHORTCUT` (`Z_PK`, `ZNAME`, `ZFOLDER`), `ZCOLLECTION` (folders: `Z_PK`,
`ZDISPLAYNAME`), `ZSHORTCUTACTIONS` (`ZSHORTCUT`, `ZDATA`). Apple changes them between versions: `.schema TABLE`
first.

## Voice Memos

Voice Memos has no AppleScript dictionary: its recordings are `.m4a` files in a folder, listed in a SQLite database
beside them, behind Full Disk Access ([Permissions](#permissions)). Read only (`-readonly`): never write to it, and
work on a copy of a recording, not the file itself.

```sh
VM=~/Library/Group\ Containers/group.com.apple.VoiceMemos.shared/Recordings
sqlite3 -readonly "$VM/CloudRecordings.db" '.schema ZCLOUDRECORDING'    # first: the columns this macOS has

# The latest 30: title, when (local time), seconds, file
sqlite3 -readonly -json "$VM/CloudRecordings.db" "SELECT ZENCRYPTEDTITLE AS title,
  datetime(ZDATE + 978307200, 'unixepoch', 'localtime') AS recorded, round(ZDURATION) AS seconds, ZPATH AS file
  FROM ZCLOUDRECORDING ORDER BY ZDATE DESC LIMIT 30;"

# Recorded on or after a day (local time)
sqlite3 -readonly -json "$VM/CloudRecordings.db" "SELECT ZENCRYPTEDTITLE AS title,
  datetime(ZDATE + 978307200, 'unixepoch', 'localtime') AS recorded, ZPATH AS file FROM ZCLOUDRECORDING
  WHERE datetime(ZDATE + 978307200, 'unixepoch', 'localtime') >= '2026-12-01' ORDER BY ZDATE;"
```

| Column | Holds |
|---|---|
| `ZENCRYPTEDTITLE` | Its title, as Voice Memos shows it (not encrypted: Core Data's name) |
| `ZCUSTOMLABEL` | A date string, not the title |
| `ZDATE` | When, in seconds since 2001-01-01 UTC: `+ 978307200` for Unix time |
| `ZDURATION` | Its length, in seconds |
| `ZPATH` | Its file's name, in the `Recordings` folder |

- Compare dates as above, both sides text: `ZDATE + 978307200 > strftime('%s', ...)` compares a number with text, and
  is never true.
- A file of a few KB is an iCloud placeholder, not downloaded: say so rather than read it.
- A file's name is its local time; `ZDATE` is UTC.

## Any other app

```sh
sdef /System/Applications/Calendar.app | grep -E '<(class|command) name='     # what it can be told
sdef /System/Applications/Calendar.app | grep -A30 '<class name="event"'     # a class's properties
```

- Its classes, their properties and elements, and its commands are its dictionary: write the script from it, then
  check it with `osacompile` before running it.
- `sdef` failing (error `-192`) means the app has no dictionary: it can't be scripted. Driving its menus and buttons
  through System Events needs Accessibility permission and clicks in the user's apps: only when they ask for it.
- The same rules hold: arguments, not pasted values; ids; ask before deleting, sending or anything you can't undo.

## Showing what you found

A list of notes, reminders, recordings or shortcuts reads well as a table on your Agent UI canvas, its id as the
key. Summaries in your reply, their own words only where they matter.
