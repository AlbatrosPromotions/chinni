#!/bin/zsh
# On a clean Mac of GitHub: installs apps, runs each, and writes down what each of them left. Never for a person's own Mac.
set -uo pipefail
[[ -n ${GITHUB_ACTIONS:-} ]] || { echo "only on a throwaway Mac"; exit 1; }
out=$1; shift; mkdir -p $out; now=/tmp/now; echo system > $now
export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ENV_HINTS=1
iz=.build/release/izchi here=${0:h}
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; } # macOS has no "timeout"
places() { print -l /Applications/*.app(N) /Applications/*/*.app(N) ~/Applications/*.app(N) | sort; }
$iz read $out/before.json
(sudo eslogger create rename close exec 2>$out/es.err | python3 $here/watch.py $out/gold.json $now) &
sleep 3
print -l "$@" > $out/casks.txt
typeset -A apps
start() { # Opened by its place, with the mark a person leaves by pressing "Open" on macOS's question.
  local a=$1; local q=$(xattr -p com.apple.quarantine "$a" 2>/dev/null); [[ -n $q ]] && xattr -w com.apple.quarantine "01c1;${q#*;}" "$a"
  open -g "$a" 2>&1 | head -2; }
stop() { local a=$1 id=$(defaults read "$1/Contents/Info" CFBundleIdentifier 2>/dev/null)
  [[ -n $id ]] && limit 6 osascript -e "tell application id \"$id\" to quit" >/dev/null 2>&1; sleep 2
  pkill -TERM -f "^$a/" ; sleep 1; pkill -KILL -f "^$a/"; true; }
for c in "$@"; do
  before=$(places)
  echo "install:$c" > $now; limit 420 brew install --cask $c > $out/brew-$c.txt 2>&1 || { echo "FAILED $c: $(tail -2 $out/brew-$c.txt | tr '\n' ' ')"; }
  brew info --cask --json=v2 $c > $out/cask-$c.json 2>/dev/null
  for a in ${(f)"$(comm -13 <(print -r -- "$before") <(places))"}; do
    apps[$a]=$c; echo "$a" > $now; date "+%T start $a"; start "$a"; sleep 22; ps -axo command | grep -c "^$a/" ; stop "$a"; echo system > $now; sleep 2
  done
done
echo "--- a second time, all of them, several at once"
for a in ${(ko)apps}; do echo "$a" > $now; start "$a"; sleep 7; done
sleep 10; echo system > $now
for a in ${(ko)apps}; do stop "$a"; done
sleep 3
sudo pkill -INT eslogger; sleep 6
for a in ${(ko)apps}; do print -r -- "$apps[$a]	$a"; done > $out/apps.tsv
$iz read $out/after.json; $iz old > $out/old.json
brew install --cask pearcleaner > /dev/null 2>&1
for a in ${(ko)apps}; do echo "=== $a"; limit 60 /Applications/Pearcleaner.app/Contents/MacOS/Pearcleaner list "$a" 2>&1; done > $out/pear.txt
sudo sqlite3 -readonly /var/db/SystemPolicyConfiguration/ExecPolicy ".mode tabs" "select * from provenance_tracking;" > $out/marks.tsv 2>&1
ls -la $out; cat $out/apps.tsv
