#!/usr/bin/env bash
set -euo pipefail

# Packages a release archive for GitHub Releases using `ditto` (preserving symlinks & code signatures),
# computes its SHA-256 digest, optionally signs it with Ed25519 (via SUKUN_ED25519_PRIVATE_KEY),
# and generates a CDN-ready `latest.json` manifest.
#
# Usage:
#   ./scripts/release-package.sh <version> [build_number] [release_notes_file]
# Example:
#   ./scripts/release-package.sh 1.2.0 3 /tmp/notes.md

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

VERSION="${1:-}"
if [[ -z "$VERSION" ]]; then
    VERSION="$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT_DIR/Info.plist")"
fi
VERSION="${VERSION#v}"
TAG="v${VERSION}"

BUILD_NUM="${2:-}"
if [[ -z "$BUILD_NUM" ]]; then
    BUILD_NUM="$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$ROOT_DIR/Info.plist")"
fi

NOTES_FILE="${3:-}"
ARCH="$(uname -m)"
OWNER="${SUKUN_GITHUB_OWNER:-$(/usr/libexec/PlistBuddy -c "Print :SukunGitHubOwner" "$ROOT_DIR/Info.plist" 2>/dev/null || echo "kolesar")}"
REPO="${SUKUN_GITHUB_REPO:-$(/usr/libexec/PlistBuddy -c "Print :SukunGitHubRepo" "$ROOT_DIR/Info.plist" 2>/dev/null || echo "sukun")}"

# Sync version & build into Info.plist before building
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $VERSION" "$ROOT_DIR/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NUM" "$ROOT_DIR/Info.plist"

echo "Building Sukun $TAG (build $BUILD_NUM) for $ARCH..."
"$ROOT_DIR/scripts/build-app.sh"

APP_DIR="$ROOT_DIR/build/Sukun.app"
DIST_DIR="$ROOT_DIR/build/dist"
rm -rf "$DIST_DIR"
mkdir -p "$DIST_DIR"

ZIP_NAME="Sukun-${TAG}-macos-${ARCH}.zip"
ZIP_PATH="$DIST_DIR/$ZIP_NAME"
SHA_PATH="${ZIP_PATH}.sha256"
MANIFEST_PATH="$DIST_DIR/latest.json"

# Always package .app bundles with ditto (never plain zip) so symlinks & signatures stay valid
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

SHA256="$(shasum -a 256 "$ZIP_PATH" | awk '{print $1}')"
printf "%s  %s\n" "$SHA256" "$ZIP_NAME" > "$SHA_PATH"

FILE_SIZE="$(stat -f%z "$ZIP_PATH")"
PUBLISHED_AT="$(date -u +"%Y-%m-%dT%H:%M:%SZ")"
DOWNLOAD_URL="https://github.com/${OWNER}/${REPO}/releases/download/${TAG}/${ZIP_NAME}"
RELEASE_URL="https://github.com/${OWNER}/${REPO}/releases/tag/${TAG}"

ED25519_SIG=""
if [[ -n "${SUKUN_ED25519_PRIVATE_KEY:-}" ]]; then
    echo "Signing SHA-256 digest with Ed25519..."
    ED25519_SIG="$(printf '%s' "$SUKUN_ED25519_PRIVATE_KEY" | swift "$ROOT_DIR/scripts/sign-update.swift" "$SHA256")"
fi

RELEASE_NOTES="Sukun ${TAG} for macOS."
if [[ -n "$NOTES_FILE" && -f "$NOTES_FILE" ]]; then
    RELEASE_NOTES="$(cat "$NOTES_FILE")"
fi

python3 - "$MANIFEST_PATH" "$VERSION" "$BUILD_NUM" "$PUBLISHED_AT" "$RELEASE_NOTES" "$RELEASE_URL" "$DOWNLOAD_URL" "$SHA256" "$ED25519_SIG" "$FILE_SIZE" <<'PY'
import json, sys

(
    manifest_path,
    version,
    build_num,
    published_at,
    release_notes,
    release_url,
    download_url,
    sha256,
    ed25519_sig,
    file_size,
) = sys.argv[1:]

payload = {
    "version": version,
    "build": int(build_num),
    "publishedAt": published_at,
    "releaseNotes": release_notes,
    "releaseURL": release_url,
    "downloadURL": download_url,
    "sha256": sha256,
    "minimumSystemVersion": "26.0",
    "fileSizeBytes": int(file_size),
}
if ed25519_sig:
    payload["ed25519Signature"] = ed25519_sig

with open(manifest_path, "w", encoding="utf-8") as fh:
    json.dump(payload, fh, indent=2, ensure_ascii=False)
    fh.write("\n")
PY

echo "Release artifacts ready in $DIST_DIR:"
echo "  - $ZIP_PATH"
echo "  - $SHA_PATH"
echo "  - $MANIFEST_PATH"
