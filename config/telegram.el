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

;; ====== CODE ======

(load! "telegram/doctor")
