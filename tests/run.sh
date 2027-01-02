#!/usr/bin/env bash
# Runs this config's tests, each test file in a throwaway Emacs of its own
# (emacs -Q, its own init and temp folders: Doom's profile, its state and a
# running Emacs aren't touched). See docs/tests.md.
#
#   tests/run.sh               unit tests (emacs --batch)
#   tests/run.sh all           the same, and the end-to-end tests once enabled
#   tests/run.sh unit tiling   only tests/unit/test-tiling.el (names, any kind)
#   tests/run.sh --docker ...  the unit tests in Docker, or none (below)
#
# The end-to-end tests (tests/e2e: a GUI Emacs: WebKit, frames) are disabled:
# `all', or a name alone, runs the unit tests and says so; `e2e' runs nothing,
# and exits 2. E2E_TESTS=1 enables them, by hand (nothing in the repository
# sets it): E2E_TESTS=1 tests/run.sh e2e [names...]. What's said of them below
# is of such a run.
#
# On a Mac with Docker running, the unit tests run in a Linux container
# (tests/linux/run.sh, in the image tests/linux/image.sh builds), where
# programs start faster; then, on the Mac, those only it can run: the tests
# tagged `mac' (ert's :tags) of the files with a line ";; run.sh: mac". No
# Docker: all on the Mac, saying so. TESTS_ON=local: on the Mac, as is a run
# with an EMACS of its own. A test failing in Docker is a failure, not run
# again on the Mac. On Linux: here, no container. The end-to-end tests
# always run here.
#
# --docker, or TESTS_ON=docker: the unit tests in Docker, on Linux too (those
# tagged `mac' then run there with the others, and skip what only a Mac has).
# Docker not installed, or not running: said, no test run, and it exits 1. With
# an EMACS of your own (the container has its own), or --docker with
# TESTS_ON=local: refused (2).
#
# EMACS (default: emacs) runs the unit tests, EMACS_GUI (default: macOS's
# Emacs.app if there's one, else emacs) the end-to-end ones; E2E_TIMEOUT (default 180) seconds per
# end-to-end file, not counting those its waits spent with their page hidden
# (tests/helper.el's A PAGE HIDDEN); E2E_WINDOW=front shows their frame whole, focused (by
# default it's off the screen but for a corner, each Emacs's its own: its
# slot, E2E_SLOT of E2E_SLOTS, tests/helper.el). JOBS (default: the CPUs)
# unit test Emacsen run at once, E2E_JOBS (default: 8, at most JOBS)
# end-to-end ones, each file's result shown as it ends (in a terminal, a
# line under them says how many are done and running). The longest start
# first, as long as each took in its last run (tests/.durations, kept out
# of git; written after each run), so the run ends once its longest file
# does, the short ones filling the slots left; with 4 slots or more, one
# takes the shortest first for the first 30 s, so results show from the
# start. A file with a line
# ";; run.sh: alone" runs with none beside it, before the others (a test
# timing itself by the clock); one with ";; run.sh: slow" starts first
# when no run timed it yet (a new clone, CI); one with ";; run.sh: split N"
# too, in N Emacsen at once, each a share of its tests (its minutes no
# longer the run's last ones), its result one
# line. On macOS the unit test files' folders are on a RAM disk made for the
# run (RAM_DISK MB at most, taken as they're written; default 4096, 0: on
# the disk): bd (Dolt) waits for each write to reach the disk, ~40% of a
# run's time there; a failed file's folder is copied beside its log, the
# disk gone once the run ends. Not the end-to-end ones': WebKit reads no
# page from another volume (PDF.js and Excalidraw, copied there, never
# loaded). TEST_LOGS (a folder): each failed file's log copied there too, as
# KIND-NAME.txt (CI keeps them). NICE (default 10): the test Emacsen's
# niceness, so the rest of the machine goes first. Each test Emacs has a
# folder of its own for Emacs servers' sockets (XDG_RUNTIME_DIR), never
# yours; the run fails if your Emacs's socket was deleted or made again
# while it ran (`sockets_check'). An end-to-end Emacs that crashed: what
# crashed shown under its file's result, from macOS's crash report of it
# (CRASH_REPORTS, default ~/Library/Logs/DiagnosticReports; none on Linux);
# a crash of WebKit's display link (CoreVideo's, not the config's) runs it
# once more (`run_file'). Run by an agent of a crew, `all' waits for one of
# the crew's places for test suites first, saying who holds them
# (scripts/suite-place.sh); by you, never. Exits 1 if a test failed.


TESTS=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=scripts/ui.sh
. "$TESTS/../scripts/ui.sh"
# shellcheck source=scripts/suite-place.sh
. "$TESTS/../scripts/suite-place.sh"
# --docker, anywhere among the arguments: TESTS_ON=docker.
args=()
for arg in "$@"; do
  if [ "$arg" != --docker ]; then
    args+=("$arg")
  elif [ "${TESTS_ON:-docker}" = docker ]; then
    TESTS_ON=docker
  else
    ui_error "run.sh: --docker with TESTS_ON=$TESTS_ON: one or the other"
    exit 2
  fi
done
set -- ${args[@]+"${args[@]}"}
case "${TESTS_ON:-}" in
  ''|local) ;;
  docker)
    if [ "${EMACS:-emacs}" != emacs ]; then
      ui_error "run.sh: the unit tests in Docker (--docker, TESTS_ON=docker) with EMACS=$EMACS: one or the other, the container has its own Emacs"
      exit 2
    fi ;;
  *) ui_error "run.sh: TESTS_ON=$TESTS_ON: local, docker, or not set"; exit 2 ;;
esac
# Not the tests', which run a run.sh of their own.
export -n TESTS_ON
KIND=${1:-unit}
[ $# -gt 0 ] && shift
case "$KIND" in
  unit|e2e|all) ;;
  *) set -- "$KIND" "$@"; KIND=all ;;
esac
# Disabled: `e2e' ends here, before anything is made for the run.
if [ "$KIND" = e2e ] && [ "${E2E_TESTS:-}" != 1 ]; then
  ui_error "run.sh: the end-to-end tests are disabled, none run. By hand: E2E_TESTS=1 tests/run.sh e2e${*:+ $*}"
  exit 2
