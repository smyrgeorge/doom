#!/usr/bin/env bash
# What a doom sync changed loaded into your running Emacs: the one reload step
# of scripts/sync.sh and scripts/upgrade.sh (sourced by them, scripts/ui.sh
# first; ROOT is this config's folder):
#
#   packages_note    before doom sync: each package's commit and how it was
#                    compiled, in NOTES; noted is 1 then. Not without an Emacs
#   load_changed     after it: the packages that changed and what is built on
#                    them (scripts/packages-reload.sh), the libraries
#                    (scripts/lib-reload.sh), then the config's commits and its
#                    files that configure a package loaded
#                    (scripts/config-reload.sh). No Emacs: skipped, said. What
#                    it found is in the variables below
#   restart_why      "restart Emacs (scripts/restart.sh): " and each reason
#
# The script sets, for load_changed: tmp, a folder of its own; and, when it
# pulled some, libs (the agent libraries with new commits, their defaults in
# $tmp/NAME), config=1, config_old and config_new (the config's commits).
# After it: reasons (why Emacs is to restart, one each), failed (1: a reload
# failed, said), skipped (1: no Emacs to reach).
#
# NOTES stays until the packages are loaded, past a run that fails, so the next
# one loads them: PACKAGES_NOTES (default ~/.cache/agent-libraries/packages).
# DOOM_BIN (default ~/.config/emacs/bin/doom) tells where the packages are;
# EMACSCLIENT (default emacsclient) reaches your Emacs. None is exported here:
# doom sync would write it in Doom's env file.

# Some are only read by the scripts that source this one, tmp only set there.
# shellcheck disable=SC2034,SC2154

