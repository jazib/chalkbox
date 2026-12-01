#!/usr/bin/env bash
# Build Chalkbox.app (release), sign it, install to ~/Applications and relaunch.
#
#   scripts/build-app.sh            build + install + launch
#   scripts/build-app.sh --no-open  build + install only
#
# Signing identity: $CHALKBOX_SIGN_IDENTITY, default "Chalkbox Dev". If it isn't in the keychain the
# app is signed ad-hoc, which works but makes macOS forget the Accessibility grant on every build.
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT=$(pwd)
IDENTITY="${CHALKBOX_SIGN_IDENTITY:-Chalkbox Dev}"
BUNDLE_ID="io.github.jazib.chalkbox"
APP="$ROOT/build/Chalkbox.app"
DEST="$HOME/Applications/Chalkbox.app"

# xcodebuild (on Package.swift, no .xcodeproj) rather than `swift build`: SwiftPM CLI's resource
# accessor looks for KeyboardShortcuts' bundle at the .app root, which codesign rejects. The
# Xcode accessor looks in Contents/Resources.
xcodebuild -scheme Chalkbox -configuration Release -destination 'platform=macOS,arch=arm64' \
  -derivedDataPath "$ROOT/build/xcode" -quiet build
BIN="$ROOT/build/xcode/Build/Products/Release"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/Chalkbox" "$APP/Contents/MacOS/Chalkbox"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
for bundle in "$BIN"/*.bundle; do
  [ -e "$bundle" ] && cp -R "$bundle" "$APP/Contents/Resources/"
done

if security find-identity -p codesigning | grep -q "\"$IDENTITY\""; then
  codesign --force --deep --timestamp=none -s "$IDENTITY" --identifier "$BUNDLE_ID" "$APP"
  echo "Signed with \"$IDENTITY\""
else
  codesign --force --deep -s - --identifier "$BUNDLE_ID" "$APP"
  echo "WARNING: \"$IDENTITY\" not found; signed ad-hoc. The Accessibility grant will reset on each build." >&2
fi
codesign --verify --strict "$APP"

pkill -x Chalkbox 2>/dev/null && sleep 0.5 || true
mkdir -p "$HOME/Applications"
rm -rf "$DEST"
cp -R "$APP" "$DEST"
echo "Installed $DEST"

if [ "${1:-}" != "--no-open" ]; then
  open "$DEST"
fi
