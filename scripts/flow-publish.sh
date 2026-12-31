#!/usr/bin/env bash
# An issue's changes to the agent libraries published, as a step of a flow
# (`run: scripts/flow-publish.sh'), by agent-workspace's coordinator, not an
# agent (skills/agent-libraries/SKILL.md):
#
#   AGENT_WORKSPACE_BRANCH=feat/x-y scripts/flow-publish.sh
#
# Each library whose working copy's repository has the issue's branch, in the
# order they're built on each other (agent-ui first, agent-workspace before
# agent-workspace-telegram and agent-workspace-remote, then agent-panel):
# scripts/lib-push.sh, which pushes it to its GitHub, or lands it on the
# branch its working copy is on when that's another than main (nothing pushed
# then), and loads it into your Emacs. It refusing as the commit is to check
# first (it rebased the branch, main or that branch having moved, or no pass
# is recorded): scripts/lib-check.sh, then again. No library with that branch:
# nothing to do, 0.
#
# It works in worktrees of its own, detached at the branch's commit, in a
# folder of its own, run.PID of LIB_PUBLISH_DIR (default
# ~/.cache/agent-libraries/publish), removed as it ends: an agent's worktree
# may have the branch itself. A branch rebased is moved there, with the
# worktree that has it (nothing uncommitted there lost: git reset --keep).
#
# Run twice, it passes: what's published already is only loaded again.
#
# Several run at once, on different libraries. Each takes a lock for every
# library it publishes (LIB_PUBLISH_DIR/NAME.lock, scripts/lock.sh), in the
# order above, so that no two wait for each other: one on the same library
# waits, saying which it waits for. What one killed left there is removed by
# the next. Their full checks run one at a time all the same (lib-check.sh's
# lock), and so do their loads into your Emacs (lib-reload.sh's). A library
# and one it's built on: the coordinator keeps their publishes apart (reads,
# in .agent-workspace/crew.json), these locks don't.
#
# Its environment, the coordinator's: AGENT_WORKSPACE_BRANCH (empty: the
# issue has none, nothing to do); AGENT_WORKSPACE_ISSUE, said. The scripts'
# own (AGENT_LIBS, EMACSCLIENT, LIB_CHECK_STAMPS...) go on to them.
#
# Exit status: 0 published, or nothing to; 1 the change's fault, for its
# builder (a check fails, its commits conflict with what's there, it doesn't
# compile or load in your Emacs); anything else is for you: 3 published but
# no Emacs to load it into, 2 the rest (something uncommitted in ~/dev/NAME,
# no network, no Docker, the tests' remote machine failing, commits of another
# branch in it). Its last lines say why, and what was published before that.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lock.sh
. "$ROOT/scripts/lock.sh"

LIBS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"
LIBS_DIR=${AGENT_LIBS:-$HOME/dev}
LIBS_DIR=${LIBS_DIR%/}
RUNS=${LIB_PUBLISH_DIR:-$HOME/.cache/agent-libraries/publish}
RUNS=${RUNS%/}
# This run's folder in it, once it holds its libraries.
WORK=''
# Checks of one library at most: what it lands on may move during each.
CHECKS=3
export GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_PAGER=cat

case "${1:-}" in
  '') ;;
  -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
  *) ui_error "flow-publish.sh: it takes no argument: the issue's branch is AGENT_WORKSPACE_BRANCH"; exit 2 ;;
esac
[ -n "${AGENT_WORKSPACE_BRANCH+set}" ] || {
  ui_error "flow-publish.sh: no AGENT_WORKSPACE_BRANCH, the issue's branch"; exit 2; }
BRANCH=$AGENT_WORKSPACE_BRANCH
REF=refs/heads/$BRANCH
issue=${AGENT_WORKSPACE_ISSUE:-the issue}

if [ -z "$BRANCH" ]; then
  ui_ok "$issue has no branch: no library to publish"
  exit 0
fi
if ! git check-ref-format "$REF" || [ "$BRANCH" = main ]; then
  ui_error "flow-publish.sh: not an issue's branch: $BRANCH"
  exit 2
fi

published=()

# Ended with STATUS, saying why, and what was published before.
stop() {
  local status=$1 line
  shift
  ui_step "Not published"
  for line in "${published[@]+"${published[@]}"}"; do
    ui_info "published already: $line"
  done
  ui_error "flow-publish.sh: $*"
  exit "$status"
}

# git in library NAME's working copy, and in this script's worktree of it.
c() { local name=$1; shift; git -C "$LIBS_DIR/$name" "$@" </dev/null; }
w() { local name=$1; shift; git -C "$WORK/$name" "$@" </dev/null; }