fi
# The whole suite, before anything is made for the run.
if [ "$KIND" = all ] && [ $# -eq 0 ]; then
  suite_place "$(cd "$TESTS/.." && pwd)" "tests/run.sh all"
fi
# In the container another run.sh started: its folder for the run (mounted
# here at the same path), where the logs, the times and the result go. Not
# seen by the tests, which run a run.sh of their own. TESTS_HOST: the system
# that one is on.
IN_DOCKER=${TESTS_RUN:-}
DOCKER_HOST_IS=${TESTS_HOST:-}
unset TESTS_RUN TESTS_HOST
OWN_EMACS=${EMACS:-}
EMACS=${EMACS:-emacs}
if [ -z "${EMACS_GUI:-}" ]; then
  EMACS_GUI=/Applications/Emacs.app/Contents/MacOS/Emacs
  [ -x "$EMACS_GUI" ] || EMACS_GUI=emacs
fi
E2E_TIMEOUT=${E2E_TIMEOUT:-180}
OWN_JOBS=${JOBS:-}
JOBS=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 1)}
E2E_JOBS=${E2E_JOBS:-$((JOBS < 8 ? JOBS : 8))}
RAM_DISK=${RAM_DISK:-4096}
# Where macOS's crash reports go (`crash_note').
CRASH_REPORTS=${CRASH_REPORTS:-$HOME/Library/Logs/DiagnosticReports}
# The test Emacsen's niceness (and their bd's, git's): the tests keep every
# CPU busy, your Emacs and apps go first (0: as any other).
NICE=${NICE:-10}
# How long each file (each part of a split one) took in its last run, a
# line each: KIND BASE PART SECONDS (see above).
TIMES=$TESTS/.durations
# A template with X's: GNU's and BSD's mktemp both take it.
TMP_ROOT=${TMPDIR:-/tmp}
if [ -n "$IN_DOCKER" ]; then
  RUN=$IN_DOCKER
  TIMES=$RUN/durations
else
  RUN=$(mktemp -d "${TMP_ROOT%/}/doom-tests.XXXXXXXXXX")
  # Whose run it is: a later run leaves its RAM disk alone while it runs
  # (`ram_disks_left').
  echo $$ >"$RUN/run.pid"
fi
# The test Emacsen's server sockets, each file's in a folder of its own
# here (`run_file'): in /tmp, as a socket's path has at most ~104
# characters (the run's folder's took most of them). Its run.pid: a later
# run leaves it alone while it runs (`sockets_left').
SOCKETS=$(mktemp -d /tmp/doom-t.XXXXXX)
echo $$ >"$SOCKETS/run.pid"
# Yours: the folders your Emacs's server puts its socket in (TMPDIR's
# emacsUID; XDG_RUNTIME_DIR's emacs if you have one), checked after the run
# (`sockets_check').
USER_SOCKET_DIRS=("${TMP_ROOT%/}/emacs$(id -u)")
[ -n "${XDG_RUNTIME_DIR:-}" ] && USER_SOCKET_DIRS+=("${XDG_RUNTIME_DIR%/}/emacs")
USER_SOCKETS=$(IFS=:; echo "${USER_SOCKET_DIRS[*]}")
# Where the unit test files' own folders go: the RAM disk, if there's one
# (below); in the container, its own temp folder (in memory), not the Mac's.
WORK=$RUN
[ -n "$IN_DOCKER" ] && WORK=$(mktemp -d /tmp/doom-tests.XXXXXXXXXX)
# The name of the file with a test Emacs's pid while it runs (`stop' kills
# it). Another in the container: its pids are other processes' on the Mac,
# whose `stop' reads the same folder.
PID=pid
[ -n "$IN_DOCKER" ] && PID=container-pid
# The container of the unit tests, once it's started (`run_docker').
CONTAINER=''
RAM_DEV=''
FAILED=()
PASSED=0

