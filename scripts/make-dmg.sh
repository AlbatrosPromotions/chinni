#!/bin/zsh
# Packs the app into the disk image people download first: a decorated window in which Cubeam is dragged into Applications.
#   scripts/make-dmg.sh dist/Cubeam.app dist/Cubeam.dmg
# Updates do not use it, the app itself reads the zip. Nothing opens on the screen here.
set -euo pipefail
cd "${0:A:h}/.."
app="${1:?app}"; dmg="${2:?dmg}"
work="$(mktemp -d)"; disk=""
trap '[[ -z "$disk" ]] || hdiutil detach -quiet -force "$disk"; rm -rf "$work"' EXIT

mkdir -p "$work/in/.background"
ditto "$app" "$work/in/Cubeam.app"
ln -s /Applications "$work/in/Applications"
cp "${PICTURE:-Resources/dmg.tiff}" "$work/in/.background/dmg.tiff"
cp Resources/Cubeam.icns "$work/in/.VolumeIcon.icns"

# Mac OS Extended: Finder keeps a window's picture there most reliably.
size=$(( $(du -sm "$work/in" | cut -f1) + 20 ))
hdiutil create -quiet -srcfolder "$work/in" -volname Cubeam -fs HFS+ -format UDRW -size "${size}m" "$work/open.dmg"
mount="$(hdiutil attach -nobrowse -noautoopen -noverify -plist "$work/open.dmg" | plutil -convert json -o - - \
  | /usr/bin/python3 -c 'import json,sys; print(next(e["dev-entry"]+"\t"+e["mount-point"] for e in json.load(sys.stdin)["system-entities"] if "mount-point" in e))')"
disk="${mount%%$'\t'*}"; volume="${mount#*$'\t'}"
/usr/bin/python3 scripts/dmg-layout.py "$volume" .background/dmg.tiff ${=LAYOUT:-640 400 128 13 Cubeam.app=170,200 Applications=470,200}
# "This volume has its own icon."
xattr -wx com.apple.FinderInfo "0000000000000000040000000000000000000000000000000000000000000000" "$volume"
rm -rf "$volume/.fseventsd" "$volume/.Trashes"
sync
hdiutil detach -quiet "$disk"; disk=""
rm -f "$dmg"
hdiutil convert -quiet "$work/open.dmg" -format ULMO -o "$dmg"
hdiutil verify -quiet "$dmg"
ls -lh "$dmg"
