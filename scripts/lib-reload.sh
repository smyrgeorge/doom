#!/usr/bin/env bash
# One of the agent libraries this config loads from its working copy
# (agent-ui, agent-workflow, agent-workspace, agent-workspace-telegram,
# agent-workspace-remote, agent-panel, in ~/dev) brought into your running
# Emacs as it is there now (skills/agent-libraries/SKILL.md):
#
#   scripts/lib-reload.sh agent-workflow         your Emacs runs its new code
#   scripts/lib-reload.sh agent-workflow --sync  then doom sync too
#   scripts/lib-reload.sh agent-workflow --note FILE   its defaults noted
#   scripts/lib-reload.sh agent-workflow --noted FILE  loaded, told by them
#
# 1. straight's build folder of it, the one your Emacs loads it from, made to
#    match the working copy: a file it lacks linked (a new file of the
#    package, or of the folders its recipe in packages.el adds: bin/,
#    skills/...), a link to a file gone removed (a .el's .elc too). It must
#    be built from the working copy (packages.el's :local-repo).
# 2. Compiled there by your Emacs's own program (its byte-code), in a process
#    of its own: straight's rebuild compiles from inside Emacs, which waits.
# 3. Its structs (cl-defstruct) compared with your Emacs's, by
#    config/emacs/structs.el. One whose slots changed while your Emacs holds
#    records of it (agent-workspace's agents, a crew running): its new code
#    would read them in the wrong places, so nothing is loaded. It names the
#    struct and its slots, and ends with 4: restart Emacs (scripts/restart.sh,
#    yours to run: it ends every agent's session). The libraries built on it,
#    which have its slots' places compiled in, are compiled too, so that the
#    restart runs them all anew.
# 4. Loaded into your Emacs: the package's files it has loaded, in the order
#    its -parts.el requires them, then those it loaded on first use
#    (agent-ui's types), by name (a new file comes with the one requiring
#    it); those it hasn't loaded stay so, new once first used. Its caches
#    (NAME--...cache hash tables) emptied. What it has going (a workflow's
#    runs, a crew's agents, a canvas) goes on: its functions change, not its
#    state.
#    A defvar or defcustom whose default changed (a table's new entry, a
#    new default) is set to its new one, as a restart would, when its value
#    is still what its file's load gave it: each told by a fresh Emacs
#    loading its files as compiled before, then after. One you customized,
#    or set since it was loaded (in this config, or by the library: its
#    state), is kept; a buffer-local one, its buffers' own values too. Both
#    named.
#    A defface whose spec changed (a new colour, a new attribute) is set to
#    its new one, as eval-defun does, told the same way. One you customized,
#    a theme's (this config's custom-set-faces! too), or set since it was
#    defined (set-face-attribute) is kept. Both named.
#
# --sync: then doom sync, from this shell (Emacs doesn't wait): what Emacs
# reads as it starts made again. Without it the next start runs the new code
# all the same; an autoload cookie (;;;###autoload) added or changed is the
# one thing that waits for doom sync.
#
# --note, --noted: for a doom sync that runs before the load (scripts/sync.sh).
# It compiles the library itself, and which default or face changed (4.) is
# told by the files as they were compiled before. So --note FILE, before it,
# writes what they give in FILE, and loads nothing; --noted FILE, after it,
# loads, comparing with that (FILE empty or not there: none set again, said).
#
# One load into your Emacs at a time, this script's and config-reload.sh's,
# whoever starts them: another waits, saying for which (scripts/lock.sh,
# LOAD_LOCK the lock).
#
# EMACSCLIENT (default emacsclient) reaches your Emacs; AGENT_LIBS (default
# ~/dev) has the working copies; PACKAGES (default: this config's packages.el)
# has their recipes; DOOM (default ~/.config/emacs/bin/doom) syncs. Exit
# status: 0 loaded, 1 not (said why), 2 a wrong use, 3 no Emacs to reach, 4
# not loaded, its structs changed: restart Emacs; for
# scripts/flow-publish.sh (LIB_ISSUE_BRANCH set), 12, not 1, when it's the
# library's own code that doesn't compile or load.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
# shellcheck source=scripts/lock.sh
. "$ROOT/scripts/lock.sh"

LIBS="agent-ui agent-workflow agent-workspace agent-workspace-telegram agent-workspace-remote agent-panel"

