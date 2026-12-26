#!/bin/zsh
# On a GitHub Mac only: it opens windows.
[[ "${GITHUB_ACTIONS:-}" == true ]] || { echo "not here"; exit 1; }
set -x
mkdir -p out in; sw_vers
curl -fsSL -o in/Cubeam.zip https://github.com/AlbatrosPromotions/chinni/releases/download/v0.10.0/Cubeam.zip
ditto -x -k in/Cubeam.zip in
for tiff in .probe/*.tiff; do
  name="${${tiff:t}%.tiff}"
  PICTURE="$tiff" scripts/make-dmg.sh in/Cubeam.app "out/$name.dmg" || exit 1
done
system_profiler SPDisplaysDataType | grep -i -E "resolution|retina"
for look in light dark; do
  [[ $look == dark ]] && on=true || on=false
  osascript -e "tell application \"System Events\" to tell appearance preferences to set dark mode to $on"
  sleep 3
  for dmg in out/*.dmg; do
    name="${${dmg:t}%.dmg}"
    # As a browser leaves it.
    xattr -w com.apple.quarantine "0083;$(printf %x $(date +%s));Safari;$(uuidgen)" "$dmg"
    open "$dmg"; sleep 9
    osascript -e 'tell application "Finder" to get {name, bounds} of every window' | tee -a "out/windows.txt"
    screencapture -x "out/$name-$look.png"
    ls -la /Volumes/Cubeam >> out/windows.txt
    osascript -e 'tell application "Finder" to close every window'
    hdiutil detach /Volumes/Cubeam -force; sleep 2
  done
done
rm -f out/*.dmg