DOOM_BIN=${DOOM_BIN:-$HOME/.config/emacs/bin/doom}
EMACSCLIENT=${EMACSCLIENT:-emacsclient}
NOTES=${PACKAGES_NOTES:-$HOME/.cache/agent-libraries/packages}
STRAIGHT_DIR=${STRAIGHT_DIR:-${DOOM_BIN%/bin/*}/.local/straight}

# The working copies packages.el builds the agent libraries from, each after
# those it's built on; present, those there.
DEV_DIR=$HOME/dev
DEV_REPOS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"
present=""
for name in $DEV_REPOS; do
  [ -d "$DEV_DIR/$name" ] && present="$present $name"
done

libs=() config=0 config_old='' config_new=''
noted=0 reasons=() failed=0 skipped=0

# Your Emacs answers. Not another editor started in its place.
emacs_there() { ALTERNATE_EDITOR=false "$EMACSCLIENT" --eval t >/dev/null 2>&1; }

lib_reload() { EMACSCLIENT=$EMACSCLIENT AGENT_LIBS=$DEV_DIR bash "$ROOT/scripts/lib-reload.sh" "$@"; }
config_reload() { EMACSCLIENT=$EMACSCLIENT bash "${DOOMDIR:-$ROOT}/scripts/config-reload.sh" "$@"; }
packages() {
  EMACSCLIENT=$EMACSCLIENT STRAIGHT_DIR=$STRAIGHT_DIR bash "$ROOT/scripts/packages-reload.sh" "$@"
}

packages_note() {
  emacs_there || return 0
  ui_step "The packages' commits noted"
  if packages --note "$NOTES"; then
    noted=1
  else
    ui_warn "the packages not noted: those that change aren't loaded"
  fi
}

restart_why() {
  local why
  why=$(printf '; %s' "${reasons[@]}")
  printf 'restart Emacs (scripts/restart.sh): %s' "${why#; }"
}

# NAME's reload, ended with STATUS.
reloaded() {
  case $2 in
    0) ;;
    4) reasons+=("$1: a struct's slots changed, not loaded") ;;
    *) failed=1
       ui_fail "$1: its reload failed (exit $2)"
       reasons+=("$1: its reload failed, see above") ;;
  esac
}

# The libraries not to load on: each refused (4), and each built on one,
# HELD_BY the refused one it comes from.
held=() held_by=()
# NAME, built on one of them (it requires it, or a part of it): held too, by
# HOLDER. doom sync compiled it with the new slots' places, and your Emacs
# holds records made before.
holds() {
  local i
  for ((i = 0; i < ${#held[@]}; i++)); do
    if grep -qsF "(require '${held[i]}" "$DEV_DIR/$1"/*.el; then
      HOLDER=${held_by[i]}
      held+=("$1") held_by+=("$HOLDER")
      return 0
    fi
  done
  return 1
}

# NAME among those after it.
among() {
  local name=$1 each
  shift
  for each in "$@"; do [ "$each" != "$name" ] || return 0; done
  return 1
}

load_changed() {
  local built=() configures=() files=() code load line name file
  if ! emacs_there; then
    skipped=1
    # The next Emacs has it all.
    rm -rf "$NOTES"
    ui_warn "no Emacs to reach ($EMACSCLIENT): the reload skipped"
    return 0
  fi
  # The packages first: the libraries and the config are built on them.
  if [ "$noted" = 1 ]; then
    code=0
    packages --noted "$NOTES" --out "$tmp/packages" --pulled "${libs[*]-}" || code=$?
    while IFS= read -r line; do reasons+=("$line"); done < <(cat "$tmp/packages/reasons" 2>/dev/null)
    while IFS= read -r line; do built+=("$line"); done < <(cat "$tmp/packages/libraries" 2>/dev/null)
    while IFS= read -r line; do configures+=("$line"); done < <(cat "$tmp/packages/config" 2>/dev/null)
    while IFS=$'\t' read -r name _; do
      held+=("$name") held_by+=("$name")
    done < <(cat "$tmp/packages/held" 2>/dev/null)
    case $code in
      0|5)
        # Loaded, or your Emacs knows what it waits for.
        rm -rf "$NOTES"
        [ "$code" = 0 ] || failed=1 ;;
      *)
        # Its notes kept: the next run loads them.
        failed=1
        ui_fail "the packages: their reload failed (exit $code): scripts/sync.sh tries it again"
        reasons+=("the packages that changed: not loaded, see above") ;;
    esac
  else
    reasons+=("the packages not noted, those that changed not loaded")
  fi
  # Each after those it's built on (DEV_REPOS's order); one not pulled too, as
  # another can be built on it.
  for name in $present; do
    load=0
    ! among "$name" ${libs[@]+"${libs[@]}"} ${built[@]+"${built[@]}"} || load=1
    # Held back with a package it's built on: among the reasons already.
    ! among "$name" ${held[@]+"${held[@]}"} || continue
    if holds "$name"; then
      [ "$load" = 1 ] || continue
      ui_warn "$name: not loaded: it's built on $HOLDER, held back"
      reasons+=("$name: built on $HOLDER, not loaded")
    elif [ "$load" = 1 ]; then
      code=0
      if among "$name" ${libs[@]+"${libs[@]}"}; then
        lib_reload "$name" --noted "$tmp/$name" || code=$?
      else
        lib_reload "$name" || code=$?
      fi
      reloaded "$name" "$code"
      [ "$code" != 4 ] || { held+=("$name"); held_by+=("$name"); }
    fi
  done
  code=0
  if [ "$config" = 1 ] && [ -z "$config_old" ]; then
    # Pulled by a sync.sh from before it told.
    reasons+=("the config isn't loaded, the commit it was at not known")
  elif [ "$config" = 1 ]; then
    CONFIG_RELOAD_SYNCED=1 CONFIG_RELOAD_WAITS=$tmp/waits config_reload "$config_old..$config_new" || code=$?
    reloaded config "$code"
  fi
  # Its files that configure a package loaded again, but those just loaded. Not
  # once it's held back: they'd run with files it lacks.
  for file in ${configures[@]+"${configures[@]}"}; do
    [ "$config" = 0 ] || [ -z "$config_old" ] ||
      git -C "${DOOMDIR:-$ROOT}" diff --quiet --no-renames "$config_old" "$config_new" -- "$file" || continue
    files+=("$file")
  done
  if [ ${#files[@]} -gt 0 ] && [ "$code" != 4 ]; then
    code=0
    config_reload "${files[@]}" || code=$?
    reloaded "the config's files for these packages" "$code"
  fi
}
