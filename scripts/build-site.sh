#!/bin/bash
# Build the website into build/site, with the privacy policy the app shows.
set -euo pipefail
cd "$(dirname "$0")/.."

out=build/site
rm -rf "$out"
mkdir -p build
cp -R site "$out"

policy=$(sed -e 's/&/\&amp;/g' -e 's/</\&lt;/g' -e 's/>/\&gt;/g' App/PrivacyPolicy.txt | awk 'NF { print "<p>" $0 "</p>" }')
page="$out/privacy/index.html"
POLICY="$policy" awk '$0 == "<!-- policy -->" { print ENVIRON["POLICY"]; next } { print }' site/privacy/index.html > "$page"

if grep -q '<!-- policy -->' "$page" || ! grep -q '^<p>' "$page"; then
  echo "The privacy page has no policy in it." >&2
  exit 1
fi
printf 'Built %s/%s\n' "$PWD" "$out"
