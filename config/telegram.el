;;; $DOOMDIR/config/telegram.el -*- lexical-binding: t; -*-
;; Telegram: telega.el, a full client in Emacs (pinned in packages.el).
;; Loaded from config.el. Nothing of it loads as Emacs starts: telega's
;; commands are autoloaded, it loads when one is first used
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

;; THE BOT (config/telegram/bot.el, config/telegram/bot-http.el)
;; Emacs's line to you on Telegram, for your agents: a bot you make, not your
;; account. Telegram notifies your phone of a bot's messages (not of your
;; own, to Saved Messages), they can carry buttons, and your agents stay
;; apart from your account; it works without telega running. Its chat shows
;; in telega too (never notified there: its messages are Emacs's own).
;; M-x +my/telegram-bot-setup: make a bot in Telegram (@BotFather, /newbot),
;; give its token (checked, kept in the keyring, never in a file), then open
;; the link shown (or scan its QR code with your phone) and press Start in
;; Telegram: you're paired, the only one it talks to (anyone else ignored,
;; never answered). Its code: 32 random characters, good for 10 minutes and
;; `+my/telegram-bot-pairing-tries' wrong ones (anyone may send one: each
;; said, with who; then dropped, M-x +my/telegram-bot-setup again). It runs
;; while Emacs does (polling Telegram: one call waiting at a time).
;; M-x +my/telegram-bot-forget undoes it (revoke the token in Telegram too).
;; Its calls go through curl, the token on no command line (its stdin) and
;; in nothing said ([redacted]).
(defvar +my/telegram-bot-file (expand-file-name "telegram-bot.eld" doom-data-dir)
  "Who the bot talks to (you, paired), and its name: no secret.")

(defvar +my/telegram-bot-pairing-tries 5
  "Wrong pairing codes sent to the bot before its code is dropped.")

(defvar +my/telegram-bot-poll-timeout 50
  "Seconds a call for the bot's updates waits for one (long polling).")

(defvar +my/telegram-bot-retries '(5 10 30 60)
  "Telegram out of reach: seconds before each new try, the last one again
and again.")

(defvar +my/telegram-bot-rate 20
  "Messages the bot sends at most in `+my/telegram-bot-rate-window' seconds;
more wait their turn.")

(defvar +my/telegram-bot-rate-window 60
  "Seconds `+my/telegram-bot-rate' counts over.")

