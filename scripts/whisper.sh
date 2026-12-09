#!/usr/bin/env bash
# whisper.cpp for voice input (config/voice.el, docs/voice.md): downloaded at
# a release, built here, its models downloaded and checked. Run it by hand
# (scripts/tools.sh doesn't); again after moving WHISPER_CPP below, or for
# another model.
#
#   scripts/whisper.sh                   install, or update: nothing done when
#                                        what's there is this release and
#                                        these models
#   scripts/whisper.sh MODEL...          those models (default:
#                                        large-v3-turbo-q5_0)
#   scripts/whisper.sh --check [MODEL...]  only check (exit 1: not there, or
#                                        older)
#   scripts/whisper.sh --upgrade [MODEL...]  whisper.cpp's latest release
#                                        (if newer): built, its models
#                                        checked on it, the voice tests run;
#                                        they pass: WHISPER_CPP moved here
#                                        and committed; one fails: the
#                                        release before built again
#
# WHISPER.CPP: ggml-org/whisper.cpp at WHISPER_CPP, a release tag moved on
# purpose (not its HEAD, what whisper.el's own install would clone): cloned
# into WHISPER_DIR/whisper.cpp, built by CMake (Release, its libraries linked
# in; Metal on Apple Silicon; WHISPER_CMAKE_FLAGS adds flags: -DGGML_CUDA=1),
# only build/bin/whisper-cli and whisper-server, where whisper.el looks.
#
# MODELS: whisper.cpp's models/download-ggml-model.sh (from Hugging Face) into
# its models/, as ggml-NAME.bin. large-v3-turbo-q5_0 (about 550 MB, English
# and Greek alike) comes ready-made: never quantized here. Each one checked
# once downloaded: whisper-cli transcribes whisper.cpp's samples/jfk.wav with
# it, so a broken build or a cut-off download is said here (the file deleted,
# downloaded again next time), not at the first recording.
#
# WHERE: WHISPER_DIR (default: this repository's .whisper/, kept out of git):
# whisper.cpp/, and VERSION (what's there and checked: "whisper.cpp TAG
# COMMIT", a "model NAME" each), read to skip.
# Before building: git, cmake, a C++ compiler and curl, each missing one said
# with how to install it (OS=macos|apt|dnf, scripts/os.sh); nothing installed
# here. ffmpeg (voice input records with it): said when missing.
# DRY_RUN=1 shows the commands instead of running them. WHISPER_REBUILD=1
# builds whisper.cpp again, at its release, even when it's there.
#
# --UPGRADE: as scripts/upgrade.sh does for Doom's packages. The latest
# release is whisper.cpp's newest vX.Y.Z tag. This script must have no
# uncommitted changes: the commit is its new WHISPER_CPP alone. The models
# checked are those checked before (VERSION) and those given. The tests:
# tests/run.sh unit whisper-script voice engine dictate recording (one runs
# the real whisper.cpp built here). Stopped midway (Ctrl+C): WHISPER_CPP put
# back; this script builds it again. Exit status: 0 done (committed, or
# already the latest), 1 a step failed (the release before back), 2 a wrong
# use.
set -euo pipefail
# shellcheck source=scripts/os.sh
. "$(dirname "$0")/os.sh"

WHISPER_CPP=${WHISPER_CPP:-v1.9.6}
WHISPER_REPO=https://github.com/ggml-org/whisper.cpp
DEFAULT_MODEL=large-v3-turbo-q5_0
ROOT=$(cd "$(dirname "$0")/.." && pwd)
WHISPER_DIR=${WHISPER_DIR:-$ROOT/.whisper}
WHISPER_DIR=${WHISPER_DIR%/}
SRC=$WHISPER_DIR/whisper.cpp
BIN=$SRC/build/bin

CHECK_ONLY=
UPGRADE=
MODELS=()
for arg in "$@"; do
  case "$arg" in
    --check) CHECK_ONLY=1 ;;
    --upgrade) UPGRADE=1 ;;
    -*) ui_error "usage: $0 [--check | --upgrade] [MODEL...]"; exit 2 ;;
    *)
      if [[ ! "$arg" =~ ^[A-Za-z0-9][A-Za-z0-9._-]*$ ]]; then
        ui_error "whisper.sh: $arg isn't a model's name (large-v3-turbo-q5_0, small, base.en...)"
        exit 2
      fi
      MODELS+=("$arg") ;;
  esac
