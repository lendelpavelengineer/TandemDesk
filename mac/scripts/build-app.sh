#!/bin/sh
set -eu

cd "$(dirname "$0")/.."
version="1.1.0"
app="build/TandemDesk.app"

swift build -c release --product TandemDesk
binary="$(swift build -c release --show-bin-path)/TandemDesk"

rm -rf "$app"
mkdir -p "$app/Contents/MacOS"
cp "$binary" "$app/Contents/MacOS/TandemDesk"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleExecutable</key><string>TandemDesk</string>
    <key>CFBundleIdentifier</key><string>app.tandemdesk</string>
    <key>CFBundleName</key><string>TandemDesk</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>$version</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSLocalNetworkUsageDescription</key><string>Connects to your PC over the local network to play its audio and control it.</string>
</dict>
</plist>
PLIST
codesign --force --sign - "$app"
echo "Built $PWD/$app"
