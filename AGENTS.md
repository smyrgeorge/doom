# Project Instructions for AI Agents

This file provides instructions and context for AI coding agents working on this project.

<!-- BEGIN BEADS INTEGRATION v:1 profile:minimal hash:1105d646 -->
## Beads Issue Tracker

This project uses **bd (beads)** for issue tracking. Run `scripts/beads-prime.sh` to see full workflow context and commands.

### Quick Reference

```bash
bd ready              # Find available work
bd show <id>          # View issue details
bd update <id> --claim  # Claim work (not in a crew)
bd close <id>         # Complete work (not in a crew)
```

**An agent of the crew** (`AGENT_WORKSPACE_AGENT` is in its environment) never claims, closes, labels or assigns an issue
with `bd`: those commands are denied every role but the lead's. Its issue is claimed for it. It uses the
`agent-workspace` commands, at the path its instructions give:

```bash
agent-workspace finish --outcome <name> --notes "..."  # Your part is done: hands the issue on, or closes it
agent-workspace take <id>                              # The user asked you to work on it, and you hold none
agent-workspace repository <name>                      # Your issue changes another repository too
```

### Rules

- Use `bd` for ALL task tracking — do NOT use TodoWrite, TaskCreate, or markdown TODO lists
- Run `scripts/beads-prime.sh` for detailed command reference: `bd prime`, or in a crew what its agents do instead
- Use `bd remember` for persistent knowledge — do NOT use MEMORY.md files

**Architecture in one line:** issues live in a local Dolt DB; sync uses `refs/dolt/data` on your git remote; `.beads/issues.jsonl` is a passive export. See https://github.com/gastownhall/beads/blob/main/docs/core-concepts/sync-concepts.md for details and anti-patterns.

## Agent Context Profiles

The managed Beads block is task-tracking guidance, not permission to override repository, user, or orchestrator instructions.

- **Conservative (default)**: Use `bd` for task tracking. Do not run git commits, git pushes, or Dolt remote sync unless explicitly asked. At handoff, report changed files, validation, and suggested next commands.
- **Minimal**: Keep tool instruction files as pointers to `bd prime`; use the same conservative git policy unless active instructions say otherwise.
- **Team-maintainer**: Only when the repository explicitly opts in, agents outside the crew may close beads, run quality gates, commit, and push as part of session close. A current "do not commit" or "do not push" instruction still wins.

## Session Completion

This protocol applies when ending a Beads implementation workflow. It is subordinate to explicit user, repository, and orchestrator instructions.

1. **File issues for remaining work** - Create beads for anything that needs follow-up
2. **Run quality gates** (if code changed) - Tests, linters, builds
3. **Update issue status** - Close finished work, update in-progress items (in the crew: `agent-workspace finish`)
4. **Handle git/sync by active profile**:
   ```bash
   # Conservative/minimal/default: report status and proposed commands; wait for approval.
   git status

   # Team-maintainer opt-in only, unless current instructions forbid it:
   git pull --rebase
   git push
   git status
   ```
5. **Hand off** - Summarize changes, validation, issue status, and any blocked sync/commit/push step

**Critical rules:**
- Explicit user or orchestrator instructions override this Beads block.
- Do not commit or push without clear authority from the active profile or the current user request.
- If a required sync or push is blocked, stop and report the exact command and error.
<!-- END BEADS INTEGRATION -->

## The agent libraries

agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, agent-workspace-remote and agent-panel are
developed from here, in their working copies in `~/dev`, and loaded by this config. Before changing one (or something of
this config that is really theirs), read [skills/agent-libraries/SKILL.md](skills/agent-libraries/SKILL.md): where a
change goes, its checks (`scripts/lib-check.sh`), committing and pushing what they passed on (`scripts/lib-push.sh`,
never `git push`), its Beads issue, and bringing it into the running Emacs (`scripts/lib-reload.sh`).

## Writing style

Issues you write (`bd create`, `bd update`, notes and comments) and your replies to the user follow
[the writing style](skills/writing-style/SKILL.md). Commit messages, docs and code comments keep this repository's own
style.

## Build & Test

_Add your build and test commands here_

```bash
# Example:
# npm install
# npm test
```

## Architecture Overview

_Add a brief overview of your project architecture_

## Conventions & Patterns

_Add your project-specific conventions here_
