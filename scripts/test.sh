#!/usr/bin/env bash
# Runs unit tests. With only the Command Line Tools installed (no Xcode), SwiftPM
# can't find the swift-testing macro plugin on its own, so point it there.
set -euo pipefail
cd "$(dirname "$0")/.."
PLUGIN_DIR="$(xcode-select -p)/usr/lib/swift/host/plugins/testing"
if [ -d "$PLUGIN_DIR" ]; then
  exec swift test -Xswiftc -plugin-path -Xswiftc "$PLUGIN_DIR" "$@"
else
  exec swift test "$@"
fi
