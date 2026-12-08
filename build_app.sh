#!/bin/zsh
set -euo pipefail

SCRIPT_DIR="${0:A:h}"
cd "$SCRIPT_DIR"

echo "Building E621Browser in release mode..."
swift build --disable-sandbox -c release

APP_NAME="E621Browser.app"
BUILD_DIR="$SCRIPT_DIR/.build/release"
APP_DIR="$SCRIPT_DIR/$APP_NAME"
ZIP_PATH="$SCRIPT_DIR/E621Browser-macOS.zip"
DMG_PATH="$SCRIPT_DIR/E621Browser.dmg"

if [[ ! -f "$SCRIPT_DIR/AppIcon.icns" && -x "$SCRIPT_DIR/make_icon.sh" ]]; then
    "$SCRIPT_DIR/make_icon.sh"
fi

rm -rf "$APP_DIR"
mkdir -p "$APP_DIR/Contents/MacOS"
mkdir -p "$APP_DIR/Contents/Resources"

cp "$BUILD_DIR/E621Browser" "$APP_DIR/Contents/MacOS/E621Browser"
strip -x "$APP_DIR/Contents/MacOS/E621Browser" 2>/dev/null || true

if [[ -f "$SCRIPT_DIR/AppIcon.icns" ]]; then
    cp "$SCRIPT_DIR/AppIcon.icns" "$APP_DIR/Contents/Resources/AppIcon.icns"
fi

cat > "$APP_DIR/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key>
    <string>E621Browser</string>
    <key>CFBundleIdentifier</key>
    <string>com.evanlands.E621Browser</string>
    <key>CFBundleName</key>
    <string>e621 Browser</string>
    <key>CFBundleDisplayName</key>
    <string>e621 Browser</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.10.2</string>
    <key>CFBundleVersion</key>
    <string>1102</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

codesign --force --deep --sign - "$APP_DIR" >/dev/null 2>&1 || true
touch "$APP_DIR"

# Create a browser-safe macOS .zip archive (preserves executable permissions and bundle metadata)
rm -f "$ZIP_PATH"
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"

echo "Built standalone macOS App: $APP_DIR"
echo "Built portable Zip archive: $ZIP_PATH"
