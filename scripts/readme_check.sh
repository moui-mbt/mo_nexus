#!/usr/bin/env bash
# Check README.mbt.md as a standalone MoonBit literate Markdown file.
#
# The repository root has moon.work but no root moon.mod. Running MoonBit on
# README.mbt.md there can be a silent no-op, so copy it outside the workspace
# and check the file in an isolated temporary directory.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
README="$ROOT/README.mbt.md"

if [[ ! -f "$README" ]]; then
  echo "readme_check.sh: missing $README" >&2
  exit 1
fi

TMP="$(mktemp -d /tmp/monexus-readme-check.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
cp "$README" "$TMP/README.mbt.md"
# Pin a module root in the temp dir. Without it, `moon` walks up from the
# temp dir and can discover a stray moon.mod/moon.pkg in an ancestor
# (e.g. /tmp) and fail before ever reading the README.
printf 'name = "monexus-readme-check"\nversion = "0.1.0"\n' >"$TMP/moon.mod"
# A package root is also needed for `moon test`; the README is the only
# source file, so the package stays empty apart from it.
printf '' >"$TMP/moon.pkg"

cd "$TMP"
moon check README.mbt.md
moon test README.mbt.md
