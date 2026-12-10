# Presence

Whether you're at Emacs. While you're away, your crews' agents reach you on [Telegram](telegram.md#a-crew-in-a-group);
while you're here, everything stays in Emacs.

| State | What |
|---|---|
| here | You're at Emacs |
| away | You're not. A note can say when you're back |
| quiet | Away, and nothing is sent anywhere until a time you set (the night) |

| Key | Action |
|---|---|
| `SPC t a` | Here / away (asks for a note, which can be empty) |
| `M-x +my/away` | Away, with a note: "back at 15:00" |
| `M-x +my/quiet` | Quiet until a time (`08:00`) or for a while (`2h`, `30m`). Then away |
| `M-x +my/here` | Here |

The mode line says `☾ away since 14:12` or `◌ quiet until 08:00`, and nothing while you're here. A click on it sets you
here.

## By itself

- **Away** once Emacs has had no input for 10 minutes while another app is in front, or at once when the screen locks.
- **Here** again on a key or a click in Emacs, or when it comes to the front. Not in the few seconds after you set
  yourself away, so the keys that did it don't bring you back.

Set in `config.el`:

| Setting | Default | What |
|---|---|---|
| `+my/away-after` | `10` | Minutes without input, Emacs not in front, before you're away. `nil`: only by hand, or the screen locking |
| `+my/away-keep-awake` | `t` | Keep the computer from sleeping while you're away and an agent works |
| `+my/presence-mode-line` | `t` | Away or quiet in the mode line |

## Your agents keep working

While you're away or quiet and one of your agents works (a session's turn: yours, a crew's, a workflow run's), the
computer doesn't go to sleep, so they keep going and can still reach you. It sleeps again once they're all done, or
you're back. The display still sleeps. On macOS, closing the lid on battery still sleeps the Mac.

Your agents are told how to ask whether you're here: `emacsclient --eval '(+my/presence)'` prints `here`, `away` or
`quiet`.