name='' sync=0 note='' noted=''
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --sync) sync=1 ;;
    --note|--noted)
      [ -n "${2:-}" ] || { ui_error "lib-reload.sh: $1 FILE"; exit 2; }
      if [ "$1" = --note ]; then note=$2; else noted=$2; fi
      shift ;;
    -*) ui_error "lib-reload.sh: no option $1 (--sync, --note, --noted)"; exit 2 ;;
    *)
      [ -z "$name" ] || { ui_error "lib-reload.sh: one library at a time"; exit 2; }
      name=$1 ;;
  esac
  shift
done
case " $LIBS " in
  *" $name "*) ;;
  *) ui_error "lib-reload.sh: a library: ${LIBS// /, }"; exit 2 ;;
esac

LIBS_DIR=${AGENT_LIBS:-$HOME/dev}
LIBS_DIR=${LIBS_DIR%/}
DIR=$LIBS_DIR/$name
[ ! -d "$DIR" ] || [ -f "$DIR/$name.el" ] || { ui_error "lib-reload.sh: no $name.el in $DIR"; exit 2; }
[ -f "$DIR/$name.el" ] || { ui_error "lib-reload.sh: no working copy of $name in $LIBS_DIR"; exit 2; }
EMACSCLIENT=${EMACSCLIENT:-emacsclient}
# Its own code not compiling or loading.
broken=1
[ -z "${LIB_ISSUE_BRANCH:-}" ] || broken=12
PACKAGES=${PACKAGES:-$ROOT/packages.el}
DOOM=${DOOM:-$HOME/.config/emacs/bin/doom}

# A form's value in your Emacs, a string's quotes taken off (its text has no
# quote, backslash nor newline: names and paths).
ask() {
  local reply
  reply=$("$EMACSCLIENT" --eval "$1" 2>/dev/null) || return 1
  reply=${reply#\"}
  printf '%s' "${reply%\"}"
}

# ====== ONE LOAD AT A TIME ======
# Its build folder too: until this script ends.

trap lock_free EXIT
lock_load "$name" || exit 1

# ====== WHERE YOUR EMACS HAS IT ======

ui_step "$name in your Emacs"
reply=$(ask "(format \"%s|%s\" (or (locate-library \"$name\") \"\") (expand-file-name invocation-name invocation-directory))") || {
  ui_error "lib-reload.sh: no Emacs to reach ($EMACSCLIENT): start it, as a server"
  exit 3
}
library=${reply%%|*}
emacs=${reply#*|}
[ -n "$library" ] || { ui_error "lib-reload.sh: your Emacs has no $name to load: scripts/sync.sh, then restart it (packages.el declares it)"; exit 1; }
BUILD=$(cd "$(dirname "$library")" && pwd -P)
source_dir=$(cd "$DIR" && pwd -P)
target=$(readlink "$BUILD/$name.el" || true)
if [ -z "$target" ] || [ "$(cd "$(dirname "$target")" 2>/dev/null && pwd -P)" != "$source_dir" ]; then
  ui_error "lib-reload.sh: your Emacs's $name ($BUILD) isn't built from $DIR: packages.el's recipe for it, :local-repo"
  exit 1
fi
ui_ok "loaded from $BUILD, built from $DIR"

# ====== ITS DEFAULTS ======

# Its variables and faces as a fresh Emacs has them, and which changed.
defaults=$ROOT/scripts/package-defaults.el
if [ -n "$note" ]; then
  if LIB_BUILD="$BUILD" LIB_OUT="$note" "$emacs" -Q --batch -l "$defaults" >/dev/null 2>&1 </dev/null; then
    ui_ok "its defaults noted, as it's compiled now"
    exit 0
  fi
  rm -f "$note"
  ui_error "lib-reload.sh: $name's defaults not noted: a fresh Emacs couldn't tell them"
  exit 1
fi

# ====== ITS BUILD FOLDER ======

ui_step "Its build folder"
# The folders and files its recipe adds to the package's .el: :files
# (:defaults "bin" "skills"...) in packages.el.
extras=$(grep -E ":local-repo \"[^\"]*/$name\"" "$PACKAGES" | head -1 |
           sed -n 's/.*:files (:defaults\([^)]*\)).*/\1/p' | tr -d '"')
changes=0
link() {
  [ -e "$BUILD/$1" ] || [ -L "$BUILD/$1" ] && return 0
  mkdir -p "$(dirname "$BUILD/$1")"
  ln -s "$DIR/$1" "$BUILD/$1"
  changes=$((changes + 1))
  ui_info "linked $1"
}
# The package's own: its .el at the top, as straight's :defaults (not its
# tests, its -pkg.el nor its autoloads).
for file in "$DIR"/*.el; do
  base=${file##*/}
  case $base in
    *-autoloads.el|*-pkg.el|.dir-locals.el|test.el|tests.el|*-test.el|*-tests.el) ;;
    *) link "$base" ;;
  esac
