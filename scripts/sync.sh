#!/usr/bin/env bash
# `doom sync -u' for this config: Doom's packages updated, its autoloads and
# environment brought in line with init.el and packages.el; what it pulled
# first, and every package that changed, loaded into your running Emacs after.
# Its arguments go to doom sync as they are, but --no-reload. See README.md.
#
# 1. It pulls the repository this config lives in (DOOMDIR's), then the
#    working copies in ~/dev that packages.el builds from (agent-ui,
#    agent-workflow, agent-workspace, agent-workspace-telegram,
#    agent-workspace-remote, agent-panel), those there: fast-forwards only; one
#    that can't be pulled (local commits, offline) is synced as it is. The
#    config pulled with new commits, the script runs again from them (its
#    latest), not pulling it again.
# 2. doom sync -u, each package's commit noted first. No network: doom sync
#    without it, the packages not updated, said. Failing otherwise, nothing is
#    loaded.
# 3. What changed is loaded into your Emacs, nothing else: each package it has
#    loaded whose commit changed (a pin moved, an update) and the loaded ones
#    built on it (scripts/packages-reload.sh), the libraries with new commits
#    or built on one of those (scripts/lib-reload.sh), then the config: all the
#    commits pulled (scripts/config-reload.sh OLD..NEW), and its files that
#    advise or configure a package loaded again. One failing is named, the
#    others still loaded. One held back (a struct's slots changed, Org,
#    evil...): what's built on it is too, said. No Emacs to reach: all skipped,
#    said.
# 4. Its last line says if Emacs is to restart, and why: init.el, early-init.el
#    or modules changed, or Doom itself since your Emacs started; a package, a
#    library or the config held back, or its reload failing; --rebuild;
#    --no-reload. Nothing changed: restart it if you changed init.el. It never
#    restarts Emacs itself: a restart ends every agent's session
#    (scripts/restart.sh, yours to run).
#
#   scripts/sync.sh              doom sync -u, what changed loaded
#   scripts/sync.sh --no-reload  nothing loaded into your Emacs (the next
#                                scripts/sync.sh loads the packages)
#   scripts/sync.sh --rebuild    the packages built again (another Emacs)
#
# It syncs this config wherever it's cloned (DOOMDIR, unless set, is this
# folder). DOOM_BIN (default: ~/.config/emacs/bin/doom) runs Doom; EMACSCLIENT
# (default emacsclient) reaches your Emacs; PACKAGES_NOTES (default
# ~/.cache/agent-libraries/packages) has the packages' commits till they're
# loaded. Exit status: doom sync's when it fails; 1 no Doom; 5 synced, but a
# reload failed (said which); 0 otherwise, a restart asked for or not.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
DOOM_BIN=${DOOM_BIN:-$HOME/.config/emacs/bin/doom}
export EMACSCLIENT=${EMACSCLIENT:-emacsclient}

case "${1:-}" in
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
esac
if [ ! -x "$DOOM_BIN" ]; then
  ui_error "sync.sh: no doom at $DOOM_BIN (DOOM_BIN names Doom's)"
  exit 1
fi

# doom sync's arguments, and why Emacs is to restart, a reason each. -u is
# added below, unless given with others (-bu), or -U asks for none.
reload=1 args=() reasons=() update=1
for arg in "$@"; do
  case $arg in
    --no-reload) reload=0; continue ;;
    -u) continue ;;
    --rebuild) reasons+=("packages built again ($arg)") ;;
    --*) ;;
    -*b*) reasons+=("packages built again ($arg)") ;;
  esac
  case $arg in
    --*) ;;
    -*[uU]*) update=0 ;;
  esac
  args+=("$arg")
done

# DIR, a git working copy (NAME in what's said), pulled: fast-forwards only;
# one that can't be (local commits, offline, no commit yet, not a repository)
# left as it is. Status 0 if it got new commits, those since PULLED_FROM.
pull() {
  local name=$1 dir=$2 old count
  ui_cmd "git -C $dir pull --ff-only"
  if ! old=$(git -C "$dir" rev-parse HEAD 2>/dev/null); then
    if git -C "$dir" rev-parse --git-dir >/dev/null 2>&1; then
      ui_warn "$name: no commit yet: synced as it is"
    else
      ui_warn "$name: not a git repository: synced as it is"
    fi
    return 1
  elif git -c advice.diverging=false -C "$dir" pull -q --ff-only; then
    count=$(git -C "$dir" rev-list --count "$old..HEAD")
    case "$count" in
      0) ui_ok "$name: up to date" ;;
      1) ui_ok "$name: 1 new commit" ;;
      *) ui_ok "$name: $count new commits" ;;
    esac
    PULLED_FROM=$old
    [ "$count" -gt 0 ]
  else
    ui_warn "$name: not pulled: synced as it is"
    return 1
  fi
}

