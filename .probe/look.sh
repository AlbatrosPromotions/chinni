#!/bin/zsh
# Vaqtincha: chiqqan DMG ni begona Mac'da brauzerdan tushgandek ochadi, sudrab oʻrnatadi, birinchi marta ishga tushiradi.
set -x
mkdir -p out in; log=out/log.txt; sw_vers > $log
sudo spctl --global-enable; { spctl --status; csrutil status } >> $log 2>&1
say() { print -r -- "== $*" >> $log }
shot() { screencapture -x "out/$1.png" }
windows() { osascript -e 'tell application "System Events" to get {name, name of every window} of (every process whose visible is true)' >> $log 2>&1 & sleep 6 }
press() { osascript -e 'tell application "System Events" to tell process "CoreServicesUIAgent"' -e 'set t to value of every static text of window 1' -e 'set b to name of every button of window 1' -e "try" -e "click button \"$1\" of window 1" -e "end try" -e 'return {t, b}' -e 'end tell' >> $log 2>&1 & sleep 8 }
mark() { xattr -w com.apple.quarantine "0083;$(printf %x $(date +%s));Safari;$(uuidgen)" "$1" }

curl -fsSL -o in/Cubeam.dmg https://github.com/AlbatrosPromotions/chinni/releases/latest/download/Cubeam.dmg || exit 1
shasum -a 256 in/Cubeam.dmg >> $log; codesign -dv in/Cubeam.dmg >> $log 2>&1
mark in/Cubeam.dmg
say dmg; open in/Cubeam.dmg & sleep 12; shot 1-dmg; windows
swiftc -o in/drag .probe/drag.swift; in/drag; sleep 10; shot 2-dropped
say installed; { ls -ld /Applications/Cubeam.app; xattr -l /Applications/Cubeam.app; spctl -a -vv /Applications/Cubeam.app } >> $log 2>&1
osascript -e 'tell application "Finder" to close every window' & sleep 2
say first launch; open /Applications/Cubeam.app & sleep 12; shot 3-first-open; press Open; shot 4-after-open
sleep 10; shot 5-running; pgrep -fl /Applications/Cubeam.app >> $log; windows
pkill -f /Applications/Cubeam.app; sleep 2
# Solishtirish uchun: Apple tekshirmagan ilova shu Mac'da toʻxtatiladimi?
say control; ditto /Applications/Cubeam.app /Applications/Control.app; codesign --force --deep -s - /Applications/Control.app >> $log 2>&1
xattr -cr /Applications/Control.app; mark /Applications/Control.app; spctl -a -vv /Applications/Control.app >> $log 2>&1
open /Applications/Control.app & sleep 12; shot 6-control; press None; pgrep -fl /Applications/Control.app >> $log || say control did not run
exit 0
