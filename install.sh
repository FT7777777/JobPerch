#!/bin/bash
# One-line installer for WFH Scout:
#   curl -fsSL https://raw.githubusercontent.com/FT7777777/WFH-Scout/main/install.sh | bash
set -euo pipefail
REPO="${WFH_REPO:-FT7777777/WFH-Scout}"
URL="https://raw.githubusercontent.com/$REPO/main/dist/WFHScout.zip"
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
echo "Downloading WFH Scout…"
curl -fsSL "$URL" -o "$TMP/app.zip"
/usr/bin/ditto -x -k "$TMP/app.zip" "$TMP/x"
# Quit any running copy (including the older "Remote Job Finder").
pkill -f "WFH Scout.app/Contents/MacOS/WFHScout" 2>/dev/null || true
pkill -f "Remote Job Finder.app/Contents/MacOS/RemoteJobFinder" 2>/dev/null || true
sleep 1
DEST="/Applications"
if [ ! -w "$DEST" ]; then DEST="$HOME/Applications"; mkdir -p "$DEST"; fi
rm -rf "$DEST/WFH Scout.app"
mv "$TMP/x/WFH Scout.app" "$DEST/"
/usr/bin/xattr -cr "$DEST/WFH Scout.app" 2>/dev/null || true
# Remove the old app; its saved companies and settings move to WFH Scout automatically.
for OLD in "/Applications/Remote Job Finder.app" "$HOME/Applications/Remote Job Finder.app"; do
  [ -d "$OLD" ] && rm -rf "$OLD" && echo "Removed the old Remote Job Finder app (your data is kept)."
done
echo "Installed WFH Scout in $DEST. Opening it now…"
open "$DEST/WFH Scout.app"
