;;; $DOOMDIR/config/git/remoto.el -*- lexical-binding: t; -*-
;; El Remoto with this config (see REPOSITORIES WITHOUT CLONING in
;; config/git.el): signing in to GitHub with the gh command line tool's
;; token, and Dired (dirvish) on its paths. Loaded from config/git.el.

(defvar remoto-github-auth)

(defun +my/remoto-gh-token ()
  "The gh command line tool's GitHub token, or nil: gh missing, or logged
out."
  (when (executable-find "gh")
    (with-temp-buffer
      ;; From the home folder: the current one can be a remote path (remoto's).
      (let ((default-directory (expand-file-name "~/")))
        (when (eql 0 (ignore-errors
                       (call-process "gh" nil '(t nil) nil
                                     "auth" "token" "--hostname" "github.com")))
          (let ((token (string-trim (buffer-string))))
            (unless (string-empty-p token) token)))))))

(defun +my/remoto-use-gh-token-h ()
  "Have remoto sign in to GitHub with gh's token: unless
`+my/remoto-gh-token' is nil, or remoto was given a token or told to send
none (`remoto-github-auth'). Without gh's, remoto looks its own up."
  (when (and +my/remoto-gh-token (null remoto-github-auth))
    (when-let* ((token (+my/remoto-gh-token)))
      (setq remoto-github-auth token))))

;; Once remoto loads: at the first /gh: path, before its first request.
(after! remoto
  (+my/remoto-use-gh-token-h))

;; ====== DIRED ======

(defun +my/remoto-path-p (file)
  "Non-nil if FILE is one of remoto's paths (/gh:, /cb:, /gist:...)."
  (memq (find-file-name-handler file 'file-exists-p)
        '(remoto-file-name-handler remoto-autoload-file-name-handler)))

(defun +my/remoto-dirvish-noselect-a (orig fn dir flags remote dps)
  "Dired on one of remoto's paths, without TRAMP. dirvish takes every remote
directory for TRAMP's (ORIG, `dirvish-tramp-noselect') and fails on
remoto's (\"Not a Tramp file name\"): FN, `dired-noselect', lists it
instead, dirvish dressing it as any other. No preview: each would be a
request to the forge. DIR, FLAGS, REMOTE and DPS as ORIG's."
  (if (+my/remoto-path-p (if (consp dir) (car dir) dir))
      (let ((dired-buffers nil))        ; as ORIG: no reuse from `dired'
        (funcall fn dir flags))
    (funcall orig fn dir flags remote dps)))

(after! dirvish-tramp
  (advice-add 'dirvish-tramp-noselect :around #'+my/remoto-dirvish-noselect-a))
