#!/usr/bin/env bash
# The packages a `doom sync' updated loaded into your running Emacs, without a
# restart (docs/config-reload.md): what scripts/sync.sh and scripts/upgrade.sh
# run around it (scripts/load-changed.sh), and any other script that updates
# them can.
#
#   scripts/packages-reload.sh --note DIR      before doom sync: what each
#                                              package is at, noted in DIR
#   scripts/packages-reload.sh --noted DIR     after it: what changed since,
#                                              loaded
#   scripts/packages-reload.sh --changed DIR   after it: what changed since,
#                                              a name a line, nothing loaded
#
# --note: each installed package's commit, and a copy of what is compiled, as
# your Emacs loaded it: doom sync builds over it, and it tells which default
# changed. Noted already for this Emacs (a sync that failed, or one with
# --no-reload): kept, as your Emacs still runs what it was at then.
#
# --noted:
# 1. What changed: a package whose commit did (a pin moved in packages.el or
#    in Doom's modules, an unpinned one updated), or its recipe.
# 2. Those your Emacs has loaded, and every loaded one built on them (it
#    requires them, or says it needs them), each after the ones it's built on.
#    One it hasn't loaded stays so. A new package is put where your Emacs finds
#    it; one removed stays loaded until a restart, said.
# 3. Held back, for a restart: Org and evil; one whose native module is
#    loaded; one whose structs or classes changed slots while your Emacs holds
#    records of them (config/emacs/structs.el); and what is built on one held.
# 4. Those built on a changed one that doom sync didn't build again compiled, in
#    a process of its own: its macros and its structs' places are compiled into
#    them.
# 5. Each loaded, by config/emacs/package-reload.el: the files your Emacs has
#    loaded; a variable or a face whose default changed set again, unless you
#    changed it since. One failing is named, the others still loaded.
#
# The agent libraries built from ~/dev (scripts/lib-reload.sh's to load) and
# the config's files that advise or configure what was loaded
# (scripts/config-reload.sh's) aren't loaded here: named, as the commands to
# run, or with --out OUT written there, for load-changed.sh to run them. In
# OUT, a line each: libraries, config (files), reasons (why Emacs is to restart),
# held (a library held back, TAB, why). --pulled "NAME...": the agent
# libraries that changed too.
#
# What waits for a restart is kept in your Emacs, and said again by each run
# until then. One load into your Emacs at a time (scripts/lock.sh, LOAD_LOCK).
#
# DOOM_BIN (default ~/.config/emacs/bin/doom) tells where the packages are:
# STRAIGHT_DIR (default its .local/straight). EMACSCLIENT (default
# emacsclient) reaches your Emacs. PACKAGES_LIMIT (default 60): the seconds a
# package has to load as its defaults are compared. Exit status: 0 loaded, or
# nothing to, or held back; 5 the same, but a package failed to load (said
# which, and your Emacs knows); 1 not loaded, or not all (said why); 2 a wrong
# use; 3 no Emacs to reach. After 0 and 5, DIR can go; after another, keep it:
# --noted DIR again loads what this one didn't.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lock.sh
. "$ROOT/scripts/lock.sh"

mode='' DIR='' out='' pulled=''
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --note|--noted|--changed|--out|--pulled)
      [ $# -gt 1 ] || { ui_error "packages-reload.sh: $1 what?"; exit 2; }
      case "$1" in
        --out) out=$2 ;;
        --pulled) pulled=$2 ;;
        *) mode=${1#--} DIR=$2 ;;
      esac
      shift ;;
    *) ui_error "packages-reload.sh: no option $1 (--note, --noted, --changed DIR)"; exit 2 ;;
  esac
  shift
done
[ -n "$DIR" ] || { ui_error "packages-reload.sh: --note, --noted or --changed DIR"; exit 2; }

