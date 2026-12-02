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

;; ====== CODE ======

(load! "telegram/doctor")
(load! "telegram/login")
