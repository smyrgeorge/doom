#!/usr/bin/env bash
# The checks of one of the agent libraries this config loads from its working
# copy (agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram,
# agent-workspace-remote, agent-panel, in ~/dev), as its CI runs them: all of
# them pass before its commits are pushed (skills/agent-libraries/SKILL.md).
#
#   scripts/lib-check.sh agent-workflow              every check
#   scripts/lib-check.sh agent-workflow --no-update  its dependencies as they are
#   scripts/lib-check.sh agent-ui --from test        from that check on
#   scripts/lib-check.sh agent-ui --no-wait          fail if another check runs
#   scripts/lib-check.sh agent-ui --link-deps        a worktree's .deps/, no check
#   scripts/lib-check.sh agent-ui --quick [TEST...]  the tests that cover the
#                                                    change alone, not to push
#
# What it checks: the commit of a crew's agent's own worktree of the library,
# when the agent running it has one (scripts/lib-where.sh: a builder's or a reviewer's,
# on its issue's branch); else the working copy's.
#
# In order, stopping at the first that fails, its log's last lines shown,
# but for melpazoid, which needs nothing of the tests: it runs beside them,
# started with them (--from test: both; --from melpazoid: it alone), each
# said as it ends; both waited for, the run failing if either does, each
# failure shown:
#
#   deps       make deps, then each clone in its .deps/ at its latest commit,
#              as CI tests against them (--no-update: left as they are); a
#              link to a checkout elsewhere, not a clone in a .deps/ (Agent
#              UI's working copy, straight's repository of a package), left
#              as it is. An agent's worktree's .deps/ (git ignores it: a new
#              worktree has none) first gets what it lacks of the working
#              copy's linked, not cloned again, and agent-ui (and
#              agent-workspace) linked to the checkout it's checked against
#   compile    make compile: the package and its tests, a warning an error.
#              On a Mac, in Docker (below)
#   alone      each file of the package compiled alone, as melpazoid does: a
#              function of another file called without its declare-function;
#              JOBS files at once (scripts/lib-compile.sh). On a Mac, in
#              Docker (below)
#   lint       make lint: package-lint and checkdoc
#   test       make test, the times of its files (TEST_TIMES) kept a library,
#              not a checkout: a new worktree's run starts the slowest first.
#              On a remote machine when this project lists one labelled
#              heavy, else on this one: on a Mac, in Docker (both below)
#   melpazoid  make melpazoid (Docker), and no finding in its report: a
#              section "with ..." (its forward declarations, package and
#              layout are information). A new library's GitHub empty, its
#              LICENSE committed: "Add a LICENSE file" taken as information
#              when it's melpazoid's only error or warning (GitHub's API,
#              which it asks for the license, sees none before the first
#              push), and said
#
# agent-workflow, agent-workspace, agent-workspace-telegram and
# agent-workspace-remote are checked against Agent UI's working copy
# (AGENT_UI: agent-ui beside them), as this config uses them with it, and
# agent-workspace-telegram and agent-workspace-remote against Agent
# workspace's too (AGENT_WORKSPACE); from an agent's worktree, against its own
# worktree of each when that's on the same branch (its issue changes it too).
#
# --link-deps: an agent's worktree's .deps/ set up as `deps' first does (what
# it lacks of the working copy's linked), to run a few tests before the
# checks (make test TEST_FILES=...). Nothing else: no check, nothing fetched
# or recorded, no lock nor place waited for. The working copy's own .deps/ is
# left as it is.
#
# --quick: a change checked while it's built and reviewed, the full check
# left to what publishes it (scripts/flow-publish.sh). compile and lint, at
# once, then alone, then make test on the test files that cover what changed
# since the branch the working copy is on (scripts/lib-tests.sh), and the
# TESTs named (a path, a name, or short: minimap). No melpazoid, and no
# deps: nothing fetched, an agent's worktree's .deps/ set up as --link-deps
# does. It says the test files it ran, and the files changed that none
# covers. JOBS (its tests' default: 4): test files at once, for the libraries
# whose tests run so.
#
# An agent's worktree's .deps itself a link (to the working copy's, say): git
# ignores the folder, not a link, so nothing would be recorded, and a check
# would write through it. --link-deps, and a run before it looks at what's
# uncommitted, remove the link, never what it points to, set up the folder in
# its place, and say so. The working copy's is left as it is.
#
# test on a remote machine: when this project's crew.json lists one labelled
# heavy (agent-workspace-remote's docs/machines.md), test runs there, not
# here, to leave this machine its CPUs: `cmd/agent-workspace-remote run --on
# heavy', which sends the checkout's files and its .deps/. Every other check
# stays here, and --quick whole. The run says so as it starts, and which
# machine it was once test ended, as test.log does. None listed, or
# agent-workspace-remote not installed: here, as ever.
#
#   - make there gets no variable: AGENT_UI and AGENT_WORKSPACE are paths
#     here, and .deps/ has links to those checkouts, sent as their files. One
#     that isn't such a link (a clone of its own, or missing): test isn't run,
#     rather than against another version. EMACS, JOBS and the files' times
#     (LIB_CHECK_TIMES) are this machine's too: the machine's own count there.
#   - The machine failing (not reached, not trusted, the connection lost, its
#     time limit passed, no make there), or your Emacs, which reads the list,
#     not answering, isn't a check that failed: said, exit status 3, nothing
#     that passed on the commit taken back. test never runs here instead.
#   - Directly there, never in a container (TESTS_ON=local).
#   - LIB_CHECK_ON=local: here, whatever the list says.
#   - The lock and the crew's place are kept meanwhile, as for a test here.
#
# compile, alone, and test on this machine, in a full check and a --quick
# one: on a Mac, they run in Docker, each in a Linux container of its own,
# where programs start faster (8 test files of agent-workspace: 18 s, 43 on
# the Mac), for the libraries that have a scripts/test-docker.sh: agent-ui,
# agent-workflow, agent-workspace and agent-workspace-telegram.
# agent-workspace-remote's stay on the Mac (its tests start containers as
# their machines), agent-panel's too. On Linux, directly. lint never runs in
# Docker.
#
#   - Docker not installed, or not running: on the Mac itself, their result
#     counting as any. The run says where each ran, and why there, once it
#     ended, as its log does from its start.
#   - TESTS_ON=local: on the Mac itself. An EMACS of your own too: it's the
#     Mac's, not the container's.
#   - A container has a copy of the checkout, lost with it. So the .elc that
#     compile makes there are put in the checkout, as make compile leaves
#     them: alone loads them (a file's source would load what it needs only
#     to compile, and hide a missing declare-function), and test (loading
#     the sources would make it slower). They're the container's Emacs's:
#     keep its version the Mac's.
#
# One check at a time on this machine, whoever starts it (you, an agent here,
# the crew's builders and reviewers): the libraries' tests time their agents, and a
# second run beside them makes them miss (melpazoid's Docker runs beside
# them all the same: a test it makes miss is a bug to fix). A second waits,
# saying which holds the lock, then runs; those that wait run in the order
# they arrived, one stopped or killed losing its turn. --no-wait: it fails at
# once instead, when a check runs or waits. A lock left by a check that died
# is taken over, by the first that waits. LIB_CHECK_LOCK (default
# ~/.cache/agent-libraries/lib-check.lock) is the lock, LIB_CHECK_LOCK.queue
# the turns of those that wait. Beside the tests' timing, two would share the
# clones in .deps/ (an agent's worktree's are links to the working copy's),
# which `deps' resets.
#
# A --quick one of an agent's worktree doesn't wait for them, nor takes a
# place for a test suite (below): waiting a full one's 10 minutes would lose
# what it's for, and it leaves it the CPUs its tests need: what isn't timed
# (compile, alone, lint) goes at a low priority, its tests 4 files at once at
# most. Tried on 2026-12-28, before that priority, on 10 CPUs: a full check of
# agent-workspace passed with two quick ones beside it, one after the other,
# at a load of 25 to 33. Another, with one beside it, missed one timed test
# at a load of 80: other suites', as it was 54 before the quick one started.
# Every quick one passed.
# One at a time in the same worktree all the same (they write the same .elc:
# LIB_CHECK_LOCK.AGENT-NAME). In the working copy it waits as a full one
# does, which compiles there too.
#
# Run by an agent of a crew, a check is one of the crew's test suites too: with
# the lock, it waits for a place (scripts/suite-place.sh; --no-wait: it
# fails). The lock first, so a check waiting for it takes no place.
#
# What it passed on, for scripts/lib-push.sh, which pushes that commit and no
# other: a check passing on a commit, nothing uncommitted before it and after
# it (untracked files git ignores aside), is recorded in
# LIB_CHECK_STAMPS/NAME/COMMIT/ (default ~/.cache/agent-libraries/checked), a
# file a check. Once every check passed on the same commit (a --from run's
# skipped ones in a run before it), a passed file goes there too. A folder a
# commit: two commits checked one after the other (two builders' of the
# same library) both stay passed. Not recorded: a checkout with changes, or
# one changed while checked; --no-update's deps (not CI's dependencies). A
# check failing takes back what passed on its commit, on no other. A commit's
# folder untouched for 30 days goes, as a check starts.
#
# LIB_CHECK_TIMES (default ~/.cache/agent-libraries/times) has a file a
# library, NAME: how long its tests took in the last runs, in any checkout
# (agent-workspace's and agent-workspace-telegram's scripts/test.sh read and
# write it; the others' don't time theirs).
#
# A --quick pass is recorded apart, for the reviewer: LIB_CHECK_STAMPS/NAME/
# COMMIT/quick, the test files it ran, a line each, then "not covered: FILE"
# for each file changed that none covers. None of its checks is recorded as a
# full one's, so lib-push.sh never takes it for a pass. Any check failing on
# the commit, a quick one's or a full one's, takes it back.
#
# AGENT_LIBS (default ~/dev) has the working copies; AGENT_REPOSITORIES and
# AGENT_WORKSPACE_AGENT tell an agent's worktree (scripts/lib-where.sh);
# EMACS (default emacs) compiles and tests (in Docker, the image's own);
# TESTS_ON=local compiles and tests on the Mac, not in Docker; JOBS
# (default: the number of CPUs) is how many Emacs at once (alone; the
# library's make too, where it takes it), 1 one after the other; LOG_DIR (default
# $TMPDIR/lib-check/NAME; --quick's, its quick/, or quick-AGENT/ for an
# agent's worktree) gets a log a check. LIB_CHECK_FAILED (a file, for
# scripts/flow-publish.sh) gets the checks that failed, named. Exit status:
# 0 every check passed, 1 one didn't, 2 a wrong use, 3 test didn't run to its
# end on its remote machine (and no other check failed).

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lib-where.sh
. "$ROOT/scripts/lib-where.sh"
# shellcheck source=scripts/lib-tests.sh
. "$ROOT/scripts/lib-tests.sh"
# shellcheck source=scripts/suite-place.sh
. "$ROOT/scripts/suite-place.sh"