DOOM_BIN=${DOOM_BIN:-$HOME/.config/emacs/bin/doom}
STRAIGHT_DIR=${STRAIGHT_DIR:-${DOOM_BIN%/bin/*}/.local/straight}
EMACSCLIENT=${EMACSCLIENT:-emacsclient}
LIVE=$ROOT/config/emacs/package-reload.el

# A form's value in your Emacs, a string's quotes taken off. The Emacs side
# loaded before it, as it is now.
ask() {
  local reply
  reply=$("$EMACSCLIENT" --eval "(progn (load \"$ROOT/config/emacs/reload.el\" nil t t) (load \"$ROOT/config/emacs/structs.el\" nil t t) (load \"$LIVE\" nil t t) $1)" 2>/dev/null) || return 1
  reply=${reply#\"}
  printf '%s' "${reply%\"}"
}
no_emacs() { ui_error "packages-reload.sh: no Emacs to reach ($EMACSCLIENT)"; exit 3; }

# Each repository's commit: REPOSITORY TAB COMMIT.
commits() {
  local repo
  for repo in "$STRAIGHT_DIR"/repos/*/; do
    repo=${repo%/}
    if [ -e "$repo/.git" ]; then
      printf '%s\t%s\n' "${repo##*/}" "$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)"
    elif [ -f "$repo/.straight-commit" ]; then
      printf '%s\t%s\n' "${repo##*/}" "$(cat "$repo/.straight-commit")"
    fi
  done
}

plan() { DIR=$DIR CACHE=${BUILD%/}-cache.el PULLED=$pulled "$emacs" -Q --batch -l "$ROOT/scripts/packages-plan.el" </dev/null; }

# ====== NOTED ======

if [ "$mode" = note ]; then
  id=$(ask '(+my/packages-id)') || no_emacs
  if [ -s "$DIR/id" ] && [ "$(cat "$DIR/id")" = "$id" ]; then
    ui_ok "noted by a sync before, not loaded since"
    exit 0
  fi
  # Only a folder of this script's replaced.
  if [ -d "$DIR" ] && [ ! -e "$DIR/state" ] && [ -n "$(ls -A "$DIR")" ]; then
    ui_error "packages-reload.sh: $DIR has something else in it"
    exit 2
  fi
  rm -rf "$DIR"
  mkdir -p "$DIR/build"
  ask "(+my/packages-state \"$DIR/state\")" >/dev/null || no_emacs
  BUILD=$(ask '(directory-file-name (+my/packages--build))') || no_emacs
  emacs=$(ask '(expand-file-name invocation-name invocation-directory)') || no_emacs
  printf '%s\n' "$BUILD" >"$DIR/where"
  printf '%s\n' "$emacs" >"$DIR/emacs"
  commits >"$DIR/commits"
  [ ! -f "$BUILD-cache.el" ] || cp "$BUILD-cache.el" "$DIR/cache"
  (cd "$BUILD" && ls) >"$DIR/packages"
  # What is compiled, or isn't to be; the native modules' names.
  (
    cd "$BUILD"
    find . -type f -name '*.elc'
    find . -name '*.el' ! -name '*-autoloads.el' ! -name '*-pkg.el' | while IFS= read -r file; do
      [ -e "${file}c" ] || printf '%s\n' "$file"
    done
  ) >"$DIR/files"
  tar -C "$BUILD" -chf - -T "$DIR/files" 2>/dev/null | tar -C "$DIR/build" -xf - || true
  (cd "$BUILD" && find . -name '*.so' -o -name '*.dylib' -o -name '*.dll') |
    sed -E 's|^\./([^/]*)/(.*/)?([^/]*)\.[a-z]*$|\1	\3|' >"$DIR/modules"
  # Last: whole.
  printf '%s\n' "$id" >"$DIR/id"
  ui_ok "$(wc -l <"$DIR/commits" | tr -d ' ') repositories' commits"
  exit 0
fi

[ -s "$DIR/id" ] || { ui_error "packages-reload.sh: nothing noted in $DIR (--note DIR, before doom sync)"; exit 2; }
DIR=$(cd "$DIR" && pwd -P)
BUILD=$(cat "$DIR/where")
emacs=$(cat "$DIR/emacs")
commits >"$DIR/commits-now"

if [ "$mode" = changed ]; then
  PHASE=changed plan
  exit 0
fi

# ====== WHAT CHANGED ======

if [ -n "$out" ]; then
  mkdir -p "$out"
else
  out=$DIR/out
  rm -rf "$out"
  mkdir -p "$out"
  alone=1
fi
for file in libraries config reasons held; do : >"$out/$file"; done

trap lock_free EXIT
lock_load "the packages" || exit 1

ui_step "The packages that changed, in your Emacs"
id=$(ask '(+my/packages-id)') || no_emacs
if [ "$id" != "$(cat "$DIR/id")" ]; then
  ui_ok "your Emacs started since: it has them all"
  exit 0
fi
ask "(+my/packages-state \"$DIR/state\")" >/dev/null || no_emacs
PHASE=plan plan

new='' count=0
while IFS=$'\t' read -r kind package why files _; do
  case $kind in
    new) new="$new $package"; ui_info "$package: new" ;;
    removed)
      ui_info "$package: removed, still loaded"
      printf '%s: removed, still loaded\n' "$package" >>"$out/reasons" ;;
    unloaded) ui_info "$package: changed, not loaded in your Emacs: new once first used" ;;
    gone) ui_info "$package: $files.el gone, what it defined stays" ;;
  esac
  case "$kind $package" in
    "load telega"|"unloaded telega")
      [ "$kind" = load ] && [ "$why" != changed ] ||
        ui_warn "telega: changed: it can need another TDLib, scripts/telega.sh builds its server" ;;
  esac
  case $kind in load|library) count=$((count + 1)) ;; esac
