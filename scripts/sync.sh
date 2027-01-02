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
# 3. What changed is loaded into your Emacs, nothing else
#    (scripts/load-changed.sh, scripts/upgrade.sh's too): each package it has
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
# shellcheck source=scripts/load-changed.sh
. "$ROOT/scripts/load-changed.sh"

case "${1:-}" in
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
esac
if [ ! -x "$DOOM_BIN" ]; then
  ui_error "sync.sh: no doom at $DOOM_BIN (DOOM_BIN names Doom's)"
  exit 1
fi

# doom sync's arguments, and why Emacs is to restart (reasons). -u is
# added below, unless given with others (-bu), or -U asks for none.
reload=1 args=() update=1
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
if [ -n "$present" ]; then
  ui_step "Working copies pulled in $(ui_dim "$DEV_DIR")"
  for name in $present; do
    if pull "$name" "$DEV_DIR/$name"; then libs+=("$name"); fi
  done
fi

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

packages_note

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

changed=''
if [ "$noted" = 1 ] && [ "$reload" = 0 ]; then
  changed=$(packages --changed "$NOTES") || changed='?'
fi
if [ "$reload" = 0 ]; then
  if [ "$config" = 1 ] || [ ${#libs[@]} -gt 0 ] || [ -n "$changed" ]; then
    reasons+=("what changed isn't loaded (--no-reload)")
  fi
  ui_info "nothing loaded into your Emacs (--no-reload)"
else
  load_changed
fi

# ====== A RESTART, OR NOT ======

note=${offline:+ ($offline)}
if [ ${#reasons[@]} -gt 0 ]; then
  ui_warn "synced$note: $(restart_why)"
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