export DOOMDIR=${DOOMDIR:-$ROOT}

# The repository this config lives in, pulled first, so doom sync builds its
# latest init.el and packages.el. With new commits, this script runs again
# from them (its latest). SYNC_SH_PULLED, "PID OLD", says not to pull it again:
# its process's id, kept by exec (another's, as an Emacs started after doom
# sync had it, pulls all the same), and the commit it was at.
config=0 config_old=''
case "${SYNC_SH_PULLED:-}" in
  "$$"|"$$ "*)
    config=1
    config_old=${SYNC_SH_PULLED#"$$"}
    config_old=${config_old# } ;;
  *)
    ui_step "This config pulled in $(ui_dim "$DOOMDIR")"
    if pull config "$DOOMDIR"; then
      ui_info "sync.sh run again, as pulled"
      SYNC_SH_PULLED="$$ $PULLED_FROM" exec bash "$0" "$@"
    fi ;;
esac
# Not for doom sync: it writes this shell's environment into Doom's env file,
# and Emacs, then its shells, would have it.
unset SYNC_SH_PULLED
# What was pulled, not what lands on it while doom sync runs.
[ "$config" = 0 ] || config_new=$(git -C "$DOOMDIR" rev-parse HEAD)

# The working copies packages.el builds these packages from, pulled then
# (only fast-forwards), so doom sync builds their latest.
DEV_DIR=$HOME/dev
DEV_REPOS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"
present="" libs=()
for name in $DEV_REPOS; do
  [ -d "$DEV_DIR/$name" ] && present="$present $name"
done
if [ -n "$present" ]; then
  ui_step "Working copies pulled in $(ui_dim "$DEV_DIR")"
  for name in $present; do
    if pull "$name" "$DEV_DIR/$name"; then libs+=("$name"); fi
  done
fi

# Your Emacs answers. Not another editor started in its place.
emacs_there() { ALTERNATE_EDITOR=false "$EMACSCLIENT" --eval t >/dev/null 2>&1; }

lib_reload() { AGENT_LIBS=$DEV_DIR bash "$ROOT/scripts/lib-reload.sh" "$@"; }

tmp=$(mktemp -d "${TMPDIR:-/tmp}/sync.XXXXXX")
trap 'rm -rf "$tmp"' EXIT

# doom sync compiles the libraries pulled, and lib-reload.sh tells which
# default changed by the files compiled before: noted now.
if [ "$reload" = 1 ] && [ ${#libs[@]} -gt 0 ] && emacs_there; then
  ui_step "The libraries' defaults noted, before doom sync compiles them"
  for name in "${libs[@]}"; do
    # Not noted: said, and again by its reload, which goes on without.
    lib_reload "$name" --note "$tmp/$name" || true
  done
fi

# What each package is at, and how it was compiled: kept until it's loaded,
# past a sync that fails. Not exported: doom sync would write it down.
NOTES=${PACKAGES_NOTES:-$HOME/.cache/agent-libraries/packages}
STRAIGHT_DIR=${STRAIGHT_DIR:-${DOOM_BIN%/bin/*}/.local/straight}
packages() { STRAIGHT_DIR=$STRAIGHT_DIR bash "$ROOT/scripts/packages-reload.sh" "$@"; }
noted=0
if emacs_there; then
  ui_step "The packages' commits noted"
  if packages --note "$NOTES"; then
    noted=1
  else
    ui_warn "the packages not noted: those that change aren't loaded"
  fi
fi

# A host the packages come from that can't be reached: its name. One
# repository asked for each host, 20 s at most.
no_network() {
  local repo url host hosts=' '
  for repo in "$STRAIGHT_DIR"/repos/*/; do
    url=$(git -C "$repo" config --get remote.origin.url 2>/dev/null) || continue
    case $url in
      *://*) host=${url#*://}; host=${host%%/*}; host=${host##*@} ;;
      *@*:*) host=${url#*@}; host=${host%%:*} ;;
      *) continue ;;
    esac
    case $hosts in *" $host "*) continue ;; esac
    hosts="$hosts$host "
    LC_ALL=C GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND='ssh -oBatchMode=yes -oConnectTimeout=10' \
      perl -e 'alarm 20; exec @ARGV or exit 127' git ls-remote "$url" HEAD >/dev/null 2>"$tmp/network" </dev/null && continue
    # Killed by the alarm: nothing said. A repository gone isn't the network.
    if [ ! -s "$tmp/network" ] ||
         grep -qiE "could not resolve|couldn't connect|failed to connect|unreachable|timed out|connection (refused|reset|closed)|no route" "$tmp/network"; then
      printf '%s' "$host"
      return 0
    fi
  done
  return 1
}

ui_step "Doom synced with $(ui_dim "$DOOMDIR")"
doom_sync() {
  ui_cmd "doom sync${*:+ $*}"
  "$DOOM_BIN" sync "$@"
}
status=0 offline=''
if [ "$update" = 1 ]; then
  doom_sync -u ${args[@]+"${args[@]}"} || status=$?
  if [ "$status" -ne 0 ] && host=$(no_network); then
    offline="the packages weren't updated, no network ($host)"
    ui_warn "$offline: synced without -u"
    status=0
    doom_sync ${args[@]+"${args[@]}"} || status=$?
  fi
else
  doom_sync ${args[@]+"${args[@]}"} || status=$?
fi
if [ "$status" -ne 0 ]; then
  ui_fail "doom sync failed (exit $status)"
  exit "$status"
fi

# ====== LOADED ======

failed=0
# NAME's reload, ended with STATUS.
reloaded() {
  case $2 in
    0) ;;
    4) reasons+=("$1: a struct's slots changed, not loaded") ;;
    *) failed=1
       ui_fail "$1: its reload failed (exit $2)"
       reasons+=("$1: its reload failed, see above") ;;
  esac
}