# ====== ITS LIBRARIES ======

libs=()
for name in $LIBS; do
  [ -e "$LIBS_DIR/$name/.git" ] || continue
  c "$name" rev-parse -q --verify "$REF^{commit}" >/dev/null || continue
  libs+=("$name")
done
if [ ${#libs[@]} -eq 0 ]; then
  ui_ok "no library has a branch $BRANCH: nothing to publish"
  exit 0
fi

# ====== ONE AT A TIME ON A LIBRARY ======

# A run's folder DIR gone, with its worktrees, their links in .deps/ not
# followed.
clear_run() {
  local dir=$1 name
  for name in $LIBS; do
    [ -e "$dir/$name" ] || continue
    c "$name" worktree remove --force "$dir/$name" >/dev/null 2>&1 || {
      rm -rf "${dir:?}/$name"
      c "$name" worktree remove --force "$dir/$name" >/dev/null 2>&1 || true
    }
  done
  rm -rf "${dir:?}"
}

# PID and what it started, theirs too, sent TERM: a script alone would wait
# for its make to end first.
kill_tree() {
  local pid
  for pid in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$pid"; done
  kill "$1" 2>/dev/null || true
}

child=''
# The script running stopped too, then the worktrees it works in removed, and
# its libraries let go.
ended() {
  if [ -n "$child" ]; then
    kill_tree "$child"
    wait "$child" 2>/dev/null || true
  fi
  [ -z "$WORK" ] || clear_run "$WORK"
  lock_free
}

trap ended EXIT
trap 'exit 130' INT TERM HUP
for name in "${libs[@]}"; do
  lock_take "$RUNS/$name.lock" "$issue ($BRANCH) publishes it" "publish $name" || exit 2
done
# As git and the scripts say it, links resolved.
RUNS=$(cd "$RUNS" && pwd -P)
# What runs that were killed left: another's that goes on is left alone. Its
# own pid's is an older one's.
for dir in "$RUNS"/run.*; do
  [ -d "$dir" ] || continue
  pid=${dir##*.}
  [ "$pid" = "$$" ] || ! lock_alive "$pid" flow-publish.sh || continue
  ui_warn "one that ended without cleaning up (pid $pid): its worktrees removed"
  clear_run "$dir"
done
WORK=$RUNS/run.$$
mkdir "$WORK"

# ====== ITS WORKTREES ======

# A branch of library NAME, other than main and the issue's, with commits
# the issue's has too and main hasn't, here or on GitHub: pushing the
# issue's to main would push them. Nothing if none.
shares_commits() {
  local name=$1 other base
  while IFS= read -r other; do
    case $other in "$REF"|refs/heads/main) continue ;; esac
    base=$(c "$name" merge-base "$REF" "$other") || continue
    c "$name" merge-base --is-ancestor "$base" refs/heads/main 2>/dev/null && continue
    c "$name" merge-base --is-ancestor "$base" refs/remotes/origin/main 2>/dev/null && continue
    printf '%s' "${other#refs/heads/}"
    return 0
  done < <(c "$name" for-each-ref --format='%(refname)' refs/heads)
}

ui_step "$issue: $BRANCH in ${libs[*]}"
for name in "${libs[@]}"; do
  on=$(c "$name" symbolic-ref -q --short HEAD || true)
  [ "$on" != "$BRANCH" ] ||
    stop 2 "$LIBS_DIR/$name is on $BRANCH itself, the issue's branch: switch it to the branch the issue's lands on"
  if [ "$on" = main ]; then
    other=$(shares_commits "$name")
    [ -z "$other" ] ||
      stop 2 "$name: $BRANCH has commits of $other that main hasn't: pushing it would push them. Merge $other into main first, or put $LIBS_DIR/$name on it"
  fi
  c "$name" worktree add -q --detach "$WORK/$name" "$REF" >/dev/null ||
    stop 2 "no worktree of $name made at $BRANCH"
  w "$name" rev-parse HEAD >"$WORK/$name.tip"
  ui_ok "$name: $(w "$name" log -1 --format='%h %s')"
done

# ====== PUBLISHED ======

# SCRIPT ARGS, a script of this folder, on the issue's worktrees: its exit
# status. In the background, and waited for: a signal then ends both.
run() {
  local script=$1 status=0
  shift
  LIB_ISSUE_BRANCH=$BRANCH LIB_ISSUE_WORKTREES=$WORK LIB_CHECK_FAILED=$WORK/failed \
    "$ROOT/scripts/$script" "$@" </dev/null &
  child=$!
  wait "$child" || status=$?
  child=''
  return "$status"
}

# The worktree of library NAME that has the issue's branch, if one does.
holder() {
  c "$1" worktree list --porcelain | REF=$REF awk '
    /^worktree / { dir = substr($0, 10) }
    $0 == "branch " ENVIRON["REF"] { print dir }'
}

# The branch of library NAME moved to its worktree's commit, if lib-push.sh
# rebased it: what its builder gets if it's returned, and what's in main once
# it's pushed (agent-workspace then removes it).
move_branch() {
  local name=$1 old new dir
  old=$(cat "$WORK/$name.tip")
  new=$(w "$name" rev-parse HEAD)
  [ "$old" != "$new" ] || return 0
  # A commit made on it meanwhile isn't lost.
  [ "$(c "$name" rev-parse "$REF")" = "$old" ] ||
    stop 2 "$name: $BRANCH changed while it was published: run this step again"
  dir=$(holder "$name")
  if [ -n "$dir" ] && [ -d "$dir" ]; then
    git -C "$dir" reset -q --keep "$new" </dev/null ||
      stop 2 "$name: $BRANCH was rebased, and not moved to it in $dir, which has it (uncommitted changes?)"
  else
    c "$name" update-ref "$REF" "$new" "$old" ||
      stop 2 "$name: $BRANCH was rebased, and not moved to it (git update-ref)"
  fi
  echo "$new" >"$WORK/$name.tip"
  ui_info "$BRANCH moved to $(w "$name" log -1 --format='%h %s')"
}

# lib-check.sh on library NAME, or stopped: its builder's when a check
# fails, yours when what the check needs isn't there.
check() {
  local name=$1 status=0 failed
  rm -f "$WORK/failed"
  run lib-check.sh "$name" || status=$?
  [ "$status" != 0 ] || return 0
  [ "$status" != 3 ] ||
    stop 2 "$name: its tests didn't run to their end on their remote machine, above: no check failed. Run this step again once that's mended, or with LIB_CHECK_ON=local to run them here"
  failed=$(cat "$WORK/failed" 2>/dev/null || true)
  [ "$status" = 1 ] && [ -n "$failed" ] ||
    stop 2 "$name: lib-check.sh didn't run to its end (exit $status)"
  case $failed in
    deps) stop 2 "$name: its dependencies not brought up to date (the network?)" ;;
    melpazoid)
      "${MELPAZOID_DOCKER:-docker}" info >/dev/null 2>&1 </dev/null ||
        stop 2 "$name: melpazoid failed, and Docker, which it runs in, doesn't answer"
      c "$name" ls-remote -q origin HEAD >/dev/null 2>&1 ||
        stop 2 "$name: melpazoid failed, and GitHub isn't reached (the network?)" ;;
  esac
  stop 1 "$name: $failed failed on $(w "$name" log -1 --format='%h %s') (lib-check.sh $name)"
}

