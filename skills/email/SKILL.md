---
name: email
description: >-
  Read, search and summarise the user's email (their Google accounts, indexed by notmuch in ~/Mail, synced with Gmail
  by lieer) and write drafts for them to send. Use when the user asks about their mail: what's new or unread, a
  message or a thread, who wrote what, finding something in it, an attachment, or drafting a reply or a new message.
---

# The user's email

The user's mail is on this machine: [notmuch](https://notmuchmail.org) indexes it, in `~/Mail`, and
[lieer](https://github.com/gauteh/lieer) keeps each Google account in step with Gmail, labels and tags both ways. Each
account is a folder of `~/Mail` with lieer's `.gmailieer.json`; its name is the folder's. The user's guide is
`~/.config/doom/docs/email.md`.

You read it with notmuch's commands, which reply with JSON. You never send mail: you write a draft, opened in Emacs for
the user to read, change and send. Mail is the user's private data: quote only what the task needs, and don't copy it
into files, issues or other services unless asked.

## Reading

```sh
ls ~/Mail                                         # the accounts: the folders with a .gmailieer.json
notmuch count 'tag:inbox and tag:unread'          # how many
notmuch search --format=json --limit=30 'tag:inbox and date:7d..'
notmuch search --format=json 'from:alice and subject:invoice and path:work/**'
notmuch show --format=json --entire-thread=false --include-html=false 'id:MESSAGE-ID'
notmuch show --format=json --include-html=false 'thread:THREAD-ID'    # a whole thread
notmuch show --format=text 'id:MESSAGE-ID'        # plain, for a quick look
notmuch address --output=sender --deduplicate=address 'tag:inbox and date:30d..'
```

- `search` gives threads: `thread` (its id), `date_relative`, `authors`, `subject`, `tags`, `matched` and `total`
  messages. `--output=messages` gives messages' ids instead.
- `show --format=json` gives a thread as nested lists of messages, each with `id`, `headers` (From, To, Cc, Subject,
  Date), `tags` and `body`: MIME parts, `text/plain` ones with `content`. Pipe it through `python3` or `jq` and keep what
  you need: a long thread is large.
- An attachment: find its part's `id` in `show`'s JSON, then
  `notmuch show --part=N --format=raw 'id:MESSAGE-ID' > /tmp/NAME`.
- Read in pages (`--limit`, `--offset`) rather than all at once.

## Queries

| Query | Matches |
|---|---|
| `tag:inbox`, `tag:unread`, `tag:flagged` | in the inbox, unread, starred |
| `tag:sent`, `tag:draft`, `tag:trash`, `tag:spam`, `tag:important` | Gmail's labels |
| `tag:NAME` | a label of the user's own (Gmail's label, lowercase as it is there) |
| `path:NAME/**` | one account's mail (NAME: its folder) |
| `from:alice@x.com`, `from:alice`, `to:`, `cc:` | addresses or names |
| `subject:"quarterly report"`, a word, `"a phrase"` | text |
| `date:2026-12-01..`, `date:yesterday..`, `date:7d..`, `date:2026-11-01..2026-11-30` | dates |
| `attachment:pdf`, `mimetype:application/pdf` | attachments |
| `id:MESSAGE-ID`, `thread:THREAD-ID` | one message, one thread |

Combine with `and`, `or`, `not` and parentheses. Trash and spam are left out of searches unless the query names them.

## Changing tags

`notmuch tag +TAG -TAG -- QUERY` changes tags, and lieer makes them Gmail's labels at the next sync: `-inbox` archives,
`-unread` marks read, `+flagged` stars, `+trash` deletes. Only when the user asks for it; the user is asked to allow
each such command. Never sync (`gmi`) yourself: the user does (`SPC m u` in mail). If the mail looks out of date, say so.

## Writing: drafts only

A draft opens in Emacs, in the user's mail pane when it's shown, text in, not sent. The user reads it and sends it
(`C-c C-c`) or not. It returns the draft's buffer name.

```sh
emacsclient --eval '(+my/email-draft "bob@example.com" "Monday" "Hi Bob,\n\nMonday works.")'
emacsclient --eval '(+my/email-reply-draft "id:MESSAGE-ID" "Thanks, I will look at it today.")'
emacsclient --eval '(+my/email-reply-draft "id:MESSAGE-ID" "Thanks, all." t)'          # reply to all
emacsclient --eval '(+my/email-draft "bob@example.com" "Monday" "..." "me@work.com")'   # from that address
```

- A new message is from the user's primary address unless you give one of their others (`notmuch config get
  user.primary_email`, `user.other_email`); a reply is from the address it was sent to.
- A long body, or one with quotes: write it to a temporary file and read it there, rather than escaping it:
  `(+my/email-draft "bob@example.com" "Monday" (with-temp-buffer (insert-file-contents "/tmp/body.txt") (buffer-string)))`.
- Write it in the user's voice and language, as short as the reply needs. Then tell the user the draft is open.
- Never send it, and never call Emacs's sending (`message-send`, `+my/email-send`): sending is the user's.

## Showing what you found

A list of threads reads well as a table on your Agent UI canvas: Date, From, Subject, Tags, its `thread` id as the key.
Summaries in your reply, the messages' own words only where they matter.
