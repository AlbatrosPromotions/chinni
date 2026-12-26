#!/bin/zsh
# Creates a pretend Mac for trying Chinni safely:
#   scripts/make-sandbox.sh /path && CHINNI_SANDBOX=/path .build/debug/Chinni
set -euo pipefail
root=${1:?folder}; [[ -e $root ]] && { echo "$root already exists"; exit 1; }
h=$root/home; mkdir -p $h/Library/{Caches,Logs,Preferences} $root/Applications $h/Movies $h/Downloads
fill() { mkdir -p "${1:h}"; head -c $2 /dev/urandom > "$1"; }
for a in com.spotify.client:42 com.figma.Desktop:31 com.tinyspeck.slackmacgap:18 com.apple.Safari:9; do fill $h/Library/Caches/${a%:*}/data ${a#*:}000000; done
fill $h/Library/Logs/OldApp/run.txt 6000000
fill $h/Movies/sayohat-2024.mov 160000000; fill $h/Downloads/arxiv.dmg 120000000
touch -a -m -t 202501010000 $h/Movies/sayohat-2024.mov
# A film of the screen, a call, and an installer that came before its app
fill "$h/Desktop/Screen Recording 2026-08-01 at 10.12.40.mov" 130000000; fill "$h/Documents/Zoom/2026-07-10 15.00.02 Dars/video1390451.mp4" 110000000
touch -a -m -t 202608010000 "$h/Desktop/Screen Recording 2026-08-01 at 10.12.40.mov" "$h/Documents/Zoom/2026-07-10 15.00.02 Dars/video1390451.mp4"
fill $h/Downloads/Eskiz-2.1.dmg 105000000; xattr -w com.apple.quarantine "0083;00000000;Safari;" $h/Downloads/Eskiz-2.1.dmg
# Everyday files, for search
fill "$h/Documents/Shartnoma Akmal 2026.docx" 300000; fill "$h/Documents/shartnoma eski.pdf" 1200000; fill "$h/Documents/Договор аренды.docx" 200000; fill "$h/Documents/Diplom ishi.docx" 4000000
fill "$h/Documents/hisobot-noyabr.xlsx" 500000; fill "$h/Documents/Ҳисобот 2025.xlsx" 900000; fill "$h/Pictures/Tugʻilgan kun.jpg" 5000000; fill "$h/Desktop/Screenshot 2026-12-23.png" 1000000
touch -a -m -t 202503010000 "$h/Documents/shartnoma eski.pdf" "$h/Documents/Diplom ishi.docx" "$h/Documents/Ҳисобот 2025.xlsx"
# The same file kept twice (cat, because cp would make a clone that takes no space)
mkdir -p "$h/Pictures/Samarqand 2025"; cat "$h/Pictures/Tugʻilgan kun.jpg" > "$h/Downloads/Tugʻilgan kun (1).jpg"; cat "$h/Pictures/Tugʻilgan kun.jpg" > "$h/Pictures/Samarqand 2025/IMG_2041.jpg"
cat "$h/Documents/Diplom ishi.docx" > "$h/Downloads/Diplom ishi (1).docx"
g() { git -c user.name=T -c user.email=t@example.com -c core.hooksPath=/dev/null -C "$@" >/dev/null 2>&1; }
r=$h/Projects/dokon; mkdir -p $r $root/server.git; g $root/server.git init --bare; g $r init -b main
print "node_modules\n.claude/" > $r/.gitignore; print hi > $r/a.txt
g $r add .; g $r commit -m one; g $r remote add origin $root/server.git; g $r push origin main; g $r fetch
for n in savat-sahifasi tolov-xatosi yangi-dizayn; do
  g $r worktree add -b $n $r/.claude/worktrees/$n
  fill $r/.claude/worktrees/$n/node_modules/lib.bin 24000000
  touch -t 202611010000 $r/.claude/worktrees/$n $r/.git/worktrees/$n/{HEAD,index,logs/HEAD}
done
print ish > $r/.claude/worktrees/yangi-dizayn/yangi.txt; touch -t 202611010000 $r/.claude/worktrees/yangi-dizayn
for a in Eskiz:18 Taqvim:9; do n=${a%:*}; id=uz.sinov.${n:l}
  fill $root/Applications/$n.app/Contents/MacOS/$n ${a#*:}000000
  plutil -create xml1 $root/Applications/$n.app/Contents/Info.plist; plutil -insert CFBundleIdentifier -string $id $root/Applications/$n.app/Contents/Info.plist
  fill $h/Library/Preferences/$id.plist 900; fill $h/Library/Caches/$id/c 3000000; done
# Developer junk, with a pretend simctl and docker that only write down what they are told.
d=$h/Library/Developer; sim=$d/CoreSimulator/Devices; mkdir -p $root/bin
fill $d/Xcode/DerivedData/Dokon-abcdefghijklmnopqrstuvwxyzab/Build/x 52000000; fill $d/Xcode/DerivedData/ModuleCache.noindex/x 21000000
fill $d/Xcode/Archives/2026-05-14/Dokon.xcarchive/x 33000000; fill "$d/Xcode/iOS DeviceSupport/iPhone18,1 27.1 (24B79)/x" 38000000
fill $h/.npm/_cacache/x 44000000; fill $h/.npm/_npx/x 12000000; fill $h/Library/Caches/Homebrew/x 29000000; fill $h/.gradle/caches/x 61000000
fill $h/.android/avd/Pixel_9.avd/x 36000000
u1=11111111-1111-4111-8111-111111111111 u2=22222222-2222-4222-8222-222222222222 u3=33333333-3333-4333-8333-333333333333
fill $sim/$u1/data/x 23000000; fill $sim/$u2/data/x 58000000; fill $sim/$u3/data/x 19000000
r=com.apple.CoreSimulator.SimRuntime
print "{\"devices\":{\"$r.iOS-26-5\":[{\"udid\":\"$u1\",\"name\":\"iPhone 17\",\"state\":\"Shutdown\",\"isAvailable\":false},{\"udid\":\"$u3\",\"name\":\"iPad Air\",\"state\":\"Shutdown\",\"isAvailable\":false}],\"$r.iOS-27-2\":[{\"udid\":\"$u2\",\"name\":\"iPhone 18 Pro\",\"state\":\"Shutdown\",\"isAvailable\":true}]}}" > $root/bin/devices
print "{\"a\":{\"identifier\":\"44444444-4444-4444-8444-444444444444\",\"version\":\"27.1\",\"build\":\"24B79\",\"runtimeIdentifier\":\"$r.iOS-27-1\",\"sizeBytes\":64000000,\"deletable\":true}}" > $root/bin/runtimes
print '{"Images":[{"Repository":"<none>","Containers":"0","UniqueSize":"41MB"}],"BuildCache":[{"InUse":"false","Shared":"false","Size":"27MB"}]}' > $root/bin/docker-df
# What AI agents leave behind, some of it long ago.
aged() { local t=$(date -v-$2d +%Y%m%d%H%M); find "$1" -exec touch -h -t $t {} +; }
c=$h/.claude/projects; q="$h/Library/Application Support"; tmp=$root/tmp/claude-$(id -u)
chat() { local d=$c/${${1}//[^A-Za-z0-9]/-} id=$(uuidgen | tr A-Z a-z); mkdir -p $d; print "{\"type\":\"user\",\"cwd\":\"$1\"}" > $d/$id.jsonl
  head -c $3 /dev/urandom | base64 >> $d/$id.jsonl; fill $d/$id/subagents/agent-a.jsonl $4; aged $d/$id.jsonl $2; aged $d/$id $2; }
real=$(cd $h && pwd -P)
for i in 1 2 3; do chat $real/Projects/dokon 45 9000000 21000000; done; chat $real/Projects/dokon/.claude/worktrees/eski-ish 60 7000000 18000000
for i in 1 2; do chat $real/Projects/bozor 12 4000000 34000000; done; chat $real/Projects/taqvim 38 26000000 5000000
mkdir -p $c/${${:-$real/Projects/dokon}//[^A-Za-z0-9]/-}/memory; print eslatma > $c/${${:-$real/Projects/dokon}//[^A-Za-z0-9]/-}/memory/MEMORY.md
for i in 5:58 2:23; do fill $tmp/${${:-$real/Projects/dokon}//[^A-Za-z0-9]/-}/$(uuidgen | tr A-Z a-z)/scratchpad/x ${i#*:}000000; aged $tmp/*/*(om[1]) ${i%:*}; done
for v in 2.1.310:24 2.1.332:25 2.1.346:26; do fill $h/.local/share/claude/versions/${v%:*} ${v#*:}000000; done; aged $h/.local/share/claude 20
fill "$q/Claude/Cache/x" 33000000; fill "$q/Cursor/CachedData/x" 41000000; fill "$q/Cursor/User/globalStorage/state.vscdb" 5000000; fill "$q/Windsurf/Cache/x" 12000000
fill "$q/Claude/vm_bundles/claudevm.bundle/rootfs.img" 84000000; fill "$q/Claude/vm_bundles/claudevm.bundle/sessiondata.img" 3000000
fill $h/.codex/sessions/2026/10/03/rollout-2026-10-03T10-00-00-$(uuidgen).jsonl 17000000; aged $h/.codex/sessions 80; print x > $h/.codex/auth.json
fill $h/.cache/huggingface/hub/models--Qwen--Qwen3-8B/blobs/x 66000000; print x > $h/.cache/huggingface/token; fill $h/.ollama/models/blobs/sha256-aa 52000000
mkdir -p $h/.ollama/models/manifests/registry.ollama.ai/library/llama4; print '{"layers":[{"digest":"sha256:aa"}]}' > $h/.ollama/models/manifests/registry.ollama.ai/library/llama4/latest
for t in simctl docker; do cat > $root/bin/$t <<'T'
#!/bin/sh
d="$(dirname "$0")"
case "$*" in
  "list -j devices") cat "$d/devices" ;;
  "runtime list -j") cat "$d/runtimes" ;;
  "system df -v --format json") cat "$d/docker-df" ;;
  *) echo "$(basename "$0") $*" >> "$d/asked" ;;
esac
T
chmod +x $root/bin/$t; done
echo "ready: $root"
# Old projects for the freezer: text that presses well, some of it untouched for years.
lines() { mkdir -p "${1:h}"; perl -e 'srand 7; for (1..$ARGV[0]) { printf "%d qator %d %x\n", $_, rand 1e5, rand 1e9 }' $2 > "$1"; }
p=$h/Projects; o=$h/Desktop/Kurs
lines $p/uy-oyini/Assets/Scenes/bosh.unity 2600000; lines $p/uy-oyini/Assets/Scripts/Player.cs 90000; mkdir -p $p/uy-oyini/ProjectSettings; print x > $p/uy-oyini/ProjectSettings/ProjectVersion.txt; aged $p/uy-oyini 520
lines $p/sayt-2023/src/data.json 1500000; print '{}' > $p/sayt-2023/package.json; lines $p/sayt-2023/node_modules/lib/index.js 700000
g $p/sayt-2023 init -b main; print node_modules > $p/sayt-2023/.gitignore; g $p/sayt-2023 add .; g $p/sayt-2023 commit -m bir; print ish > $p/sayt-2023/yarim-qolgan.txt; aged $p/sayt-2023 410
lines $o/diplom-dasturi/main.py 60000; lines $o/diplom-dasturi/natija.csv 900000; print x > $o/diplom-dasturi/requirements.txt; aged $o/diplom-dasturi 230
lines $p/ob-havo/lib/main.dart 640000; print x > $p/ob-havo/pubspec.yaml; aged $p/ob-havo 95
fill $p/musiqa-pleyer/audio.bin 30000000; print x > $p/musiqa-pleyer/Package.swift; aged $p/musiqa-pleyer 300
lines $p/bozor/app/Http/Kernel.php 1100000; print x > $p/bozor/composer.json; g $p/bozor init -b main; g $p/bozor add .; g $p/bozor commit -m bir
