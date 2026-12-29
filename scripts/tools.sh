#!/usr/bin/env bash
# Everything this config and its init.el need outside Emacs: Doom's own tools,
# each enabled module's (language servers, formatters, linters), this
# config's (fonts, git-delta, ImageMagick...). Installed, or updated to their
# latest version when they are already (run it again to update).
#
#   scripts/tools.sh           install / update, then check
#   scripts/tools.sh --check   only check: what's there, what's missing, what's
#                              broken (a shared library it needs gone)
#
# What it installs is TOOLS below, one row per tool, read against init.el's
# doom! block (Emacs reads it, as Doom does): a row applies when its module is
# enabled (with its flag, if it names one). Every module init.el enables must
# be in TOOLS or NOTHING, and every +lsp module have its "+lsp" row: else the
# script fails, naming them, before installing anything (a language added to
# init.el needs its tools added here).
#
# Your coding agents' adapters (or CLIs) too: the agent config.el chooses
# (agent-shell-preferred-agent-config) and the others you use
# (+my/more-agents), read from CONFIG_EL (default: this config's config.el),
# then from .local/init.el beside it, whose values win. Or those AGENTS names
# instead, agent-shell's identifiers (AGENTS="claude-code codex gemini-cli";
# AGENTS= none).
#
# macOS: Homebrew; Linux: apt (Debian, Ubuntu) or dnf (Fedora), see
# scripts/os.sh. Emacs (31 or later) must be installed first: scripts/emacs.sh;
# without it, it fails, saying so. DRY_RUN=1 prints the commands instead.
# DOOM_INIT (default: this config's init.el) and EMACS (default: emacs, else
# macOS's Emacs.app) are what it reads the modules with.
set -euo pipefail
# shellcheck source=scripts/os.sh
. "$(dirname "$0")/os.sh"
# A command failing ends the script (set -e): said, with its line (its
# first, for one spanning several) and status, never silently (a run that
# stopped printing nothing, its exit status 1, was a mystery: doom-djc.55).
failed() {  # failed LINE STATUS (BASH_COMMAND: the command, in a trap)
  local command=${BASH_COMMAND%%$'\n'*}
  ui_error "tools.sh: line $1: \"$command\" failed (status $2)"
}
trap 'failed $LINENO $?' ERR

ROOT=$(cd "$(dirname "$0")/.." && pwd)
DOOM_INIT=${DOOM_INIT:-$ROOT/init.el}
CONFIG_EL=${CONFIG_EL:-$ROOT/config.el}
if [ -z "${EMACS:-}" ]; then
  EMACS=emacs
  if ! command -v emacs >/dev/null 2>&1 && [ -x /Applications/Emacs.app/Contents/MacOS/Emacs ]; then
    EMACS=/Applications/Emacs.app/Contents/MacOS/Emacs
  fi
fi
CHECK_ONLY=
case "${1:-}" in
  --check) CHECK_ONLY=1 ;;
  "") ;;
  *) ui_error "usage: $0 [--check]"; exit 2 ;;
esac

# ====== THE TOOLS ======

