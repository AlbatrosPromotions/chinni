#!/bin/zsh
# Packs the logo for the app: Resources/Cubeam.icns for macOS 15, whose two smallest sizes are drawn apart,
# and Resources/Assets.car for macOS 26 and later, which turns the layers of Cubeam.icon dark, clear or tinted by itself.
# Run it after a change in Resources/Cubeam.iconset or Resources/Cubeam.icon. Needs Xcode.
set -euo pipefail
cd "${0:A:h}/../Resources"
iconutil -c icns Cubeam.iconset -o Cubeam.icns
work=$(mktemp -d); trap 'rm -rf "$work"' EXIT
xcrun actool Cubeam.icon --compile "$work" --app-icon Cubeam --platform macosx --minimum-deployment-target 15.0 \
  --output-partial-info-plist "$work/part.plist" --output-format human-readable-text --errors --warnings
cp "$work/Assets.car" Assets.car
cp Cubeam.iconset/icon_512x512@2x.png icon.png
ls -l Cubeam.icns Assets.car