done
if [ -n "$CHECK_ONLY" ] && [ -n "$UPGRADE" ]; then
  ui_error "usage: $0 [--check | --upgrade] [MODEL...]: one of them"
  exit 2
fi
GIVEN=(${MODELS[@]+"${MODELS[@]}"})
[ ${#MODELS[@]} -gt 0 ] || MODELS=("$DEFAULT_MODEL")

# What's there: VERSION's lines "whisper.cpp TAG COMMIT" and "model NAME".
built() {  # built: the tag whisper.cpp was built at, or nothing
  [ -f "$WHISPER_DIR/VERSION" ] || return 0
  awk '$1 == "whisper.cpp" { print $2 }' "$WHISPER_DIR/VERSION"
}
built_commit() {
  [ -f "$WHISPER_DIR/VERSION" ] || return 0
  awk '$1 == "whisper.cpp" { print $3 }' "$WHISPER_DIR/VERSION"
}
model_file() { printf '%s/models/ggml-%s.bin' "$SRC" "$1"; }
checked_model() {  # checked_model NAME: downloaded and checked
  [ -f "$(model_file "$1")" ] && [ -f "$WHISPER_DIR/VERSION" ] &&
    awk -v name="$1" '$1 == "model" && $2 == name { found = 1 } END { exit !found }' "$WHISPER_DIR/VERSION"
}
binaries() { [ -x "$BIN/whisper-cli" ] && [ -x "$BIN/whisper-server" ]; }
whisper_up_to_date() {
  [ -z "${WHISPER_REBUILD:-}" ] && binaries && [ "$(built)" = "$WHISPER_CPP" ]
}
checked_models() {  # checked_models: the models VERSION says were checked
  [ -f "$WHISPER_DIR/VERSION" ] || return 0
  awk '$1 == "model" { print $2 }' "$WHISPER_DIR/VERSION"
}

# write_version COMMIT MODEL...: VERSION, the models checked before kept.
write_version() {
  local commit=$1 name kept=()
  shift
  ui_cmd "write $WHISPER_DIR/VERSION"
  [ -z "${DRY_RUN:-}" ] || return 0
  if [ -f "$WHISPER_DIR/VERSION" ]; then
    while read -r key name _; do
      [ "$key" = model ] && kept+=("$name")
    done <"$WHISPER_DIR/VERSION"
  fi
  {
    printf 'whisper.cpp %s %s\n' "$WHISPER_CPP" "$commit"
    printf 'model %s\n' ${kept[@]+"${kept[@]}"} "$@" | awk '$2 != "" && !seen[$2]++'
  } >"$WHISPER_DIR/VERSION.new"
  mv "$WHISPER_DIR/VERSION.new" "$WHISPER_DIR/VERSION"
}

# how TOOL: how to install it on this system.
how() {
  case "$OS:$1" in
    macos:c++|macos:git) echo "xcode-select --install" ;;
    macos:curl) echo "macOS has it" ;;
    macos:*) echo "brew install $1" ;;
    apt:c++) echo "sudo apt install build-essential" ;;
    apt:*) echo "sudo apt install $1" ;;
    dnf:c++) echo "sudo dnf install gcc-c++" ;;
    dnf:ffmpeg) echo "sudo dnf install ffmpeg-free" ;;
    dnf:*) echo "sudo dnf install $1" ;;
    *) echo "your system's package of $1" ;;
  esac
}

WHAT="whisper.cpp $WHISPER_CPP, voice input's (config/voice.el)"