wanted() {  # wanted FILE: no names given, or FILE's name among them
  [ ${#NAMES[@]} -eq 0 ] && return 0
  local base
  base=$(basename "$1" .el)
  for name in "${NAMES[@]}"; do
    [ "$base" = "test-$name" ] || [ "$base" = "$name" ] && return 0
  done
  return 1
}

# Each file's markers (see above), read once, by one grep: a grep for each
# file and marker took 5 s before the first Emacs started, and the loop
# below forked them again ten times a second. MARK_KIND[i]: the i-th file's
# alone, split, slow or nothing; MARK_PARTS[i]: how many Emacsen run its
# tests (1 if it runs alone; a split one, its first split's N).
marks() {  # marks FILE...
  local found=() line file rest kind parts n i=0
  while IFS= read -r line; do
    found+=("$line")
  done < <(grep -H '^;; run\.sh: ' "$@" 2>/dev/null)
  MARK_KIND=() MARK_PARTS=()
  for file in "$@"; do
    kind='' parts=1
    for line in "${found[@]}"; do
      [ "${line%%:;; run.sh: *}" = "$file" ] || continue
      rest=${line#*:;; run.sh: }
      case $rest in
        alone*) kind=alone ;;
        split\ [0-9]*)
          if [ "$kind" != alone ] && [ "$kind" != split ]; then
            kind='split'
            n=${rest#split }
            parts=${n%%[!0-9]*}
          fi ;;
        slow*) [ -n "$kind" ] || kind=slow ;;
      esac
    done
    [ "$kind" = alone ] && parts=1
    MARK_KIND[i]=$kind MARK_PARTS[i]=$parts
    i=$((i + 1))
  done
}

folder_of() {  # folder_of VAR ROOT KIND FILE PART PARTS: VAR set to the folder of FILE's PART under ROOT
  local base=${4##*/}
  base=${base%.el}
  if [ "$6" -gt 1 ]; then
    printf -v "$1" '%s/%s-%s.%s' "$2" "$3" "$base" "$5"
  else
    printf -v "$1" '%s/%s-%s' "$2" "$3" "$base"
  fi
}

folder() {  # folder ROOT KIND FILE PART PARTS: the folder of FILE's PART under ROOT
  local dir
  folder_of dir "$@"
  echo "$dir"
}

work_root() {  # work_root KIND: where KIND's files' Emacsen have their folders
  if [ "$1" = unit ]; then echo "$WORK"; else echo "$RUN"; fi
}

ran() {  # ran KIND FILE PARTS: each of FILE's parts done
  local part dir
  for ((part = 1; part <= $3; part++)); do
    folder_of dir "$RUN" "$1" "$2" "$part" "$3"
    [ -e "$dir/status" ] || return 1
  done
}

# Each file (each part of a split one) has a folder for its run: its log
# (log.txt), its Emacs's pid while it runs (pid: `stop' kills it), its exit
# status once done (status), from which `report_file' shows its result
# (an end-to-end Emacs's crash too: crash; again and log.1.txt if it ran
# again, `crash_note'); and one for its Emacs: its init folder (home), the
# files its tests make (TEST_TMP), a unit test file's on the RAM disk if
# there's one, else the same. Its Emacs reads nothing: stdin /dev/null, said, not left to bash
# (3.2, macOS's, gives a job started after a loop read from <<< or < <(...)
# the script's stdin: a test asking, y-or-n-p, waited on your terminal).
#
# Its Emacs's server sockets go in a folder of its own (XDG_RUNTIME_DIR:
# Emacs's `server-socket-dir' then, where emacsclient looks, with no other
# place tried; its child Emacsen, daemons and scripts inherit it), and it
# has no EMACS_SOCKET_NAME of yours. A test Emacs that ran a server once
# deleted yours as it exited, your Emacs busy (doom-30bw; tests/helper.el's
# A SERVER). TEST_USER_SOCKET_DIRS: your folders (`USER_SOCKET_DIRS'), for
# a test to check it uses none of them.
run_file() {  # run_file KIND FILE PART PARTS [SLOT SLOTS]: an end-to-end one's frame in SLOT
  local kind=$1 file=$2 part=$3 parts=$4 slot=${5:-0} slots=${6:-1} tmp work log status pid waited hidden seconds sock
  local select=() chosen=t
  local began=$SECONDS
  tmp=$(folder "$RUN" "$kind" "$file" "$part" "$parts")
  work=$(folder "$(work_root "$kind")" "$kind" "$file" "$part" "$parts")
  log="$tmp/log.txt"
  mkdir -p "$tmp" "$work/home"
  sock=$(mktemp -d "$SOCKETS/XXXXXX")
  if [ "$kind" != e2e ]; then
    [ "$parts" -gt 1 ] && chosen="(+test-part-selector $part $parts)"
    # The tests only a Mac can run: on it alone, the others in Docker.
    [ "$kind" = mac ] && chosen="(list 'and '(tag mac) $chosen)"
    [ -n "$IN_DOCKER" ] && [ "$DOCKER_HOST_IS" = Darwin ] && chosen="(list 'and '(not (tag mac)) $chosen)"
    select=(--eval "(ert-run-tests-batch-and-exit $chosen)")
    TEST_TMP="$work" XDG_RUNTIME_DIR="$sock" TEST_USER_SOCKET_DIRS="$USER_SOCKETS" \
      env -u EMACS_SOCKET_NAME nice -n "$NICE" "$EMACS" --batch -Q --init-directory="$work/home" \
      -l "$TESTS/helper.el" -l "$file" "${select[@]}" </dev/null >"$log" 2>&1 &
    pid=$!
    echo "$pid" >"$tmp/$PID"
    wait "$pid"
    status=$?
  else
    [ "$parts" -gt 1 ] && select=(--eval "(setq +test-selector (+test-part-selector $part $parts))")
    e2e_once
    # Crashed in WebKit's display link: a race in Apple's CoreVideo, its
    # IO thread reading what the main thread released as one WebKit view
    # was torn down and the next made; likelier under a full run's load,
    # and nothing the config does (doom-yg4p). Run once more, saying so, its
    # first log kept as log.1.txt; the second run's result is the file's.
    # Only that crash: the others have been the config's to fix.
    if crashed "$status" && crash_note "$pid" "$tmp" "$work" &&
        grep -q '^crashed: .* (CVDisplayLink)$' "$tmp/crash" && grep -qF 'CVHWTime::reset()' "$tmp/crash"; then
      echo "run again: WebKit's display link crashed Emacs (CoreVideo), see $(sed -n 's/^crash report: //p' "$tmp/crash")" \
        >"$tmp/again"
      mv "$log" "$tmp/log.1.txt"
      rm -f "$tmp/crash" "$tmp/hidden"
      began=$SECONDS
      e2e_once
      crashed "$status" && crash_note "$pid" "$tmp" "$work"
    fi
  fi
  rm -f "$tmp/$PID"
  rm -rf "$sock"
  # How long it took, for the next run's order (`save_times').
  echo $((SECONDS - began)) >"$tmp/seconds"
  echo "$status" >"$tmp/status.part" && mv "$tmp/status.part" "$tmp/status"
}

# An end-to-end file's Emacs once (`e2e_once', with `run_file''s locals:
# its folders, its log, its slot), up to its cap: status its exit status,
# 124 if it was stopped at its cap; pid its Emacs's (env and nice exec it).
# Its folder's started is made as it starts: the crash reports written
# since are its run's (`crash_note'). -ApplePersistenceIgnoreState YES:
# macOS's alert asking whether to reopen its windows, after an Emacs.app
# crashed, not shown (it waited until answered, every later file timing
# out), skipped by helper.el (its NO REOPEN-WINDOWS ALERT).
e2e_once() {
  touch "$tmp/started"
  # Its log appended to: what it writes after the TIMED OUT below (its
  # backtrace, late) can't write over it.
  : >"$log"
  TEST_TMP="$work" XDG_RUNTIME_DIR="$sock" TEST_USER_SOCKET_DIRS="$USER_SOCKETS" \
    E2E_SLOT="$slot" E2E_SLOTS="$slots" E2E_HIDDEN="$tmp/hidden" \
    env -u EMACS_SOCKET_NAME nice -n "$NICE" "$EMACS_GUI" -Q \
    --init-directory="$work/home" -l "$TESTS/helper.el" -ApplePersistenceIgnoreState YES \
    -l "$file" "${select[@]}" -f +test-e2e-run \
    </dev/null >>"$log" 2>&1 &
  pid=$!
  echo "$pid" >"$tmp/$PID"
  # Its cap doesn't count the seconds its waits didn't, their page hidden
  # (tests/helper.el's A PAGE HIDDEN): its Emacs writes them to E2E_HIDDEN
  # as they pass, read here each round. Stuck, it adds none. Counted by the
  # clock (SECONDS: more than its seconds, at most one more), not in rounds:
  # a round's sleep 0.1 is a fork and an exec too, 0.35 s under a full
  # run's load, a cap of 4 s took 15 (doom-8obd).
  #
  # Bash's notice of a job a signal ended (run.sh: line N: PID Killed: 9,
  # its command line) not shown, its result says it. It comes as a command
  # returns once the job ended, the loops' sleep: their stderr /dev/null,
  # as the wait's. Shown, it came anywhere among the results, splitting one.
  waited=$SECONDS hidden=0
  while kill -0 "$pid"; do
    if [ -s "$tmp/hidden" ]; then
      read -r seconds <"$tmp/hidden"
      case $seconds in ''|*[!0-9]*) ;; *) hidden=$seconds ;; esac
    fi
    [ $((SECONDS - waited)) -le $((E2E_TIMEOUT + hidden)) ] || break
    sleep 0.1
  done 2>/dev/null
  if kill -0 "$pid" 2>/dev/null; then
    # Its backtrace first, where it's stuck (tests/helper.el's A FILE
    # STUCK): SIGUSR2, and it writes it to its log and exits. Killed if
    # it hasn't within 5 s (by the clock, as its cap).
    kill -USR2 "$pid" 2>/dev/null
    waited=$SECONDS
    while kill -0 "$pid" && [ $((SECONDS - waited)) -le 5 ]; do
      sleep 0.1
    done 2>/dev/null
    kill "$pid" 2>/dev/null
    if [ "$hidden" -gt 0 ]; then
      echo "TIMED OUT after ${E2E_TIMEOUT}s, besides ${hidden}s its page was hidden" >>"$log"
    else
      echo "TIMED OUT after ${E2E_TIMEOUT}s" >>"$log"
    fi
    status=124
  else
    wait "$pid" 2>/dev/null
    status=$?
  fi
}