done
for extra in $extras; do
  if [ -d "$DIR/$extra" ]; then
    while IFS= read -r file; do
      link "$extra/${file#"$DIR/$extra/"}"
    done < <(find "$DIR/$extra" -type f ! -name '.*')
  elif [ -f "$DIR/$extra" ]; then
    link "$extra"
  fi
done
# A link to a file gone (renamed, removed): gone too, a .el's .elc with it.
while IFS= read -r stale; do
  rm -f "$stale"
  case $stale in *.el) rm -f "${stale}c" ;; esac
  changes=$((changes + 1))
  ui_info "removed ${stale#"$BUILD/"}"
done < <(find "$BUILD" -type l ! -exec test -e {} \; -print)
[ "$changes" -gt 0 ] || ui_ok "nothing to link or remove"

# ====== COMPILED ======

ui_step "Compiled, with $emacs"
log=$(mktemp "${TMPDIR:-/tmp}/lib-reload-$name.XXXXXX")
before=$(mktemp "${TMPDIR:-/tmp}/lib-reload-before.XXXXXX")
vlog=$(mktemp "${TMPDIR:-/tmp}/lib-reload-$name-defaults.XXXXXX")
form_file=$(mktemp "${TMPDIR:-/tmp}/lib-reload-form.XXXXXX")
trap 'rm -f "$before" "$form_file"; lock_free' EXIT
# Its variables as its files compiled now give them (what your Emacs
# loaded), to tell after which default changed. Not told (a fresh Emacs
# failing): none set again. Noted before (--noted): those.
if [ -n "$noted" ]; then
  compared=0
  if [ -s "$noted" ]; then
    cat "$noted" >"$before"
    compared=1
  fi
elif LIB_BUILD="$BUILD" LIB_OUT="$before" "$emacs" -Q --batch -l "$defaults" >"$vlog" 2>&1 </dev/null; then
  compared=1
else
  compared=0
fi
compile_build() { LIB_BUILD="$1" "$emacs" -Q --batch -l "$ROOT/scripts/package-compile.el" >"$log" 2>&1 </dev/null; }
if compile_build "$BUILD"; then
  ui_ok "$(find "$BUILD" -maxdepth 1 -name '*.elc' | wc -l | tr -d ' ') files"
  rm -f "$log"
else
  rm -f "$vlog"
  ui_fail "it didn't compile: $log"
  tail -n 20 "$log" | sed 's/^/    /'
  ui_error "lib-reload.sh: $name not loaded: your Emacs runs it as it was"
  exit "$broken"
fi

# ====== ITS STRUCTS ======

