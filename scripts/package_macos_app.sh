#!/usr/bin/env bash
# MoNexus macOS .app packaging (stage 1: unsigned, ad-hoc signed, arm64).
#
# Runs after scripts/package.sh and reuses its native release build. The
# staged bundle contains the desktop entry plus a copy of monexus-host, so a
# Finder double-click can bring up its own host (apps/desktop/macos_skia/main.mbt).
# No Developer ID identity and no notarization: the bundle is only ad-hoc
# signed, which is enough for local use after Gatekeeper's right-click Open.
#
# Usage:
#   scripts/package_macos_app.sh              # build release if needed, package
#   scripts/package_macos_app.sh --skip-build # reuse existing release binaries
#   scripts/package_macos_app.sh --out DIR    # output root (default: dist/)
#
# Environment:
#   MOUI_BIN   path to the moui CLI (default: `moui` from PATH)
set -u -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/dist"
SKIP_BUILD=0
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --skip-build) SKIP_BUILD=1 ;;
    --out) shift; OUT="${1:-$ROOT/dist}" ;;
    --out=*) OUT="${1#--out=}" ;;
    -h|--help)
      sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "package_macos_app.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

VERSION="$(head -n 1 "$ROOT/VERSION" | tr -d '[:space:]')"
CONTRACT_VERSION="$(sed -n 's/.*PRODUCT_VERSION : String = "\([^"]*\)".*/\1/p' \
  "$ROOT/packages/contracts/version.mbt" | head -n 1)"
if [[ -z "$VERSION" ]]; then
  echo "package_macos_app.sh: VERSION file is missing or empty" >&2
  exit 1
fi
if [[ "$VERSION" != "$CONTRACT_VERSION" ]]; then
  echo "package_macos_app.sh: VERSION ($VERSION) and contracts PRODUCT_VERSION ($CONTRACT_VERSION) disagree" >&2
  exit 1
fi

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "package_macos_app.sh: macOS .app packaging requires Darwin (found $(uname -s))" >&2
  exit 1
fi
case "$(uname -m)" in
  arm64|aarch64) ARCH=arm64 ;;
  *)
    echo "package_macos_app.sh: stage 1 ships arm64 only (found $(uname -m))" >&2
    echo "  no Intel or universal build is produced in this stage." >&2
    exit 1
    ;;
esac

MOUI="${MOUI_BIN:-$(command -v moui 2>/dev/null || true)}"
if [[ -z "$MOUI" || ! -x "$MOUI" ]]; then
  echo "package_macos_app.sh: moui CLI not found (set MOUI_BIN or install it)" >&2
  echo "  moon install 'wzzc-dev/moui_cli/cmd/moui@0.11.1' --bin <dir>" >&2
  exit 1
fi
MOUI_VERSION="$("$MOUI" --version 2>/dev/null | head -n 1)"
echo "[0/5] moui: ${MOUI_VERSION:-unknown} ($MOUI)"

echo "[1/5] native release build (platform-scoped)"
if [[ "$SKIP_BUILD" == "0" ]]; then
  packages="$(bash "$ROOT/scripts/native_packages.sh")" || exit 1
  (cd "$ROOT" && moon build --target native --release $packages) || exit 1
else
  echo "reusing existing release build"
fi

HOST_EXE="$ROOT/_build/native/release/build/monexus/host/host.exe"
DESKTOP_EXE="$ROOT/_build/native/release/build/monexus/desktop/macos_skia/macos_skia.exe"
if [[ ! -x "$HOST_EXE" || ! -x "$DESKTOP_EXE" ]]; then
  echo "package_macos_app.sh: release products not found at fixed paths:" >&2
  echo "  $HOST_EXE" >&2
  echo "  $DESKTOP_EXE" >&2
  echo "run: moon build --target native --release \$(bash scripts/native_packages.sh)" >&2
  exit 1
fi

APP_OUT="$OUT/app"
APP="$APP_OUT/MoNexus.app"
ZIP="$OUT/monexus-$VERSION-macos-$ARCH.app.zip"

