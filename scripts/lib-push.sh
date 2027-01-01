#!/usr/bin/env bash
# One of the agent libraries this config loads from its working copy
# (agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram,
# agent-workspace-remote, agent-panel, in ~/dev) pushed to its GitHub, then
# brought into your running Emacs (skills/agent-libraries/SKILL.md); or, its
# working copy on another branch than main, landed on that branch there,
# nothing pushed:
#
#   scripts/lib-push.sh agent-workflow         pushed, then lib-reload.sh
#   scripts/lib-push.sh agent-workflow --sync  lib-reload.sh --sync
#
# What it pushes: the branch of a crew's agent's own worktree of the
# library, when the agent running it has one (scripts/lib-where.sh), or
# scripts/flow-publish.sh's, on the issue's branch; else the working copy's
# main. It's pushed only when all of these hold; else it refuses, saying why, nothing
# pushed:
#
#   1. The agent's worktree, if it pushes from one: a worktree of the
#      working copy's repository, on a branch, nothing uncommitted.
#   2. The working copy is on main (on another branch: below), nothing
#      uncommitted (untracked files git ignores aside): its main is moved to
#      what's pushed.
#   3. For agent-workflow, agent-workspace, agent-workspace-telegram and
#      agent-workspace-remote: the commits of the agent-ui they were checked
#      against (the agent's worktree of it on the same branch, else its
#      working copy) all on its GitHub; for the last two, agent-workspace's
#      too. Their CI tests them against their GitHub's.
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
#      from it). A --quick pass isn't one.
#
# Then that commit is pushed (git push origin COMMIT:main: a commit made
# since isn't), the commits pushed said, the working copy's main moved to it
# (git merge --ff-only: the agent's branch is then in its main, and
# agent-workspace removes its worktree once the issue is closed), and
# scripts/lib-reload.sh NAME brings it into your Emacs. Nothing to push (its
# GitHub has it already): main moved to it, and the reload.
#
# The working copy on another branch (a big change you build there, and merge
# into main yourself once it's complete): the commit lands on that branch,
# and nothing is pushed, that branch neither; its GitHub isn't even asked. 1,
# 2 and 6 hold all the same, 3 to 5 don't apply (they're about what's
# pushed). That branch moved, the agent's not on it: the agent's is rebased
# on it (git rebase BRANCH), and it refuses, as for its GitHub's main; its
# commits conflicting: left as they were. Else the branch is moved to the
# commit (git merge --ff-only) and lib-reload.sh loads it. The branch is
# the one the working copy is on, whatever its name: back on main, it
# pushes again. On a detached HEAD: refused.
#
# AGENT_LIBS (default ~/dev) has the working copies; AGENT_REPOSITORIES and
# AGENT_WORKSPACE_AGENT tell an agent's worktree (scripts/lib-where.sh);
# LIB_CHECK_STAMPS (default ~/.cache/agent-libraries/checked) what
# lib-check.sh passed on; lib-reload.sh's own (EMACSCLIENT...) go on to it.
# Exit status: 0 pushed or landed (or nothing to) and loaded, 1 refused or
# failed (said why), 2 a wrong use, 3 no Emacs to load it into (pushed or
# landed all the same), 4 pushed or landed, not loaded: a struct's slots
# changed, and Emacs is to restart. For scripts/flow-publish.sh
# (LIB_ISSUE_BRANCH set), told apart from the other failures: 10 its commit is to check first (rebased, or
# no pass recorded), 11 its commits conflict, 12 pushed or landed, but it
# doesn't compile or load in your Emacs.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lib-where.sh
. "$ROOT/scripts/lib-where.sh"

LIBS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"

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
# Its main file in what's pushed: a new library's working copy hasn't it before
# its first push from a worktree.
[ -f "$DIR/$name.el" ] || {
  if [ -d "$DIR" ]; then
    ui_error "lib-push.sh: no $name.el in $DIR"
  else
    ui_error "lib-push.sh: no working copy of $name in $LIBS_DIR"
  fi
  exit 2
}
# As git -C takes them in the builder's and the reviewer's tools: ~/ for your home folder.
SHOWN=$(lib_shown "$DIR")
COPY_SHOWN=$(lib_shown "$COPY")
STAMPS=${LIB_CHECK_STAMPS:-$HOME/.cache/agent-libraries/checked}
STAMPS=${STAMPS%/}/$name
# git never waiting on a prompt (a password, an editor, a pager).
export GIT_TERMINAL_PROMPT=0 GIT_EDITOR=true GIT_PAGER=cat

