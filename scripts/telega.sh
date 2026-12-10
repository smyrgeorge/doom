#!/usr/bin/env bash
# Telegram's server for telega.el (config/telegram.el): TDLib prebuilt, never
# compiled here, and telega-server (telega's small C program) built against
# it, in seconds. scripts/tools.sh runs it; run it alone after moving telega's
# pin (packages.el) or TDLib's below.
#
#   scripts/telega.sh           install, or update: nothing done when what's
#                               there is these versions
#   scripts/telega.sh --check   only check (exit 1: not there, older, or its
#                               library not the one expected)
#
# TDLIB: prebuilt-tdlib (npm, by tdl's author: github.com/eilvelia/tdl),
# libtdjson built for macOS (arm64, x64) and Linux (glibc: x64, arm64), a
# release per TDLib version. Not Homebrew's: its bottle is 1.8.0 (telega's pin
# needs 1.8.66 or later), its --HEAD compiles TDLib (half an hour, gigabytes
# of memory). Pinned below: telega-server runs it with your Telegram session.
# prebuilt-tdlib has no headers: telega-server includes two
# (td/telegram/td_json_client.h, td_log.h), fetched from TDLib's repository at
# the commit it was built from (its package.json says), and
# td/telegram/tdjson_export.h, which TDLib's build generates: written here.
#
# TELEGA-SERVER: telega's server/ (Doom's build of the package when it's at
# the pin, else downloaded at the pin), built by its Makefile against that
# TDLib (LIBS_PREFIX, its rpath), in a temp folder (Doom's copy of telega left
# as it is), installed into telega-directory, where telega looks first.
#
# WHERE: TELEGA_DIR (default: Doom's data folder's telega/, config/telegram.el's
# telega-directory): tdlib/ (lib/, include/), telega-server, and VERSION
# (what was built: TDLib's version and commit, telega's commit), read to skip.
# EMACSDIR, DOOMLOCALDIR as Doom's (default ~/.config/emacs, its .local).
# OS=macos|apt|dnf, ARCH (default: uname -m): which build (scripts/os.sh).
# DRY_RUN=1 shows the commands instead of running them.
set -euo pipefail
# shellcheck source=scripts/os.sh
. "$(dirname "$0")/os.sh"

# THE PIN, moved with telega's (packages.el), on purpose, all of it at once:
# - TELEGA_TDLIB: TDLib's version (the one telega's manual names);
# - PREBUILT_TDLIB: prebuilt-tdlib's exact release of it, `npm view
#   prebuilt-tdlib@td-X.Y.Z version` (never the td-X.Y.Z tag itself: its
#   publisher can move a tag, not a published version);
# - TDJSON_SHA256: each build's libtdjson's sha256, what's installed checked
#   against it, anything else refused. A release's, its scripts never run:
#     for p in darwin-arm64 darwin-x64 linux-x64-glibc linux-arm64-glibc; do
#       npm pack --ignore-scripts --silent "@prebuilt-tdlib/$p@$PREBUILT_TDLIB" &&
#         tar -xzf "prebuilt-tdlib-$p-$PREBUILT_TDLIB.tgz" &&
#         echo "$p $(shasum -a 256 package/libtdjson.* | cut -d' ' -f1)"
#       rm -rf package
#     done   # in an empty temp folder
TELEGA_TDLIB=1.8.70
PREBUILT_TDLIB=0.1008070.0
TDJSON_SHA256="
darwin-arm64      a8692c7eac7c15325fea8eb4adf140131687f5565a7f73002b617e59e70aa968
darwin-x64        3c7dc19d7fd7d64a4d82146b0b825b4a83656d772e911f8c8b9c7d8173730b07
linux-x64-glibc   227bc538d0adf5a2627c9a2e88e192bfa802c93b91165275b68a9be5e79a39a2
linux-arm64-glibc c7845c624c13e2bacd377b2e59f188b31b346b74724cb7fb75c918aee54ffb85
"

ROOT=$(cd "$(dirname "$0")/.." && pwd)
EMACSDIR=${EMACSDIR:-$HOME/.config/emacs}
DOOMLOCALDIR=${DOOMLOCALDIR:-$EMACSDIR/.local}
TELEGA_DIR=${TELEGA_DIR:-${DOOMLOCALDIR%/}/etc/telega}
TELEGA_DIR=${TELEGA_DIR%/}
PREFIX=$TELEGA_DIR/tdlib

CHECK_ONLY=
case "${1:-}" in
  --check) CHECK_ONLY=1 ;;
  "") ;;
  *) ui_error "usage: $0 [--check]"; exit 2 ;;
esac

# telega's pin, packages.el's.
PIN=$(sed -nE 's/^\(package! telega :pin "([0-9a-f]{40})"\).*/\1/p' "$ROOT/packages.el")
if [ -z "$PIN" ]; then
  ui_error "telega.sh: no (package! telega :pin \"...\") in packages.el"
  exit 2
fi

