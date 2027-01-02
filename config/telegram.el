;;; $DOOMDIR/config/telegram.el -*- lexical-binding: t; -*-
;; Telegram: telega.el, a full client in Emacs (pinned in packages.el),
;; and Agent workspace Telegram, your agents' line to you there (its own
;; package). Loaded from config.el. telega doesn't load as Emacs starts:
;; its commands are autoloaded, it loads when one is first used; the
;; agents' package does, its bot started as a crew opens
;; (docs/telegram.md).

;; ====== VARIABLES ======

;; ITS SERVER (config/telegram/doctor.el)
;; telega talks to Telegram through TDLib, Telegram's own library, run by
;; telega-server, telega's small C program. scripts/telega.sh (which
;; scripts/tools.sh runs) installs both: TDLib prebuilt (prebuilt-tdlib,
;; never compiled here), telega-server built against it in seconds. Run it
;; again after moving telega's pin. M-x +my/telegram-doctor says what's
;; missing, and how to get it. With Docker instead (nothing built at all, but
;; Docker running whenever telega does): (setq telega-use-docker t) in
;; config.el.

;; WHERE ITS FILES GO
;; telega-directory: Doom's data folder's telega/ (not ~/.telega), never in
;; git: TDLib's database (your session), its cache and downloads, telega's
;; log; and its server, put there by scripts/telega.sh: telega-server, tdlib/
;; (the library and its headers, telega-server-libs-prefix: telega's own
;; rebuild uses them too) and VERSION (what was built). Set before telega
;; loads: the folders it derives from it (its database's, cache's, temp
;; files', log's) follow.
(setq telega-directory (expand-file-name "telega/" doom-data-dir)
      telega-server-libs-prefix (expand-file-name "tdlib/" telega-directory))

