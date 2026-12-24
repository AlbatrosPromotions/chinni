#!/bin/zsh
# Builds dist/Chinni.app. Pass --universal to include Intel Macs.
# OUT=folder, INFO=plist and CONFIG=debug let the update test build throwaway copies.
set -euo pipefail
cd "${0:A:h}/.."
VERSION="${VERSION:-0.3.0}"
flags=(-c "${CONFIG:-release}")
[[ "${1:-}" == "--universal" ]] && flags+=(--arch arm64 --arch x86_64)
swift build "${flags[@]}" --product Chinni
products="$(swift build "${flags[@]}" --show-bin-path)"

app="${OUT:-dist}/Chinni.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$products/Chinni" "$app/Contents/MacOS/Chinni"
cp -R Resources/Chinni.icns Resources/Fonts Resources/uz.lproj "$app/Contents/Resources/"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
sed "s/@VERSION@/$VERSION/" "${INFO:-Resources/Info.plist}" > "$app/Contents/Info.plist"

# The app is not sandboxed, so Sparkle needs neither its XPC services nor its headers.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
ditto "$products/Sparkle.framework" "$sparkle"
rm -rf "$sparkle"/{XPCServices,Headers,PrivateHeaders,Modules} "$sparkle"/Versions/B/{XPCServices,Headers,PrivateHeaders,Modules}

# Without a Developer ID the signature is local only: other Macs will ask to confirm the first launch.
# The hardened runtime then has to stay off, because it refuses frameworks that carry no team.
identity="${CHINNI_SIGN_IDENTITY:--}"
sign=(codesign --force --sign "$identity")
[[ "$identity" == "Developer ID"* ]] && sign+=(--options runtime --timestamp)
"${sign[@]}" "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app"
"${sign[@]}" "$sparkle"
"${sign[@]}" "$app"
codesign --verify --strict --deep "$app"
du -sh "$app"
