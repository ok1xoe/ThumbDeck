#!/bin/zsh
# Builds ThumbDeck.app, installs it to /Applications and creates build/ThumbDeck.dmg.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release
APP=build/ThumbDeck.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/release/ThumbDeck "$APP/Contents/MacOS/ThumbDeck"
# Built-in interface languages (more can be added by the user, see README).
cp -R Languages "$APP/Contents/Resources/Languages"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>dev.ok1xoe.ThumbDeck</string>
    <key>CFBundleName</key><string>ThumbDeck</string>
    <key>CFBundleExecutable</key><string>ThumbDeck</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
# A stable signature (Apple Development) keeps the Accessibility permission across rebuilds.
# Without such a certificate the app is signed ad-hoc and the permission has to be granted again after every build.
IDENTITY=$(security find-identity -v -p codesigning | awk -F'"' '/Apple Development/ {print $2; exit}')
if [[ -n "$IDENTITY" ]]; then
    codesign --force --options runtime --sign "$IDENTITY" "$APP"
else
    codesign --force --sign - "$APP"
fi

pkill -x ThumbDeck || true
pkill -x MouseApp || true   # former working name
rm -rf /Applications/MouseApp.app ~/Applications/MouseApp.app
rm -rf ~/Applications/ThumbDeck.app /Applications/ThumbDeck.app
cp -R "$APP" /Applications/
echo "Installed: /Applications/ThumbDeck.app"

# Installer disk image (app + link to /Applications)
DMG_DIR=build/dmg
rm -rf "$DMG_DIR" build/ThumbDeck.dmg
mkdir -p "$DMG_DIR"
cp -R "$APP" "$DMG_DIR/"
ln -s /Applications "$DMG_DIR/Applications"
hdiutil create -volname "ThumbDeck" -srcfolder "$DMG_DIR" -ov -format UDZO build/ThumbDeck.dmg >/dev/null
rm -rf "$DMG_DIR"
echo "DMG: $(pwd)/build/ThumbDeck.dmg"
