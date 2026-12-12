#!/usr/bin/env bash
# The checks of one of the agent libraries this config loads from its working
# copy (agent-ui, agent-workflow, agent-workspace, in ~/dev), as its CI runs
# them: all of them pass before its commits are pushed
# (skills/agent-libraries/SKILL.md).
#
#   scripts/lib-check.sh agent-workflow              every check
#   scripts/lib-check.sh agent-workflow --no-update  its dependencies as they are
#   scripts/lib-check.sh agent-ui --from test        from that check on
#   scripts/lib-check.sh agent-ui --no-wait          fail if another check runs
#
# In order, stopping at the first that fails, its log's last lines shown:
#
#   deps       make deps, then each clone in its .deps/ at its latest commit,
#              as CI tests against them (--no-update: left as they are)
#   compile    make compile: the package and its tests, a warning an error
#   alone      each file of the package compiled alone, as melpazoid does: a
#              function of another file called without its declare-function
#   lint       make lint: package-lint and checkdoc
#   test       make test
#   melpazoid  make melpazoid (Docker), and no finding in its report: a
#              section "with ..." (its forward declarations, package and
#              layout are information)
#
# agent-workflow and agent-workspace are checked against Agent UI's working
# copy (AGENT_UI: agent-ui beside them), as this config uses them with it.
#
# One check at a time on this machine, whoever starts it (you, an agent here,
# the crew's maintainer): the libraries' tests time their agents, and a second run
# (or Docker) beside them makes them miss. A second waits, saying which holds
# the lock, then runs (--no-wait: it fails at once instead); a lock left by a
# check that died is taken over. LIB_CHECK_LOCK (default
# ~/.cache/agent-libraries/lib-check.lock) is the lock.
#
# What it passed on, for scripts/lib-push.sh, which pushes that commit and no
# other: a check passing on a commit, nothing uncommitted before it and after
# it (untracked files git ignores aside), is recorded in LIB_CHECK_STAMPS/NAME/
# (default ~/.cache/agent-libraries/checked), a file a check holding the
# commit. Once every check passed on the same commit (a --from run's skipped
# ones in a run before it), the commit goes in its passed file too. Not
# recorded: a working copy with changes, or one changed while checked;
# --no-update's deps (not CI's dependencies). A check failing takes back what
# passed on its commit.
#
# AGENT_LIBS (default ~/dev) has the working copies; EMACS (default emacs)
# compiles and tests; LOG_DIR (default $TMPDIR/lib-check/NAME) gets a log a
# check. Exit status: 0 every check passed, 1 one didn't, 2 a wrong use.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

LIBS="agent-ui agent-workflow agent-workspace"
STEPS="deps compile alone lint test melpazoid"

name='' update=1 from=deps wait=1
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --no-update) update=0 ;;
    --no-wait) wait=0 ;;
    --from)
      [ $# -gt 1 ] || { ui_error "lib-check.sh: --from needs a check: $STEPS"; exit 2; }
      shift; from=$1 ;;
    -*) ui_error "lib-check.sh: no option $1 (--no-update, --no-wait, --from CHECK)"; exit 2 ;;
    *)
      [ -z "$name" ] || { ui_error "lib-check.sh: one library at a time"; exit 2; }
      name=$1 ;;
  esac
  shift
done
case " $LIBS " in
  *" $name "*) ;;
  *) ui_error "lib-check.sh: a library: ${LIBS// /, }"; exit 2 ;;
esac
case " $STEPS " in
  *" $from "*) ;;
  *) ui_error "lib-check.sh: --from $from: one of ${STEPS// /, }"; exit 2 ;;
esac

LIBS_DIR=${AGENT_LIBS:-$HOME/dev}
LIBS_DIR=${LIBS_DIR%/}
DIR=$LIBS_DIR/$name
[ -f "$DIR/Makefile" ] || { ui_error "lib-check.sh: no working copy of $name in $LIBS_DIR (a Makefile)"; exit 2; }
TMP=${TMPDIR:-/tmp}
LOG_DIR=${LOG_DIR:-${TMP%/}/lib-check/$name}
mkdir -p "$LOG_DIR"
EMACS=${EMACS:-emacs}

