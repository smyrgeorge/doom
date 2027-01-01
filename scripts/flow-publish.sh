#!/usr/bin/env bash
# An issue's changes to the agent libraries published, or several issues'
# together, as a step of a flow (`run: scripts/flow-publish.sh'), by
# agent-workspace's coordinator, not an agent
# (skills/agent-libraries/SKILL.md):
#
#   AGENT_WORKSPACE_BRANCH=feat/x-y scripts/flow-publish.sh
#   AGENT_WORKSPACE_BATCH=$'x feat/x-y\nz feat/z-w' scripts/flow-publish.sh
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
# Several issues (the flow's batch: says how many at most): in each library,
# the branches it has are put on top of each other, in the order given, on
# its GitHub's main (or the branch its working copy is on). That's done in
# every library before the first check: branches that conflict end it with 1,
# nothing checked. Then the last commit of each library is checked once,
# pushed with those below it, and loaded once. What it lands on having moved
# meanwhile, they're put on it again, from the branches as they were, and
# checked again. An issue's branch moves only once its library is published,
# to its own last commit there: till then it has no commit of another's, and a
# run that fails leaves it as it was. Which issue is at fault isn't said: the
# coordinator tries fewer at a time, down to one alone.
#
# Killed between the push and the branches moved: LIB_PUBLISH_DIR/NAME.moves
# says where they go, and the next run on that library moves them first.
#
# Run twice, it passes: what's published already is only loaded again.
#
# Several run at once, on different libraries. Each takes a lock for every
# library it publishes (LIB_PUBLISH_DIR/NAME.lock, scripts/lock.sh), in the
# order above, so that no two wait for each other: one on the same library
# waits, saying which it waits for. What one killed left there is removed by
# the next. Their full checks take turns when their tests run here, and
# overlap when these run on a remote machine (lib-check.sh); their loads into
# your Emacs take turns (lib-reload.sh). A library
# and one it's built on: the coordinator keeps their publishes apart (reads,
# in .agent-workspace/crew.json), these locks don't.
#
# Its environment, the coordinator's: AGENT_WORKSPACE_BATCH, a line for each
# issue, its id, a space and its branch (empty: it has none, nothing to do);
# without it, AGENT_WORKSPACE_BRANCH, and AGENT_WORKSPACE_ISSUE, said. The
# scripts' own (AGENT_LIBS, EMACSCLIENT, LIB_CHECK_STAMPS...) go on to them.
#
# Exit status: 0 published, or nothing to; 1 the change's fault, for its
# builder (a check fails, its commits conflict with what's there, it doesn't
# compile or load in your Emacs); anything else is for you: 3 published but
# no Emacs to load it into, 4 published but Emacs is to restart (a struct's
# slots changed while it holds records of it), 2 the rest (something
# uncommitted in ~/dev/NAME, no network, no Docker, the tests' remote machine failing, commits of another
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
  *) ui_error "flow-publish.sh: it takes no argument: the issues are AGENT_WORKSPACE_BATCH, or one's branch AGENT_WORKSPACE_BRANCH"; exit 2 ;;
esac

# ====== ITS ISSUES ======

# ISSUES[i]'s branch is BRANCHES[i], maybe empty.
ISSUES=() BRANCHES=()
if [ -n "${AGENT_WORKSPACE_BATCH:-}" ]; then
  while read -r id branch; do
    [ -n "$id" ] || continue
    ISSUES+=("$id")
    BRANCHES+=("$branch")
  done <<<"$AGENT_WORKSPACE_BATCH"
elif [ -n "${AGENT_WORKSPACE_BRANCH+set}" ]; then
  ISSUES=("${AGENT_WORKSPACE_ISSUE:-the issue}")
  BRANCHES=("$AGENT_WORKSPACE_BRANCH")