LIBS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"
STEPS="deps compile alone lint test melpazoid"

name='' update=1 from=deps wait=1 link_only=0 quick=0 only_full='' extra=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --no-update) update=0 only_full=$1 ;;
    --no-wait) wait=0 ;;
    --link-deps) link_only=1 only_full=$1 ;;
    --quick) quick=1 ;;
    --from)
      [ $# -gt 1 ] || { ui_error "lib-check.sh: --from needs a check: $STEPS"; exit 2; }
      only_full=$1; shift; from=$1 ;;
    -*) ui_error "lib-check.sh: no option $1 (--no-update, --no-wait, --from CHECK, --link-deps, --quick)"; exit 2 ;;
    *)
      if [ -z "$name" ]; then name=$1; else extra+=("$1"); fi ;;
  esac
  shift
done
if [ "$quick" = 0 ] && [ ${#extra[@]} -gt 0 ]; then
  ui_error "lib-check.sh: one library at a time (its tests are named with --quick)"
  exit 2
fi
if [ "$quick" = 1 ] && [ -n "$only_full" ]; then
  ui_error "lib-check.sh: --quick or $only_full, not both"
  exit 2
fi
case " $LIBS " in
  *" $name "*) ;;
  *) ui_error "lib-check.sh: a library: ${LIBS// /, }"; exit 2 ;;
