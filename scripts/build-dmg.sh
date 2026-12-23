#!/bin/bash
# Builds the notarized direct download DMG. CONTRIBUTING.md lists the certificate, profiles and API key it needs.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/signing.sh
source scripts/signing.sh

PROFILES=Config/profiles
app_profile=$PROFILES/DeveloperID-App.provisionprofile
filter_profile=$PROFILES/DeveloperID-Filter.provisionprofile

fail() { echo "$*" >&2; exit 1; }

for profile in "$app_profile" "$filter_profile"; do
  [[ -f $profile ]] || fail "Put the Developer ID profile $profile in place first."
done
[[ -f ${NOTARY_KEY-} && -n ${NOTARY_KEY_ID-} && -n ${NOTARY_ISSUER-} ]] \
  || fail "Set NOTARY_KEY, NOTARY_KEY_ID and NOTARY_ISSUER to an App Store Connect API key."

# Keep the build folder private and every file inside readable by others.
umask 022
mkdir -p build
work=$(mktemp -d build/dmg.XXXXXXXX)

check_profile() {
  local profile=$1 plist=$2 id=$3 actual
  [[ $(plutil -extract ProvisionsAllDevices raw -o - "$plist" 2> /dev/null) == true ]] \
    || fail "$profile is not a Developer ID profile."
  actual=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$plist")
  [[ $actual == "$team.$id" ]] || fail "$profile is for $actual, not $team.$id."
}

# Apple can accept a file and still report issues, so this reads its log too.
notarize() {
  local file=$1 name=$2 id status
  xcrun notarytool submit "$file" "${notary[@]}" --wait --timeout 45m --output-format json > "$work/$name.notary.json" \
    || { cat "$work/$name.notary.json" >&2; fail "Apple's notary service did not take $file."; }
  id=$(plutil -extract id raw -o - "$work/$name.notary.json")
  status=$(plutil -extract status raw -o - "$work/$name.notary.json")
  xcrun notarytool log "$id" "${notary[@]}" "$work/$name.notary-log.json" > /dev/null \
    || fail "Could not read Apple's log for submission $id."
  if [[ $status != Accepted ]] || [[ $(jq '.issues // [] | length' "$work/$name.notary-log.json") != 0 ]]; then
    jq -r '.issues // [] | .[] | "\(.severity): \(.path): \(.message)"' "$work/$name.notary-log.json" >&2
    fail "Apple's notary service answered $status for $file. See $work/$name.notary-log.json."
  fi
}

staple() {
  xcrun stapler staple "$1" > "$work/$2.staple.log" 2>&1 || { cat "$work/$2.staple.log" >&2; fail "Could not attach Apple's ticket to $1."; }
}

notary=(--key "$NOTARY_KEY" --key-id "$NOTARY_KEY_ID" --issuer "$NOTARY_ISSUER")
decode_profile "$app_profile" "$work/App.profile.plist" || fail "Could not read $app_profile."
decode_profile "$filter_profile" "$work/Filter.profile.plist" || fail "Could not read $filter_profile."
team=$(plutil -extract TeamIdentifier.0 raw -o - "$work/App.profile.plist")
check_profile "$app_profile" "$work/App.profile.plist" "$LEASH_APP_ID"
check_profile "$filter_profile" "$work/Filter.profile.plist" "$LEASH_FILTER_ID"
identity=$(profile_identity "$work/App.profile.plist" "$work/Filter.profile.plist")
[[ -n $identity ]] || fail "No identity in the keychain matches both Developer ID profiles."

echo "Building..."
xcodebuild -project Leash.xcodeproj -scheme Leash -configuration Release-Direct \
  -destination 'generic/platform=macOS' -derivedDataPath build/dmg-dd -clonedSourcePackagesDirPath build/spm \
  -onlyUsePackageVersionsFromResolvedFile -archivePath "$work/Leash.xcarchive" \
  DEVELOPMENT_TEAM="$team" TeamIdentifierPrefix="$team." CODE_SIGNING_ALLOWED=NO archive > "$work/xcodebuild.log" 2>&1 \
  || { grep -E 'error:' "$work/xcodebuild.log" | sort -u >&2 || true; fail "The archive failed. See $work/xcodebuild.log."; }

echo "Signing..."
mkdir "$work/stage"
app=$work/stage/Leash.app
ditto "$work/Leash.xcarchive/Products/Applications/Leash.app" "$app"
sign_bundles "$app" "$identity" "$app_profile" "$filter_profile" "$team" "$work" developer-id
service=$(/usr/libexec/PlistBuddy -c 'Print :NetworkExtension:NEMachServiceName' \
  "$app/Contents/Library/SystemExtensions/$LEASH_FILTER_ID.systemextension/Contents/Info.plist")
[[ $service == "$team.$LEASH_FILTER_ID".* ]] || fail "The filter service $service does not start with the team $team."
if grep -q com.apple.quarantine < <(xattr -lr "$app"); then fail "A file in $app is quarantined. Clear it with xattr -c."; fi
bash scripts/check-release.sh --direct "$app" > /dev/null
check_notarizable "$app" "$team"

echo "Notarizing the app..."
ditto -c -k --keepParent "$app" "$work/Leash.zip"
notarize "$work/Leash.zip" app
staple "$app" app

release=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")
image=$work/Leash-$release-$build.dmg
ln -s /Applications "$work/stage/Applications"
hdiutil create -volname Leash -srcfolder "$work/stage" -fs HFS+ -format UDZO -imagekey zlib-level=9 "$image" > /dev/null
codesign --sign "$identity" --timestamp "$image"

echo "Notarizing the DMG..."
notarize "$image" dmg
staple "$image" dmg

# Check what a user gets: the image as downloaded and the app inside it.
spctl --assess --type open --context context:primary-signature "$image" || fail "Gatekeeper refused $image."
mount=$work/mount
mkdir "$mount"
hdiutil attach "$image" -nobrowse -readonly -mountpoint "$mount" > /dev/null
trap 'hdiutil detach "$mount" > /dev/null 2>&1 || true' EXIT
codesign --verify --strict --deep "$mount/Leash.app"
xcrun stapler validate "$mount/Leash.app" > /dev/null || fail "The app inside the DMG has no notarization ticket."
spctl --assess --type execute "$mount/Leash.app" || fail "Gatekeeper refused the app inside the DMG."
[[ $(readlink "$mount/Applications") == /Applications ]] || fail "The DMG has no Applications shortcut."
bash scripts/check-release.sh --direct "$mount/Leash.app" > /dev/null
echo "Built Leash $release ($build) for direct download: $image"