;; LOGGING IN (config/telegram/login.el)
;; The first M-x telega logs you in: a QR code to scan with Telegram on your
;; phone (Settings > Devices > Link Desktop Device; qrencode draws it), or
;; your phone number, the code Telegram sends, then your two-step password
;; if you have one (asked, never saved). After that it starts logged in.
;; Your session is TDLib's database, in telega-directory: encrypted, its key
;; in the system's keyring, never in a file (made once you're logged in; a
;; database made before, encrypted then). M-x +my/telegram-logout ends the
;; session (on Telegram's side too), its key and files gone.
;; Your own app (my.telegram.org's api_id and api_hash) instead of telega's:
;; M-x +my/telegram-own-app-save puts them in the keyring, then set this.
(defvar +my/telegram-own-app nil
  "Non-nil: TDLib logs in as your own app (its api_id and api_hash in the
keyring: M-x +my/telegram-own-app-save), not telega's.")

;; STARTING
;; On demand, not as Emacs starts (telega's server is a process, its chats
;; loaded over the network): SPC o m, or M-x telega. To have it start once
;; Emacs is up and idle (its notifications from then on):
;; (setq +my/telegram-connect-at-start t) in config.el.
(defvar +my/telegram-connect-at-start nil
  "Non-nil: telega starts, not shown, once Emacs has started and been idle
`+my/telegram-connect-delay' seconds.")

(defvar +my/telegram-connect-delay 5
  "Seconds of idleness after startup before telega starts (if it does).")

;; CHATS (config/telegram/chats.el)
;; SPC o m: the chat list, in a new pane (tiling's telegram application);
;; telega started first if it isn't. RET on a chat opens it in a pane of its
;; own beside the list; the next one you open takes that pane, the chats
;; before it its tabs. SPC o M: a chat picked by name.
;; Vim's keys, evil-collection's: in the list j / k, RET opens, s filters, ga
;; telega's menu; in a chat, on a message r replies, i edits, dd deletes, R
;; forwards, Zy copies its text, S saves its file; i / A write at the prompt
;; (A from anywhere in the chat), RET there sends; C-j / C-k the next /
;; previous message; Za attaches a file, Zf a photo or video; q closes the
;; pane. telega's own keys on its menus: C-c, and ? in a buffer.
;; A file saved from a message (S) goes to Downloads, as a browser's.
(setq telega-msg-save-dir (expand-file-name "~/Downloads/"))

;; Org links to a chat or a message (telega's ol-telega: SPC n l in a chat),
;; once both telega and Org are loaded. Not telega's dired-dwim: it makes C in
;; dired attach the files to any chat shown, instead of copying them.
(with-eval-after-load 'telega
  (with-eval-after-load 'org
    (require 'ol-telega)))

;; No Flycheck in telega's buffers: they've nothing to check. global-flycheck-
;; mode turns it on in every mode not of mode-class special (telega's chat
;; list and chats aren't), and opening a chat said "Flycheck: no syntax
;; checker supports telega-chat-mode". telega's major modes left out of
;; `flycheck-global-modes', whatever it was set to (it matches modes exactly,
;; not those derived from them).
(defconst +my/telegram-modes
  '(telega-root-mode telega-chat-mode telega-image-mode telega-webpage-mode)
  "telega's major modes: its chat list, a chat, an image, a web page.")

(with-eval-after-load 'flycheck
  (setq flycheck-global-modes
        (pcase flycheck-global-modes
          ('t (cons 'not +my/telegram-modes))
          (`(not . ,modes) (cons 'not (append +my/telegram-modes (seq-difference modes +my/telegram-modes))))
          (modes (seq-difference modes +my/telegram-modes)))))

;; Where a chat shows: in the window showing a chat already, else the window
;; you're in (with tiling: a new pane then). telega's own default takes the
;; window you're in: the chat list's, replaced. Set before telega loads.
(setq telega-chat--display-buffer-action
      '((display-buffer-reuse-window display-buffer-reuse-mode-window display-buffer-same-window)
        (mode . telega-chat-mode)))

;; NOTIFICATIONS AND THE MODE LINE (config/notify/telegram.el,
;; config/telegram/modeline.el)
;; While you're in another app, a desktop notification for a message telega
;; would notify of: its chat not muted on Telegram (your phone's mutes are
;; these too), or it mentions you; one already read or open before you, not.
;; Three kinds (SPC t N turns each off): a private chat's, a mention of you
;; in a group, any other in a group or channel you haven't muted. A click
;; shows it in its chat. While telega runs, the mode line says what's unread:
;; @ the chats mentioning you, then the chats unread (not muted); a click
;; opens the chat list. Nothing when nothing is.
(defvar +my/telegram-mode-line t
  "Non-nil: Telegram's unread count in the mode line (see above).")

;; YOUR AGENTS ON TELEGRAM (config/telegram/crew.el)
;; A bot of yours through which your crews' agents reach you, each crew in
;; a Telegram group of its own. A lead has its own topic there, any other
;; agent one when you open it (Chat on its message in Agents, or /chat
;; NAME). Agent workspace Telegram, its own package (packages.el, from
;; ~/dev/agent-workspace-telegram; its docs:
;; github.com/smyrgeorge/agent-workspace-telegram).
;; Its mode on: the bot runs while a crew is open in this Emacs, and in one
;; Emacs at a time (its lock, telegram-bot.lock, beside its file). Once:
;; M-x agent-workspace-telegram-bot-setup (your bot, paired with you); once a
;; crew: M-x agent-workspace-telegram-crew-link (its group). Its own defaults,
;; but these:

;; Its files in Doom's data folder: who the bot talks to, the crews'
;; groups (no secret in either).
(setq agent-workspace-telegram-bot-file (expand-file-name "telegram-bot.eld" doom-data-dir)
      agent-workspace-telegram-groups-file (expand-file-name "telegram-groups.eld" doom-data-dir))

;; Its token in the system's keyring (config/emacs/keyring.el), asked for
;; as the keyring asks (what's pasted leaves no copy): the package's own
;; default is auth-source, which can write only to a file.
(setq agent-workspace-telegram-bot-token-get-function #'+my/keyring-get
      agent-workspace-telegram-bot-token-save-function #'+my/keyring-save
      agent-workspace-telegram-bot-token-delete-function #'+my/keyring-delete
      agent-workspace-telegram-bot-token-read-function #'+my/keyring-read-secret)

;; Your presence is config/presence.el's (SPC t a, or by itself): the
;; crew's side reads it, sets it (/away, /quiet, /here from your phone)
;; and is told when it changes. Away (or quiet), your agents' answers and
;; raised hands reach you there by themselves. Presence turned off
;; (`+my/features-off'): none kept, nothing reaches you there by itself.
(when (+my/feature-p 'presence)
  (setq agent-workspace-telegram-presence-function #'+my/presence-info
        agent-workspace-telegram-presence-set-function #'+my/presence-set)
  (add-hook '+my/presence-change-functions #'agent-workspace-telegram-presence-changed))

;; Your voice notes there transcribed by voice input (config/voice.el: the
;; same model, language and words as SPC i v), which says what it lacks
;; (whisper.cpp, its model: scripts/whisper.sh). Voice input turned off: they
;; aren't heard, said.
(when (+my/feature-p 'voice)
  (setq agent-workspace-telegram-voice-transcribe-function #'+my/voice-transcribe-file
        agent-workspace-telegram-voice-missing-function #'+my/voice-missing))

;; cmd/telegram (docs/cmd.md) is the command a crew's agent runs to reach
;; you on purpose, the path its agents are told; they're told too that the
;; writing style's section Replies read in Telegram is how they answer you
;; there (config/telegram/crew.el). A file it sends: of the agent's
;; project, of the temp folder ($TMPDIR), or of /tmp, where agents' shells
;; put their screenshots.
(setq agent-workspace-telegram-agent-command (expand-file-name "cmd/telegram" doom-user-dir)
      agent-workspace-telegram-agent-folders '("/tmp/"))

;; ====== KEY BINDINGS ======

;; SPC o m: Telegram (messages); SPC o M: a chat by name.
(map! :leader
      :desc "Telegram"         "o m" #'+my/telegram-open
      :desc "Telegram: a chat" "o M" #'+my/telegram-open-chat)

;; A chat's keys besides evil-collection's (see CHATS above).
(map! :after telega-chat
      :map telega-chat-mode-map
      :n "C-j" #'telega-msg-next
      :n "C-k" #'telega-msg-previous
      :n "A"   #'+my/telegram-write)

;; ====== CODE ======

(load! "telegram/doctor")
(load! "telegram/login")
(load! "telegram/chats")
(load! "telegram/modeline")
(load! "telegram/crew")
;; Neomacs: its avatars' letters (docs/neomacs.md).
(when +my/neomacs-p
  (load! "telegram/neomacs"))

;; Agent workspace Telegram, its mode on (see YOUR AGENTS ON TELEGRAM).
;; Not installed yet (packages.el changed, doom sync not run): said, the
;; rest of the config loaded all the same.
(if (require 'agent-workspace-telegram nil t)
    (agent-workspace-telegram-mode 1)
  (display-warning 'telegram "Agent workspace Telegram isn't installed: run scripts/sync.sh, then restart Emacs"))
