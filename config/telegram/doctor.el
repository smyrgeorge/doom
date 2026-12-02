;;; $DOOMDIR/config/telegram/doctor.el -*- lexical-binding: t; -*-
;; Is all telega needs here (config/telegram.el, ITS SERVER)? Loaded from
;; config/telegram.el. M-x +my/telegram-doctor: each thing, there or not, and
;; how to get it. And telega starting without its server says so, with the
;; way to install it, rather than offering to compile it against a TDLib that
;; isn't there.

(defvar telega-directory)
(defvar telega-server-libs-prefix)
(defvar telega-server-command)
(defvar telega-use-docker)

;; WHAT SCRIPTS/TELEGA.SH BUILT
(defun +my/telegram-pin ()
  "telega's pin in packages.el: its commit, or nil."
  (let ((file (expand-file-name "packages.el" doom-user-dir)))
    (when (file-readable-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (when (re-search-forward "^(package! telega :pin \"\\([0-9a-f]\\{40\\}\\)\")" nil t)
          (match-string 1))))))

(defun +my/telegram-built ()
  "What scripts/telega.sh built, from telega-directory's VERSION:
\(:tdlib VERSION :tdlib-commit COMMIT :telega COMMIT), or nil."
  (let ((file (expand-file-name "VERSION" telega-directory))
        built)
    (when (file-readable-p file)
      (with-temp-buffer
        (insert-file-contents file)
        (dolist (line (split-string (buffer-string) "\n" t))
          (pcase (split-string line)
            (`("tdlib" ,version . ,commit)
             (setq built (plist-put (plist-put built :tdlib version) :tdlib-commit (car commit))))
            (`("telega" ,commit) (setq built (plist-put built :telega commit))))))
      built)))

(defun +my/telegram--short (commit)
  "COMMIT's first 12 characters (as git shows it short), or \"?\"."
  (if (stringp commit) (substring commit 0 (min 12 (length commit))) "?"))

(defun +my/telegram--docker ()
  "The Docker program telega runs its server with, or nil: telega-use-docker,
set in config.el before telega loads (it's unbound until then)."
  (when-let* ((docker (bound-and-true-p telega-use-docker)))
    (if (stringp docker) docker "docker")))

(defun +my/telegram--library ()
  "TDLib's library in telega-server-libs-prefix, if it's there."
  (seq-find #'file-exists-p
            (mapcar (lambda (name) (expand-file-name name (expand-file-name "lib/" telega-server-libs-prefix)))
                    '("libtdjson.dylib" "libtdjson.so"))))

(defun +my/telegram--server ()
  "telega-server in telega-directory, if it's there (where telega looks first)."
  (let ((file (expand-file-name (or (bound-and-true-p telega-server-command) "telega-server")
                                 telega-directory)))
    (and (file-executable-p file) file)))

(defun +my/telegram--server-version (server)
  "SERVER's version, as its -h says (\"Version 1.2.2, with zlib\"), or nil."
  (with-temp-buffer
    (ignore-errors (call-process server nil t nil "-h"))
    (goto-char (point-min))
    (and (re-search-forward "^Version \\([0-9.]+\\)" nil t)
         (match-string 1))))

;; THE CHECKS
(defun +my/telegram-doctor-checks ()
  "What telega needs, each (STATE WHAT DETAIL): STATE ok, missing (telega
won't start without it), or optional (missing, something won't work);
DETAIL what's there, or how to get it."
  (let ((pin (+my/telegram-pin))
        (built (+my/telegram-built))
        checks)
    (push (if (locate-library "telega")
              (list 'ok "telega.el" (format "pinned at %s" (+my/telegram--short pin)))
            (list 'missing "telega.el" "not installed: doom sync"))
          checks)
    (if-let* ((docker (+my/telegram--docker)))
        (push (if (executable-find docker)
                    (list 'ok "Docker" (format "telega-server in Docker (telega-use-docker): %s" docker))
                  (list 'missing "Docker" (format "%s not found: install Docker, or (setq telega-use-docker nil) and run scripts/telega.sh" docker)))
              checks)
      (push (if-let* ((library (+my/telegram--library)))
                (list 'ok "TDLib" (format "%s prebuilt, %s" (or (plist-get built :tdlib) "?")
                                          (abbreviate-file-name library)))
              (list 'missing "TDLib" "not installed: scripts/telega.sh"))
            checks)
      (push (if-let* ((server (+my/telegram--server)))
                (if (and pin (not (equal (plist-get built :telega) pin)))
                    (list 'missing "telega-server"
                          (format "built for telega %s, pinned at %s: scripts/telega.sh"
                                  (+my/telegram--short (plist-get built :telega)) (+my/telegram--short pin)))
                  (list 'ok "telega-server" (format "%s, against TDLib %s"
                                                    (or (+my/telegram--server-version server) "?")
                                                    (or (plist-get built :tdlib) "?"))))
              (list 'missing "telega-server" "not built: scripts/telega.sh"))
            checks))
    (push (if (executable-find "ffmpeg")
              (list 'ok "ffmpeg" "voice and video notes: played and recorded")
            (list 'optional "ffmpeg" "no voice or video notes: scripts/tools.sh installs it"))
          checks)
    (push (if (executable-find "qrencode")
              (list 'ok "qrencode" "logging in by QR code")
            (list 'optional "qrencode" "no QR code at login (your phone number instead): scripts/tools.sh installs it"))
          checks)
    (push (if (executable-find "dwebp")
              (list 'ok "dwebp" "stickers")
            (list 'optional "dwebp" "no stickers: scripts/tools.sh installs it (webp)"))
          checks)
    (nreverse checks)))

(defun +my/telegram-ready-p ()
  "Non-nil if nothing telega needs to start is missing."
  (not (assq 'missing (+my/telegram-doctor-checks))))

(defun +my/telegram-doctor ()
  "Show what telega needs here: there or not, and how to get it."
  (interactive)
  (let ((checks (+my/telegram-doctor-checks)))
    (with-current-buffer (get-buffer-create "*Telegram doctor*")
      (let ((inhibit-read-only t))
        (erase-buffer)
        (insert (propertize "Telegram: what telega needs\n\n" 'face 'bold))
        (pcase-dolist (`(,state ,what ,detail) checks)
          (insert (pcase state
                    ('ok (propertize "✔" 'face 'success))
                    ('missing (propertize "✖" 'face 'error))
                    (_ (propertize "⚠" 'face 'warning)))
                  " " (propertize (format "%-14s" what) 'face 'bold) " " detail "\n"))
        (insert "\n" (if (assq 'missing checks)
                         "telega won't start until what's marked ✖ is there (docs/telegram.md)."
                       "Ready: M-x telega.")
                "\n"))
      (special-mode)
      (goto-char (point-min))
      (pop-to-buffer (current-buffer)))))

;; TELEGA WITHOUT ITS SERVER
;; telega missing telega-server asks to build it, against TDLib's headers in
;; telega-server-libs-prefix: before scripts/telega.sh ran, there's none, and
;; it failed saying TDLib isn't installed. Said instead: what to run.
(defadvice! +my/telegram--server-there-a (&rest _)
  "telega starting with no telega-server (nor Docker): say how to get it."
  :before #'telega-server--ensure-build
  (unless (or (+my/telegram--docker) (+my/telegram--server))
    (user-error "Telegram's server isn't installed: run scripts/telega.sh (M-x +my/telegram-doctor)")))
