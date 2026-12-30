#!/usr/bin/env bash
# What scripts/lib-check.sh's checks compile and alone run, in a library's
# checkout: a command its scripts/test-docker.sh can run, in its container
# or, without Docker, right here.
#
#   scripts/lib-compile.sh EMACS [ARG...] -- compile [VAR=VALUE...]
#   scripts/lib-compile.sh EMACS [ARG...] -- alone FILE...
#
# compile: make compile, with those variables. EMACS and its ARGs are only
# for test-docker.sh, which mounts the load-path's folders they name.
#
# alone: each FILE compiled by EMACS with its ARGs, in an Emacs of its own,
# a warning an error, JOBS (default: the number of CPUs) at once, its .elc
# thrown away: none is written in the checkout while another file loads
# what's there. What each said is shown whole under its name, once all have
# ended: those that failed last, where the log's end shows them.
#
# --nice N, just after the --: at that niceness, in the container too. This
# script's own folder, given as -L so that the container has it, isn't put
# on the load-path.
#
# What compile says goes to the standard error. In the container
# (test-docker.sh sets TESTS_OUT there), what it writes would be lost: the
# .elc it made go to the standard output, as a tar, a failed run's too.
#
# Exit status: 0 everything compiled, 1 (or make's) something didn't, 2 a
# wrong use, 130 stopped.

set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)

emacs=()
while [ $# -gt 0 ] && [ "$1" != -- ]; do
  if [ "$1" = -L ] && [ "${2:-}" = "$HERE" ]; then shift 2; continue; fi
  emacs+=("$1")
  shift
done
[ $# -gt 1 ] && [ ${#emacs[@]} -gt 0 ] || { echo "lib-compile.sh: EMACS [ARG...] -- compile|alone ..." >&2; exit 2; }
shift
low=()
if [ "$1" = --nice ]; then low=(nice -n "$2"); shift 2; fi
what=${1:-}
[ $# = 0 ] || shift

# ====== COMPILE ======

compile() {
  local status=0 elc=() file
  if [ -z "${TESTS_OUT:-}" ]; then
    ${low[@]+"${low[@]}"} make compile "$@" >&2
    return
  fi
  rm -f ./*.elc tests/*.elc
  ${low[@]+"${low[@]}"} make compile "$@" >&2 || status=$?
  for file in *.elc tests/*.elc; do [ ! -f "$file" ] || elc+=("$file"); done
  [ ${#elc[@]} = 0 ] || tar -cf - "${elc[@]}" || return 1
  return "$status"
}

# ====== ALONE ======

# PID and the processes it started, theirs too, sent TERM: the deepest
# first, while their parent is there to find them by.
kill_tree() {
  local child
  for child in $(pgrep -P "$1" 2>/dev/null); do kill_tree "$child"; done
  kill "$1" 2>/dev/null || true
}

# FILE compiled: OUT.log what it said, OUT.passed there if it passed.
compile_alone() {
  COMPILE_TO="$2.elc" ${low[@]+"${low[@]}"} "${emacs[@]}" \
    --eval '(setq byte-compile-error-on-warn t
                  byte-compile-dest-file-function (lambda (_file) (getenv "COMPILE_TO")))' \
    -f batch-byte-compile "$1" >"$2.log" 2>&1 </dev/null && : >"$2.passed"
}

alone() {
  local file n=0 jobs failed=''
  jobs=${JOBS:-$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)}
  [ "$jobs" -ge 1 ] 2>/dev/null || jobs=1
  # Not local: its trap runs once this has returned. Its Emacs, in the
  # background, ignore a Ctrl-C.
  out=$(mktemp -d "${TMPDIR:-/tmp}/lib-check-alone.XXXXXX") || return 1
  trap 'rm -rf "$out"' EXIT
  trap 'trap "" INT TERM; for n in $(jobs -p); do kill_tree "$n"; done; wait; exit 130' INT TERM
  for file in "$@"; do
    while [ "$(jobs -pr | wc -l | tr -d ' ')" -ge "$jobs" ]; do sleep 0.05; done
    n=$((n + 1))
    compile_alone "$file" "$out/$n" &
  done
  wait
  n=0
  for file in "$@"; do
    n=$((n + 1))
    [ -f "$out/$n.passed" ] || { failed="$failed $n:$file"; continue; }
    echo "== $file"
    cat "$out/$n.log"
  done
  [ -n "$failed" ] || return 0
  for file in $failed; do
    echo "== ${file#*:}: failed"
    cat "$out/${file%%:*}.log"
  done
  return 1
}

case "$what" in
  compile) compile "$@" ;;
  alone) [ $# -gt 0 ] || { echo "lib-compile.sh: alone FILE..." >&2; exit 2; }; alone "$@" ;;
  *) echo "lib-compile.sh: $what: compile or alone" >&2; exit 2 ;;
esac
