#!/usr/bin/env bash
# MoNexus macOS .app + DMG packaging (stage 1: unsigned, ad-hoc signed, arm64).
#
# Runs after scripts/package.sh and reuses its native release build. The
# staged bundle contains the desktop entry plus a copy of monexus-host, so a
# Finder double-click can bring up its own host (apps/desktop/macos_<renderer>/main.mbt).
# No Developer ID identity and no notarization: the bundle is only ad-hoc
# signed, which is enough for local use after Gatekeeper's right-click Open.
#
# The renderer is selectable: skia (MoUI Skia renderer, apps/desktop/macos_skia)
# or sun (MoUI-Sun renderer, apps/desktop/macos_sun; Metal on macOS with a CPU
# raster fallback). The DMG is named after the renderer so the two builds
# never collide: MoNexus-<version>-macos-arm64-<renderer>.dmg.
#
# Usage:
#   scripts/package_macos_app.sh              # skia build release, package
#   scripts/package_macos_app.sh --renderer sun
#   scripts/package_macos_app.sh --skip-build # reuse existing release binaries
#   scripts/package_macos_app.sh --out DIR    # output root (default: dist/)
#   scripts/package_macos_app.sh --no-dmg     # only .app + .app.zip
#
# Environment:
#   MOUI_BIN   path to the moui CLI (default: `moui` from PATH)
set -u -o pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="$ROOT/dist"
SKIP_BUILD=0
RENDERER=skia
MAKE_DMG=1
while [[ "$#" -gt 0 ]]; do
  case "$1" in
    --skip-build) SKIP_BUILD=1 ;;
    --no-dmg) MAKE_DMG=0 ;;
    --renderer) shift; RENDERER="${1:-}" ;;
    --renderer=*) RENDERER="${1#--renderer=}" ;;
    --out) shift; OUT="${1:-$ROOT/dist}" ;;
    --out=*) OUT="${1#--out=}" ;;
    -h|--help)
      sed -n '2,36p' "$0" | sed 's/^# \{0,1\}//'
      exit 0
      ;;
    *) echo "package_macos_app.sh: unknown argument: $1" >&2; exit 2 ;;
  esac
  shift
done

case "$RENDERER" in
  skia|sun) ;;
  *)
    echo "package_macos_app.sh: --renderer must be skia or sun (got: $RENDERER)" >&2
    exit 2
    ;;
esac
DESKTOP_DIR="macos_$RENDERER"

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
  echo "  moon install 'wzzc-dev/moui_cli/cmd/moui@0.11.4' --bin <dir>" >&2
  exit 1
fi
MOUI_VERSION="$("$MOUI" --version 2>/dev/null | head -n 1)"
echo "[0/4] moui: ${MOUI_VERSION:-unknown} ($MOUI)"

echo "[1/5] native release build (platform-scoped, renderer=$RENDERER)"
if [[ "$SKIP_BUILD" == "0" ]]; then
  packages="$(bash "$ROOT/scripts/native_packages.sh")" || exit 1
  (cd "$ROOT" && moon build --target native --release $packages) || exit 1
else
  echo "reusing existing release build"
fi

HOST_EXE="$ROOT/_build/native/release/build/monexus/host/host.exe"
DESKTOP_EXE="$ROOT/_build/native/release/build/monexus/desktop/$DESKTOP_DIR/$DESKTOP_DIR.exe"
if [[ ! -x "$HOST_EXE" || ! -x "$DESKTOP_EXE" ]]; then
  echo "package_macos_app.sh: release products not found at fixed paths:" >&2
  echo "  $HOST_EXE" >&2
  echo "  $DESKTOP_EXE" >&2
  echo "run: moon build --target native --release \$(bash scripts/native_packages.sh)" >&2
  exit 1
fi

DESKTOP_BIN="$DESKTOP_DIR"
APP_OUT="$OUT/app"
APP="$APP_OUT/MoNexus.app"
ZIP="$OUT/monexus-$VERSION-macos-$ARCH.app.zip"
DMG="$OUT/MoNexus-$VERSION-macos-$ARCH-$RENDERER.dmg"

echo "[2/5] moui package macos --renderer $RENDERER"
rm -rf "$APP"
mkdir -p "$APP_OUT"
"$MOUI" package macos apps/desktop \
  --no-build \
  --renderer "$RENDERER" \
  --name MoNexus \
  --version "$VERSION" \
  --bundle-id dev.wzzc.monexus \
  --output "$APP_OUT" || exit 1

if [[ ! -d "$APP" ]]; then
  echo "package_macos_app.sh: expected $APP was not produced" >&2
  exit 1
