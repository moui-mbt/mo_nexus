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

cd "$TMP"
moon check README.mbt.md
moon test README.mbt.md