# The branch the working copy is on (nothing: a detached HEAD): main, what's
# pushed; another, where it lands instead, nothing pushed.
target=$(lib_branch "$COPY")
done_word=pushed
[ -z "$target" ] || [ "$target" = main ] || done_word=landed

refuse() {
  ui_error "lib-push.sh: $name not $done_word: $*"
  exit 1
}

# Refused as STATUS says when flow-publish.sh asks (above), as 1 to anyone else.
refuse_as() {
  local status=$1
  shift
  [ -n "${LIB_ISSUE_BRANCH:-}" ] || status=1
  ui_error "lib-push.sh: $name not $done_word: $*"
  exit "$status"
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

# lib-check.sh passed on $commit, every check, or refused.
checked() {
  local last
  ui_step "lib-check.sh"
  if [ ! -f "$STAMPS/$commit/passed" ]; then
    last=$(last_passed)
    [ -z "$last" ] || ui_info "it passed last on $(said "$last")"
    [ ! -f "$STAMPS/$commit/quick" ] || ui_info "only a quick check passed on it (lib-check.sh --quick)"
    refuse_as 10 "lib-check.sh hasn't passed on $(said "$commit") (every check, nothing uncommitted): lib-check.sh $name, then lib-push.sh $name"
  fi
  ui_ok "every check passed on it"
}

# ====== YOUR WORKTREE ======

if [ "$LIB_WORKTREE" = 1 ]; then
  ui_step "$name: your worktree, $SHOWN"
  own_repository "$DIR" "your worktree"
  [ -e "$COPY/.git" ] && [ "$(common_dir "$DIR")" = "$(common_dir "$COPY")" ] ||
    refuse "your worktree isn't one of $COPY_SHOWN"
  branch=$LIB_BRANCH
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
[ -n "$target" ] || refuse "$COPY_SHOWN is on a detached HEAD, not a branch"
if uncommitted "$COPY"; then
  if [ "$LIB_WORKTREE" = 1 ]; then
    refuse "uncommitted changes in $COPY_SHOWN, whose $target it moves: the user's, to commit or put away"
  fi
  refuse "uncommitted changes: commit them, then lib-check.sh $name"
fi
[ "$LIB_WORKTREE" = 1 ] || commit=$(g rev-parse HEAD)
ui_ok "on $target, nothing uncommitted: $(said "refs/heads/$target")"

# ====== AGENT UI FIRST ======
# And agent-workspace before those built on it: the libraries it's built on,
# their commits it was checked against all on their GitHub.

# BASE, at its checkout CHECKOUT, pushed first: its commits all on its
# GitHub, or refused.
pushed_first() {
  local base=$1 checkout=$2 ahead on
  ui_step "$base first: $(lib_shown "$checkout")"
  git -C "$checkout" fetch -q origin </dev/null || refuse "$base's GitHub not reached (git fetch), to tell what of it is pushed"
  ahead=$(git -C "$checkout" rev-list --count refs/remotes/origin/main..HEAD) ||
    refuse "$base's GitHub has no main"
  if [ "$ahead" -gt 0 ]; then
    git -C "$checkout" log --format='%h %s' refs/remotes/origin/main..HEAD | sed 's/^/    /'
    # Its working copy on another branch: lib-push.sh wouldn't push it.
    on=$(lib_branch "$LIBS_DIR/$base")
    [ "$on" = main ] ||
      refuse "$base has $ahead commit(s) not on its GitHub, and $name was checked against them: its working copy is on ${on:-a detached HEAD}, the user's to merge into main and push first"
    refuse "$base has $ahead commit(s) not on its GitHub, and $name was checked against them: lib-push.sh $base first"
  fi
  [ -z "$(git -C "$checkout" status --porcelain --untracked-files=normal)" ] ||
    ui_warn "$base has uncommitted changes: $name was checked against them"
  ui_ok "$base's commits all on its GitHub"
}

# ====== PUSHED TO ITS GITHUB ======
# The working copy on main.

push_main() {
  local remote heads moved range commits line
  where='on its GitHub'

  if lib_on_agent_ui "$name" && [ -e "$LIB_AGENT_UI/.git" ]; then
    pushed_first agent-ui "$LIB_AGENT_UI"
  fi
  if lib_on_agent_workspace "$name" && [ -e "$LIB_AGENT_WORKSPACE/.git" ]; then
    pushed_first agent-workspace "$LIB_AGENT_WORKSPACE"
  fi

  # Its GitHub.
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
      refuse_as 11 "its GitHub's main moved ($moved new commits), and its commits don't rebase on it without conflicts: left as they were. Rebase them (git -C $SHOWN rebase origin/main), then lib-check.sh $name"
    fi
    commit=$(g rev-parse HEAD)
    remote=$(g rev-parse refs/remotes/origin/main)
    if [ "$commit" != "$remote" ]; then
      refuse_as 10 "its GitHub's main moved ($moved new commits): rebased on it, now at $(said "$commit"). lib-check.sh $name on it, then lib-push.sh $name"
    fi
    ui_info "its GitHub's main moved ($moved new commits), none of yours: brought up to it"
  fi

  # The working copy's main, moved to the commit once pushed: nothing of its
  # own left behind.
  if ! c merge-base --is-ancestor main "$commit"; then
    c log --format='%h %s' "$commit..main" | sed 's/^/    /'
    refuse "$COPY_SHOWN's main has $(c rev-list --count "$commit..main") commit(s) $(said "$commit") hasn't, not on its GitHub: the user's, to push or drop first"
  fi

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

    checked

    ui_step "Pushed"
    commits=$(g log --format='%h %s' "$range")
    g push -q origin "$commit:refs/heads/main" ||
      refuse "git push failed (its GitHub moved meanwhile?): lib-push.sh $name again"
    while IFS= read -r line; do
      ui_ok "$line"
    done <<<"$commits"
    where=pushed
  fi
}

# ====== LANDED ON ANOTHER BRANCH ======
# The working copy on another branch than main: nothing pushed, its GitHub
# not asked.

land() {
  local tip moved
  tip=$(c rev-parse "refs/heads/$target")
  where="on $COPY_SHOWN's $target"
  ui_step "$COPY_SHOWN's $target, not its GitHub"
  if ! g merge-base --is-ancestor "$tip" "$commit"; then
    moved=$(g rev-list --count "$commit..$tip")
    if ! g rebase -q "refs/heads/$target" >/dev/null 2>&1; then
      g rebase --abort >/dev/null 2>&1 || true
      refuse_as 11 "$COPY_SHOWN's $target moved ($moved new commits), and its commits don't rebase on it without conflicts: left as they were. Rebase them (git -C $SHOWN rebase $target), then lib-check.sh $name"
    fi
    commit=$(g rev-parse HEAD)
    if [ "$commit" != "$tip" ]; then
      refuse_as 10 "$COPY_SHOWN's $target moved ($moved new commits): rebased on it, now at $(said "$commit"). lib-check.sh $name on it, then lib-push.sh $name"
    fi
    ui_info "$COPY_SHOWN's $target moved ($moved new commits), none of yours: brought up to it"
  fi
  if [ "$commit" != "$tip" ]; then
    g log --format='%h %s' "$tip..$commit" | sed 's/^/    /'
    ui_ok "$(g rev-list --count "$tip..$commit") commit(s) to land"
  else
    ui_ok "nothing to land: it's at $(said "$commit") already"
  fi
  # Your worktree with nothing of its own: as nothing to push. The working
  # copy itself: its commit is what's landed.
  if [ "$commit" != "$tip" ] || [ "$LIB_WORKTREE" = 0 ]; then
    checked
  fi
  ui_info "nothing pushed to its GitHub: $target is the user's to merge into main and push"
}

if [ "$target" = main ]; then
  push_main
else
  land
fi

if [ "$(c rev-parse "refs/heads/$target")" != "$commit" ]; then
  ui_step "$COPY_SHOWN's $target"
  # Still on it: git merge moves the branch it's on now.
  if [ "$(lib_branch "$COPY")" != "$target" ] || ! c merge -q --ff-only "$commit" >/dev/null; then
    [ "$target" = main ] || refuse "$COPY_SHOWN's $target not moved to it (git merge --ff-only): lib-push.sh $name again"
    ui_error "lib-push.sh: $name $where, but $COPY_SHOWN's main not moved to it (git merge --ff-only): move it, then lib-reload.sh $name"
    exit 1
  fi
  ui_ok "moved to $(said "$commit")"
  [ "$LIB_WORKTREE" = 0 ] || ui_info "your branch is in its $target: your worktree goes once the issue is closed"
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
  4) ui_error "lib-push.sh: $name $where, not loaded: the slots of a struct your Emacs holds changed, above. Nothing to fix: restart Emacs (scripts/restart.sh, the user's to run), which loads it"
     exit 4 ;;
  12) ui_error "lib-push.sh: $name $where, not loaded: it doesn't compile or load in your Emacs"
     exit 12 ;;
  *) ui_error "lib-push.sh: $name $where, not loaded: lib-reload.sh $name once fixed"
     exit 1 ;;
esac