ui_step "Its structs, and your Emacs's"
files=''
for file in "$BUILD"/*.el; do
  case $file in *-autoloads.el) ;; *) files="$files \"$file\"" ;; esac
done
structs=$(ask "(progn (load \"$ROOT/config/emacs/structs.el\" nil t t) (+my/structs-changed '(${files# })))") || {
  ask t >/dev/null || { ui_error "lib-reload.sh: $name not loaded: your Emacs went away"; exit 3; }
  ui_error "lib-reload.sh: $name not loaded: your Emacs couldn't compare its structs (config/emacs/structs.el)"
  exit 1
}
if [ -n "$structs" ]; then
  rm -f "$vlog"
  while IFS= read -r line; do
    ui_fail "$line"
  done < <(printf '%s\n' "$structs" | tr '|' '\n')
  for other in $LIBS; do
    dir=$(dirname "$BUILD")/$other
    [ "$other" != "$name" ] && [ -d "$dir" ] && grep -qsF "(require '$name" "$dir"/*.el || continue
    if compile_build "$dir"; then
      rm -f "$log"
      ui_info "$other, built on it, compiled again for the restart"
    else
      ui_warn "$other, built on it, didn't compile: $log"
    fi
  done
  [ "$sync" = 0 ] || ui_cmd "scripts/sync.sh"
  ui_cmd "scripts/restart.sh"
  ui_error "lib-reload.sh: $name not loaded: the slots above changed, and your Emacs holds records made before. Restart Emacs, which then runs its new code (it ends every agent's session: the user's to run)"
  exit 4
fi
ui_ok "none changed that it holds"

# ====== LOADED ======

# The form loading it: @NAME@, @BUILD@ and @ROOT@ filled in, @CHANGED@ its
# variables whose default changed, @FACES@ its faces whose spec changed.
# Its reply: what it loaded|variables set again|kept|faces set again|kept.
# A function's here-document: one inside $(...) with a backquote in it,
# bash 3.2 misreads.
load_form() {
  cat <<'EOF'
(condition-case err
    (let* ((name "@NAME@")
           (build "@BUILD@")
           (start (float-time))
           (parts (expand-file-name (concat name "-parts.el") build))
           (order (append (list name)
                          (and (file-readable-p parts)
                               (with-temp-buffer
                                 (insert-file-contents parts)
                                 (let (found)
                                   (while (re-search-forward "(require '\\([a-z0-9-]+\\))" nil t)
                                     (push (match-string 1) found))
                                   (nreverse found))))
                          (list (concat name "-parts"))
                          ;; Then those it loads on first use, no part
                          ;; requiring them (agent-ui's types): its build
                          ;; folder's others, by name.
                          (mapcar #'file-name-sans-extension
                                  (directory-files build nil "\\`[^.].*\\.el\\'"))))
           ;; (VARIABLE FEATURE OLD [NEW]): a fresh Emacs's value of it,
           ;; its files as you loaded them, and as they are now.
           (changed '@CHANGED@)
           ;; (FACE FEATURE): its defface's spec changed there.
           (faces '@FACES@)
           files said)
      (dolist (feature (delete-dups order))
        (when (and (string-prefix-p name feature)
                   (not (string-suffix-p "-autoloads" feature))
                   (featurep (intern feature)))
          (push feature files)))
      (setq files (nreverse files))
      (load "@ROOT@/config/emacs/package-reload.el" nil t t)
      (setq said (+my/package-load build files changed faces))
      (mapatoms (lambda (symbol)
                  (when (and (boundp symbol)
                             (string-match-p (concat "\\`" (regexp-quote name) "--.*cache")
                                             (symbol-name symbol))
                             (hash-table-p (symbol-value symbol)))
                    (clrhash (symbol-value symbol)))))
      (format "%s|%s|%s|%s|%s"
              (if files
                  (format "%d of its files in %.2f s" (length files) (- (float-time) start))
                "nothing of it loaded: its new code loads when first used")
              (+my/package-names (nth 0 said))
              (+my/package-names (nth 1 said))
              (+my/package-names (nth 2 said))
              (+my/package-names (nth 3 said))))
  (error (format "error: %s" (error-message-string err))))
EOF
}

ui_step "Loaded into your Emacs"
load_form | sed -e "s|@NAME@|$name|g" -e "s|@BUILD@|$BUILD|g" -e "s|@ROOT@|$ROOT|g" >"$form_file"
# Which of its variables' defaults changed: put in the form by a fresh
# Emacs, its files as they're compiled now.
if [ "$compared" = 1 ] &&
     LIB_BUILD="$BUILD" LIB_BEFORE="$before" LIB_FORM="$form_file" \
       "$emacs" -Q --batch -l "$defaults" >>"$vlog" 2>&1 </dev/null; then
  rm -f "$vlog"
else
  sed -i.bak -e 's|@CHANGED@|nil|' -e 's|@FACES@|nil|' "$form_file" && rm -f "$form_file.bak"
  ui_warn "its variables' defaults and faces not compared, none set again: $vlog"
fi
said=$(ask "$(cat "$form_file")") || { ui_error "lib-reload.sh: your Emacs didn't answer"; exit 3; }
case $said in
  error:*)
    ui_fail "$said"
    ui_error "lib-reload.sh: $name half loaded: run it again once fixed, or restart Emacs"
    exit "$broken" ;;
esac
IFS='|' read -r summary again kept faces_again faces_kept <<<"$said"
ui_ok "$summary"
[ -z "$again" ] || ui_info "set again to its new default: ${again// /, }"
[ -z "$kept" ] || ui_info "its default changed, kept as it is (customized, or set since loaded): ${kept// /, }"
[ -z "$faces_again" ] || ui_info "face set again to its new spec: ${faces_again// /, }"
[ -z "$faces_kept" ] || ui_info "its face spec changed, kept as it is (customized, a theme's, or set since loaded): ${faces_kept// /, }"

if [ "$sync" = 1 ]; then
  ui_step "doom sync"
  "$DOOM" sync </dev/null || { ui_error "lib-reload.sh: doom sync failed"; exit 1; }
fi
