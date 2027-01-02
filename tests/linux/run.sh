#!/usr/bin/env bash
# Runs this config's tests on Linux, in Docker (docs/tests.md): Debian with
# Emacs 31.1 built from source, the config and Doom's folder mounted
# read-only (Doom's packages as `doom sync' built them; native modules, e.g.
# ghostel's, are the host's, so tests needing them skip).
#
#   tests/linux/run.sh unit [names...]   unit tests (emacs --batch)
#   tests/linux/run.sh all [names...]    the same, and the end-to-end tests once
#                                        enabled
#   tests/linux/run.sh shell             a shell in the container
#
# The end-to-end tests (a GUI Emacs under Xvfb) are disabled, as in
# tests/run.sh: `all' runs the unit tests and says so, `e2e' runs nothing and
# exits 2. By hand: E2E_TESTS=1 tests/linux/run.sh e2e [names...].
#
# On a Mac, tests/run.sh runs its unit tests with this: its folder for the run
# (TESTS_RUN) mounted, the image and the container named by it (IMAGE,
# CONTAINER). On Linux too, asked to (TESTS_ON=docker).
#
# XWIDGETS=no: an Emacs without xwidgets (most distributions'): its own
# image. The image (tests/linux/Dockerfile: Emacs by scripts/emacs.sh, the
# tools by scripts/tools.sh) is built when it's missing or what it's made
# from changed (tests/linux/image.sh): the first time Emacs compiles (~15
# minutes). JOBS, NICE, E2E_TIMEOUT and E2E_WINDOW are passed on.
# DOOM_EMACS (default ~/.config/emacs) is Doom's folder. The container's temp
# folder, where the tests' folders go, is in memory (a tmpfs of RAM_DISK MB at
# most, taken as it's written; default 4096), as on macOS (tests/run.sh): bd
# (Dolt) waits for each write to reach the disk. RAM_DISK=0: on the disk.
set -euo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
DOOM_EMACS=${DOOM_EMACS:-$HOME/.config/emacs}
KIND=${1:-unit}
[ $# -gt 0 ] && shift

# Before the image, which may take minutes to build.
if [ "${E2E_TESTS:-}" != 1 ]; then
  case "$KIND" in
    e2e)
      ui_error "linux/run.sh: the end-to-end tests are disabled, none run. By hand: E2E_TESTS=1 tests/linux/run.sh e2e${*:+ $*}"
      exit 2 ;;
    all)
      ui_info "The end-to-end tests are disabled: the unit tests only (E2E_TESTS=1 runs both)"
      KIND=unit ;;
  esac
fi

# IMAGE: that one. SKIP_BUILD=1: the one CI built, by its plain name.
if [ -n "${IMAGE:-}" ]; then
  image=$IMAGE
elif [ -n "${SKIP_BUILD:-}" ]; then
  image=doom-config-tests
  [ "${XWIDGETS:-yes}" = no ] && image=doom-config-tests:no-xwidgets
else
  if ! image=$("$HERE/image.sh"); then
    [ -n "$image" ] && ui_error "$0: $image"
    exit 1
  fi
fi

# Doom's straight folder links into its repos by their absolute path: Doom's
# folder is mounted there too. The container runs as root; mounted on Linux
# (CI), the config's folder is its owner's, and git refuses a repository
# another user owns ("dubious ownership"): any is safe here (set in git's
# command scope, which the tests' own GIT_CONFIG_GLOBAL doesn't replace).
args=(--rm --init
      -v "$ROOT:/root/.config/doom:ro"
      -v "$DOOM_EMACS:/root/.config/emacs:ro"
      -v "$DOOM_EMACS:$DOOM_EMACS:ro"
      -e GIT_CONFIG_COUNT=1 -e GIT_CONFIG_KEY_0=safe.directory -e GIT_CONFIG_VALUE_0='*'
      -e TMPDIR=/tmp -e "E2E_TIMEOUT=${E2E_TIMEOUT:-180}" -e "E2E_WINDOW=${E2E_WINDOW:-}")
ram_disk=${RAM_DISK:-4096}
if [ "$ram_disk" -gt 0 ] 2>/dev/null; then
  args+=(--tmpfs "/tmp:rw,exec,mode=1777,size=${ram_disk}m")
fi
# The agent libraries' working copies, where Doom's packages link to them.
[ -d "$HOME/dev" ] && args+=(-v "$HOME/dev:$HOME/dev:ro")
# In a worktree, .git is a file naming a folder of the main checkout's: git
# finds it at its own path.
if git_dir=$(git -C "$ROOT" rev-parse --path-format=absolute --git-common-dir 2>/dev/null) &&
    [ "$git_dir" != "$ROOT/.git" ]; then
  args+=(-v "$git_dir:$git_dir:ro")
fi
# On a Mac, root is refused what a file's mode refuses, as its user is there
# (tests of unreadable folders). Not on Linux: the mounted folders are another
# user's there, TEST_LOGS written to.
if [ "$(uname -s)" = Darwin ]; then
  args+=(--cap-drop DAC_OVERRIDE --cap-drop DAC_READ_SEARCH)
fi
for name in JOBS NICE NO_COLOR; do
  [ -n "${!name:-}" ] && args+=(-e "$name=${!name}")
done
[ -n "${CONTAINER:-}" ] && args+=(--name "$CONTAINER")
[ -n "${TESTS_RUN:-}" ] && args+=(-v "$TESTS_RUN:$TESTS_RUN" -e "TESTS_RUN=$TESTS_RUN" -e "TESTS_HOST=$(uname -s)")
[ -t 1 ] && args+=(-t)
# TEST_LOGS (tests/run.sh: the failed files' logs copied there): the host's
# folder, mounted at its own path.
if [ -n "${TEST_LOGS:-}" ]; then
  mkdir -p "$TEST_LOGS"
  logs=$(cd "$TEST_LOGS" && pwd)
  args+=(-v "$logs:$logs" -e "TEST_LOGS=$logs")
fi

case "$KIND" in
  unit)
    exec docker run "${args[@]}" "$image" tests/run.sh unit "$@" ;;
  e2e|all)
    # One X server for the run; a session D-Bus for WebKitGTK. Its end-to-end
    # files one at a time (unless E2E_JOBS says): several at once on that one
    # X server, on CI's 4 CPUs, one Emacs couldn't open the display, another's
    # waits ran out (the unit files stay parallel).
    exec docker run "${args[@]}" --shm-size=1g -e E2E_TESTS=1 -e EMACS_GUI=emacs -e "E2E_JOBS=${E2E_JOBS:-1}" "$image" \
      dbus-run-session -- xvfb-run -a -s '-screen 0 1920x1200x24' tests/run.sh "$KIND" "$@" ;;
  shell)
    exec docker run "${args[@]}" -i "$image" bash ;;
  *)
    ui_error "usage: $0 unit|e2e|all|shell [names...]"
    exit 2 ;;
esac