crashed() {  # crashed STATUS: an end-to-end Emacs's exit STATUS says it ended by a signal, not run.sh's at its cap
  [ "$1" -ge 128 ] && [ "$1" -ne 124 ]
}

# What crashed the Emacs PID of a file (its run's folder TMP, its Emacs's
# WORK), from macOS's crash report of it: the report in CRASH_REPORTS with
# its pid, written since it started (by their times, TMP/started's: a
# report comes seconds after its crash). ReportCrash wrote one 13 s after
# its crash under a full run's load, so waited for up to 30 s, and read
# again while it isn't whole. In TMP/crash: the crashed thread and its top
# frames (tests/crash-report.el), then the report's path. 1 if there's
# none: no such folder (Linux, CI) at once.
crash_note() {  # crash_note PID TMP WORK
  local pid=$1 tmp=$2 work=$3 tries report
  [ -d "$CRASH_REPORTS" ] || return 1
  for ((tries = 0; tries < 60; tries++)); do
    report=$(find "$CRASH_REPORTS" -maxdepth 1 -name '*.ips' -newer "$tmp/started" \
               -exec grep -lE "^ *\"pid\" : $pid,\$" {} + 2>/dev/null | head -1)
    if [ -n "$report" ] &&
        "$EMACS" --batch -Q --init-directory="$work/home" -l "$TESTS/crash-report.el" \
          -f +test-crash-report-batch "$report" </dev/null >"$tmp/crash" 2>/dev/null; then
      echo "crash report: $report" >>"$tmp/crash"
      return 0
    fi
    sleep 0.5
  done
  rm -f "$tmp/crash"
  return 1
}

