#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building Sukun (release)..."
swift build -c release

BIN_DIR="$(swift build -c release --show-bin-path)"
BIN_PATH="$BIN_DIR/Sukun"
APP_DIR="$ROOT_DIR/build/Sukun.app"
CONTENTS_DIR="$APP_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
RESOURCES_DIR="$CONTENTS_DIR/Resources"

rm -rf "$APP_DIR" "$ROOT_DIR/build/StretchReminder.app"
mkdir -p "$MACOS_DIR" "$RESOURCES_DIR"

cp "$BIN_PATH" "$MACOS_DIR/Sukun"
cp "$ROOT_DIR/Info.plist" "$CONTENTS_DIR/Info.plist"
if [[ -f "$ROOT_DIR/Resources/AppIcon.icns" ]]; then
    cp "$ROOT_DIR/Resources/AppIcon.icns" "$RESOURCES_DIR/AppIcon.icns"
fi

# Copy SwiftPM resource bundles (localization JSON catalogs) into Contents/Resources
# so Bundle.module resolves reliably in standalone .app launches.
shopt -s nullglob
for bundle in "$BIN_DIR"/*.bundle; do
    cp -R "$bundle" "$RESOURCES_DIR/"
done
shopt -u nullglob

printf "APPL????" > "$CONTENTS_DIR/PkgInfo"

# Prefer a stable code-signing identity so macOS TCC permissions (Calendar, Focus, etc.)
# persist across rebuilds instead of resetting when an ad-hoc cdhash changes.
SIGN_IDENTITY="${SUKUN_SIGN_IDENTITY:-}"
if [[ -z "$SIGN_IDENTITY" ]]; then
    IDENTITIES="$(security find-identity -p codesigning 2>/dev/null || true)"
    SIGN_IDENTITY="$(printf "%s\n" "$IDENTITIES" | awk '/Developer ID Application/ && !/CSSMERR_/ {print $2; exit}')"
    if [[ -z "$SIGN_IDENTITY" ]]; then
        SIGN_IDENTITY="$(printf "%s\n" "$IDENTITIES" | awk '/Apple Development/ && !/CSSMERR_/ {print $2; exit}')"
    fi
    if [[ -z "$SIGN_IDENTITY" ]]; then
        SIGN_IDENTITY="$(printf "%s\n" "$IDENTITIES" | awk '/"Sukun Local Dev"/ {print $2; exit}')"
    fi
fi

if [[ -n "$SIGN_IDENTITY" ]]; then
    echo "Signing with stable identity: $SIGN_IDENTITY"
    codesign --force --deep --sign "$SIGN_IDENTITY" "$APP_DIR"
else
    echo "Signing ad-hoc (no persistent code-signing identity found; macOS privacy permissions may reset on rebuild)."
    codesign --force --deep --sign - "$APP_DIR"
fi

echo "Built bundle at: $APP_DIR"
echo "Run with: open \"$APP_DIR\""
