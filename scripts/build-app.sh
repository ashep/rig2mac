#!/bin/bash
# Builds build/Rig2Mac.app (release) without Xcode — only the Command Line Tools are needed.
# UNIVERSAL=1 builds for both Apple Silicon and Intel (arm64 + x86_64), as used for releases.
set -euo pipefail
cd "$(dirname "$0")/.."

APP=build/Rig2Mac.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

if [[ "${UNIVERSAL:-0}" == "1" ]]; then
    BINS=()
    for TRIPLE in arm64-apple-macosx14.0 x86_64-apple-macosx14.0; do
        swift build -c release --product Rig2Mac --triple "$TRIPLE"
        BINS+=("$(swift build -c release --triple "$TRIPLE" --show-bin-path)/Rig2Mac")
    done
    lipo -create -output "$APP/Contents/MacOS/Rig2Mac" "${BINS[@]}"
else
    swift build -c release --product Rig2Mac
    cp "$(swift build -c release --show-bin-path)/Rig2Mac" "$APP/Contents/MacOS/Rig2Mac"
fi

cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

# Ad-hoc signing so macOS launches the app and asks for local network access.
codesign --force --sign - "$APP"

echo "Done: $APP ($(lipo -archs "$APP/Contents/MacOS/Rig2Mac"))"
echo "Run: open $APP"
