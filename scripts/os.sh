#!/usr/bin/env bash
# Sourced by the installers (emacs.sh, tools.sh): which system this is and
# how it installs packages; their output's look (scripts/ui.sh). Run again,
# they update: a package installed already is upgraded to its latest version.
#
#   macOS               Homebrew
#   Debian, Ubuntu      apt (sudo)
#   Fedora              dnf (sudo)
#   another Linux       the packages are listed, to install by hand
#
# DRY_RUN=1 shows what would run instead of running it. OS=macos|apt|dnf
# picks the system (tests/unit/test-tools-script.el).

# shellcheck source=scripts/ui.sh
. "$(dirname "${BASH_SOURCE[0]}")/ui.sh"

case "${OS:-$(uname -s)}" in
  macos|apt|dnf|linux) ;;
  Darwin) OS=macos ;;
  Linux)
    if command -v apt-get >/dev/null 2>&1; then OS=apt
    elif command -v dnf >/dev/null 2>&1; then OS=dnf
    else OS=linux
    fi ;;
  *) OS=unknown ;;
esac

# Root (a container) needs no sudo.
SUDO=sudo
[ "$(id -u)" -eq 0 ] && SUDO=

# What couldn't be installed, said at the end (`os_summary').
OS_SKIPPED=()

# run CMD...: show it ($ CMD), then run it (DRY_RUN=1: only show it).
run() {
  ui_cmd "$*"
  [ -n "${DRY_RUN:-}" ] || "$@"
}

# quiet CMD...: show it, run it with its output kept back: shown (its end)
# only if it fails.
quiet() {
  local output
  ui_cmd "$*"
  [ -z "${DRY_RUN:-}" ] || return 0
  if output=$("$@" 2>&1); then
    return 0
  fi
  printf '%s\n' "$output" | tail -8 | sed 's/^/      /'
  return 1
}