done <"$DIR/plan"

if [ -n "$new" ]; then
  # shellcheck disable=SC2086 # a name a word
  failed_paths=$(ask "(+my/packages-path '($(printf '"%s" ' $new)))") || no_emacs
  [ -z "$failed_paths" ] || ui_warn "their autoloads failed: $failed_paths"
fi

# ====== HELD BACK ======

if [ "$count" -gt 0 ]; then
  ask "(+my/packages-held \"$DIR/ask\" \"$DIR/held\")" >/dev/null || {
    ask t >/dev/null || no_emacs
    ui_error "packages-reload.sh: your Emacs couldn't tell what it can't load: nothing loaded"
    exit 1
  }
  PHASE=hold plan
  while IFS=$'\t' read -r package kind reason; do
    ui_warn "$package: held back: $reason"
    [ "$kind" != library ] || printf '%s\t%s\n' "$package" "$reason" >>"$out/held"
  done <"$DIR/held.tsv"
  ask "(+my/packages-wait \"$DIR/wait\")" >/dev/null || no_emacs
else
  : >"$DIR/held.tsv"
  ui_ok "none your Emacs has loaded"
fi
is_held() { grep -qxF -- "$1" <<<"$(cut -f1 "$DIR/held.tsv")"; }

# ====== COMPILED, LOADED ======

log=$(mktemp "${TMPDIR:-/tmp}/packages-reload.XXXXXX")
failed=0 done_ok=()
# PACKAGE failed, as said: until a restart. Your Emacs not told: 1, for DIR to
# be kept.
fails() {
  [ "$failed" = 1 ] || failed=5
  ui_fail "$1: $2"
  printf '(("%s" failed "its reload failed"))' "$1" >"$DIR/wait"
  ask "(+my/packages-wait \"$DIR/wait\")" >/dev/null || failed=1
}
# A process that can hang on what a package does as it loads, killed with those
# it started after PACKAGES_LIMIT seconds (then 124), or as this script is
# interrupted. From outside it: Emacs takes an alarm of its own process as its.
limited() {
  perl -e '
    my $seconds = shift;
    my $pid = fork;
    exit 126 unless defined $pid;
    if (!$pid) { setpgrp; exec @ARGV or exit 127 }
    my $end = sub { my $status = shift; kill "KILL", -$pid, $pid; waitpid $pid, 0; exit $status };
    $SIG{ALRM} = sub { $end->(124) };
    $SIG{$_} = sub { $end->(130) } for qw(INT TERM HUP);
    alarm $seconds;
    waitpid $pid, 0;
    exit($? & 127 ? 128 + ($? & 127) : $? >> 8)' "${PACKAGES_LIMIT:-60}" "$@"
}

