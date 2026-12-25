#!/usr/bin/env bash
# One of the agent libraries this config loads from its working copy
# (agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram, in
# ~/dev) pushed to its GitHub, then brought into your running Emacs
# (skills/agent-libraries/SKILL.md):
#
#   scripts/lib-push.sh agent-workflow         pushed, then lib-reload.sh
#   scripts/lib-push.sh agent-workflow --sync  lib-reload.sh --sync
#
# What it pushes: the branch of a crew's agent's own worktree of the
# library, when the agent running it has one (scripts/lib-where.sh: the
# reviewer's, on its issue's branch); else the working copy's main. It's
# pushed only when all of these hold; else it refuses, saying why, nothing
# pushed:
#
#   1. The agent's worktree, if it pushes from one: a worktree of the
#      working copy's repository, on a branch, nothing uncommitted.
#   2. The working copy is on main, nothing uncommitted (untracked files git
#      ignores aside): its main is moved to what's pushed.
#   3. For agent-workflow, agent-workspace and agent-workspace-telegram: the
#      commits of the agent-ui they were checked against (the agent's
#      worktree of it on the same branch, else its working copy) all on its
#      GitHub; for agent-workspace-telegram, agent-workspace's too. Their CI
#      tests them against their GitHub's.
#   4. Its GitHub's main hasn't moved (fetched). Moved: the branch is rebased
#      on it (git rebase origin/main), and it refuses: lib-check.sh checks
#      the new commit first. Its commits not rebasing without conflicts:
#      left as they were. Its GitHub empty (a new library's, no branch yet):
#      its first push, every commit of the branch.
#   5. The working copy's main has nothing that commit hasn't: a commit
#      made there, not on its GitHub, isn't lost when main is moved.
#   6. scripts/lib-check.sh passed on that very commit, every check (it
#      records each commit it passed on, LIB_CHECK_STAMPS/NAME/COMMIT/passed:
#      another commit checked since, another agent's, takes nothing
#      from it).
#
# Then that commit is pushed (git push origin COMMIT:main: a commit made
# since isn't), the commits pushed said, the working copy's main moved to it
# (git merge --ff-only: the agent's branch is then in its main, and
# agent-workspace removes its worktree once the issue is closed), and
# scripts/lib-reload.sh NAME brings it into your Emacs. Nothing to push (its
# GitHub has it already): main moved to it, and the reload.
#
# AGENT_LIBS (default ~/dev) has the working copies; AGENT_REPOSITORIES and
# AGENT_WORKSPACE_AGENT tell an agent's worktree (scripts/lib-where.sh);
# LIB_CHECK_STAMPS (default ~/.cache/agent-libraries/checked) what
# lib-check.sh passed on; lib-reload.sh's own (EMACSCLIENT...) go on to it.
# Exit status: 0 pushed (or nothing to) and loaded, 1 refused or failed
# (said why), 2 a wrong use, 3 no Emacs to load it into (pushed all the
# same).

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lib-where.sh
. "$ROOT/scripts/lib-where.sh"

LIBS="agent-ui agent-workflow agent-workspace agent-workspace-telegram"

name='' sync=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --sync) sync=1 ;;
    -*) ui_error "lib-push.sh: no option $1 (--sync)"; exit 2 ;;
    *)
      [ -z "$name" ] || { ui_error "lib-push.sh: one library at a time"; exit 2; }
      name=$1 ;;
  esac
  shift
done
case " $LIBS " in
  *" $name "*) ;;
  *) ui_error "lib-push.sh: a library: ${LIBS// /, }"; exit 2 ;;
esac

lib_where "$name" lib-push.sh
DIR=$LIB_DIR
COPY=$LIB_COPY
[ -f "$COPY/$name.el" ] || { ui_error "lib-push.sh: no working copy of $name in $LIBS_DIR"; exit 2; }
# As git -C takes them in the builder's and the reviewer's tools: ~/ for your home folder.
SHOWN=$(lib_shown "$DIR")
COPY_SHOWN=$(lib_shown "$COPY")
STAMPS=${LIB_CHECK_STAMPS:-$HOME/.cache/agent-libraries/checked}
STAMPS=${STAMPS%/}/$name
# git never waiting on a prompt (a password, an editor, a pager).
export GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_PAGER=cat

refuse() {
  ui_error "lib-push.sh: $name not pushed: $*"
  exit 1
}

# git in the checkout pushed from (the agent's worktree, or the working
# copy), and in the working copy.
g() { git -C "$DIR" "$@" </dev/null; }
c() { git -C "$COPY" "$@" </dev/null; }

