#!/usr/bin/env bash
# One of the agent libraries this config loads from its working copy
# (agent-ui, agent-workflow, agent-workspace, in ~/dev) pushed to its GitHub,
# then brought into your running Emacs (skills/agent-libraries/SKILL.md):
#
#   scripts/lib-push.sh agent-workflow         pushed, then lib-reload.sh
#   scripts/lib-push.sh agent-workflow --sync  lib-reload.sh --sync
#
# Its main is pushed only when all of these hold; else it refuses, saying
# why, nothing pushed:
#
#   1. The working copy is on main, nothing uncommitted (untracked files git
#      ignores aside).
#   2. For agent-workflow and agent-workspace: agent-ui's commits are all on
#      its GitHub. They were checked against agent-ui's working copy; their
#      CI tests them against its GitHub's.
#   3. Its GitHub's main hasn't moved (fetched). Moved: the working copy is
#      rebased on it (git pull --rebase), and it refuses: lib-check.sh checks
#      the new commit first. Its commits not rebasing without conflicts: left
#      as they were.
#   4. scripts/lib-check.sh passed on that very commit, every check (it
#      records the commit, LIB_CHECK_STAMPS/NAME/passed).
#
# Then that commit is pushed (git push origin COMMIT:main: a commit made
# since isn't), the commits pushed said, and scripts/lib-reload.sh NAME
# brings it into your Emacs. Nothing to push (its GitHub has it already):
# only the reload.
#
# AGENT_LIBS (default ~/dev) has the working copies; LIB_CHECK_STAMPS
# (default ~/.cache/agent-libraries/checked) what lib-check.sh passed on;
# lib-reload.sh's own (EMACSCLIENT...) go on to it. Exit status: 0 pushed
# (or nothing to) and loaded, 1 refused or failed (said why), 2 a wrong use,
# 3 no Emacs to load it into (pushed all the same).

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

LIBS="agent-ui agent-workflow agent-workspace"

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

