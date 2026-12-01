#!/usr/bin/env bash
# Builds build/Mairy.app (universal: Apple silicon + Intel) and signs it.
#
#   scripts/build.sh                            # release build
#   MAIRY_SIGN_IDENTITY="-" scripts/build.sh    # force ad-hoc signing
set -euo pipefail
cd "$(dirname "$0")/.."
source scripts/config.sh

VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD_NUMBER="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
APP="build/Mairy.app"

echo "› Compiling Mairy $VERSION ($BUILD_NUMBER)…"
# Build each architecture on its own (WhisperKit's package doesn't build with the
# combined multi-arch build system), then merge them into one universal binary.
# The native build system keeps each architecture in its own folder (.build/<arch>-apple-macosx).
BINS=()
SWIFT_BUILD=(swift build -c release --build-system native)
for ARCH in arm64 x86_64; do
  "${SWIFT_BUILD[@]}" --arch "$ARCH"
  BIN_DIR="$("${SWIFT_BUILD[@]}" --arch "$ARCH" --show-bin-path)"
  BINS+=("$BIN_DIR/Mairy")
done
mkdir -p build
lipo -create "${BINS[@]}" -output build/Mairy-universal

echo "› Assembling $APP"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
mv build/Mairy-universal "$APP/Contents/MacOS/Mairy"
cp -R Resources/Fonts "$APP/Contents/Resources/Fonts"
cp -R Resources/Art "$APP/Contents/Resources/Art"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>CFBundleDevelopmentRegion</key><string>tr</string>
	<key>CFBundleExecutable</key><string>Mairy</string>
	<key>CFBundleIdentifier</key><string>${MAIRY_BUNDLE_ID}</string>
	<key>CFBundleName</key><string>Mairy</string>
	<key>CFBundleDisplayName</key><string>Mairy</string>
	<key>CFBundleIconFile</key><string>AppIcon</string>
	<key>CFBundlePackageType</key><string>APPL</string>
	<key>CFBundleShortVersionString</key><string>${VERSION}</string>
	<key>CFBundleVersion</key><string>${BUILD_NUMBER}</string>
	<key>LSMinimumSystemVersion</key><string>14.0</string>
	<key>LSApplicationCategoryType</key><string>public.app-category.lifestyle</string>
	<key>NSHighResolutionCapable</key><true/>
	<key>NSMicrophoneUsageDescription</key><string>Mairy, günlüğe anlattıklarını kaydeder. Kayıtlar bu Mac’ten çıkmaz.</string>
	<key>NSHumanReadableCopyright</key><string>Mairy — yerel bir sesli günlük. Yazı tipleri SIL Open Font License ile.</string>
	<key>MairyUpdateRepo</key><string>${MAIRY_REPO}</string>
	<key>MairyTeamID</key><string>${MAIRY_TEAM_ID}</string>
</dict>
</plist>
PLIST

# Signing: a stable identity keeps the microphone permission and keychain access
# across updates. Prefer Developer ID, then Apple Development, then ad-hoc.
IDENTITY="${MAIRY_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Developer ID Application[^"]*"' | head -1 | tr -d '"' || true)"
fi
if [[ -z "$IDENTITY" ]]; then
  IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | grep -o '"Apple Development[^"]*"' | head -1 | tr -d '"' || true)"
fi
IDENTITY="${IDENTITY:--}"

echo "› Signing with: $IDENTITY"
if [[ "$IDENTITY" == Developer\ ID* ]]; then
  codesign --force --options runtime --timestamp --entitlements Resources/Mairy.entitlements --sign "$IDENTITY" "$APP"
else
  codesign --force --entitlements Resources/Mairy.entitlements --sign "$IDENTITY" "$APP"
fi
codesign --verify --deep --strict "$APP"
echo "✓ Built $APP"
