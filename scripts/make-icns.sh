#!/bin/zsh
# Regenerates Resources/AppIcon.icns and Resources/icon.png from scripts/make-icon.swift
set -euo pipefail
cd "$(dirname "$0")/.."
TMP=$(mktemp -d); SET="$TMP/AppIcon.iconset"; mkdir "$SET"
for sz in 16 32 128 256 512; do
  swift scripts/make-icon.swift "$SET/icon_${sz}x${sz}.png" $sz
  swift scripts/make-icon.swift "$SET/icon_${sz}x${sz}@2x.png" $((sz*2))
done
iconutil -c icns "$SET" -o Resources/AppIcon.icns
cp "$SET/icon_512x512@2x.png" Resources/icon.png
rm -rf "$TMP"
echo "Wrote Resources/AppIcon.icns"
