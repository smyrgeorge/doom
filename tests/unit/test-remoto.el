;;; tests/unit/test-remoto.el -*- lexical-binding: t; -*-
;; config/git/remoto.el, El Remoto with this config: it signs in to GitHub
;; with the gh command line tool's token (a fake gh here: the user's is never
;; read), unless it was given one or told to send none; no Flycheck in its
;; buffers; its directories open in Dired through dirvish, which took them
;; for TRAMP's. No network: remoto's handler is replaced by one listing a
;; fixed directory.

;; ====== LOADING ======

(defvar +test-remoto--bin (make-temp-file "remoto-gh-" t)
  "A folder holding the fake gh, first on `exec-path' while remoto loads.")

(defun +test-remoto--fake-gh (dir script)
  "A fake gh in DIR: an sh SCRIPT (its arguments in $@)."
  (let ((file (expand-file-name "gh" dir)))
    (with-temp-file file
      (insert "#!/bin/sh\n" script "\n"))
    (set-file-modes file #o755)
    file))

(+test-remoto--fake-gh +test-remoto--bin
                       "echo \"$@\" > \"$(dirname \"$0\")/args\"; echo gho_loaded")

(+test-load "config/git")

;; As Doom does at startup: its autoloads register its paths' handler.
(load "remoto-autoloads" nil t)
(require 'dirvish)                      ; `dirvish-prop', a macro, below
(let ((exec-path (cons +test-remoto--bin exec-path)))
  (require 'remoto))

;; ====== HELPERS ======

(defmacro +test-remoto--with-gh (script &rest body)
  "BODY with a fake gh running SCRIPT first on `exec-path' (nil: no gh at
all), from a temp folder."
  (declare (indent 1))
  `(let* ((dir (make-temp-file "remoto-gh-" t))
          (exec-path (if ,script
                         (progn (+test-remoto--fake-gh dir ,script) (list dir))
                       (list dir))))
     (unwind-protect (progn ,@body)
       (delete-directory dir t))))

(defun +test-remoto--handler (operation &rest args)
  "remoto's handler, offline: /github:me/repo@main:/ holds README and src/."
  (pcase operation
    ('file-remote-p "/github:")
    ((or 'file-exists-p 'file-readable-p) t)
    ((or 'file-directory-p 'file-accessible-directory-p)
     (string-suffix-p "/" (file-name-as-directory (car args))))
    ('insert-directory
     (insert "  -rw-r--r--  1 github github  12 Jan  1  2000 README\n"
             "  drwxr-xr-x  1 github github   0 Jan  1  2000 src\n"))
    ('file-attributes nil)
    ;; A program started there runs in the home folder, as remoto's.
    ('unhandled-file-name-directory nil)
    ('directory-files '("." ".." "README" "src"))
    (_ (let ((inhibit-file-name-handlers
              (cons 'remoto-file-name-handler
                    (and (eq inhibit-file-name-operation operation)
                         inhibit-file-name-handlers)))
             (inhibit-file-name-operation operation))
         (apply operation args)))))

;; ====== THE TOKEN ======

(ert-deftest remoto/signs-in-with-gh-once-loaded ()
  "Loading remoto (the first /gh: path) reads gh's token for GitHub: gh
auth token, for github.com."
  (should (equal remoto-github-auth "gho_loaded"))
  (should (equal (string-trim (with-temp-buffer
                                (insert-file-contents (expand-file-name "args" +test-remoto--bin))
                                (buffer-string)))
                 "auth token --hostname github.com")))

(ert-deftest remoto/gh-token ()
  "gh's token, trimmed; nil when gh fails (logged out), prints nothing, or
isn't installed."
  (+test-remoto--with-gh "echo '  gho_abc  '"
    (should (equal (+my/remoto-gh-token) "gho_abc")))
  (+test-remoto--with-gh "echo 'not logged in' >&2; exit 1"
    (should-not (+my/remoto-gh-token)))
  (+test-remoto--with-gh "exit 0"
    (should-not (+my/remoto-gh-token)))
  (+test-remoto--with-gh nil
    (should-not (+my/remoto-gh-token))))

(ert-deftest remoto/gh-token-from-a-remote-buffer ()
  "Read from a buffer whose folder isn't local (a remoto Dired's): gh runs
from the home folder."
  (+test-remoto--with-gh "echo gho_here"
    (let ((default-directory "/nowhere/that/exists/"))
      (should (equal (+my/remoto-gh-token) "gho_here")))))

(ert-deftest remoto/gh-token-not-over-another ()
  "gh's token only where remoto has none: a token of its own, or `none',
stays; `+my/remoto-gh-token' nil, or no gh, leaves remoto to look its own
up."
  (+test-remoto--with-gh "echo gho_new"
    (let ((remoto-github-auth nil))
      (+my/remoto-use-gh-token-h)
      (should (equal remoto-github-auth "gho_new")))
    (let ((remoto-github-auth "mine"))
      (+my/remoto-use-gh-token-h)
      (should (equal remoto-github-auth "mine")))
    (let ((remoto-github-auth 'none))
      (+my/remoto-use-gh-token-h)
      (should (eq remoto-github-auth 'none)))
    (let ((remoto-github-auth nil)
          (+my/remoto-gh-token nil))
      (+my/remoto-use-gh-token-h)
      (should-not remoto-github-auth)))
  (+test-remoto--with-gh nil
    (let ((remoto-github-auth nil))
      (+my/remoto-use-gh-token-h)
      (should-not remoto-github-auth))))

;; ====== NOTHING CHECKS IT ======

(ert-deftest remoto/no-checkers ()
  "No language server and no Flycheck in remoto's buffers."
  (should (equal remoto-inhibited-functions '(lsp eglot-ensure flycheck-mode))))

;; ====== DIRED ======

(ert-deftest remoto/its-paths ()
  "remoto's paths, short or long, are told from local and TRAMP ones."
  (should (+my/remoto-path-p "/gh:agzam/remoto.el/"))
  (should (+my/remoto-path-p "/github:agzam/remoto.el@main:/src/"))
  (should (+my/remoto-path-p "/cb:forgejo/forgejo/"))
  (should (+my/remoto-path-p "/gist:agzam/"))
  (should-not (+my/remoto-path-p "/tmp/"))
  (should-not (+my/remoto-path-p "/ssh:host:/tmp/")))

(ert-deftest remoto/dirvish-noselect ()
  "dirvish's TRAMP listing is skipped for remoto's paths (Dired's own
lists them, no buffer reused), kept for others."
  (let* (calls
         (orig (lambda (&rest args) (push (cons 'tramp args) calls) 'tramp-buffer))
         (fn (lambda (dir flags) (push (list 'dired dir flags dired-buffers) calls) 'dired-buffer))
         (dired-buffers '(("/old/" . old))))
    (should (eq (+my/remoto-dirvish-noselect-a orig fn "/gh:me/repo/" "-l" "/github:" nil)
                'dired-buffer))
    (should (equal (pop calls) '(dired "/gh:me/repo/" "-l" nil)))
    (should (eq (+my/remoto-dirvish-noselect-a orig fn '("/gh:me/repo/" "README") "-l" "/github:" nil)
                'dired-buffer))
    (should (eq (car (pop calls)) 'dired))
    (should (eq (+my/remoto-dirvish-noselect-a orig fn "/ssh:host:/tmp/" "-l" "/ssh:host:" '(dp))
                'tramp-buffer))
    (should (equal (pop calls) (list 'tramp fn "/ssh:host:/tmp/" "-l" "/ssh:host:" '(dp))))))

(ert-deftest remoto/dired-through-dirvish ()
  "Dired on a remoto path with dirvish on: listed, dirvish's (no \"Not a
Tramp file name\"), remote, no preview."
  (should (progn (require 'dirvish-tramp)
                 (advice-member-p #'+my/remoto-dirvish-noselect-a 'dirvish-tramp-noselect)))
  ;; On, as after the first /gh: path: its handler in `file-name-handler-alist'.
  (global-remoto-mode 1)
  (cl-letf (((symbol-function 'remoto-file-name-handler) #'+test-remoto--handler))
    (let ((dirvish-override-dired-mode dirvish-override-dired-mode))
      (dirvish-override-dired-mode 1)
      (unwind-protect
          (let ((buffer (dired-noselect "/github:me/repo@main:/")))
            (unwind-protect
                (with-current-buffer buffer
                  (should (derived-mode-p 'dired-mode))
                  (should (dirvish-prop :dv))
                  (should (dirvish-prop :remote))
                  (should-not (dirvish-prop :preview-dps))
                  (should (string-search "README" (buffer-string)))
                  (should (string-search "src" (buffer-string))))
              (kill-buffer buffer)))
        (dirvish-override-dired-mode -1)))))

;;; test-remoto.el ends here
