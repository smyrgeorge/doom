;;; $DOOMDIR/packages.el -*- lexical-binding: t; no-byte-compile: t -*-

;; To install a package:
;;
;;   1. Declare them here in a `package!' statement,
;;   2. Run scripts/sync.sh in the shell: 'doom sync -u', then what changed
;;      loaded into the running Emacs,
;;   3. Restart Emacs, if its last line says so.
;;
;; Use 'C-h f package\!' to look up documentation for the `package!' macro.


;; To install SOME-PACKAGE from MELPA, ELPA or emacsmirror:
;; (package! some-package)

;; To install a package directly from a remote git repo, you must specify a
;; `:recipe'. You'll find documentation on what `:recipe' accepts here:
;; https://github.com/radian-software/straight.el#the-recipe-format
;; (package! another-package
;;   :recipe (:host github :repo "username/repo"))

;; If the package you are trying to install does not contain a PACKAGENAME.el
;; file, or is located in a subdirectory of the repo, you'll need to specify
;; `:files' in the `:recipe':
;; (package! this-package
;;   :recipe (:host github :repo "username/repo"
;;            :files ("some-file.el" "src/lisp/*.el")))

;; If you'd like to disable a package included with Doom, you can do so here
;; with the `:disable' property:
;; (package! builtin-package :disable t)

;; You can override the recipe of a built in package without having to specify
;; all the properties for `:recipe'. These will inherit the rest of its recipe
;; from Doom or MELPA/ELPA/Emacsmirror:
;; (package! builtin-package :recipe (:nonrecursive t))
;; (package! builtin-package-2 :recipe (:repo "myfork/package"))

;; Specify a `:branch' to install a package from a particular branch or tag.
;; This is required for some packages whose default branch isn't 'master' (which
;; our package manager can't deal with; see radian-software/straight.el#279)
;; (package! builtin-package :recipe (:branch "develop"))

;; Use `:pin' to specify a particular commit to install.
;; (package! builtin-package :pin "1a2b3c4d5e")


;; Doom's packages are pinned to a specific commit and updated from release to
;; release. The `unpin!' macro allows you to unpin single packages...
;; (unpin! pinned-package)
;; ...or multiple packages
;; (unpin! pinned-package another-pinned-package)
;; ...Or *all* packages (NOT RECOMMENDED; will likely break things)
;; (unpin! t)

;; Each package here is pinned, but the agent libraries: scripts/upgrade.sh moves
;; the pins to the latest commits, once the tests pass with them. Unpinned, one
;; moves with each scripts/sync.sh (always `doom sync -u'), so the tests on
;; GitHub (a cache of Doom's packages) ran with an older one than yours. A pin
;; moved is loaded into the running Emacs by scripts/sync.sh too.

;; Use git-delta (syntax highlighting, word diffs) for diffs in magit.
(package! magit-delta :pin "5fc7dbddcfacfe46d3fd876172ad02a9ab6ac616")

;; agent-shell: your coding agent (Claude Code, Codex, Gemini... over ACP) in a
;; native Emacs buffer. Needs its adapter: scripts/tools.sh installs your
;; agent's (config.el's), or those AGENTS names.
;; Pinned: the agent workspace advises agent-shell's internals (its queue, its
;; steering: the agent-workspace package's agent-workspace-session.el), checked
;; with these commits; the tests on GitHub build the same.
(package! shell-maker :pin "09db521f783329acdbcc742f25bfcd09dad42a3d")
(package! acp :pin "12aed56003558b0741a76c0a6636db7de55ba360")
(package! agent-shell :pin "d68780b629f509a5d4e88adf5d4b35512aad0716")

;; Nyan Cat in a session's mode line, where you are in the conversation
;; (config/agent-shell/nyan.el); not in other buffers.
(package! nyan-mode :pin "09904af23adb839c6a9c1175349a1fb67f5b4370")

;; YAML read as Lisp data: the agent workflows' files (the agent-workflow
;; package's). Pinned: the commit they were checked with.
(package! yaml :pin "5546f36bde24a9a8c1934e0f6ce205cd41d72537")

;; Git: TODOs in magit status.
(package! magit-todos :pin "7294a95580bddf7232f2d205efae312dc24c5f61")

;; Cycle snake_case / camelCase / PascalCase / UPPER_CASE / kebab-case.
(package! string-inflection :pin "4a2f87d7b47f5efe702a78f8a40a98df36eeba13")

;; Rainbow brackets: color (), [] and {} by nesting depth.
(package! rainbow-delimiters :pin "f40ece58df8b2f0fb6c8576b527755a552a5e763")

;; Agent UI: what a coding agent in agent-shell shows you under its session
;; (config/agent-ui.el), its own package (github.com/smyrgeorge/agent-ui);
;; its bin/, skills/ and assets/ with its Lisp. From its working copy in
;; ~/dev/agent-ui where there's one (its changes, as they're made); else
;; from GitHub, not pinned: its latest commit (scripts/sync.sh updates it).
(if (file-directory-p "~/dev/agent-ui")
    (package! agent-ui
      :recipe (:local-repo "~/dev/agent-ui" :files (:defaults "bin" "skills" "assets")))
  (package! agent-ui
    :recipe (:host github :repo "smyrgeorge/agent-ui" :files (:defaults "bin" "skills" "assets"))))

