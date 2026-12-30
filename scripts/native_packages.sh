#!/usr/bin/env bash
# Print the native package directories that belong to the current host OS.
#
# A root-wide native build also compiles the other platform's desktop entry:
# on Linux that reaches AppKit/Foundation stubs and fails, and on macOS it
# reaches Linux-only dependencies. Keep the platform entry selection here so
# CI, packaging, and smoke scripts all use the same package list.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

# The macOS entries are macos_skia (Skia renderer) and macos_sun (Sun
# renderer); both are excluded on Linux and both are included on macOS so
# the release build produces both entrypoint binaries.
case "$(uname -s)" in
  Linux)
    DESKTOP_DIR=linux_skia
    OTHER_DESKTOP_DIRS="macos_skia macos_sun"
    ;;
  Darwin)
    DESKTOP_DIR=macos_skia
    OTHER_DESKTOP_DIRS="linux_skia"
    ;;
  *)
    echo "native_packages.sh: unsupported OS: $(uname -s)" >&2
    echo "supported native hosts are Linux and Darwin" >&2
    exit 1
    ;;
esac

if [[ ! -f "apps/desktop/$DESKTOP_DIR/moon.pkg" ]]; then
  echo "native_packages.sh: missing desktop package apps/desktop/$DESKTOP_DIR" >&2
  exit 1
fi

# grep -Ev with an alternation of the excluded entrypoint dirs.
excluded="$(printf '%s' "$OTHER_DESKTOP_DIRS" | tr ' ' '|')"

find apps packages services spikes \
  \( -type d \( -name _build -o -name .repos -o -name node_modules -o -name target \) -prune \) -o \
  \( -type f -name moon.pkg -print \) |
  sed 's#/moon.pkg$##' |
  grep -Ev "^apps/desktop/($excluded)(/|$)" |
  LC_ALL=C sort
