#!/usr/bin/env bash
# Where one of the agent libraries is worked on (sourced by
# scripts/lib-check.sh and scripts/lib-push.sh): its working copy, or a
# crew's agent's own worktree of it.
#
# The working copy is AGENT_LIBS/NAME (default ~/dev/NAME): what your Emacs
# loads (packages.el's :local-repo). An agent of this project's crew whose
# role lists the library among its repositories gets a worktree of it for an
# issue labelled with it, on the issue's branch:
# .agent-shell/repositories/ROLE-NAME/LIBRARY in the main checkout
# (agent-workspace's docs/agents.md). The scripts, run by that agent
# (AGENT_WORKSPACE_AGENT, its name, set in its shell), work on its worktree;
# run by anyone else (you, an agent without one), on the working copy.
#
# AGENT_REPOSITORIES (default the main checkout's .agent-shell/repositories)
# has the agents' worktrees.

LIBS_DIR=${AGENT_LIBS:-$HOME/dev}
LIBS_DIR=${LIBS_DIR%/}

# The main checkout of the repository the scripts are in (ROOT): ROOT
# itself unless it's a worktree.
lib_main_checkout() {
  local common
  common=$(cd "$ROOT" && git rev-parse --git-common-dir 2>/dev/null) || {
    printf '%s' "$ROOT"
    return 0
  }
  (cd "$ROOT" && cd "$common/.." && pwd)
}

# The branch DIR is on, or nothing (a detached HEAD, not a repository).
lib_branch() { git -C "$1" symbolic-ref -q --short HEAD 2>/dev/null </dev/null || true; }

# lib_where NAME SCRIPT: where library NAME is worked on, SCRIPT (its name)
# saying what's wrong:
#
#   LIB_COPY      its working copy, AGENT_LIBS/NAME
#   LIB_DIR       the agent's worktree of it if it has one, else LIB_COPY
#   LIB_WORKTREE  1 if LIB_DIR is the agent's worktree, else 0
#   LIB_AGENT_UI  agent-ui's checkout it's built on: the agent's worktree of
#                 agent-ui on LIB_DIR's branch (its issue changes agent-ui
#                 too), else agent-ui's working copy
#
# Two worktrees of it for the agent (its name the end of another's: their
# folders ROLE-NAME): said, 2.
# shellcheck disable=SC2034 # its LIB_ variables, read by the scripts sourcing it
lib_where() {
  local name=$1 script=$2 agent=${AGENT_WORKSPACE_AGENT:-} repos dir found='' ui=''
  LIB_COPY=$LIBS_DIR/$name
  LIB_DIR=$LIB_COPY
  LIB_WORKTREE=0
  LIB_AGENT_UI=$LIBS_DIR/agent-ui
  [ -n "$agent" ] || return 0
  repos=${AGENT_REPOSITORIES:-$(lib_main_checkout)/.agent-shell/repositories}
  repos=${repos%/}
  for dir in "$repos"/*-"$agent"/"$name"; do
    [ -e "$dir/.git" ] || continue
    if [ -n "$found" ]; then
      ui_error "$script: two worktrees of $name for $agent: $found and $dir"
      exit 2
    fi
    found=$dir
  done
  [ -n "$found" ] || return 0
  LIB_DIR=$found
  LIB_WORKTREE=1
  [ "$name" != agent-ui ] || return 0
  ui=$(dirname "$found")/agent-ui
  if [ -e "$ui/.git" ] && [ -n "$(lib_branch "$found")" ] &&
       [ "$(lib_branch "$ui")" = "$(lib_branch "$found")" ]; then
    LIB_AGENT_UI=$ui
  fi
}

# DIR as said to you and in an agent's tools: ~/ for your home folder.
lib_shown() {
  # shellcheck disable=SC2088 # ~ shown, not expanded
  case $1 in
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *) printf '%s' "$1" ;;
  esac
}
