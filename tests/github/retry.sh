#!/usr/bin/env bash
# retry.sh COMMAND...: COMMAND run, for GitHub's tests (.github/workflows/tests.yml):
# when it fails and what it printed says that a host was down (an HTTP 5xx, no
# connection), it's run again after a pause, a longer one each time. Any other
# failure ends it at once. Exit: COMMAND's last status.
#
# Codeberg answered 504 for some minutes, cloning one of Doom's packages: Doom
# tries a clone three times, a second apart, so `doom sync' failed, and the
# macOS job with it, no test run. scripts/emacs.sh and scripts/tools.sh go on
# from where they were when run again (docker run -i: see below). Here, not in emacs.sh: a change to that
# one builds Emacs again in the test images.
#
# RETRY_PAUSES: the seconds before each new try (default: 18 minutes in all).
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

[ $# -gt 0 ] || { ui_error "usage: $0 COMMAND..."; exit 2; }

# What git, curl and Homebrew say of a host that doesn't answer. Not a 404:
# what's gone stays so.
down='The requested URL returned error: (429|5[0-9][0-9])|HTTP (429|5[0-9][0-9])|RPC failed'
down+='|Could not resolve host|Failed to connect|Connection (timed out|reset|refused)|Operation timed out'

read -ra pauses <<<"${RETRY_PAUSES-60 120 300 600}"
output=$(mktemp "${TMPDIR:-/tmp}/retry.XXXXXX") || exit 1
trap 'rm -f "$output"' EXIT

# Run again, its questions are answered y: `doom sync' asks whether to build
# the packages again after a sync cut short, and fails with no answer.
answer=no
for pause in ${pauses[@]+"${pauses[@]}"} last; do
  if [ "$answer" = yes ]; then
    "$@" < <(yes 2>/dev/null) 2>&1 | tee "$output"
  else
    "$@" </dev/null 2>&1 | tee "$output"
  fi
  status=${PIPESTATUS[0]}
  [ "$status" -ne 0 ] || exit 0
  why=$(grep -aoE "$down" "$output" | tail -1)
  [ -n "$why" ] || exit "$status"
  [ "$pause" != last ] || break
  ui_warn "a host is down ($why): $1 run again in $pause s"
  sleep "$pause"
  answer=yes
done
ui_fail "a host is still down ($why)"
exit "$status"
