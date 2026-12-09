#!/bin/zsh
# Builds a distributable DMG: build/DisplayManage-<version>.dmg
#
# With a "Developer ID Application" certificate the DMG is notarized and stapled,
# so it opens on any Mac without Gatekeeper warnings.
# Without one it falls back to the local Apple Development identity and skips
# notarization; users then have to allow the app once (see README).
#
# Optional one-time setup for notarized releases:
#   1. Create a "Developer ID Application" certificate (Account Holder only)
#   2. xcrun notarytool store-credentials displaymanage-notary --apple-id <apple-id> --team-id <team-id>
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

IDENTITIES="$(security find-identity -v -p codesigning)"
SIGN_IDENTITY="$(print -r -- "$IDENTITIES" | grep 'Developer ID Application' | head -1 | awk -F'"' '{print $2}' || true)"
NOTARIZE=1
if [[ -z "$SIGN_IDENTITY" ]]; then
  NOTARIZE=0
  SIGN_IDENTITY="$(print -r -- "$IDENTITIES" | grep 'Apple Development' | head -1 | awk -F'"' '{print $2}' || true)"
  echo "warning: no Developer ID certificate, building a non-notarized release" >&2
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

if [[ -n "$SIGN_IDENTITY" ]]; then
  TIMESTAMP="--timestamp=none"
  (( NOTARIZE )) && TIMESTAMP="--timestamp"
  codesign --force $TIMESTAMP --sign "$SIGN_IDENTITY" "$DMG"
fi

if (( NOTARIZE )); then
  echo "Submitting $DMG for notarization …"
  xcrun notarytool submit "$DMG" --keychain-profile "$NOTARY_PROFILE" --wait
  xcrun stapler staple "$DMG"
  spctl --assess --type open --context context:primary-signature --verbose "$DMG"
fi

shasum -a 256 "$DMG"
echo "Done: $DMG (notarized: $( (( NOTARIZE )) && echo yes || echo no ))"