;; Its token in the system's keyring (config/emacs/keyring.el), asked for
;; as the keyring asks (what's pasted leaves no copy): the bot's own
;; default is auth-source, which can write only to a file.
(setq +my/telegram-bot-token-get-function #'+my/keyring-get
      +my/telegram-bot-token-save-function #'+my/keyring-save
      +my/telegram-bot-token-delete-function #'+my/keyring-delete
      +my/telegram-bot-token-read-function #'+my/keyring-read-secret)

;; A CREW'S GROUP (config/telegram/groups.el, config/telegram/crew-link.el)
;; Your agents reach you through the bot in their crew's group: a crew of
;; agents (config/agent-workspace.el) in a Telegram group of yours, each
;; agent in a topic of its own. Once per crew: make a group in Telegram and
;; turn its topics on (its settings: Topics), then M-x +my/telegram-crew-
;; link (the crew of the project you're in): a link, and its QR code (in
;; your chat with the bot too, a button), that has Telegram add the bot to
;; the group you pick, as its admin (Manage Topics already ticked); the
;; crew is linked there at once. Good for 10 minutes. The group's name is
;; yours: the bot never changes it. By hand instead: add the bot, make it
;; an admin with Manage Topics, send /link there: the crews open in Emacs
;; come as buttons. Kept across restarts; renamed in
;; Telegram, its new name kept. /unlink there, or M-x +my/telegram-crew-
;; unlink, undoes it. A crew has one group, a group one crew. The bot hears
;; you there, and you alone; added to a group by anyone else, it leaves
;; (@BotFather must let it join groups: /setjoingroups, Enable, its
;; default). Sessions outside a crew (and workflows' runs) don't reach
;; Telegram. One bot per Emacs: Telegram gives a bot's messages to one
;; program only, so each computer has a bot of its own.
(defvar +my/telegram-groups-file (expand-file-name "telegram-groups.eld" doom-data-dir)
  "The crews' groups (no secret): the bot's id, each crew's project, its
group's id and title, its agents' topics, its Agents and Monitors topics'
messages, its Activity, Requests, Issues and Pulse topics.")

;; Each agent of the crew gets a topic there (config/telegram/crew-topics.el;
;; on demand, once you open it: below), "ada · builder", the colour nearest
;; its own: made as the group is linked and as an agent joins, renamed with
;; it, closed when it leaves or the crew closes, reopened when it's back;
;; the same topics after Emacs restarts.
;; What you write in an agent's topic goes to it (config/telegram/crew-
;; talk.el), as the crew's room sends yours (queued while it works; the room
;; says it's from Telegram), whatever your presence: linking the group was
;; your consent. The agent gets it starting with [Telegram], so it writes
;; its answer short, for a phone. In General, the room's #name, #role and
;; #all. Commands for an agent (config/telegram/crew-commands.el), in its
;; topic (or with its name: /sleep ada): /status its card, /sleep, /wake,
;; /loop on|off, /reset (fresh, as the crew's r does), /stop (its turn, its
;; context kept); Sleep and Reset asked first while it works.

;; AN AGENT'S THREAD, PER AGENT OR ON DEMAND (config/telegram/crew-topics.el,
;; crew-threads.el)
;; Per agent: each agent a topic of its own, always, as above. On demand:
;; the group holds General, a topic per lead (agent-workspace's roles that
;; lead: always their own), Agents, Monitors, Requests, Issues, Pulse and
;; Activity, and nothing else until you press 💬 Chat on an agent's card
;; in Agents (or /chat NAME): its thread made, named and coloured as a
;; topic is, and what you write there, its answers, its questions and its
;; live message go there until you close it: Close chat (there, or on its
;; card), or /close there. The topic is deleted (a closed one stays in
;; Telegram's list), the agent back to its card (its answers) and Requests
;; (its questions: one waiting in the thread asked again there); its
;; history stays in Emacs. Meanwhile, a turn you start in General (#name)
;; answers you there, and its cmd/telegram messages go there, labelled.
;; Each crew says its own in its crew.json: "settings": {"telegram":
;; {"threads": "on-demand"}} (or "per-agent"); this for the crews that
;; don't. Switched in a linked crew (crew.json edited, then gR): on demand,
;; each agent's topic deleted but a lead's and those where something waits
;; for you (a raised hand, a question, a turn of yours from Telegram), its
;; thread until you close it; per agent, each agent's topic made. Said in
;; General.
(defvar +my/telegram-crew-threads 'per-agent
  "How a linked crew's agents get a topic in its group, for the crews whose
crew.json doesn't say: `per-agent', each its own, always; `on-demand',
none until you press Chat on its card (a lead's always).")

;; WHILE YOU'RE AWAY (config/presence.el: SPC t a, or by itself)
;; Each turn of an agent answers you in its topic, whoever started it: what
;; it said after its last tool call; its raised hands come there too, with
;; their buttons (config/telegram/crews.el; several questions, each with
;; its own: crew-questions.el), and what it sends with cmd/telegram. A turn
;; you started from Telegram answers you there whatever your presence, a
;; reply to your message, in full. While the bot's queue holds more than
;; this many messages, an agent's answers wait and go together, and its
;; live message isn't edited (see AN AGENT AT WORK).
(defvar +my/telegram-crew-backlog 3
  "Messages waiting in the bot's queue beyond which a crew agent's answers
wait, then go together.")

;; Your presence is config/presence.el's: the crew's side reads it, sets it
;; (/away, /quiet, /here from your phone) and is told when it changes.
(setq +my/telegram-presence-function #'+my/presence-info
      +my/telegram-presence-set-function #'+my/presence-set)
(add-hook '+my/presence-change-functions #'+my/telegram-presence-changed)

;; A turn you didn't start from Telegram (an issue's report, a loop's turn)
;; answers you in short: its first paragraph (up to its first blank line),
;; cut at a sentence's end when longer than this many characters, a More
;; button under it sending the rest, a reply to it. One that short goes as
;; it is. Emacs keeps the whole answer. nil: each in full.
(defvar +my/telegram-crew-forward-brief t
  "Non-nil: an answer forwarded while you're away (its turn not yours
from Telegram) goes as its first paragraph, a More button for the rest.")

(defvar +my/telegram-crew-forward-brief-max 600
  "Characters of a forwarded answer's first paragraph beyond which it's
cut, at its last sentence's end before them.")

;; THE ACTIVITY TOPIC (config/telegram/crew-room.el)
;; A linked crew's group has a topic named Activity, its icon 📰: the crew's
;; feed, to scroll on your phone, General kept for talking to the crew.
;; Meanwhile (you away) what the crew's room says of it goes there, a line
;; each, no notification: agents joining, leaving or stuck, what they did
;; to issues, their messages to each other, its monitors telling you
;; something; the agent's colour and name, what happened, the issue's id
;; and title. Nothing there asks you anything. The first at once, more
;; within this many seconds together, all of them later while the bot's
;; queue is long (`+my/telegram-crew-backlog'). Made as the group is
;; linked, closed with the crew, reopened when it's back; the same topic
;; after Emacs restarts (kept with the link). There, #name to that agent,
;; as in General.
(defvar +my/telegram-crew-activity t
  "Non-nil: a linked crew's group has an Activity topic, the crew's feed;
nil, the feed goes to its General.")

(defvar +my/telegram-crew-room-batch 60
  "Seconds after a line of the crew's feed goes to its Activity topic
during which more waits, then goes together.")

;; THE CREW'S BOARD (config/telegram/crew-board.el, crew-cards.el)
;; /status in a linked crew's General: its board, a new message, saying
;; what each agent is doing now (its state and for how long, its issue,
;; where it is in its turn, its changed files, its loop; a raised hand ✋,
;; stuck ⛔) and the ready issues for the crew's roles. In an agent's
;; topic: its card, a new message: its state and for how long, its issue
;; and branch, where it is, its changed files, its loop, its events
;; waiting, what it asks; and its buttons: Sleep or Wake, Loop on or off,
;; Reset, Stop while it works. Neither pinned nor edited after: /status
;; again for the latest.

;; THE AGENTS TOPIC (config/telegram/crew-agents.el)
;; A linked crew's group has a topic named Agents, its icon 🤖: a message per
;; agent of the crew, never pinned, no notification: its colour, name and
;; role, its card's text and buttons (see THE CREW'S BOARD), what a button
;; did shown in a popup on your phone, a question asked first going to the
;; agent's topic: nothing posted there but these messages. An agent
;; joining gets one, one leaving has its message deleted. While you're away
;; (or quiet: an edit never notifies), each is edited as its agent changes,
;; at most once in this many seconds, nothing changed no edit, none while
;; the bot's queue is long (`+my/telegram-crew-backlog'). Back at Emacs,
;; each edited once to end with "not updated since HH:MM: you're at Emacs";
;; away again, brought up to date at once. Closed with the crew, reopened
;; when it's back; the same messages after Emacs restarts (kept with the
;; link). There, a reply to an agent's message goes to it, #name to that
;; agent, as in General. An agent without a topic of its own answers you
;; on its message instead: after each turn not started from Telegram, its
;; message ends with that answer in short (as in a topic), edited at once,
;; whatever your presence; its topic opened, the answer comes there in
;; full, gone from its message.
(defvar +my/telegram-crew-agents t
  "Non-nil: a linked crew's group has an Agents topic, a message per agent.")

(defvar +my/telegram-crew-agents-interval 30
  "Seconds between two edits of an agent's message in the Agents topic, at
least.")

;; THE MONITORS TOPIC (config/telegram/crew-monitors.el)
;; A linked crew with monitors (agent-workspace's, .agent-workspace/
;; monitors/) has a topic named Monitors in its group, its icon 👀: a message
;; per monitor, never pinned, no notification: its name, on or paused (or
;; not trusted, refused, and why), when and what it does, its last firing
;; with its outcome, when it fires next. A monitor added gets one, one
;; removed has its message deleted. While you're away (or quiet), each is
;; edited as its monitor changes, at most once in this many seconds, ending
;; with when it was; nothing changed no edit, none while the bot's queue is
;; long. Back at Emacs, as the Agents topic: each edited once to say so;
;; away again, brought up to date. A temporary monitor (agent-workspace
;; monitor add) marked ⏳, with how it ends and who made it; ended, its
;; message edited to say why, deleted half an hour later. Its buttons:
;; Pause (Resume, paused), Run now (Run or Cancel asked first, on its
;; message), Firings (its recent firings under its status, until pressed
;; again); what each did shown in a popup on your phone, nothing posted
;; there but these messages; each action in the crew's room, from
;; Telegram, its message edited at once (at Emacs too). Trusting one stays
;; in the app.
(defvar +my/telegram-crew-monitors t
  "Non-nil: a linked crew with monitors has a Monitors topic, a message per
monitor.")

(defvar +my/telegram-crew-monitors-interval 30
  "Seconds between two edits of a monitor's message in the Monitors topic,
at least.")

(defvar +my/telegram-crew-monitors-ended-shown (* 30 60)
  "Seconds a temporary monitor's message stays in the Monitors topic once
it ended, saying why, before it's deleted.")

;; THE REQUESTS TOPIC (config/telegram/crew-requests.el)
;; A linked crew's group has a topic named Requests, its icon ❓: what an
;; agent asks of you (a raised hand: a permission, a question, a decision)
;; when it has no thread open to ask in (Telegram refused it a topic), as a
;; request: its colour, name and role, its issue, what it asks, its options
;; as buttons; a reply to it, in your own words, answers it. Answered (there,
;; in Emacs, or the agent gone on without it), its message says what was
;; chosen and by whom, its buttons gone: what still waits shows at a glance.
;; An agent whose thread is open asks there, as before. Made as the group
;; is linked, closed with the crew (what still waits saying so), reopened
;; when it's back; the same topic after Emacs restarts (kept with the
;; link). There, #name to that agent, as in General. nil: no Requests
;; topic, those requests in General.
(defvar +my/telegram-crew-requests t
  "Non-nil: a linked crew's group has a Requests topic, what an agent
without a thread asks of you.")

;; THE ISSUES TOPIC (config/telegram/crew-issues.el)
;; A linked crew whose project tracks its issues with Beads has a topic
;; named Issues in its group, its icon 📝: two messages, never pinned, no
;; notification. In progress: each issue in progress, its id and title,
;; the agent holding it (its colour and name) and for how long. Next up:
;; the ready issues in the order the roles' loops take them (the highest
;; priority first), each with the role its labels go to, the first 10, how
;; many more said; then how many were closed today, how many are blocked.
;; Edited as the crew's app fetches its issues, as the Agents topic's
;; messages are: while you're away (or quiet), at most once in this many
;; seconds, nothing changed no edit, none while the bot's queue is long;
;; back at Emacs, each saying it's not updated since. Each issue a message
;; lists has a Show button (its id, as many a row as a phone shows uncut):
;; the issue in full (its description, design, acceptance criteria,
;; notes), a reply to that message; /show ID anywhere in the group, the
;; same. Made as the group is linked, closed with the crew, reopened when
;; it's back; the same messages after Emacs restarts (kept with the link).
(defvar +my/telegram-crew-issues t
  "Non-nil: a linked crew with Beads has an Issues topic, the work in
progress and next up.")

(defvar +my/telegram-crew-issues-interval 30
  "Seconds between two edits of a message in the Issues topic, at least.")

;; THE PULSE TOPIC (config/telegram/crew-pulse.el)
;; A linked crew has a topic named Pulse in its group, its icon 📈: the
;; crew's pulse as its app's pulse shows it (agent-workspace's: its bar,
;; its pane), laid out for a phone in three messages, never pinned, no
;; notification. Now: the issues closed today and over 7 days, the busiest
;; day, claimed → closed and filed → closed; the agents working, napping
;; and with a hand raised; the worst bottleneck; each agent stalled; the
;; hands waiting on you. Flow by role: a line per role. Cost: today's
;; tokens and cost, by role, the issues that cost the most over 7 days, the
;; cost and the issues closed a day over 14 days as bars, the work sent
;; back. Its figures the pulse's own, those it has only for its pane (the
;; crew's log's, bd's histories) got in the background, its pane never
;; opened too. Edited as the crew changes, as the Issues topic's messages
;; are: while you're away (or quiet), at most once in this many seconds,
;; nothing changed no edit, none while the bot's queue is long; back at
;; Emacs, each saying it's not updated since. /pulse anywhere in the group
;; sends it now, new messages (in your chat with the bot, each linked
;; crew's). Made as the group is linked, closed with the crew, reopened
;; when it's back; the same messages after Emacs restarts (kept with the
;; link).
(defvar +my/telegram-crew-pulse t
  "Non-nil: a linked crew's group has a Pulse topic, the crew's pulse.")

(defvar +my/telegram-crew-pulse-interval 30
  "Seconds between two edits of a message in the Pulse topic, at least.")

;; AN AGENT AT WORK (config/telegram/crew-live.el)
;; A turn that answers you there (above) gets a live message in its
;; agent's topic as it starts, no notification: a reply to your message
;; when you started it, right under it. Edited in place as the agent works:
;; its state and for how long, the tool it runs, its file and line; at most
;; once in this many seconds, nothing changed no edit. Its Stop button
;; stops the turn, as /stop does. The turn ends: it's deleted, the answer
;; sent as a new message (a reply to yours: your phone notifies, as it
;; never does for an edit).
(defvar +my/telegram-crew-live t
  "Non-nil: a turn answering you in Telegram has a live message there.")

(defvar +my/telegram-crew-live-interval 10
  "Seconds between two edits of an agent's live message, at least: 6 a
minute, well within Telegram's 20 a minute in a group.")

;; YOUR VOICE NOTES THERE (config/telegram/voice.el)
;; A voice note from you in a crew's group is transcribed on this machine,
;; by voice input (config/voice.el: the same model, language and words as
;; SPC i v), then heard back, "Heard: ...", with what to do: Send (to the
;; topic's agent), an agent each in General, a raised hand's option it
;; names. Nothing goes before you press. nil: done at once.
(defvar +my/telegram-voice-confirm t
  "Non-nil: a voice note's text is heard back first, sent once you press.")

(defvar +my/telegram-voice-max-seconds 300
  "The longest voice note transcribed, in seconds: longer ones refused.")

;; Transcribed by voice input (config/voice/engine.el), which says what it
;; lacks (whisper.cpp, its model: scripts/whisper.sh).
(setq +my/telegram-voice-transcribe-function #'+my/voice-transcribe-file
      +my/telegram-voice-missing-function #'+my/voice-missing)

;; THE BOT'S COMMANDS (config/telegram/commands.el), from your phone, in its
;; chat's menu: /status (what waits for you, sent again with its buttons;
;; what your crews' agents are doing, a linked crew's board; your
;; presence), /pulse (each linked crew's pulse), /away [note], /quiet
;; [08:00 or 2h], /here, /help. A linked group's menu (its own: Telegram
;; has none per topic): /status, /sleep, /wake, /loop, /reset, /stop, /show
;; (an issue in full), /pulse (the crew's pulse); the groups not linked:
;; /link (/link and /unlink still work typed).

;; FOR YOUR AGENTS (config/telegram/agent.el)
;; cmd/telegram, from a crew agent's shell, its crew linked to a group:
;; send a message (a file or a photo with it: of its project or the temp
;; folder) to its topic, ask a question there and wait for your answer
;; (while you're away: at Emacs, asked the usual way instead), your
;; presence. Nothing while quiet; at most `+my/telegram-agent-rate'
;; messages a minute. A crew's agent is told about it, and how to answer a
;; message from Telegram (it starts with [Telegram]): short, for a phone.
(defvar +my/telegram-agent-rate 5
  "Messages cmd/telegram sends at most in a minute.")

;; cmd/telegram is this config's (cmd/telegram), the path its agents are
;; told.
(setq +my/telegram-agent-command (expand-file-name "cmd/telegram" doom-user-dir))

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
(load! "telegram/bot-http")
(load! "telegram/bot")
(load! "telegram/crews")
(load! "telegram/crew-questions")
(load! "telegram/groups")
(load! "telegram/crew-link")
(load! "telegram/crew-topics")
(load! "telegram/crew-talk")
(load! "telegram/voice")
(load! "telegram/crew-board")
(load! "telegram/crew-cards")
(load! "telegram/crew-live")
(load! "telegram/crew-listing")
(load! "telegram/crew-agents")
(load! "telegram/crew-monitors")
(load! "telegram/crew-room")
(load! "telegram/crew-requests")
(load! "telegram/crew-issues")
(load! "telegram/crew-pulse")
(load! "telegram/crew-commands")
(load! "telegram/crew-threads")
(load! "telegram/commands")
(load! "telegram/agent")