while IFS=$'\t' read -r kind package why files compile <&3; do
  case $kind in load|library) ;; *) continue ;; esac
  [ "$files" != - ] || files=''
  if [ "$kind" = library ]; then
    is_held "$package" || printf '%s\n' "$package" >>"$out/libraries"
    continue
  fi
  # Nothing of it left to load.
  [ -n "$files" ] || continue
  # Held back too: for the restart, which then runs it all anew.
  if [ "$compile" = compile ] && ! LIB_BUILD="$BUILD/$package" LIB_FILES="$files" \
       "$emacs" -Q --batch -l "$ROOT/scripts/package-compile.el" >"$log" 2>&1 </dev/null; then
    is_held "$package" || { fails "$package" "it didn't compile:"; tail -n 5 "$log" | sed 's/^/    /'; }
    continue
  fi
  ! is_held "$package" || continue
  PHASE=form PACKAGE=$package WHY=$why FILES=$files plan
  compared=0
  if [ "$why" = changed ] && [ -d "$DIR/build/$package" ] &&
       LIB_BUILD="$DIR/build/$package" LIB_FILES="$files" LIB_OUT="$DIR/before" \
         limited "$emacs" -Q --batch --init-directory="$DIR/home" -l "$ROOT/scripts/package-defaults.el" \
         >"$log" 2>&1 </dev/null; then
    # A file's own folder in a default: where it's built, not the copy's.
    sed "s|$DIR/build/|$BUILD/|g" "$DIR/before" >"$DIR/before.here"
    if LIB_BUILD="$BUILD/$package" LIB_FILES="$files" LIB_BEFORE="$DIR/before.here" LIB_FORM="$DIR/form" \
         limited "$emacs" -Q --batch --init-directory="$DIR/home" -l "$ROOT/scripts/package-defaults.el" \
         >"$log" 2>&1 </dev/null; then
      compared=1
    fi
  fi
  if [ "$compared" = 0 ]; then
    [ "$why" != changed ] || ui_warn "$package: its defaults not compared, none set again"
    PHASE=form PACKAGE=$package WHY=$why FILES=$files plan
    sed -e 's|@CHANGED@|nil|' -e 's|@FACES@|nil|' "$DIR/form" >"$DIR/form.plain"
    mv "$DIR/form.plain" "$DIR/form"
  fi
  said=$(ask "(+my/packages-load \"$DIR/form\")") || no_emacs
  case $said in
    error:*) fails "$package" "${said#error: }"; continue ;;
  esac
  IFS='|' read -r summary again kept faces_again faces_kept <<<"$said"
  [ "$why" = changed ] || summary="$summary, built on one that changed"
  ui_ok "$package: $summary"
  [ -z "$again$faces_again" ] || ui_info "$package: set to its new default: $again${again:+${faces_again:+ }}$faces_again"
  [ -z "$kept$faces_kept" ] || ui_info "$package: its default changed, kept as you have it: $kept${kept:+${faces_kept:+ }}$faces_kept"
  done_ok+=("$package")
done 3<"$DIR/plan"
rm -f "$log"

# ====== AFTER ======

if [ ${#done_ok[@]} -gt 0 ]; then
  sessions=$(ask "(+my/packages-finish '($(printf '"%s" ' "${done_ok[@]}")) \"$DIR/symbols\")") || no_emacs
  PHASE=config plan
  cp "$DIR/config" "$out/config"
  agents=''
  for package in "${done_ok[@]}"; do
    case $package in acp|shell-maker|agent-shell) agents="$agents${agents:+, }$package" ;; esac
  done
  if [ -n "$agents" ]; then
    ui_warn "$agents loaded again, $sessions agent session$([ "$sessions" = 1 ] || echo s) open: their handlers made before keep the old code"
  fi
fi

# What waits since this Emacs started, an earlier run's too.
ask "(with-temp-file \"$out/reasons.emacs\" (dolist (each (reverse +my/packages-waiting)) (insert (car each) \": \" (nth 2 each) \"\\n\")))" >/dev/null || no_emacs
cat "$out/reasons.emacs" >>"$out/reasons"
rm -f "$out/reasons.emacs"

if [ "${alone:-0}" = 1 ]; then
  while IFS= read -r library; do ui_cmd "scripts/lib-reload.sh $library"; done <"$out/libraries"
  if [ -s "$out/config" ]; then ui_cmd "scripts/config-reload.sh $(tr '\n' ' ' <"$out/config")"; fi
  while IFS= read -r reason; do ui_warn "restart Emacs: $reason"; done <"$out/reasons"
fi
exit "$failed"