fi
[ ${#ISSUES[@]} -gt 0 ] || {
  ui_error "flow-publish.sh: no AGENT_WORKSPACE_BRANCH, the issue's branch, nor AGENT_WORKSPACE_BATCH, several issues'"; exit 2; }

# BATCH: 1 with several issues. issue, BRANCH: the one's; with several, all of
# them, to say.
BATCH=0 issue='' BRANCH=''
[ ${#ISSUES[@]} -eq 1 ] || BATCH=1
for i in "${!ISSUES[@]}"; do
  issue=${issue:+$issue, }${ISSUES[$i]}
  branch=${BRANCHES[$i]}
  [ -n "$branch" ] || continue
  if ! git check-ref-format "refs/heads/$branch" || [ "$branch" = main ]; then
    ui_error "flow-publish.sh: not an issue's branch: $branch"
    exit 2
  fi
  BRANCH=${BRANCH:+$BRANCH, }$branch
done
if [ -z "$BRANCH" ]; then
  if [ "$BATCH" = 1 ]; then
    ui_ok "$issue have no branch: no library to publish"
  else
    ui_ok "$issue has no branch: no library to publish"
  fi
  exit 0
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

# Library NAME has BRANCH.
has() { [ -n "$2" ] && c "$1" rev-parse -q --verify "refs/heads/$2^{commit}" >/dev/null; }

# COMMIT of library NAME, its short hash and subject.
said() { c "$1" log -1 --format='%h %s' "$2"; }

# ====== ITS LIBRARIES ======

libs=()
for name in $LIBS; do
  [ -e "$LIBS_DIR/$name/.git" ] || continue
  for branch in "${BRANCHES[@]}"; do
    has "$name" "$branch" || continue
    libs+=("$name")
    break
  done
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
holds="$issue ($BRANCH) publishes it"
[ "$BATCH" = 0 ] || holds="$issue publish it together"
for name in "${libs[@]}"; do
  lock_take "$RUNS/$name.lock" "$holds" "publish $name" || exit 2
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

# ====== THE BRANCHES MOVED ======

# The worktree of library NAME that has BRANCH, if one does.
holder() {
  c "$1" worktree list --porcelain | REF=refs/heads/$2 awk '
    /^worktree / { dir = substr($0, 10) }
    $0 == "branch " ENVIRON["REF"] { print dir }'
}

# BRANCH of library NAME, at OLD, moved to NEW, with the worktree that has it.
# 1: it isn't, UNMOVED saying why.
UNMOVED=''
move() {
  local name=$1 branch=$2 old=$3 new=$4 dir
  dir=$(holder "$name" "$branch")
  if [ -n "$dir" ] && [ -d "$dir" ]; then
    git -C "$dir" reset -q --keep "$new" </dev/null || {
      UNMOVED="$branch was rebased, and not moved to it in $dir, which has it (uncommitted changes?)"
      return 1
    }
  else
    c "$name" update-ref "refs/heads/$branch" "$new" "$old" || {
      UNMOVED="$branch was rebased, and not moved to it (git update-ref)"
      return 1
    }
  fi
  ui_info "$branch moved to $(said "$name" "$new")"
}

# Library NAME's NAME.moves (record, below), what it pushed being published:
# each branch moved. One with a commit made on it since is left, named in
# CHANGED. One that can't be moved stays in the file for the next run: 1.
CHANGED=''
settle() {
  local name=$1 branch old new at left=''
  CHANGED=''
  while read -r branch old new; do
    at=$(c "$name" rev-parse -q --verify "refs/heads/$branch") || continue
    [ "$at" != "$new" ] || continue
    if [ "$at" != "$old" ]; then
      CHANGED=${CHANGED:+$CHANGED, }$branch
    elif ! move "$name" "$branch" "$old" "$new"; then
      left=$left$branch' '$old' '$new$'\n'
    fi
  done < <(sed 1d "$RUNS/$name.moves")
  if [ -n "$left" ]; then
    { sed -n 1p "$RUNS/$name.moves"; printf '%s' "$left"; } >"$WORK/moves"
    mv -f "$WORK/moves" "$RUNS/$name.moves"
    return 1
  fi
  rm -f "${RUNS:?}/${name:?}.moves"
}

# What a run killed as it pushed several issues left to move.
for name in "${libs[@]}"; do
  [ -f "$RUNS/$name.moves" ] || continue
  read -r target tip <"$RUNS/$name.moves" || true
  case $target in
    refs/remotes/*) c "$name" fetch -q origin || stop 2 "$name: its GitHub not reached (git fetch origin)" ;;
  esac
  if c "$name" merge-base --is-ancestor "$tip" "$target" 2>/dev/null; then
    ui_warn "$name: one that ended without cleaning up published $(said "$name" "$tip"): its branches moved"
    settle "$name" || stop 2 "$name: $UNMOVED"
  else
    rm -f "${RUNS:?}/${name:?}.moves"
  fi
done

# ====== ITS WORKTREES ======

# A branch of library NAME, other than main and the issues' (of which BRANCH
# is one), with commits BRANCH has too and main hasn't, here or on GitHub:
# pushing BRANCH to main would push them. Nothing if none.
shares_commits() {
  local name=$1 ref=refs/heads/$2 other base branch
  while IFS= read -r other; do
    [ "$other" != refs/heads/main ] || continue
    for branch in "${BRANCHES[@]}"; do
      [ "$other" != "refs/heads/$branch" ] || continue 2
    done
    base=$(c "$name" merge-base "$ref" "$other") || continue
    c "$name" merge-base --is-ancestor "$base" refs/heads/main 2>/dev/null && continue
    c "$name" merge-base --is-ancestor "$base" refs/remotes/origin/main 2>/dev/null && continue
    printf '%s' "${other#refs/heads/}"
    return 0
  done < <(c "$name" for-each-ref --format='%(refname)' refs/heads)
}

# The branch library NAME's working copy is on; nothing: a detached HEAD.
copy_on() { c "$1" symbolic-ref -q --short HEAD || true; }

# Several issues' branches of library NAME on top of each other, on what they
# land on as it's now, its worktree at the last one's commit. From the
# branches as they were at the start (NAME.tips: ISSUE BRANCH COMMIT each),
# whatever was put together before. In NAME.stack, for each: ISSUE BRANCH, its
# commit at the start, and its own last one there; in NAME.on, NAME.base and
# NAME.top, the branch it lands on, its ref, and the last commit.
stack() {
  local name=$1 on base top id branch old new
  on=$(copy_on "$name")
  [ -n "$on" ] || stop 2 "$LIBS_DIR/$name is on a detached HEAD, not a branch"
  base=refs/heads/$on
  if [ "$on" = main ]; then
    c "$name" fetch -q origin || stop 2 "$name: its GitHub not reached (git fetch origin)"
    base=refs/remotes/origin/main
  fi
  # Its GitHub empty, a new library's: on its main here, if it has one.
  top=$(c "$name" rev-parse -q --verify "$base^{commit}" || c "$name" rev-parse -q --verify "refs/heads/$on^{commit}" || true)
  : >"$WORK/$name.stack"
  while read -r id branch old; do
    new=$old
    if [ -z "$top" ] || w "$name" merge-base --is-ancestor "$top" "$old"; then
      top=$old
    elif ! w "$name" merge-base --is-ancestor "$old" "$top"; then
      w "$name" checkout -q --detach "$old" || stop 2 "$name: its worktree not put on $branch"
      # The same commits each time, so that what passed on them still counts;
      # and no branch moved by the user's rebase.updateRefs.
      if ! w "$name" -c rebase.updateRefs=false rebase -q --committer-date-is-author-date "$top" >"$WORK/rebase.log" 2>&1; then
        if [ -z "$(w "$name" diff --name-only --diff-filter=U)" ]; then
          sed 's/^/    /' "$WORK/rebase.log" >&2
          stop 2 "$name: $branch not rebased, above, though nothing conflicts"
        fi
        w "$name" diff --name-only --diff-filter=U | sed 's/^/    /'
        w "$name" rebase --abort >/dev/null 2>&1 || true
        stop 1 "$name: the branches of $issue conflict with each other, or with $on's commits, in the files above: nothing of it pushed, each branch left as it was"
      fi
      new=$(w "$name" rev-parse HEAD)
      top=$new
    fi
    echo "$id $branch $old $new" >>"$WORK/$name.stack"
  done <"$WORK/$name.tips"
  w "$name" checkout -q --detach "$top" || stop 2 "$name: its worktree not put on $top"
  echo "$on" >"$WORK/$name.on"
  echo "$base" >"$WORK/$name.base"
  echo "$top" >"$WORK/$name.top"
}

ui_step "$issue: $BRANCH in ${libs[*]}"
for name in "${libs[@]}"; do
  on=$(copy_on "$name")
  : >"$WORK/$name.tips"
  for i in "${!ISSUES[@]}"; do
    branch=${BRANCHES[$i]}
    has "$name" "$branch" || continue
    [ "$on" != "$branch" ] ||
      stop 2 "$LIBS_DIR/$name is on $branch itself, the issue's branch: switch it to the branch the issue's lands on"
    if [ "$on" = main ]; then
      other=$(shares_commits "$name" "$branch")
      [ -z "$other" ] ||
        stop 2 "$name: $branch has commits of $other that main hasn't: pushing it would push them. Merge $other into main first, or put $LIBS_DIR/$name on it"
    fi
    tip=$(c "$name" rev-parse "refs/heads/$branch")
    echo "${ISSUES[$i]} $branch $tip" >>"$WORK/$name.tips"
    # The first one's: stack puts the others on it.
    [ -e "$WORK/$name" ] || c "$name" worktree add -q --detach "$WORK/$name" "$tip" >/dev/null ||
      stop 2 "no worktree of $name made at $branch"
    if [ "$BATCH" = 1 ]; then
      ui_ok "${ISSUES[$i]}: $name: $(said "$name" "$tip")"
    else
      echo "$tip" >"$WORK/$name.tip"
      ui_ok "$name: $(said "$name" "$tip")"
    fi
  done
done
if [ "$BATCH" = 1 ]; then
  for i in "${!ISSUES[@]}"; do
    grep -q "^${ISSUES[$i]} " "$WORK"/*.tips || ui_ok "${ISSUES[$i]}: no library has its branch, nothing to publish"
  done
  # Each of them, before the first check.
  for name in "${libs[@]}"; do
    stack "$name"
    ui_ok "$name: together, up to $(said "$name" "$(cat "$WORK/$name.top")")"
  done
fi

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

# One issue's branch of library NAME moved to its worktree's commit, if
# lib-push.sh rebased it: what its builder gets if it's returned, and what's
# in main once it's pushed (agent-workspace then removes it).
move_branch() {
  local name=$1 old new
  old=$(cat "$WORK/$name.tip")
  new=$(w "$name" rev-parse HEAD)
  [ "$old" != "$new" ] || return 0
  # A commit made on it meanwhile isn't lost.
  [ "$(c "$name" rev-parse "refs/heads/$BRANCH")" = "$old" ] ||
    stop 2 "$name: $BRANCH changed while it was published: run this step again"
  move "$name" "$BRANCH" "$old" "$new" || stop 2 "$name: $UNMOVED"
  echo "$new" >"$WORK/$name.tip"
}

# Where several issues' branches of library NAME go once it's published, as
# stack says, noted before the push: NAME.moves, the ref it lands on and the
# commit, then BRANCH OLD NEW each.
record() {
  local name=$1 id branch old new
  {
    echo "$(cat "$WORK/$name.base") $(cat "$WORK/$name.top")"
    while read -r id branch old new; do echo "$branch $old $new"; done <"$WORK/$name.stack"
  } >"$WORK/moves"
  mv -f "$WORK/moves" "$RUNS/$name.moves"
}

# Several issues' branches of library NAME moved if lib-push.sh published it,
# else left as they were.
move_branches() {
  local name=$1
  if ! c "$name" merge-base --is-ancestor "$(cat "$WORK/$name.top")" "$(cat "$WORK/$name.base")" 2>/dev/null; then
    rm -f "${RUNS:?}/${name:?}.moves"
    return 0
  fi
  settle "$name" || stop 2 "$name: published, but $UNMOVED"
  [ -z "$CHANGED" ] ||
    stop 2 "$name: published, but $CHANGED changed meanwhile, and is left as it is: run this step again"
}

# lib-check.sh on library NAME, or stopped: its builder's when a check
# fails, yours when what the check needs isn't there.
check() {
  local name=$1 status=0 failed together=''
  [ "$BATCH" = 0 ] || together=", the last of $issue together: nothing of it pushed, each branch left as it was"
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
  stop 1 "$name: $failed failed on $(w "$name" log -1 --format='%h %s') (lib-check.sh $name)$together"
}

publish() {
  local name=$1 status checks=0 checked='' on id branch old new line
  while :; do
    on=$(copy_on "$name")
    status=0
    if [ "$BATCH" = 1 ]; then
      [ "$on" = "$(cat "$WORK/$name.on")" ] || stack "$name"
      record "$name"
      run lib-push.sh "$name" || status=$?
      move_branches "$name"
      # What it lands on moved: lib-push.sh rebased them all, or couldn't.
      if [ "$status" = 11 ] || [ "$(w "$name" rev-parse HEAD)" != "$(cat "$WORK/$name.top")" ]; then
        stack "$name"
        ui_info "$name: put together again on $on, up to $(said "$name" "$(cat "$WORK/$name.top")")"
        continue
      fi
    else
      run lib-push.sh "$name" || status=$?
      move_branch "$name"
    fi
    case $status in
      0) break ;;
      3) stop 3 "$name: published at $(w "$name" log -1 --format='%h %s'), but there's no Emacs to load it into: run this step again once it's there" ;;
      4) stop 4 "$name: published at $(w "$name" log -1 --format='%h %s'), not loaded: the slots of a struct your Emacs holds changed, above. Nothing to fix: restart Emacs (scripts/restart.sh), then run this step again" ;;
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
  line="$name, on its GitHub's main"
  [ "$on" = main ] || line="$name, on $on, nothing pushed"
  if [ "$BATCH" = 1 ]; then
    while read -r id branch old new; do
      published+=("$id: $line: $(said "$name" "$new")")
    done <"$WORK/$name.stack"
  else
    published+=("$line: $(w "$name" log -1 --format='%h %s')")
  fi
}

for name in "${libs[@]}"; do
  publish "$name"
done

ui_step "Published, and in your Emacs"
for line in "${published[@]}"; do
  ui_ok "$line"
done
