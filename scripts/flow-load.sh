#!/usr/bin/env bash
# An issue's change to this config, merged, loaded into your running Emacs, as
# a step of a flow (`run: scripts/flow-load.sh') after its merge, by
# agent-workspace's coordinator, not an agent:
#
#   AGENT_WORKSPACE_BRANCH=feat/x-y scripts/flow-load.sh
#
# scripts/config-reload.sh on the merge that brought the branch in: its files
# loaded, what waits for a restart said (docs/config-reload.md). No such
# branch, or one with nothing of its own (the issue changed a library
# alone): nothing to do, 0. Run twice, it loads them again.
#
# Its environment, the coordinator's: AGENT_WORKSPACE_BRANCH (empty: the
# issue has none); AGENT_WORKSPACE_ISSUE, said. EMACSCLIENT goes on to
# config-reload.sh.
#
# Exit status: 0 loaded, or nothing to; 1 the change's fault, for its builder
# (a file fails to load); anything else is for you: 3 no Emacs to load it
# into, 4 nothing loaded, Emacs is to restart (a struct's slots changed while
# it holds records of it), 2 the rest (the branch isn't merged, your Emacs
# loads another config).

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

case "${1:-}" in
  '') ;;
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
  *) ui_error "flow-load.sh: it takes no argument: the issue's branch is AGENT_WORKSPACE_BRANCH"; exit 2 ;;
esac
[ -n "${AGENT_WORKSPACE_BRANCH+set}" ] || {
  ui_error "flow-load.sh: no AGENT_WORKSPACE_BRANCH, the issue's branch"; exit 2; }
BRANCH=$AGENT_WORKSPACE_BRANCH
issue=${AGENT_WORKSPACE_ISSUE:-the issue}

g() { git -C "$ROOT" "$@" </dev/null; }

if [ -z "$BRANCH" ] || ! tip=$(g rev-parse -q --verify "refs/heads/$BRANCH^{commit}"); then
  ui_ok "$issue has no branch of this config: nothing to load"
  exit 0
fi
g merge-base --is-ancestor "$tip" HEAD || {
  ui_error "flow-load.sh: $BRANCH isn't merged into $(g rev-parse --abbrev-ref HEAD): nothing loaded"
  exit 2
}
# The merge itself, by its hash: a branch's name could be read as a file's. awk
# reads to the end: git's next write would be cut (SIGPIPE, with pipefail).
merge=$(g log --first-parent --merges --format='%H %P' HEAD |
          awk -v tip="$tip" '$3 == tip && !found { print $1; found = 1 }')
if [ -z "$merge" ]; then
  ui_ok "$BRANCH has nothing of its own: nothing to load"
  exit 0
fi

status=0
"$ROOT/scripts/config-reload.sh" "$merge" </dev/null || status=$?
case $status in
  0|1|3) exit "$status" ;;
  4) ui_error "flow-load.sh: $BRANCH not loaded: nothing to fix, restart Emacs (scripts/restart.sh), then run this step again"
     exit 4 ;;
  *) exit 2 ;;
esac
