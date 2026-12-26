#!/bin/zsh
# Builds dist/Cubeam.app, for Apple silicon only. The programs in it are still called Chinni: launchd, the menu bar and old copies know them by that name.
# OUT=folder, INFO=plist and CONFIG=debug let the update test build throwaway copies.
set -euo pipefail
cd "${0:A:h}/.."
VERSION="${VERSION:-0.11.2}"
flags=(-c "${CONFIG:-release}" --arch arm64)
swift build "${flags[@]}" --product Chinni
products="$(swift build "${flags[@]}" --show-bin-path)"

app="${OUT:-dist}/Cubeam.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp "$products/Chinni" "$app/Contents/MacOS/Chinni"
cp -R Resources/Cubeam.icns Resources/Assets.car Resources/Music/Cubeam.m4a Resources/{uz,ru,en}.lproj "$app/Contents/Resources/"
cp .build/artifacts/sparkle/Sparkle/LICENSE "$app/Contents/Resources/Sparkle-LICENSE.txt"
sed "s/@VERSION@/$VERSION/" "${INFO:-Resources/Info.plist}" > "$app/Contents/Info.plist"
# macOS brings an ordinary app forward before its first line runs, and a test copy must never come forward (`StayBehind`).
if [[ "${CONFIG:-release}" == debug && -z "${CHINNI_FRONT:-}" ]]; then plutil -replace LSBackgroundOnly -bool YES "$app/Contents/Info.plist"; fi
# The daily look at the disk. launchd learns of it only when the person turns it on.
id="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
mkdir -p "$app/Contents/Library/LaunchAgents"
sed "s/@ID@/$id/" Resources/watch.plist > "$app/Contents/Library/LaunchAgents/$id.watch.plist"
plutil -lint -s "$app/Contents/Library/LaunchAgents/$id.watch.plist"

# The menu bar app: the same program in a small bundle of its own, so that it can stay when the main app is closed.
menu="$app/Contents/Library/LoginItems/ChinniMenu.app"
mkdir -p "$menu/Contents/MacOS"
cp "$products/Chinni" "$menu/Contents/MacOS/ChinniMenu"
sed -e "s/@ID@/$id/" -e "s/@VERSION@/$VERSION/" Resources/menu.plist > "$menu/Contents/Info.plist"
if [[ "${CONFIG:-release}" == debug && -z "${CHINNI_FRONT:-}" ]]; then plutil -replace LSBackgroundOnly -bool YES "$menu/Contents/Info.plist"; fi
plutil -lint -s "$menu/Contents/Info.plist"

# The app is not sandboxed, so Sparkle needs neither its XPC services nor its headers.
sparkle="$app/Contents/Frameworks/Sparkle.framework"
ditto "$products/Sparkle.framework" "$sparkle"
rm -rf "$sparkle"/{XPCServices,Headers,PrivateHeaders,Modules} "$sparkle"/Versions/B/{XPCServices,Headers,PrivateHeaders,Modules}

# It comes for both processors, and half of it would never run.
for f in "$sparkle"/Versions/B/{Sparkle,Autoupdate,Updater.app/Contents/MacOS/Updater}; do lipo "$f" -thin arm64 -output "$f"; done

# Signs with the Developer ID in this Mac's keychain when there is exactly one, else locally (as test copies are).
# With a local signature other Macs ask to confirm the first launch, and the hardened runtime
# has to stay off, because it refuses frameworks that carry no team.
identity="${CHINNI_SIGN_IDENTITY:-}"
if [[ -z "$identity" ]]; then
  found=("${(@f)$(security find-identity -v -p codesigning | sed -n 's/.*"\(Developer ID Application: .*\)"/\1/p')}")
  [[ "${CONFIG:-release}" == release && ${#found} == 1 && -n "$found[1]" ]] && identity="$found[1]" || identity=-
fi
sign=(codesign --force --sign "$identity")
[[ "$identity" == "Developer ID"* ]] && sign+=(--options runtime --timestamp)
"${sign[@]}" "$sparkle/Versions/B/Autoupdate" "$sparkle/Versions/B/Updater.app"
"${sign[@]}" "$sparkle"
"${sign[@]}" "$menu"
"${sign[@]}" "$app"
codesign --verify --strict --deep "$app"
du -sh "$app"
