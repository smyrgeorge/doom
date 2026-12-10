# Google Chrome

Chrome's AppleScript dictionary has its windows, their tabs and its bookmarks; `execute` runs JavaScript in a tab,
which is how you read a page, click, fill a form and navigate. Tested on Chrome 158, macOS 27. The rules of
[SKILL.md](../SKILL.md) hold: arguments, not pasted values; ids; ask first.

## Before anything

- **Don't start it unasked:** `tell application "Google Chrome"` launches it. `osascript -e 'application "Google
  Chrome" is running'` checks without launching it.
- **Its pages are the user's:** their mail, their bank, every site they're signed in to. Read what the task needs.
  Never sign in, type a password, pay, send, post, submit a form or change a setting unless the user asked for exactly
  that, and ask first even then ([Asking first](../SKILL.md#asking-first)).
- **Leave the user's tabs alone:** don't navigate, reload or close them unless asked. Work in a tab of your own (see
  [Opening a page](#opening-a-page)), in their front window or a window of your own, and close it when done.

## Focus: what takes the user away from Emacs

Some commands bring Chrome in front of Emacs, taking the user's keyboard; the rest work behind it.

| Brings Chrome to the front | Leaves the user where they are |
|---|---|
| `set URL of TAB to ...` | Reading anything (windows, tabs, titles, URLs, bookmarks) |
| `make new window` (incognito too) | `make new tab` without a URL |
| `make new tab ... with properties {URL: ...}` (`about:blank` too) | `execute ... javascript`, navigating with it too |
| `open -a "Google Chrome" URL`, even with `-g` | `reload`, `go back`, `go forward`, `stop` |
| `activate` | `set active tab index`, `set index of window`, `close`, `save` |

So, to browse while the user works: a new tab without a URL, navigated with JavaScript (below). After a command that
took focus, give it back: `emacsclient --eval '(select-frame-set-input-focus (selected-frame))'`.

## In a script

- **`tab` is Chrome's tab** inside `tell application "Google Chrome"`, not the tab character: set `set sep to tab`
  before the `tell` and use `sep`.
- **Begin a joined line with text:** `"" & (id of w) & sep & ...`. One beginning with a number makes a list.
- **A tab is `tab id TID of window id WID`:** `tab id TID` alone fails. Tab ids are text (`"242432871"`), window ids
  numbers (from `argv`, `wid as integer`), bookmark ids UUIDs.
- **Errors come in the system's language** (Spanish, French...): match their numbers (`-1700` can't convert, `-1728`
  no such item), not their words. Chrome's own pages too: `chrome://newtab/` may be titled "Nueva pestaña". Match
  URLs, not titles.
- **Decimals are written the system's way** (`1,5`): return them from JavaScript as text.

## Windows and tabs

```sh
# Every tab: window id, tab id, active, title, URL
osascript <<'EOF'
set sep to tab
set out to {}
tell application "Google Chrome"
  repeat with w in windows
    set wid to id of w
    set active to active tab index of w
    set ids to id of every tab of w
    set titles to title of every tab of w
    set urls to URL of every tab of w
    repeat with i from 1 to count of ids
      set end of out to "" & wid & sep & (item i of ids) & sep & (i = active) & sep & (item i of titles) & sep & (item i of urls)
    end repeat
  end repeat
end tell
set AppleScript's text item delimiters to linefeed
return out as text
EOF
```

A window's tabs are read in one go (`URL of every tab of w`): 30 tabs take 0.2 s. A window's other properties:
`index` (1 is Chrome's front window), `mode` (`"normal"` or `"incognito"`), `given name` (a name you give it, to
find it again), `bounds`, `minimized`, `visible`; `name` is its active tab's title.

| Do | In `tell application "Google Chrome"` |
|---|---|
| Your own window (takes focus) | `set w to make new window` then `set given name of w to "agent"` |
| An incognito one (takes focus) | `make new window with properties {mode:"incognito"}` |
| Find your window again | `first window whose given name is "agent"` |
| Find a tab | its URL in the list above, `contains` what you look for |
| Switch to a tab | `set active tab index of window id WID to N` |
| Bring a window before Chrome's others | `set index of window id WID to 1` |
| Show it to the user (only when they ask) | `activate` |
| Close a tab, a window | `close tab id TID of window id WID`, `close window id WID` |

## Opening a page

In a tab of its own, in the background: a new tab, its new-tab page let load, then navigated by JavaScript. A URL
set before that page has loaded is lost, so it checks and tries again. The URL goes in as JSON, so quotes in it can't
break the script. Prints the tab's id:

```sh
URL_JSON=$(python3 -I -c 'import json, sys; print(json.dumps(sys.argv[1]))' "https://example.com/?q=a query")
osascript - "$WID" "$URL_JSON" <<'EOF'
on run argv
  set {wid, urlJson} to argv
  tell application "Google Chrome"
    set t to make new tab at end of tabs of window id (wid as integer)
    repeat 3 times
      delay 0.5
      repeat 20 times
        if not (loading of t) then exit repeat
        delay 0.25
      end repeat
      if URL of t does not start with "chrome://" then exit repeat
      execute t javascript "location.href = " & urlJson
    end repeat
    if URL of t starts with "chrome://" then error "Couldn't open it: the tab stayed on " & (URL of t)
    return id of t
  end tell
end run
EOF
```

Needs JavaScript allowed ([JavaScript](#javascript)). Without it, `set URL of t to "https://..."`, which brings
Chrome to the front. Then check the URL: once, right after making a window, a URL set this way was ignored. Set it
again if so.

In a tab that already shows a page, navigate with `execute ... javascript "location.href = " & urlJson`, or with
`history.back()`.

## Waiting for a page

`loading` is true while it loads. Wait for it before reading the page. Prints the URL it ended on (after redirects):

```sh
osascript - "$WID" "$TID" 20 <<'EOF'
on run argv
  set {wid, tid, secs} to argv
  tell application "Google Chrome"
    set t to tab id tid of window id (wid as integer)
    delay 0.2
    set n to 0
    repeat while loading of t
      delay 0.2
      set n to n + 1
      if n > (secs as integer) * 5 then error "Still loading after " & secs & " s: " & (URL of t)
    end repeat
    return URL of t
  end tell
end run
EOF
```

- `go back` and `go forward` usually come from Chrome's cache: done at once, `loading` already false.
- A page that loads its content afterwards (most apps): wait for what you need to be there, polling
  `document.querySelector(SELECTOR) !== null` with the helper below.
- `reload TAB`, `stop TAB`. Several `go back`s in a row go back that many pages.

## JavaScript

`execute TAB javascript JS` runs JS in the page and returns its last value. Chrome must allow it: View > Developer >
Allow JavaScript from Apple Events (on in this user's Chrome). When it's off, `execute` fails with an error saying
it's turned off. Tell the user. Don't turn it on yourself: it lets every app allowed to control Chrome run code in
every page they're signed in to.

What comes back:

| JavaScript | AppleScript |
|---|---|
| a string, number, boolean | text, integer or real, boolean |
| `undefined`, `null` | `missing value` |
| an array, an object | a list, a record: they can't be printed (`-1700`) |
| a Promise | an empty list: it isn't waited for |
| a thrown error, a syntax error | `missing value`: silently |

So run it through this helper: an expression in, `{"ok":true,"value":...}` or `{"ok":false,"error":"..."}` out, as
JSON. `missing value` then means the expression didn't parse:

```sh
osascript - "$WID" "$TID" "$EXPR" <<'EOF'
on run argv
  set {wid, tid, expr} to argv
  set js to "(() => { try { return JSON.stringify({ok: true, value: (" & expr & ")}); } catch (e) { return JSON.stringify({ok: false, error: String(e)}); } })()"
  tell application "Google Chrome" to return execute (tab id tid of window id (wid as integer)) javascript js
end run
EOF
```

`EXPR` is an expression. Statements go in a function called at once: `(() => { ...; return x; })()`. A value from
the shell goes in as JSON, as the URL above did.

| Do | `EXPR` |
|---|---|
| The page's text | `document.body.innerText` (long: `.slice(0, 20000)`, then the next part) |
| A part of it | `document.querySelector("main").innerText` |
| Its live HTML | `document.documentElement.outerHTML` |
| Its links | `[...document.links].map(a => ({text: a.innerText.trim(), href: a.href}))` |
| Is it there yet | `document.querySelector("#results") !== null` |
| Click | `document.querySelector("button[type=submit]").click()` |
| Fill an input | `(() => { const el = document.querySelector("input[name=q]"); Object.getOwnPropertyDescriptor(HTMLInputElement.prototype, "value").set.call(el, "hello"); el.dispatchEvent(new Event("input", {bubbles: true})); return el.value; })()` |

- Filling through the prototype's setter, then an `input` event: React and other frameworks see the change. A
  `<textarea>`'s is `HTMLTextAreaElement.prototype`'s.
- Something asynchronous (a `fetch`, waiting for an element): start it, keep its result on `window`, and read it
  until it's there: `window.__agent = null; fetch(location.href).then(r => window.__agent = {status: r.status});
  "started"`, then `window.__agent`, until it isn't `null`.
- JavaScript also runs in incognito windows, on the new-tab page and on Chrome's own pages (`chrome://version`).

## Saving a page

```sh
osascript - "$WID" "$TID" "$(mktemp -d)/page.html" "only html" <<'EOF'
on run argv
  set {wid, tid, f, fmt} to argv
  tell application "Google Chrome" to save (tab id tid of window id (wid as integer)) in (POSIX file f) as fmt
end run
EOF
```

`"only html"`: the HTML alone; `"complete html"`: with a `NAME_files` folder of its images and styles; `"single
file"`: everything in one `.mhtml`. No dialog, no focus taken. The live page, as it is now: `outerHTML` above.

## Bookmarks

`bookmarks bar` and `other bookmarks` are folders: `bookmark items` (`title`, `URL`, `id`) and `bookmark folders`,
nested. Read them recursively:

```sh
osascript <<'EOF'
on walk(f, path)
  set sep to tab
  set out to {}
  tell application "Google Chrome"
    set titles to title of every bookmark item of f
    set urls to URL of every bookmark item of f
    set subs to bookmark folders of f
  end tell
  repeat with i from 1 to count of titles
    set end of out to path & sep & (item i of titles) & sep & (item i of urls)
  end repeat
  repeat with sub in subs
    tell application "Google Chrome" to set name_ to title of sub
    set out to out & walk(sub, path & "/" & name_)
  end repeat
  return out
end walk
tell application "Google Chrome"
  set bar to bookmarks bar
  set other to other bookmarks
end tell
set AppleScript's text item delimiters to linefeed
return (walk(bar, "Bar") & walk(other, "Other")) as text
EOF
```

Making, changing or deleting one (`make new bookmark item at FOLDER with properties {title:..., URL:...}`,
`delete`) changes the user's synced bookmarks: only when they ask.

## What it can't reach

- History, downloads, passwords, cookies, extensions, settings: not in its dictionary. Don't read Chrome's files in
  its profile folder instead.
- Which profile a window is of: no property says.
- A screenshot of a page: not through AppleScript.
