#!/usr/bin/env bash
# Emacs restarted, what was open brought back (docs/restart.md): its frames,
# workspaces, windows and tabs, files and folders, crews. For a change that
# takes effect only on a restart (config.el, a package), without losing your
# place.
#
#   scripts/restart.sh           restart it
#   scripts/restart.sh --check   what would come back, and what wouldn't
#
# 1. Your Emacs (its server, reached by emacsclient) says what comes back and
#    what doesn't (an agent's session, a terminal, a turn an agent is in). A
#    buffer it would lose (a file not saved, a new buffer with text in it):
#    it stops there, saying which, nothing done.
# 2. It writes what's open (config/emacs/restart.el) and quits as kill-emacs
#    does (kill-emacs-hook runs: crews stop, Telegram says Emacs closed),
#    then starts again with the command line it was started with (macOS's
#    app as it was opened).
# 3. Started again, it brings it back; this says what came back.
#
# No Emacs running: said, and one started (a session an earlier restart
# left is brought back): the one used last, neomacs (docs/neomacs.md) or
# Emacs, as each notes its program as it starts. One that quits without
# starting again: that same one started. Run from inside Emacs (its
# terminal), this ends with it; Emacs still comes back, with what was open.
#
# EMACSCLIENT (default emacsclient) reaches your Emacs (EMACS_SOCKET_NAME:
# another server of it); EMACS_START starts one (default: the one that was
# running, else the one used last, else macOS's open -a Emacs, or emacs).
# EMACS_PROGRAM_FILE (default: restart-program, in Doom's etc folder:
# EMACSDIR's, DOOMLOCALDIR's) is where each notes its program. QUIT_TIMEOUT
# (default 60) seconds for it to quit, START_TIMEOUT (default 180) to be
# back. Exit status: 0 back (--check: nothing would be lost), 1 not (said
# why), 2 a wrong use.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

check=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --check) check=1 ;;
    *) ui_error "restart.sh: no option $1 (--check)"; exit 2 ;;
  esac
  shift
done

EMACSCLIENT=${EMACSCLIENT:-emacsclient}
QUIT_TIMEOUT=${QUIT_TIMEOUT:-60}
START_TIMEOUT=${START_TIMEOUT:-180}
LISP=$ROOT/config/emacs/restart.el
# Written by each Emacs as it starts (restart.el's `+my/restart-program-file').
EMACSDIR=${EMACSDIR:-$HOME/.config/emacs}
DOOMLOCALDIR=${DOOMLOCALDIR:-$EMACSDIR/.local}
EMACS_PROGRAM_FILE=${EMACS_PROGRAM_FILE:-${DOOMLOCALDIR%/}/etc/restart-program}
# The program running as this starts: empty if none is.
running=''
report=$(mktemp "${TMPDIR:-/tmp}/restart-report.XXXXXX")
errors=$(mktemp "${TMPDIR:-/tmp}/restart-errors.XXXXXX")
trap 'rm -f "$report" "$errors"' EXIT

# A form's value in your Emacs, a string's quotes taken off (its text has no
# quote, backslash nor newline: symbols, numbers). Status 1 if it doesn't
# answer (or the form fails: its message in $errors).
ask() {
  local reply
  reply=$("$EMACSCLIENT" --timeout=10 --eval "$1" 2>"$errors") || return 1
  reply=${reply#\"}
  printf '%s' "${reply%\"}"
}

# What your Emacs wrote to $report, a line each (KIND TAB TEXT), said.
show() {
  local kind text
  while IFS=$'\t' read -r kind text; do
    case $kind in
      ok) ui_ok "$text" ;;
      info) ui_info "$text" ;;
      warn) ui_warn "$text" ;;
      unsaved) ui_fail "not saved: $text" ;;
    esac
  done <"$report"
}

