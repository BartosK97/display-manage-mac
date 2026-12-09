#!/bin/zsh
# Builds DisplayManage.app, signs it and optionally installs it to /Applications.
# Usage: scripts/build-app.sh [--install]
# Env:   SIGN_IDENTITY  override the codesigning identity
set -euo pipefail

cd "$(dirname "$0")/.."
APP_NAME="DisplayManage"
BUNDLE_ID="io.bytebased.displaymanage"
VERSION="$(cat VERSION)"
BUILD_DIR="build"
APP="$BUILD_DIR/$APP_NAME.app"

# Prefer Developer ID (distribution), fall back to Apple Development (local use).
if [[ -z "${SIGN_IDENTITY:-}" ]]; then
  IDENTITIES="$(security find-identity -v -p codesigning)"
  SIGN_IDENTITY="$(print -r -- "$IDENTITIES" | grep 'Developer ID Application' | head -1 | awk -F'"' '{print $2}' || true)"
  [[ -z "$SIGN_IDENTITY" ]] && SIGN_IDENTITY="$(print -r -- "$IDENTITIES" | grep 'Apple Development' | head -1 | awk -F'"' '{print $2}' || true)"
fi

swift build -c release --arch arm64

# App icon: Resources/AppIcon-1024.png -> AppIcon.icns
ICONSET="$BUILD_DIR/AppIcon.iconset"
rm -rf "$ICONSET" && mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
  sips -z $s $s Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$BUILD_DIR/AppIcon.icns"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch arm64 --show-bin-path)/$APP_NAME" "$APP/Contents/MacOS/$APP_NAME"
cp "$BUILD_DIR/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
cp -R Resources/Localization/*.lproj "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>$APP_NAME</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>de</string></array>
  <key>CFBundleDisplayName</key><string>DisplayManage</string>
  <key>CFBundleIdentifier</key><string>$BUNDLE_ID</string>
  <key>CFBundleExecutable</key><string>$APP_NAME</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$(date +%Y%m%d%H%M)</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSUIElement</key><true/>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSHumanReadableCopyright</key><string>© 2026 bytebased Studio · bytebased.at</string>
</dict>
</plist>
PLIST

if [[ -n "$SIGN_IDENTITY" ]]; then
  echo "Signing with: $SIGN_IDENTITY"
  # Secure timestamp is required for notarization (Developer ID builds only).
  TIMESTAMP="--timestamp=none"
  [[ "$SIGN_IDENTITY" == Developer\ ID* ]] && TIMESTAMP="--timestamp"
  codesign --force --options runtime $TIMESTAMP --sign "$SIGN_IDENTITY" "$APP"
else
  echo "No signing identity found, using ad-hoc signature"
  codesign --force --sign - "$APP"
fi
codesign --verify --strict --verbose=1 "$APP"

if [[ "${1:-}" == "--install" ]]; then
  pkill -x "$APP_NAME" 2>/dev/null || true
  rm -rf "/Applications/$APP_NAME.app"
  cp -R "$APP" /Applications/
  echo "Installed to /Applications/$APP_NAME.app"
fi