if [ -n "$CHECK_ONLY" ]; then
  status=0
  printf -v padded '%-30s' whisper.cpp
  if whisper_up_to_date; then
    ui_ok "$padded $(ui_dim "$WHAT")"
  elif binaries; then
    ui_fail "$padded $WHAT: built at $(built) (run scripts/whisper.sh) $(ui_red outdated)"
    status=1
  else
    ui_fail "$padded $WHAT (run scripts/whisper.sh) $(ui_red missing)"
    status=1
  fi
  for name in "${MODELS[@]}"; do
    printf -v padded '%-30s' "$name"
    if checked_model "$name"; then
      ui_ok "$padded $(ui_dim "its model, ggml-$name.bin")"
    else
      run_it="scripts/whisper.sh"
      [ "$name" = "$DEFAULT_MODEL" ] || run_it="$run_it $name"
      ui_fail "$padded its model (run $run_it) $(ui_red missing)"
      status=1
    fi
  done
  exit "$status"
fi

# ====== --UPGRADE ======

if [ -n "$UPGRADE" ]; then
  SELF=$ROOT/scripts/whisper.sh
  if ! git -C "$ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    ui_error "whisper.sh: $ROOT isn't a git repository: --upgrade commits the new release's pin"
    exit 2
  fi
  if ! git -C "$ROOT" diff --quiet HEAD -- scripts/whisper.sh; then
    ui_error "whisper.sh: scripts/whisper.sh has uncommitted changes: commit or stash them first (the commit is its new pin alone)"
    exit 2
  fi

  ui_step "whisper.cpp's latest release"
  ui_cmd "git ls-remote --tags --refs $WHISPER_REPO"
  latest=$(git ls-remote --tags --refs "$WHISPER_REPO" 2>/dev/null |
             sed -nE 's#^[0-9a-f]+[[:space:]]+refs/tags/(v[0-9]+\.[0-9]+\.[0-9]+)$#\1#p' |
             sort -V | tail -1 || true)
  if [ -z "$latest" ]; then
    ui_fail "whisper.cpp's releases: none found (offline?)"
    exit 1
  fi
  old=$WHISPER_CPP
  printf -v padded '%-30s' whisper.cpp
  if [ "$(printf '%s\n%s\n' "$latest" "$old" | sort -V | tail -1)" = "$old" ]; then
    ui_ok "$padded $(ui_dim "$old, its latest release")"
    exit 0
  fi
  ui_ok "$padded $old → $(ui_green "$latest")"

  # Its models: those checked before, those given (else the default).
  models=()
  while IFS= read -r name; do
    case " ${models[*]-} " in
      *" $name "*|"  ") ;;
      *) [ -n "$name" ] && models+=("$name") ;;
    esac
  done < <(checked_models; printf '%s\n' ${GIVEN[@]+"${GIVEN[@]}"})
  [ ${#models[@]} -gt 0 ] || models=("$DEFAULT_MODEL")

  # The pin: this file replaced, not edited in place (bash reads the script
  # it runs as it goes). Put back by git.
  set_pin() {
    ui_cmd "WHISPER_CPP=$1 in scripts/whisper.sh"
    [ -z "${DRY_RUN:-}" ] || return 0
    cp -p "$SELF" "$SELF.new"
    sed -E 's/^(WHISPER_CPP=\$\{WHISPER_CPP:-)[^}]*\}/\1'"$1"'}/' "$SELF" >"$SELF.new"
    if ! grep -qxF "WHISPER_CPP=\${WHISPER_CPP:-$1}" "$SELF.new"; then
      rm -f "$SELF.new"
      ui_fail "scripts/whisper.sh: no WHISPER_CPP=\${WHISPER_CPP:-...} line to move"
      return 1
    fi
    mv -f "$SELF.new" "$SELF"
  }
  pin_back() {
    [ -n "${DRY_RUN:-}" ] || git -C "$ROOT" checkout -q -- scripts/whisper.sh
  }
  finished=0
  # shellcheck disable=SC2329 # run by the trap below
  stopped() {
    if [ "$finished" -eq 0 ]; then
      pin_back
      ui_warn "stopped: WHISPER_CPP back to $old; scripts/whisper.sh builds it again"
    fi
  }
  trap stopped EXIT

  # The release before, built again: the pin put back.
  back() {
    finished=1
    pin_back
    ui_step "whisper.cpp $old again"
    if WHISPER_CPP=$old WHISPER_REBUILD=1 bash "$SELF" "${models[@]}"; then
      ui_ok "$padded $(ui_dim "$old, as it was; nothing committed")"
    else
      ui_fail "whisper.cpp $old: not built again: run scripts/whisper.sh"
    fi
    exit 1
  }

  set_pin "$latest" || { finished=1; exit 1; }
  if ! WHISPER_CPP=$latest bash "$SELF" "${models[@]}"; then
    ui_error "whisper.sh: whisper.cpp $latest didn't build, or a model didn't transcribe with it: back to $old"
    back
  fi
  ui_step "The tests"
  tests=(unit whisper-script voice engine dictate recording)
  ui_cmd "tests/run.sh ${tests[*]}"
  if [ -z "${DRY_RUN:-}" ] && ! WHISPER_DIR=$WHISPER_DIR "$ROOT/tests/run.sh" "${tests[@]}"; then
    ui_error "whisper.sh: the tests fail with whisper.cpp $latest: back to $old"
    back
  fi
  finished=1
  message="Voice input: whisper.cpp $latest (was $old), built, its models and the voice tests passing (scripts/whisper.sh --upgrade)"
  ui_cmd "git commit -m \"$message\" -- scripts/whisper.sh"
  if [ -z "${DRY_RUN:-}" ]; then
    if ! git -C "$ROOT" commit -q -m "$message" -- scripts/whisper.sh; then
      ui_error "whisper.sh: the commit failed: whisper.cpp $latest is in scripts/whisper.sh, built and tested; commit it by hand"
      exit 1
    fi
    ui_ok "committed: $(git -C "$ROOT" log -1 --format='%h %s' | cut -c1-80)"
  fi
  ui_step "✔ whisper.cpp $latest: voice input uses it from its next recording"
  exit 0
fi

# ====== INSTALLING ======

ui_step "whisper.cpp $WHISPER_CPP $(ui_dim "(voice input; into $WHISPER_DIR)")"

# ffmpeg: voice input records with it; not needed here.
printf -v padded '%-30s' ffmpeg
if command -v ffmpeg >/dev/null 2>&1; then
  have_ffmpeg=1
else
  have_ffmpeg=
  ui_warn "$padded voice input records with it: $(how ffmpeg)"
fi

if whisper_up_to_date; then
  ui_ok "$(printf '%-30s' whisper.cpp) $(ui_dim "there, at $WHISPER_CPP")"
  commit=$(built_commit)
else
  # What the download and the build need.
  missing=0
  for tool in git cmake c++ curl; do
    if ! command -v "$tool" >/dev/null 2>&1; then
      ui_fail "$(printf '%-30s' "$tool") needed to build whisper.cpp: $(how "$tool") $(ui_red missing)"
      missing=$((missing + 1))
    fi
  done
  if [ "$missing" -gt 0 ]; then
    ui_error "whisper.sh: install what's missing, then run it again"
    exit 1
  fi

  # Its source at the tag: cloned, or the tag fetched (the pin moved). The
  # models in models/ (not in git) stay.
  if [ ! -d "$SRC/.git" ]; then
    run mkdir -p "$WHISPER_DIR"
    if ! quiet git -c advice.detachedHead=false clone --depth 1 --branch "$WHISPER_CPP" "$WHISPER_REPO" "$SRC"; then
      ui_fail "whisper.cpp $WHISPER_CPP: not downloaded"
      exit 1
    fi
  elif [ "$(built)" != "$WHISPER_CPP" ] || [ -n "${WHISPER_REBUILD:-}" ]; then
    if ! quiet git -C "$SRC" fetch --depth 1 origin "refs/tags/$WHISPER_CPP:refs/tags/$WHISPER_CPP" ||
        ! quiet git -C "$SRC" -c advice.detachedHead=false checkout --force "$WHISPER_CPP"; then
      ui_fail "whisper.cpp $WHISPER_CPP: not downloaded"
      exit 1
    fi
  fi
  commit=COMMIT
  [ -n "${DRY_RUN:-}" ] || commit=$(git -C "$SRC" rev-parse HEAD)

  # Built: whisper-cli (what whisper.el runs) and whisper-server, nothing else.
  jobs=$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo 4)
  ui_info "building: a minute or two"
  # shellcheck disable=SC2086 # WHISPER_CMAKE_FLAGS: several flags
  if ! quiet cmake -S "$SRC" -B "$SRC/build" -DCMAKE_BUILD_TYPE=Release -DBUILD_SHARED_LIBS=OFF \
        -DWHISPER_BUILD_TESTS=OFF ${WHISPER_CMAKE_FLAGS:-} ||
      ! quiet cmake --build "$SRC/build" --config Release -j "$jobs" --target whisper-cli whisper-server; then
    ui_fail "whisper.cpp $WHISPER_CPP: its build failed (git, cmake and a C++ compiler: see above)"
    exit 1
  fi
  if [ -z "${DRY_RUN:-}" ] && ! binaries; then
    ui_fail "whisper.cpp $WHISPER_CPP: built, but no build/bin/whisper-cli and whisper-server"
    exit 1
  fi
  # The models checked before, checked again on this build.
  while IFS= read -r name; do
    case " ${MODELS[*]} " in
      *" $name "*) ;;
      *) [ -n "$name" ] && MODELS+=("$name") ;;
    esac
  done < <(checked_models)
  [ -n "${DRY_RUN:-}" ] || : >"$WHISPER_DIR/VERSION"
  write_version "$commit"
  ui_ok "$(printf '%-30s' whisper.cpp) $(ui_green built) $(ui_dim "$WHISPER_CPP, ${commit:0:12}")"
