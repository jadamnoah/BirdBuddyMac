#!/bin/bash
# Builds BirdBuddyMac.app from the Swift package. Needs only the Xcode
# Command Line Tools (swift), not full Xcode.
set -euo pipefail
cd "$(dirname "$0")"

echo "Building BirdBuddyMac (release)…"
swift build -c release

BIN=".build/release/BirdBuddyMac"
APP="BirdBuddyMac.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/BirdBuddyMac"

# App icon (Dock/Finder): build an .icns from the PNG with macOS tools.
ICON_PNG="assets/AppIcon.png"
if [ ! -f "$ICON_PNG" ] && [ -f assets/AppIcon.png.b64 ]; then
    ICON_PNG="$(mktemp -d)/AppIcon.png"
    base64 -D -i assets/AppIcon.png.b64 -o "$ICON_PNG"
fi
if [ -f "$ICON_PNG" ]; then
    ICONSET="$(mktemp -d)/AppIcon.iconset"
    mkdir -p "$ICONSET"
    for size in 16 32 128 256 512; do
        sips -z $size $size "$ICON_PNG" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
        double=$((size * 2))
        sips -z $double $double "$ICON_PNG" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
fi

cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>BirdBuddyMac</string>
    <key>CFBundleDisplayName</key>
    <string>Bird Buddy</string>
    <key>CFBundleIdentifier</key>
    <string>com.adam.birdbuddymac</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0</string>
    <key>CFBundleExecutable</key>
    <string>BirdBuddyMac</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

# Ad-hoc signature so macOS will launch it locally.
codesign --force --deep --sign - "$APP"

echo "Done: $(pwd)/$APP"
echo "Drag it to /Applications if you like, then double-click to run."