;; Agent workflow: the work on an issue in jobs and steps, some an LLM
;; (config/agent-workflow.el), its own package (github.com/smyrgeorge/
;; agent-workflow), on agent-shell and Agent UI; its bin/, skills/ and
;; starters/ with its Lisp. From its working copy in ~/dev/agent-workflow
;; where there's one (its changes, as they're made); else from GitHub, not
;; pinned: its latest commit (scripts/sync.sh updates it).
(if (file-directory-p "~/dev/agent-workflow")
    (package! agent-workflow
      :recipe (:local-repo "~/dev/agent-workflow" :files (:defaults "bin" "skills" "starters")))
  (package! agent-workflow
    :recipe (:host github :repo "smyrgeorge/agent-workflow" :files (:defaults "bin" "skills" "starters"))))

;; Agent workspace: a crew of coding agents on one project, run from one app
;; (config/agent-workspace.el), its own package (github.com/smyrgeorge/
;; agent-workspace), on agent-shell and Agent UI; its bin/, starters/, and the
;; skill its agents read (skills/, docs/) with its Lisp. From its working copy
;; in ~/dev/agent-workspace where there's one (its changes, as they're made);
;; else from GitHub, not pinned: its latest commit (scripts/sync.sh updates it).
(if (file-directory-p "~/dev/agent-workspace")
    (package! agent-workspace
      :recipe (:local-repo "~/dev/agent-workspace" :files (:defaults "bin" "skills" "docs" "starters")))
  (package! agent-workspace
    :recipe (:host github :repo "smyrgeorge/agent-workspace" :files (:defaults "bin" "skills" "docs" "starters"))))

;; Agent workspace Telegram: a crew of coding agents in a Telegram group,
;; through a bot of yours that Emacs runs, its own package
;; (github.com/smyrgeorge/agent-workspace-telegram), on Agent workspace.
;; From its working copy in ~/dev/agent-workspace-telegram where there's one
;; (its changes, as they're made); else from GitHub, not pinned: its latest
;; commit (scripts/sync.sh updates it).
(if (file-directory-p "~/dev/agent-workspace-telegram")
    (package! agent-workspace-telegram
      :recipe (:local-repo "~/dev/agent-workspace-telegram"))
  (package! agent-workspace-telegram
    :recipe (:host github :repo "smyrgeorge/agent-workspace-telegram")))

;; Agent workspace remote: remote machines for a crew's jobs
;; (config/agent-workspace-remote.el), its own package (github.com/
;; smyrgeorge/agent-workspace-remote), on Agent workspace; its bin/ with its
;; Lisp. Only from its working copy in ~/dev/agent-workspace-remote, once its
;; main file is there: an empty repository breaks doom sync. No GitHub source
;; while that repository is empty; once it's pushed, one as the others have.
(when (file-exists-p "~/dev/agent-workspace-remote/agent-workspace-remote.el")
  (package! agent-workspace-remote
    :recipe (:local-repo "~/dev/agent-workspace-remote" :files (:defaults "bin"))))

;; Agent panel: an agent-shell session's running subagents and background
;; shells, a strip under its input and a panel of live views beside it
;; (config/agent-panel.el), its own package (github.com/fpaschos/
;; agent-panel), on agent-shell. From its working copy in ~/dev/agent-panel
;; where there's one (its changes, as they're made); else from GitHub, not
;; pinned: its latest commit (scripts/sync.sh updates it).
(if (file-directory-p "~/dev/agent-panel")
    (package! agent-panel
      :recipe (:local-repo "~/dev/agent-panel"))
  (package! agent-panel
    :recipe (:host github :repo "fpaschos/agent-panel")))

;; Beads: a git-backed issue tracker (bd, scripts/tools.sh) in Emacs: SPC o i
;; (config/beads.el). Pinned: config/beads.el mends beads.el for bd 1.x, the
;; commit it was checked with (tests/unit/test-beads.el); vui, its UI library,
;; the one it was checked with too.
(package! vui :recipe (:host github :repo "d12frosted/vui.el")
  :pin "a1231884a6bb7003c862f34c1e349899eb5cddea")
(package! beads :recipe (:host codeberg :repo "ctietze/beads.el" :files ("lisp/*.el"))
  :pin "f7ab243c3bd8c175a5bd9e68847d0d9b1b678735")

;; Mermaid diagrams: mermaid-mode for .mmd / .mermaid files (config/mermaid.el),
;; its compile commands through mmdc (scripts/tools.sh).
(package! mermaid-mode :pin "7ed552ccabd222b6e4a9251bac542da9f8ebcf3a")

;; Telegram: telega.el, a full client in Emacs (config/telegram.el). Pinned:
;; it needs one TDLib (at least its telega-tdlib-min-version, 1.8.66 at this
;; commit; its manual names 1.8.70), prebuilt and its telega-server built
;; against it by scripts/telega.sh (its pin: TELEGA_TDLIB, PREBUILT_TDLIB and
;; TDJSON_SHA256, how to get them in its comment): both move together, on
;; purpose. Its master, not its release branch (release-0.8.0, TDLib 1.8.0,
;; unchanged since 2022). What it needs (visual-fill-column, transient) comes
;; with it; its server/ and contrib/ (Org links, dired) too.
(package! telega :pin "9e2f2fc893595be7386cd305b43c7d90c7f182c6")

;; Voice input: whisper.el records (ffmpeg), runs whisper.cpp and puts the
;; text where recording started (config/voice.el). Not on MELPA. Pinned:
;; config/voice/ advises its internals (its model's file, its command, its
;; recording to cancel), checked with this commit. whisper.cpp itself is
;; scripts/whisper.sh's, in .whisper/: whisper.el never builds it here.
(package! whisper :recipe (:host github :repo "natrys/whisper.el")
  :pin "dfec03903fe57a99e9e1df3bb0d67395e7a53b8d")