# One row per tool: WHEN | PROGRAM | MACOS | APT | DNF | WHAT FOR
#
# WHEN: doom (Doom itself), config (this config), a module of init.el,
#   ":CATEGORY MODULE" (when it's enabled) or ":CATEGORY MODULE +FLAG" (when
#   it's enabled with FLAG), or agent:ID, a coding agent agent-shell runs
#   (claude-code, codex...: when it's yours, or AGENTS names it).
# PROGRAM: what shows it's there, for the check: a command (a/b: either),
#   font:NAME, or node:NAME (a global npm package without a command: a
#   library node scripts use).
# MACOS, APT, DNF: how this system gets it, space-separated:
#   brew:NAME cask:NAME apt:NAME dnf:NAME   the system's packages (brew:USER/TAP/NAME: a tap's)
#   npm:NAME uv:NAME pipx:NAME              npm -g, uv tool, pipx
#   rustup:COMPONENT                        rustup's components
#   go:PACKAGE@VERSION                      go install (~/.local/bin); @latest: its newest release
#   release:PROGRAM                         its release's binary (~/.local/bin): its row in RELEASES
#   builtin                                 the system has it (Xcode's tools)
#   manual:WHERE                            no package: install it by hand
#   -                                       not needed on this system
TOOLS=(
  # Doom itself (`doom doctor')
  "doom              | git              | brew:git              | apt:git               | dnf:git                | Doom's packages, magit"
  "doom              | rg               | brew:ripgrep          | apt:ripgrep           | dnf:ripgrep            | file and project search, magit-todos"
  "doom              | fd/fdfind        | brew:fd               | apt:fd-find           | dnf:fd-find            | project files"
  "doom              | fc-list          | brew:fontconfig       | apt:fontconfig        | dnf:fontconfig         | Doom's font checks"

  # This config
  "config            | font:JetBrains Mono | cask:font-jetbrains-mono | apt:fonts-jetbrains-mono | dnf:jetbrains-mono-fonts | the font (config.el)"
  "config            | font:Symbols Nerd Font | cask:font-symbols-only-nerd-font | manual:M-x_nerd-icons-install-fonts | manual:M-x_nerd-icons-install-fonts | icons (nerd-icons)"
  "config            | delta            | brew:git-delta        | apt:git-delta         | dnf:git-delta          | magit's diffs (config/magit.el)"
  "config            | magick/convert   | brew:imagemagick      | apt:imagemagick       | dnf:ImageMagick        | images: crop; rotate, flip on Linux (config/image.el)"
  "config            | rsvg-convert     | brew:librsvg          | apt:librsvg2-bin      | dnf:librsvg2-tools     | project dashboards exported as PDFs (agent-ui-dashboards.el)"
  "config            | npm              | brew:node             | apt:nodejs apt:npm    | dnf:nodejs dnf:nodejs-npm | agents' adapters, npm's servers"
  "config            | bd               | brew:beads            | npm:@beads/bd         | npm:@beads/bd          | issues: Beads (config/beads.el)"
  "config            | node:mathjax-full | npm:mathjax-full     | npm:mathjax-full      | npm:mathjax-full       | formulas typeset: Agent UI's math (agent-ui-math.el)"
  "config            | mmdc             | npm:@mermaid-js/mermaid-cli | apt:unzip npm:@mermaid-js/mermaid-cli | dnf:unzip npm:@mermaid-js/mermaid-cli | Markdown printed to PDF (config/markdown/pdf.el), Mermaid diagrams drawn (config/mermaid.el)"
  "config            | python3          | builtin               | apt:python3           | dnf:python3            | treemacs's git status (config/treemacs.el), the leaks workflow's scan (.agent-workflow/scripts/leaks-scan.py)"
  "config            | xdg-open         | -                     | apt:xdg-utils         | dnf:xdg-utils          | other apps, the file manager (config/emacs/os.el)"
  "config            | lp               | -                     | apt:cups-client       | dnf:cups-client        | printing PDFs (config/emacs/os.el)"
  "config            | wl-copy          | -                     | apt:wl-clipboard      | dnf:wl-clipboard       | copying images, Wayland (config/emacs/os.el)"
  "config            | xclip            | -                     | apt:xclip             | dnf:xclip              | copying images, X11 (config/emacs/os.el)"
  "config            | mutool           | -                     | apt:mupdf-tools       | dnf:mupdf              | PDFs without xwidgets: DocView"
  # usql: one client for PostgreSQL, MySQL and SQLite. Homebrew's on macOS,
  # from its author's tap; its release's static build on Linux (RELEASES):
  # the other one needs a newer glibc than most distributions have.
  "config            | usql             | brew:xo/xo/usql       | apt:curl apt:bzip2 release:usql | dnf:curl dnf:bzip2 release:usql | databases: sessions and queries (config/database.el)"
  "config            | secret-tool      | -                     | apt:libsecret-tools   | dnf:libsecret          | database passwords from the keyring (config/database/password-command)"
  "config            | sqlite3          | builtin               | apt:sqlite3           | dnf:sqlite             | SQLite's shell: a database made and looked at by hand; the database tests' files (tests/unit/test-database.el)"
  # Telegram (config/telegram.el): telega's server, TDLib prebuilt and
  # telega-server built against it, by scripts/telega.sh (its own step, after
  # these: npm fetches TDLib, cc builds telega-server, with zlib through
  # pkg-config); ffmpeg plays and records voice and video notes, dwebp draws
  # stickers, qrencode the QR codes you log in and pair the bot with.
  "config            | pkg-config       | brew:pkgconf          | apt:pkg-config apt:zlib1g-dev | dnf:pkgconf-pkg-config dnf:zlib-devel | building telega-server: zlib (scripts/telega.sh)"
  "config            | cc               | builtin               | apt:build-essential   | dnf:gcc dnf:make       | building telega-server (scripts/telega.sh)"
  "config            | ffmpeg           | brew:ffmpeg           | apt:ffmpeg            | dnf:ffmpeg-free        | Telegram's voice and video notes (config/telegram.el)"
  "config            | dwebp            | brew:webp             | apt:webp              | dnf:libwebp-tools      | Telegram's stickers (config/telegram.el)"
  "config            | qrencode         | brew:qrencode         | apt:qrencode          | dnf:qrencode           | Telegram's login and its bot's pairing by QR code (config/telegram.el)"

  # Your coding agent (config/agent-shell.el): its ACP adapter, or its CLI
  # speaking ACP (agent-shell's *-acp-command). Claude Code logs in with its
  # own CLI, installed by its own installer (claude.ai/install.sh).
  "agent:claude-code | claude-agent-acp | npm:@agentclientprotocol/claude-agent-acp | npm:@agentclientprotocol/claude-agent-acp | npm:@agentclientprotocol/claude-agent-acp | Claude Code's adapter"
  "agent:codex       | codex-acp        | npm:@agentclientprotocol/codex-acp | npm:@agentclientprotocol/codex-acp | npm:@agentclientprotocol/codex-acp | Codex's adapter"
  "agent:gemini-cli  | gemini           | brew:gemini-cli       | npm:@google/gemini-cli | npm:@google/gemini-cli | Gemini CLI"
  "agent:opencode    | opencode         | brew:opencode         | npm:opencode-ai       | npm:opencode-ai        | OpenCode"
  "agent:qwen-code   | qwen             | npm:@qwen-code/qwen-code | npm:@qwen-code/qwen-code | npm:@qwen-code/qwen-code | Qwen Code"
  "agent:copilot     | copilot          | npm:@github/copilot   | npm:@github/copilot   | npm:@github/copilot    | GitHub Copilot's CLI"
  "agent:goose       | goose            | brew:block-goose-cli  | manual:github.com/block/goose/releases | manual:github.com/block/goose/releases | Goose"
  "agent:cursor      | agent            | manual:cursor.com/cli | manual:cursor.com/cli | manual:cursor.com/cli  | Cursor's agent"

  # :emacs, :checkers, :tools
  ":emacs dired      | gls              | brew:coreutils        | -                     | -                      | GNU ls for dired (macOS's lacks its options)"
  ":checkers spell   | aspell           | brew:aspell           | apt:aspell apt:aspell-en | dnf:aspell dnf:aspell-en | spelling (spell-fu reads aspell's words)"
  ":tools docker     | docker           | manual:docker.com     | manual:docker.com     | manual:docker.com      | docker.el"
  ":tools docker +lsp | docker-langserver | npm:dockerfile-language-server-nodejs | npm:dockerfile-language-server-nodejs | npm:dockerfile-language-server-nodejs | Dockerfile's server (it formats too)"
  ":tools lsp        | npm              | brew:node             | apt:nodejs apt:npm    | dnf:nodejs dnf:nodejs-npm | lsp-mode installs some servers with npm"
  ":tools lsp        | go               | brew:go               | apt:golang-go         | dnf:golang             | building sqls (go install)"
  # sqls at its newest release (a tag, not its main branch), as the tools here are.
  ":tools lsp        | sqls             | go:github.com/sqls-server/sqls@latest | apt:gcc go:github.com/sqls-server/sqls@latest | dnf:gcc go:github.com/sqls-server/sqls@latest | SQL's server: PostgreSQL, MySQL, SQLite (config/lsp/sql.el)"
  ":tools make       | make             | builtin               | apt:make              | dnf:make               | make tasks"
  ":tools tree-sitter | cc              | builtin               | apt:build-essential   | dnf:gcc dnf:gcc-c++    | building grammars (config/editor/tree-sitter.el)"

  # :email: notmuch indexes the mail, lieer (gmi) syncs each Google account
  # with it through Gmail's API, labels and tags both ways, and sends
  # (config/email.el). lieer's notmuch2 is built against notmuch's library:
  # its headers (Homebrew's, uv_tool on macOS; the -dev package on Linux).
  ":email notmuch    | notmuch          | brew:notmuch          | apt:notmuch           | dnf:notmuch            | mail: indexed, searched, tagged (config/email.el)"
  ":email notmuch    | gmi              | uv:lieer              | apt:libnotmuch-dev uv:lieer | dnf:notmuch-devel uv:lieer | Gmail synced and sent through, each account (config/email.el)"

  # :lang
  ":lang cc          | clang-format    | brew:clang-format     | apt:clang-format      | dnf:clang-tools-extra  | formatting C, C++"
  ":lang cc +lsp     | clangd           | builtin               | apt:clangd            | dnf:clang-tools-extra  | C/C++'s server"
  ":lang data        | xmllint          | builtin               | apt:libxml2-utils     | dnf:libxml2            | formatting XML"
  ":lang gdscript    | gdformat         | uv:gdtoolkit          | uv:gdtoolkit          | uv:gdtoolkit           | formatting GDScript"
  ":lang java        | javac            | brew:openjdk          | apt:default-jdk       | dnf:java-21-openjdk-devel | the JDK, OpenJDK (lsp-java's jdtls runs on it)"
  ":lang java        | clang-format     | brew:clang-format     | apt:clang-format      | dnf:clang-tools-extra  | formatting Java"
  ":lang javascript +lsp | tsc          | npm:typescript        | npm:typescript        | npm:typescript         | TypeScript 7: its tsc is the server (config/lsp/typescript.el)"
  ":lang javascript +lsp | vscode-eslint-language-server | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | ESLint's server"
  ":lang javascript  | prettier         | npm:prettier          | npm:prettier          | npm:prettier           | formatting (a project's own first)"
  ":lang json +lsp   | vscode-json-language-server | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | JSON's server"
  ":lang kotlin      | ktlint           | brew:ktlint           | manual:github.com/pinterest/ktlint/releases | manual:github.com/pinterest/ktlint/releases | linting Kotlin"
  ":lang kotlin +lsp | kotlin-lsp/kotlin-lsp.sh | cask:kotlin-lsp | manual:github.com/Kotlin/kotlin-lsp/releases | manual:github.com/Kotlin/kotlin-lsp/releases | JetBrains' server (config/lsp/kotlin.el)"
  ":lang lua +lsp    | lua-language-server | brew:lua-language-server | manual:github.com/LuaLS/lua-language-server/releases | manual:github.com/LuaLS/lua-language-server/releases | Lua's server (it formats too)"
  ":lang markdown    | pandoc           | brew:pandoc           | apt:pandoc            | dnf:pandoc             | the live preview (config/markdown.el)"
  ":lang markdown +lsp | marksman       | brew:marksman         | manual:github.com/artempyanykh/marksman/releases | manual:github.com/artempyanykh/marksman/releases | Markdown's server"
  ":lang python      | python3          | builtin               | apt:python3           | dnf:python3            | Python"
  ":lang python      | black            | uv:black              | uv:black              | uv:black               | formatting Python"
  ":lang python      | isort            | uv:isort              | uv:isort              | uv:isort               | sorting imports"
  ":lang python +uv  | uv               | brew:uv               | apt:pipx pipx:uv      | dnf:uv                 | uv (and uv's tools here)"
  ":lang python +lsp | basedpyright     | uv:basedpyright       | uv:basedpyright       | uv:basedpyright        | Python's server (config/lsp/python.el)"
  ":lang rest +jq    | jq               | brew:jq               | apt:jq                | dnf:jq                 | restclient's jq"
  ":lang rust        | cargo            | manual:rustup.rs      | manual:rustup.rs      | manual:rustup.rs       | Rust (rustup: its components below)"
  ":lang rust +lsp   | rust-analyzer    | rustup:rust-analyzer rustup:rustfmt rustup:clippy | rustup:rust-analyzer rustup:rustfmt rustup:clippy | rustup:rust-analyzer rustup:rustfmt rustup:clippy | Rust's server, formatting, clippy on save"
  ":lang sh          | shellcheck       | brew:shellcheck       | apt:shellcheck        | dnf:ShellCheck         | linting shell scripts"
  ":lang sh          | shfmt            | brew:shfmt            | apt:shfmt             | dnf:shfmt              | formatting shell scripts"
  ":lang sh +lsp     | bash-language-server | npm:bash-language-server | npm:bash-language-server | npm:bash-language-server | shell's server"
  ":lang web         | js-beautify      | npm:js-beautify       | npm:js-beautify       | npm:js-beautify        | formatting HTML, CSS"
  ":lang web         | tidy             | brew:tidy-html5       | apt:tidy              | dnf:tidy               | formatting HTML"
  ":lang web         | stylelint        | npm:stylelint         | npm:stylelint         | npm:stylelint          | linting CSS"
  ":lang web         | prettier         | npm:prettier          | npm:prettier          | npm:prettier           | formatting (a project's own first)"
  ":lang web +lsp    | vscode-html-language-server | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | npm:vscode-langservers-extracted | HTML's and CSS's servers"
  ":lang yaml +lsp   | yaml-language-server | npm:yaml-language-server | npm:yaml-language-server | npm:yaml-language-server | YAML's server"
)