LIBS_DIR=${AGENT_LIBS:-$HOME/dev}
LIBS_DIR=${LIBS_DIR%/}
DIR=$LIBS_DIR/$name
[ -f "$DIR/$name.el" ] || { ui_error "lib-push.sh: no working copy of $name in $LIBS_DIR"; exit 2; }
# The working copy as git -C takes it in the maintainer's tools: ~/dev/NAME.
# shellcheck disable=SC2088 # ~ shown, not expanded
case $DIR in
  "$HOME"/*) SHOWN="~${DIR#"$HOME"}" ;;
  *) SHOWN=$DIR ;;
esac
STAMPS=${LIB_CHECK_STAMPS:-$HOME/.cache/agent-libraries/checked}
STAMP=${STAMPS%/}/$name/passed
# git never waiting on a prompt (a password, an editor, a pager).
export GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_PAGER=cat

refuse() {
  ui_error "lib-push.sh: $name not pushed: $*"
  exit 1
}

g() { git -C "$DIR" "$@" </dev/null; }

# COMMIT in words: its short hash and subject.
said() { g log -1 --format='%h %s' "$1"; }

# ====== THE WORKING COPY ======

ui_step "$name: $SHOWN"
top=$(g rev-parse --show-toplevel 2>/dev/null) || refuse "not a git repository"
[ "$(cd "$top" && pwd -P)" = "$(cd "$DIR" && pwd -P)" ] || refuse "not a git repository of its own (in $top)"
branch=$(g symbolic-ref -q --short HEAD || true)
[ "$branch" = main ] || refuse "on ${branch:-a detached HEAD}, not main"
changes=$(g status --porcelain --untracked-files=normal)
if [ -n "$changes" ]; then
  printf '%s\n' "$changes" | head -n 10 | sed 's/^/    /'
  refuse "uncommitted changes: commit them, then lib-check.sh $name"
fi
commit=$(g rev-parse HEAD)
ui_ok "on main, nothing uncommitted: $(said "$commit")"

# ====== AGENT UI FIRST ======

UI=$LIBS_DIR/agent-ui
if [ "$name" != agent-ui ] && [ -e "$UI/.git" ]; then
  ui_step "agent-ui first"
  git -C "$UI" fetch -q origin </dev/null || refuse "agent-ui's GitHub not reached (git fetch), to tell what of it is pushed"
  ahead=$(git -C "$UI" rev-list --count refs/remotes/origin/main..HEAD) ||
    refuse "agent-ui's GitHub has no main"
  if [ "$ahead" -gt 0 ]; then
    git -C "$UI" log --format='%h %s' refs/remotes/origin/main..HEAD | sed 's/^/    /'
    refuse "agent-ui has $ahead commit(s) not on its GitHub, and $name was checked against them: lib-push.sh agent-ui first"
  fi
  [ -z "$(git -C "$UI" status --porcelain --untracked-files=normal)" ] ||
    ui_warn "agent-ui has uncommitted changes: $name was checked against them"
  ui_ok "agent-ui's commits all on its GitHub"
fi

# ====== ITS GITHUB ======

ui_step "Its GitHub"
g fetch -q origin || refuse "its GitHub not reached (git fetch origin)"
remote=$(g rev-parse -q --verify refs/remotes/origin/main) || refuse "its GitHub has no main"
if ! g merge-base --is-ancestor "$remote" "$commit"; then
  moved=$(g rev-list --count "$commit..$remote")
  if ! g pull -q --rebase origin main; then
    g rebase --abort >/dev/null 2>&1 || true
    refuse "its GitHub's main moved ($moved new commits), and its commits don't rebase on it without conflicts: left as they were. Rebase them (git -C $SHOWN pull --rebase), then lib-check.sh $name"
  fi
  commit=$(g rev-parse HEAD)
  remote=$(g rev-parse refs/remotes/origin/main)
  if [ "$commit" != "$remote" ]; then
    refuse "its GitHub's main moved ($moved new commits): rebased on it, now at $(said "$commit"). lib-check.sh $name on it, then lib-push.sh $name"
  fi
  ui_info "its GitHub's main moved ($moved new commits), none of yours: brought up to it"
fi

pushed=0
if [ "$commit" = "$remote" ]; then
  ui_ok "nothing to push: its GitHub's main is $(said "$commit") already"
else
  ui_ok "its GitHub's main at $(said "$remote"): $(g rev-list --count "$remote..$commit") commit(s) to push"

  # ====== WHAT LIB-CHECK PASSED ON ======

  ui_step "lib-check.sh"
  passed=$(head -n 1 "$STAMP" 2>/dev/null || true)
  if [ "$passed" != "$commit" ]; then
    if [ -n "$passed" ] && g cat-file -e "$passed^{commit}" 2>/dev/null; then
      ui_info "it passed last on $(said "$passed")"
    fi
    refuse "lib-check.sh hasn't passed on $(said "$commit") (every check, nothing uncommitted): lib-check.sh $name, then lib-push.sh $name"
  fi
  ui_ok "every check passed on it"

  # ====== PUSHED ======

  ui_step "Pushed"
  commits=$(g log --format='%h %s' "$remote..$commit")
  g push -q origin "$commit:refs/heads/main" ||
    refuse "git push failed (its GitHub moved meanwhile?): lib-push.sh $name again"
  while IFS= read -r line; do
    ui_ok "$line"
  done <<<"$commits"
  pushed=1
fi

# ====== INTO YOUR EMACS ======

status=0
if [ "$sync" = 1 ]; then
  "$ROOT/scripts/lib-reload.sh" "$name" --sync || status=$?
else
  "$ROOT/scripts/lib-reload.sh" "$name" || status=$?
fi
where='on its GitHub'
[ "$pushed" = 0 ] || where=pushed
case $status in
  0) ;;
  3) ui_error "lib-push.sh: $name $where, not loaded: no Emacs to reach; lib-reload.sh $name once it runs"
     exit 3 ;;
  *) ui_error "lib-push.sh: $name $where, not loaded: lib-reload.sh $name once fixed"
     exit 1 ;;
esac
