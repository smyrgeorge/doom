#!/usr/bin/env bash
# `doom sync' for this config: Doom's packages, autoloads and environment
# brought in line with init.el and packages.el, after either changed. Its
# arguments go to doom sync as they are. Restart Emacs after. See README.md.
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