esac
case " $STEPS " in
  *" $from "*) ;;
  *) ui_error "lib-check.sh: --from $from: one of ${STEPS// /, }"; exit 2 ;;
esac

case "${LIB_CHECK_ON:-}" in
  ''|local) ;;
  *) ui_error "lib-check.sh: LIB_CHECK_ON=$LIB_CHECK_ON: local, or not set"; exit 2 ;;
esac

lib_where "$name" lib-check.sh
DIR=$LIB_DIR
if [ "$LIB_WORKTREE" = 1 ]; then
  [ -f "$DIR/Makefile" ] || { ui_error "lib-check.sh: no Makefile in your worktree of $name, $DIR"; exit 2; }
else
  # There, but a new library's, nothing in it yet.
  [ ! -d "$DIR" ] || [ -f "$DIR/Makefile" ] || { ui_error "lib-check.sh: no Makefile in $DIR"; exit 2; }
  [ -f "$DIR/Makefile" ] || { ui_error "lib-check.sh: no working copy of $name in $LIBS_DIR (a Makefile)"; exit 2; }
fi
# The agent whose worktree it is.
AGENT=''
[ "$LIB_WORKTREE" = 0 ] || AGENT=$(basename "$(dirname "$DIR")")
TMP=${TMPDIR:-/tmp}
if [ "$quick" = 1 ]; then
  # Not a full one's, nor another agent's, which may run beside it.
  LOG_DIR=${LOG_DIR:-${TMP%/}/lib-check/$name/quick${AGENT:+-$AGENT}}
else
  LOG_DIR=${LOG_DIR:-${TMP%/}/lib-check/$name}
fi
mkdir -p "$LOG_DIR"
EMACS=${EMACS:-emacs}

# make's variables: Agent UI's checkout for those built on it, Agent
# workspace's for those built on it too (their working copies, or the agent's
# worktrees of them).
MAKE_ARGS=("EMACS=$EMACS")
AGENT_UI_DIR=''
if lib_on_agent_ui "$name" && [ -f "$LIB_AGENT_UI/agent-ui.el" ]; then
  AGENT_UI_DIR=$LIB_AGENT_UI
  MAKE_ARGS+=("AGENT_UI=$AGENT_UI_DIR")
fi
AGENT_WORKSPACE_DIR=''
if lib_on_agent_workspace "$name" && [ -f "$LIB_AGENT_WORKSPACE/agent-workspace.el" ]; then
  AGENT_WORKSPACE_DIR=$LIB_AGENT_WORKSPACE
  MAKE_ARGS+=("AGENT_WORKSPACE=$AGENT_WORKSPACE_DIR")
fi

# ====== ONE AT A TIME ======
# A folder made (atomically) for the time of a check, its holder in it: its
# pid, library and start. Those that wait for it have a turn each, a file of
# QUEUE named NUMBER.PID.LIBRARY, its number after the last one's there: only
# the first whose check is alive tries to take the lock.

LOCK=${LIB_CHECK_LOCK:-$HOME/.cache/agent-libraries/lib-check.lock}
# A quick one's of an agent's worktree: that worktree's.
[ "$quick" = 0 ] || [ "$LIB_WORKTREE" = 0 ] || LOCK=$LOCK.$AGENT-$name
QUEUE=$LOCK.queue
TURN='' HELD=0 NAP=''

# The lock's holder, in words: agent-workflow (pid 4242, since 23:45:01).
lock_holder() {
  local pid lib since
  read -r pid lib since <"$LOCK/holder" 2>/dev/null || return 1
  printf '%s (pid %s, since %s)' "$lib" "$pid" "$since"
}

