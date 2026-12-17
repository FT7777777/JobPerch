#!/bin/bash
# Assembles JobPerch.app (the program inside keeps its old name, WFHScout, which older copies run to test an update) from the SwiftPM build, signs it ad hoc, and makes the DMG and update zip.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(sed -n 's/.*version = "\(.*\)".*/\1/p' Sources/ScoutCore/Version.swift)
BIN=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)
APP="dist/JobPerch.app"
rm -rf dist && mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/WFHScout" "$APP/Contents/MacOS/WFHScout"
# SwiftPM resources (seed company lists)
for b in "$BIN"/*.bundle; do cp -R "$b" "$APP/Contents/Resources/"; done
# App icon from the 1024 px master
ICONSET=dist/AppIcon.iconset; mkdir -p "$ICONSET"
for sz in 16 32 128 256 512; do
  sips -z $sz $sz Assets/AppIcon-1024.png --out "$ICONSET/icon_${sz}x${sz}.png" >/dev/null
  sips -z $((sz*2)) $((sz*2)) Assets/AppIcon-1024.png --out "$ICONSET/icon_${sz}x${sz}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleName</key><string>JobPerch</string>
  <key>CFBundleDisplayName</key><string>JobPerch</string>
  <key>CFBundleIdentifier</key><string>com.fahad.wfhscout</string>
  <key>CFBundleExecutable</key><string>WFHScout</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>LSMultipleInstancesProhibited</key><true/>
  <key>CFBundleShortVersionString</key><string>$VERSION</string>
  <key>CFBundleVersion</key><string>$VERSION</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
  <key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --deep --sign - "$APP"
"$APP/Contents/MacOS/WFHScout" --self-test
codesign --verify --deep --strict "$APP" && echo "signature ok"
# Update zip (what in-app updates download)
(cd dist && ditto -c -k --keepParent "JobPerch.app" WFHScout.zip)
# DMG with an Applications shortcut
mkdir -p dist/dmg && cp -R "$APP" dist/dmg/ && ln -s /Applications dist/dmg/Applications
hdiutil create -volname "JobPerch" -srcfolder dist/dmg -ov -format UDZO dist/WFHScout.dmg
rm -rf dist/dmg
ls -la dist