# prebuilt-tdlib's build for this system, and its library's name.
case "$OS:${ARCH:-$(uname -m)}" in
  macos:arm64|macos:aarch64) PLATFORM=darwin-arm64 LIB=libtdjson.dylib ;;
  macos:x86_64) PLATFORM=darwin-x64 LIB=libtdjson.dylib ;;
  apt:x86_64|dnf:x86_64|linux:x86_64) PLATFORM=linux-x64-glibc LIB=libtdjson.so ;;
  apt:aarch64|dnf:aarch64|linux:aarch64|apt:arm64|dnf:arm64|linux:arm64)
    PLATFORM=linux-arm64-glibc LIB=libtdjson.so ;;
  *)
    ui_error "telega.sh: prebuilt-tdlib has no build for $OS on ${ARCH:-$(uname -m)}: telega-use-docker (docs/telegram.md)"
    exit 1 ;;
esac
SHA256=$(awk -v build="$PLATFORM" '$1 == build { print $2 }' <<<"$TDJSON_SHA256")
if [ -z "$SHA256" ]; then
  ui_error "telega.sh: no sha256 for $PLATFORM's libtdjson in TDJSON_SHA256"
  exit 2
fi

# sha256 FILE: its sha256, or nothing (no such file).
if command -v sha256sum >/dev/null 2>&1; then SHA256SUM=(sha256sum)
elif command -v shasum >/dev/null 2>&1; then SHA256SUM=(shasum -a 256)
else
  ui_error "telega.sh: no sha256sum nor shasum, to check TDLib's library"
  exit 1
fi
sha256() {
  [ -f "$1" ] || return 0
  "${SHA256SUM[@]}" "$1" | awk '{ print $1 }'
}

# What's there: VERSION's first word on its line "tdlib VERSION COMMIT" and
# "telega COMMIT"; up to date when both are these, the files are there, and
# the library is the one expected (its sha256).
built() {  # built KEY: its value in VERSION (tdlib: the version), or nothing
  [ -f "$TELEGA_DIR/VERSION" ] || return 0
  awk -v key="$1" '$1 == key { print $2 }' "$TELEGA_DIR/VERSION"
}
at_these_versions() {
  [ -x "$TELEGA_DIR/telega-server" ] && [ -f "$PREFIX/lib/$LIB" ] &&
    [ "$(built tdlib)" = "$TELEGA_TDLIB" ] && [ "$(built telega)" = "$PIN" ]
}
up_to_date() {
  at_these_versions && [ "$(sha256 "$PREFIX/lib/$LIB")" = "$SHA256" ]
}

WHAT="Telegram's server: TDLib $TELEGA_TDLIB prebuilt, telega-server (config/telegram.el)"

if [ -n "$CHECK_ONLY" ]; then
  printf -v padded '%-30s' telega-server
  if up_to_date; then
    ui_ok "$padded $(ui_dim "$WHAT")"
  elif at_these_versions; then
    # Built at these versions, its library changed since (or never the one
    # prebuilt-tdlib published).
    actual=$(sha256 "$PREFIX/lib/$LIB")
    ui_fail "$padded $WHAT: its $LIB (sha256 ${actual:0:12}) isn't prebuilt-tdlib $PREBUILT_TDLIB's (run scripts/telega.sh) $(ui_red "sha256 mismatch")"
    exit 1
  elif [ -x "$TELEGA_DIR/telega-server" ]; then
    built_telega=$(built telega)
    ui_fail "$padded $WHAT: built for TDLib $(built tdlib), telega ${built_telega:0:12} (run scripts/telega.sh) $(ui_red outdated)"
    exit 1
  else
    ui_fail "$padded $WHAT (run scripts/telega.sh) $(ui_red missing)"
    exit 1
  fi
  exit 0
fi

ui_step "Telegram's server $(ui_dim "(TDLib $TELEGA_TDLIB prebuilt, telega ${PIN:0:12})")"
if up_to_date; then
  ui_ok "$(printf '%-30s' telega-server) $(ui_dim "there, at these versions")"
  exit 0
fi

WORK=$(mktemp -d "${TMPDIR:-/tmp}/telega.XXXXXX")
trap 'rm -rf "$WORK"' EXIT

# TDLib: prebuilt-tdlib's release, its build for this system alone (npm
# installs only the optional package matching it, at the release's exact
# version), no package's install scripts run. Its library checked before
# anything's installed: another's refused, what was there left as it was.
if ! quiet npm install --prefix "$WORK/npm" --no-save --no-fund --no-audit --loglevel=error \
    --ignore-scripts "prebuilt-tdlib@$PREBUILT_TDLIB"; then
  ui_fail "prebuilt-tdlib $PREBUILT_TDLIB: npm install failed"
  exit 1