# This check's turn, after those there. Two arriving at the same instant may
# get the same number: their pids then order them.
take_turn() {
  local file last=0
  mkdir -p "$QUEUE"
  for file in "$QUEUE"/[0-9]*; do
    [ -e "$file" ] || continue
    last=${file##*/}
    last=${last%%.*}
  done
  TURN=$QUEUE/$(printf '%08d' $((10#$last + 1))).$$.$name
  : >"$TURN"
}

# PID is a check's, alive: not one killed whose pid another process has since.
# ps saying nothing (not allowed, in a sandbox), alive is enough.
check_alive() {
  local command
  kill -0 "$1" 2>/dev/null || return 1
  command=$(ps -o command= -p "$1" 2>/dev/null) || return 0
  case $command in ''|*lib-check.sh*) return 0 ;; *) return 1 ;; esac
}

# The first check that waits before this one (before any, if this one has no
# turn), in words; nothing if none does. Turns of checks that died removed.
waits_before() {
  local file pid lib
  for file in "$QUEUE"/[0-9]*; do
    [ -e "$file" ] || continue
    [ "$file" != "$TURN" ] || return 0
    pid=${file##*/}
    pid=${pid#*.}
    lib=${pid#*.}
    pid=${pid%%.*}
    if check_alive "$pid"; then
      printf '%s (pid %s)' "$lib" "$pid"
      return 0
    fi
    rm -f "$file"
  done
}

# This check's turn and lock given back, as it ends.
let_go() {
  stop_running
  [ -z "$NAP" ] || kill "$NAP" 2>/dev/null || true
  [ -z "$TURN" ] || rm -f "$TURN"
  [ "$HELD" = 0 ] || rm -rf "$LOCK"
}

take_lock() {
  local said=0 pid before
  mkdir -p "$(dirname "$LOCK")"
  trap let_go EXIT
  trap 'exit 130' INT TERM
  [ "$wait" = 0 ] || take_turn
  while :; do
    before=$(waits_before)
    pid=''
    if [ -z "$before" ]; then
      ! mkdir "$LOCK" 2>/dev/null || break
      pid=$(cut -d' ' -f1 "$LOCK/holder" 2>/dev/null || true)
      if [ -n "$pid" ] && ! kill -0 "$pid" 2>/dev/null; then
        ui_warn "a check that ended without letting go held the lock: $(lock_holder); taken over"
        rm -rf "$LOCK"
        continue
      fi
      # Its holder not written yet: being taken this instant, or left so by a
      # check killed just then (a minute on: taken over).
      if [ -z "$pid" ]; then
        if [ -n "$(find "$LOCK" -maxdepth 0 -mmin +1 2>/dev/null)" ]; then
          rm -rf "$LOCK"
        else
          sleep 1
        fi
        continue
      fi
    fi
    if [ "$wait" = 0 ]; then
      if [ -n "$before" ]; then
        ui_error "lib-check.sh: another check waits for its turn: $before (--no-wait)"
      else
        ui_error "lib-check.sh: another check runs: $(lock_holder) (--no-wait)"
      fi
      exit 1
    fi
    if [ "$said" = 0 ]; then
      ui_info "waiting: another check runs: $(lock_holder || echo 'the next one, about to')${before:+; the first that waits: $before}"
      said=1
    fi
    # In the background, and waited for: a signal then ends this check at
    # once, not once the sleep is over.
    sleep "${LIB_CHECK_POLL:-5}" >/dev/null 2>&1 &
    NAP=$!
    wait "$NAP" || true
    NAP=''
  done
  HELD=1
  printf '%s %s %s\n' "$$" "$name" "$(date +%H:%M:%S)" >"$LOCK/holder"
  [ -z "$TURN" ] || rm -f "$TURN"
  TURN=''
}

# ====== THE CHECKS ======
# Each runs in the checkout, its output in its log. Their commands are
# checked one by one (|| return): set -e is off inside the if running them.

# An agent's worktree's .deps/: what it lacks of the working copy's linked
# (their checkouts, links resolved: a clone in a .deps/ is brought to its
# latest below, as the working copy's check does), not cloned again; its
# agent-ui (and agent-workspace) a link to the checkout it's checked against
# (one there left as it is, unless a link).
link_deps() {
  local dep base real
  mkdir -p .deps || return 1
  for dep in "$LIB_COPY"/.deps/*; do
    [ -e "$dep" ] || continue
    base=${dep##*/}
    [ "$base" != agent-ui ] || continue
    [ "$base" != agent-workspace ] || [ -z "$AGENT_WORKSPACE_DIR" ] || continue
    if [ -e ".deps/$base" ] || [ -L ".deps/$base" ]; then
      continue
    fi
    real=$(cd "$dep" && pwd -P) || return 1
    ln -s "$real" ".deps/$base" || return 1
    echo ".deps/$base: linked to $real"
  done
  link_checked agent-ui "$AGENT_UI_DIR" || return 1
  link_checked agent-workspace "$AGENT_WORKSPACE_DIR"
}

# .deps/NAME a link to CHECKOUT, the one it's checked against (none: left
# as it is); a checkout of its own there left as it is.
link_checked() {
  local name=$1 checkout=$2
  [ -n "$checkout" ] || return 0
  if [ -e ".deps/$name" ] && [ ! -L ".deps/$name" ]; then
    echo ".deps/$name: a checkout of its own, left as it is (checked against $checkout)"
  elif [ "$(readlink ".deps/$name" 2>/dev/null)" != "$checkout" ]; then
    ln -sfn "$checkout" ".deps/$name" || return 1
    echo ".deps/$name: linked to $checkout"
  fi
}

# An agent's worktree's .deps that is itself a link: the link removed (what it
# points to left as it is), the folder set up in its place.
repair_deps() {
  local target
  [ "$LIB_WORKTREE" = 1 ] && [ -L "$DIR/.deps" ] || return 0
  target=$(readlink "$DIR/.deps")
  # No slash after .deps: the link, not the folder it leads to.
  if ! { rm -f "$DIR/.deps" && (cd "$DIR" && link_deps); }; then
    ui_error "lib-check.sh: $DIR/.deps, a link to $target, not replaced with a folder"
    return 1
  fi
  ui_warn ".deps was a link to $target: the link removed, a folder of links to its dependencies in its place"
}

check_deps() {
  if [ "$LIB_WORKTREE" = 1 ]; then
    link_deps || return 1
  fi
  make deps "${MAKE_ARGS[@]}" || return 1
  [ "$update" = 1 ] || { echo "(--no-update: .deps/ as it is)"; return 0; }
  local dep
  local real
  for dep in .deps/*/; do
    dep=${dep%/}
    [ -e "$dep/.git" ] || continue
    # A link to a checkout that isn't a clone in a .deps/ (agent-ui's
    # working copy, ~/dev/agent-ui, or an agent's worktree of it;
    # agent-workspace's likewise; straight's repository of a package Doom
    # pins): someone's own, left as it is. Fetched shallow and reset, its
    # history was cut there (git log said grafted), its work not committed
    # or pushed lost, a package moved off its pin.
    if [ -L "$dep" ]; then
      real=$(cd "$dep" && pwd -P)
      if [ "$(basename "$(dirname "$real")")" != .deps ]; then
        echo "$dep: $(git -C "$dep" log -1 --format='%h %cs %s') (a link to $real: left as it is)"
        continue
      fi
    fi
    git -C "$dep" fetch -q --depth 1 origin HEAD || { echo "$dep: fetch failed"; return 1; }
    git -C "$dep" reset -q --hard FETCH_HEAD || return 1
    echo "$dep: $(git -C "$dep" log -1 --format='%h %cs %s')"
  done
}

# Before what isn't timed, in a --quick check: a full one's tests beside it
# go first.
LOW=''
[ "$quick" = 0 ] || LOW='nice -n 10'

# Its LOAD_PATH and package files (ELS), as its Makefile has them.
make_var() {
  local mk status=0
  mk=$(mktemp "${TMPDIR:-/tmp}/lib-check.XXXXXX")
  # shellcheck disable=SC2016 # $(NAME): make's, not the shell's
  printf 'lib-check-var:\n\t@echo $(%s)\n' "$1" >"$mk"
  make -s -f Makefile -f "$mk" lib-check-var "${MAKE_ARGS[@]}" || status=1
  rm -f "$mk"
  return $status
}

# compile, alone and test may run in Docker: on a Mac, in the library's own
# scripts/test-docker.sh, which says where it runs them.
may_use_docker() {
  [ -f "$DIR/scripts/test-docker.sh" ] && [ "${TESTS_ON:-}" != local ] && [ "$(uname -s)" = Darwin ]
}

# scripts/lib-compile.sh with ARGS (what it does, and to what), LOAD_PATH's
# folders its Emacs's: in Docker if it may, else here. Its own folder is on
# that path for test-docker.sh to mount it. TESTS_OUT tells it that it's in
# the container: not one of this shell's.
lib_compile() {
  local load_path=$1 run=()
  shift
  ! may_use_docker || run=(env -u TESTS_OUT scripts/test-docker.sh)
  [ "$quick" = 0 ] || set -- --nice 10 "$@"
  # shellcheck disable=SC2086 # LOAD_PATH: -L DIR, a word each
  ${run[@]+"${run[@]}"} "$ROOT/scripts/lib-compile.sh" "$EMACS" -Q --batch --eval '(setq load-prefer-newer t)' \
    -L "$ROOT/scripts" $load_path -- "$@"
}

# In a container, on a copy of the checkout: the .elc it made are put in the
# checkout, as make compile leaves them (one of a file that didn't compile
# removed). As old as the start of the run: a file saved since is newer.
check_compile() {
  local load_path els file status=0
  if ! may_use_docker; then
    $LOW make compile "${MAKE_ARGS[@]}"
    return
  fi
  load_path=$(make_var LOAD_PATH) || return 1
  els=$(make_var ELS) || return 1
  # Not local: its trap runs once this has returned.
  out=$(mktemp -d "${TMPDIR:-/tmp}/lib-check-compile.XXXXXX") || return 1
  trap 'rm -rf "$out"' EXIT
  trap 'exit 130' INT TERM
  mkdir "$out/elc" && : >"$out/began" || return 1
  lib_compile "$load_path" compile "${MAKE_ARGS[@]}" >"$out/elc.tar" || status=$?
  # Nothing in it: compiled here, or no file was.
  [ -s "$out/elc.tar" ] || return "$status"
  tar -C "$out/elc" -xf "$out/elc.tar" || return 1
  for file in $els tests/*.el; do
    if [ -f "$out/elc/${file}c" ]; then
      touch -r "$out/began" "$out/elc/${file}c" && mv -f "$out/elc/${file}c" "${file}c" || return 1
    else
      rm -f "${file}c"
    fi
  done
  return "$status"
}

check_alone() {
  local load_path els
  load_path=$(make_var LOAD_PATH) || return 1
  els=$(make_var ELS) || return 1
  [ -n "$els" ] || { echo "its Makefile names no package file (ELS)"; return 1; }
  # shellcheck disable=SC2086 # ELS: a file a word
  lib_compile "$load_path" alone $els
}

# Its files' times, whatever the checkout: the library's scripts/test.sh
# orders and splits its files by them, and keeps this run's there.
TIMES=${LIB_CHECK_TIMES:-$HOME/.cache/agent-libraries/times}
TIMES=${TIMES%/}/$name

check_lint() { $LOW make lint "${MAKE_ARGS[@]}"; }

# ====== THE TESTS' MACHINE ======

REMOTE=$ROOT/cmd/agent-workspace-remote
LABEL=heavy
# The machines test may run on, in words; empty: it runs here.
MACHINES=''
# Set once test didn't run to its end on its machine.
UNTESTED=0

# MACHINES as this project's crew.json lists them. 1, said: the list isn't
# known.
find_machines() {
  local json status=0 log="$LOG_DIR/machines.log" listed here='on this machine'
  ! may_use_docker || here="$here, in Docker if it's running"
  if [ "${LIB_CHECK_ON:-}" = local ]; then
    ui_info "test: $here (LIB_CHECK_ON=local)"
    return 0
  fi
  json=$("$REMOTE" machines --on "$LABEL" --project "$ROOT" 2>"$log" </dev/null) || status=$?
  if [ "$status" = 127 ]; then
    ui_info "test: $here (agent-workspace-remote isn't installed)"
    return 0
  fi
  # The names on the first line, then a line for each thing wrong in the list.
  if [ "$status" != 0 ] || ! listed=$(MACHINES_JSON=$json "$EMACS" -Q --batch --eval '
      (let ((list (json-parse-string (getenv "MACHINES_JSON") :object-type (quote alist))))
        (princ (mapconcat (lambda (machine) (alist-get (quote name) machine)) (alist-get (quote machines) list) ", "))
        (mapc (lambda (problem) (princ (concat "\n" problem))) (alist-get (quote problems) list)))' 2>>"$log"); then
    sed 's/^/    /' "$log" >&2
    ui_error "lib-check.sh: which machines this project lists for test isn't known (LIB_CHECK_ON=local: test here)"
    return 1
  fi
  MACHINES=${listed%%$'\n'*}
  case $listed in
    *$'\n'*) while IFS= read -r json; do ui_warn "$json"; done <<<"${listed#*$'\n'}" ;;
  esac
  if [ -n "$MACHINES" ]; then
    ui_info "test: on a remote machine labelled $LABEL ($MACHINES), not here"
  else
    ui_info "test: $here (no machine labelled $LABEL in this project's crew.json)"
  fi
}

# .deps/NAME, sent, is CHECKOUT, the one the other checks are run against.
sent_as_checked() {
  local name=$1 checkout=$2
  [ -n "$checkout" ] || return 0
  [ "$(cd ".deps/$name" 2>/dev/null && pwd -P)" != "$(cd "$checkout" && pwd -P)" ] || return 0
  echo "test not run: .deps/$name, which a remote machine is sent, isn't a link to $checkout, which the library is checked against"
  return 125
}

# make's own exit status, or the machine's failure (test_unchecked). It says
# where it runs, from there: of several machines, the first free one.
test_remotely() {
  sent_as_checked agent-ui "$AGENT_UI_DIR" || return
  sent_as_checked agent-workspace "$AGENT_WORKSPACE_DIR" || return
  echo "make test, on a remote machine labelled $LABEL ($MACHINES)"
  # shellcheck disable=SC2016 # expanded there
  "$REMOTE" run --on "$LABEL" --project "$ROOT" --folder "$DIR" --send .deps -- \
    sh -c 'echo "test runs on $(uname -n) ($(uname -sm))"; exec env TESTS_ON=local make test'
}

# Where CHECK (compile, alone or test) ran, by its LOG, said once it ended:
# its first line of the remote machine's, or of the library's
# scripts/test-docker.sh (a test's own output may have the like, later). Of
# compile and alone, only on a Mac: elsewhere they run here alone.
say_place() {
  local check=$1 log=$2 line='' why=''
  if [ "$check" = test ] && [ -n "$MACHINES" ]; then
    line=$(sed -n '/^test runs on /{p;q;}' "$log")
    [ -z "$line" ] || ui_info "${line/runs/ran}"
    return 0
  fi
  ! may_use_docker || line=$(sed -n '/^test-docker\.sh: /{s///;/^in Docker (/{p;q;};/: the tests run on the Mac$/{p;q;};}' "$log")
  case $line in
    'in Docker ('*)
      line=${line#*\(}
      line=${line%%[;)]*}
      ui_info "$check ran in Docker, on this machine ($line)"
      return 0 ;;
    *': the tests run on the Mac')
      ui_warn "$check ran on the Mac itself, not in Docker: ${line%: the tests run on the Mac}"
      return 0 ;;
  esac
  if [ "$check" = test ]; then
    ui_info "test ran on this machine${TESTS_ON:+ (TESTS_ON=$TESTS_ON)}"
  elif [ "$(uname -s)" = Darwin ] && ! may_use_docker; then
    [ -f "$DIR/scripts/test-docker.sh" ] || why="$name has no scripts/test-docker.sh"
    ui_info "$check ran on the Mac itself (${why:-TESTS_ON=local})"
  fi
}

# STATUS, CHECK's, is its machine's failure: make ends with 0, 1 or 2 alone.
test_unchecked() { [ "$1" = test ] && [ -n "$MACHINES" ] && [ "$2" -gt 2 ]; }

# --quick: the test files that cover the change, the library's own helper
# before them, when it has one (agent-panel has none).
check_test() {
  local helper="tests/$name-test-helper.el"
  if [ -n "$MACHINES" ]; then
    test_remotely
  elif [ "$quick" = 0 ]; then
    echo "make test, on this machine"
    TEST_TIMES=$TIMES make test "${MAKE_ARGS[@]}"
  else
    [ -f "$helper" ] || helper=''
    TEST_TIMES=$TIMES JOBS=${JOBS:-4} make test "${MAKE_ARGS[@]}" \
      TEST_FILES="${helper:+$helper }${LIB_TESTS//$'\n'/ }"
  fi
}

# Said in its log, and by the run, when melpazoid's license finding is
# taken as information (license_before_first_push).
FIRST_PUSH_LICENSE="its GitHub empty, its LICENSE committed: melpazoid's \"Add a LICENSE file\" taken as information (GitHub's API sees no license before the first push)"

# REPORT's one error or warning, melpazoid's "Add a LICENSE file to the
# repository", while the library's GitHub is empty (no branch: a new
# library's, before its first push) and its checkout has a LICENSE (or
# COPYING) committed: GitHub's API, which melpazoid asks for the license,
# sees none there yet. Any other error or warning beside it: not so.
# melpazoid marks each in colour (red, yellow), whatever its text.
license_before_first_push() {
  local marked heads
  marked=$(grep -E $'\033\\[3[13]m' "$1") || return 1
  [ "$(printf '%s\n' "$marked" | wc -l | tr -d ' ')" = 1 ] || return 1
  case $marked in *'Add a LICENSE file to the repository'*) ;; *) return 1 ;; esac
  [ -n "$(git ls-files -- 'LICENSE*' 'COPYING*')" ] || return 1
  heads=$(GIT_TERMINAL_PROMPT=0 git ls-remote --heads origin </dev/null 2>/dev/null) || return 1
  [ -z "$heads" ]
}

# Its exit status doesn't say a finding: a section "━ `FILE` with ..." each.
# Run without NO_COLOR: melpazoid marks its errors and warnings in colour,
# which tells them apart.
check_melpazoid() {
  local report="$LOG_DIR/melpazoid-report.txt" status=0
  env -u NO_COLOR make melpazoid "${MAKE_ARGS[@]}" >"$report" 2>&1 || status=$?
  cat "$report"
  if [ "$status" != 0 ] && license_before_first_push "$report"; then
    printf '\n%s\n' "$FIRST_PUSH_LICENSE"
    status=0
  fi
  [ "$status" = 0 ] || return "$status"
  if grep -q '^━ .* with ' "$report"; then
    printf '\nFindings:\n'
    grep '^━ .* with ' "$report"
    return 1
  fi
}

# ====== WHAT IT PASSED ON ======
# The commit checked, if nothing was uncommitted: each check passing on it
# recorded, for scripts/lib-push.sh, in a folder of the commit's (a file a
# check, and passed), beside the others'.

STAMPS=${LIB_CHECK_STAMPS:-$HOME/.cache/agent-libraries/checked}
STAMPS=${STAMPS%/}/$name

# The commits' folders untouched for 30 days removed (their checks recorded
# then, a pass a month old), and a file of the library's folder itself: one
# commit a library, as checks recorded it before each had its folder.
prune() {
  [ -d "$STAMPS" ] || return 0
  find "$STAMPS" -mindepth 1 -maxdepth 1 -type d -mtime +30 -exec rm -rf {} + 2>/dev/null || true
  find "$STAMPS" -mindepth 1 -maxdepth 1 ! -type d -exec rm -f {} + 2>/dev/null || true
}

# The commit the checkout (the working copy, or the agent's worktree) is at,
# nothing uncommitted (untracked files git ignores aside); nothing if not
# so, or not a repository of its own.
clean_commit() {
  local top
  top=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || return 0
  [ "$(cd "$top" && pwd -P)" = "$(cd "$DIR" && pwd -P)" ] || return 0
  [ -z "$(git -C "$DIR" status --porcelain --untracked-files=normal 2>/dev/null || echo '?')" ] || return 0
  git -C "$DIR" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null || true
}

# CHECK passed: recorded on the commit checked, the checkout still at it,
# nothing uncommitted. Its folder touched too: a check passing again adds no
# file to it, and it would go 30 days after its first.
record() {
  [ -n "$commit" ] || return 0
  if [ "$(clean_commit)" != "$commit" ]; then
    unrecorded="$checkout changed while $1 checked it"
    commit=''
    return 0
  fi
  [ "$quick" = 0 ] || return 0
  [ "$1" = deps ] && [ "$update" = 0 ] && return 0
  mkdir -p "$STAMPS/$commit"
  touch "$STAMPS/$commit/$1" "$STAMPS/$commit"
}

# CHECK failed: what passed on the commit checked taken back, its CHECK and
# its passes; other commits' left.
forget() {
  [ -n "$commit" ] || return 0
  rm -f "$STAMPS/$commit/$1" "$STAMPS/$commit/passed" "$STAMPS/$commit/quick"
}

# Every check of a quick one passed: recorded on the commit checked, apart
# from a full one's, with what it ran. Said either way.
passed_quick() {
  if [ -z "$commit" ]; then
    ui_warn "not recorded: $unrecorded"
    return 0
  fi
  mkdir -p "$STAMPS/$commit"
  {
    [ -z "$LIB_TESTS" ] || printf '%s\n' "$LIB_TESTS"
    [ -z "$LIB_UNCOVERED" ] || printf '%s\n' "$LIB_UNCOVERED" | sed 's/^/not covered: /'
  } >"$STAMPS/$commit/quick"
  touch "$STAMPS/$commit"
  ui_ok "a quick pass, for the review (lib-push.sh wants the full check): $(git -C "$DIR" log -1 --format='%h %s' "$commit")"
}

# Every check passed on the commit checked, this run or one before: it's
# what lib-push.sh pushes. Said either way.
passed() {
  if [ -z "$commit" ]; then
    ui_warn "not for lib-push.sh: $unrecorded"
    return 0
  fi
  local check missing=''
  for check in $STEPS; do
    [ -f "$STAMPS/$commit/$check" ] || missing="$missing, $check"
  done
  if [ -n "$missing" ]; then
    ui_warn "not for lib-push.sh: ${missing#, } not passed on ${commit:0:7} (--from and --no-update leave a check to a run before)"
    return 0
  fi
  : >"$STAMPS/$commit/passed"
  ui_ok "for lib-push.sh: every check passed on $(git -C "$DIR" log -1 --format='%h %s' "$commit")"
}

# ====== RUN ======

# Run at once, started when the first of them is: melpazoid needs nothing
# of the tests', and each takes minutes.
TOGETHER="test melpazoid"
# --quick: first. alone comes after them, not beside: it loads the .elc that
# compile takes away, then puts back.
QUICK_TOGETHER="compile lint"

# CHECK run in the checkout, its output in its log: its exit status.
run_logged() { (cd "$DIR" && "check_$1") >"$LOG_DIR/$1.log" 2>&1 </dev/null; }

# CHECK ended, with STATUS after SECONDS: said, recorded or taken back. Failed:
# its log's end shown (melpazoid's findings), and 1. Its machine's failure:
# said, UNTESTED set, nothing taken back.
ended() {
  local check=$1 status=$2 seconds=$3 log="$LOG_DIR/$1.log"
  if [ "$status" = 0 ]; then
    ui_ok "$check ($seconds s)"
    if [ "$check" = melpazoid ] && grep -qF "$FIRST_PUSH_LICENSE" "$log"; then
      ui_warn "melpazoid: $FIRST_PUSH_LICENSE"
    fi
    case "$check" in compile|alone|test) say_place "$check" "$log" ;; esac
    record "$check"
    return 0
  fi
  if test_unchecked "$check" "$status"; then
    UNTESTED=1
    ui_warn "$check ($seconds s): it didn't run to its end on its machine (exit $status), and says nothing of the change: $log"
    tail -n 30 "$log" | sed 's/^/    /'
    return 0
  fi
  forget "$check"
  ui_fail "$check ($seconds s): $log"
  case "$check" in compile|alone|test) say_place "$check" "$log" ;; esac
  if [ "$check" = melpazoid ] && grep -q '^Findings:' "$log"; then
    sed -n '/^Findings:/,$p' "$log" | sed 's/^/    /'
  else
    tail -n 30 "$log" | sed 's/^/    /'
  fi
  return 1
}

failed() {
  [ -z "${LIB_CHECK_FAILED:-}" ] || printf '%s\n' "$1" >"$LIB_CHECK_FAILED"
  ui_error "lib-check.sh: $name: $1 failed"
  exit 1
}

untested() {
  ui_error "lib-check.sh: $name: test didn't run to its end on its remote machine: run it again (--from test) once that's mended, or here with LIB_CHECK_ON=local"
  exit 3
}

# The checks running in the background: CHECK:PID each.
RUNNING=''

# PID and the processes it started, theirs too, sent TERM: the deepest
# first, while their parent is there to find them by.
kill_tree() {
  local child
  for child in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$child"; done
  kill "$1" 2>/dev/null || true
}

# Those still running stopped, as the run ends (interrupted, killed): none
# left beside the next check once the lock is let go. In the background,
# they ignore a Ctrl-C (bash's way), so it reaches them only so.
stop_running() {
  local job
  for job in $RUNNING; do kill_tree "${job#*:}"; done
  RUNNING=''
}

# In the background, and waited for: a signal then stops it at once (its
# container too), not once it ended.
run_check() {
  local check=$1 start=$SECONDS status=0
  ui_step "$check"
  run_logged "$check" &
  RUNNING=" $check:$!"
  wait "$!" || status=$?
  RUNNING=''
  ended "$check" "$status" $((SECONDS - start)) || failed "$check"
}

# CHECKS at once, each in the background, said as it ends; all waited for,
# the run failing if any did (they're named in their order).
run_together() {
  local check job status start=$SECONDS failures='' named=''
  named=$(printf '%s, ' "$@" | sed 's/, $//; s/\(.*\), /\1 and /')
  ui_step "$named, at once"
  named=''
  for check in "$@"; do
    run_logged "$check" &
    RUNNING="$RUNNING $check:$!"
  done
  while [ -n "$RUNNING" ]; do
    sleep 0.5
    for job in $RUNNING; do
      kill -0 "${job#*:}" 2>/dev/null && continue
      status=0
      wait "${job#*:}" || status=$?
      RUNNING=${RUNNING/ $job/}
      check=${job%:*}
      ended "$check" "$status" $((SECONDS - start)) || failures="$failures $check "
    done
  done
  for check in "$@"; do
    case "$failures" in *" $check "*) named="$named and $check" ;; esac
  done
  [ -z "$named" ] || failed "${named# and }"
  [ "$UNTESTED" = 0 ] || untested
}

if [ "$LIB_WORKTREE" = 1 ]; then
  checkout='your worktree'
else
  checkout='the working copy'
fi
if [ "$link_only" = 1 ]; then
  if [ "$LIB_WORKTREE" = 0 ]; then
    ui_info "$name: $DIR is the working copy, not an agent's worktree: its .deps left as it is (make deps clones what it lacks)"
    exit 0
  fi
  repair_deps || exit 1
  (cd "$DIR" && link_deps) || { ui_error "lib-check.sh: $DIR/.deps not set up"; exit 1; }
  ui_ok "$name: $DIR/.deps set up (no check run)"
  exit 0
fi
take_lock
if [ "$quick" = 1 ]; then
  :
elif [ "$wait" = 0 ]; then
  suite_place "$ROOT" "lib-check.sh $name" --no-wait || { ui_error "lib-check.sh: no place for a test suite (--no-wait)"; exit 1; }
else
  suite_place "$ROOT" "lib-check.sh $name"
fi
SECONDS=0  # what it says it took: its checks, not its wait
prune
repair_deps || exit 1
ui_info "$name: $DIR ($(git -C "$DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?') $(git -C "$DIR" rev-parse -q --short HEAD 2>/dev/null || echo '?'), $(git -C "$DIR" status --porcelain 2>/dev/null | wc -l | tr -d ' ') files changed); logs in $LOG_DIR"
commit=$(clean_commit)
unrecorded='uncommitted changes (or not a repository of its own): commit, then check'
if [ "$quick" = 1 ]; then
  lib_tests "$DIR" "$name" "$(lib_branch "$LIB_COPY")" ${extra[@]+"${extra[@]}"} ||
    { ui_error "lib-check.sh: $LIB_TESTS_ERROR"; exit 2; }
  if [ "$LIB_WORKTREE" = 1 ]; then
    (cd "$DIR" && link_deps) >/dev/null || { ui_error "lib-check.sh: $DIR/.deps not set up"; exit 1; }
  fi
  if [ -n "$LIB_TESTS" ]; then
    ui_info "tests that cover the change, or named: ${LIB_TESTS//$'\n'/ }"
  else
    ui_warn "no test covers the change, and none is named: no test is run"
  fi
  while IFS= read -r file; do
    [ -z "$file" ] || ui_warn "no test covers $file"
  done <<<"$LIB_UNCOVERED"
  # shellcheck disable=SC2086 # QUICK_TOGETHER: a check a word
  run_together $QUICK_TOGETHER
  run_check alone
  [ -z "$LIB_TESTS" ] || run_check test
  ui_ok "$name: the quick check passed ($SECONDS s)${LIB_TESTS:+, its tests: ${LIB_TESTS//$'\n'/ }}"
  passed_quick
  exit 0
fi
# Before the first check: not known, it's said at once, not minutes later.
[ "$from" = melpazoid ] || find_machines || exit 3
started=0 ran=''
for check in $STEPS; do
  [ "$check" = "$from" ] && started=1
  if [ "$started" = 0 ]; then
    ui_info "$check: skipped (--from $from)"
    continue
  fi
  case " $ran " in *" $check "*) continue ;; esac
  if [ "$check" = "${TOGETHER%% *}" ]; then
    # shellcheck disable=SC2086 # TOGETHER: a check a word
    run_together $TOGETHER
    ran=$TOGETHER
  else
    run_check "$check"
  fi
done
if [ "$from" = deps ]; then
  ui_ok "$name: every check passed ($SECONDS s)"
else
  ui_ok "$name: the checks from $from on passed ($SECONDS s)"
fi
passed
