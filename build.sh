#!/bin/zsh
set -e
cd "$(dirname "$0")"
swift build -c release
APP="build/Vega.app"
rm -rf "$APP"; mkdir -p "$APP/Contents/MacOS"
cp .build/release/Vega "$APP/Contents/MacOS/Vega"
mkdir -p "$APP/Contents/Resources"; cp Resources/Vega.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PL'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>app.vega.Vega</string>
<key>CFBundleName</key><string>Vega</string>
<key>CFBundleDisplayName</key><string>Vega</string>
<key>CFBundleExecutable</key><string>Vega</string>
<key>CFBundleIconFile</key><string>Vega</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>CFBundleShortVersionString</key><string>1.0</string>
<key>LSMinimumSystemVersion</key><string>13.0</string>
<key>LSUIElement</key><true/>
<key>CFBundleURLTypes</key><array><dict>
  <key>CFBundleURLName</key><string>Web URL</string>
  <key>CFBundleURLSchemes</key><array><string>http</string><string>https</string></array>
</dict></array>
<key>CFBundleDocumentTypes</key><array><dict>
  <key>CFBundleTypeName</key><string>HTML document</string>
  <key>CFBundleTypeRole</key><string>Viewer</string>
  <key>LSItemContentTypes</key><array><string>public.html</string></array>
</dict></array>
</dict></plist>
PL
# Sign with a stable identity if one exists (set VEGA_SIGN_ID, or create a self-signed code-signing
# certificate named "Vega Local Signing"). macOS ties privacy permissions (Files & Folders) to the
# signature, so a stable identity keeps them across rebuilds. Falls back to ad-hoc signing.
SIGN_ID="${VEGA_SIGN_ID:-Vega Local Signing}"
if security find-identity -p codesigning | grep -q "\"$SIGN_ID\""; then
  codesign --force --sign "$SIGN_ID" "$APP"
else
  echo "Signing identity '$SIGN_ID' not found; using ad-hoc signature"
  codesign --force --sign - "$APP"
fi
echo "Done: $APP"

if [[ "$1" == "--install" ]]; then
  pkill -x Vega 2>/dev/null || true
  rm -rf /Applications/Vega.app
  cp -R "$APP" /Applications/Vega.app
  echo "Installed to /Applications/Vega.app"
fi