# COMMIT in words: its short hash and subject.
said() { g log -1 --format='%h %s' "$1"; }

# The last commit lib-check.sh passed on in $commit's history (not another
# branch's, another agent's): the one after the others there; nothing
# if none.
last_passed() {
  local file passed last=''
  for file in "$STAMPS"/*/passed; do
    [ -f "$file" ] || continue
    passed=$(basename "$(dirname "$file")")
    g merge-base --is-ancestor "$passed" "$commit" 2>/dev/null || continue
    if [ -z "$last" ] || g merge-base --is-ancestor "$last" "$passed"; then
      last=$passed
    fi
  done
  printf '%s' "$last"
}

# DIR's repository's own folder, its worktrees' too: the repository it's
# a worktree of.
common_dir() { (cd "$1" && cd "$(git rev-parse --git-common-dir)" && pwd -P); }

# DIR a git repository of its own (not a folder in another), or refused.
own_repository() {
  local top
  top=$(git -C "$1" rev-parse --show-toplevel 2>/dev/null </dev/null) || refuse "$2 is not a git repository"
  [ "$(cd "$top" && pwd -P)" = "$(cd "$1" && pwd -P)" ] || refuse "$2 is not a git repository of its own (in $top)"
}

# What's uncommitted in DIR (untracked files git ignores aside), shown.
uncommitted() {
  local changes
  changes=$(git -C "$1" status --porcelain --untracked-files=normal </dev/null)
  [ -n "$changes" ] || return 1
  printf '%s\n' "$changes" | head -n 10 | sed 's/^/    /'
}

# ====== YOUR WORKTREE ======

if [ "$LIB_WORKTREE" = 1 ]; then
  ui_step "$name: your worktree, $SHOWN"
  own_repository "$DIR" "your worktree"
  [ -e "$COPY/.git" ] && [ "$(common_dir "$DIR")" = "$(common_dir "$COPY")" ] ||
    refuse "your worktree isn't one of $COPY_SHOWN"
  branch=$(lib_branch "$DIR")
  [ -n "$branch" ] || refuse "your worktree is on a detached HEAD, not its issue's branch"
  if uncommitted "$DIR"; then
    refuse "uncommitted changes in your worktree: commit them, then lib-check.sh $name"
  fi
  commit=$(g rev-parse HEAD)
  ui_ok "on $branch, nothing uncommitted: $(said "$commit")"
fi

# ====== THE WORKING COPY ======

ui_step "$name: $COPY_SHOWN"
own_repository "$COPY" "$COPY_SHOWN"
branch=$(lib_branch "$COPY")
[ "$branch" = main ] || refuse "$COPY_SHOWN is on ${branch:-a detached HEAD}, not main"
if uncommitted "$COPY"; then
  if [ "$LIB_WORKTREE" = 1 ]; then
    refuse "uncommitted changes in $COPY_SHOWN, whose main it moves: the user's, to commit or put away"
  fi
  refuse "uncommitted changes: commit them, then lib-check.sh $name"
fi
[ "$LIB_WORKTREE" = 1 ] || commit=$(g rev-parse HEAD)
ui_ok "on main, nothing uncommitted: $(said main)"

# ====== AGENT UI FIRST ======
# And agent-workspace before agent-workspace-telegram: the libraries it's
# built on, their commits it was checked against all on their GitHub.

# BASE, at its checkout CHECKOUT, pushed first: its commits all on its
# GitHub, or refused.
pushed_first() {
  local base=$1 checkout=$2 ahead
  ui_step "$base first: $(lib_shown "$checkout")"
  git -C "$checkout" fetch -q origin </dev/null || refuse "$base's GitHub not reached (git fetch), to tell what of it is pushed"
  ahead=$(git -C "$checkout" rev-list --count refs/remotes/origin/main..HEAD) ||
    refuse "$base's GitHub has no main"
  if [ "$ahead" -gt 0 ]; then
    git -C "$checkout" log --format='%h %s' refs/remotes/origin/main..HEAD | sed 's/^/    /'
    refuse "$base has $ahead commit(s) not on its GitHub, and $name was checked against them: lib-push.sh $base first"
  fi
  [ -z "$(git -C "$checkout" status --porcelain --untracked-files=normal)" ] ||
    ui_warn "$base has uncommitted changes: $name was checked against them"
  ui_ok "$base's commits all on its GitHub"
}

if [ "$name" != agent-ui ] && [ -e "$LIB_AGENT_UI/.git" ]; then
  pushed_first agent-ui "$LIB_AGENT_UI"
fi
if [ "$name" = agent-workspace-telegram ] && [ -e "$LIB_AGENT_WORKSPACE/.git" ]; then
  pushed_first agent-workspace "$LIB_AGENT_WORKSPACE"
fi

# ====== ITS GITHUB ======

ui_step "Its GitHub"
g fetch -q origin || refuse "its GitHub not reached (git fetch origin)"
# Empty (a new library's repository, no branch yet): its first push.
remote=$(g rev-parse -q --verify refs/remotes/origin/main) || {
  heads=$(g ls-remote --heads origin) || refuse "its GitHub not reached (git ls-remote origin)"
  [ -z "$heads" ] || refuse "its GitHub has no main"
  remote=''
  ui_info "its GitHub is empty: its first push"
}
if [ -n "$remote" ] && ! g merge-base --is-ancestor "$remote" "$commit"; then
  moved=$(g rev-list --count "$commit..$remote")
  if ! g rebase -q refs/remotes/origin/main >/dev/null 2>&1; then
    g rebase --abort >/dev/null 2>&1 || true
    refuse "its GitHub's main moved ($moved new commits), and its commits don't rebase on it without conflicts: left as they were. Rebase them (git -C $SHOWN rebase origin/main), then lib-check.sh $name"
  fi
  commit=$(g rev-parse HEAD)
  remote=$(g rev-parse refs/remotes/origin/main)
  if [ "$commit" != "$remote" ]; then
    refuse "its GitHub's main moved ($moved new commits): rebased on it, now at $(said "$commit"). lib-check.sh $name on it, then lib-push.sh $name"
  fi
  ui_info "its GitHub's main moved ($moved new commits), none of yours: brought up to it"
fi

# ====== THE WORKING COPY'S MAIN ======
# Moved to the commit once pushed: nothing of its own left behind.

if ! c merge-base --is-ancestor main "$commit"; then
  c log --format='%h %s' "$commit..main" | sed 's/^/    /'
  refuse "$COPY_SHOWN's main has $(c rev-list --count "$commit..main") commit(s) $(said "$commit") hasn't, not on its GitHub: the user's, to push or drop first"
fi

pushed=0
# What's pushed: the commits its GitHub's main hasn't, all of them on an
# empty GitHub.
range=$commit
[ -z "$remote" ] || range=$remote..$commit
if [ "$commit" = "$remote" ]; then
  ui_ok "nothing to push: its GitHub's main is $(said "$commit") already"
else
  if [ -n "$remote" ]; then
    ui_ok "its GitHub's main at $(said "$remote"): $(g rev-list --count "$range") commit(s) to push"
  else
    ui_ok "$(g rev-list --count "$range") commit(s) to push, its first"
  fi

  # ====== WHAT LIB-CHECK PASSED ON ======

  ui_step "lib-check.sh"
  if [ ! -f "$STAMPS/$commit/passed" ]; then
    last=$(last_passed)
    [ -z "$last" ] || ui_info "it passed last on $(said "$last")"
    refuse "lib-check.sh hasn't passed on $(said "$commit") (every check, nothing uncommitted): lib-check.sh $name, then lib-push.sh $name"
  fi
  ui_ok "every check passed on it"

  # ====== PUSHED ======

  ui_step "Pushed"
  commits=$(g log --format='%h %s' "$range")
  g push -q origin "$commit:refs/heads/main" ||
    refuse "git push failed (its GitHub moved meanwhile?): lib-push.sh $name again"
  while IFS= read -r line; do
    ui_ok "$line"
  done <<<"$commits"
  pushed=1
fi

where='on its GitHub'
[ "$pushed" = 0 ] || where=pushed
if [ "$(c rev-parse main)" != "$commit" ]; then
  ui_step "$COPY_SHOWN's main"
  c merge -q --ff-only "$commit" >/dev/null || {
    ui_error "lib-push.sh: $name $where, but $COPY_SHOWN's main not moved to it (git merge --ff-only): move it, then lib-reload.sh $name"
    exit 1
  }
  ui_ok "moved to $(said "$commit")"
  [ "$LIB_WORKTREE" = 0 ] || ui_info "your branch is in its main: your worktree goes once the issue is closed"
fi

# ====== INTO YOUR EMACS ======

status=0
if [ "$sync" = 1 ]; then
  "$ROOT/scripts/lib-reload.sh" "$name" --sync || status=$?
else
  "$ROOT/scripts/lib-reload.sh" "$name" || status=$?
fi
case $status in
  0) ;;
  3) ui_error "lib-push.sh: $name $where, not loaded: no Emacs to reach; lib-reload.sh $name once it runs"
     exit 3 ;;
  *) ui_error "lib-push.sh: $name $where, not loaded: lib-reload.sh $name once fixed"
     exit 1 ;;
esac
