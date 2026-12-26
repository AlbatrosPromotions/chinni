#!/bin/zsh
# Makes dist/release.noindex/<version>: the zip and the signed appcast.xml the app reads, and the disk image for those who download it first.
#   scripts/release.sh 0.4.0            only prepares the files
#   scripts/release.sh 0.4.0 --publish  also puts them on GitHub, so every copy of the app will offer the update
# Write docs/releases/0.4.0.txt first: one line per change, in the new alphabet. The app shows it as is.
# docs/releases/0.4.0.ru.txt and 0.4.0.en.txt are the same in Russian and English; without them everyone reads Uzbek.
# The signing key is in the login keychain under the account "chinni". KEY_FILE replaces it in tests.
set -euo pipefail
cd "${0:A:h}/.."
version="${1:?version}"
[[ "$version" =~ '^[0-9]+\.[0-9]+\.[0-9]+$' ]] || { echo "version must look like 0.4.0"; exit 1; }
notes="${NOTES:-docs/releases/$version.txt}"
[[ -s "$notes" ]] || { echo "missing $notes"; exit 1; }
base="${BASE_URL:-https://github.com/AlbatrosPromotions/chinni/releases/download/v$version}"
tools=.build/artifacts/sparkle/Sparkle/bin
key=(--account chinni); [[ -n "${KEY_FILE:-}" ]] && key=(--ed-key-file "$KEY_FILE")

out="${RELEASE_DIR:-dist/release.noindex/$version}"
rm -rf "$out"; mkdir -p "$out"
VERSION="$version" OUT="$out" scripts/build-app.sh
[[ "$(lipo -archs "$out/Cubeam.app/Contents/MacOS/Chinni")" == arm64 ]] || { echo "not built for Apple silicon"; exit 1; }
[[ -n "$(plutil -extract SUPublicEDKey raw "$out/Cubeam.app/Contents/Info.plist")" ]] || { echo "SUPublicEDKey is empty: this build could never update"; exit 1; }
# Test copies are signed locally and stay on this Mac.
[[ -n "${KEY_FILE:-}" ]] || scripts/notarize.sh "$out/Cubeam.app"
ditto -c -k --keepParent "$out/Cubeam.app" "$out/Cubeam.zip"
scripts/make-dmg.sh "$out/Cubeam.app" "$out/Cubeam.dmg"
# 3: Apple checked only the app in it. That opens without a warning too, so a release does not wait for the rest.
[[ -n "${KEY_FILE:-}" ]] || scripts/notarize.sh "$out/Cubeam.dmg" || [[ $? == 3 ]]

# hardwareRequirements below keeps this from Intel Macs, which cannot open it. Every version since 0.3.0 understands it.
# Older versions of the app ignore these two elements.
translated=""
for language in ru en; do
  file="${notes%.txt}.$language.txt"
  [[ -s "$file" ]] && translated+="      <notes-$language><![CDATA[$(<"$file")]]></notes-$language>"$'\n'
done

signature="$("$tools/sign_update" "${key[@]}" "$out/Cubeam.zip")"
{
  cat <<XML
<?xml version="1.0" encoding="utf-8"?>
<rss version="2.0" xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle">
  <channel>
    <title>Cubeam</title>
    <item>
      <title>$version</title>
      <pubDate>$(LC_ALL=C date -u '+%a, %d %b %Y %H:%M:%S +0000')</pubDate>
      <sparkle:version>$version</sparkle:version>
      <sparkle:shortVersionString>$version</sparkle:shortVersionString>
      <sparkle:minimumSystemVersion>15.0</sparkle:minimumSystemVersion>
      <sparkle:hardwareRequirements>arm64</sparkle:hardwareRequirements>
      <description sparkle:format="plain-text"><![CDATA[$(<"$notes")]]></description>
$translated      <enclosure url="$base/Cubeam.zip" type="application/octet-stream" $signature />
    </item>
  </channel>
</rss>
XML
} > "$out/appcast.xml"
"$tools/sign_update" "${key[@]}" "$out/appcast.xml"
"$tools/sign_update" "${key[@]}" --verify "$out/appcast.xml"
ls -lh "$out"

if [[ "${2:-}" == "--publish" ]]; then
  [[ -z "$(git status --porcelain)" ]] || { echo "commit first"; exit 1; }
  git push origin HEAD
  # The page on GitHub is read by everyone, so it says the news in all three languages.
  page="$out/notes.md"; : > "$page"
  for part in ".txt:Oʻzbekcha" ".ru.txt:Русский" ".en.txt:English"; do
    file="${notes%.txt}${part%%:*}"
    [[ -s "$file" ]] && { print -r -- "## ${part#*:}"; sed '/./s/^/- /' "$file"; print; } >> "$page"
  done
  # Links to the newest version that people already have ask for the old name.
  cp "$out/Cubeam.zip" "$out/Chinni.zip"
  gh release create "v$version" "$out/Cubeam.dmg" "$out/Cubeam.zip" "$out/Chinni.zip" "$out/appcast.xml" --repo AlbatrosPromotions/chinni \
    --target "$(git rev-parse HEAD)" --title "Cubeam $version" --notes-file "$page"
fi