# make's variables: Agent UI's working copy for those built on it.
MAKE_ARGS=("EMACS=$EMACS")
if [ "$name" != agent-ui ] && [ -f "$LIBS_DIR/agent-ui/agent-ui.el" ]; then
  MAKE_ARGS+=("AGENT_UI=$LIBS_DIR/agent-ui")
fi

# ====== ONE AT A TIME ======
# A folder made (atomically) for the time of a check, its holder in it: its
# pid, library and start.

LOCK=${LIB_CHECK_LOCK:-$HOME/.cache/agent-libraries/lib-check.lock}

# The lock's holder, in words: agent-workflow (pid 4242, since 23:45:01).
lock_holder() {
  local pid lib since
  read -r pid lib since <"$LOCK/holder" 2>/dev/null || return 1
  printf '%s (pid %s, since %s)' "$lib" "$pid" "$since"
}

take_lock() {
  local said=0 pid
  mkdir -p "$(dirname "$LOCK")"
  until mkdir "$LOCK" 2>/dev/null; do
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
    if [ "$wait" = 0 ]; then
      ui_error "lib-check.sh: another check runs: $(lock_holder) (--no-wait)"
      exit 1
    fi
    if [ "$said" = 0 ]; then
      ui_info "waiting: another check runs: $(lock_holder)"
      said=1
    fi
    sleep "${LIB_CHECK_POLL:-5}"
  done
  printf '%s %s %s\n' "$$" "$name" "$(date +%H:%M:%S)" >"$LOCK/holder"
  trap 'rm -rf "$LOCK"' EXIT
  trap 'exit 130' INT TERM
}

# ====== THE CHECKS ======
# Each runs in the working copy, its output in its log. Their commands are
# checked one by one (|| return): set -e is off inside the if running them.