report_file() {  # report_file KIND FILE PARTS: its result (its parts' together), once it ran
  local kind=$1 file=$2 parts=$3 base part tmp work log status=0 code summary counts
  local total=0 unexpected=0 skipped=0 secs='' any='' locked='' r u k t
  base=${file##*/}
  base=${base%.el}
  for ((part = 1; part <= parts; part++)); do
    folder_of tmp "$RUN" "$kind" "$file" "$part" "$parts"
    code=$(cat "$tmp/status")
    [ "$code" -ne 0 ] && status=$code
    summary=$(grep -E '^Ran [0-9]+ tests?,' "$tmp/log.txt" | tail -1)
    # "Ran 74 tests, 73 results as expected, 0 unexpected, 1 skipped (DATE,
    # 1.19 sec)": 74|0|1|1.19. The parts' added up, the longest's time.
    counts=$(sed -E 's/^Ran ([0-9]+) tests?,.*[^0-9]([0-9]+) unexpected(, ([0-9]+) skipped)?.*, ([0-9.]+) sec\)$/\1|\2|\4|\5/' <<<"$summary")
    IFS='|' read -r r u k t <<<"$counts"
    case "$r" in ''|*[!0-9]*) continue ;; esac
    any=1
    total=$((total + r)) unexpected=$((unexpected + ${u:-0})) skipped=$((skipped + ${k:-0}))
    # Skipped as their page was hidden with the screen locked
    # (tests/helper.el's THE SCREEN LOCKED): said, ERT's line doesn't.
    grep -q '^Skipped: The screen is locked' "$tmp/log.txt" && locked=1
    [ -n "$t" ] && secs=$(awk -v a="${secs:-0}" -v b="$t" 'BEGIN { print (b + 0 > a + 0 ? b : a) }')
  done
  local detail="$total tests"
  [ -n "$any" ] || detail="no tests"
  [ "$unexpected" != 0 ] && detail="$detail, $unexpected failed"
  [ "$skipped" != 0 ] && detail="$detail, $skipped skipped"
  [ "$skipped" != 0 ] && [ -n "$locked" ] && detail="$detail (the screen locked)"
  [ -n "$secs" ] && detail="$detail · $(printf '%.1f' "$secs") s"
  [ "$parts" -gt 1 ] && detail="$detail, in $parts parts"
  [ -t 1 ] && printf '\r\033[K'
  local name
  name=$(printf '%-5s %-28s' "$kind" "$base")
  if [ "$status" -eq 0 ]; then
    ui_ok "$name $(ui_dim "$detail")"
  elif [ -n "$any" ]; then
    ui_fail "$name $(ui_red FAIL) $(ui_dim "$detail")"
  else
    ui_fail "$name $(ui_red FAIL) $(ui_dim "(exit $status)")"
  fi
  # A part run again, its Emacs crashed in WebKit's display link
  # (`run_file'): said, passed or not.
  for ((part = 1; part <= parts; part++)); do
    folder_of tmp "$RUN" "$kind" "$file" "$part" "$parts"
    [ -e "$tmp/again" ] && sed 's/^/      /' "$tmp/again"
  done
  if [ "$status" -eq 0 ]; then
    PASSED=$((PASSED + 1))
    return
  fi
  FAILED+=("$kind/$base")
  if [ -n "${TEST_LOGS:-}" ]; then
    mkdir -p "$TEST_LOGS" && : >"$TEST_LOGS/$kind-$base.txt"
  fi
  for ((part = 1; part <= parts; part++)); do
    folder_of tmp "$RUN" "$kind" "$file" "$part" "$parts"
    work=$(folder "$(work_root "$kind")" "$kind" "$file" "$part" "$parts")
    log="$tmp/log.txt"
    [ "$(cat "$tmp/status")" -ne 0 ] || continue
    # Each failure's condition and the list of them. Stuck, sent SIGUSR2
    # (`run_file'): where, a test's backtrace if ERT took it as a quit, else
    # its debugger's (tests/helper.el's A FILE STUCK), their innermost
    # frames. Or, if the file didn't get as far as running its tests (it
    # failed to load), the log's end.
    if grep -qE '^Ran [0-9]+ tests?,|^Backtrace \(the debugger entered|^ *QUIT +[0-9]+/' "$log"; then
      awk '/^Test .* backtrace:$/ {b = 1; n = 0}
           b && /^Test .* condition:/ {b = 0; c = 1; head = $0; next}
           b {if (n < 12) bt[n++] = $0; next}
           c {c = 0; if ($0 ~ /^ *\(quit\)$/) for (i = 0; i < n; i++) print bt[i]; print head; p = 1}
           p {print} /^ *(FAILED|QUIT) / {p = 0}
           /unexpected results:/ {q = 1} q && /^ *(FAILED|SKIPPED|PASSED|QUIT)/ {print}' "$log" |
        head -100 | sed 's/^/      /'
      awk '/^Backtrace \(the debugger entered/ {p = 1} p && !/TIMED OUT/' "$log" |
        head -40 | sed 's/^/      /'
    else
      tail -20 "$log" | sed 's/^/      /'
    fi
    grep -h 'TIMED OUT' "$log" | sed 's/^/      /'
    # A wait failed with its page hidden (tests/helper.el's A PAGE HIDDEN):
    # the screen, not the config, most likely.
    grep -h 'A wait failed, its page hidden' "$log" | sed 's/^/      /'
    # Its Emacs crashed: where (`crash_note').
    [ -e "$tmp/crash" ] && sed 's/^/      /' "$tmp/crash"
    # What its tests left, beside its log: the RAM disk goes with the run.
    [ "$work" = "$tmp" ] || cp -R "$work/." "$tmp/" 2>/dev/null
    echo "      full log: $log"
    [ -n "${TEST_LOGS:-}" ] && cat "$log" "$tmp/crash" >>"$TEST_LOGS/$kind-$base.txt" 2>/dev/null
  done
}