fi
for file in "Contents/MacOS/$DESKTOP_BIN" "Contents/Info.plist"; do
  if [[ ! -f "$APP/$file" ]]; then
    echo "package_macos_app.sh: $APP/$file is missing" >&2
    exit 1
  fi
done
if [[ ! -x "$APP/Contents/MacOS/$DESKTOP_BIN" ]]; then
  echo "package_macos_app.sh: $APP/Contents/MacOS/$DESKTOP_BIN is not executable" >&2
  exit 1
fi

# The .app owns its host so Finder launches do not depend on PATH or the
# tarball install layout.
install -m 0755 "$HOST_EXE" "$APP/Contents/MacOS/monexus-host"

echo "[3/5] ad-hoc sign and verify"
# Sign the host explicitly first, then the whole bundle deeply. Both nested
# Mach-O entries must be covered for `codesign --verify --strict`.
codesign --force --sign - "$APP/Contents/MacOS/monexus-host" || exit 1
codesign --force --deep --sign - "$APP" || exit 1
plutil -lint "$APP/Contents/Info.plist" || exit 1
codesign --verify --deep --strict --verbose=2 "$APP" || exit 1
for bin in "$DESKTOP_BIN" monexus-host; do
  codesign --verify --strict --verbose=2 "$APP/Contents/MacOS/$bin" || exit 1
  signature="$(codesign -d --verbose=2 "$APP/Contents/MacOS/$bin" 2>&1 \
    | sed -n 's/^Signature=//p' | head -n 1)"
  if [[ "$signature" != "adhoc" ]]; then
    echo "package_macos_app.sh: $bin is not ad-hoc signed (Signature=${signature:-unknown})" >&2
    exit 1
  fi
done

echo "[4/5] zip $ZIP"
mkdir -p "$OUT"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP" || exit 1
if [[ ! -s "$ZIP" ]]; then
  echo "package_macos_app.sh: $ZIP is missing or empty" >&2
  exit 1
fi

if [[ "$MAKE_DMG" == "1" ]]; then
  echo "[5/5] dmg $DMG"
  STAGE="$(mktemp -d "$OUT/.dmg-stage.XXXXXX")"
  trap 'rm -rf "$STAGE"' EXIT
  cp -R "$APP" "$STAGE/"
  # Link /Applications into the image so a double-click mount drags the app
  # in place; plain Finder copy otherwise.
  ln -s /Applications "$STAGE/Applications" || exit 1
  rm -f "$DMG"
  hdiutil create \
    -volname "MoNexus $VERSION ($RENDERER)" \
    -srcfolder "$STAGE" \
    -format UDZO \
    -imagekey zlib-level=9 \
    -o "$DMG" || exit 1
  hdiutil verify "$DMG" || exit 1
  # Re-verify the bundle as it actually sits inside the mounted image, not
  # just in dist/app: this catches a DMG that packaged the wrong tree.
  MOUNT_POINT="$(mktemp -d "$OUT/.dmg-mount.XXXXXX")"
  trap 'rm -rf "$STAGE" "$MOUNT_POINT"' EXIT
  hdiutil attach "$DMG" -nobrowse -readonly -mountpoint "$MOUNT_POINT" || exit 1
  MOUNTED_APP="$MOUNT_POINT/MoNexus.app"
  plutil -lint "$MOUNTED_APP/Contents/Info.plist" || { hdiutil detach "$MOUNT_POINT"; exit 1; }
  codesign --verify --deep --strict --verbose=2 "$MOUNTED_APP" || { hdiutil detach "$MOUNT_POINT"; exit 1; }
  [[ -x "$MOUNTED_APP/Contents/MacOS/$DESKTOP_BIN" ]] || { hdiutil detach "$MOUNT_POINT"; exit 1; }
  [[ -x "$MOUNTED_APP/Contents/MacOS/monexus-host" ]] || { hdiutil detach "$MOUNT_POINT"; exit 1; }
  hdiutil detach "$MOUNT_POINT" || exit 1
  if [[ ! -s "$DMG" ]]; then
    echo "package_macos_app.sh: $DMG is missing or empty" >&2
    exit 1
  fi
else
  echo "[5/5] dmg skipped (--no-dmg)"
fi

echo "artifacts"
echo "  app: $APP"
echo "  zip: $ZIP"
if [[ "$MAKE_DMG" == "1" ]]; then
  echo "  dmg: $DMG"
  echo "  dmg size: $(du -h "$DMG" | cut -f1)"
fi
echo "  size: $(du -h "$ZIP" | cut -f1)"
echo "signing: ad-hoc (unsigned Developer ID; no notarization)"