# The release binaries (release:PROGRAM, Linux's), each pinned:
# PROGRAM | VERSION (as PROGRAM --version says it) | URL | FILE (in the
# archive) | AMD64'S SHA256 | ARM64'S SHA256
# {version} and {arch} (amd64, arm64) in URL stand for this one's. Upgraded
# on purpose, its changelog read: the version and both sha256 (GitHub shows
# each asset's on the release's page).
RELEASES=(
  # From v0.22.1: the first with password_command, which the databases'
  # passwords need.
  "usql | 0.22.1 | https://github.com/xo/usql/releases/download/v{version}/usql_static-{version}-linux-{arch}.tar.bz2 | usql_static | 248b6e7f4cc5b10944f455bb31de2b2497cded354358ad297e53eb5de61fb3c1 | 7a16ab8b42e327d89dfca5a179a20794a4f17ebcfe4f89dc914b39abde869b1e"
)

# Modules (and +lsp flags) that need nothing outside Emacs, or nothing more
# than TOOLS already has: they pass the check too.
NOTHING=(
  ":completion corfu" ":completion vertico"            # vertico: Doom's rg
  ":ui doom" ":ui dashboard" ":ui doom-quit" ":ui hl-todo" ":ui indent-guides"
  ":ui ligatures" ":ui modeline" ":ui ophints" ":ui popup" ":ui smooth-scroll"
  ":ui treemacs" ":ui treemacs +lsp" ":ui vc-gutter" ":ui vi-tilde-fringe"
  ":ui window-select" ":ui workspaces"
  ":editor evil" ":editor file-templates" ":editor fold" ":editor multiple-cursors"
  ":editor snippets" ":editor whitespace" ":editor word-wrap"
  ":editor format" ":editor format +lsp"               # each language's formatter is its row
  ":emacs electric" ":emacs ibuffer" ":emacs tramp" ":emacs undo" ":emacs vc"
  ":term ghostel"                                       # its native module: ghostel downloads it
  ":checkers syntax"                                    # each language's linter is its row
  ":tools debugger" ":tools debugger +lsp"              # adapters per language: M-x dap-*-setup
  ":tools editorconfig" ":tools eval" ":tools lookup" ":tools magit"
  ":os tty"
  ":lang emacs-lisp" ":lang org"
  ":lang gdscript +lsp"                                 # Godot's editor is the server, while open
  ":lang java +lsp"                                     # lsp-java downloads jdtls itself
  ":app calendar"                                       # calfw draws Org's agenda, in Emacs
  ":config default"
)

