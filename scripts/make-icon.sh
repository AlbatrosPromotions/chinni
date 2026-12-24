#!/bin/zsh
# Draws the icon with the app's own plate and packs it into Resources/Chinni.icns.
set -euo pipefail
cd "${0:A:h}/.."
swift build --product Chinni
work=$(mktemp -d)
"$(swift build --show-bin-path)/Chinni" --icon "$work/icon.png"
mkdir "$work/Chinni.iconset"
for s in 16 32 128 256 512; do
  sips -z $s $s "$work/icon.png" --out "$work/Chinni.iconset/icon_${s}x${s}.png" >/dev/null
  sips -z $((s*2)) $((s*2)) "$work/icon.png" --out "$work/Chinni.iconset/icon_${s}x${s}@2x.png" >/dev/null
done
mkdir -p Resources
iconutil -c icns "$work/Chinni.iconset" -o Resources/Chinni.icns
cp "$work/icon.png" Resources/icon.png
rm -r "$work"
