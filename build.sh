#!/bin/sh
# Builds Constellations.app and installs it in /Applications, where Spotlight finds it.
set -eu
cd "$(dirname "$0")"
swift build -c release
APP=.build/Constellations.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/Constellations "$APP/Contents/MacOS/"
cp icon/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Constellations</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>local.constellation.lyrics</string>
<key>CFBundleName</key><string>Constellations</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Constellations reads what Spotify is playing to draw its lyrics.</string>
<key>NSAudioCaptureUsageDescription</key><string>Constellations listens to what is playing to make words grow on beat drops. Nothing is recorded.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
ditto "$APP" /Applications/Constellations.app
echo "Installed /Applications/Constellations.app"