# ====== INIT.EL'S MODULES ======

# Emacs first: it reads init.el, and the tools are for it.
if ! command -v "$EMACS" >/dev/null 2>&1; then
  ui_error "tools.sh: Emacs isn't installed: run scripts/emacs.sh first (it installs Emacs and Doom)"
  exit 1
fi
# Its version; none: what Emacs said instead (its stderr), shown.
emacs_err=$(mktemp)
EMACS_MAJOR=$("$EMACS" --batch -Q --eval '(princ emacs-major-version)' 2>"$emacs_err" || true)
if [ -z "$EMACS_MAJOR" ]; then
  ui_error "tools.sh: Emacs ($EMACS) doesn't run: run scripts/emacs.sh first"
  tail -5 "$emacs_err" | sed 's/^/  /' >&2
  rm -f "$emacs_err"
  exit 1
fi
rm -f "$emacs_err"
if [ "$EMACS_MAJOR" -lt 31 ]; then
  ui_error "tools.sh: Emacs ${EMACS_MAJOR:-?} is older than this config needs (31): run scripts/emacs.sh first"
  exit 1
fi

# "CATEGORY MODULE FLAGS..." per enabled module of init.el's doom! block (its
# :if forms left out); Emacs reads it, as Doom does.
MODULES=$("$EMACS" --batch -Q --eval '
(let ((form nil) (category nil))
  (with-temp-buffer
    (insert-file-contents (car command-line-args-left))
    (goto-char (point-min))
    (while (and (not form) (ignore-errors (setq form (read (current-buffer)))))
      (unless (eq (car-safe form) (quote doom!)) (setq form nil))))
  (dolist (item (cdr form))
    (cond ((keywordp item) (setq category item))
          ((symbolp item) (princ (format "%s %s\n" category item)))
          ((and (consp item) (symbolp (car item)) (not (keywordp (car item))))
           (princ (format "%s %s %s\n" category (car item)
                          (mapconcat (function symbol-name) (cdr item) " ")))))))' \
  "$DOOM_INIT")
# None (no doom! block, an empty one, or Emacs couldn't read it: what it said
# is above): said. Unchecked, `grep -c' below counted no line and set -e
# ended the script there, printing nothing.
if [ -z "$MODULES" ]; then
  ui_error "tools.sh: no modules read from $DOOM_INIT: no doom! block in it, an empty one, or Emacs couldn't read it"
  exit 1
fi

# The matching below is bash alone, no subshell or program per row: a
# dry run took 13-20 s when it ran one per row and module.

# trim VAR STRING: VAR set to STRING without the spaces around it.
trim() {
  local s=$2
  s=${s#"${s%%[![:space:]]*}"}
  printf -v "$1" '%s' "${s%"${s##*[![:space:]]}"}"
}

# What init.el enables, as WHENs between bars: "|:lang cc|:lang cc +lsp|...",
# a module alone and with each of its flags.
ENABLED="|"
while read -r category module flags; do
  [ -n "$module" ] || continue
  ENABLED="$ENABLED$category $module|"
  for flag in $flags; do
    ENABLED="$ENABLED$category $module $flag|"
  done
done <<<"$MODULES"

# setting VARIABLE: the agents VARIABLE names, between spaces, as its last
# `(setq VARIABLE 'ID)' or `(setq VARIABLE '(ID ID...))' says, each on a line
# of its own: config.el's, or .local/init.el's, loaded after it. nil: none.
setting() {
  local file value found=
  for file in "$CONFIG_EL" "$(dirname "$CONFIG_EL")/.local/init.el"; do
    [ -r "$file" ] || continue
    value=$(sed -n "s|^(setq $1 '*(*\([a-z0-9 -]*\)).*|=\1|p" "$file" | tail -1)
    [ -z "$value" ] || found=${value#=}
  done
  [ "$found" != nil ] || found=
  printf '%s' "$found"
}

# Your agents: AGENTS, else the one you chose and the others you use.
if [ -z "${AGENTS+set}" ]; then
  AGENTS="$(setting agent-shell-preferred-agent-config) $(setting +my/more-agents)"
fi

# enabled WHEN: does WHEN (doom, config, ":CATEGORY MODULE [+FLAG]",
# agent:ID) apply?
enabled() {
  case "$1" in doom|config) return 0 ;; esac
  case "$1" in
    agent:*) case " $AGENTS " in *" ${1#agent:} "*) return 0 ;; esac; return 1 ;;
  esac
  case "$ENABLED" in *"|$1|"*) return 0 ;; esac
  return 1
}

