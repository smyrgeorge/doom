;;; tests/unit/test-agent-shell.el -*- lexical-binding: t; -*-
;; config/agent-shell.el: a coding agent in Emacs (agent-shell): no agent
;; chosen (config.el chooses), SPC o c starting yours in the window you're in,
;; what every session is told about Emacs (its system prompt, or before its
;; first message), image width.
;; No agent ever starts: agent-shell's starting points are mocked, and any
;; process started fails the test.

;; Doom's `use-package!' reads it (Doom's package manager defines it).
(defvar doom-disabled-packages nil)

;; Doom's yasnippet setup, before the config's as in Doom (its modules load
;; first): yasnippet on in every buffer as it loads (:editor snippets), its
;; completion added as it turns on or off (:completion corfu).
(with-eval-after-load 'yasnippet
  (yas-global-mode +1))
(defun +test-agent-shell--add-yasnippet-capf-h ()
  "Doom's `+corfu-add-yasnippet-capf-h'."
  (add-hook 'completion-at-point-functions #'yasnippet-capf 30 t))
(add-hook 'yas-minor-mode-hook #'+test-agent-shell--add-yasnippet-capf-h)

(+test-load "config/agent-shell")

;; As config.el left things, before anything loaded agent-shell.
(defconst +test-agent-shell--at-startup
  (list :loaded (featurep 'agent-shell)
        :agent-shell (symbol-function 'agent-shell)
        :preferred-bound (boundp 'agent-shell-preferred-agent-config))
  "What config/agent-shell.el left before agent-shell loaded.")

(require 'agent-shell)

;; What Claude is told of a project's issues (config/agent-shell/beads.el):
;; its own tests (test-agent-shell-beads.el), in projects of their own. Not
;; here: these run in this config's folder, which may track its issues.
(remove-hook '+my/agent-shell-context-functions #'+my/agent-shell-beads-context)

;; ====== HELPERS ======

(defconst +test-agent-shell--dark
  '((background-mode . dark) (bg . "#282c34") (fg . "#bbc2cf"))
  "doom-one's colours.")

(defconst +test-agent-shell--light
  '((background-mode . light) (bg . "#fafafa") (fg . "#383a42"))
  "doom-one-light's colours.")

(defmacro +test-agent-shell--with-colours (colours themes &rest body)
  "BODY with the frame's background mode and the default face's colours as in
COLOURS (an alist: background-mode, bg, fg) and THEMES enabled."
  (declare (indent 2))
  `(let* ((colours ,colours)
          (custom-enabled-themes ,themes)
          (frame-parameter-fn (symbol-function 'frame-parameter))
          (face-background-fn (symbol-function 'face-background))
          (face-foreground-fn (symbol-function 'face-foreground)))
     (cl-letf (((symbol-function 'frame-parameter)
                (lambda (frame parameter)
                  (if (eq parameter 'background-mode)
                      (alist-get 'background-mode colours)
                    (funcall frame-parameter-fn frame parameter))))
               ((symbol-function 'face-background)
                (lambda (face &rest args)
                  (if (eq face 'default)
                      (alist-get 'bg colours)
                    (apply face-background-fn face args))))
               ((symbol-function 'face-foreground)
                (lambda (face &rest args)
                  (if (eq face 'default)
                      (alist-get 'fg colours)
                    (apply face-foreground-fn face args)))))
       ,@body)))

(defun +test-agent-shell--no-process (&rest args)
  (error "A test tried to start a process: %S" args))

(defmacro +test-agent-shell--mocked (&rest body)
  "BODY with agent-shell's starting points mocked, from a buffer in a project
folder in the temp folder. `calls' collects (FUNCTION . ARGS) in order;
`existing' is the project's shell buffers (none: bind it in BODY);
`started' the buffer a start returns. Starting a process fails."
  (declare (indent 0))
  `(+test-with-reset
     (let* ((calls nil)
            (existing nil)
            (dir (file-name-as-directory (+test-tmp-file "agent-shell-project/")))
            (started (+test-buffer "Claude Agent @ new"))
            (agent-shell-prefer-viewport-interaction nil)
            (agent-shell-session-strategy 'prompt)
            ;; Your agent, as config.el chooses it.
            (agent-shell-preferred-agent-config 'claude-code)
            (agent-shell-cwd-function nil)
            (default-directory dir)
            (processes (process-list))
            ;; Mocking primitives below compiles no trampoline (that would
            ;; start an Emacs).
            (native-comp-enable-subr-trampolines nil))
       (ignore existing)
       (cl-letf (((symbol-function 'make-process) #'+test-agent-shell--no-process)
                 ((symbol-function 'start-process) #'+test-agent-shell--no-process)
                 ((symbol-function 'make-pipe-process) #'+test-agent-shell--no-process)
                 ((symbol-function 'make-network-process) #'+test-agent-shell--no-process)
                 ((symbol-function 'call-process) #'+test-agent-shell--no-process)
                 ((symbol-function 'agent-shell-cwd) (lambda () dir))
                 ((symbol-function 'agent-shell-project-buffers)
                  (lambda (&rest _) existing))
                 ((symbol-function 'agent-shell--start)
                  (lambda (&rest args) (push (cons 'start args) calls) started))
                 ((symbol-function 'agent-shell-select-config)
                  (lambda (&rest args) (push (cons 'picker args) calls)
                    (error "Asked which agent to use")))
                 ((symbol-function 'agent-shell--read-shell-buffer)
                  (lambda (&rest args) (push (cons 'read-shell args) calls)
                    (car existing)))
                 ((symbol-function 'agent-shell--context) (lambda (&rest _) nil))
                 ((symbol-function 'agent-shell--display-and-insert-context)
                  (lambda (buffer text) (push (list 'display buffer text) calls)))
                 ((symbol-function 'agent-shell--display-buffer)
                  (lambda (buffer) (push (list 'display buffer nil) calls)))
                 ((symbol-function 'agent-shell-toggle)
                  (lambda () (push (list 'toggle) calls))))
         (with-current-buffer (+test-buffer "code.el" "(foo)\n" #'emacs-lisp-mode)
           (setq default-directory dir)
           ,@body))
       (should (equal (process-list) processes)))))

(defun +test-agent-shell--press (key &optional prefix)
  "Run KEY (after SPC) as pressed, with PREFIX as \\[universal-argument]'s."
  (let ((current-prefix-arg prefix)
        (this-command (lookup-key doom-leader-map (kbd key))))
    (call-interactively this-command)))

(defun +test-agent-shell--calls (calls name)
  "CALLS (newest first) to NAME, oldest first."
  (reverse (seq-filter (lambda (call) (eq (car call) name)) calls)))

;; ====== KEYS ======

(ert-deftest agent-shell/keys ()
  "SPC o c: your agent, in the window you're in; SPC o C: another you use."
  (should (eq (lookup-key doom-leader-map (kbd "o c")) #'+my/agent-shell-here))
  (should (eq (lookup-key doom-leader-map (kbd "o C")) #'+my/agent-shell-more-here)))

(ert-deftest agent-shell/keys-described-for-which-key ()
  (let ((o (lookup-key doom-leader-map (kbd "o"))))
    (should (equal (alist-get ?c (cdr o)) '("Agent (agent-shell)" . +my/agent-shell-here)))
    (should (equal (alist-get ?C (cdr o))
                   '("Another agent (agent-shell)" . +my/agent-shell-more-here)))))

(ert-deftest agent-shell/keys-are-commands ()
  (should (commandp (lookup-key doom-leader-map (kbd "o c"))))
  (should (commandp (lookup-key doom-leader-map (kbd "o C")))))

;; ====== LOADING ======

(ert-deftest agent-shell/not-loaded-at-startup ()
  "The config doesn't load agent-shell: its commands are autoloads until used."
  (should-not (plist-get +test-agent-shell--at-startup :loaded))
  (let ((fn (plist-get +test-agent-shell--at-startup :agent-shell)))
    (should (autoloadp fn))
    (should (equal (nth 1 fn) "agent-shell"))
    (should (nth 3 fn))))                   ; interactive

(ert-deftest agent-shell/settings-wait-for-the-package ()
  "Its settings are in `:config': nothing set before agent-shell loads (its
defcustoms would otherwise keep a value set too early, or be overridden)."
  (should-not (plist-get +test-agent-shell--at-startup :preferred-bound)))

;; ====== SETTINGS ======

(ert-deftest agent-shell/claude-cli-login ()
  "Claude Code uses the Claude CLI login (no API key, no OAuth token):
agent-shell's default, nothing set here."
  (should (equal agent-shell-anthropic-authentication '((:login . t))))
  (should (equal agent-shell-anthropic-authentication
                 (agent-shell-anthropic-make-authentication :login t))))

(ert-deftest agent-shell/login-means-no-api-key-for-claude ()
  "With the login, Claude's process gets an empty ANTHROPIC_API_KEY (the CLI's
login is used), and no OAuth token."
  (let (made)
    (cl-letf (((symbol-function 'agent-shell--make-acp-client)
               (lambda (&rest args) (setq made args) 'client)))
      (with-temp-buffer
        (agent-shell-anthropic-make-claude-client :buffer (current-buffer))))
    (let ((env (plist-get made :environment-variables)))
      (should (member "ANTHROPIC_API_KEY=" env))
      (should-not (seq-some (lambda (var) (string-prefix-p "CLAUDE_CODE_OAUTH_TOKEN" var)) env)))
    (should (equal (plist-get made :command) (car agent-shell-anthropic-claude-acp-command)))))

(ert-deftest agent-shell/no-agent-chosen-here ()
  "The module chooses no agent: config.el does (Claude Code), as agent-shell
would have it (none: it asks which)."
  (should-not (default-value 'agent-shell-preferred-agent-config)))

(ert-deftest agent-shell/your-agent-without-asking ()
  "Your agent chosen (config.el's Claude Code): a new session's config is
its, without asking which."
  (let ((agent-shell-preferred-agent-config 'claude-code))
  (cl-letf (((symbol-function 'agent-shell-select-config)
             (lambda (&rest _) (error "Asked which agent to use"))))
    (let ((config (agent-shell--auto-preferred-config)))
      (should config)
      (should (eq (map-elt config :identifier) 'claude-code))))))

(ert-deftest agent-shell/another-agent-you-use ()
  "SPC o C: a session with the one of `+my/more-agents', without asking; with
several, the one picked among them; with none, says where to list yours.
Yours (SPC o c's) stays the one chosen."
  (let ((agent-shell-preferred-agent-config 'claude-code)
        (picked nil) (offered nil) (started nil))
    (cl-letf (((symbol-function 'agent-shell-select-config)
               (lambda (&rest _) (error "Asked among all of agent-shell's")))
              ((symbol-function 'completing-read)
               (lambda (_prompt collection &rest _)
                 (setq offered collection)
                 (or picked (error "Asked which"))))
              ((symbol-function 'agent-shell--dwim)
               (lambda (&rest args)
                 (push (list (map-elt (agent-shell--auto-preferred-config) :identifier) args
                             (caar display-buffer-overriding-action))
                       started))))
      (cl-flet ((start (agents &optional pick)
                  (setq started nil offered nil picked pick)
                  (let ((+my/more-agents agents))
                    (call-interactively (lookup-key doom-leader-map (kbd "o C"))))
                  started))
        (should (equal (start '(codex))
                       '((codex (:new-shell t) +my/agent-shell-here-display))))
        (should-not offered)
        (should (equal (caar (start '(codex gemini-cli) "gemini-cli")) 'gemini-cli))
        (should (equal offered '("codex" "gemini-cli")))
        (should (string-match-p "\\.local/init\\.el" (cadr (should-error (start nil) :type 'user-error))))
        (should-not started)
        (should (eq agent-shell-preferred-agent-config 'claude-code))))))

(ert-deftest agent-shell/buffers-named-after-the-agent ()
  "A session's buffer is named after its agent alone (\"Claude\", not
\"Claude Agent @ doom\"), every agent the same: no code of its own."
  (should (eq agent-shell-buffer-name-format #'+my/agent-shell-buffer-name))
  (let ((names (mapcar (lambda (config) (map-elt config :buffer-name))
                       (agent-shell--resolved-agent-configs))))
    (should (member "Claude" names))
    (should (member "Codex" names))
    (should (member "Gemini" names))
    (dolist (name names)
      (should (equal (agent-shell--format-buffer-name name "doom") name)))))

(ert-deftest agent-shell/a-second-session-is-claude-2 ()
  "A new session is named after the agent alone, made unique (by
agent-shell, or shell-maker as a new session): the first \"Claude\", the
next \"Claude<2>\", \"Claude<3>\", in any project."
  (+test-with-reset
    (let ((asked nil)
          (made nil)
          (default-directory (file-name-as-directory (+test-tmp-file "named/"))))
      (make-directory default-directory t)
      (cl-letf (((symbol-function 'shell-maker-start-v2)
                 (cl-function
                  (lambda (&key buffer-name new-session &allow-other-keys)
                    (push (list buffer-name new-session) asked)
                    ;; What shell-maker does with them (shell-maker.el).
                    (let ((buffer (get-buffer-create
                                   (if new-session (generate-new-buffer-name buffer-name) buffer-name))))
                      (push buffer made)
                      ;; Stop agent-shell there: nothing past the name.
                      (throw '+test-named buffer)))))
                ((symbol-function 'agent-shell-cwd) (lambda () default-directory)))
        (unwind-protect
            (let ((config (agent-shell-anthropic-make-claude-code-config)))
              (dotimes (_ 3)
                (catch '+test-named
                  (agent-shell--start :config config :new-session t :no-focus t)))
              (should (equal (mapcar #'cadr asked) '(t t t)))
              (should (equal (mapcar #'buffer-name (reverse made)) '("Claude" "Claude<2>" "Claude<3>"))))
          (mapc #'kill-buffer made))))))

(ert-deftest agent-shell/a-session-keeps-its-name ()
  "Asked again in a session's buffer (agent-shell does as its title or
status changes, renaming it to the answer), the name is the one it started
with: \"Claude<2>\" isn't renamed \"Claude\" once \"Claude\" is closed, nor
after its title."
  (with-temp-buffer
    (setq major-mode 'agent-shell-mode)
    (setq-local agent-shell--state (list (cons :base-buffer-name "Claude<2>")))
    (should (equal (+my/agent-shell-buffer-name "Claude" "doom") "Claude<2>"))
    ;; One that hasn't a name of its own yet: the agent's.
    (setq-local agent-shell--state nil)
    (should (equal (+my/agent-shell-buffer-name "Claude" "doom") "Claude")))
  ;; A new session's, asked from another buffer: the agent's.
  (with-temp-buffer
    (should (equal (+my/agent-shell-buffer-name "Claude" "doom") "Claude")))
  ;; As agent-shell renames a session on a title or status change: no
  ;; "Claude" open, a title, and "Claude<2>" is still "Claude<2>".
  (let ((session (generate-new-buffer "Claude<2>")))
    (unwind-protect
        (with-current-buffer session
          (should-not (get-buffer "Claude"))
          (setq major-mode 'agent-shell-mode)
          (setq-local agent-shell--state
                      (list (cons :agent-config (list (cons :buffer-name "Claude")))
                            (cons :base-buffer-name "Claude<2>")
                            (cons :session (list (cons :title "Fix flaky tests")))))
          (agent-shell--refresh-buffer-name)
          (should (equal (buffer-name) "Claude<2>")))
      (kill-buffer session))))

(ert-deftest agent-shell/sessions-display-as-agent-shell-has-them ()
  "Where a session opens is agent-shell's (its window); tiling, when on,
puts it in a new pane (config/tiling/apps.el)."
  (should (equal agent-shell-display-action '(display-buffer-same-window))))

(ert-deftest agent-shell/images-as-wide-as-the-window ()
  (should (equal agent-shell-markdown-image-max-width 1.0))
  (should (floatp agent-shell-markdown-image-max-width)))

(ert-deftest agent-shell/images-beside-the-reply-s-indent ()
  "Images (diagrams too) as wide as the window at most, drawn after a reply's
2-column indent: at most the width beside it, in windows of 60, 40 and 25
columns; a smaller share of the window, or a size in pixels, as it is."
  (require 'agent-shell)
  (+test-with-reset
    (dolist (columns '(60 40 25))
      (+test-reset)
      (split-window nil (- columns) 'right)
      (other-window 1)
      (switch-to-buffer (+test-buffer "*test images*"))
      (should (= (window-total-width) columns))
      (let ((width (window-body-width nil t))
            (indent (string-pixel-width "  ")))
        (should (= indent 2))             ; a column a pixel, in batch
        (should (= (agent-shell-markdown--image-max-width) (- width indent)))
        (let ((agent-shell-markdown-image-max-width 0.4))
          (should (= (agent-shell-markdown--image-max-width) (round (* 0.4 width)))))
        (let ((agent-shell-markdown-image-max-width 300))
          (should (= (agent-shell-markdown--image-max-width) 300)))))))

;; ====== WHAT CLAUDE IS TOLD ======

(ert-deftest agent-shell/context-says-where-it-runs ()
  (let ((text +my/agent-shell-context))
    (should (stringp text))
    (should (string-prefix-p "You are running inside Emacs, in an agent-shell buffer" text))
    (should (string-match-p "through ACP" text))
    (should (string-match-p "not in a terminal" text))))

(ert-deftest agent-shell/context-sections ()
  "Each paragraph is one of the documented sections, in order."
  (let ((paragraphs (split-string +my/agent-shell-context "\n\n")))
    (should (= (length paragraphs) 6))
    (should (equal (mapcar (lambda (p) (car (split-string p ":")))
                           (cdr paragraphs))
                   '("Formatting" "File references" "Images" "Reports" "The editor")))))

(ert-deftest agent-shell/context-formatting ()
  (let ((text +my/agent-shell-context))
    (dolist (thing '("Markdown" "tables" "fenced code blocks" "always name it"))
      (should (string-match-p (regexp-quote thing) text)))
    ;; What doesn't render (Mermaid does: config/agent-shell/mermaid.el).
    (should (string-match-p "HTML and LaTeX math show as plain text: don't use them" text))
    (should-not (string-match-p "Mermaid" text))))

(ert-deftest agent-shell/context-file-references ()
  (let ((text +my/agent-shell-context))
    (dolist (form '("path:line" "path:line-line" "path:line:col"))
      (should (string-match-p (regexp-quote form) text)))
    (should (string-match-p "links that open the file at that line" text))
    ;; A path alone on its line: a link, a PDF's or a document's a preview.
    (should (string-match-p "path alone on its own line" text))
    (should (string-match-p "preview of its first page" text))))

(ert-deftest agent-shell/context-images ()
  (let ((text +my/agent-shell-context))
    (should (string-match-p (regexp-quote "![chart](/abs/path/chart.png)") text))
    (should (string-match-p (regexp-quote "{width=50%}") text))
    (should (string-match-p "PNG, JPEG, WebP and SVG" text))
    (should (string-match-p "remote URLs aren't fetched" text))
    (should (string-match-p (regexp-quote ".agent-shell/images/") text))
    (should (string-match-p "kept out of git" text))))

(ert-deftest agent-shell/context-reports ()
  (let ((text +my/agent-shell-context))
    (should (string-match-p "report itself as Markdown in your reply, not as an HTML page or one big image"
                            text))
    (should (string-match-p "each diagram, chart or graph its own image, linked where it belongs" text))
    (should (string-match-p "diagram code too, unless it's drawn in replies" text))))

(ert-deftest agent-shell/context-the-editor ()
  (let ((text +my/agent-shell-context))
    (should (string-match-p "emacsclient --eval" text))
    (should (string-match-p (regexp-quote "~/.config/doom") text))
    (should (string-match-p "keep each eval quick and bounded" text))
    (should (string-match-p "never call anything that waits for input" text))
    (should (string-match-p "only when asked" text))
    (should (string-match-p "check that its buffer isn't modified" text))))

(ert-deftest agent-shell/context-text-is-clean ()
  "The source's line continuations leave single spaces, no stray backslashes
or indentation."
  (let ((text +my/agent-shell-context))
    (should-not (string-match-p "  " text))
    (should-not (string-match-p "\\\\" text))
    (should-not (string-match-p "\n " text))
    (should-not (string-match-p "[ \t]\n" text))
    (should-not (string-match-p "\n\n\n" text))
    (should (string-suffix-p "isn't modified." text))))

;; ====== THE THEME'S COLOURS ======

(ert-deftest agent-shell/theme-dark ()
  (+test-agent-shell--with-colours +test-agent-shell--dark '(doom-one)
    (should (equal (+my/agent-shell-theme-context)
                   "Emacs uses a dark theme (doom-one): background #282c34, text #bbc2cf. \
Draw images to read well on it: a dark or transparent background, light text and lines."))))

(ert-deftest agent-shell/theme-light ()
  (+test-agent-shell--with-colours +test-agent-shell--light '(doom-one-light)
    (should (equal (+my/agent-shell-theme-context)
                   "Emacs uses a light theme (doom-one-light): background #fafafa, text #383a42. \
Draw images to read well on it: a light or transparent background, dark text and lines."))))

(ert-deftest agent-shell/theme-without-a-theme-name ()
  (+test-agent-shell--with-colours +test-agent-shell--dark nil
    (should (string-prefix-p "Emacs uses a dark theme: background #282c34,"
                             (+my/agent-shell-theme-context)))))

(ert-deftest agent-shell/theme-the-first-enabled-one ()
  "Several themes enabled: the latest (first in the list) is named."
  (+test-agent-shell--with-colours +test-agent-shell--dark '(doom-one user)
    (should (string-match-p "dark theme (doom-one):" (+my/agent-shell-theme-context)))))

(ert-deftest agent-shell/theme-unknown-mode-is-light ()
  "Only a dark background mode says dark."
  (+test-agent-shell--with-colours '((background-mode . nil) (bg . "#ffffff") (fg . "#000000")) nil
    (should (string-match-p "a light theme" (+my/agent-shell-theme-context)))))

(ert-deftest agent-shell/theme-unknown-colours-say-nothing ()
  "No line when the colours aren't known as #RRGGBB (a terminal, batch...)."
  (dolist (colours '(((background-mode . dark) (bg . "unspecified-bg") (fg . "#bbc2cf"))
                     ((background-mode . dark) (bg . "#282c34") (fg . "unspecified-fg"))
                     ((background-mode . dark) (bg . "black") (fg . "white"))
                     ((background-mode . dark) (bg . nil) (fg . "#bbc2cf"))
                     ((background-mode . dark) (bg . "#282c34") (fg . nil))))
    (+test-agent-shell--with-colours colours '(doom-one)
      (should-not (+my/agent-shell-theme-context)))))

;; ====== THE SYSTEM PROMPT ======

;; ====== THE PROMPT ======

(defun +test-agent-shell--snippets-buffer (mode)
  "A new buffer in MODE (agent-shell-mode only named), as yasnippet's global
mode turns it on in a buffer whose major mode starts. Its own name:
yasnippet skips temporary buffers."
  (with-current-buffer (generate-new-buffer "yas-test")
    (if (eq mode 'agent-shell-mode)
        (setq-local major-mode 'agent-shell-mode)
      (funcall mode))
    (when (featurep 'yasnippet)
      (yas-minor-mode-on))
    (current-buffer)))

(defun +test-agent-shell--snippets (buffer)
  "In BUFFER: yasnippet on, and its completion there, as (YAS CAPF)."
  (with-current-buffer buffer
    (list (and (bound-and-true-p yas-minor-mode) t)
          (and (memq #'yasnippet-capf completion-at-point-functions) t))))

(ert-deftest agent-shell/no-snippets-in-the-prompt ()
  "yasnippet stays off in Claude Code's buffers, its completion out (Doom's
`yasnippet-capf' stalled typing in long sessions), in a session opened before
yasnippet loads too; elsewhere as ever."
  ;; Nothing here loaded it yet: the sessions opened at startup.
  (should-not (featurep 'yasnippet))
  (let* ((claude-before (+test-agent-shell--snippets-buffer 'agent-shell-mode))
         (text-before (+test-agent-shell--snippets-buffer 'text-mode))
         (_ (require 'yasnippet))
         (claude-after (+test-agent-shell--snippets-buffer 'agent-shell-mode))
         (text-after (+test-agent-shell--snippets-buffer 'text-mode))
         (buffers (list claude-before text-before claude-after text-after)))
    (unwind-protect
        (progn
          (should yas-global-mode)
          (should (memq #'+my/agent-shell-no-snippets-p yas-dont-activate-functions))
          ;; yasnippet's own still there.
          (should (memq #'minibufferp yas-dont-activate-functions))
          (should (equal (+test-agent-shell--snippets claude-before) '(nil nil)))
          (should (equal (+test-agent-shell--snippets claude-after) '(nil nil)))
          (should (equal (+test-agent-shell--snippets text-before) '(t t)))
          (should (equal (+test-agent-shell--snippets text-after) '(t t)))
          ;; yasnippet turned off again in a session, by hand: its completion
          ;; doesn't come back with it.
          (with-current-buffer claude-after
            (yas-minor-mode -1))
          (should (equal (+test-agent-shell--snippets claude-after) '(nil nil))))
      (mapc #'kill-buffer buffers))))

(ert-deftest agent-shell/no-indent-guides ()
  "Doom's indent guides stay off in agent-shell's buffers (a session, its
viewport's), on elsewhere as ever."
  (should (memq #'+my/agent-shell-no-indent-guides-p
                +indent-guides-inhibit-functions))
  (dolist (mode '(agent-shell-mode
                  agent-shell-viewport-view-mode
                  agent-shell-viewport-edit-mode))
    (with-temp-buffer
      (setq-local major-mode mode)
      (should (run-hook-with-args-until-success '+indent-guides-inhibit-functions))))
  (dolist (mode '(text-mode prog-mode comint-mode))
    (with-temp-buffer
      (funcall mode)
      (should-not (+my/agent-shell-no-indent-guides-p)))))

(ert-deftest agent-shell/nyan-cat-in-a-session-alone ()
  "Nyan Cat in a session's mode line (`nyan-mode' non-nil in its buffer
alone, half of nyan's width), the mode itself never turned on: other
buffers keep their mode line."
  (should (memq #'+my/agent-shell-nyan-h agent-shell-mode-hook))
  (should (= +my/agent-shell-nyan-bar-length 16))
  (let ((session (generate-new-buffer " session")))
    (unwind-protect
        (with-current-buffer session
          (+my/agent-shell-nyan-h)
          (should (local-variable-p 'nyan-mode))
          (should nyan-mode)
          (should (= nyan-bar-length 16)))
      (kill-buffer session)))
  (should-not (default-value 'nyan-mode))
  (should (= (default-value 'nyan-bar-length) 32))
  (with-temp-buffer
    (should-not nyan-mode)))

(defvar doom-modeline-current-window)
(defvar doom-modeline-always-visible-segments)

(defun +test-agent-shell--nyan-ours-p ()
  "Non-nil if Nyan Cat's animation runs, ours (not nyan's)."
  (and (timerp nyan-animation-timer)
       (eq (timer--function nyan-animation-timer) #'+my/agent-shell-nyan-frame)))

(ert-deftest agent-shell/nyan-cat-animated-where-it-shows ()
  "Nyan Cat's animation (our timer, nyan's `nyan-animation-timer') redraws
only the mode lines where the cat shows: the selected window's
\(`doom-modeline-current-window', none while Emacs isn't in front), if it
shows a session wide enough; not a session in another window, nor other
buffers. Shown nowhere, it stops; a session's window shown, selected or
resized, or Emacs coming to the front, starts it again."
  (require 'nyan-mode)
  (should-not (timerp nyan-animation-timer))
  (should (advice-function-member-p #'+my/agent-shell-nyan-start
                                    after-focus-change-function))
  (let ((first (generate-new-buffer " session"))
        (second (generate-new-buffer " session<2>"))
        (other (generate-new-buffer " other"))
        (doom-modeline-current-window nil)
        (doom-modeline-always-visible-segments nil)
        redrawn)
    (cl-letf (((symbol-function 'force-mode-line-update)
               (lambda (&rest _) (push (current-buffer) redrawn))))
      (cl-flet ((frame ()
                  (setq redrawn nil)
                  (+my/agent-shell-nyan-frame)
                  (reverse redrawn)))
        (unwind-protect
            (let (top middle)
              ;; Opened, in no window: nothing to animate.
              (with-current-buffer first (+my/agent-shell-nyan-h))
              (with-current-buffer second (+my/agent-shell-nyan-h))
              (should-not (timerp nyan-animation-timer))
              (dolist (session (list first second))
                (should (memq #'+my/agent-shell-nyan-start
                              (buffer-local-value 'window-state-change-functions
                                                  session))))
              ;; In a window (a session's `window-state-change-functions'
              ;; run): started, once.
              (setq top (selected-window)
                    middle (split-window top)
                    doom-modeline-current-window top)
              (set-window-buffer top first)
              (set-window-buffer middle second)
              (set-window-buffer (split-window middle) other)
              (+my/agent-shell-nyan-start top)
              (should (+test-agent-shell--nyan-ours-p))
              (let ((timer nyan-animation-timer))
                (+my/agent-shell-nyan-start middle)
                (should (eq nyan-animation-timer timer)))
              ;; A frame: the next of nyan's 6, the selected session's mode
              ;; line alone redrawn, not the other session's, nor the other
              ;; buffer's.
              (let ((nyan-current-frame 5))
                (should (equal (frame) (list first)))
                (should (= nyan-current-frame 0)))
              (should (+test-agent-shell--nyan-ours-p))
              ;; Emacs not in front: shown nowhere, nothing redrawn, stopped.
              (setq doom-modeline-current-window nil)
              (should-not (frame))
              (should-not (timerp nyan-animation-timer))
              ;; In front again, the other session selected.
              (setq doom-modeline-current-window middle)
              (+my/agent-shell-nyan-start)
              (should (equal (frame) (list second)))
              ;; Too narrow for the cat (nyan draws none): stopped.
              (let ((nyan-minimum-window-width 1000))
                (should-not (frame))
                (should-not (timerp nyan-animation-timer))
                (+my/agent-shell-nyan-start middle)
                (should-not (timerp nyan-animation-timer)))
              ;; The other buffer selected: stopped.
              (setq doom-modeline-current-window (next-window middle))
              (+my/agent-shell-nyan-start)
              (should-not (frame))
              (should-not (timerp nyan-animation-timer))
              ;; The position in every window's mode line (doom-modeline's
              ;; `doom-modeline-always-visible-segments'): each session's.
              (let ((doom-modeline-always-visible-segments '(buffer-position)))
                (setq doom-modeline-current-window nil)
                (+my/agent-shell-nyan-start)
                (should (equal (frame) (list first second))))
              ;; Killed: shown nowhere, stopped.
              (setq doom-modeline-current-window top)
              (+my/agent-shell-nyan-start)
              (should (equal (frame) (list first)))
              (kill-buffer first)
              (kill-buffer second)
              (should-not (frame))
              (should-not (timerp nyan-animation-timer))
              ;; nyan's own animation (M-x nyan-mode with its animation on)
              ;; is left alone.
              (nyan-start-animation)
              (let ((third (generate-new-buffer " session<3>")))
                (set-window-buffer top third)
                (with-current-buffer third (+my/agent-shell-nyan-h))
                (should (timerp nyan-animation-timer))
                (should-not (+test-agent-shell--nyan-ours-p))
                (kill-buffer third)
                (should (timerp nyan-animation-timer))))
          (nyan-stop-animation)
          (delete-other-windows)
          (mapc (lambda (b) (when (buffer-live-p b) (kill-buffer b)))
                (list first second other)))))))

(ert-deftest agent-shell/busy-indicators-five-frames-a-second ()
  "A working session's busy indicators, agent-shell's own spinners, move 5
frames a second, not agent-shell's 10: the heartbeat they're drawn on, made as
agent-shell makes a session's, ticks every fifth of a second once a turn starts
it, and follows a changed `+my/agent-shell-busy-frames-per-second' from the
next turn. Each tick whose frames changed redraws the session where it shows."
  (should (= +my/agent-shell-busy-frames-per-second 5))
  (dolist (frames '(agent-shell-busy-indicator-frames agent-shell-prompt-busy-frames))
    (should (equal (symbol-value frames)
                   (eval (car (get frames 'standard-value)) t))))
  (let ((heartbeat (agent-shell-heartbeat-make :on-heartbeat #'ignore)))
    (cl-flet ((delay ()
                (timer--repeat-delay (map-elt heartbeat :heartbeat-timer))))
      (unwind-protect
          (progn
            (agent-shell-heartbeat-start :heartbeat heartbeat)
            (should (= (delay) 0.2))
            (agent-shell-heartbeat-stop :heartbeat heartbeat)
            (let ((+my/agent-shell-busy-frames-per-second 4))
              (agent-shell-heartbeat-start :heartbeat heartbeat))
            (should (= (delay) 0.25)))
        (agent-shell-heartbeat-stop :heartbeat heartbeat)))))

;; ====== ITS HEADER IN NEOMACS ======

(defun +test-agent-shell--header (model mode)
  "The SVG source of a session's header on MODEL, in MODE, its context shown,
as agent-shell draws it in a graphical frame."
  (let ((agent-shell-header-style 'graphical))
    (cl-letf (((symbol-function 'display-images-p) #'always)
              ((symbol-function 'image-type-available-p) #'always)
              ((symbol-function 'agent-shell--make-agent-fallback-icon) #'ignore)
              ;; Its menus read the session's state: no session here.
              ((symbol-function 'agent-shell--shell-buffer) #'current-buffer)
              ((symbol-function 'agent-shell--state) #'ignore))
      (let ((header (agent-shell--render-header-model
                     `((:buffer-name . "A ➤ B") (:model-name . ,model) (:mode-name . ,mode)
                       (:project-name . "doom") (:session-id . "1234")
                       (:context-indicator . "29k/200k (14%%)") (:cost-indicator . "$0.42")
                       (:width . 2000) (:font-height . 16) (:font-size . 13)
                       (:font-family . "JetBrains Mono")))))
        ;; An Emacs writes the characters as references (&#10148;) or as they are.
        (replace-regexp-in-string
         "&#\\([0-9]+\\);" (lambda (ref) (string (string-to-number (substring ref 2 -1))))
         (plist-get (cdr (get-text-property (text-property-not-all 0 (length header) 'display nil header)
                                            'display header))
                    :data)
         t t)))))

(ert-deftest agent-shell/neomacs-header-separators ()
  "In neomacs, each ➤ between the parts of a session's header is a ›, which the
font has, the rest as in Emacs, a ➤ in a name too; again for another model or
mode. In Emacs the ➤ stays (doom-3q01)."
  (let* ((advice '+my/agent-shell-header-separators-a)
         (drawn (lambda ()
                  (with-temp-buffer
                    (list (+test-agent-shell--header "Opus" "Plan")
                          (+test-agent-shell--header "Sonnet" "Plan")
                          (+test-agent-shell--header "Sonnet" "Auto")))))
         ;; Loaded with the config where neomacs runs the tests, only there.
         (loaded (advice-member-p advice 'agent-shell--render-header-model-uncached))
         (emacs (progn (advice-remove 'agent-shell--render-header-model-uncached advice)
                       (funcall drawn))))
    (should (eq (and loaded t) +my/neomacs-p))
    (unwind-protect
        (let (neomacs)
          (+test-load "config/agent-shell/neomacs")
          (setq neomacs (funcall drawn))
          (should (= (length (delete-dups (copy-sequence neomacs))) 3))
          (cl-mapc (lambda (before after)
                     ;; Model, mode, context, cost; then the session's id.
                     (should (= (cl-count ?› after) 5))
                     (should (string-match-p ">A ➤ B</tspan>" after))
                     (should (equal (replace-regexp-in-string ">›<" ">➤<" after) before)))
                   emacs neomacs)
          ;; A header in text has no image.
          (cl-letf ((agent-shell-header-style 'text)
                    ((symbol-function 'agent-shell--shell-buffer) #'current-buffer)
                    ((symbol-function 'agent-shell--state) #'ignore))
            (should (string-search "A ➤ Opus"
                                   (substring-no-properties
                                    (agent-shell--render-header-model-uncached
                                     '((:buffer-name . "A") (:model-name . "Opus") (:project-name . "doom"))))))))
      (unless loaded
        (advice-remove 'agent-shell--render-header-model-uncached advice)))))

;; ====== CONTEXT FROM THE CURRENT BUFFER ======

(ert-deftest agent-shell/context-from-a-buffer-with-dated-lines ()
  "SPC o c from a buffer whose lines start with a date (Beads' issue list):
no error (dired took the line for a file's), no files."
  (with-temp-buffer
    (insert "    t-1 2026-11-08 open  P0 task  An issue\n")
    (goto-char (point-min))
    (forward-char 6)
    (should-not (agent-shell--buffer-files))
    (should-not (agent-shell--buffer-files :obvious t))
    (let ((agent-shell-context-sources '(files)))
      (should-not (agent-shell--context)))))

(ert-deftest agent-shell/a-new-session-s-prompt-starts-empty ()
  "SPC o c from a file, nothing selected: nothing carried into the new
prompt (agent-shell's default sources took the line you were on); a
selection still is. With config.el's sources (test-config.el checks them)."
  (let ((context (symbol-function 'agent-shell--context))
        (agent-shell-context-sources '(annotations files region))
        (transient-mark-mode t))
    (+test-agent-shell--mocked
      (cl-letf (((symbol-function 'agent-shell--context) context))
        (setq buffer-file-name (expand-file-name "code.el" dir))
        (goto-char (point-min))
        (+test-agent-shell--press "o c")
        (should (equal (+test-agent-shell--calls calls 'display)
                       (list (list 'display started nil))))
        ;; A selection.
        (setq calls nil)
        (set-mark (point))
        (end-of-line)
        (activate-mark)
        (+test-agent-shell--press "o c")
        (let ((text (nth 2 (car (+test-agent-shell--calls calls 'display)))))
          (should (stringp text))
          (should (string-match-p "(foo)" text)))))))

(ert-deftest agent-shell/context-dired-s-files-in-dired ()
  "In dired, a session's files (SPC o c): the marked ones, those of the
region; none marked, none (not the file at point, nor . or ..). Sending a
file (agent-shell-send-file): the file at point, as agent-shell has it."
  (let* ((dir (file-name-as-directory (make-temp-file (+test-tmp-file "ctx-") t)))
         (x (expand-file-name "x.txt" dir))
         (y (expand-file-name "y.txt" dir)))
    (with-temp-file x (insert "x\n"))
    (with-temp-file y (insert "y\n"))
    (let ((buffer (dired-noselect dir))
          (agent-shell-context-sources '(annotations files region))) ; config.el's
      (unwind-protect
          (with-current-buffer buffer
            (let ((line (lambda (name)
                          (goto-char (point-min))
                          (should (re-search-forward (concat " " (regexp-quote name) "$") nil t))
                          (beginning-of-line))))
              ;; None marked.
              (dolist (name '("x.txt" "." ".."))
                (funcall line name)
                (should-not (agent-shell--buffer-files :obvious t))
                (should-not (agent-shell--context)))
              (funcall line "x.txt")
              (should (equal (agent-shell--buffer-files) (list x)))
              ;; Marked.
              (funcall line "y.txt")
              (dired-mark 1)
              (funcall line "..")
              (should (equal (agent-shell--buffer-files :obvious t) (list y)))
              (should (string-search "y.txt" (agent-shell--context)))
              (dired-unmark-all-marks)
              ;; A region over . .. and x.txt: x.txt.
              (let ((transient-mark-mode t))
                (funcall line ".")
                (push-mark (point) t t)
                (funcall line "x.txt")
                (end-of-line)
                (should (use-region-p))
                (should (equal (agent-shell--buffer-files :obvious t) (list x)))
                (deactivate-mark))))
        (kill-buffer buffer)))))

(ert-deftest agent-shell/context-an-image-buffer-s-file ()
  "The image you're on (image-mode): its file."
  (let ((file (expand-file-name "pic.png" (make-temp-file (+test-tmp-file "ctx-") t))))
    (with-temp-buffer
      (setq buffer-file-name file)
      (setq-local major-mode 'image-mode)
      (should (equal (agent-shell--buffer-files :obvious t) (list file)))
      (should-not (agent-shell--buffer-files))
      (set-buffer-modified-p nil))))

(ert-deftest agent-shell/context-an-svg-s-source-its-selection ()
  "An SVG's source (not image-mode): its selection, not the file; with none,
nothing."
  (let ((file (expand-file-name "chart.svg" (make-temp-file (+test-tmp-file "ctx-") t)))
        (agent-shell-context-sources '(annotations files region)) ; config.el's
        (transient-mark-mode t))
    (with-temp-buffer
      (setq buffer-file-name file)
      (insert "<svg xmlns=\"http://www.w3.org/2000/svg\">\n<rect width=\"5\" height=\"5\"/>\n</svg>\n")
      (should-not (agent-shell--buffer-files :obvious t))
      (should-not (agent-shell--context))
      (goto-char (point-min))
      (search-forward "<rect")
      (push-mark (match-beginning 0) t t)
      (end-of-line)
      (let ((context (agent-shell--context)))
        (should (string-search "<rect width=\"5\" height=\"5\"/>" context))
        (should-not (string-search "@" context)))
      (set-buffer-modified-p nil))))

(ert-deftest agent-shell/context-advice-installed ()
  "What a session is told: worked out as any session starts, given as its
system prompt or before its first message; nothing in Claude Code's own
session meta."
  (should (advice-member-p #'+my/agent-shell-context-start-a #'agent-shell--start))
  (should (advice-member-p #'+my/agent-shell-system-prompt-a #'agent-shell--system-prompt))
  (should (advice-member-p #'+my/agent-shell-context-new-session-a #'agent-shell--initiate-new-session))
  (should (advice-member-p #'+my/agent-shell-context-blocks-a #'agent-shell--prompt-content-blocks))
  ;; agent-shell's built-in prompt left out: what it says is in ours.
  (should-not agent-shell-builtin-system-prompt)
  (let ((meta (map-elt (agent-shell-anthropic-make-claude-code-config) :session-meta)))
    (should-not (assq 'systemPrompt meta))
    ;; Its thinking options, the package's, kept.
    (should (equal (map-nested-elt meta '(claudeCode options thinking display)) "summarized"))))

(ert-deftest agent-shell/context-text ()
  "What a session is told: the text, then the theme's line; the variable read
each time (nil: the theme's line alone)."
  (+test-agent-shell--with-colours +test-agent-shell--dark '(doom-one)
    (should (equal (+my/agent-shell-context-text)
                   (concat +my/agent-shell-context "\n\n" (+my/agent-shell-theme-context))))
    (let ((+my/agent-shell-context "Be brief."))
      (should (string-prefix-p "Be brief.\n\nEmacs uses a dark theme" (+my/agent-shell-context-text))))
    (let ((+my/agent-shell-context nil))
      (should (string-prefix-p "Emacs uses a dark theme" (+my/agent-shell-context-text))))))

(ert-deftest agent-shell/context-kept-in-the-config-as-it-starts ()
  "A session starting: what it's told, worked out then (the theme of the
moment), in its config, its other arguments as they were; a config given it
already keeps it."
  (let* ((config (list (cons :identifier 'codex) (cons :buffer-name "Codex")))
         (dark (+test-agent-shell--with-colours +test-agent-shell--dark '(doom-one)
                 (+my/agent-shell-context-start-a (list :config config :no-focus t))))
         (light (+test-agent-shell--with-colours +test-agent-shell--light '(doom-one-light)
                  (+my/agent-shell-context-start-a (list :config config :no-focus t)))))
    (should (eq (plist-get dark :no-focus) t))
    (should (eq (map-elt (plist-get dark :config) :identifier) 'codex))
    (should (string-match-p "a dark theme (doom-one)" (map-elt (plist-get dark :config) :+my/context)))
    (should (string-match-p "a light theme (doom-one-light)" (map-elt (plist-get light :config) :+my/context)))
    ;; The config given isn't changed.
    (should-not (assq :+my/context config))
    (let ((given (list :config (cons (cons :+my/context "Told.") config))))
      (should (equal (+my/agent-shell-context-start-a given) given)))
    ;; Its functions see whose session it is (`+my/agent-shell-context-config').
    (let* ((seen nil)
           (+my/agent-shell-context-functions
            (list (lambda () (setq seen (map-elt +my/agent-shell-context-config :identifier)) nil))))
      (+my/agent-shell-context-start-a (list :config config))
      (should (eq seen 'codex)))))

(ert-deftest agent-shell/context-as-the-system-prompt ()
  "An agent taking a system prompt from Emacs: what the session is told,
after agent-shell's own if any; one that takes none: agent-shell's (nil)."
  (with-temp-buffer
    (setq-local agent-shell--state (list (cons :supports-system-prompt t)
                                         (cons :agent-config (list (cons :+my/context "Told.")))))
    (let ((agent-shell-system-prompt nil))
      (should (equal (agent-shell--system-prompt) "Told.")))
    (let ((agent-shell-system-prompt "Own."))
      (should (equal (agent-shell--system-prompt) "Own.\n\nTold.")))
    (map-put! agent-shell--state :supports-system-prompt nil)
    (let ((agent-shell-system-prompt nil))
      (should-not (agent-shell--system-prompt)))))

(ert-deftest agent-shell/context-before-the-first-message ()
  "A new session whose agent takes no system prompt: what it's told, a block
before its first message's, once; one whose agent takes it: nothing added."
  (with-temp-buffer
    (setq-local agent-shell--state (list (cons :supports-system-prompt nil)
                                         (cons :agent-config (list (cons :+my/context "Told.")))))
    (cl-letf (((symbol-function 'agent-shell--build-content-blocks)
               (lambda (prompt) (vector `((type . "text") (text . ,prompt))))))
      (+my/agent-shell-context-new-session-a :shell-buffer (current-buffer))
      (let ((blocks (agent-shell--prompt-content-blocks "Hello")))
        (should (= (length blocks) 2))
        (should (string-match-p "this session's system prompt from Emacs" (map-elt (aref blocks 0) 'text)))
        (should (string-suffix-p "<system-prompt>\nTold.\n</system-prompt>" (map-elt (aref blocks 0) 'text)))
        (should (equal (map-elt (aref blocks 1) 'text) "Hello")))
      (should (= (length (agent-shell--prompt-content-blocks "Again")) 1))
      ;; Its agent taking a system prompt: nothing waits.
      (map-put! agent-shell--state :supports-system-prompt t)
      (+my/agent-shell-context-new-session-a :shell-buffer (current-buffer))
      (should-not +my/agent-shell--context-pending)
      (should (= (length (agent-shell--prompt-content-blocks "Hello")) 1)))))

(ert-deftest agent-shell/sent-on-new-resumed-and-loaded-sessions ()
  "To an agent taking it, agent-shell sends what the session is told as
ACP's systemPrompt (append) when it starts, resumes or loads a session."
  (with-temp-buffer
    (setq-local agent-shell--state (list (cons :supports-system-prompt t)
                                         (cons :agent-config (list (cons :+my/context "Told.")))))
    (let ((agent-shell-system-prompt nil))
      (dolist (request (list (acp-make-session-new-request :cwd "/tmp/" :system-prompt (agent-shell--system-prompt))
                             (acp-make-session-resume-request :session-id "s" :cwd "/tmp/"
                                                              :system-prompt (agent-shell--system-prompt))
                             (acp-make-session-load-request :session-id "s" :cwd "/tmp/"
                                                            :system-prompt (agent-shell--system-prompt))))
        (let ((json (json-parse-string (json-serialize (map-elt request :params)) :object-type 'alist)))
          (should (equal (map-nested-elt json '(systemPrompt mode)) "append"))
          (should (equal (map-elt (aref (map-nested-elt json '(systemPrompt content)) 0) 'text) "Told.")))))))

;; ====== SPC o c ======

(ert-deftest agent-shell/spc-o-c-starts-a-new-claude-code-session ()
  "A new Claude Code session, agent-shell asking which (the project's
sessions to resume or a new one), though the project has one."
  (+test-agent-shell--mocked
    (setq existing (list (+test-buffer "Claude Agent @ old")))
    (+test-agent-shell--press "o c")
    (let ((starts (+test-agent-shell--calls calls 'start)))
      (should (= (length starts) 1))
      (let ((args (cdar starts)))
        (should (eq (map-elt (plist-get args :config) :identifier) 'claude-code))
        (should (plist-get args :new-session))))
    (should (equal (+test-agent-shell--calls calls 'display)
                   (list (list 'display started nil))))
    (should-not (+test-agent-shell--calls calls 'picker))
    (should-not (+test-agent-shell--calls calls 'read-shell))))

(ert-deftest agent-shell/spc-o-c-another-one-each-time ()
  (+test-agent-shell--mocked
    (+test-agent-shell--press "o c")
    (+test-agent-shell--press "o c")
    (should (= (length (+test-agent-shell--calls calls 'start)) 2))))

(ert-deftest agent-shell/spc-o-c-asks-which-agent-without-one ()
  "No agent chosen in config.el: SPC o c asks which (agent-shell's picker)."
  (+test-agent-shell--mocked
    (let ((agent-shell-preferred-agent-config nil))
      (should-error (+test-agent-shell--press "o c"))
      (should (+test-agent-shell--calls calls 'picker))
      (should-not (+test-agent-shell--calls calls 'start)))))

(ert-deftest agent-shell/spc-o-c-shows-it-here ()
  "While SPC o c shows the session (agent-shell keeping the override for
when a session is picked), the here action comes first, the override there
was after it, the window SPC o c was pressed in in its alist; then the
override is as it was."
  (+test-agent-shell--mocked
    (let ((display-buffer-overriding-action '((+test-agent-shell--other) (some . thing)))
          (here (selected-window))
          seen)
      (cl-letf (((symbol-function 'agent-shell--display-and-insert-context)
                 (lambda (&rest _) (setq seen (copy-sequence display-buffer-overriding-action)))))
        (+test-agent-shell--press "o c"))
      (should (equal seen `((+my/agent-shell-here-display +test-agent-shell--other)
                            (+my/agent-shell-here-window . ,here) (some . thing))))
      (should (equal display-buffer-overriding-action '((+test-agent-shell--other) (some . thing))))
      ;; Without an override, or one function alone.
      (should (equal (+my/agent-shell--here-action nil here)
                     `((+my/agent-shell-here-display) (+my/agent-shell-here-window . ,here))))
      (should (equal (+my/agent-shell--here-action '(ignore) here)
                     `((+my/agent-shell-here-display ignore) (+my/agent-shell-here-window . ,here)))))))

(ert-deftest agent-shell/spc-o-c-in-the-window-it-was-pressed-in ()
  "The session picked once you moved to another window: shown in the one SPC
o c was pressed in. That window gone: in the selected one; dedicated to its
buffer: the next action."
  (+test-with-reset
    (dolist (case '(moved deleted dedicated))
      (+test-reset)
      (let ((left-file (+test-buffer "left.txt" "left\n"))
            (right-file (+test-buffer "right.txt" "right\n"))
            (session (+test-buffer "Claude Agent @ here")))
        (with-current-buffer session (setq-local major-mode 'agent-shell-mode))
        (switch-to-buffer left-file)
        (let* ((left (selected-window))
               (right (split-window-right))
               (action (+my/agent-shell--here-action nil left)))
          (set-window-buffer right right-file)
          (select-window right)           ; moved before the pick
          (pcase case
            ('deleted (delete-window left))
            ('dedicated (set-window-dedicated-p left t)))
          (let ((shown (+my/agent-shell-here-display session (cdr action))))
            (pcase case
              ('moved
               (should (eq shown left))
               (should (eq (window-buffer left) session))
               (should (eq (car (car (window-prev-buffers left))) left-file))
               (should (eq (window-buffer right) right-file)))
              ('deleted
               (should (eq shown right))
               (should (eq (window-buffer right) session)))
              ('dedicated
               (should-not shown)
               (should (eq (window-buffer left) left-file))
               (should (eq (window-buffer right) right-file))
               (set-window-dedicated-p left nil)))))))))

(ert-deftest agent-shell/here-display-a-session-in-the-selected-window ()
  "The here action: a session in the selected window, what it showed kept
under it; any other buffer, or a window dedicated to its own, nil."
  (+test-with-reset
    (let ((file (+test-buffer "code.el" "(foo)\n" #'emacs-lisp-mode))
          (session (+test-buffer "Claude Agent @ here")))
      (with-current-buffer session (setq-local major-mode 'agent-shell-mode))
      (switch-to-buffer file)
      (should-not (+my/agent-shell-here-display (+test-buffer "other") nil))
      (should (eq (window-buffer) file))
      (set-window-dedicated-p nil t)
      (should-not (+my/agent-shell-here-display session nil))
      (set-window-dedicated-p nil nil)
      (should (eq (+my/agent-shell-here-display session nil) (selected-window)))
      (should (eq (window-buffer) session))
      (should (eq (car (car (window-prev-buffers))) file)))))

;; ====== TEXT PUT IN AN EMPTY PROMPT ======

(defun +test-agent-shell--prompted (typed)
  "A stand-in session at its prompt (agent-shell's mode, a session id, its
prompt the last one), TYPED in it."
  (require 'agent-shell)
  (let ((buffer (generate-new-buffer "*Claude Code @ prompt*")))
    (with-current-buffer buffer
      (setq-local major-mode 'agent-shell-mode)
      (setq-local agent-shell--state (list (cons :session (list (cons :id "s-1")))))
      (insert (propertize "Some output\n" 'field 'output) "Claude> ")
      (setq-local comint-last-prompt (cons (copy-marker (- (point) 8)) (copy-marker (point))))
      (insert typed))
    buffer))

(defun +test-agent-shell--put (typed no-focus)
  "Put an issue in a session's prompt holding TYPED, point at its end, with
NO-FOCUS or not, then type \"|\" at point there. The prompt before typing,
what agent-shell says it inserted, and the prompt after."
  (let ((shell (+test-agent-shell--prompted typed))
        (agent-shell-prefer-viewport-interaction nil)
        (agent-shell-display-action '(display-buffer-same-window)))
    (unwind-protect
        (cl-letf (((symbol-function 'shell-maker-busy) #'ignore))
          (save-window-excursion
            (with-temp-buffer
              (let ((result (agent-shell-insert :text "Beads issue t-1: Fix it" :no-focus no-focus
                                                :shell-buffer shell)))
                (should (eq (eq (window-buffer) shell) (not no-focus)))
                (with-current-buffer shell
                  (let ((prompt (lambda ()
                                  (buffer-substring-no-properties
                                   (marker-position (cdr comint-last-prompt)) (point-max)))))
                    (list (funcall prompt)
                          (buffer-substring-no-properties (alist-get :start result)
                                                          (alist-get :end result))
                          (progn (insert "|") (funcall prompt)))))))))
      (kill-buffer shell))))

(ert-deftest agent-shell/text-put-in-an-empty-prompt ()
  "Text put in the prompt without the focus, not sent (agent-shell's own
insertion): in an empty prompt, or one holding only blanks, in their place,
no blank line before it; after what was typed, two lines below as
agent-shell puts it."
  (should (equal (+test-agent-shell--put "" t)
                 '("Beads issue t-1: Fix it" "Beads issue t-1: Fix it"
                   "|Beads issue t-1: Fix it")))
  (should (equal (car (+test-agent-shell--put "  \n " t)) "Beads issue t-1: Fix it"))
  (should (equal (+test-agent-shell--put "Look at" t)
                 '("Look at\n\nBeads issue t-1: Fix it" "\n\nBeads issue t-1: Fix it"
                   "Look at|\n\nBeads issue t-1: Fix it"))))

(ert-deftest agent-shell/text-put-in-a-prompt-with-the-focus ()
  "Text put in the prompt with the focus: agent-shell's line for a question
about it stays above it, point on it; after what was typed too."
  (dolist (typed '("" "  \n "))
    (should (equal (+test-agent-shell--put typed nil)
                   '("\n\nBeads issue t-1: Fix it" "\n\nBeads issue t-1: Fix it"
                     "|\n\nBeads issue t-1: Fix it"))))
  (let ((put (+test-agent-shell--put "Look at" nil)))
    (should (equal (car put) "Look at\n\n\n\nBeads issue t-1: Fix it"))
    (should (equal (nth 2 put) "Look at\n\n|\n\nBeads issue t-1: Fix it"))))

;;; test-agent-shell.el ends here
