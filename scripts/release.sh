#!/bin/zsh
# Builds a distributable, notarized DMG: build/DisplayManage-<version>.dmg
#
# One-time setup:
#   1. Create a "Developer ID Application" certificate
#      (Xcode → Settings → Accounts → Manage Certificates → + → Developer ID Application)
#   2. Store notarization credentials in the keychain:
#      xcrun notarytool store-credentials displaymanage-notary --apple-id <apple-id> --team-id <team-id>
#
# Usage: scripts/release.sh
# Env:   NOTARY_PROFILE  keychain profile name (default: displaymanage-notary)
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="DisplayManage"
VERSION="$(cat VERSION)"
NOTARY_PROFILE="${NOTARY_PROFILE:-displaymanage-notary}"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"
DMG="$BUILD_DIR/$APP_NAME-$VERSION.dmg"

SIGN_IDENTITY="$(security find-identity -v -p codesigning | grep 'Developer ID Application' | head -1 | awk -F'"' '{print $2}' || true)"
if [[ -z "$SIGN_IDENTITY" ]]; then
  echo "error: no 'Developer ID Application' certificate in the keychain (see setup in this script)" >&2
  exit 1
fi

SIGN_IDENTITY="$SIGN_IDENTITY" scripts/build-app.sh

# DMG with drag-to-Applications layout
STAGING="$BUILD_DIR/dmg"
rm -rf "$STAGING" "$DMG"
mkdir -p "$STAGING"
cp -R "$APP" "$STAGING/"
ln -s /Applications "$STAGING/Applications"
hdiutil create -volname "$APP_NAME $VERSION" -srcfolder "$STAGING" -fs HFS+ -format UDZO -ov "$DMG" >/dev/null
rm -rf "$STAGING"
codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG"

echo "Submitting $DMG for notarization …"
xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG"

spctl --assess --type open --context context:primary-signature --verbose "$DMG"
shasum -a 256 "$DMG"
echo "Done: $DMG"
