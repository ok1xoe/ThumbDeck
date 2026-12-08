#!/bin/zsh
# Builds ThumbDeck.app, installs it to /Applications and creates build/ThumbDeck.dmg.
set -euo pipefail
cd "$(dirname "$0")"

# Universal binary: Apple silicon + Intel.
swift build -c release --arch arm64 --arch x86_64
APP=build/ThumbDeck.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/ThumbDeck" "$APP/Contents/MacOS/ThumbDeck"
# App icon (Resources/AppIcon-1024.png, drawn by scripts/make-icon.swift) -> AppIcon.icns
ICONSET=build/AppIcon.iconset
rm -rf "$ICONSET"; mkdir -p "$ICONSET"
for s in 16 32 128 256 512; do
    sips -z $s $s Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) Resources/AppIcon-1024.png --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"
# Built-in interface languages (more can be added by the user, see README).
cp -R Languages "$APP/Contents/Resources/Languages"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>cz.ok1xoe.ThumbDeck</string>
    <key>CFBundleName</key><string>ThumbDeck</string>
    <key>CFBundleExecutable</key><string>ThumbDeck</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>en</string>
    <key>LSMinimumSystemVersion</key><string>13.0</string>
    <key>LSUIElement</key><true/>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
    <key>NSHumanReadableCopyright</key><string>© 2026 Tomáš Kaplan, OK1XOE · GPL-3.0</string>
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
