#!/usr/bin/env bash
# Build, sign, notarize, and package Dark Matter for macOS.
#
# Signing & notarization credentials:
#   MACOS_SIGN_IDENTITY              Developer ID Application certificate name
#   APPLE_ID, APPLE_TEAM_ID, APPLE_APP_PASSWORD   notarytool credentials
#   or NOTARY_PROFILE                notarytool keychain profile
#
# Set REQUIRE_SIGNED_AND_NOTARIZED=1 for release builds to fail loudly instead of
# falling back to an ad-hoc signature or skipping notarization.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

APP_NAME="${APP_NAME:-DarkMatter}"
DISPLAY_NAME="Dark Matter"
BUNDLE_ID="${BUNDLE_ID:-com.darkmatter.app}"
VERSION="${VERSION:-0.1.0}"
BUILD_NUMBER="${BUILD_NUMBER:-$(git rev-list --count HEAD 2>/dev/null || echo 1)}"
DIST="$ROOT/dist/macos"
APP="$DIST/$DISPLAY_NAME.app"
REQUIRE_SIGNED_AND_NOTARIZED="${REQUIRE_SIGNED_AND_NOTARIZED:-0}"
IDENTITY="${MACOS_SIGN_IDENTITY:-}"
NOTARY_PROFILE="${NOTARY_PROFILE:-}"
APPLE_ID="${APPLE_ID:-}"
APPLE_TEAM_ID="${APPLE_TEAM_ID:-}"
APPLE_APP_PASSWORD="${APPLE_APP_PASSWORD:-}"

# Xcode's toolchain is required for a reliable release build and notarytool.
if [[ "$(xcode-select -p 2>/dev/null || true)" != *Xcode* && -d /Applications/Xcode.app/Contents/Developer ]]; then
  export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
fi

has_notary_credentials() {
  [[ -n "$NOTARY_PROFILE" || ( -n "$APPLE_ID" && -n "$APPLE_TEAM_ID" && -n "$APPLE_APP_PASSWORD" ) ]]
}

if [[ "$REQUIRE_SIGNED_AND_NOTARIZED" == "1" ]]; then
  if [[ -z "$IDENTITY" ]]; then
    echo "error: REQUIRE_SIGNED_AND_NOTARIZED=1 but MACOS_SIGN_IDENTITY is not set." >&2
    exit 1
  fi
  if ! has_notary_credentials; then
    echo "error: REQUIRE_SIGNED_AND_NOTARIZED=1 but Apple notarization credentials are missing." >&2
    echo "       Set APPLE_ID, APPLE_TEAM_ID, and APPLE_APP_PASSWORD (or NOTARY_PROFILE)." >&2
    exit 1
  fi
fi

submit_for_notarization() {
  local archive="$1"
  if [[ -n "$NOTARY_PROFILE" ]]; then
    xcrun notarytool submit "$archive" --keychain-profile "$NOTARY_PROFILE" --wait
  else
    xcrun notarytool submit "$archive" \
      --apple-id "$APPLE_ID" \
      --team-id "$APPLE_TEAM_ID" \
      --password "$APPLE_APP_PASSWORD" \
      --wait
  fi
}

notarize_app() {
  echo "==> Notarizing $DISPLAY_NAME.app"
  local notary_zip="$DIST/notarization-app.zip"
  rm -f "$notary_zip"
  ditto -c -k --keepParent "$APP" "$notary_zip"
  submit_for_notarization "$notary_zip"
  rm -f "$notary_zip"
  xcrun stapler staple "$APP"
  xcrun stapler validate "$APP"
  echo "==> Verifying Gatekeeper assessment for app"
  spctl --assess --type execute --verbose=2 "$APP"
}

notarize_dmg() {
  echo "==> Notarizing disk image"
  submit_for_notarization "$DMG"
  xcrun stapler staple "$DMG"
  xcrun stapler validate "$DMG"
  echo "==> Verifying Gatekeeper assessment for disk image"
  spctl --assess --type open --context context:primary-signature --verbose=2 "$DMG"
}

echo "==> Building $DISPLAY_NAME $VERSION ($BUILD_NUMBER)"
if [[ "${SKIP_BUILD:-0}" != "1" ]]; then
  swift build -c release --product DarkMatter
fi
BIN_DIR="$(swift build -c release --show-bin-path)"
EXECUTABLE="$BIN_DIR/DarkMatter"
if [[ ! -x "$EXECUTABLE" ]]; then
  echo "error: built executable not found at $EXECUTABLE" >&2
  exit 1
fi

echo "==> Assembling app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"
cp "$EXECUTABLE" "$APP/Contents/MacOS/DarkMatter"
chmod +x "$APP/Contents/MacOS/DarkMatter"

ICON="packaging/macos/AppIcon.icns"
if [[ ! -f "$ICON" || scripts/make-icon.swift -nt "$ICON" ]]; then
  echo "==> Generating app icon"
  swift scripts/make-icon.swift "$ICON"
fi
cp "$ICON" "$APP/Contents/Resources/AppIcon.icns"

sed \
  -e "s/__BUNDLE_ID__/${BUNDLE_ID}/g" \
  -e "s/__MARKETING_VERSION__/${VERSION}/g" \
  -e "s/__BUILD_VERSION__/${BUILD_NUMBER}/g" \
  packaging/macos/Info.plist > "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

echo "==> Signing $DISPLAY_NAME.app"
if [[ -n "$IDENTITY" ]]; then
  codesign --force --options runtime --timestamp \
    --entitlements packaging/macos/DarkMatter.entitlements \
    --sign "$IDENTITY" "$APP"
else
  echo "    (no MACOS_SIGN_IDENTITY provided; using ad-hoc signing)"
  codesign --force --options runtime \
    --entitlements packaging/macos/DarkMatter.entitlements \
    --sign - "$APP"
fi
codesign --verify --deep --strict --verbose=2 "$APP"

if [[ -n "$IDENTITY" ]]; then
  if has_notary_credentials; then
    notarize_app
  else
    echo "    (Developer ID signed but no notarization credentials provided; skipping notarization)"
  fi
fi

echo "==> Creating disk image"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT
cp -R "$APP" "$STAGE/"
ln -s /Applications "$STAGE/Applications"
DMG="$DIST/$APP_NAME-$VERSION-macOS.dmg"
rm -f "$DMG"
hdiutil create -volname "$DISPLAY_NAME" -srcfolder "$STAGE" -ov -format UDZO -quiet "$DMG"
rm -rf "$STAGE"
trap - EXIT

if [[ -n "$IDENTITY" ]]; then
  echo "==> Signing disk image"
  codesign --force --timestamp --sign "$IDENTITY" "$DMG"
  codesign --verify --verbose=2 "$DMG"
  if has_notary_credentials; then
    notarize_dmg
  else
    echo "    (Developer ID signed disk image but no notarization credentials provided; skipping notarization)"
  fi
fi

echo "==> Creating ZIP"
ZIP="$DIST/$APP_NAME-$VERSION-macOS.zip"
rm -f "$ZIP"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "==> Checksums"
(cd "$DIST" && shasum -a 256 "$(basename "$ZIP")" "$(basename "$DMG")" > "$APP_NAME-$VERSION-macOS.sha256" && cat "$APP_NAME-$VERSION-macOS.sha256")

echo "==> Artifacts in $DIST"
ls -lh "$ZIP" "$DMG" "$DIST/$APP_NAME-$VERSION-macOS.sha256"