fi
modules=$WORK/npm/node_modules
ui_cmd "check $LIB's sha256: $SHA256"
COMMIT=COMMIT
if [ -z "${DRY_RUN:-}" ]; then
  if [ ! -f "$modules/@prebuilt-tdlib/$PLATFORM/$LIB" ]; then
    ui_fail "prebuilt-tdlib $PREBUILT_TDLIB: no $LIB for $PLATFORM"
    exit 1
  fi
  actual=$(sha256 "$modules/@prebuilt-tdlib/$PLATFORM/$LIB")
  if [ "$actual" != "$SHA256" ]; then
    ui_fail "prebuilt-tdlib $PREBUILT_TDLIB: its $LIB for $PLATFORM has sha256 $actual, not the one pinned ($SHA256): refused, nothing installed"
    exit 1
  fi
  # Its TDLib: "tdlib": {"commit": "...", "version": "..."}.
  package=$(tr -d '\n' <"$modules/prebuilt-tdlib/package.json")
  COMMIT=$(sed -nE 's/.*"commit"[[:space:]]*:[[:space:]]*"([0-9a-f]{40})".*/\1/p' <<<"$package")
  if [ -z "$COMMIT" ]; then
    ui_fail "prebuilt-tdlib $PREBUILT_TDLIB: its package.json names no TDLib commit"
    exit 1
  fi
  tdlib_version=$(sed -nE 's/.*"tdlib"[[:space:]]*:[[:space:]]*\{[^}]*"version"[[:space:]]*:[[:space:]]*"([^"]*)".*/\1/p' <<<"$package")
  if [ "$tdlib_version" != "$TELEGA_TDLIB" ]; then
    ui_fail "prebuilt-tdlib $PREBUILT_TDLIB: TDLib ${tdlib_version:-of no version}, not $TELEGA_TDLIB (the pin in scripts/telega.sh)"
    exit 1
  fi
fi
run mkdir -p "$PREFIX/lib" "$PREFIX/include/td/telegram"
run cp -f "$modules/@prebuilt-tdlib/$PLATFORM/$LIB" "$PREFIX/lib/$LIB"
for header in td_json_client.h td_log.h; do
  if ! quiet curl -fsSL -o "$PREFIX/include/td/telegram/$header" \
      "https://raw.githubusercontent.com/tdlib/td/$COMMIT/td/telegram/$header"; then
    ui_fail "TDLib's $header at ${COMMIT:0:12}: not downloaded"
    exit 1
  fi
done
ui_cmd "write $PREFIX/include/td/telegram/tdjson_export.h"
if [ -z "${DRY_RUN:-}" ]; then
  cat >"$PREFIX/include/td/telegram/tdjson_export.h" <<'EOF'
/* What TDLib's build generates (CMake's GenerateExportHeader): written by
   scripts/telega.sh, prebuilt-tdlib having no headers. */
#ifndef TDJSON_EXPORT_H
#define TDJSON_EXPORT_H
#define TDJSON_EXPORT __attribute__((visibility("default")))
#define TDJSON_DEPRECATED_EXPORT TDJSON_EXPORT __attribute__((deprecated))
#endif
EOF
fi
ui_ok "$(printf '%-30s' "TDLib $TELEGA_TDLIB") $(ui_dim "prebuilt-tdlib $PREBUILT_TDLIB ($PLATFORM, its sha256 checked), ${COMMIT:0:12}")"

# telega's server/: Doom's build of telega when its repository is at the pin,
# else downloaded at the pin (doom sync not run since the pin moved).
build=$(find "${DOOMLOCALDIR%/}/straight" -maxdepth 2 -type d -path '*/build-*/telega' 2>/dev/null | head -1 || true)
repo=${DOOMLOCALDIR%/}/straight/repos/telega.el
if [ -n "$build" ] && [ -d "$build/server" ] &&
    [ "$(git -C "$repo" rev-parse HEAD 2>/dev/null || true)" = "$PIN" ]; then
  run cp -RL "$build/server" "$WORK/server"
else
  if ! quiet curl -fsSL -o "$WORK/telega.tar.gz" "https://codeload.github.com/zevlg/telega.el/tar.gz/$PIN"; then
    ui_fail "telega ${PIN:0:12}: not downloaded"
    exit 1
  fi
  run tar -xzf "$WORK/telega.tar.gz" -C "$WORK"
  run mv "$WORK/telega.el-$PIN/server" "$WORK/server"
fi
if ! quiet make -C "$WORK/server" LIBS_PREFIX="$PREFIX" INSTALL_PREFIX="$TELEGA_DIR" install; then
  ui_fail "telega-server: its build failed (a C compiler: Xcode's command-line tools, build-essential, gcc)"
  exit 1
fi
ui_cmd "write $TELEGA_DIR/VERSION"
if [ -z "${DRY_RUN:-}" ]; then
  printf 'tdlib %s %s\ntelega %s\n' "$TELEGA_TDLIB" "$COMMIT" "$PIN" >"$TELEGA_DIR/VERSION"
  version=$("$TELEGA_DIR/telega-server" -h 2>&1 | sed -nE 's/^Version ([0-9.]+).*/\1/p' || true)
  if [ -z "$version" ]; then
    ui_fail "telega-server: built, but doesn't run"
    exit 1
  fi
fi
ui_ok "$(printf '%-30s' "telega-server ${version:-}") $(ui_dim "built against it, in $TELEGA_DIR")"
