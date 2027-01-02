;;; $DOOMDIR/config/emacs.el -*- lexical-binding: t; -*-
;; Emacs itself: what differs between macOS and Linux, the frame, its
;; windows and menu bar, child frames, Emacs in a terminal, fonts, garbage
;; collection, profiling, Emacs's libraries loaded when first used, secrets
;; in the keyring, and this config's functions compiled. Loaded from config.el,
;; first: the other files use what differs between macOS and Linux, the
;; libraries' autoloads, child frames and the focus of new windows. Its code
;; is in config/emacs/.

;; ====== VARIABLES ======

;; MACOS AND LINUX
;; What differs between them (config/emacs/os.el: `+my/macos-p', the +my/os-
;; functions): the keys, and the other apps and programs files go to (another
;; app, the file manager, the printer, the clipboard's images, image editing),
;; desktop notifications, macOS's input-source bubble.

;; KEYS
;; On macOS this config's keys use Cmd (Super, `s-'), as macOS's apps do.
;; Linux's desktops keep most Super keys for themselves (and a terminal can't
;; send Super at all), so on Linux each Cmd key also has a Ctrl key, as Linux's
;; apps have them (docs/keybindings.md lists both):
;; - Ctrl where Vim and Emacs leave it free: Ctrl+1..9 (tabs), Ctrl+= / Ctrl+-
;;   / Ctrl+0 (zoom), Ctrl+P (print), Ctrl+S (a drawing, a merge);
;; - Ctrl+Shift where Ctrl is Vim's (Ctrl+B, Ctrl+W, Ctrl+C, Ctrl+V...), as
;;   Linux's terminals copy with Ctrl+Shift+C;
;; - Alt+← / Alt+→ back / forward, as browsers.
;; The Cmd keys stay bound too (Super, where the desktop lets it through).
;; macOS gets none of the Linux keys: its keys are as they were.

;; OTHER APPS (see `+my/os-open', `+my/os-reveal', `+my/os-print')
;; macOS: Preview and Finder (open), Preview's print dialog (osascript).
;; Linux: the file's default app and the file manager (xdg-open, D-Bus), the
;; default printer (lp, after asking).
;; A file on another machine (TRAMP) none of them can open: said. One that
;; fails says why once it ends.

;; THE CLIPBOARD'S IMAGES (`+my/os-copy-image')
;; macOS: osascript. Linux: wl-copy (Wayland) or xclip (X11).

;; IMAGE EDITING (`+my/os-image-transform', `+my/os-image-to-png')
;; macOS: sips. Linux: ImageMagick (magick, or convert: ImageMagick 6).

;; DESKTOP NOTIFICATIONS (`+my/os-notify', config/notify.el's)
;; macOS: Notification Center, posted by Emacs itself (AppleScript's display
;; notification, `do-applescript'; osascript's without it, or without a GUI
;; display: Emacs in a terminal, posted as Script Editor's then); macOS asks
;; once whether Emacs may notify (System Settings > Notifications > Emacs). A
;; click brings Emacs forward.
;; Linux: the desktop's notifications, through D-Bus (`notifications-notify':
;; a click runs the caller's function), else notify-send.

;; MACOS'S INPUT-SOURCE BUBBLE (`+my/os-input-source-bubble-h')
;; Since macOS 14 a bubble with the input source's icon (ABC's "A") comes up by
;; the text cursor now and then (entering insert state...). Off in Emacs only:
;; macOS's preference for it (TSMLanguageIndicatorEnabled) set in Emacs's own
;; (org.gnu.Emacs), as a GUI Emacs starts. macOS reads it once a run, as Emacs
;; starts: a change counts from the next start.
(defvar +my/macos-input-source-bubble nil
  "Non-nil: macOS's input-source bubble by Emacs's cursor, as in other apps.")

;; FRAMES AND WINDOWS (config/emacs/window.el)
;; The frame is maximized at startup. A window quit (q) gets back the size it
;; had before, only on the side it had it: a pane in a column then, beside the
;; sidebar now, keeps its width (the sidebar took it all).

;; NEW WINDOWS GET FOCUS
;; Splits (SPC w s / SPC w v): Doom always splits below/right; these only decide
;; which window gets the cursor. SPC w S / SPC w V now split and stay.
(setq evil-split-window-below t
      evil-vsplit-window-right t)