# The program to start: the one that was running, else the one used last
# (its note); on macOS, its app. Nothing if it isn't there any more, or isn't
# an app's there (one without a window, a terminal's).
program() {
  local noted='' candidate
  if [ -r "$EMACS_PROGRAM_FILE" ]; then noted=$(cat "$EMACS_PROGRAM_FILE"); fi
  for candidate in "$running" "$noted"; do
    [[ $candidate == /* && -f $candidate && -x $candidate ]] || continue
    if [ "$(uname -s)" = Darwin ]; then
      [[ $candidate == *.app/Contents/MacOS/* ]] || continue
      candidate=${candidate%/Contents/MacOS/*}
    fi
    printf '%s' "$candidate"
    return 0
  done
}

# Your Emacs started, out of this shell (it outlives it).
start_emacs() {
  local program
  program=$(program)
  if [ -n "${EMACS_START:-}" ]; then
    ui_cmd "$EMACS_START"
    (nohup sh -c "$EMACS_START" </dev/null >/dev/null 2>&1 &)
  elif [ "$(uname -s)" = Darwin ]; then
    ui_cmd "open -a ${program:-Emacs}"
    open -a "${program:-Emacs}"
  else
    ui_cmd "${program:-emacs}"
    (nohup "${program:-emacs}" </dev/null >/dev/null 2>&1 &)
  fi
}

# Status 0 if this script runs under process $1 (your Emacs's terminal).
inside() {
  local process=$$
  while [ -n "$process" ] && [ "$process" -gt 1 ]; do
    [ "$process" = "$1" ] && return 0
    process=$(ps -o ppid= -p "$process" 2>/dev/null | tr -d ' ')
  done
  return 1
}

# Until your Emacs, started again, has brought session $1 back (any, if
# empty), its report in $report; it gone without starting again (its
# restart failed), started here once. Status 1, said why, if it isn't.
wait_back() {
  local token=$1 state deadline=$((SECONDS + START_TIMEOUT)) started=0 form
  if [ -n "$token" ]; then token="\"$token\""; else token=nil; fi
  form="(if (fboundp '+my/restart-state) (+my/restart-state $token \"$report\") 'unknown)"
  while :; do
    if state=$(ask "$form"); then
      case $state in
        restored) return 0 ;;
        leaving|restoring) ;;
        unknown)
          ui_error "restart.sh: your Emacs is back, without config/emacs/restart.el: what was open is kept in its session file, for M-x +my/restart-restore"
          return 1 ;;
        *)
          ui_error "restart.sh: your Emacs is back, but didn't bring back what was open"
          return 1 ;;
      esac
    elif [ "$started" = 0 ] && [ -n "${pid:-}" ] && ! kill -0 "$pid" 2>/dev/null; then
      ui_warn "it quit without starting again: started here"
      start_emacs
      started=1
    fi
    if [ "$SECONDS" -ge "$deadline" ]; then
      ui_error "restart.sh: your Emacs isn't back after ${START_TIMEOUT}s"
      return 1
    fi
    sleep 0.5
  done
}

# ====== YOUR EMACS ======

ui_step "Your Emacs"
if ! pid=$(ask '(emacs-pid)'); then
  pid=''
  ui_warn "no Emacs running (its server: ${EMACS_SOCKET_NAME:-server})"
  [ "$check" = 0 ] || exit 1
  start_emacs
  deadline=$((SECONDS + START_TIMEOUT))
  until ask '(emacs-pid)' >/dev/null; do
    if [ "$SECONDS" -ge "$deadline" ]; then
      ui_error "restart.sh: Emacs started, but its server doesn't answer after ${START_TIMEOUT}s"
      exit 1
    fi
    sleep 0.5
  done
  ui_ok "started (pid $(ask '(emacs-pid)'))"
  # A session an earlier restart left: brought back as it starts.
  if [ "$(ask "(if (fboundp '+my/restart-state) (+my/restart-state) 'none)")" != none ]; then
    wait_back '' || exit 1
    ui_step "Back"
    show
  fi
  exit 0
fi
ui_ok "pid $pid"
running=$(ask '(file-truename (expand-file-name invocation-name invocation-directory))') || running=''
# Its side of the restart: this config's, loaded if your Emacs was started
# before it came.
if [ "$(ask "(fboundp '+my/restart)")" != t ]; then
  if ! ask "(progn (load \"$LISP\" nil t) t)" >/dev/null; then
    ui_error "restart.sh: $LISP not loaded in your Emacs: $(cat "$errors")"
    exit 1
  fi
  ui_info "config/emacs/restart.el loaded (your Emacs was started before it came)"
fi

if [ "$check" = 1 ]; then
  if ! ask "(+my/restart-check \"$report\")" >/dev/null; then
    ui_error "restart.sh: your Emacs couldn't tell: $(cat "$errors")"
    exit 1
  fi
  ui_step "A restart brings back"
  show
  if grep -q '^unsaved' "$report"; then
    ui_error "restart.sh: a restart would stop there: save (or close) the buffers above first"
    exit 1
  fi
  exit 0
fi

# ====== QUITTING ======

if inside "$pid"; then
  ui_warn "run from inside your Emacs: this ends with it; Emacs comes back all the same"
fi
ui_step "What comes back"
token=$(date +%s)-$$-$RANDOM
if ! state=$(ask "(+my/restart \"$token\" \"$report\")"); then
  show
  ui_error "restart.sh: not restarted: your Emacs couldn't save what's open: $(cat "$errors")"
  exit 1
fi
show
case $state in
  quitting) ;;
  unsaved)
    ui_error "restart.sh: not restarted: save (or close) the buffers above, then run it again"
    exit 1 ;;
  *)
    ui_error "restart.sh: not restarted: your Emacs said $state"
    exit 1 ;;
esac

ui_step "Restarting"
began=$SECONDS
deadline=$((SECONDS + QUIT_TIMEOUT))
while state=$(ask "(+my/restart-state \"$token\")") && [ "$state" = leaving ]; do
  if [ "$SECONDS" -ge "$deadline" ]; then
    ui_error "restart.sh: your Emacs hasn't quit after ${QUIT_TIMEOUT}s: look at it (it may be asking something)"
    exit 1
  fi
  sleep 0.2
done
ui_ok "quit"
wait_back "$token" || exit 1
ui_ok "started again, in $((SECONDS - began))s"

ui_step "Back"
show
