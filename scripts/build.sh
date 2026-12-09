#!/usr/bin/env bash
# Builds build/Vega.app (override the output folder with BUILD_DIR).
set -euo pipefail
source "$(dirname "${BASH_SOURCE[0]}")/config.sh"
cd "$ROOT"

swift build -c release

rm -rf "$APP_PATH"
mkdir -p "$APP_PATH/Contents/MacOS" "$APP_PATH/Contents/Resources"
cp ".build/release/$APP_NAME" "$APP_PATH/Contents/MacOS/$APP_NAME"
cp "Resources/$APP_NAME.icns" "$APP_PATH/Contents/Resources/"
cp Resources/Info.plist "$APP_PATH/Contents/Info.plist"

# Stamp the version from the VERSION file.
plist="$APP_PATH/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleShortVersionString string $VERSION" "$plist"
/usr/libexec/PlistBuddy -c "Add :CFBundleVersion string $VERSION" "$plist"

# Ad-hoc signature only (no certificate). Apple Silicon refuses to run completely unsigned apps.
codesign --force --sign - "$APP_PATH"

echo "Built $APP_PATH (version $VERSION)"