# brew_latest [--cask] NAME...: each installed if it isn't, upgraded if it's
# outdated, else said to be up to date (Homebrew asked once what's installed
# and what's outdated). A tap's by its full name (USER/TAP/NAME), which taps
# and trusts it (that formula alone). Formulae: first, their installed
# dependencies that are outdated upgraded too, each said to be one. A
# failure is noted (`os_summary'), not fatal.
brew_latest() {
  local cask=() name short installed outdated padded installed_tools=() dependency
  if [ "${1:-}" = --cask ]; then
    cask=(--cask)
    shift
  fi
  # A line each, between newlines: a name matched without a grep each. A
  # tap's formula: `brew list' gives its short name, `brew outdated' its full.
  installed=$'\n'$(brew list ${cask[@]+"${cask[@]}"} -1 2>/dev/null || true)$'\n'
  outdated=$'\n'$(brew outdated ${cask[@]+"${cask[@]}"} --quiet 2>/dev/null || true)$'\n'
  # A tool up to date breaks when a library it uses moves on without it:
  # llhttp upgraded, libgit2 still built against the old one, so delta
  # didn't start (magit's diffs empty) though git-delta was "up to date".
  # Homebrew upgrades a formula's dependencies only with the formula.
  # Not `brew deps --installed': it leaves out a dependency whose latest
  # version isn't installed, the outdated ones. What's outdated is
  # installed already: the match with it is enough.
  if [ ${#cask[@]} -eq 0 ]; then
    for name in "$@"; do
      [[ "$installed" == *$'\n'"${name##*/}"$'\n'* ]] && installed_tools+=("$name")
    done
    if [ ${#installed_tools[@]} -gt 0 ]; then
      for dependency in $(brew deps --union --formula "${installed_tools[@]}" 2>/dev/null || true); do
        [[ "$outdated" == *$'\n'"$dependency"$'\n'* ]] || continue
        # One of the tools: upgraded below, as itself.
        [[ " $* " == *" $dependency "* ]] && continue
        printf -v padded '%-30s' "$dependency"
        if run brew upgrade "$dependency"; then
          ui_ok "$padded $(ui_green upgraded) $(ui_dim '(a dependency)')"
        else
          ui_fail "$dependency: couldn't upgrade it (a dependency)"
          OS_SKIPPED+=("$dependency (brew upgrade)")
        fi
      done
    fi
  fi
  for name in "$@"; do
    short=${name##*/}
    printf -v padded '%-30s' "$name"
    if [[ "$installed" != *$'\n'"$short"$'\n'* ]]; then
      if run brew install ${cask[@]+"${cask[@]}"} "$name"; then
        ui_ok "$padded $(ui_green installed)"
      else
        ui_fail "$name: couldn't install it"
        OS_SKIPPED+=("$name")
      fi
    elif [[ "$outdated" == *$'\n'"$name"$'\n'* || "$outdated" == *$'\n'"$short"$'\n'* ]]; then
      if run brew upgrade ${cask[@]+"${cask[@]}"} "$name"; then
        ui_ok "$padded $(ui_green upgraded)"
      else
        ui_fail "$name: couldn't upgrade it"
        OS_SKIPPED+=("$name")
      fi
    else
      ui_ok "$padded $(ui_dim 'up to date')"
    fi
  done
}

# pkg_update: refresh apt's package lists (once per script).
pkg_update() {
  [ "$OS" = apt ] && run $SUDO apt-get update -q
  return 0
}

# manual WHAT: something to install by hand, said at the end.
manual() {
  OS_SKIPPED+=("$*")
}

# npm_global PACKAGE...: npm install -g, each at its latest version (installed
# already: upgraded). On Linux, where npm's global folder is root's
# (/usr/local), into ~/.local instead (its bin on PATH).
npm_global() {
  if [ "$OS" != macos ] && [ -z "${DRY_RUN:-}" ]; then
    local prefix
    prefix=$(npm prefix -g)
    if [ "$prefix" != "$HOME/.local" ] && [ ! -w "$prefix" ]; then
      ui_info "npm's global folder ($prefix) isn't writable: using ~/.local"
      npm config set prefix "$HOME/.local"
    fi
    mkdir -p "$HOME/.local"
  fi
  local packages=() package
  for package in "$@"; do
    case "$package" in
      @*@*|[!@]*@*) packages+=("$package") ;; # a version given
      *) packages+=("$package@latest") ;;
    esac
  done
  run npm install -g --no-fund --no-audit "${packages[@]}"
}

# uv_tool TOOL...: uv tool install --upgrade, each (installed already: its
# latest). On macOS a tool building a C extension against a Homebrew library
# (lieer's notmuch2, against notmuch's) finds its headers and the library:
# Homebrew's include and lib on the compiler's paths (CPATH, LIBRARY_PATH).
uv_tool() {
  local tool
  if [ "$OS" = macos ]; then
    local brew=${HOMEBREW_PREFIX:-$(brew --prefix 2>/dev/null || true)}
    if [ -n "$brew" ]; then
      local -x CPATH="$brew/include${CPATH:+:$CPATH}"
      local -x LIBRARY_PATH="$brew/lib${LIBRARY_PATH:+:$LIBRARY_PATH}"
    fi
  fi
  for tool in "$@"; do
    quiet uv tool install --upgrade "$tool"
  done
}

# go_install PACKAGE@VERSION...: go install, each at the version given
# (@latest: its newest release), into ~/.local/bin: on PATH (uv's tools are
# there too), where Go's own ~/go/bin often isn't.
# GOTOOLCHAIN=auto: the Go a package asks for, fetched when this one is older
# (Debian's and Ubuntu's golang-go pin theirs).
go_install() {
  local package
  [ -n "${DRY_RUN:-}" ] || mkdir -p "$HOME/.local/bin"
  for package in "$@"; do
    quiet env GOBIN="$HOME/.local/bin" GOTOOLCHAIN=auto go install "$package"
  done
}

# release_install PROGRAM URL SHA256 FILE: a release's archive downloaded,
# checked, its FILE installed as PROGRAM into ~/.local/bin. Another archive
# than the one pinned (its sha256): refused, what was there left as it was.
release_install() {
  local program=$1 url=$2 sha256=$3 file=$4 bin=$HOME/.local/bin work status=0
  if [ -n "${DRY_RUN:-}" ]; then
    ui_cmd "curl -fsSL $url"
    ui_cmd "check its sha256: $sha256"
    ui_cmd "install $file as $bin/$program"
    return 0
  fi
  work=$(mktemp -d "${TMPDIR:-/tmp}/release.XXXXXX") || return 1
  # Moved into place, from the same folder: whole, or not there; one running
  # keeps its own.
  { quiet curl -fsSL --retry 3 --retry-all-errors -o "$work/archive" "$url" &&
      ui_cmd "check its sha256: $sha256" &&
      (cd "$work" && echo "$sha256  archive" | sha256sum -c - >/dev/null 2>&1 ||
         { ui_fail "$program: the archive's sha256 isn't the one pinned: refused"; exit 1; }) &&
      quiet tar -xf "$work/archive" -C "$work" "$file" &&
      mkdir -p "$bin" &&
      cp -f "$work/$file" "$bin/.$program.new" &&
      chmod 755 "$bin/.$program.new" &&
      mv -f "$bin/.$program.new" "$bin/$program"; } || status=1
  rm -rf "$work" "$bin/.$program.new"
  return $status
}

# os_summary: what's left to install by hand, if anything.
os_summary() {
  if [ ${#OS_SKIPPED[@]} -gt 0 ]; then
    echo
    ui_step "To install by hand"
    local item
    for item in "${OS_SKIPPED[@]}"; do
      ui_warn "$item"
    done
  fi
}