publish() {
  local name=$1 status checks=0 checked='' on
  on=$(c "$name" symbolic-ref -q --short HEAD || true)
  while :; do
    status=0
    run lib-push.sh "$name" || status=$?
    move_branch "$name"
    case $status in
      0) break ;;
      3) stop 3 "$name: published at $(w "$name" log -1 --format='%h %s'), but there's no Emacs to load it into: run this step again once it's there" ;;
      10)
        [ "$checked" != "$(w "$name" rev-parse HEAD)" ] ||
          stop 2 "$name: lib-check.sh passed, but recorded no pass for lib-push.sh"
        [ "$checks" -lt "$CHECKS" ] ||
          stop 2 "$name: ${on:-its branch} moved again during each of $CHECKS checks: run this step again"
        checks=$((checks + 1))
        check "$name"
        checked=$(w "$name" rev-parse HEAD) ;;
      11) stop 1 "$name: its commits conflict with ${on:-main}'s, which moved: rebase $BRANCH on it in your worktree of $name" ;;
      12) stop 1 "$name: published at $(w "$name" log -1 --format='%h %s'), but it doesn't compile or load in your Emacs, above: fix it with a commit on top" ;;
      *) stop 2 "$name: lib-push.sh refused (exit $status), above" ;;
    esac
  done
  if [ "$on" = main ]; then
    published+=("$name, on its GitHub's main: $(w "$name" log -1 --format='%h %s')")
  else
    published+=("$name, on $on, nothing pushed: $(w "$name" log -1 --format='%h %s')")
  fi
}

for name in "${libs[@]}"; do
  publish "$name"
done

ui_step "Published, and in your Emacs"
for line in "${published[@]}"; do
  ui_ok "$line"
done
