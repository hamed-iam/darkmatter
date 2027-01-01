#!/usr/bin/env bash
# Builds, signs, optionally notarizes and packages the macOS app (.app, .zip, .dmg).
#
# Environment:
#   VERSION                  Marketing version (default: 0.1.0 or git tag)
#   BUILD_NUMBER             CFBundleVersion (default: commit count)
#   MACOS_SIGN_IDENTITY      Developer ID Application identity; omit for ad-hoc signing
#   NOTARY_PROFILE           notarytool keychain profile (or APPLE_ID + APPLE_TEAM_ID + APPLE_APP_PASSWORD)
#   SKIP_BUILD=1             Reuse an existing release build
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="DarkMatter"
DISPLAY_NAME="Dark Matter"
BUNDLE_ID="${BUNDLE_ID:-com.darkmatter.app}"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
DIST="$ROOT/dist/macos"
APP="$DIST/$DISPLAY_NAME.app"

if [[ -z "${DEVELOPER_DIR:-}" ]] && ! xcode-select -p 2>/dev/null | grep -q "Xcode"; then
  if [[ -d /Applications/Xcode.app/Contents/Developer ]]; then
    export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
  fi
fi

echo "==> Building Dark Matter $VERSION ($BUILD_NUMBER) [release]"
if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  swift build -c release --product DarkMatter
fi
BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_DIR/DarkMatter"
[[ -x "$EXECUTABLE" ]] || { echo "error: executable not found at $EXECUTABLE" >&2; exit 1; }

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

echo "==> Assembling app bundle"
cp "$EXECUTABLE" "$APP/Contents/MacOS/$APP_NAME"
chmod +x "$APP/Contents/MacOS/$APP_NAME"

ICON="$ROOT/packaging/macos/AppIcon.icns"
if [[ ! -f "$ICON" || "$ROOT/scripts/make-icon.swift" -nt "$ICON" ]]; then
  echo "==> Generating app icon"
  swift "$ROOT/scripts/make-icon.swift" "$ICON"
fi
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"

RESOURCE_BUNDLE="$BIN_DIR/DarkMatter_DarkMatterApp.bundle"
[[ -d "$RESOURCE_BUNDLE" ]] || { echo "error: resource bundle not found at $RESOURCE_BUNDLE" >&2; exit 1; }
cp -R "$RESOURCE_BUNDLE" "$APP/Contents/Resources/"

sed -e "s/__BUNDLE_ID__/$BUNDLE_ID/g" \
    -e "s/__MARKETING_VERSION__/$VERSION/g" \
    -e "s/__BUILD_VERSION__/$BUILD_NUMBER/g" \
    "$ROOT/packaging/macos/Info.plist" > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Signing"
IDENTITY="${MACOS_SIGN_IDENTITY:-}"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --options runtime --timestamp \
    --entitlements "$ROOT/packaging/macos/DarkMatter.entitlements" \
    --sign "$IDENTITY" "$APP"
else
  echo "    (no MACOS_SIGN_IDENTITY set; using ad-hoc signature)"
  codesign --force --options runtime \
    --entitlements "$ROOT/packaging/macos/DarkMatter.entitlements" \
    --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ -n "$IDENTITY" ]]; then
  if [[ -n "${NOTARY_PROFILE:-}" || ( -n "${APPLE_ID:-}" && -n "${APPLE_TEAM_ID:-}" && -n "${APPLE_APP_PASSWORD:-}" ) ]]; then
    echo "==> Notarizing"
    NOTARY_ZIP="$DIST/notarization.zip"
    ditto -c -k --keepParent "$APP" "$NOTARY_ZIP"
    if [[ -n "${NOTARY_PROFILE:-}" ]]; then
      xcrun notarytool submit "$NOTARY_ZIP" --keychain-profile "$NOTARY_PROFILE" --wait
    else
      xcrun notarytool submit "$NOTARY_ZIP" --apple-id "$APPLE_ID" --team-id "$APPLE_TEAM_ID" --password "$APPLE_APP_PASSWORD" --wait
    fi
    xcrun stapler staple "$APP"
    xcrun stapler validate "$APP"
    rm -f "$NOTARY_ZIP"
  else
    echo "    (Developer ID signed but no notarization credentials provided; skipping notarization)"
  fi
fi

echo "==> Creating ZIP"
ZIP="$DIST/$APP_NAME-$VERSION-macOS.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Creating DMG"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="$DIST/$APP_NAME-$VERSION-macOS.dmg"
rm -f "$DMG"
hdiutil create -volname "$DISPLAY_NAME" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
fi

echo "==> Checksums"
(cd "$DIST" && shasum -a 256 "$(basename "$ZIP")" "$(basename "$DMG")" > "$APP_NAME-$VERSION-macOS.sha256" && cat "$APP_NAME-$VERSION-macOS.sha256")

echo "Artifacts in $DIST:"
ls -lh "$DIST" | grep -E "\.(zip|dmg|sha256)$" || true