# TOOLS's and NOTHING's WHENs, between bars, as `enabled' reads init.el's.
LISTED="|"
for row in "${TOOLS[@]}" "${NOTHING[@]}"; do
  trim when "${row%%|*}"
  LISTED="$LISTED$when|"
done

# listed CATEGORY MODULE [FLAG]: is it in TOOLS's or NOTHING's WHENs (the
# module alone: any of its rows, flagged or not)?
listed() {
  local want="$1 $2${3:+ $3}"
  case "$LISTED" in *"|$want|"*) return 0 ;; esac
  if [ -z "${3:-}" ]; then
    case "$LISTED" in *"|$want +"*) return 0 ;; esac
  fi
  return 1
}

# ====== VALIDATION ======

# Every enabled module has its row(s), every +lsp module its +lsp row.
problems=()
while read -r category module flags; do
  [ -n "$module" ] || continue
  listed "$category" "$module" ||
    problems+=("$category $module: no row in TOOLS or NOTHING (what it needs outside Emacs)")
  case " ${flags:-} " in
    *" +lsp "*)
      listed "$category" "$module" +lsp ||
        problems+=("$category $module +lsp: no \"$category $module +lsp\" row (its language server)") ;;
  esac
done <<<"$MODULES"
if [ ${#problems[@]} -gt 0 ]; then
  ui_error "tools.sh: init.el enables modules this script doesn't know; add them to TOOLS (or NOTHING):"
  for problem in "${problems[@]}"; do
    printf '  %s\n' "$problem" >&2
  done
  exit 2
fi

# An agent named with no row: said; agent-shell says how to install it.
for agent in $AGENTS; do
  case "$LISTED" in
    *"|agent:$agent|"*) ;;
    *) ui_warn "agent $agent: no row in TOOLS: install it as agent-shell says (M-x agent-shell, then pick it)" ;;
  esac
done

# ====== WHAT APPLIES HERE ======

case "$OS" in
  macos) column=3 ;;
  apt|linux) column=4 ;;
  dnf) column=5 ;;
  *) ui_error "tools.sh: unknown system ($(uname -s))"; exit 1 ;;
esac

# Per installer, what to install; the rows that apply here.
BREW=() CASK=() SYSTEM=() PIPX=() RUSTUP=() NPM=() UV=() GO=() RELEASE=() APPLIES=()

for row in "${TOOLS[@]}"; do
  IFS='|' read -r when program macos apt dnf why <<<"$row"
  trim when "$when"
  enabled "$when" || continue
  case $column in 3) cell=$macos ;; 4) cell=$apt ;; 5) cell=$dnf ;; esac
  trim cell "$cell"
  [ "$cell" = - ] && continue
  trim program "$program"
  trim why "$why"
  APPLIES+=("$program|$cell|$why")
  for spec in $cell; do
    case "$spec" in
      brew:*) BREW+=("${spec#*:}") ;;
      cask:*) CASK+=("${spec#*:}") ;;
      apt:*|dnf:*) SYSTEM+=("${spec#*:}") ;;
      pipx:*) PIPX+=("${spec#*:}") ;;
      rustup:*) RUSTUP+=("${spec#*:}") ;;
      npm:*) NPM+=("${spec#*:}") ;;
      uv:*) UV+=("${spec#*:}") ;;
      go:*) GO+=("${spec#*:}") ;;
      release:*) RELEASE+=("${spec#*:}") ;;
      builtin|manual:*) ;;
      *) ui_error "tools.sh: bad installer \"$spec\" in TOOLS ($program)"; exit 2 ;;
    esac
  done
done

# Each once (rows share packages: web, json and javascript's servers), in the
# order first named; none empty. A pipeline, its writes in its own processes:
# the loop that wrote each name from $(...) itself, while a <(...) child of
# that same shell ended, had its printf cut by the SIGCHLD ("write error:
# Interrupted system call"), and set -e stopped the script (a test, at times).
once() {
  printf '%s\n' "$@" | awk 'NF && !seen[$0]++'
}
dedupe() { # dedupe ARRAY: its values, each once (word list)
  case "$1" in
    BREW) once ${BREW[@]+"${BREW[@]}"} ;;
    CASK) once ${CASK[@]+"${CASK[@]}"} ;;
    SYSTEM) once ${SYSTEM[@]+"${SYSTEM[@]}"} ;;
    PIPX) once ${PIPX[@]+"${PIPX[@]}"} ;;
    RUSTUP) once ${RUSTUP[@]+"${RUSTUP[@]}"} ;;
    NPM) once ${NPM[@]+"${NPM[@]}"} ;;
    UV) once ${UV[@]+"${UV[@]}"} ;;
    GO) once ${GO[@]+"${GO[@]}"} ;;
  esac
}
# shellcheck disable=SC2207  # package names: no spaces
{
  BREW=($(dedupe BREW)) CASK=($(dedupe CASK)) SYSTEM=($(dedupe SYSTEM)) PIPX=($(dedupe PIPX))
  RUSTUP=($(dedupe RUSTUP)) NPM=($(dedupe NPM)) UV=($(dedupe UV)) GO=($(dedupe GO))
}

