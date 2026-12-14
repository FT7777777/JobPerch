#!/bin/bash
# Builds "WFH Scout.app" (universal: Apple silicon + Intel), the update zip and dist/latest.json.
# Usage: scripts/build.sh 1.1.0 "What's new" FT7777777/WFH-Scout
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${1:?version}"; NOTES="${2:-}"; REPO="${3:-FT7777777/WFH-Scout}"
BUILD=$(mktemp -d)
LDF="-s -w -X main.Version=$VERSION -X main.DefaultRepo=$REPO"
CGO_ENABLED=0 GOOS=darwin GOARCH=arm64 go build -trimpath -ldflags="$LDF" -o "$BUILD/arm64" .
CGO_ENABLED=0 GOOS=darwin GOARCH=amd64 go build -trimpath -ldflags="$LDF" -o "$BUILD/amd64" .
APP="$BUILD/WFH Scout.app/Contents"
mkdir -p "$APP/MacOS" "$APP/Resources"
python3 scripts/fatmacho.py "$APP/MacOS/WFHScout" "$BUILD/amd64" "$BUILD/arm64"
chmod 755 "$APP/MacOS/WFHScout"
cp assets/AppIcon.icns "$APP/Resources/AppIcon.icns"
printf 'APPL????' > "$APP/PkgInfo"
cat > "$APP/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
 <key>CFBundleName</key><string>WFH Scout</string>
 <key>CFBundleDisplayName</key><string>WFH Scout</string>
 <key>CFBundleIdentifier</key><string>com.fahad.wfhscout</string>
 <key>CFBundleVersion</key><string>$VERSION</string>
 <key>CFBundleShortVersionString</key><string>$VERSION</string>
 <key>CFBundlePackageType</key><string>APPL</string>
 <key>CFBundleExecutable</key><string>WFHScout</string>
 <key>CFBundleIconFile</key><string>AppIcon</string>
 <key>LSMinimumSystemVersion</key><string>11.0</string>
 <key>NSHighResolutionCapable</key><true/>
 <key>NSSupportsAutomaticGraphicsSwitching</key><true/>
 <key>LSApplicationCategoryType</key><string>public.app-category.productivity</string>
 <key>NSHumanReadableCopyright</key><string>Free and open source. github.com/FT7777777/WFH-Scout</string>
 <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict></plist>
PLIST
mkdir -p dist
rm -f dist/WFHScout.zip
(cd "$BUILD" && zip -qry "$OLDPWD/dist/WFHScout.zip" "WFH Scout.app")
# Disk image (.dmg) for first-time installs: the app, a shortcut to Applications and instructions.
DMGSRC="$BUILD/dmg"
mkdir -p "$DMGSRC"
cp -R "$BUILD/WFH Scout.app" "$DMGSRC/"
ln -s /Applications "$DMGSRC/Applications"
cp assets/first-open.txt "$DMGSRC/If macOS won't open WFH Scout.txt"
rm -f dist/WFHScout.dmg
python3 scripts/mkdmg.py dist/WFHScout.dmg "WFH Scout" "$DMGSRC"
SHA=$(sha256sum dist/WFHScout.zip | cut -d' ' -f1)
URL=""
[ -n "$REPO" ] && URL="https://raw.githubusercontent.com/$REPO/main/dist/WFHScout.zip"
python3 - "$VERSION" "$NOTES" "$URL" "$SHA" > dist/latest.json <<'PY'
import json, sys
v, notes, url, sha = sys.argv[1:5]
dmg = url.replace("WFHScout.zip", "WFHScout.dmg") if url else ""
print(json.dumps({"version": v, "notes": notes, "url": url, "sha256": sha, "dmg": dmg}, indent=1))
PY
rm -rf "$BUILD"
echo "Built version $VERSION -> dist/WFHScout.zip ($SHA)"

# Add this version to CHANGELOG.md (once).
python3 - "$VERSION" "$NOTES" <<'PY'
import sys, datetime, re
v, notes = sys.argv[1], sys.argv[2]
p = "CHANGELOG.md"
s = open(p).read()
if f"## {v} " not in s:
    marker = "<!-- new versions are added below this line by scripts/build.sh -->"
    items = "\n".join("- " + x.strip() for x in re.split(r"(?<=\.)\s+", notes) if x.strip())
    entry = f"\n\n## {v} — {datetime.date.today():%b %-d, %Y}\n{items}"
    s = s.replace(marker, marker + entry, 1)
    open(p, "w").write(s)
PY
