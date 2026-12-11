#!/bin/bash
# Mac App Store build: a universal, sandboxed Rig2Mac.app in build/appstore/.
#
#   ./scripts/make-appstore.sh                          sandboxed, ad-hoc signed app for testing locally
#   ./scripts/make-appstore.sh <profile.provisionprofile>  signed build/appstore/Rig2Mac-<version>.pkg for Transporter
#
# The profile is a "Mac App Store Connect" distribution profile for com.shepetko.Rig2Mac.
# Signing needs the "Apple Distribution" and "Mac Installer Distribution" certificates in the
# keychain; override the names with SIGN_IDENTITY / INSTALLER_IDENTITY if there are several.
set -euo pipefail
cd "$(dirname "$0")/.."

PROFILE="${1:-}"
OUT=build/appstore
APP="$OUT/Rig2Mac.app"
ENTITLEMENTS=Resources/Rig2Mac.entitlements
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' Resources/Info.plist)"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
BUILD="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' Resources/Info.plist)"

UNIVERSAL=1 ./scripts/build-app.sh
rm -rf "$OUT"
mkdir -p "$OUT"
ditto build/Rig2Mac.app "$APP"

if [[ -z "$PROFILE" ]]; then
    codesign --force --sign - --entitlements "$ENTITLEMENTS" "$APP"
    codesign --verify --strict "$APP"
    echo "Sandboxed test build: $APP (ad-hoc signed, cannot be uploaded)"
    echo "Run: open $APP"
    exit 0
fi

# The profile decides the team and app id; check it is the right one.
PROFILE_PLIST="$OUT/profile.plist"
security cms -D -i "$PROFILE" > "$PROFILE_PLIST"
TEAM="$(/usr/libexec/PlistBuddy -c 'Print :TeamIdentifier:0' "$PROFILE_PLIST")"
APP_ID="$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$PROFILE_PLIST")"
if [[ "$APP_ID" != "$TEAM.$BUNDLE_ID" ]]; then
    echo "error: the profile is for $APP_ID, expected $TEAM.$BUNDLE_ID" >&2
    exit 1
fi

find_identity() {  # first identity whose name starts with one of the given prefixes
    local prefix
    for prefix in "$@"; do
        security find-identity -v | sed -n "s/.*\"\($prefix[^\"]*\)\".*/\1/p" | head -1 | grep . && return
    done
    echo "error: no certificate \"$1\" in the keychain" >&2
    return 1
}
SIGN_IDENTITY="${SIGN_IDENTITY:-$(find_identity "Apple Distribution" "3rd Party Mac Developer Application")}"
INSTALLER_IDENTITY="${INSTALLER_IDENTITY:-$(find_identity "3rd Party Mac Developer Installer" "Mac Installer Distribution")}"

# App Store builds carry the app and team ids in their entitlements, as in the profile.
SIGNED_ENTITLEMENTS="$OUT/Rig2Mac.entitlements"
cp "$ENTITLEMENTS" "$SIGNED_ENTITLEMENTS"
/usr/libexec/PlistBuddy \
    -c "Add :com.apple.application-identifier string $APP_ID" \
    -c "Add :com.apple.developer.team-identifier string $TEAM" \
    "$SIGNED_ENTITLEMENTS"

cp "$PROFILE" "$APP/Contents/embedded.provisionprofile"
# App Store Connect rejects files with extended attributes such as com.apple.quarantine
# (a profile downloaded with a browser has it).
xattr -cr "$APP"
codesign --force --sign "$SIGN_IDENTITY" --entitlements "$SIGNED_ENTITLEMENTS" "$APP"
codesign --verify --strict "$APP"

PKG="$OUT/Rig2Mac-$VERSION.pkg"
productbuild --component "$APP" /Applications --sign "$INSTALLER_IDENTITY" "$PKG"
pkgutil --check-signature "$PKG" | head -3

echo "App Store package: $PKG (version $VERSION, build $BUILD, team $TEAM)"
echo "Upload it with Transporter; every upload needs a higher CFBundleVersion."
