#!/usr/bin/env bash
# A place for a heavy test suite (sourced by scripts/lib-check.sh and
# tests/run.sh, which source scripts/ui.sh first): the crew's agents run at
# most max_test_suites of them at once (agent-workspace's docs/command-line.md,
# suite), so that they don't slow the machine down.
#
# suite_place ROOT NAME [--no-wait]: wait for a place for this script, saying
# who holds them; it's given back as the script ends, however it does. NAME
# says what runs, ROOT is this config's checkout (any worktree of it). 1: none
# is free, with --no-wait. Outside a crew (no AGENT_WORKSPACE_AGENT: you, CI),
# nothing. The place can't be asked for (agent-workspace not installed, or
# older): said, and the suite runs.

suite_place() {
  local root=$1 name=$2 status=0
  shift 2
  [ -n "${AGENT_WORKSPACE_AGENT:-}" ] || return 0
  # In the background, and waited for: a signal to this script then ends it
  # at once, not once its turn came (the command ends as it sees it gone).
  "$root/cmd/agent-workspace" suite --project "$root" --name "$name" "$@" >/dev/null </dev/null &
  wait $! || status=$?
  case "$status" in
    0) return 0 ;;
    1) [ "${1:-}" != --no-wait ] || return 1 ;;
  esac
  ui_warn "no place asked for $name (cmd/agent-workspace suite: exit $status): it runs all the same"
}
