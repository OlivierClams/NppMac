#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

CONFIG="release"
case "${1:-release}" in
  debug|--debug|-d)   CONFIG="debug" ;;
  release|--release|-r) CONFIG="release" ;;
  -h|--help)
    echo "Usage: $0 [debug|release] (default: release)"
    exit 0
    ;;
  *)
    echo "Unknown configuration: $1" >&2
    echo "Usage: $0 [debug|release] (default: release)" >&2
    exit 2
    ;;
esac
swift build -c "$CONFIG"
BIN_PATH="$(swift build -c "$CONFIG" --show-bin-path)"

APP="build/NppMac.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_PATH/NppMac" "$APP/Contents/MacOS/NppMac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
if [ -f Resources/AppIcon.icns ]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
  /usr/libexec/PlistBuddy -c "Add :CFBundleIconFile string AppIcon" "$APP/Contents/Info.plist" 2>/dev/null || true
fi
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || true
echo "Built $APP ($CONFIG)"
