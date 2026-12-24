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
# Everyday files, for search
fill "$h/Documents/Shartnoma Akmal 2026.docx" 300000; fill "$h/Documents/shartnoma eski.pdf" 1200000; fill "$h/Documents/Договор аренды.docx" 200000; fill "$h/Documents/Diplom ishi.docx" 4000000
fill "$h/Documents/hisobot-noyabr.xlsx" 500000; fill "$h/Documents/Ҳисобот 2025.xlsx" 900000; fill "$h/Pictures/Tugʻilgan kun.jpg" 5000000; fill "$h/Desktop/Screenshot 2026-12-23.png" 1000000
touch -a -m -t 202503010000 "$h/Documents/shartnoma eski.pdf" "$h/Documents/Diplom ishi.docx" "$h/Documents/Ҳисобот 2025.xlsx"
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
echo "ready: $root"
