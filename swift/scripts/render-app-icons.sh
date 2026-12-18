#!/usr/bin/env bash
set -euo pipefail

# Mac uses a transparent inset. iPhone and iPad need a full-bleed opaque square.
root="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
source_svg="$root/swift/Assets/JobPerchIcon.svg"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
inkscape "$source_svg" --export-filename="$work/mac.png"
sed 's/x="92" y="96" width="840" height="832" rx="186"/x="0" y="0" width="1024" height="1024"/g' \
  "$source_svg" > "$work/mobile.svg"
inkscape "$work/mobile.svg" --export-filename="$work/mobile.png"
cp "$work/mac.png" "$root/swift/Assets/AppIcon-1024.png"
magick "$work/mobile.png" -alpha off PNG24:"$root/mobile/Assets.xcassets/AppIcon.appiconset/AppIcon.png"