;; Anything else a command shows in a newly created window (diffs, file
;; previews, other-window commands...) is selected too, once the command is
;; done: not while it runs, as a command may go on working in its own window
;; (M-x checkdoc, its status shown, recentred its file in the status's window
;; and failed); another window it selects itself stays so. Not affected: side
;; windows (Doom popups follow their own :select rules; treemacs, which-key and
;; transient menus live there), child frames, windows opened from timers or
;; process output (no command running), windows a command typed in the
;; minibuffer shows (TAB's *Completions*: the focus stays with what you're
;; typing), and code that binds `+my/focus-new-windows' to nil. A preview
;; attached to its file's pane (below) is split from its window, not shown by
;; `display-buffer': the cursor stays in the file.
(defvar +my/focus-new-windows t
  "When non-nil, select windows that `display-buffer' creates for a command.")

;; ATTACHED TO A PANE (config/emacs/attached.el)
;; A preview (the Markdown and Mermaid ones) is part of its file's pane: on
;; its right when the pane is wide enough for both, else below it. It follows
;; the file: another tab in the pane hides it, the file's tab back shows it
;; again; the pane resized, it goes beside or below again; it closes with the
;; file's window. A window manager (config/tiling.el) doesn't take it for a
;; pane.

;; CHILD FRAMES (config/emacs/childframe.el)
;; Frames laid over a window, without borders, never focused: the notices
;; (config/banner.el), the error stripe (config/stripe.el), WebKit's cover while
;; a page loads (config/webkit.el) make theirs with it.

