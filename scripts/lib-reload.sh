#!/usr/bin/env bash
# One of the agent libraries this config loads from its working copy
# (agent-ui, agent-workflow, agent-workspace, in ~/dev) brought into your
# running Emacs as it is there now (skills/agent-libraries/SKILL.md):
#
#   scripts/lib-reload.sh agent-workflow         your Emacs runs its new code
#   scripts/lib-reload.sh agent-workflow --sync  then doom sync too
#
# 1. straight's build folder of it, the one your Emacs loads it from, made to
#    match the working copy: a file it lacks linked (a new file of the
#    package, or of the folders its recipe in packages.el adds: bin/,
#    skills/...), a link to a file gone removed (a .el's .elc too). It must
#    be built from the working copy (packages.el's :local-repo).
# 2. Compiled there by your Emacs's own program (its byte-code), in a process
#    of its own: straight's rebuild compiles from inside Emacs, which waits.
# 3. Loaded into your Emacs: the package's files it has loaded, in the order
#    its -parts.el requires them (a new file comes with the one requiring
#    it); those it hasn't loaded stay so, new once first used. Its caches
#    (NAME--...cache hash tables) emptied. What it has going (a workflow's
#    runs, a crew's agents, a canvas) goes on: its functions change, not its
#    state.
#
# --sync: then doom sync, from this shell (Emacs doesn't wait): what Emacs
# reads as it starts made again. Without it the next start runs the new code
# all the same; an autoload cookie (;;;###autoload) added or changed is the
# one thing that waits for doom sync.
#
# EMACSCLIENT (default emacsclient) reaches your Emacs; AGENT_LIBS (default
# ~/dev) has the working copies; PACKAGES (default: this config's packages.el)
# has their recipes; DOOM (default ~/.config/emacs/bin/doom) syncs. Exit
# status: 0 loaded, 1 not (said why), 2 a wrong use, 3 no Emacs to reach.

set -euo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"

LIBS="agent-ui agent-workflow agent-workspace"

name='' sync=0
while [ $# -gt 0 ]; do
  case "$1" in
    -h|--help) sed -n '2,/^$/{s/^# \{0,1\}//;p;}' "$0"; exit 0 ;;
    --sync) sync=1 ;;
    -*) ui_error "lib-reload.sh: no option $1 (--sync)"; exit 2 ;;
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
[ -f "$DIR/$name.el" ] || { ui_error "lib-reload.sh: no working copy of $name in $LIBS_DIR"; exit 2; }
EMACSCLIENT=${EMACSCLIENT:-emacsclient}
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

# ====== WHERE YOUR EMACS HAS IT ======

ui_step "$name in your Emacs"
reply=$(ask "(format \"%s|%s\" (or (locate-library \"$name\") \"\") (expand-file-name invocation-name invocation-directory))") || {
  ui_error "lib-reload.sh: no Emacs to reach ($EMACSCLIENT): start it, as a server"
  exit 3
}
library=${reply%%|*}
emacs=${reply#*|}
[ -n "$library" ] || { ui_error "lib-reload.sh: your Emacs has no $name to load (packages.el, doom sync)"; exit 1; }
BUILD=$(cd "$(dirname "$library")" && pwd -P)
source_dir=$(cd "$DIR" && pwd -P)
target=$(readlink "$BUILD/$name.el" || true)
if [ -z "$target" ] || [ "$(cd "$(dirname "$target")" 2>/dev/null && pwd -P)" != "$source_dir" ]; then
  ui_error "lib-reload.sh: your Emacs's $name ($BUILD) isn't built from $DIR: packages.el's recipe for it, :local-repo"
  exit 1
fi
ui_ok "loaded from $BUILD, built from $DIR"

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
compile=$(mktemp "${TMPDIR:-/tmp}/lib-reload-compile.XXXXXX")
cat >"$compile" <<'EOF'
;; Every package of straight's build on the load path, the library's files
;; compiled; one that doesn't compile stops it. Its warnings were the
;; checks' (scripts/lib-check.sh).
(setq load-prefer-newer t
      byte-compile-warnings nil)
(let ((build (getenv "LIB_BUILD")))
  (dolist (dir (directory-files (file-name-directory (directory-file-name build)) t "\\`[^.]"))
    (when (file-directory-p dir)
      (push dir load-path)))
  (dolist (file (directory-files build t "\\.el\\'"))
    (unless (or (string-suffix-p "-autoloads.el" file)
                (byte-compile-file file))
      (message "lib-reload: %s didn't compile" file)
      (kill-emacs 1))))
EOF
if LIB_BUILD="$BUILD" "$emacs" -Q --batch -l "$compile" >"$log" 2>&1 </dev/null; then
  ui_ok "$(find "$BUILD" -maxdepth 1 -name '*.elc' | wc -l | tr -d ' ') files"
  rm -f "$compile" "$log"
else
  rm -f "$compile"
  ui_fail "it didn't compile: $log"
  tail -n 20 "$log" | sed 's/^/    /'
  ui_error "lib-reload.sh: $name not loaded: your Emacs runs it as it was"
  exit 1
fi

# ====== LOADED ======

# The form loading it: @NAME@ and @BUILD@ filled in. A function's
# here-document: one inside $(...) with a backquote in it, bash 3.2 misreads.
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
                          (list (concat name "-parts"))))
           (loaded 0))
      (dolist (feature (delete-dups order))
        (when (and (string-prefix-p name feature) (featurep (intern feature)))
          (load (expand-file-name feature build) nil t)
          (setq loaded (1+ loaded))))
      (mapatoms (lambda (symbol)
                  (when (and (boundp symbol)
                             (string-match-p (concat "\\`" (regexp-quote name) "--.*cache")
                                             (symbol-name symbol))
                             (hash-table-p (symbol-value symbol)))
                    (clrhash (symbol-value symbol)))))
      (if (zerop loaded)
          "nothing of it loaded: its new code loads when first used"
        (format "%d of its files in %.2f s" loaded (- (float-time) start))))
  (error (format "error: %s" (error-message-string err))))
EOF
}

ui_step "Loaded into your Emacs"
form=$(load_form | sed -e "s|@NAME@|$name|g" -e "s|@BUILD@|$BUILD|g")
said=$(ask "$form") || { ui_error "lib-reload.sh: your Emacs didn't answer"; exit 3; }
case $said in
  error:*)
    ui_fail "$said"
    ui_error "lib-reload.sh: $name half loaded: run it again once fixed, or restart Emacs"
    exit 1 ;;
  *) ui_ok "$said" ;;
esac

if [ "$sync" = 1 ]; then
  ui_step "doom sync"
  "$DOOM" sync </dev/null || { ui_error "lib-reload.sh: doom sync failed"; exit 1; }
fi
