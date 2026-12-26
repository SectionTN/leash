#!/bin/bash
# Writes site/appcast.xml, the signed update feed, for the DMG of a GitHub release. It uploads nothing.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "$*" >&2; exit 1; }

[[ $# == 3 && -f $1 && $1 == *.dmg && -s $2 && $2 == *.md && -n $3 ]] \
  || fail "Pass the DMG, its release notes in Markdown and the tag of the GitHub release."
[[ -f ${SPARKLE_KEY-} ]] || fail "Set SPARKLE_KEY to the file that holds Sparkle's private key."
tools=build/spm/artifacts/sparkle/Sparkle/bin
[[ -x $tools/generate_appcast ]] || fail "Run scripts/build-dmg.sh first. It downloads Sparkle's tools."
xcrun stapler validate "$1" > /dev/null || fail "$1 has no notarization ticket."

mkdir -p build
work=$(mktemp -d build/feed.XXXXXXXX)
# The release holds the DMG under this name, so releases/latest/download/Leash.dmg always works.
cp "$1" "$work/Leash.dmg"
cp "$2" "$work/Leash.md"

# Without deltas, every download is one Leash agreed to.
"$tools/generate_appcast" --ed-key-file "$SPARKLE_KEY" --maximum-deltas 0 --embed-release-notes \
  --download-url-prefix "https://github.com/SectionTN/leash/releases/download/$3/" \
  --link https://sectiontn.github.io/leash/ "$work" > "$work/generate.log" 2>&1 \
  || { cat "$work/generate.log" >&2; fail "Sparkle could not build the feed."; }

feed=$work/appcast.xml
"$tools/sign_update" --verify --ed-key-file "$SPARKLE_KEY" "$feed" > /dev/null || fail "The feed's signature is not valid."
read_feed() { xmllint --xpath "string($1)" "$feed"; }
signature=$(read_feed '//enclosure/@*[local-name()="edSignature"]')
[[ -n $signature ]] || fail "The feed has no signature for the DMG. See $work/generate.log."
"$tools/sign_update" --verify --ed-key-file "$SPARKLE_KEY" "$work/Leash.dmg" "$signature" > /dev/null \
  || fail "The DMG's signature is not valid."
[[ $(read_feed '//*[local-name()="bundleIdentifier"]') == me.sectiontn.leash ]] || fail "The feed does not name Leash's bundle identifier."

cp "$feed" site/appcast.xml
echo "Wrote site/appcast.xml for build $(read_feed '//item/*[local-name()="version"]'): $(read_feed '//enclosure/@url')"
echo "Upload $work/Leash.dmg to the release $3 before the feed goes live."
