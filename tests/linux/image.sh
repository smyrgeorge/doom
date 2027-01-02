#!/usr/bin/env bash
# The tests' Docker image (tests/linux/Dockerfile: Debian, Emacs, the tools),
# built if it isn't there, and its name printed: the one way to have it, for
# tests/run.sh, tests/linux/run.sh and the agent libraries' checks.
#
#   image=$(tests/linux/image.sh)
#   tests/linux/image.sh --docker    only whether Docker is there: no image
#
# Its tag is a hash of what the Dockerfile copies (Dockerfile.dockerignore's
# list) and of the Dockerfile: the image is built when they change, in no run
# where they haven't, and checkouts that differ each have theirs. The first
# build takes about 15 minutes (it compiles Emacs), later ones what changed.
# The build's output and what's said go to stderr. XWIDGETS=no: an Emacs
# without xwidgets. The 3 newest images are kept, older ones removed as one is
# built.
#
# Exits 3 if there's no Docker here, printing why instead (not installed, not
# running: it has 10 s to answer); 1 if the build failed.
set -uo pipefail

HERE=$(cd "$(dirname "$0")" && pwd)
ROOT=$(cd "$HERE/../.." && pwd)
# shellcheck source=scripts/ui.sh
. "$ROOT/scripts/ui.sh"
NAME=doom-config-tests
xwidgets=${XWIDGETS:-yes}

if ! command -v docker >/dev/null 2>&1; then
  echo "Docker isn't installed"
  exit 3
fi
# Docker Desktop starting, or stuck, answers nothing: not waited for longer.
docker version --format '{{.Server.Version}}' </dev/null >/dev/null 2>&1 &
pid=$!
began=$SECONDS
while kill -0 "$pid" 2>/dev/null && [ $((SECONDS - began)) -le 10 ]; do
  sleep 0.1
done
kill "$pid" 2>/dev/null
if ! wait "$pid" 2>/dev/null; then
  echo "Docker isn't running"
  exit 3
fi
[ "${1:-}" != --docker ] || exit 0

sha256() { if command -v sha256sum >/dev/null 2>&1; then sha256sum; else shasum -a 256; fi; }
hash=$(
  { echo "xwidgets $xwidgets"
    { printf '%s\n' tests/linux/Dockerfile tests/linux/Dockerfile.dockerignore
      sed -n 's/^!//p' "$HERE/Dockerfile.dockerignore"
    } | while read -r file; do
      echo "== $file"
      cat "$ROOT/$file"
    done
  } | sha256 | cut -c1-12
)
image=$NAME:$hash
if ! docker image inspect "$image" >/dev/null 2>&1; then
  ui_step "Building the tests' Docker image, $image (about 15 minutes the first time, then only what changed)" >&2
  # In the background, and waited for: a signal ends the build at once.
  docker build --build-arg "XWIDGETS=$xwidgets" -t "$image" -f "$HERE/Dockerfile" "$ROOT" </dev/null >&2 &
  pid=$!
  trap 'kill "$pid" 2>/dev/null; exit 130' INT TERM HUP
  if ! wait "$pid"; then
    ui_error "image.sh: the tests' Docker image didn't build"
    exit 1
  fi
  # The newest first. One a container runs isn't removed (no --force).
  docker image ls --format '{{.Tag}}' "$NAME" | grep -xE '[0-9a-f]{12}' | tail -n +4 |
    while read -r old; do docker image rm "$NAME:$old" >/dev/null 2>&1; done
fi
echo "$image"
