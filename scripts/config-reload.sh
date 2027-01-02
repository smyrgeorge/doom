#!/usr/bin/env bash
# What a change did to this config loaded into your running Emacs, without a
# restart (docs/config-reload.md): a merge's, as it lands.
#
#   scripts/config-reload.sh            the last commit's (a merge's: what it
#                                       brought, against its first parent)
#   scripts/config-reload.sh COMMIT     that commit's
#   scripts/config-reload.sh BRANCH     the merge that brought BRANCH in
#   scripts/config-reload.sh OLD..NEW   every commit's from OLD to NEW (a
#                                       pull's), against OLD
#   scripts/config-reload.sh FILE...    those files, against their last commit
#                                       (.local/init.el, .local/config.el:
#                                       config.el, which loads them)
#
# 1. config.el and config/**/*.el loaded again into your Emacs (its server,
#    through emacsclient), in the order Doom loads them, by
#    config/emacs/reload.el: those your Emacs has loaded (one loaded on
#    first use waits for it), a new part with the file loading it. Each
#    one's error said, the others still loaded. Loaded twice, a file leaves
#    Emacs as loading it once: a variable whose default changed gets its new
#    one (one you set since kept, said), a face its new spec, a hook or an
#    advice the file no longer adds is taken off, a timer isn't started twice,
#    evil's state maps aren't bound into themselves (doom-0buf).
#    Before, its structs compared with your Emacs's (config/emacs/structs.el):
#    one whose slots changed while your Emacs holds records of it, and nothing
#    is loaded: it names the struct and its slots, and ends with 4.
# 2. What only a restart brings, said, not loaded: packages.el, init.el
#    (scripts/sync.sh, then scripts/restart.sh), a file gone (what it defined
#    stays), a default kept, a key bound to a command not defined until a
#    restart (a module init.el just turned on: the key says so, not
#    commandp's error). It never restarts Emacs nor runs doom sync: a
#    restart ends every agent's session, the one running this too.
#
# One load into your Emacs at a time, this script's and lib-reload.sh's,
# whoever starts them: another waits, saying for which (scripts/lock.sh,
# LOAD_LOCK the lock).
#
# Its files are read from this checkout, the one your Emacs loads its config
# from. EMACSCLIENT (default emacsclient) reaches your Emacs.
# CONFIG_RELOAD_WAITS, a file (scripts/sync.sh's): what waits for a restart
# written there too, a line each. CONFIG_RELOAD_SYNCED=1 (its too): doom sync ran
# since, and the packages it changed are loaded: packages.el waits for nothing.
#
# Exit status: 0 loaded (or nothing to), 1 a file failed (said which), 2 a
# wrong use (your Emacs loading another config too), 3 no Emacs to reach (or
# gone meanwhile), 4 nothing loaded, a struct's slots changed: restart Emacs.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lock.sh
. "$ROOT/scripts/lock.sh"

commit='' range='' files=()
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    -*) ui_error "config-reload.sh: no option $1"; exit 2 ;;
    *) files+=("$1") ;;
  esac
  shift
done

EMACSCLIENT=${EMACSCLIENT:-emacsclient}

git() { command git -C "$ROOT" "$@"; }