check_deps() {
  make deps "${MAKE_ARGS[@]}" || return 1
  [ "$update" = 1 ] || { echo "(--no-update: .deps/ as it is)"; return 0; }
  local dep
  for dep in .deps/*/; do
    dep=${dep%/}
    [ -e "$dep/.git" ] || continue
    git -C "$dep" fetch -q --depth 1 origin HEAD || { echo "$dep: fetch failed"; return 1; }
    git -C "$dep" reset -q --hard FETCH_HEAD || return 1
    echo "$dep: $(git -C "$dep" log -1 --format='%h %cs %s')"
  done
}

check_compile() { make compile "${MAKE_ARGS[@]}"; }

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

check_alone() {
  local load_path els file status=0
  load_path=$(make_var LOAD_PATH) || return 1
  els=$(make_var ELS) || return 1
  [ -n "$els" ] || { echo "its Makefile names no package file (ELS)"; return 1; }
  for file in $els; do
    echo "== $file"
    # shellcheck disable=SC2086 # LOAD_PATH: -L DIR, a word each
    "$EMACS" -Q --batch --eval '(setq load-prefer-newer t)' $load_path \
      --eval '(setq byte-compile-error-on-warn t)' -f batch-byte-compile "$file" || status=1
  done
  return $status
}

check_lint() { make lint "${MAKE_ARGS[@]}"; }

check_test() { make test "${MAKE_ARGS[@]}"; }

# Its exit status doesn't say a finding: a section "━ `FILE` with ..." each.
check_melpazoid() {
  local report="$LOG_DIR/melpazoid-report.txt" status=0
  make melpazoid "${MAKE_ARGS[@]}" >"$report" 2>&1 || status=$?
  cat "$report"
  [ "$status" = 0 ] || return "$status"
  if grep -q '^━ .* with ' "$report"; then
    printf '\nFindings:\n'
    grep '^━ .* with ' "$report"
    return 1
  fi
}

# ====== WHAT IT PASSED ON ======
# The commit checked, if nothing was uncommitted: each check passing on it
# recorded, for scripts/lib-push.sh.

STAMPS=${LIB_CHECK_STAMPS:-$HOME/.cache/agent-libraries/checked}
STAMPS=${STAMPS%/}/$name

# The commit the working copy is at, nothing uncommitted (untracked files
# git ignores aside); nothing if not so, or not a repository of its own.
clean_commit() {
  local top
  top=$(git -C "$DIR" rev-parse --show-toplevel 2>/dev/null) || return 0
  [ "$(cd "$top" && pwd -P)" = "$(cd "$DIR" && pwd -P)" ] || return 0
  [ -z "$(git -C "$DIR" status --porcelain --untracked-files=normal 2>/dev/null || echo '?')" ] || return 0
  git -C "$DIR" rev-parse -q --verify 'HEAD^{commit}' 2>/dev/null || true
}

# A stamp's commit: nothing if there's none.
stamp() { head -n 1 "$1" 2>/dev/null || true; }

# CHECK passed: recorded on the commit checked, the working copy still at
# it, nothing uncommitted.
record() {
  [ -n "$commit" ] || return 0
  if [ "$(clean_commit)" != "$commit" ]; then
    unrecorded="the working copy changed while $1 checked it"
    commit=''
    return 0
  fi
  [ "$1" = deps ] && [ "$update" = 0 ] && return 0
  mkdir -p "$STAMPS"
  printf '%s\n' "$commit" >"$STAMPS/$1"
}

# CHECK failed: what passed on the commit checked taken back.
forget() {
  [ -n "$commit" ] || return 0
  local file
  for file in "$STAMPS/$1" "$STAMPS/passed"; do
    [ "$(stamp "$file")" != "$commit" ] || rm -f "$file"
  done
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
    [ "$(stamp "$STAMPS/$check")" = "$commit" ] || missing="$missing, $check"
  done
  if [ -n "$missing" ]; then
    ui_warn "not for lib-push.sh: ${missing#, } not passed on ${commit:0:7} (--from and --no-update leave a check to a run before)"
    return 0
  fi
  printf '%s\n' "$commit" >"$STAMPS/passed.$$"
  mv -f "$STAMPS/passed.$$" "$STAMPS/passed"
  ui_ok "for lib-push.sh: every check passed on $(git -C "$DIR" log -1 --format='%h %s' "$commit")"
}

# ====== RUN ======

run_check() {
  local check=$1 log="$LOG_DIR/$1.log" start=$SECONDS
  ui_step "$check"
  if (cd "$DIR" && "check_$check") >"$log" 2>&1 </dev/null; then
    ui_ok "$check ($((SECONDS - start)) s)"
    record "$check"
  else
    forget "$check"
    ui_fail "$check ($((SECONDS - start)) s): $log"
    if [ "$check" = melpazoid ] && grep -q '^Findings:' "$log"; then
      sed -n '/^Findings:/,$p' "$log" | sed 's/^/    /'
    else
      tail -n 30 "$log" | sed 's/^/    /'
    fi
    ui_error "lib-check.sh: $name: $check failed"
    exit 1
  fi
}

take_lock
ui_info "$name: $DIR ($(git -C "$DIR" rev-parse --abbrev-ref HEAD 2>/dev/null || echo '?') $(git -C "$DIR" rev-parse -q --short HEAD 2>/dev/null || echo '?'), $(git -C "$DIR" status --porcelain 2>/dev/null | wc -l | tr -d ' ') files changed); logs in $LOG_DIR"
commit=$(clean_commit)
unrecorded='uncommitted changes (or not a repository of its own): commit, then check'
started=0
for check in $STEPS; do
  [ "$check" = "$from" ] && started=1
  if [ "$started" = 0 ]; then
    ui_info "$check: skipped (--from $from)"
    continue
  fi
  run_check "$check"
done
if [ "$from" = deps ]; then
  ui_ok "$name: every check passed ($SECONDS s)"
else
  ui_ok "$name: the checks from $from on passed ($SECONDS s)"
fi
passed
