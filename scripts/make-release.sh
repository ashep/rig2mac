#!/bin/bash
# Builds a universal Rig2Mac.app and zips it for a GitHub release: build/Rig2Mac-<version>.zip.
# The version comes from CFBundleShortVersionString in Resources/Info.plist.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
UNIVERSAL=1 ./scripts/build-app.sh

ZIP="build/Rig2Mac-$VERSION.zip"
rm -f "$ZIP"
# ditto keeps the bundle's signature and attributes intact (plain zip can break them).
ditto -c -k --keepParent build/Rig2Mac.app "$ZIP"

echo "Release archive: $ZIP"
shasum -a 256 "$ZIP"
echo "Publish: gh release create v$VERSION $ZIP --title \"Rig2Mac $VERSION\" --notes-file <notes>"
