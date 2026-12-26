#!/bin/zsh
# On a GitHub Mac only: it opens windows.
[[ "${GITHUB_ACTIONS:-}" == true ]] || { echo "not here"; exit 1; }
set -x
mkdir -p out in; sw_vers; log=out/log.txt; sw_vers > $log
spctl --status >> $log 2>&1; sudo spctl --global-enable >> $log 2>&1; spctl --status >> $log 2>&1
curl -fsSL -o in/Cubeam.zip https://github.com/AlbatrosPromotions/chinni/releases/download/v0.10.0/Cubeam.zip
ditto -x -k in/Cubeam.zip in
scripts/make-dmg.sh in/Cubeam.app in/Cubeam.dmg || exit 1
# As a browser leaves it.
xattr -w com.apple.quarantine "0083;$(printf %x $(date +%s));Safari;$(uuidgen)" in/Cubeam.dmg
for look in light dark; do
  [[ $look == dark ]] && on=true || on=false
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $on"
  sleep 3; open in/Cubeam.dmg; sleep 9
  osascript -e 'tell application "Finder" to get {name, bounds} of every window' >> $log
  screencapture -x "out/$look.png"
  if [[ $look == light ]]; then
    ls -ld /Applications >> $log; id >> $log; swiftc -o in/drag .probe/drag.swift; in/drag >> $log 2>&1; sleep 2; screencapture -x out/dropped.png; sleep 6
    ls -ld /Applications/Cubeam.app >> $log 2>&1
    xattr -l /Applications/Cubeam.app >> $log; spctl -a -vv /Applications/Cubeam.app >> $log 2>&1
    open /Applications/Cubeam.app >> $log 2>&1; sleep 12; screencapture -x out/first-open.png
    pkill -x CoreServicesUIAgent; pkill -x Chinni; sleep 1
  fi
  osascript -e 'tell application "Finder" to close every window'
  hdiutil detach /Volumes/Cubeam -force; sleep 2
done
exit 0