fi

# The models: downloaded (models/download-ggml-model.sh shows its progress),
# then checked on whisper.cpp's sample.
for name in "${MODELS[@]}"; do
  printf -v padded '%-30s' "$name"
  file=$(model_file "$name")
  if checked_model "$name"; then
    ui_ok "$padded $(ui_dim "there")"
    continue
  fi
  there=
  [ -f "$file" ] && there=1
  if ! run "$SRC/models/download-ggml-model.sh" "$name" "$SRC/models"; then
    rm -f "$file"  # what a cut-off download left
    ui_fail "$name: not downloaded (its name? whisper.cpp's models/download-ggml-model.sh lists them)"
    exit 1
  fi
  ui_cmd "$BIN/whisper-cli -m $file -f $SRC/samples/jfk.wav -l en -nt -np"
  if [ -z "${DRY_RUN:-}" ]; then
    heard=$("$BIN/whisper-cli" -m "$file" -f "$SRC/samples/jfk.wav" -l en -nt -np 2>/dev/null || true)
    if ! grep -qi "your country" <<<"$heard"; then
      rm -f "$file"
      ui_fail "$name: whisper-cli didn't transcribe whisper.cpp's sample with it (deleted: run it again)"
      exit 1
    fi
  fi
  write_version "$commit" "$name"
  said=$(printf '%s' "${heard:-}" | tr -s ' \n' ' ' | sed 's/^ //' | cut -c1-40)
  if [ -n "$there" ]; then
    ui_ok "$padded $(ui_green "checked again")${said:+ $(ui_dim "\"${said}…\"")}"
  else
    ui_ok "$padded $(ui_green downloaded)${said:+$(ui_dim ", checked: \"${said}…\"")}"
  fi
done

# The microphone: Emacs records, and macOS asks Emacs the first time.
if [ "$OS" = macos ]; then
  ui_info "Emacs records from the system's input (System Settings > Sound > Input); macOS asks for the microphone the first time"
  if [ -n "$have_ffmpeg" ] && [ -z "${DRY_RUN:-}" ]; then
    inputs=$(ffmpeg -hide_banner -f avfoundation -list_devices true -i "" 2>&1 |
               sed -n '/audio devices:/,$p' | sed -nE 's/.*\] \[[0-9]+\] (.*)$/\1/p' | sed -E 's/ +\[uid:[^]]*\]$//' || true)
    while IFS= read -r input; do
      [ -n "$input" ] && ui_info "an input: $input"
    done <<<"$inputs"
  fi
fi
