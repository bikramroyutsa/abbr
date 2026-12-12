#!/usr/bin/env bash
# Builds QuickType.app into ./build, and with --install copies it to ~/Applications.
#   scripts/build-app.sh            # build only
#   scripts/build-app.sh --install  # build, install to ~/Applications and launch
set -euo pipefail
cd "$(dirname "$0")/.."

APP_NAME="QuickType"
BUNDLE_ID="local.quicktype.QuickType"
VERSION="1.0.0"
# ".noindex" keeps Spotlight from listing this build copy next to the installed app.
OUT="build.noindex/${APP_NAME}.app"

echo "==> Compiling (release)"
swift build -c release 2>&1 | grep -v "search path .* not found" || true
BIN="$(swift build -c release --show-bin-path)/${APP_NAME}"
[ -x "$BIN" ] || { echo "Build failed: $BIN not found" >&2; exit 1; }

echo "==> Assembling ${OUT}"
rm -rf "$OUT"
mkdir -p "$OUT/Contents/MacOS" "$OUT/Contents/Resources"
cp "$BIN" "$OUT/Contents/MacOS/${APP_NAME}"
cp Resources/*.png "$OUT/Contents/Resources/" # Proyash mascot for the suggestion bar

cat > "$OUT/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>${APP_NAME}</string>
  <key>CFBundleDisplayName</key><string>${APP_NAME}</string>
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>${APP_NAME}</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>Local-only text expander. No network access.</string>
</dict>
</plist>
PLIST

SIGN_NAME="QuickType Local Signing"
if security find-certificate -c "$SIGN_NAME" >/dev/null 2>&1; then
  # Stable signature: the Accessibility permission survives rebuilds.
  echo "==> Signing with \"$SIGN_NAME\""
  codesign --force --sign "$SIGN_NAME" --identifier "$BUNDLE_ID" "$OUT"
else
  echo "==> Signing (ad-hoc). Run scripts/setup-signing.sh once so permissions survive rebuilds."
  codesign --force --sign - --identifier "$BUNDLE_ID" "$OUT"
fi

if [ "${1:-}" = "--install" ]; then
  DEST="$HOME/Applications/${APP_NAME}.app"
  echo "==> Installing to ${DEST}"
  pkill -x "$APP_NAME" 2>/dev/null && sleep 0.5 || true
  mkdir -p "$HOME/Applications"
  rm -rf "$DEST"
  cp -R "$OUT" "$DEST"
  open "$DEST"
  echo "Done. Look for the keyboard icon in the menu bar."
else
  echo "Built ${OUT}. Run with: open ${OUT}   (or rerun with --install)"
fi
