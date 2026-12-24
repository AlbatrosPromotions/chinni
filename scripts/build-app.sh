#!/bin/zsh
# Builds dist/Chinni.app. Pass --universal to include Intel Macs.
set -euo pipefail
cd "${0:A:h}/.."
VERSION=0.2.0
flags=(-c release)
[[ "${1:-}" == "--universal" ]] && flags+=(--arch arm64 --arch x86_64)
swift build "${flags[@]}" --product Chinni
bin="$(swift build "${flags[@]}" --show-bin-path)/Chinni"

app=dist/Chinni.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin" "$app/Contents/MacOS/Chinni"
cp -R Resources/Chinni.icns Resources/Fonts Resources/uz.lproj "$app/Contents/Resources/"
sed "s/@VERSION@/$VERSION/" Resources/Info.plist > "$app/Contents/Info.plist"
# Without a Developer ID the signature is local only: other Macs will ask to confirm the first launch.
codesign --force --sign "${CHINNI_SIGN_IDENTITY:--}" --options runtime "$app"
codesign --verify --strict "$app"
du -sh "$app"