# A file named (from here, or in this config), as its name in this config.
relative() {
  local file=$1
  case $file in
    /*) ;;
    *) [ -e "$file" ] && [ ! -e "$ROOT/$file" ] && file=$PWD/$file ;;
  esac
  case $file in
    /*) case $file in
          "$ROOT"/*) file=${file#"$ROOT"/} ;;
          *) ui_error "config-reload.sh: $1 isn't in this config ($ROOT)"; exit 2 ;;
        esac ;;
  esac
  printf '%s' "${file#./}"
}

# ====== WHAT CHANGED ======

# STATUS TAB FILE each (A, M, D), and the commit the files were at before.
changes=$(mktemp "${TMPDIR:-/tmp}/config-reload-changes.XXXXXX")
old=$(mktemp -d "${TMPDIR:-/tmp}/config-reload-old.XXXXXX")
report=$(mktemp "${TMPDIR:-/tmp}/config-reload-report.XXXXXX")
errors=$(mktemp "${TMPDIR:-/tmp}/config-reload-errors.XXXXXX")
trap 'rm -rf "$changes" "$old" "$report" "$errors"; lock_free' EXIT

if [ ${#files[@]} -eq 1 ] && [ ! -e "${files[0]}" ] && [ ! -e "$ROOT/${files[0]}" ] &&
     git rev-parse -q --verify "${files[0]}^{commit}" >/dev/null; then
  commit=${files[0]}
  files=()
elif [ ${#files[@]} -eq 1 ] && [ ! -e "${files[0]}" ] && [ ! -e "$ROOT/${files[0]}" ] &&
       [[ ${files[0]} == ?*..?* ]] &&
       from=$(git rev-parse -q --verify "${files[0]%%..*}^{commit}") &&
       to=$(git rev-parse -q --verify "${files[0]#*..}^{commit}"); then
  range=${files[0]}
  files=()
elif [ ${#files[@]} -eq 0 ]; then
  commit=HEAD
fi

if [ -n "$commit" ]; then
  # A branch merged (its tip a merge's second parent, on this branch's
  # first-parent line): that merge, as another may have landed since. awk
  # reads git's output to its end: stopping at the first, git's next write
  # was cut (SIGPIPE, with pipefail the script's end).
  tip=$(git rev-parse "$commit^{commit}")
  merge=$(git log --first-parent --merges --format='%H %P' HEAD |
            awk -v tip="$tip" '$3 == tip && !found { print $1; found = 1 }')
  [ -z "$merge" ] || commit=$merge
  git rev-parse -q --verify "$commit^1" >/dev/null || {
    ui_error "config-reload.sh: $commit has no parent to compare it with"; exit 2; }
  before="$commit^1"
  label=$(git log -1 --format='%h %s' "$commit" | cut -c1-72)
  git diff --name-status --no-renames "$before" "$commit" >"$changes"
elif [ -n "$range" ]; then
  before=$from
  count=$(git rev-list --count "$from..$to")
  label="$(git rev-parse --short "$from")..$(git rev-parse --short "$to"), $count commit$([ "$count" -eq 1 ] || echo s)"
  git diff --name-status --no-renames "$from" "$to" >"$changes"
else
  before=HEAD
  label="${#files[@]} file$([ ${#files[@]} -eq 1 ] || echo s)"
  for file in "${files[@]}"; do
    file=$(relative "$file")
    if [ -f "$ROOT/$file" ]; then
      printf 'M\t%s\n' "$file"
    elif git cat-file -e "HEAD:$file" 2>/dev/null; then
      printf 'D\t%s\n' "$file"
    else
      ui_error "config-reload.sh: no file $file in this config, nor a commit or a range of them"; exit 2
    fi
  done >"$changes"
fi

load=() gone=() sync=() own=()
while IFS=$'\t' read -r status file; do
  case $file in
    config.el|config/*.el)
      if [ "$status" = D ]; then gone+=("$file"); else load+=("$file"); fi ;;
    packages.el)
      [ -n "${CONFIG_RELOAD_SYNCED:-}" ] || sync+=("$file") ;;
    init.el|early-init.el|modules/*)
      sync+=("$file") ;;
    # Your own (docs/local.md), named: config.el loaded again, which loads
    # them in their places (init.el after its settings, config.el last).
    .local/*.el)
      own+=("$file") ;;
  esac
done <"$changes"
if [ ${#own[@]} -gt 0 ]; then
  case " ${load[*]+"${load[*]}"} " in
    *" config.el "*) ;;
    *) load+=(config.el) ;;
  esac
fi

ui_step "Loaded into your Emacs: $label"
if [ ${#load[@]} -eq 0 ] && [ ${#gone[@]} -eq 0 ] && [ ${#sync[@]} -eq 0 ]; then
  ui_ok "nothing of your Emacs's changed (config.el, config/, packages.el, init.el)"
  exit 0
fi

# ====== LOADED ======

restart=()
failed=0
if [ ${#load[@]} -gt 0 ]; then
  # Before it asks your Emacs anything: busy with another load, it could
  # answer too late.
  lock_load "$label" || exit 1
  # Your Emacs, and the config it loads: this checkout's.
  dir=$("$EMACSCLIENT" --timeout=10 --eval '(expand-file-name doom-user-dir)' 2>"$errors") || {
    ui_error "config-reload.sh: no Emacs to reach ($EMACSCLIENT): start it, as a server"
    exit 3
  }
  dir=${dir#\"}
  dir=${dir%\"}
  dir=${dir%/}
  if [ "$(cd "$dir" 2>/dev/null && pwd -P)" != "$(cd "$ROOT" && pwd -P)" ]; then
    ui_error "config-reload.sh: your Emacs loads its config from $dir, not $ROOT: $dir/scripts/config-reload.sh"
    exit 2
  fi
  list=$(printf ' "%s"' "${load[@]/#/$ROOT/}")
  structs=$("$EMACSCLIENT" --eval "(progn (load \"$ROOT/config/emacs/structs.el\" nil t t) (+my/structs-changed '(${list# })))" 2>"$errors") || {
    ui_fail "$(tr '\n' ' ' <"$errors")"
    "$EMACSCLIENT" --timeout=10 --eval t >/dev/null 2>&1 || {
      ui_error "config-reload.sh: your Emacs went away: nothing loaded"
      exit 3
    }
    ui_error "config-reload.sh: your Emacs couldn't compare its structs (config/emacs/structs.el): nothing loaded"
    exit 1
  }
  structs=${structs#\"}
  structs=${structs%\"}
  if [ -n "$structs" ]; then
    while IFS= read -r line; do
      ui_fail "$line"
    done < <(printf '%s\n' "$structs" | tr '|' '\n')
    [ ${#sync[@]} -eq 0 ] || ui_cmd "scripts/sync.sh"
    ui_cmd "scripts/restart.sh"
    ui_error "config-reload.sh: nothing loaded: the slots above changed, and your Emacs holds records made before. Restart Emacs (it ends every agent's session: the user's to run)"
    exit 4
  fi
  # Each file as it was, for what a second load doesn't redo (a default
  # changed): a new one has none.
  for file in "${load[@]}"; do
    if git cat-file -e "$before:$file" 2>/dev/null; then
      mkdir -p "$old/$(dirname "$file")"
      git show "$before:$file" >"$old/$file"
    fi
  done
  list=$(printf ' "%s"' "${load[@]}")
  form="(progn (load \"$ROOT/config/emacs/reload.el\" nil t t) (+my/reload '(${list# }) \"$old\" \"$report\"))"
  if ! failed=$("$EMACSCLIENT" --eval "$form" 2>"$errors"); then
    ui_fail "$(tr '\n' ' ' <"$errors")"
    "$EMACSCLIENT" --timeout=10 --eval t >/dev/null 2>&1 || {
      ui_error "config-reload.sh: your Emacs went away as it loaded them"
      exit 3
    }
    ui_error "config-reload.sh: your Emacs didn't load them (config/emacs/reload.el): nothing loaded"
    exit 1
  fi
  while IFS=$'\t' read -r kind text; do
    case $kind in
      ok) ui_ok "$text" ;;
      info) ui_info "$text" ;;
      warn) ui_warn "$text" ;;
      fail) ui_fail "$text" ;;
      restart) restart+=("$text") ;;
    esac
  done <"$report"
  for file in "${own[@]+"${own[@]}"}"; do
    ui_info "$file: loaded by config.el, in its place"
  done
fi

# ====== WHAT WAITS FOR A RESTART ======

for file in "${gone[@]+"${gone[@]}"}"; do
  restart+=("$file: gone, what it defined stays")
done
for file in "${sync[@]+"${sync[@]}"}"; do
  restart+=("$file: Doom reads it as it starts, after doom sync")
done
if [ ${#restart[@]} -gt 0 ]; then
  [ -z "${CONFIG_RELOAD_WAITS:-}" ] || printf '%s\n' "${restart[@]}" >"$CONFIG_RELOAD_WAITS"
  ui_step "Waits for a restart (not run here: it ends every agent's session)"
  for text in "${restart[@]}"; do
    ui_info "$text"
  done
  [ ${#sync[@]} -eq 0 ] || ui_cmd "scripts/sync.sh"
  ui_cmd "scripts/restart.sh"
fi

if [ "$failed" != 0 ]; then
  ui_error "config-reload.sh: $failed file$([ "$failed" = 1 ] || echo s) failed to load: fix, then run it again"
  exit 1
fi
