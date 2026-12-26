#!/bin/zsh
# Vaqtincha: bir marta ishlatiladigan GitHub Mac'ini doʻstning Mac'iga oʻxshatadi, saytdagi tugmadan yuklaydi va yurgizadi.
[[ -n ${GITHUB_ACTIONS:-} && $HOME == /Users/runner ]] || { echo "faqat GitHub Mac'ida"; exit 1; }
mkdir -p out in; { sw_vers; sysctl -n machdep.cpu.brand_string hw.model; csrutil status } > out/mac.txt 2>&1
swiftc -O -o in/friend .probe/friend.swift || exit 1
swiftc -O -o in/control .probe/control.swift || exit 1
if [[ -n ${BUILD:-} ]]; then scripts/build-app.sh > out/build.txt 2>&1 || { tail -30 out/build.txt; exit 1; }; fi
# Dasturchi vositalari yoʻq Mac: faqat shu bir martalik mashinada.
sudo mkdir -p /private/var/hidden/{Applications,home}
for f in /Applications/{Xcode*,Visual\ Studio\ Code,Android\ Studio,Docker}.app(N); do sudo mv "$f" /private/var/hidden/Applications/; done
sudo mv /Library/Developer/CommandLineTools /private/var/hidden/ 2>/dev/null
for d in .npm .yarn .bun .cargo .gradle .android .docker .vscode .cursor .claude .codex .gemini .copilot .ollama .gitconfig go Library/Android Library/pnpm Library/Developer/Xcode Library/Developer/CoreSimulator; do [[ -e ~/$d ]] && sudo mv ~/$d "/private/var/hidden/home/${d//\//_}"; done
mkdir -p /private/var/tmp/oldcaches; mv ~/Library/Caches/* /private/var/tmp/oldcaches/ 2>/dev/null
fill() { mkdir -p "${1:h}"; head -c $2 /dev/urandom > "$1" }
C=~/Library/Caches; fill $C/com.spotify.client/Data/a 62000000 & fill $C/com.tinyspeck.slackmacgap/b 24000000 & fill ~/Library/Logs/OldApp/run.log 7000000 &
fill "$HOME/Movies/Otpusk 2024.mov" 310000000 & fill ~/Downloads/Film.mkv 220000000 & fill ~/Downloads/Telegram.dmg 118000000 &
fill ~/Pictures/IMG_2041.jpg 6000000; cat ~/Pictures/IMG_2041.jpg > "$HOME/Downloads/IMG_2041 (1).jpg"; fill "$HOME/Documents/Договор аренды.docx" 300000; wait
touch -a -m -t 202410010000 "$HOME/Movies/Otpusk 2024.mov"
A=/Applications/Sinov.app/Contents; fill $A/MacOS/Sinov 41000000; chmod +x $A/MacOS/Sinov; plutil -create xml1 $A/Info.plist; plutil -insert CFBundleIdentifier -string com.example.sinov $A/Info.plist; plutil -insert CFBundleExecutable -string Sinov $A/Info.plist; plutil -insert CFBundleName -string Sinov $A/Info.plist
fill ~/Library/Preferences/com.example.sinov.plist 900; fill "$HOME/Library/Application Support/com.example.sinov/data" 5000000
if [[ $L == ru ]]; then defaults write -g AppleLanguages -array ru-RU en-US; defaults write -g AppleLocale ru_RU; else defaults write -g AppleLanguages -array en-US; fi
sudo spctl --global-enable; for p in cfprefsd Finder Dock UserNotificationCenter CoreServicesUIAgent SystemUIServer ControlCenter tccd; do killall $p 2>/dev/null; done; sleep 4
# Aynan saytdagi tugma havolasi.
site=https://albatrospromotions.github.io/chinni/; [[ $L == ru ]] && site+=ru/ || site+=en/
url=$(curl -fsSL $site | grep -oE 'https://[^"]*Cubeam\.dmg' | head -1); echo "button: $url" >> out/mac.txt
curl -fsSL -o in/Cubeam.dmg "$url" || exit 1; shasum -a 256 in/Cubeam.dmg >> out/mac.txt
xattr -w com.apple.quarantine "0083;$(printf %x $(date +%s));Safari;$(uuidgen)" in/Cubeam.dmg
open in/Cubeam.dmg & sleep 9; screencapture -x out/00-dmg.png
in/friend > out/stdout.txt 2>&1
log show --last 12m --style compact --predicate 'process == "tccd" AND eventMessage CONTAINS "uz.chinni" AND eventMessage CONTAINS "AUTHREQ_RESULT"' 2>/dev/null | tail -60 > out/tcc.txt
sips -Z 1600 out/*.png >/dev/null 2>&1
exit 0
