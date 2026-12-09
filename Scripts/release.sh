#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

SCHEME="Poosh"
CONFIGURATION="Release"
TEAM_ID="GSLU4J8LYR"
SIGN_IDENTITY="Developer ID Application: Calvin Chan (GSLU4J8LYR)"
NOTARY_PROFILE="${NOTARY_PROFILE:-Poosh-Notary}"

DIST="$ROOT/dist"
# Xcode DerivedData/archives break on some external volumes (exFAT/T9 "Operation not permitted").
# Keep heavy build products on local disk, then copy the app into dist/.
BUILD_ROOT="${TMPDIR:-/tmp}/PooshRelease"
ARCHIVE_PATH="$BUILD_ROOT/Poosh.xcarchive"
EXPORT_PATH="$DIST/export"
APP_PATH="$EXPORT_PATH/Poosh.app"
ZIP_PATH="$DIST/Poosh.zip"
DMG_PATH="$DIST/Poosh.dmg"
DERIVED="$BUILD_ROOT/DerivedData"

echo "==> Cleaning dist/ and build root"
rm -rf "$DIST" "$BUILD_ROOT"
mkdir -p "$DIST" "$BUILD_ROOT"

echo "==> Archiving (Developer ID)"
xcodebuild archive \
  -scheme "$SCHEME" \
  -configuration "$CONFIGURATION" \
  -archivePath "$ARCHIVE_PATH" \
  -derivedDataPath "$DERIVED" \
  -destination "generic/platform=macOS" \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  CODE_SIGN_STYLE=Manual \
  CODE_SIGN_IDENTITY="$SIGN_IDENTITY" \
  ENABLE_HARDENED_RUNTIME=YES \
  OTHER_CODE_SIGN_FLAGS="--timestamp"

mkdir -p "$EXPORT_PATH"
rm -rf "$APP_PATH"
cp -R "$ARCHIVE_PATH/Products/Applications/Poosh.app" "$APP_PATH"

echo "==> Verifying signature"
codesign --verify --deep --strict --verbose=2 "$APP_PATH"

echo "==> Zipping for notarization"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Submitting to Apple notary service (profile: $NOTARY_PROFILE)"
xcrun notarytool submit "$ZIP_PATH" \
  --keychain-profile "$NOTARY_PROFILE" \
  --wait

echo "==> Stapling ticket"
xcrun stapler staple "$APP_PATH"
xcrun stapler validate "$APP_PATH"

echo "==> Re-zipping stapled app"
rm -f "$ZIP_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Creating DMG"
DMG_ROOT="$BUILD_ROOT/dmgroot"
VERSION="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP_PATH/Contents/Info.plist" 2>/dev/null || echo "Poosh")"
rm -rf "$DMG_ROOT"
mkdir -p "$DMG_ROOT"
cp -R "$APP_PATH" "$DMG_ROOT/Poosh.app"
ln -s /Applications "$DMG_ROOT/Applications"
rm -f "$DMG_PATH"
hdiutil create -volname "Poosh $VERSION" -srcfolder "$DMG_ROOT" -ov -format UDZO "$DMG_PATH"

echo ""
echo "Done."
echo "  App: $APP_PATH"
echo "  Zip: $ZIP_PATH"
echo "  DMG: $DMG_PATH"
codesign -dv --verbose=4 "$APP_PATH" 2>&1 | head -20
