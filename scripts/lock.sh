#!/usr/bin/env bash
# Locks between scripts, whoever starts them (sourced by
# scripts/flow-publish.sh, one a library, and by scripts/lib-reload.sh and
# scripts/config-reload.sh, one for your Emacs; each sources scripts/ui.sh
# first):
#
#   lock_take LOCK WHAT WAITING  wait for LOCK (a file's name), then hold it.
#                                WHAT: what this script does with it, told to
#                                those that wait. WAITING: what this one waits
#                                to do, said with who holds it, again when
#                                another does. 1: LOCK can't be made there.
#   lock_load WHAT               the one that a load into your Emacs takes
#                                (LOAD_LOCK, default
#                                ~/.cache/agent-libraries/load.lock)
#   lock_free                    those this script holds let go: in its trap
#                                on EXIT, set before it takes one
#   lock_alive PID SCRIPT        PID runs SCRIPT (its name)
#
# A lock is a symbolic link to no file, its text its holder: "PID SCRIPT
# SINCE WHAT". So it's there with its holder at once, or not at all. One left
# by a script that was killed is taken over. LOCK_POLL (default 1): how many
# seconds between two looks.

LOCKS_HELD=() LOCK_NAP=''

# Alive, and not a pid that another program has since. ps saying nothing (not
# allowed, in a sandbox): alive is enough.
lock_alive() {
  local command
  kill -0 "$1" 2>/dev/null || return 1
  command=$(ps -ww -o command= -p "$1" 2>/dev/null) || return 0
  case $command in ''|*"$2"*) return 0 ;; *) return 1 ;; esac
}

# In the background, and waited for: a signal then ends the script at once.
lock_nap() {
  sleep "$1" >/dev/null 2>&1 &
  LOCK_NAP=$!
  wait "$LOCK_NAP" || true
  LOCK_NAP=''
}

# LOCK, whose holder HOLDER died, removed. By one script at a time, which
# reads it again: another may have removed it, and a third hold it now.
lock_clear() {
  local lock=$1 holder=$2
  if ! mkdir "$lock.clearing" 2>/dev/null; then
    # Killed as it cleared one.
    [ -z "$(find "$lock.clearing" -maxdepth 0 -mmin +1 2>/dev/null)" ] ||
      rmdir "$lock.clearing" 2>/dev/null || true
    lock_nap 0.1
    return 0
  fi
  if [ "$(readlink "$lock" 2>/dev/null)" = "$holder" ]; then
    rm -f "$lock"
    ui_warn "one that ended without letting go (pid ${holder%% *}): its lock taken over"
  fi
  rmdir "$lock.clearing" 2>/dev/null || true
}

lock_take() {
  local lock=$1 waiting=$3 me holder said='' missing=0 pid script since what
  me="$$ ${0##*/} $(date +%H:%M:%S) $2"
  while :; do
    mkdir -p "$(dirname "$lock")" 2>/dev/null || true
    if ln -sn "$me" "$lock" 2>/dev/null; then
      LOCKS_HELD+=("$lock")
      return 0
    fi
    holder=$(readlink "$lock" 2>/dev/null || true)
    if [ -z "$holder" ]; then
      # Let go this instant; time and again: it can't be made.
      missing=$((missing + 1))
      [ "$missing" -lt 20 ] || { ui_error "${0##*/}: its lock can't be made: $lock"; return 1; }
      lock_nap 0.1
      continue
    fi
    missing=0
    read -r pid script since what <<<"$holder"
    if ! lock_alive "$pid" "$script"; then
      lock_clear "$lock" "$holder"
      continue
    fi
    if [ "$said" != "$holder" ]; then
      ui_info "waiting to $waiting: $what (pid $pid, since $since)"
      said=$holder
    fi
    lock_nap "${LOCK_POLL:-1}"
  done
}

lock_load() {
  lock_take "${LOAD_LOCK:-$HOME/.cache/agent-libraries/load.lock}" "${0##*/} $1" "load into your Emacs"
}

lock_free() {
  local lock
  [ -z "$LOCK_NAP" ] || kill "$LOCK_NAP" 2>/dev/null || true
  for lock in "${LOCKS_HELD[@]+"${LOCKS_HELD[@]}"}"; do
    case $(readlink "$lock" 2>/dev/null) in "$$ "*) rm -f "$lock" ;; esac
  done
  LOCKS_HELD=()
}
