#!/bin/zsh
# Builds Resources/AppIcon.icns from Resources/AppIcon.png (1024x1024, transparent background).
# The artwork is first cleaned up by clean-icon.swift: cropped to its rounded square,
# placed on Apple's icon grid with a crisp continuous corner and a soft shadow.
# Usage: scripts/make-icon.sh
set -euo pipefail
cd "$(dirname "$0")/.."
SET=build/AppIcon.iconset
CLEAN=build/AppIcon-clean.png
rm -rf "$SET" && mkdir -p "$SET"
swift scripts/clean-icon.swift Resources/AppIcon.png "$CLEAN"
for s in 16 32 128 256 512; do
  sips -z $s $s "$CLEAN" --out "$SET/icon_${s}x${s}.png" >/dev/null
  sips -z $((s * 2)) $((s * 2)) "$CLEAN" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
echo "Wrote Resources/AppIcon.icns"
