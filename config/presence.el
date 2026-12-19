;;; $DOOMDIR/config/presence.el -*- lexical-binding: t; -*-
;; Presence: whether you're at Emacs. Loaded from config.el. While you're
;; away, what needs you can go elsewhere (Telegram: config/telegram.el); at
;; Emacs, everything stays in Emacs. Other modules read it, and follow it
;; through a hook; none of it is Telegram's (docs/presence.md).

;; ====== VARIABLES ======

;; THE STATES (config/presence/state.el)
;; - here: at Emacs;
;; - away: not at it (a note says when you're back, if you left one);
;; - quiet: away, and nothing sent anywhere until a time (the night).
;; SPC t a: here / away. M-x +my/away leaves a note ("back at 15:00", told to
;; the agents); M-x +my/quiet asks until when (08:00, or 2h; quiet ending:
;; away); M-x +my/here. The mode line says away (since when) or quiet (until
;; when); nothing while here. For other modules: (+my/presence) is here,
;; away or quiet, and `+my/presence-change-functions' runs on each change.

;; AWAY BY ITSELF, BACK BY ITSELF (config/presence/auto.el; the lock: lock.el)
;; Away once Emacs has had no input for `+my/away-after' minutes while not in
;; front (another app is, or the screen's off); at once when the screen
;; locks (checked every `+my/presence-poll' seconds while Emacs isn't in
;; front: macOS's ioreg, Linux's loginctl). Back, here, on a key or a click
;; in Emacs, or its frame coming to the front; not in the few seconds after
;; going away by hand (the keys that did it).
(defvar +my/away-after 10
  "Minutes without input, Emacs not in front, before you're away by itself;
nil: never by itself (by hand, or the screen locking).")

(defvar +my/presence-poll 30
  "Seconds between checks of the screen being locked, while Emacs isn't in
front.")

;; KEEPING THE MAC AWAKE (config/presence/awake.el)
;; While you're away (or quiet) and an agent works (a session's turn: yours,
;; a crew's, a workflow run's), the system's idle sleep is held off (macOS's
;; caffeinate -i; Linux's systemd-inhibit), so they keep working, and
;; whatever reaches you meanwhile still can. Let go once they're all idle,
;; or you're back. The display still sleeps; a closed lid on battery still
;; sleeps the Mac.
(defvar +my/away-keep-awake t
  "Non-nil: the system kept from sleeping while you're away and an agent
works (see above).")

;; THE MODE LINE (config/presence/state.el)
(defvar +my/presence-mode-line t
  "Non-nil: away or quiet said in the mode line.")

;; ====== KEY BINDINGS ======

(map! :leader
      :desc "Here / away" "t a" #'+my/presence-toggle)

;; ====== CODE ======

(load! "presence/state")
(load! "presence/lock")
(load! "presence/auto")
(load! "presence/awake")
