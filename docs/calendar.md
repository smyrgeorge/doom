# Calendar

Your Org agenda as a calendar: a month's grid ([calfw](https://github.com/kiwanami/emacs-calfw)) of what's scheduled,
due or timestamped in your agenda files (`org-agenda-files`: `~/dev/org/`). Google Calendar's events come next: for
now, its sign-in.

| Key | Action |
|---|---|
| `SPC o k` | The calendar, in a pane of its own, today selected. Without `calendar` in `+my/tiling-apps`: in Doom's `*calendar*` workspace |
| `h` / `l` | The day before / after |
| `j` / `k` | The week after / before |
| `<` / `>` | The month before / after |
| `t` | Today |
| `D` / `W` / `T` / `M` | A day / a week / two weeks / a month |
| `RET` | The day's items (`q` closes them) |
| `gr` | Draw it again, your agenda files read again |
| `q` | Close it, its pane too |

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
