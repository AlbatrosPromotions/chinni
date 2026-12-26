#!/bin/zsh
# Vaqtincha: GitHub'ning bir martalik Mac'ida oʻrnatish oynasidan ochishni va yangilanishni yurgizadi.
[[ -n ${GITHUB_ACTIONS:-} && $HOME == /Users/runner ]] || { echo "faqat GitHub Mac'ida"; exit 1; }
mkdir -p out in/a/Cubeam.app/Contents; sw_vers > out/mac.txt
swiftc -O -o in/place Sources/ChinniCore/InstallWindow.swift .probe/main.swift || exit 1
if [[ $SCENE == place ]]; then
  curl -fsSL -o in/Cubeam.dmg https://github.com/AlbatrosPromotions/chinni/releases/latest/download/Cubeam.dmg
  xattr -w com.apple.quarantine "0083;$(printf %x $(date +%s));Safari;$(uuidgen)" in/Cubeam.dmg; hdiutil attach -quiet in/Cubeam.dmg
  ditto /Volumes/Cubeam/Cubeam.app /Applications/Cubeam.app
  xattr -w com.apple.quarantine "00c3;$(printf %x $(date +%s));Safari;$(uuidgen)" in/Cubeam.dmg; hdiutil detach -quiet -force /Volumes/Cubeam; hdiutil attach -quiet in/Cubeam.dmg
  xattr -rw com.apple.quarantine "00c3;$(printf %x $(date +%s));Safari;$(uuidgen)" /Applications/Cubeam.app
  for a in /Volumes/Cubeam/Cubeam.app /Applications/Cubeam.app; do
    open $a & sleep 12; run=$(ps -axo command= | grep -o '^/.*Cubeam.app/Contents/MacOS/Chinni$' | head -1); echo "opened $a, runs $run"; mount | grep -i transloc; in/place "${run%/Contents/MacOS/Chinni}"; screencapture -x out/${${a:h}:t}.png; pkill -9 -f MacOS/Chinni; sleep 2
  done 2>&1 | tee out/place.txt
  exit 0
fi
swiftc -O -o in/install .probe/install.swift || exit 1
swift -e 'import CryptoKit; import Foundation; let k = Curve25519.Signing.PrivateKey(); try! k.rawRepresentation.base64EncodedString().write(toFile: "in/key", atomically: true, encoding: .utf8); try! k.publicKey.rawRepresentation.base64EncodedString().write(toFile: "in/pub", atomically: true, encoding: .utf8)'
cp Resources/Info.plist in/Info.plist
plutil -replace SUPublicEDKey -string "$(<in/pub)" in/Info.plist; plutil -replace SUFeedURL -string http://127.0.0.1:8017/appcast.xml in/Info.plist
plutil -insert NSAppTransportSecurity -json '{"NSAllowsLocalNetworking":true}' in/Info.plist
make() { KEY_FILE=in/key INFO=in/Info.plist NOTES=docs/releases/0.11.2.txt BASE_URL=http://127.0.0.1:8017 RELEASE_DIR=in/$1 scripts/release.sh $1 }
{ make 0.11.3 && { [[ $SCENE != update ]] || make 0.11.4 } } > out/build.txt 2>&1 || { tail -30 out/build.txt; exit 1; }
[[ $SCENE == update ]] && { python3 -m http.server 8017 --bind 127.0.0.1 --directory in/0.11.4 > out/server.txt 2>&1 & }
if [[ $L == ru ]]; then defaults write -g AppleLanguages -array ru-RU en-US; defaults write -g AppleLocale ru_RU; else defaults write -g AppleLanguages -array en-US; fi
for p in cfprefsd Finder Dock SystemUIServer ControlCenter; do killall $p 2>/dev/null; done; sleep 4
cp in/0.11.3/Cubeam.dmg in/Cubeam.dmg; [[ $SCENE == window ]] && xattr -w com.apple.quarantine "00c3;$(printf %x $(date +%s));Safari;$(uuidgen)" in/Cubeam.dmg; hdiutil attach in/Cubeam.dmg > /dev/null; sleep 3
in/install 2>&1 | tee out/stdout.txt
sips -Z 1600 out/*.png > /dev/null 2>&1
exit 0
