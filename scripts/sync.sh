#!/usr/bin/env bash
# `doom sync' for this config: Doom's packages, autoloads and environment
# brought in line with init.el and packages.el, after either changed; what it
# pulled first loaded into your running Emacs after. Its arguments go to doom
# sync as they are, but --no-reload. See README.md.
#
# 1. It pulls the repository this config lives in (DOOMDIR's), then the
#    working copies in ~/dev that packages.el builds from (agent-ui,
#    agent-workflow, agent-workspace, agent-workspace-telegram,
#    agent-workspace-remote, agent-panel), those there: fast-forwards only; one
#    that can't be pulled (local commits, offline) is synced as it is. The
#    config pulled with new commits, the script runs again from them (its
#    latest), not pulling it again.
# 2. doom sync. Failing, nothing is loaded.
# 3. What got new commits is loaded into your Emacs, nothing else: each
#    library (scripts/lib-reload.sh), then the config, all the commits pulled
#    (scripts/config-reload.sh OLD..NEW). One failing is named, the others
#    still loaded. One refused as a struct's slots changed: the libraries
#    built on it, which have its slots' places compiled in, are skipped, said.
#    No Emacs to reach: all skipped, said.
# 4. Its last line says if Emacs is to restart, and why: init.el or
#    packages.el changed, a struct's slots changed (nothing loaded of what
#    has it, nor of the libraries built on it), a reload failed, -u or
#    --rebuild, --no-reload. Nothing pulled: restart it if you changed init.el
#    or packages.el. It never restarts Emacs itself: a restart ends every
#    agent's session (scripts/restart.sh, yours to run).
#
#   scripts/sync.sh              doom sync, what was pulled loaded
#   scripts/sync.sh --no-reload  nothing loaded into your Emacs
#   scripts/sync.sh -u           the packages updated too (doom sync -u)
#   scripts/sync.sh --rebuild    the packages built again (another Emacs)
#
# It syncs this config wherever it's cloned (DOOMDIR, unless set, is this
# folder). DOOM_BIN (default: ~/.config/emacs/bin/doom) runs Doom; EMACSCLIENT
# (default emacsclient) reaches your Emacs. Exit status: doom sync's when it
# fails; 1 no Doom; 5 synced, but a reload failed (said which); 0 otherwise, a
# restart asked for or not.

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

# doom sync's arguments, and why Emacs is to restart, a reason each.
reload=1 args=() reasons=()
for arg in "$@"; do
  case $arg in
    --no-reload) reload=0; continue ;;
    --rebuild) reasons+=("packages built again ($arg)") ;;
    --*) ;;
    -*u*) reasons+=("packages updated ($arg)") ;;
    -*b*) reasons+=("packages built again ($arg)") ;;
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

ui_step "Doom synced with $(ui_dim "$DOOMDIR")"
ui_cmd "doom sync${args[*]+ ${args[*]}}"
status=0
"$DOOM_BIN" sync ${args[@]+"${args[@]}"} || status=$?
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
  # config-reload.sh says these wait for a restart, and ends with 0.
  while IFS= read -r file; do
    reasons+=("$file changed")
  done < <(git -C "$DOOMDIR" diff --name-only --no-renames "$config_old" "$config_new" -- \
             init.el packages.el early-init.el modules)
fi

skipped=0
if [ "$config" = 0 ] && [ ${#libs[@]} -eq 0 ]; then
  if [ ${#reasons[@]} -eq 0 ]; then
    ui_ok "synced, nothing pulled to load: restart Emacs if you changed init.el or packages.el"
    exit 0
  fi
elif [ "$reload" = 0 ]; then
  reasons+=("what was pulled isn't loaded (--no-reload)")
elif ! emacs_there; then
  skipped=1
  ui_warn "no Emacs to reach ($EMACSCLIENT): the reload skipped"
else
  # Each after those it's built on (DEV_REPOS's order); one not pulled too, as
  # another can be built on it.
  for name in $present; do
    pulled=0
    case " ${libs[*]-} " in *" $name "*) pulled=1 ;; esac
    if holds "$name"; then
      [ "$pulled" = 1 ] || continue
      ui_warn "$name: not loaded: it's built on $HOLDER, whose struct's slots changed"
      reasons+=("$name: built on $HOLDER, not loaded")
    elif [ "$pulled" = 1 ]; then
      code=0
      lib_reload "$name" --noted "$tmp/$name" || code=$?
      reloaded "$name" "$code"
      [ "$code" != 4 ] || { held+=("$name"); held_by+=("$name"); }
    fi
  done
  if [ "$config" = 1 ] && [ -z "$config_old" ]; then
    # Pulled by a sync.sh from before it told.
    reasons+=("the config isn't loaded, the commit it was at not known")
  elif [ "$config" = 1 ]; then
    code=0
    CONFIG_RELOAD_WAITS=$tmp/waits bash "$DOOMDIR/scripts/config-reload.sh" "$config_old..$config_new" || code=$?
    reloaded config "$code"
  fi
fi

# ====== A RESTART, OR NOT ======

if [ ${#reasons[@]} -gt 0 ]; then
  why=$(printf '; %s' "${reasons[@]}")
  ui_warn "synced: restart Emacs (scripts/restart.sh): ${why#; }"
elif [ "$skipped" = 1 ]; then
  ui_ok "synced: no restart needed, the next Emacs started has it all"
elif [ -s "$tmp/waits" ]; then
  ui_ok "synced and loaded: no restart needed, but for what's said above to wait for one"
else
  ui_ok "synced and loaded: no restart needed"
fi
[ "$failed" = 0 ] || exit 5