;; THE MENU BAR (config/emacs/menu-bar.el)
;; macOS shows Emacs's menu bar as the system's, and each mode on adds its
;; menu there. These are left out, each by its key in the menu bar (the KEY of
;; [menu-bar KEY] in its mode's keymap): Perspectives (persp-mode, Doom's
;; workspaces), Projectile, YASnippet, Outline (outline-minor-mode), and
;; comint's Complete (shell and agent buffers: their In/Out and Signals stay).
;; Only the menus: the modes and their keys are as they were.
(defvar +my/menu-bar-hidden '(perspectives projectile yasnippet outline completion)
  "Menus left out of the menu bar: the KEY of each one's [menu-bar KEY].
Set before this config loads (config.el).")

;; EMACS IN A TERMINAL (config/emacs/terminal.el)
;; emacs -nw, emacsclient -t: the terminal's background is the theme's while
;; Emacs runs, its own while Emacs is suspended (C-x C-z) or gone; no menu bar;
;; hover help in the echo area, never in a tooltip.

;; GARBAGE COLLECTION (config/emacs/gc.el)
;; A collection walks the whole live heap, and the garbage adds to it: ~65 ms
;; with 64 MB of garbage, ~90 with 256, ~130 with 512 (a heap like this one's),
;; a quarter more on a busy machine. So they run at pauses, before much piled
;; up: Emacs left alone a moment after a command, and every few seconds from
;; then on (`+my/gc-idle-check'), collects if there's this much garbage. Work
;; goes on with nobody typing (agents' answers, a language server's replies),
;; and its garbage goes at the next check. Less than this isn't worth a
;; collection: it costs nearly as much.
(defvar +my/gc-idle-garbage (* 64 1024 1024)
  "Bytes allocated since the last collection before gcmh collects when idle
\(0: every time).")

(defvar +my/gc-idle-check 5
  "Seconds between two looks for garbage enough, while no command runs.")

;; Between pauses, a collection comes wherever this much garbage was made
;; (mid-scroll, mid-typing). Well above the gate above, so the pauses take
;; most: at Doom's 64 MB, the gate's own, a collection always came first and
;; the idle one never ran. The same limit while idle (gcmh's low one): lower
;; than the gate, collections would come mid-redraw again, before any check
;; found enough. And the same while a language server runs: Doom's LSP module
;; doubles it then, for collections half as many but longer.
(defvar +my/gc-limit (* 256 1024 1024)
  "Bytes allocated since the last collection before Emacs collects wherever
it is.")

(setq gcmh-low-cons-threshold +my/gc-limit)
;; Set once gcmh loads, after Doom's own.
(after! gcmh
  (setq gcmh-high-cons-threshold +my/gc-limit))

;; PROFILING (config/emacs/profiling/)
;; SPC h T (Doom's profiler toggle, taken over) starts Emacs's CPU and memory
;; profilers; do what's slow, then SPC h T again stops them and writes what
;; they recorded, as text, into a new folder under `+my/profiling-directory':
;; a summary (the functions that took the most time and memory), the call
;; trees, and the raw profiles (M-x profiler-find-profile). The message says
;; where, and that an agent should read the skill first
;; (skills/emacs-profiling/SKILL.md, which explains the files); the
;; same text is copied, to paste to one.
(defvar +my/profiling-directory (expand-file-name "profiles/" doom-cache-dir)
  "Where profiles are written, a folder each.")

(defvar +my/profiling-mode 'cpu+mem
  "What `+my/profiling-start' profiles: `cpu', `mem' or `cpu+mem'.")

;; Calls kept per sample (Emacs keeps 16): deeper stacks reach the command or
;; timer the work started from. Set here, before the profiler first runs: its
;; next log is made, at the depth of the moment, as it hands over the last one.
(setq profiler-max-stack-depth 32)

(defvar +my/profiling-min-percent 0.5
  "The call trees leave out branches under this share of the total.")

(defvar +my/profiling-top 30
  "Functions the summary lists, by time and by memory.")

;; FONTS (config/emacs/fonts.el)
;; Emacs gives the main font (`doom-font', config.el) the Latin script only:
;; another language's letters went to the first font claiming them, though
;; the main font has them (Greek: Apple Symbols on macOS, smaller, not
;; monospaced). Now each language whose letters it has (its script's in
;; `script-representative-chars', looked at once Doom has set the fonts) is
;; drawn in it first: JetBrains Mono's Greek and Cyrillic. A language it
;; lacks falls back as before. Symbols, maths, emoji and braille stay as
;; Doom sets them (`doom-symbol-font', `doom-emoji-font').
(defvar +my/fonts-not-languages '(symbol mathematical emoji braille musical-symbol)
  "Scripts that aren't a language's: the main font never put first for them.")

;; NO FONT A PIXEL HIGH
;; Emacs makes each window's glyph matrices (the grid of glyphs a window is
;; drawn from) as big as the smallest font it has opened could need: a glyph
;; for each pixel of that font's space, a row for each pixel of its height;
;; and keeps them so, and that font as the smallest, until Emacs quits. Thin
;; rules are drawn with faces 0.1 high (Emacs's `separator-line', in every
;; *Help* buffer; lsp-ui's documentation pop-ups; whitespace's page breaks;
;; evil-mc's bar cursors, 0.1 pt): a font a pixel high, after which every
;; window took a glyph per pixel, ~250 MB for one the size of the screen
;; (361 MB in six windows after two days). Heights under
;; `+my/fonts-min-height' are raised to it, a 4-pixel font at the smallest
;; (~30 MB): the faces' as they're set, and the thin rules lsp-ui and embark
;; draw with a height of their own as they're made. Such a rule is a few
;; pixels thicker. A font opened before (a Doom session reloaded) stays the
;; smallest until Emacs restarts.
(defvar +my/fonts-min-height 0.3
  "The smallest height a face gets, as a share of the default face's
\(nil: any).")

;; LIBRARIES (config/emacs/libraries.el)
;; Emacs's own libraries this config uses (svg, url, map, json...) load when
;; first used, not as Emacs starts: each costs ~8 ms to load here, however
;; small (a native-compiled .eln opened), and config.el loaded 33 of them,
;; a quarter of a second. Their functions are autoloaded.

;; KEYRING (config/emacs/keyring.el)
;; Secrets this config keeps for you (Slack's token, a database's password)
;; go in the system's keyring, never in a file: macOS's Keychain, Linux's
;; Secret Service (GNOME Keyring, KWallet). `+my/keyring-save',
;; `+my/keyring-get', `+my/keyring-delete', by :host, :user and :port
;; (optional), as auth-source looks them up: the packages reading it (forge,
;; gptel, TRAMP) find them, on Linux too (the Secret Service put in
;; `auth-sources', as Doom does the Keychain on macOS). Getting one never
;; looks in ~/.authinfo or ~/.netrc (plain text). `+my/keyring-read-secret'
;; asks you for one: what you paste there leaves no copy (the kill ring, its
;; saved history, the clipboard).
(defvar +my/keyring-collection "default"
  "Linux: the Secret Service collection secrets go in, by its alias: the
default one (GNOME Keyring's login keyring, KWallet's default wallet).")

;; RESTARTED, WHAT WAS OPEN BROUGHT BACK (config/emacs/restart.el)
;; scripts/restart.sh restarts Emacs, its frames, workspaces, windows, tabs,
;; files and crews back after (docs/restart.md). Never while a buffer would be
;; lost (a file not saved): it says which. Its part stands alone: the script
;; loads it into an Emacs started before it came.

;; RELOADED, A CHANGE LOADED WITHOUT A RESTART (config/emacs/reload.el)
;; scripts/config-reload.sh loads what a change (a merge) did to config.el
;; and config/ into your running Emacs, in the order Doom loads them, each
;; file's error said; loaded twice, a file leaves Emacs as loading it once
;; (docs/config-reload.md). What only a restart brings it says. Its part
;; stands alone: the script loads it again first, as it is now.
;; config/emacs/structs.el, before: a struct whose slots changed while Emacs
;; holds records of it can't be loaded, only restarted into; scripts/
;; lib-reload.sh asks it too, for the agent libraries.
;; config/emacs/package-reload.el: the packages doom sync updated loaded
;; again, for scripts/sync.sh (scripts/packages-reload.sh's Emacs side).

;; FEATURES TURNED OFF (config/emacs/features.el)
;; A feature named in `+my/features-off' (.local/init.el) isn't loaded:
;; config.el loads those that can be off with `+my/feature!', the others'
;; code asks `+my/feature-p' before using one. A name that can't be off, or
;; that's no feature, warned of (docs/local.md).

;; COMPILE (config/emacs/compile.el)
;; Doom loads config.el and config/*.el as source, so their functions ran
;; interpreted, several times slower than compiled: e.g. the stripe's redraw on
;; each frame of a scroll took 1.5 ms instead of 0.2. Once Emacs has been idle
;; for a moment they're byte-compiled in place, a few milliseconds each,
;; stopping at the first key press (no files written, so nothing gets stale).
;; Again after anything loads: functions in `after!' blocks are defined when
;; their package loads. The first pass waits for Emacs to be idle, so it sees
;; every file config.el loads, though this one loads first. Compiled before a
;; package loaded, some code would go wrong: config/emacs/compile.el says how
;; it's caught.
(defvar +my/compile-idle-delay 2
  "Seconds of idleness before this config's functions get compiled.")

;; LOAD LIST (config/emacs/load-list.el)
;; Emacs notes what a file being loaded defines in `current-load-list'. What's
;; defined with no file being loaded goes in its top-level value, which Emacs
;; never empties: each function of a file whose native version comes in after
;; it loaded (a library reloaded: hundreds), each new agent session's. Every
;; `require' then walks it all, even for a feature already loaded: 60,000
;; entries after two days, 1.5 ms each instead of 0.003. Nothing reads them
;; (`symbol-file' looks in `load-history'), so it's emptied once a batch of
;; native compilation is done, and when Emacs has been idle a moment.
(defvar +my/load-list-idle-delay 5
  "Seconds of idleness before the top-level `current-load-list' is emptied.")

;; ====== KEY BINDINGS ======

;; SPC h T: Doom's `doom/toggle-profiler' opened the report instead.
(map! [remap doom/toggle-profiler] #'+my/profiling-toggle)

;; ====== CODE ======

;; Emacs's libraries autoloaded, and what differs between macOS and Linux,
;; first: the other files use them.
(load! "emacs/libraries")
(load! "emacs/os")
(load! "emacs/window")
(load! "emacs/attached")
(load! "emacs/childframe")
(load! "emacs/terminal")
(load! "emacs/menu-bar")
(load! "emacs/fonts")
(load! "emacs/profiling")
(load! "emacs/keyring")
(load! "emacs/compile")
(load! "emacs/load-list")
(load! "emacs/gc")
(load! "emacs/deleted")
(load! "emacs/restart")
(load! "emacs/reload")
(load! "emacs/structs")
(load! "emacs/package-reload")
(load! "emacs/features")
(when +my/neomacs-p
  (load! "emacs/neomacs"))
