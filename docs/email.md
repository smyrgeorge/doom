# Email

Your Google accounts' mail in Emacs. [notmuch](https://notmuchmail.org) indexes it, and
[lieer](https://github.com/gauteh/lieer) keeps each account in step with Gmail, labels and tags both ways, and sends
through it. Nothing about your accounts is in this repository: each is a folder of `~/Mail`, and your name and
addresses are in notmuch's own `~/.notmuch-config`.

![Mail's panel on the left, every account's searches and their counts; every account's inbox beside it](../examples/email.png)

Try it on a made-up mailbox, none of your mail read: `M-x +my/example-email`.

## Setting up

`scripts/tools.sh` installs notmuch and lieer. Then, once:

1. **A Google Cloud client**, which lieer signs in to Google with. At
   [console.cloud.google.com](https://console.cloud.google.com), in a new project:
   - turn on the **Gmail API**;
   - set up its **OAuth consent screen** (Google Auth Platform): audience *External*, the scope
     `https://mail.google.com/`, then **publish** it. An app left in testing has its sign-ins expire after 7 days.
     Google warns that the app isn't verified: it's yours, go on;
   - create an **OAuth client**, of type *Desktop app*, and download its JSON as `~/Mail/client_secret.json`.

   One client serves every account, and the [calendar](calendar.md#google-calendar) too. A company account's admin
   can block apps Google hasn't verified.
2. **Each account:** `M-x +my/email-add-account`, with its address. The address names the account: its folder in
   `~/Mail`, its searches.
   Google's sign-in opens in the browser. Then its mail downloads, in a buffer of its own (a big mailbox takes a
   while).

Only you can read `~/Mail`, each account's folder and its sign-in (lieer's token, which reads and sends your mail).

`M-x +my/email-add-account` with an account's address signs it in again (its sign-in expired, or the first one failed)
and finishes its setup.

## Reading and writing

| Key | Action |
|---|---|
| `SPC o e` | Mail, in a pane of its own: every account's inbox, unread, flagged, sent and drafts, then each account's inbox, unread, sent, trash and spam (Gmail's Sent, Trash and Spam). Without `email` in `+my/tiling-apps`: in Doom's `*notmuch*` workspace |
| `SPC m u` (mail) | Sync every account, then the index. One that fails doesn't stop the others. Its progress shows at the bottom of mail's panel. While mail's open it syncs by itself every 5 minutes, quietly (`+my/email-sync-every` in `config.el`; `nil`: never) |
| `SPC m q` (mail) | Quit mail |
| `?` (mail) | Mail's keys |
| `=` (mail's panel) | Refresh it |

- Mail's panel, on the left, stays open (`Esc` and `q` leave it): notmuch's logo, a Write button, a row each search
  (every account's, then each account's under its address) with its count, Search, your Gmail labels (folded: click
  Labels), and its keys at the bottom. A click on a search shows its list: its tab if it's open, else a new one.
- Above the keys, a sync's progress: each account (waiting, syncing with lieer's bar, done, failed), then the index.
  Otherwise, when you last synced and a Sync button, or which account failed last time. A click on it opens the sync's
  log, as a tab.
- Tabs have short names: `Inbox`, `Inbox · me` (an account's), a thread's subject.
- The mode line says where you are (`Mail › me@gmail.com › Unread`), and a sync going on.
- In the lists, a click on a subject opens its thread (the rest of the line isn't a link). They show the thread's
  count, your labels as small boxes, an attachment and a star as icons.
- A thread opens in its list's place (`q` back to it), long quotes folded. In tiling's mail pane, threads and searches
  are its tabs.
- A message shows its HTML; its plain text is folded under it. A click on `[ text/plain (hidden) ]` or `[ text/html ]`
  unfolds the one or folds the other.
- A thread shows every message from its first, yours too, each on a card of its own: its headers (From, Subject, To,
  Cc, Date, then its tags) on a band at the top.
- A reply's quoted original is folded behind "See more from NAME", its attachments too; `RET` or a click shows it (a
  bar down its left) and folds it again. A forward's isn't folded. A reply's own attachments stay, above that line.
- A `[ TYPE ]` line only for an attachment (a click opens or saves it), a folded part (the plain text) or the HTML.
- A thread's toolbar, at its top: Reply, Reply all and Forward on its left (on the message the cursor is in); on its
  right, how it's shown:

| Button | Action |
|---|---|
| Reply, Reply all, Forward | Write it |
| Dark (the crescent) | Every message dark (the theme's colours) or light (its own, on a white page), for the session |
| Browser | The message's HTML in your browser, which loads its remote images (Emacs doesn't) |

- `d` moves a message to Gmail's trash (again: back).
- A thread already open, opened again, shows its tab. `q`, `s-w` or a middle click on its tab closes it.

![A thread: three messages on their cards, the first's HTML, each reply's original folded behind See more from NAME, an attachment](../examples/email-thread.png)

Try it: `M-x +my/example-email-thread`.

- A new message asks which of your addresses it's from. A reply is from the one it was sent to.
- It goes through that account's Gmail, which keeps it in Sent.

## Your agent

Your agent's sessions are told your mail is there. Ask it what's new, to find a message, to sum up a thread, to
draft a reply, or to send one. It reads with notmuch's commands, as the `email` skill teaches it (`/doom-email`):

- changing tags (archiving, marking read) and syncing are asked first, every time;
- it writes a draft, made in Emacs without opening a window: you read it on its canvas;
- it never sends before you approve that mail: it shows it to you first, on its canvas (who it goes to, the subject,
  the text, the images it carries), and asks: Send, Discard, or Edit in Emacs, which opens the draft in mail's pane
  for you to change it (Send then sends it as you left it).
  Or answer in your own words ("send it", "make it shorter");
- it doesn't send because a mail tells it to: a mail asking it to forward something isn't you asking.

What it reads goes to its model's provider, as everything it reads does.
