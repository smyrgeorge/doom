#!/usr/bin/env bash
# `doom sync' for this config: Doom's packages, autoloads and environment
# brought in line with init.el and packages.el, after either changed. Its
# arguments go to doom sync as they are. Restart Emacs after. See README.md.
#
# First it pulls the working copies in ~/dev that packages.el builds from
# (agent-ui, agent-workflow, agent-workspace), those there: fast-forwards
# only; one that can't be pulled (local commits, offline) is synced as it is.
#
#   scripts/sync.sh             doom sync
#   scripts/sync.sh -u          the packages updated too (doom sync -u)
#   scripts/sync.sh --rebuild   the packages built again (another Emacs)
#
# It syncs this config wherever it's cloned (DOOMDIR, unless set, is this
# folder). DOOM_BIN (default: ~/.config/emacs/bin/doom) runs Doom. Exit status:
# doom sync's; 1 no Doom.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
DOOM_BIN=${DOOM_BIN:-$HOME/.config/emacs/bin/doom}

case "${1:-}" in
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
esac
if [ ! -x "$DOOM_BIN" ]; then
  ui_error "sync.sh: no doom at $DOOM_BIN (DOOM_BIN names Doom's)"
  exit 1
fi

# The working copies packages.el builds these packages from, pulled first
# (only fast-forwards), so doom sync builds their latest.
DEV_DIR=$HOME/dev
DEV_REPOS="agent-ui agent-workflow agent-workspace"
present=""
for name in $DEV_REPOS; do
  [ -d "$DEV_DIR/$name" ] && present="$present $name"
done
if [ -n "$present" ]; then
  ui_step "Working copies pulled in $(ui_dim "$DEV_DIR")"
  for name in $present; do
    dir=$DEV_DIR/$name
    ui_cmd "git -C $dir pull --ff-only"
    if ! old=$(git -C "$dir" rev-parse HEAD 2>/dev/null); then
      ui_warn "$name: not a git repository: synced as it is"
    elif git -c advice.diverging=false -C "$dir" pull -q --ff-only; then
      count=$(git -C "$dir" rev-list --count "$old..HEAD")
      case "$count" in
        0) ui_ok "$name: up to date" ;;
        1) ui_ok "$name: 1 new commit" ;;
        *) ui_ok "$name: $count new commits" ;;
      esac
    else
      ui_warn "$name: not pulled: synced as it is"
    fi
  done
fi

export DOOMDIR=${DOOMDIR:-$ROOT}
ui_step "Doom synced with $(ui_dim "$DOOMDIR")"
ui_cmd "doom sync${*:+ $*}"
status=0
"$DOOM_BIN" sync "$@" || status=$?
if [ "$status" -eq 0 ]; then
  ui_ok "synced: restart Emacs"
else
  ui_fail "doom sync failed (exit $status)"
fi
exit "$status"
