#!/bin/sh
# ./build.sh      builds the app and installs it in /Applications, where Spotlight finds it.
# ./build.sh dmg  makes .build/Constellations.dmg for Apple silicon and Intel, for a GitHub release.
set -eu
cd "$(dirname "$0")"
APP=.build/Constellations.app
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
if [ "${1:-}" = dmg ]; then
    for arch in arm64 x86_64; do swift build -c release --triple $arch-apple-macosx14.0; done
    lipo -create .build/arm64-apple-macosx/release/Constellations .build/x86_64-apple-macosx/release/Constellations \
        -output "$APP/Contents/MacOS/Constellations"
else
    swift build -c release
    cp .build/release/Constellations "$APP/Contents/MacOS/"
fi
cp icon/AppIcon.icns "$APP/Contents/Resources/"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>Constellations</string>
<key>CFBundleIconFile</key><string>AppIcon</string>
<key>CFBundleIdentifier</key><string>local.constellation.lyrics</string>
<key>CFBundleName</key><string>Constellations</string>
<key>CFBundleShortVersionString</key><string>1.0.0</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>LSMinimumSystemVersion</key><string>14.0</string>
<key>LSUIElement</key><true/>
<key>NSAppleEventsUsageDescription</key><string>Constellations reads what Spotify is playing to draw its lyrics.</string>
<key>NSAudioCaptureUsageDescription</key><string>Constellations listens to what is playing to make words grow on beat drops. Nothing is recorded.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
if [ "${1:-}" = dmg ]; then
    rm -rf .build/dmg
    mkdir -p .build/dmg
    ditto "$APP" .build/dmg/Constellations.app
    ln -s /Applications .build/dmg/Applications
    hdiutil create -quiet -volname Constellations -srcfolder .build/dmg -ov -format UDZO .build/Constellations.dmg
    echo "Made $(pwd)/.build/Constellations.dmg"
else
    ditto "$APP" /Applications/Constellations.app
    echo "Installed /Applications/Constellations.app"
fi