# The libraries not to load on: each refused (4), and each built on one,
# HELD_BY the refused one it comes from.
held=() held_by=()
# NAME, built on one of them (it requires it, or a part of it): held too, by
# HOLDER. doom sync compiled it with the new slots' places, and your Emacs
# holds records made before.
holds() {
  local i
  for ((i = 0; i < ${#held[@]}; i++)); do
    if grep -qsF "(require '${held[i]}" "$DEV_DIR/$1"/*.el; then
      HOLDER=${held_by[i]}
      held+=("$1") held_by+=("$HOLDER")
      return 0
    fi
  done
  return 1
}

if [ "$config" = 1 ] && [ -n "$config_old" ]; then
  # config-reload.sh says these wait for a restart, and ends with 0. packages.el
  # doesn't: what it changed is loaded.
  while IFS= read -r file; do
    reasons+=("$file changed")
  done < <(git -C "$DOOMDIR" diff --name-only --no-renames "$config_old" "$config_new" -- \
             init.el early-init.el modules)
fi

# Doom itself, moved since your Emacs started (doom upgrade, a pull): told by
# its HEAD's last move.
if [ "$noted" = 1 ]; then
  started=$("$EMACSCLIENT" --eval '(string-to-number (format-time-string "%s" before-init-time))' 2>/dev/null) || started=''
  moved=$(git -C "${DOOM_BIN%/bin/*}" log -g -1 --date=unix --format=%gd HEAD 2>/dev/null) || moved=''
  moved=${moved#*@\{} moved=${moved%\}}
  case "$started,$moved" in
    *[!0-9,]*|,*|*,) ;;
    *) [ "$moved" -le "$started" ] || reasons+=("Doom itself changed") ;;
  esac
fi

# NAME among those after it.
among() {
  local name=$1 each
  shift
  for each in "$@"; do [ "$each" != "$name" ] || return 0; done
  return 1
}

skipped=0 changed=''
if [ "$noted" = 1 ] && [ "$reload" = 0 ]; then
  changed=$(packages --changed "$NOTES") || changed='?'
fi
if [ "$reload" = 0 ]; then
  if [ "$config" = 1 ] || [ ${#libs[@]} -gt 0 ] || [ -n "$changed" ]; then
    reasons+=("what changed isn't loaded (--no-reload)")
  fi
  ui_info "nothing loaded into your Emacs (--no-reload)"
elif ! emacs_there; then
  skipped=1
  # The next Emacs has it all.
  rm -rf "$NOTES"
  ui_warn "no Emacs to reach ($EMACSCLIENT): the reload skipped"
else
  # The packages first: the libraries and the config are built on them.
  built=() configures=()
  if [ "$noted" = 1 ]; then
    code=0
    packages --noted "$NOTES" --out "$tmp/packages" --pulled "${libs[*]-}" || code=$?
    while IFS= read -r line; do reasons+=("$line"); done < <(cat "$tmp/packages/reasons" 2>/dev/null)
    while IFS= read -r line; do built+=("$line"); done < <(cat "$tmp/packages/libraries" 2>/dev/null)
    while IFS= read -r line; do configures+=("$line"); done < <(cat "$tmp/packages/config" 2>/dev/null)
    while IFS=$'\t' read -r name _; do
      held+=("$name") held_by+=("$name")
    done < <(cat "$tmp/packages/held" 2>/dev/null)
    case $code in
      0|5)
        # Loaded, or your Emacs knows what it waits for.
        rm -rf "$NOTES"
        [ "$code" = 0 ] || failed=1 ;;
      *)
        # Its notes kept: the next run loads them.
        failed=1
        ui_fail "the packages: their reload failed (exit $code): scripts/sync.sh again tries it again"
        reasons+=("the packages that changed: not loaded, see above") ;;
    esac
  else
    reasons+=("the packages not noted, those that changed not loaded")
  fi
  # Each after those it's built on (DEV_REPOS's order); one not pulled too, as
  # another can be built on it.
  for name in $present; do
    load=0
    ! among "$name" ${libs[@]+"${libs[@]}"} ${built[@]+"${built[@]}"} || load=1
    # Held back with a package it's built on: among the reasons already.
    ! among "$name" ${held[@]+"${held[@]}"} || continue
    if holds "$name"; then
      [ "$load" = 1 ] || continue
      ui_warn "$name: not loaded: it's built on $HOLDER, held back"
      reasons+=("$name: built on $HOLDER, not loaded")
    elif [ "$load" = 1 ]; then
      code=0
      if among "$name" ${libs[@]+"${libs[@]}"}; then
        lib_reload "$name" --noted "$tmp/$name" || code=$?
      else
        lib_reload "$name" || code=$?
      fi
      reloaded "$name" "$code"
      [ "$code" != 4 ] || { held+=("$name"); held_by+=("$name"); }
    fi
  done
  code=0
  if [ "$config" = 1 ] && [ -z "$config_old" ]; then
    # Pulled by a sync.sh from before it told.
    reasons+=("the config isn't loaded, the commit it was at not known")
  elif [ "$config" = 1 ]; then
    CONFIG_RELOAD_SYNCED=1 CONFIG_RELOAD_WAITS=$tmp/waits \
      bash "$DOOMDIR/scripts/config-reload.sh" "$config_old..$config_new" || code=$?
    reloaded config "$code"
  fi
  # Its files that configure a package loaded again, but those just loaded. Not
  # once it's held back: they'd run with files it lacks.
  files=()
  for file in ${configures[@]+"${configures[@]}"}; do
    [ "$config" = 0 ] || [ -z "$config_old" ] ||
      git -C "$DOOMDIR" diff --quiet --no-renames "$config_old" "$config_new" -- "$file" || continue
    files+=("$file")
  done
  if [ ${#files[@]} -gt 0 ] && [ "$code" != 4 ]; then
    code=0
    bash "$DOOMDIR/scripts/config-reload.sh" "${files[@]}" || code=$?
    reloaded "the config's files for these packages" "$code"
  fi
fi

# ====== A RESTART, OR NOT ======

note=${offline:+ ($offline)}
if [ ${#reasons[@]} -gt 0 ]; then
  why=$(printf '; %s' "${reasons[@]}")
  ui_warn "synced$note: restart Emacs (scripts/restart.sh): ${why#; }"
elif [ "$skipped" = 1 ]; then
  ui_ok "synced$note: no restart needed, the next Emacs started has it all"
elif [ "$reload" = 0 ]; then
  ui_ok "synced$note, nothing new to load: restart Emacs if you changed init.el"
elif [ -s "$tmp/waits" ]; then
  ui_ok "synced and loaded$note: no restart needed, but for what's said above to wait for one"
else
  ui_ok "synced and loaded$note: no restart needed, unless you changed init.el"
fi
[ "$failed" = 0 ] || exit 5
