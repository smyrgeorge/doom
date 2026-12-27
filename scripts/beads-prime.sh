#!/usr/bin/env bash
# What a session is told of Beads as it starts: this project's SessionStart
# hook (.claude/settings.json), and Emacs for an agent that reads no such
# settings (config/agent-shell/beads.el).
#
#   scripts/beads-prime.sh [ARG...]
#
# Outside a crew (you, any other session): bd prime ARG..., Beads' own guide,
# which says to claim and close issues with bd. In a crew (its agents have
# AGENT_WORKSPACE_AGENT): the guide below, as only the crew's commands move
# issues there and bd's are denied its agents but a lead (agent-workspace's
# docs/roles.md), then the memories bd prime gives; ARGs aren't used.

set -euo pipefail

command -v bd >/dev/null 2>&1 || exit 0
[ -n "${AGENT_WORKSPACE_AGENT:-}" ] || exec bd prime "$@"

cat <<'GUIDE'
# Beads, in a crew

This project's issues are in Beads: the `bd` command line. Use it for all task tracking, not a list of your own.

## Issues move by the crew's commands

`agent-workspace` is the command at the path your instructions give. It changes an issue's labels, status and assignee:

- Your issue is claimed for you before you start on it.
- `agent-workspace finish --outcome NAME --notes "..."`: your part is done. It hands the issue on, or closes it.
- `agent-workspace finish --outcome hand-back --notes "why"`: you can't go on with it.
- `agent-workspace take ID`: the user asked you, in your conversation, to work on an issue, and you hold none.
- `agent-workspace repository NAME`: your issue changes another repository too.

`bd`'s own commands for these are denied you. Only a lead's agent uses them, when the user asks.

## What you do with bd

- `bd show ID --json`, `bd list --json`, `bd ready`, `bd blocked`, `bd search "words"`: read.
- `bd create --title "..." --description "..." --type task --priority 2 --labels ...`: file one, once the user agreed.
  Types: bug, feature, task, chore, epic. Priorities: 0 (critical) to 4 (backlog). A child: `--parent ID
  --no-inherit-labels`.
- `bd update ID` with `--title`, `--description`, `--body-file`, `--design`, `--acceptance`, `--append-notes`, `--type` or
  `--priority`: change what it says.
- `bd dep add ISSUE NEEDED`: ISSUE waits for NEEDED.
- `bd remember "..."`: a lasting fact about the project. `bd memories WORD` finds one.
- Never `bd edit`: it opens an editor and waits.

GUIDE
# Its memories failing isn't worth losing the guide.
bd prime --memories-only || true