# Temporary compatibility shim, stage 1 only.
#
# moui 0.11.1 resolves a desktop artifact by workspace-relative package path
# (build/desktop_target.mbt: desktop_artifact_path):
#   _build/native/release/build/apps/desktop/macos_skia/macos_skia.exe
# but the MoonBit build output uses the module path:
#   _build/native/release/build/monexus/desktop/macos_skia/macos_skia.exe
# `moui package --no-build` therefore looks for a file that does not exist.
# TODO: delete this shim as soon as the MoUI fix lands (the CLI should resolve
# build outputs by module name). The packaging command below already targets
# the fixed CLI, so this block simply becomes a no-op once the predicted path
# is real. Only create the link when the predicted path is missing.
PREDICTED="$ROOT/_build/native/release/build/apps/desktop/macos_skia/macos_skia.exe"
LINK_CREATED=0
MADE_DIRS=()
cleanup_shim() {
  if [[ "$LINK_CREATED" == "1" ]]; then
    rm -f "$PREDICTED"
  fi
  # Remove only directories this run created, and only while empty.
  local i
  for (( i=${#MADE_DIRS[@]}-1; i>=0; i-- )); do
    rmdir "${MADE_DIRS[$i]}" 2>/dev/null || true
  done
}
trap cleanup_shim EXIT
if [[ ! -e "$PREDICTED" ]]; then
  dir="$ROOT/_build/native/release/build/apps"
  for part in desktop macos_skia; do
    dir="$dir/$part"
    if [[ ! -d "$dir" ]]; then
      mkdir -p "$dir"
      MADE_DIRS+=("$dir")
    fi
  done
  # A broken symlink from an interrupted run is not a real artifact; -e is
  # false for it, so removing it here only clears the shim itself.
  rm -f "$PREDICTED"
  ln -s "$DESKTOP_EXE" "$PREDICTED"
  LINK_CREATED=1
  echo "[2/5] temporary moui artifact shim: $PREDICTED -> $DESKTOP_EXE"
else
  # A shim left by an interrupted earlier run still resolves, so -e is true.
  # Take ownership of it so this run's cleanup removes it too.
  if [[ -L "$PREDICTED" && "$(readlink "$PREDICTED")" == "$DESKTOP_EXE" ]]; then
    LINK_CREATED=1
  fi
  echo "[2/5] moui predicted artifact path already exists; no shim"
fi

echo "[3/5] moui package macos"
rm -rf "$APP"
mkdir -p "$APP_OUT"
"$MOUI" package macos apps/desktop \
  --no-build \
  --name MoNexus \
  --version "$VERSION" \
  --bundle-id dev.wzzc.monexus \
  --output "$APP_OUT" || exit 1

if [[ ! -d "$APP" ]]; then
  echo "package_macos_app.sh: expected $APP was not produced" >&2
  exit 1
fi
for file in "Contents/MacOS/macos_skia" "Contents/Info.plist"; do
  if [[ ! -f "$APP/$file" ]]; then
    echo "package_macos_app.sh: $APP/$file is missing" >&2
    exit 1
  fi
done
if [[ ! -x "$APP/Contents/MacOS/macos_skia" ]]; then
  echo "package_macos_app.sh: $APP/Contents/MacOS/macos_skia is not executable" >&2
  exit 1
fi

# The .app owns its host so Finder launches do not depend on PATH or the
# tarball install layout.
install -m 0755 "$HOST_EXE" "$APP/Contents/MacOS/monexus-host"

echo "[4/5] ad-hoc sign and verify"
# Sign the host explicitly first, then the whole bundle deeply. Both nested
# Mach-O entries must be covered for `codesign --verify --strict`.
codesign --force --sign - "$APP/Contents/MacOS/monexus-host" || exit 1
codesign --force --deep --sign - "$APP" || exit 1
plutil -lint "$APP/Contents/Info.plist" || exit 1
codesign --verify --deep --strict --verbose=2 "$APP" || exit 1
for bin in macos_skia monexus-host; do
  codesign --verify --strict --verbose=2 "$APP/Contents/MacOS/$bin" || exit 1
  signature="$(codesign -d --verbose=2 "$APP/Contents/MacOS/$bin" 2>&1 \
    | sed -n 's/^Signature=//p' | head -n 1)"
  if [[ "$signature" != "adhoc" ]]; then
    echo "package_macos_app.sh: $bin is not ad-hoc signed (Signature=${signature:-unknown})" >&2
    exit 1
  fi
done

echo "[5/5] zip $ZIP"
mkdir -p "$OUT"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP" || exit 1
if [[ ! -s "$ZIP" ]]; then
  echo "package_macos_app.sh: $ZIP is missing or empty" >&2
  exit 1
fi

echo "artifacts"
echo "  app: $APP"
echo "  zip: $ZIP"
echo "  size: $(du -h "$ZIP" | cut -f1)"
echo "signing: ad-hoc (unsigned Developer ID; no notarization)"
