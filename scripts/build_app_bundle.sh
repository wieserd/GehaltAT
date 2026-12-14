#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

echo "Building GehaltATApp (Release WKWebView wrapper)..."
swift build --disable-sandbox --build-system native -c release --product GehaltATApp

BIN_PATH="$(swift build --disable-sandbox --build-system native -c release --show-bin-path)/GehaltATApp"
APP_BUNDLE="$ROOT_DIR/.build/GehaltAT.app"

rm -rf "$APP_BUNDLE"
mkdir -p "$APP_BUNDLE/Contents/MacOS"
mkdir -p "$APP_BUNDLE/Contents/Resources"

cp "$BIN_PATH" "$APP_BUNDLE/Contents/MacOS/GehaltATApp"
chmod +x "$APP_BUNDLE/Contents/MacOS/GehaltATApp"

# Bundle the Python package & offline Web UI into Contents/Resources/gehalt_at
cp -R "$ROOT_DIR/gehalt_at" "$APP_BUNDLE/Contents/Resources/"
find "$APP_BUNDLE/Contents/Resources/gehalt_at" -name '__pycache__' -type d -exec rm -rf {} +
find "$APP_BUNDLE/Contents/Resources/gehalt_at" -name '*.pyc' -delete

cat > "$APP_BUNDLE/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>de</string>
    <key>CFBundleExecutable</key>
    <string>GehaltATApp</string>
    <key>CFBundleIdentifier</key>
    <string>at.gehalt.GehaltAT</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>GehaltAT</string>
    <key>CFBundleDisplayName</key>
    <string>GehaltAT 2026</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>2.0.0</string>
    <key>CFBundleVersion</key>
    <string>2</string>
    <key>LSMinimumSystemVersion</key>
    <string>15.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsLocalNetworking</key>
        <true/>
    </dict>
</dict>
</plist>
EOF

echo "App bundle created at: $APP_BUNDLE"
