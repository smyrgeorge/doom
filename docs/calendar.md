# Calendar

Your Org agenda and your Google Calendar as a calendar: a month's grid ([calfw](https://github.com/kiwanami/emacs-calfw))
of what's scheduled, due or timestamped in your agenda files (`org-agenda-files`: `~/dev/org/`), and of each Google
account's events, each calendar in its colour. Google Calendar's events are in Org's agenda too, and you add, change
and delete them from Emacs ([org-gcal](https://github.com/kidd/org-gcal.el)).

| Key | Action |
|---|---|
| `SPC o k` | The calendar, as a tab in the window you're in, today selected. With `calendar` in `+my/tiling-apps`: in a pane of its own |
| `h` / `l` | The day before / after |
| `j` / `k` | The week after / before |
| `<` / `>` | The month before / after |
| `t` | Today |
| `D` / `W` / `T` / `M` | A day / a week / two weeks / a month |
| `TAB` / `S-TAB` | From item to item |
| `RET` | The day's items (`q` closes them) |
| `c` | A new event, on the day selected |
| `e` | The event at point changed |
| `x` | The event at point deleted (asked first) |
| `gr` | Synced with Google Calendar, drawn again, the day selected kept |
| `q` | Close it, its tab too |

Above the grid, its top bar's buttons, in the theme's colours: `‹` and `›` (Nerd icons' chevrons in a graphic frame)
go to the month before and after (the day, week or two weeks, in those views), `Today` back to today, and `Day`,
`Week`, `Two Weeks` and `Month` change the view, the one shown highlighted. In a window too narrow for their names, the views show their keys' letters
(`D W T M`).

Under it, its legend: each calendar a square in its colour and its name, in even columns, on as few rows as they need.
A name longer than 32 columns is shortened, whole in its tooltip (`+my/calendar-legend-width`). Click a calendar there,
or press `RET` on it, to hide its events: its square turns empty and its name struck through. Again, to show them.

An event's title wider than its day goes on to a second line when the day has lines to spare, its words kept whole
where they fit. Each event gets its line first, in their order; the lines left over go to the titles that don't fit, in
the same order. A title longer than two lines, or one on a day with no line to spare, is cut with `…`, and its tooltip
has it whole; the day's count, `(6)`, still says how many events it has. The same in the week, two weeks and day views.

## Google Calendar

### Setting up

Google Calendar signs in with the email's Google Cloud client, `~/Mail/client_secret.json` (the email's
[Setting up](email.md#setting-up)). Once, in its project at
[console.cloud.google.com](https://console.cloud.google.com):

- turn on the **Google Calendar API**;
- on its **OAuth consent screen** (Google Auth Platform, *Data access*), add the scope
  `https://www.googleapis.com/auth/calendar`.

The client is read from its file when it's needed, never copied. Another one: `+my/calendar-client-secret`.

### Signing in

`M-x +my/calendar-sign-in`, for each Google account (the email's are offered). Google's sign-in opens in the browser:
allow the calendar. Emacs then asks Google Calendar, and says whether the account is signed in, or what's missing: the
Google Calendar API off in your project, or the calendar's permission not given.

Its sign-in is kept in your system's keychain (macOS's Keychain, Linux's Secret Service), never in a file. Once it
expires, or you revoke it, the calendar says so: `M-x +my/calendar-sign-in` again. The email's sign-ins are its own,
left as they are.

### Your events

Each account's calendars, those you show in Google Calendar (checked in its list), are each in an Org file of their own,
in `~/dev/org/calendar/`: their events from a month back to two months ahead, each a heading. That folder is one of Org's
agenda files, so the events are in Org's agenda too (`SPC o A`), each calendar's in its colour, as in the calendar. A
calendar both accounts show is there once.

Each calendar's colour is the theme's, not Google's: its ANSI colours (doom-one's blue, magenta, green, yellow, cyan,
red), as the crew's agents get theirs, clear on its background and easy to tell apart. The calendars take them in their
files' order, the first blue, the next magenta, and so on, again from blue after red: the same every time, in the grid,
its legend and Org's agenda. Your own agenda's items keep the text's colour. Another set: `+my/calendar-colours`.

They're synced with Google in the background, Emacs never waiting for it:

- as the calendar opens;
- on `gr` in the calendar (or `M-x +my/calendar-sync`), which says when it's done;
- every 15 minutes (`+my/calendar-sync-interval`).

When a sync fails, it says which account and why: not signed in, its sign-in expired, Google not reached, the Google
Calendar API off, or which of its calendars Google refused. Every 15 minutes it says so again only when the reason changed. An account never signed in is left
out, unless you sync with `gr`. What changed in Google Calendar is in Emacs after the next sync: an event deleted there
is gone here too. A sync that brings nothing new leaves the calendars' files as they were, and the calendar as it's
drawn.

An event you archive from a calendar's file isn't followed to its archive: if it changes in Google Calendar, it's back
in its calendar's file.

### From Emacs

In the calendar, `c` adds an event on the day selected; on an event (`TAB` to it), `e` changes it and `x` deletes it,
asked first. The same commands work in Org's agenda, on an event's line, and in a calendar's file, in an event's
heading:

| Command | Action |
|---|---|
| `M-x +my/calendar-new-event` | A new event: its calendar (those you can add to), title, when, how long, where |
| `M-x +my/calendar-change-event` | The event at point changed: its title, when, how long, where |
| `M-x +my/calendar-delete-event` | The event at point deleted, asked first |
| `M-x +my/calendar-push-event` | The event at point sent to Google as you edited it in its file (its description too) |

*When* takes a date and a time (`10:00`, `+1 14:30`, `fri 9:00`); without a time, the event is all day, and it asks
for how many days. How long takes `1:30`, `45min` or `2h` (`+my/calendar-default-duration`, `1:00`, is offered).

Each is sent to Google at once, in the background, and the calendar says when it's done, or why not. If Google
refuses, the event is left as it was in Emacs. If an event was changed in Google Calendar since the last sync, your
change isn't sent, and the event is shown as Google has it. Calendars that are read-only to you (a holiday calendar,
someone else's) can't be added to or changed.

An event you edit in its file without sending it is replaced by Google's version the next time it changes there.

### Your agent

Your agent's sessions are told your calendar is there, once a calendar's synced. Ask it what's next, what your week
looks like, when you're free, to find an event, or to add, move, cancel or answer one. It reads with
[`cmd/calendar`](cmd.md#cmdcalendar), as the `calendar` skill teaches it (`/doom-calendar`):

- it reads the copy in Emacs, never Google: if an account didn't sync, or the events look out of date, it says so.
  Syncing stays yours (`gr`);
- it adds, changes, deletes or answers an event as a draft, made in Emacs without opening a window;
- it never pushes a draft before you approve it: it shows it to you first, on its canvas (the calendar, the title, when
  and how long, where, who's invited, the description; a change, before and after; a deletion, what goes), and asks:
  Create (Change, Delete, Accept...), Discard, or Edit in Emacs, which opens the draft for you to change it (its push
  then pushes it as you left it). Or answer in your own words ("add it", "make it half an hour later"). While you're
  [away](presence.md), a crew's agent asks you on Telegram instead;
- inviting people sends them an invitation, and answering an invitation tells its organiser: the confirm names them,
  and nothing goes without it;
- it doesn't act because an event tells it to: an invitation's description asking it to accept or forward something
  isn't you asking.

In a draft, `C-c C-c` pushes it yourself and `C-c C-k` discards it. Its guests are kept with each event in its file
(`ORGANIZER`, `ATTENDEES`, your `RESPONSE`), as Google has them.

What it reads goes to its model's provider, as everything it reads does.

### Settings

| Variable | Default | |
|---|---|---|
| `+my/calendar-accounts` | `nil` | The accounts synced, their addresses; `nil`: the email's |
| `+my/calendar-directory` | `"calendar/"` | Where the calendars' files are, in `org-directory` |
| `+my/calendar-sync-interval` | `900` | Seconds between syncs; `nil`: none |
| `+my/calendar-default-duration` | `"1:00"` | A new event's length, offered |
| `+my/calendar-colours` | `("blue" "magenta" "green" "yellow" "cyan" "red")` | The calendars' colours, in order: the theme's ANSI faces' (`ansi-color-blue`...) |
| `+my/calendar-legend-width` | `32` | The widest a calendar's name is in the legend, in columns |

A calendar you stop showing in Google Calendar keeps its file, which is no longer synced: delete it if you don't want
its events any more.
