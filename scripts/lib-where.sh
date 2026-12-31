#!/usr/bin/env bash
# Where one of the agent libraries is worked on (sourced by
# scripts/lib-check.sh and scripts/lib-push.sh): its working copy, or a
# crew's agent's own worktree of it.
#
# The working copy is AGENT_LIBS/NAME (default ~/dev/NAME): what your Emacs
# loads (packages.el's :local-repo). An agent of this project's crew whose
# role lists the library among its repositories gets a worktree of it for an
# issue labelled with it, on the issue's branch:
# .agent-shell/repositories/AGENT/LIBRARY in the main checkout, AGENT its
# name (agent-workspace's docs/agents.md). The scripts, run by that agent
# (AGENT_WORKSPACE_AGENT, its name, set in its shell), work on its worktree;
# run by anyone else (you, an agent without one), on the working copy.
#
# scripts/flow-publish.sh, which isn't an agent, names them itself:
# LIB_ISSUE_BRANCH, an issue's branch (or several issues', to say), and
# LIB_ISSUE_WORKTREES, a folder with a worktree of each library that has it
# (NAME, detached at the branch's commit, or at the last of several put on top
# of each other: an agent's worktree may have the branch itself). Whoever runs
# it.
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
#   LIB_WORKTREE  1 if LIB_DIR is the agent's worktree (or
#                 flow-publish.sh's), else 0
#   LIB_BRANCH    that worktree's branch (nothing: a detached HEAD, or
#                 LIB_WORKTREE is 0)
#   LIB_AGENT_UI  agent-ui's checkout it's built on: the agent's worktree of
#                 agent-ui on LIB_DIR's branch (its issue changes agent-ui
#                 too), else agent-ui's working copy
#   LIB_AGENT_WORKSPACE
#                 agent-workspace's checkout agent-workspace-telegram and
#                 agent-workspace-remote are built on, likewise: the agent's
#                 worktree of it on LIB_DIR's branch, else its working copy
#
# None in LIB_ISSUE_WORKTREES: said, 2.
# shellcheck disable=SC2034 # its LIB_ variables, read by the scripts sourcing it
lib_where() {
  local name=$1 script=$2 agent=${AGENT_WORKSPACE_AGENT:-} repos dir base
  LIB_COPY=$LIBS_DIR/$name
  LIB_DIR=$LIB_COPY
  LIB_WORKTREE=0
  LIB_BRANCH=''
  LIB_AGENT_UI=$LIBS_DIR/agent-ui
  LIB_AGENT_WORKSPACE=$LIBS_DIR/agent-workspace
  if [ -n "${LIB_ISSUE_WORKTREES:-}" ]; then
    repos=${LIB_ISSUE_WORKTREES%/}
    [ -e "$repos/$name/.git" ] || { ui_error "$script: no worktree of $name in $repos"; exit 2; }
    LIB_DIR=$repos/$name
    LIB_WORKTREE=1
    LIB_BRANCH=${LIB_ISSUE_BRANCH:-}
    # All of them the issue's.
    [ "$name" = agent-ui ] || [ ! -e "$repos/agent-ui/.git" ] || LIB_AGENT_UI=$repos/agent-ui
    [ "$name" = agent-workspace ] || [ ! -e "$repos/agent-workspace/.git" ] || LIB_AGENT_WORKSPACE=$repos/agent-workspace
    return 0
  fi
  [ -n "$agent" ] || return 0
  repos=${AGENT_REPOSITORIES:-$(lib_main_checkout)/.agent-shell/repositories}
  repos=${repos%/}
  [ -e "$repos/$agent/$name/.git" ] || return 0
  LIB_DIR=$repos/$agent/$name
  LIB_WORKTREE=1
  LIB_BRANCH=$(lib_branch "$LIB_DIR")
  [ -n "$LIB_BRANCH" ] || return 0
  # The libraries it's built on: the agent's worktree of each, when it's on
  # the same branch.
  for base in agent-ui agent-workspace; do
    [ "$base" != "$name" ] || continue
    dir=$repos/$agent/$base
    [ -e "$dir/.git" ] && [ "$(lib_branch "$dir")" = "$LIB_BRANCH" ] || continue
    case $base in
      agent-ui) LIB_AGENT_UI=$dir ;;
      agent-workspace) LIB_AGENT_WORKSPACE=$dir ;;
    esac
  done
}

# DIR as said to you and in an agent's tools: ~/ for your home folder.
lib_shown() {
  # shellcheck disable=SC2088 # ~ shown, not expanded
  case $1 in
    "$HOME"/*) printf '~%s' "${1#"$HOME"}" ;;
    *) printf '%s' "$1" ;;
  esac
}

# NAME is built on Agent UI: checked against its checkout, pushed after it.
# A library left out isn't (agent-panel: agent-shell alone): a new one built
# on Agent UI goes here, else it's checked and pushed without it. And in
# .agent-workspace/crew.json's reads, for a flow's steps not to change what
# its checks read (a test compares the two).
lib_on_agent_ui() {
  case $1 in
    agent-workflow|agent-workspace|agent-workspace-telegram|agent-workspace-remote) return 0 ;;
    *) return 1 ;;
  esac
}

# NAME is built on Agent workspace too: likewise, against its checkout and
# after it.
lib_on_agent_workspace() {
  case $1 in
    agent-workspace-telegram|agent-workspace-remote) return 0 ;;
    *) return 1 ;;
  esac
}