run_files() {  # run_files KIND N FILE...: N Emacsen running at once, each file's result shown as it ends
  local kind=$1 n=$2 shown=0 running solo='' i k part dir slot base order last='' el
  shift 2
  # slots: the folder of the file each slot's Emacs runs (an end-to-end
  # one's frame: its own corner of the screen, `+test-e2e-frame-place').
  # starts, start_parts, start_dirs: what starts, in order (a file's index,
  # its part, its folder); done_files: the files whose result is shown.
  local files=("$@") starts=() start_parts=() start_dirs=() slots=() done_files=() begun=$SECONDS
  marks "${files[@]}"
  # Those running alone first; then the longest first (each part of a split
  # one), as long as it took in its last run ($TIMES), else 60 s if it's
  # marked slow or split, 5 s if not: a file's order among those as long.
  order=$(
    { cat "$TIMES" 2>/dev/null
      echo '--'
      for i in "${!files[@]}"; do
        base=${files[i]##*/}
        for ((part = 1; part <= MARK_PARTS[i]; part++)); do
          echo "$i $part ${base%.el} ${MARK_KIND[i]:-none}"
        done
      done
    } | awk -v kind="$kind" '
      $0 == "--" { listed = 1; next }
      !listed { if ($1 == kind) took[$2 " " $3] = $4; next }
      { key = $3 " " $2
        took_it = (key in took) ? took[key] : ($4 == "slow" || $4 == "split" ? 60 : 5)
        print ($4 == "alone" ? 0 : 1), took_it, NR, $1, $2 }' |
      sort -k1,1n -k2,2nr -k3,3n
  )
  while read -r _ _ _ i part; do
    [ -n "$i" ] || continue
    folder_of dir "$RUN" "$kind" "${files[i]}" "$part" "${MARK_PARTS[i]}"
    starts+=("$i") start_parts+=("$part") start_dirs+=("$dir")
  done <<<"$order"
  # Two lanes: with 4 slots or more, one takes the shortest first for the
  # run's first 30 s, so results show from the start (every slot on a long
  # file, the first came after a minute); the others the longest first, and
  # it too after. Not longer: the short files left balance the run's end (a
  # lane to the end left files of 10 s there, the run 13 s longer). A file
  # running alone first, before either.
  local front=0 back=$((${#starts[@]} - 1)) quick='' launched=()
  while [ "$shown" -lt ${#files[@]} ]; do
    # Those running: started, not ended (bash 3.2, macOS's, has no `wait
    # -n'). Nothing forked while waiting: `jobs' piped to wc, basename, a
    # grep per file did, ten times a second.
    running=0
    for dir in "${launched[@]}"; do
      [ -e "$dir/status" ] || running=$((running + 1))
    done
    while [ "$front" -le "$back" ] && [ "$running" -lt "$n" ]; do
      k=$front
      if [ "$n" -ge 4 ] && [ $((SECONDS - begun)) -lt 30 ] && [ "${MARK_KIND[${starts[front]}]}" != alone ] &&
          { [ -z "$quick" ] || [ -e "$quick/status" ]; }; then
        k=$back
      fi
      i=${starts[k]}
      [ -n "$solo" ] && [ ! -e "$solo/status" ] && break  # one alone running
      if [ "${MARK_KIND[i]}" = alone ]; then
        [ "$running" -eq 0 ] || break
        solo=${start_dirs[k]}
      fi
      # A slot free: none running there, or its file done (its Emacs gone).
      slot=0
      while [ -n "${slots[slot]:-}" ] && [ ! -e "${slots[slot]}/status" ]; do
        slot=$((slot + 1))
      done
      slots[slot]=${start_dirs[k]}
      run_file "$kind" "${files[i]}" "${start_parts[k]}" "${MARK_PARTS[i]}" "$slot" "$n" &
      launched+=("${start_dirs[k]}")
      running=$((running + 1))
      if [ "$k" -ne "$front" ]; then
        quick=${start_dirs[k]}
        back=$((back - 1))
      else
        front=$((front + 1))
      fi
    done
    # Each file whose parts all ended: its result, now.
    for i in "${!files[@]}"; do
      [ -z "${done_files[i]:-}" ] || continue
      ran "$kind" "${files[i]}" "${MARK_PARTS[i]}" || continue
      report_file "$kind" "${files[i]}" "${MARK_PARTS[i]}"
      done_files[i]=1
      shown=$((shown + 1))
    done
    [ "$shown" -lt ${#files[@]} ] || break
    # A terminal: a line under the results says how many are done, how many
    # running, for how long (the next result replaces it).
    el=$((SECONDS - begun))
    if [ -t 1 ] && [ "$last" != "$shown $running $el" ]; then
      printf '\r\033[K  %s… %s: %d of %d done · %d running · %dm %02ds%s' "$UI_DIM" "$kind" \
        "$shown" ${#files[@]} "$running" $((el / 60)) $((el % 60)) "$UI_RESET"
      last="$shown $running $el"
    fi
    sleep 0.1
  done
  wait
  save_times "$kind" "${files[@]}"
}

save_times() {  # save_times KIND FILE...: how long each file (each part) took, in $TIMES; the others' kept
  local kind=$1 i part dir base seconds new
  new="$RUN/durations.$kind"
  shift
  : >"$new"
  for ((i = 1; i <= $#; i++)); do
    base=${!i}
    base=${base##*/}
    for ((part = 1; part <= MARK_PARTS[i - 1]; part++)); do
      folder_of dir "$RUN" "$kind" "${!i}" "$part" "${MARK_PARTS[i - 1]}"
      [ -e "$dir/seconds" ] || continue
      read -r seconds <"$dir/seconds"
      echo "$kind ${base%.el} $part $seconds" >>"$new"
    done
  done
  [ -s "$new" ] || return 0
  # Its lines, then those of the files it didn't run; written where it can
  # be (not in a read-only checkout: tests/linux/run.sh's).
  { cat "$TIMES" 2>/dev/null; } |
    awk 'NR == FNR { ran[$1 " " $2] = 1; print; next } !(($1 " " $2) in ran)' "$new" - >"$new.all" &&
    cp "$new.all" "$TIMES" 2>/dev/null
  return 0
}

# The unit tests' image, in IMAGE, if they're to run in Docker: on a Mac, with
# Docker running, or asked to (TESTS_ON=docker). 1 if they run here, said why
# unless it's what was asked. The run ends if the image doesn't build (that's
# to fix), or if there's no Docker and it was asked for.
docker_image() {
  local status
  IMAGE=''
  [ -z "$IN_DOCKER" ] && [ "${TESTS_ON:-}" != local ] || return 1
  if [ "${TESTS_ON:-}" = docker ]; then
    :
  elif [ "$(uname -s)" != Darwin ]; then
    return 1
  elif [ -n "$OWN_EMACS" ]; then
    ui_info "The unit tests run on the Mac, with EMACS=$OWN_EMACS"
    return 1
  fi
  # In the background, and waited for: a signal ends the run at once.
  "$TESTS/linux/image.sh" >"$RUN/image" </dev/null &
  wait $!
  status=$?
  read -r IMAGE <"$RUN/image"
  case "$status" in
    0) ;;
    3)
      if [ "${TESTS_ON:-}" = docker ]; then
        ui_error "run.sh: $IMAGE, and the unit tests were asked for in Docker (--docker, TESTS_ON=docker): none run"
        exit 1
      fi
      ui_warn "$IMAGE: the unit tests run on the Mac"
      return 1 ;;
    *)
      ui_error "run.sh: no image to run the unit tests in$([ "${TESTS_ON:-}" = docker ] || echo ' (TESTS_ON=local runs them on the Mac)')"
      exit 1 ;;
  esac
}

# The unit test files FILE... in a container: a run.sh there, for this one.
# It shows each result, and leaves in $RUN their logs, their times and its
# result, "passed N" and "failed KIND/NAME" lines (`docker_result').
run_docker() {  # run_docker FILE...
  local file names=() word name status logs=''
  for file in "$@"; do names+=("$(basename "$file" .el)"); done
  CONTAINER=doom-tests-${RUN##*.}
  docker_watch
  cp "$TIMES" "$RUN/durations" 2>/dev/null
  [ -n "${TEST_LOGS:-}" ] && logs=$RUN/test-logs
  # JOBS as you gave it: by default, the container's CPUs.
  JOBS=$OWN_JOBS IMAGE=$IMAGE CONTAINER=$CONTAINER TESTS_RUN=$RUN TEST_LOGS=$logs \
    "$TESTS/linux/run.sh" unit "${names[@]}" &
  wait $!
  status=$?
  : >"$RUN/docker.over"
  [ -s "$RUN/durations" ] && cp "$RUN/durations" "$TIMES" 2>/dev/null
  if [ -n "$logs" ] && [ -n "$(ls "$logs" 2>/dev/null)" ]; then
    mkdir -p "$TEST_LOGS" && cp "$logs"/* "$TEST_LOGS/"
  fi
  if [ ! -e "$RUN/docker.result" ]; then
    ui_fail "The container ended before its tests did (exit $status)"
    FAILED+=("the unit tests in Docker")
    return
  fi
  while read -r word name; do
    case "$word" in
      passed) PASSED=$((PASSED + name)) ;;
      failed) FAILED+=("$name") ;;
    esac
  done <"$RUN/docker.result"
}

docker_result() {  # in the container: the run's result, for the Mac's run.sh
  { echo "passed $PASSED"
    [ ${#FAILED[@]} -gt 0 ] && printf 'failed %s\n' "${FAILED[@]}"
  } >"$RUN/docker.result"
}

# The container removed however the run ends, its tests with it: its traps do
# (`stop'), and, kill -9 running none, a watcher of its own, as the RAM
# disk's (`ram_disk_watch').
docker_watch() {
  local run=$$
  (
    ( trap '' INT TERM HUP QUIT
      while kill -0 "$run" 2>/dev/null && [ ! -e "$RUN/docker.over" ]; do
        sleep 1
      done
      [ -e "$RUN/docker.over" ] || docker rm -f "$CONTAINER"
    ) </dev/null >/dev/null 2>&1 &
  )
}

# On macOS, the unit test files' folders on a RAM disk (see above), at
# $RUN/ram: hidden from the Finder, not indexed; on the disk if it can't be
# made.
ram_disk() {
  [ "$RAM_DISK" -gt 0 ] 2>/dev/null && command -v hdiutil >/dev/null 2>&1 || return 0
  RAM_DEV=$(hdiutil attach -nomount "ram://$((RAM_DISK * 2048))" 2>/dev/null | awk 'NR == 1 { print $1 }')
  if [ -n "$RAM_DEV" ] && mkdir -p "$RUN/ram" && newfs_hfs -v doom-tests "$RAM_DEV" >/dev/null 2>&1 &&
      diskutil mount nobrowse -mountPoint "$RUN/ram" "$RAM_DEV" >/dev/null 2>&1; then
    touch "$RUN/ram/.metadata_never_index"
    WORK=$RUN/ram
    ram_disk_watch
  else
    ram_disk_gone
    ui_warn "run.sh: no RAM disk (hdiutil): the tests' folders on the disk"
  fi
}

ram_disk_gone() {  # the RAM disk detached, its memory given back
  [ -n "$RAM_DEV" ] || return 0
  hdiutil detach "$RAM_DEV" -quiet 2>/dev/null || hdiutil detach "$RAM_DEV" -force -quiet 2>/dev/null
  RAM_DEV=''
}

# The RAM disk detached however the run ends. Its traps do (Ctrl-C, kill,
# the terminal closed: `stop', then EXIT); kill -9 runs none, and a run
# killed so left its disk mounted, its memory taken (doom-694). So a
# watcher of its own, from the disk's making: once the run is gone, its
# tests still running are stopped and the disk detached, by its mount point
# (its own: a later run's disk may have its device's name). Not a job of the
# run (forked twice): not waited for, not stopped with its jobs; deaf to
# what stops them. Its disk detached first (the run over), it ends too.
ram_disk_watch() {
  local run=$$ ram=$RUN/ram
  (
    ( trap '' INT TERM HUP QUIT
      while kill -0 "$run" 2>/dev/null && [ -e "$ram/.metadata_never_index" ]; do
        sleep 1
      done
      [ -e "$ram/.metadata_never_index" ] || exit 0
      for pidfile in "$RUN"/*/"$PID"; do
        [ -e "$pidfile" ] && kill "$(cat "$pidfile" 2>/dev/null)" 2>/dev/null
      done
      sleep 1
      hdiutil detach "$ram" -quiet 2>/dev/null || hdiutil detach "$ram" -force -quiet 2>/dev/null
    ) </dev/null >/dev/null 2>&1 &
  )
}

# RAM disks of runs over that weren't detached (a run killed before the
# watcher above, a crash), detached as a run starts: a run.sh's disk
# (mounted at doom-tests.*/ram) whose run.pid isn't a run.sh running, or,
# without one (made before it), whose run's folder hasn't changed for 6
# hours. Another run going on (another session's) keeps its disk.
ram_disks_left() {
  command -v hdiutil >/dev/null 2>&1 || return 0
  local mnt run pid
  mount | sed -nE 's|^/dev/disk[0-9]+ on (.*/doom-tests\.[A-Za-z0-9]+/ram) \(hfs.*|\1|p' |
    while read -r mnt; do
      run=${mnt%/ram}
      [ "$run" -ef "$RUN" ] && continue
      if [ -r "$run/run.pid" ]; then
        pid=''
        read -r pid <"$run/run.pid"
        [ -n "$pid" ] && ps -o command= -p "$pid" 2>/dev/null | grep -q 'run\.sh' && continue
      else
        [ -n "$(find "$run" -maxdepth 0 -mmin +360 2>/dev/null)" ] || continue
      fi
      hdiutil detach "$mnt" -quiet 2>/dev/null || hdiutil detach "$mnt" -force -quiet 2>/dev/null
    done
}

# Sockets' folders of runs over that weren't removed (a run killed with
# kill -9 runs no trap), removed as a run starts: one whose run.pid isn't a
# run.sh running. Another run going on (another session's) keeps its own;
# one just made, its run.pid not written yet, too.
sockets_left() {
  local dir pid
  for dir in /tmp/doom-t.*; do
    [ "$dir" = "$SOCKETS" ] || [ ! -r "$dir/run.pid" ] && continue
    pid=''
    read -r pid <"$dir/run.pid"
    [ -n "$pid" ] && ps -o command= -p "$pid" 2>/dev/null | grep -q 'run\.sh' && continue
    rm -rf "$dir"
  done
}

# Your Emacs's server sockets as the run starts: each entry of your socket
# folders (`USER_SOCKET_DIRS'), a line each, INODE PATH, in $RUN/sockets.
sockets_list() {
  local dir inode name
  : >"$RUN/sockets"
  for dir in "${USER_SOCKET_DIRS[@]}"; do
    [ -d "$dir" ] || continue
    # shellcheck disable=SC2012 # ls -i: the inodes, BSD's and GNU's alike
    ls -1i "$dir" 2>/dev/null | while read -r inode name; do
      echo "$inode $dir/$name"
    done >>"$RUN/sockets"
  done
}

# After the run, each still there, the same file (its inode), or which not,
# said, and 1. One gone counts only if a process still has it open (lsof):
# deleted under the Emacs serving it, as a test Emacs once deleted yours
# (doom-30bw); its Emacs ending deletes its own. Without lsof, any gone
# counts. One made again (a server started anew there): your restarting
# Emacs or its server while the tests ran does that too.
sockets_check() {
  local inode now path open='' changed=()
  while read -r inode path; do
    [ -n "$path" ] || continue
    if [ -e "$path" ]; then
      read -r now _ < <(ls -di "$path" 2>/dev/null)
      [ "$now" = "$inode" ] || changed+=("$path made again")
      continue
    fi
    if [ -z "$open" ]; then
      open="$RUN/sockets.open"
      lsof -a -U -u "$(id -u)" -F n >"$open" 2>/dev/null
    fi
    if ! command -v lsof >/dev/null 2>&1 || grep -qxF "n$path" "$open"; then
      changed+=("$path deleted, its Emacs still serving it (M-x server-start makes it again)")
    fi
  done <"$RUN/sockets"
  [ ${#changed[@]} -eq 0 ] && return 0
  ui_error "run.sh: your Emacs's server sockets changed while the tests ran (restarting Emacs or its server does too):"
  for path in "${changed[@]}"; do
    ui_error "  $path"
  done
  return 1
}

# shellcheck disable=SC2329 # run by the trap below
stop() {  # Ctrl-C, the script killed, its terminal closed: the tests running stopped too
  trap - INT TERM HUP QUIT
  local pidfile
  # Background jobs of a script ignore Ctrl-C: killed, the files' runs first
  # (their pid files then stay), then the Emacs they started.
  # shellcheck disable=SC2046 # one pid a word
  kill $(jobs -p) 2>/dev/null
  [ -n "$CONTAINER" ] && docker rm -f "$CONTAINER" >/dev/null 2>&1
  for pidfile in "$RUN"/*/"$PID"; do
    [ -e "$pidfile" ] && kill "$(cat "$pidfile" 2>/dev/null)" 2>/dev/null
  done
  [ -t 1 ] && printf '\r\033[K'
  ui_error "run.sh: stopped (logs: $RUN)"
  exit 130
}
trap stop INT TERM HUP QUIT
# shellcheck disable=SC2329 # run by the trap below
finish() {  # however the run ends: its RAM disk detached, its sockets' folders gone
  ram_disk_gone
  rm -rf "$SOCKETS"
}
trap finish EXIT

NAMES=("$@")
UNIT=()
E2E=()
if [ "$KIND" = unit ] || [ "$KIND" = all ]; then
  for file in "$TESTS"/unit/test-*.el; do
    [ -e "$file" ] && wanted "$file" && UNIT+=("$file")
  done
fi
if [ "$KIND" = all ] && [ "${E2E_TESTS:-}" != 1 ]; then
  ui_info "The end-to-end tests are disabled: the unit tests only (E2E_TESTS=1 runs both)"
elif [ "$KIND" = e2e ] || [ "$KIND" = all ]; then
  for file in "$TESTS"/e2e/test-*.el; do
    [ -e "$file" ] && wanted "$file" && E2E+=("$file")
  done
fi
# Not in the container: its $RUN is the Mac's run's, whose list it would empty.
[ -n "$IN_DOCKER" ] || sockets_list
sockets_left
ram_disks_left
if [ ${#UNIT[@]} -gt 0 ]; then
  if docker_image; then
    note="; TESTS_ON=local: on the Mac"
    [ "${TESTS_ON:-}" != docker ] || note=''
    ui_step "The unit tests, in Docker $(ui_dim "($IMAGE$note)")"
    run_docker "${UNIT[@]}"
    MAC=()
    if [ "$(uname -s)" = Darwin ]; then
      while IFS= read -r file; do
        MAC+=("$file")
      done < <(grep -l '^;; run\.sh: mac' "${UNIT[@]}")
    fi
    if [ ${#MAC[@]} -gt 0 ]; then
      ui_step "Those only the Mac can run"
      run_files mac "$JOBS" "${MAC[@]}"
    fi
  else
    ram_disk
    run_files unit "$JOBS" "${UNIT[@]}"
    ram_disk_gone
  fi
fi
[ ${#E2E[@]} -gt 0 ] && run_files e2e "$E2E_JOBS" "${E2E[@]}"

if [ $((PASSED + ${#FAILED[@]})) -eq 0 ]; then
  ui_error "run.sh: no test file${NAMES[*]:+ named ${NAMES[*]}} ($KIND)"
  exit 2
fi
if [ -n "$IN_DOCKER" ]; then
  docker_result
  [ ${#FAILED[@]} -eq 0 ] || exit 1
  exit 0
fi
echo
if [ ${#FAILED[@]} -eq 0 ]; then
  ui_step "$(ui_green "✔ All $PASSED test files passed") $(ui_dim "(logs: $RUN)")"
else
  ui_step "$(ui_red "✖ ${#FAILED[@]} failed:") ${FAILED[*]}; $PASSED passed $(ui_dim "(logs: $RUN)")"
fi
sockets_check || exit 1
[ ${#FAILED[@]} -eq 0 ] || exit 1
exit 0
