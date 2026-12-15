#!/usr/bin/env bash
# Builds abbr.app and packages it into build.noindex/abbr-<version>.dmg
# with an /Applications symlink for drag-and-drop installation.
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="abbr"
VERSION="1.0.0"
APP_PATH="build.noindex/${APP_NAME}.app"
DMG_PATH="build.noindex/${APP_NAME}-${VERSION}.dmg"

scripts/build-app.sh

STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

cp -R "$APP_PATH" "${STAGE}/${APP_NAME}.app"
ln -s /Applications "${STAGE}/Applications"

echo "==> Creating ${DMG_PATH}"
rm -f "$DMG_PATH"
hdiutil create \
  -volname "$APP_NAME" \
  -srcfolder "$STAGE" \
  -ov \
  -format UDZO \
  "$DMG_PATH" >/dev/null

echo "Created ${DMG_PATH} ($(du -h "$DMG_PATH" | cut -f1 | xargs))"