# ====== INSTALL OR UPDATE ======

# release PROGRAM: its release's binary (its row in RELEASES), unless this
# version is there already.
release() {
  local program=$1 row name version url file amd64 arm64 arch sha256 padded
  for row in "${RELEASES[@]}"; do
    IFS='|' read -r name version url file amd64 arm64 <<<"$row"
    trim name "$name"
    [ "$name" = "$program" ] && break
  done
  if [ "$name" != "$program" ]; then
    ui_error "tools.sh: no \"$program\" row in RELEASES"
    exit 2
  fi
  trim version "$version"; trim url "$url"; trim file "$file"
  case "${ARCH:-$(uname -m)}" in
    x86_64|amd64) arch=amd64; trim sha256 "$amd64" ;;
    aarch64|arm64) arch=arm64; trim sha256 "$arm64" ;;
    *)
      ui_fail "$program: no release for ${ARCH:-$(uname -m)}"
      OS_SKIPPED+=("$program (its release)")
      return 0 ;;
  esac
  url=${url//\{version\}/$version}
  url=${url//\{arch\}/$arch}
  printf -v padded '%-30s' "$program $version"
  if [ "$("$HOME/.local/bin/$program" --version 2>/dev/null || true)" = "$program $version" ]; then
    ui_ok "$padded $(ui_dim 'up to date')"
  elif release_install "$program" "$url" "$sha256" "$file"; then
    ui_ok "$padded $(ui_green installed)"
  else
    ui_fail "$program: couldn't install it"
    OS_SKIPPED+=("$program ($url)")
  fi
}

# usql_old_build: the usql this script built before Homebrew's had
# password_command (go install, into ~/.local/bin), removed once Homebrew's
# is there: left, it's the one run where ~/.local/bin comes first on PATH.
# Only that build ("0.0.0-dev"): another there is yours.
usql_old_build() {
  local old=$HOME/.local/bin/usql prefix
  [ -x "$old" ] || return 0
  prefix=${HOMEBREW_PREFIX:-$(brew --prefix 2>/dev/null || true)}
  [ -n "$prefix" ] && [ -x "$prefix/bin/usql" ] || return 0
  [ "$("$old" --version 2>/dev/null || true)" = "usql 0.0.0-dev" ] || return 0
  run rm -f "$old"
  ui_ok "$(printf '%-30s' usql) $(ui_dim "the old build in ~/.local/bin removed: Homebrew's now")"
}

# mmdc_browser: mermaid-cli's headless Chrome. puppeteer downloads it as it's
# installed, unless npm runs no install scripts (npm 11 runs only those
# allowed): downloaded here, by mermaid-cli's own puppeteer (there already:
# left as it is). It unzips it with unzip (TOOLS has it): without it, the
# download was left unfinished, its folder there, its program not, and later
# ones gave up on it: removed, downloaded again. Then, on Debian-likes, the
# system's libraries it needs, as its download lists them (deb.deps, which
# puppeteer's own --install-deps reads; a desktop has most of them). Linux on
# ARM has no build of it: the system's chromium instead (config/mermaid.el
# runs mmdc with it there). ARCH (default: uname -m) says which machine.
mmdc_browser() {
  case " ${NPM[*]} " in *" @mermaid-js/mermaid-cli"*) ;; *) return 0 ;; esac
  case "$OS:${ARCH:-$(uname -m)}" in
    apt:aarch64|apt:arm64|dnf:aarch64|dnf:arm64)
      local install=(apt-get install -y -q chromium)
      [ "$OS" = dnf ] && install=(dnf install -y -q chromium)
      if run $SUDO "${install[@]}"; then
        ui_ok "mmdc's browser: chromium (Chrome's headless shell has no Linux ARM build)"
      else
        ui_fail "mmdc's browser: chromium not installed"
        OS_SKIPPED+=("chromium (mmdc's browser)")
      fi
      return 0 ;;
  esac
  local puppeteer cache deps
  puppeteer="$(npm root -g 2>/dev/null || true)/@mermaid-js/mermaid-cli/node_modules/.bin/puppeteer"
  if [ -z "${DRY_RUN:-}" ] && [ ! -x "$puppeteer" ]; then
    return 0
  fi
  cache=${PUPPETEER_CACHE_DIR:-$HOME/.cache/puppeteer}/chrome-headless-shell
  if quiet "$puppeteer" browsers install chrome-headless-shell ||
      { [ -z "${DRY_RUN:-}" ] && rm -rf "$cache" &&
          quiet "$puppeteer" browsers install chrome-headless-shell; }; then
    ui_ok "mmdc's browser (Chrome's headless shell)"
  else
    ui_fail "mmdc's browser: puppeteer browsers install failed"
    OS_SKIPPED+=("chrome-headless-shell (mmdc's browser)")
    return 0
  fi
  [ "$OS" = apt ] || return 0
  # No download there (a dry run, a cache elsewhere): find fails, and with
  # pipefail the script ended there, saying nothing (exit 1).
  deps=$(find "$cache" -name deb.deps 2>/dev/null | head -1 || true)
  [ -n "$deps" ] || return 0
  if run $SUDO apt-get satisfy -y -q --no-install-recommends "$(paste -sd, "$deps")"; then
    ui_ok "mmdc's browser's libraries"
  else
    ui_fail "mmdc's browser's libraries: apt-get satisfy failed"
    OS_SKIPPED+=("$(paste -sd, "$deps") (mmdc's browser's libraries)")
  fi
}

