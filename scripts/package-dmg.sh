#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APP_NAME="KeyBeacon"
APP_BUNDLE="$ROOT_DIR/dist/${APP_NAME}.app"
STAGING_DIR="$(mktemp -d)"

trap 'rm -rf "$STAGING_DIR"' EXIT

if [[ ! -d "$APP_BUNDLE" ]]; then
    "$ROOT_DIR/scripts/build-app.sh"
fi

BUNDLE_VERSION="$(plutil -extract CFBundleShortVersionString raw -o - "$APP_BUNDLE/Contents/Info.plist")"
if [[ -n "${VERSION:-}" && "$VERSION" != "$BUNDLE_VERSION" ]]; then
    echo "Requested version $VERSION differs from built app $BUNDLE_VERSION" >&2
    exit 1
fi
VERSION="$BUNDLE_VERSION"
DMG_PATH="$ROOT_DIR/dist/${APP_NAME}-${VERSION}.dmg"

echo "==> Packaging DMG..."
cp -R "$APP_BUNDLE" "$STAGING_DIR/"
ln -s /Applications "$STAGING_DIR/Applications"

rm -f "$DMG_PATH"
hdiutil create \
    -volname "${APP_NAME} ${VERSION}" \
    -srcfolder "$STAGING_DIR" \
    -ov -format UDZO \
    "$DMG_PATH"

echo "==> DMG ready at: $DMG_PATH"
