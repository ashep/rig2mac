#!/bin/bash
# Builds build/Rig2Mac.app (release) without Xcode — only the Command Line Tools are needed.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product Rig2Mac
BIN="$(swift build -c release --show-bin-path)/Rig2Mac"

APP=build/Rig2Mac.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Rig2Mac"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signing so macOS launches the app and asks for local network access.
codesign --force --sign - "$APP"

echo "Done: $APP"
echo "Run: open $APP"