modules=$(grep -c . <<<"$MODULES")
ui_step "init.el: $modules modules, every one known $(ui_dim "($OS${DRY_RUN:+, dry run})")"

if [ -z "$CHECK_ONLY" ]; then
  case "$OS" in
    macos)
      if [ ${#BREW[@]} -gt 0 ]; then
        echo; ui_step "Homebrew $(ui_dim "(${#BREW[@]} packages)")"
        brew_latest "${BREW[@]}"
        usql_old_build
      fi
      if [ ${#CASK[@]} -gt 0 ]; then
        echo; ui_step "Homebrew casks $(ui_dim "(${#CASK[@]})")"
        brew_latest --cask "${CASK[@]}"
      fi ;;
    apt)
      echo; ui_step "apt $(ui_dim "(${#SYSTEM[@]} packages)")"
      pkg_update
      if [ ${#SYSTEM[@]} -gt 0 ]; then
        if run $SUDO apt-get install -y -q "${SYSTEM[@]}"; then
          ui_ok "${#SYSTEM[@]} packages installed or upgraded"
        else
          ui_fail "apt-get install failed"
          OS_SKIPPED+=("${SYSTEM[*]}")
        fi
      fi ;;
    dnf)
      if [ ${#SYSTEM[@]} -gt 0 ]; then
        echo; ui_step "dnf $(ui_dim "(${#SYSTEM[@]} packages)")"
        if run $SUDO dnf install -y -q "${SYSTEM[@]}" && run $SUDO dnf upgrade -y -q "${SYSTEM[@]}"; then
          ui_ok "${#SYSTEM[@]} packages installed or upgraded"
        else
          ui_fail "dnf install failed"
          OS_SKIPPED+=("${SYSTEM[*]}")
        fi
      fi ;;
    linux)
      [ ${#SYSTEM[@]} -gt 0 ] && manual "your distribution's packages: ${SYSTEM[*]}" ;;
  esac

  if [ ${#PIPX[@]} -gt 0 ]; then
    echo; ui_step "pipx $(ui_dim "(${#PIPX[@]})")"
    for tool in "${PIPX[@]}"; do
      if run pipx upgrade "$tool" 2>/dev/null || run pipx install "$tool"; then
        ui_ok "$tool"
      else
        ui_fail "$tool: couldn't install it"
        OS_SKIPPED+=("$tool (pipx)")
      fi
    done
    export PATH="$HOME/.local/bin:$PATH"
  fi

  if [ ${#RUSTUP[@]} -gt 0 ]; then
    echo; ui_step "rustup $(ui_dim "(${#RUSTUP[@]} components)")"
    if command -v rustup >/dev/null 2>&1 || [ -n "${DRY_RUN:-}" ]; then
      if run rustup component add "${RUSTUP[@]}"; then
        ui_ok "$(printf '%-30s' "${RUSTUP[*]}") $(ui_dim installed)"
      else
        ui_fail "rustup component add failed"
        OS_SKIPPED+=("${RUSTUP[*]} (rustup)")
      fi
      run rustup update || ui_warn "rustup update failed"
    else
      ui_warn "no rustup"
      manual "rustup (rustup.rs), then: rustup component add ${RUSTUP[*]}"
    fi
  fi

  if [ ${#NPM[@]} -gt 0 ]; then
    echo; ui_step "npm $(ui_dim "(${#NPM[@]} packages)")"
    if npm_global "${NPM[@]}"; then
      ui_ok "${#NPM[@]} packages, at their latest"
      mmdc_browser
    else
      ui_fail "npm install failed"
      OS_SKIPPED+=("${NPM[*]} (npm)")
    fi
  fi

  if [ ${#UV[@]} -gt 0 ]; then
    echo; ui_step "uv $(ui_dim "(${#UV[@]} tools)")"
    for tool in "${UV[@]}"; do
      if uv_tool "$tool"; then
        ui_ok "$(printf '%-30s' "$tool") $(ui_dim 'at its latest')"
      else
        ui_fail "$tool: uv tool install failed"
        OS_SKIPPED+=("$tool (uv)")
      fi
    done
  fi

  # Last: Go itself comes with the system's packages above.
  if [ ${#GO[@]} -gt 0 ]; then
    echo; ui_step "go install $(ui_dim "(${#GO[@]} tools, into ~/.local/bin)")"
    for tool in "${GO[@]}"; do
      if go_install "$tool"; then
        version=${tool##*@}
        [ "$version" = latest ] && version='at its latest'
        ui_ok "$(printf '%-30s' "${tool%@*}") $(ui_dim "$version")"
      else
        ui_fail "$tool: go install failed"
        OS_SKIPPED+=("$tool (go)")
      fi
    done
  fi

  if [ ${#RELEASE[@]} -gt 0 ]; then
    echo; ui_step "Release binaries $(ui_dim "(${#RELEASE[@]}, into ~/.local/bin)")"
    for tool in "${RELEASE[@]}"; do release "$tool"; done
  fi

  # Last: telega's server (scripts/telega.sh), with npm and cc from above.
  echo
  if ! "$ROOT/scripts/telega.sh"; then
    OS_SKIPPED+=("telega-server (scripts/telega.sh)")
  fi
fi

# ====== CHECK ======

# found PROGRAM: a command (a/b: either), font:NAME, or node:NAME.
found() {
  local program=$1 alternative
  case "$program" in
    node:*)
      local root
      root=$(npm root -g 2>/dev/null) && [ -n "$root" ] && [ -d "$root/${program#node:}" ] ;;
    font:*)
      local name=${program#font:}
      # grep reads all (not -q): an early exit would kill fc-list, failing the
      # pipeline (pipefail).
      if command -v fc-list >/dev/null 2>&1; then
        fc-list : family | grep -i "$name" >/dev/null
      else
        find ~/Library/Fonts /Library/Fonts -maxdepth 1 2>/dev/null | tr -d ' ' | grep -i "${name// /}" >/dev/null
      fi ;;
    *)
      for alternative in ${program//\// }; do
        command -v "$alternative" >/dev/null 2>&1 && return 0
      done
      return 1 ;;
  esac
}

# A tool found may still not start: a shared library it needs is gone.
# Homebrew upgraded the library without what was built against it (llhttp
# 9.5, libgit2 still wanting 9.4's: delta there, but dying as it starts,
# magit's diffs empty). Read, never run (a tool run could wait, or do
# something): macOS's otool -L, each Homebrew library followed for its own
# (the system's are in dyld's cache, not on disk: skipped); Linux's ldd,
# which follows them itself.
#
# libraries_missing PROGRAM: what PROGRAM (a command, a/b: the one found)
# needs and isn't there, in BROKEN: "LIBRARY (FILE's)", comma separated.
# Each library followed once a run: those seen (being followed, or done),
# those with nothing missing under them, and those with something (a line
# each: LIBRARY, a tab, what's missing under it, for another tool using it).
LIBRARIES_SEEN=" " LIBRARIES_FINE=" " LIBRARIES_BAD=$'\n'
libraries_missing() {
  local alternative file=
  BROKEN=
  for alternative in ${1//\// }; do
    file=$(command -v "$alternative" 2>/dev/null) && break
  done
  [ -n "$file" ] || return 0
  if [ "$OS" = macos ]; then
    command -v otool >/dev/null 2>&1 && dylibs_missing "$file"
  elif command -v ldd >/dev/null 2>&1; then
    local library
    for library in $(ldd "$file" 2>/dev/null | awk '/not found/ {print $1}' || true); do
      BROKEN="${BROKEN:+$BROKEN, }$library"
    done
  fi
  return 0
}

# dylibs_missing FILE: FILE's libraries (macOS) missing, theirs too, added
# to BROKEN.
dylibs_missing() {
  local file=$1 library before=$BROKEN known added
  LIBRARIES_SEEN="$LIBRARIES_SEEN$file "
  # Its first line names it; an architecture's ("FILE (architecture
  # arm64):") ends with a colon. A library's first is its own name.
  for library in $(otool -L "$file" 2>/dev/null | tail -n +2 | awk '!/:$/ {print $1}' || true); do
    case "$library" in @*|/usr/lib/*|/System/*) continue ;; esac
    case "$LIBRARIES_FINE" in *" $library "*) continue ;; esac
    case "$LIBRARIES_BAD" in
      *$'\n'"$library"$'\t'*)
        known=${LIBRARIES_BAD#*$'\n'"$library"$'\t'}
        BROKEN="${BROKEN:+$BROKEN, }${known%%$'\n'*}"
        continue ;;
    esac
    # Being followed (its own name, a cycle): nothing more there.
    case "$LIBRARIES_SEEN" in *" $library "*) continue ;; esac
    if [ -e "$library" ]; then
      dylibs_missing "$library"
    else
      BROKEN="${BROKEN:+$BROKEN, }${library##*/} (${file##*/}'s)"
    fi
  done
  if [ "$BROKEN" = "$before" ]; then
    LIBRARIES_FINE="$LIBRARIES_FINE$file "
  else
    added=${BROKEN#"$before"}
    LIBRARIES_BAD="$LIBRARIES_BAD$file"$'\t'"${added#, }"$'\n'
  fi
  return 0
}

echo
ui_step "Checking"
missing=0 present=0 broken=0
checked=" "
for entry in "${APPLIES[@]}"; do
  IFS='|' read -r program cell why <<<"$entry"
  # Each program once (rows share some: npm, python3, prettier...).
  case "$checked" in *" $program "*) continue ;; esac
  checked="$checked$program "
  printf -v padded '%-30s' "$program"
  BROKEN=
  case "$program" in node:*|font:*) ;; *) found "$program" && libraries_missing "$program" ;; esac
  if [ -n "$BROKEN" ]; then
    broken=$((broken + 1))
    ui_fail "$padded $why $(ui_red "broken: $BROKEN missing")"
  elif found "$program"; then
    present=$((present + 1))
    ui_ok "$padded $(ui_dim "$why")"
  else
    missing=$((missing + 1))
    case "$cell" in
      *manual:*) how=" (by hand: $(sed -E 's/.*manual:([^ ]*).*/\1/; s/_/ /g' <<<"$cell"))" ;;
      *) how= ;;
    esac
    ui_fail "$padded $why$how $(ui_red missing)"
  fi
done

# telega's server: scripts/telega.sh checks it (its line as theirs).
if "$ROOT/scripts/telega.sh" --check; then
  present=$((present + 1))
else
  missing=$((missing + 1))
fi

os_summary
if [ "$broken" -gt 0 ]; then
  echo
  ui_step "Broken tools"
  if [ "$OS" = macos ]; then
    ui_info "Homebrew upgraded a library they use, not what was built against it."
    ui_info "scripts/tools.sh upgrades what's outdated, their dependencies too; else: brew reinstall FORMULA."
  else
    ui_info "A library they use is gone: reinstall their packages (or what provides the library)."
  fi
fi
echo
total=$((present + missing + broken))
if [ "$missing" -gt 0 ] && [ "$broken" -gt 0 ]; then
  ui_step "$(ui_yellow "⚠ $missing of $total tools missing, $broken broken") (see above)"
elif [ "$missing" -gt 0 ]; then
  ui_step "$(ui_yellow "⚠ $missing of $total tools missing") (see above)"
elif [ "$broken" -gt 0 ]; then
  ui_step "$(ui_yellow "⚠ $broken of $total tools broken") (see above)"
else
  ui_step "$(ui_green "✔ All $present tools are there")"
fi
