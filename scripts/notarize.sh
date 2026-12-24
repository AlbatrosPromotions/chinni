#!/bin/zsh
# Has Apple check a signed app, then puts Apple's approval inside it, so other Macs open it without a warning.
#   scripts/notarize.sh dist/Chinni.app
# Uses the Apple account signed in to Xcode; no password or key is needed here. The app at the path is replaced.
set -euo pipefail
app="${1:?app}"
team="$(codesign -dv "$app" 2>&1 | sed -n 's/^TeamIdentifier=//p')"
[[ "$team" == ?????????? ]] || { echo "sign with a Developer ID first"; exit 1; }
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
archive="$work/Chinni.xcarchive"
mkdir -p "$archive/Products/Applications"
ditto "$app" "$archive/Products/Applications/Chinni.app"
value() { plutil -extract "$1" raw "$app/Contents/Info.plist"; }
cat > "$archive/Info.plist" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>ArchiveVersion</key><integer>2</integer>
  <key>CreationDate</key><date>$(date -u +%Y-%m-%dT%H:%M:%SZ)</date>
  <key>Name</key><string>Chinni</string>
  <key>SchemeName</key><string>Chinni</string>
  <key>ApplicationProperties</key><dict>
    <key>ApplicationPath</key><string>Applications/Chinni.app</string>
    <key>CFBundleIdentifier</key><string>$(value CFBundleIdentifier)</string>
    <key>CFBundleShortVersionString</key><string>$(value CFBundleShortVersionString)</string>
    <key>CFBundleVersion</key><string>$(value CFBundleVersion)</string>
    <key>SigningIdentity</key><string>Developer ID Application</string>
    <key>Team</key><string>$team</string>
  </dict>
</dict></plist>
XML
cat > "$work/options.plist" <<XML
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>developer-id</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$team</string>
  <key>signingStyle</key><string>manual</string>
  <key>signingCertificate</key><string>Developer ID Application</string>
</dict></plist>
XML
xcodebuild -exportArchive -archivePath "$archive" -exportOptionsPlist "$work/options.plist" -exportPath "$work/sent" > "$work/log" 2>&1 \
  || { grep -E "error|FAILED" "$work/log"; exit 1; }
# Usually ready in a few minutes; gives up after about ten.
for i in {1..20}; do
  if xcodebuild -exportNotarizedApp -archivePath "$archive" -exportPath "$work/out" > "$work/log" 2>&1; then
    xcrun stapler validate -q "$work/out/Chinni.app"
    rm -rf "$app"; ditto "$work/out/Chinni.app" "$app"
    spctl -a -vv "$app" 2>&1 | head -2
    exit 0
  fi
  sleep 30
done
tail -5 "$work/log"; exit 1
