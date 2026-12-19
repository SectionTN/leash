#!/bin/bash
# Builds the Mac App Store package: an arm64 Release archive signed for distribution, inside a signed installer.
# Needs AppStore-App.provisionprofile and AppStore-Filter.provisionprofile in Config/profiles, plus the
# Apple Distribution and Mac Installer Distribution identities in the keychain. Uploading stays a separate step.
set -euo pipefail
cd "$(dirname "$0")/.."
# shellcheck source=scripts/signing.sh
source scripts/signing.sh

PROFILES=Config/profiles
app_profile=$PROFILES/AppStore-App.provisionprofile
filter_profile=$PROFILES/AppStore-Filter.provisionprofile

fail() { echo "$*" >&2; exit 1; }

for profile in "$app_profile" "$filter_profile"; do
  [[ -f $profile ]] || fail "Put the App Store profile $profile in place first."
done

# Keep the build folder private and every file inside readable by others.
umask 022
mkdir -p build
work=$(mktemp -d build/appstore.XXXXXXXX)

check_profile() {
  local profile=$1 plist=$2 id=$3 actual
  if /usr/libexec/PlistBuddy -c 'Print :ProvisionedDevices' "$plist" > /dev/null 2>&1 \
    || /usr/libexec/PlistBuddy -c 'Print :ProvisionsAllDevices' "$plist" > /dev/null 2>&1; then
    fail "$profile is a development or Developer ID profile. Use an App Store profile."
  fi
  actual=$(/usr/libexec/PlistBuddy -c 'Print :Entitlements:com.apple.application-identifier' "$plist")
  [[ $actual == "$team.$id" ]] || fail "$profile is for $actual, not $team.$id."
}

decode_profile "$app_profile" "$work/App.profile.plist" || fail "Could not read $app_profile."
decode_profile "$filter_profile" "$work/Filter.profile.plist" || fail "Could not read $filter_profile."
team=$(plutil -extract TeamIdentifier.0 raw -o - "$work/App.profile.plist")
check_profile "$app_profile" "$work/App.profile.plist" "$LEASH_APP_ID"
check_profile "$filter_profile" "$work/Filter.profile.plist" "$LEASH_FILTER_ID"

identity=$(profile_identity "$work/App.profile.plist" "$work/Filter.profile.plist")
[[ -n $identity ]] || fail "No identity in the keychain matches both App Store profiles."
installer=$(security find-identity -v | sed -nE "s/.*\"((3rd Party Mac Developer Installer|Mac Installer Distribution): .*\($team\))\"$/\1/p" | head -n 1)
[[ -n $installer ]] || fail "No Mac Installer Distribution identity for team $team in the keychain."

xcodebuild -project Leash.xcodeproj -scheme Leash -configuration Release -destination 'generic/platform=macOS' \
  -derivedDataPath build/appstore-dd -onlyUsePackageVersionsFromResolvedFile -archivePath "$work/Leash.xcarchive" \
  DEVELOPMENT_TEAM="$team" TeamIdentifierPrefix="$team." CODE_SIGNING_ALLOWED=NO archive > "$work/xcodebuild.log" 2>&1 \
  || { grep -E 'error:' "$work/xcodebuild.log" | sort -u >&2 || true; fail "The archive failed. See $work/xcodebuild.log."; }

# productbuild records the mode of the folder that holds the app, so it must not be the private one.
mkdir "$work/stage"
app=$work/stage/Leash.app
ditto "$work/Leash.xcarchive/Products/Applications/Leash.app" "$app"
sign_bundles "$app" "$identity" "$app_profile" "$filter_profile" "$team" "$work"
service=$(/usr/libexec/PlistBuddy -c 'Print :NetworkExtension:NEMachServiceName' \
  "$app/Contents/Library/SystemExtensions/$LEASH_FILTER_ID.systemextension/Contents/Info.plist")
[[ $service == "$team.$LEASH_FILTER_ID".* ]] || fail "The filter service $service does not start with the team $team."
if grep -q com.apple.quarantine < <(xattr -lr "$app"); then fail "A file in $app is quarantined. Clear it with xattr -c."; fi
for bundle in "$app" "$app/Contents/Library/SystemExtensions/$LEASH_FILTER_ID.systemextension"; do
  entitlements=$(codesign -d --entitlements - --xml "$bundle" 2> /dev/null) || fail "Could not read the signature of $bundle."
  if grep -q temporary-exception <<< "$entitlements"; then
    fail "$bundle is signed with a temporary exception entitlement, which the App Store does not allow."
  fi
done
bash scripts/check-release.sh --store "$app" > /dev/null

release=$(plutil -extract CFBundleShortVersionString raw -o - "$app/Contents/Info.plist")
build=$(plutil -extract CFBundleVersion raw -o - "$app/Contents/Info.plist")
package=$work/Leash-$release-$build.pkg
productbuild --component "$app" /Applications --sign "$installer" "$package" > "$work/productbuild.log" 2>&1 \
  || { cat "$work/productbuild.log" >&2; fail "The installer could not be signed."; }
pkgutil --check-signature "$package" > /dev/null || fail "The installer signature did not verify."
pkgutil --expand-full "$package" "$work/expanded"
restricted=$(find "$work/expanded" -path "*/Payload*" \( \( -type d ! -perm -0555 \) -o \( -type f ! -perm -0444 \) \
  -o \( -type f -perm +0111 ! -perm -0555 \) \) -print -quit)
[[ -z $restricted ]] || fail "The installer holds $restricted with mode $(stat -f '%Lp' "$restricted"). Other users must be able to read it."
echo "Built Leash $release ($build) for the App Store: $package"
