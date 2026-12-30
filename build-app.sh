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
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/BirdBuddyMac"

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
