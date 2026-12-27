#!/bin/bash
# Inspect a local Release app without starting it or its extension.
set -euo pipefail

fail() {
  printf 'Leash release check failed. %s\n' "$*" >&2
  exit 1
}

channel=store
case ${1-} in
  --store) shift ;;
  --direct)
    channel=direct
    shift
    ;;
esac
[[ $# == 1 && $1 == *.app ]] || fail "Pass the path to Leash.app inside the archive, after --direct for the direct download build."
bash "$(dirname "$0")/check-bundle-access.sh" "$1"
app="$1/Contents"
filter="$app/Library/SystemExtensions/me.sectiontn.leash.filter.systemextension/Contents"
manifest="$app/Resources/PrivacyInfo.xcprivacy"

value() {
  plutil -extract "$2" raw -o - "$1/Info.plist"
}

expect_value() {
  local actual
  actual=$(value "$1" "$2") || fail "Missing $2 in $1."
  [[ $actual == "$3" ]] || fail "Expected $2 to be $3 in $1, found $actual."
}

for bundle in "$app" "$filter"; do
  [[ -f "$bundle/Info.plist" ]] || fail "Missing $bundle/Info.plist."
  binary="$bundle/MacOS/$(value "$bundle" CFBundleExecutable)"
  [[ -x $binary ]] || fail "Missing executable in $bundle."
  [[ -n $(value "$bundle" NSSystemExtensionUsageDescription) ]] || fail "Missing extension purpose in $bundle."
  if LC_ALL=C grep -aFq -- '-LeashDemo' "$binary"; then
    fail "Found a demo launch option in $binary."
  fi
  lipo "$binary" -verify_arch arm64 || fail "Missing the arm64 executable in $bundle."
  if lipo "$binary" -verify_arch x86_64 2>/dev/null; then
    fail "Found an x86_64 executable in $bundle. Leash ships for Apple silicon only."
  fi
done

expect_value "$app" CFBundleIdentifier me.sectiontn.leash
expect_value "$app" CFBundlePackageType APPL
expect_value "$app" LSUIElement true
expect_value "$app" LSApplicationCategoryType public.app-category.utilities
expect_value "$app" ITSAppUsesNonExemptEncryption false
expect_value "$app" CFBundleIconName AppIcon
expect_value "$filter" CFBundleIdentifier me.sectiontn.leash.filter
expect_value "$filter" CFBundlePackageType SYSX
service=$(value "$filter" NetworkExtension.NEMachServiceName) || fail "Missing the filter's Mach service name."
suffix=".v$(value "$filter" CFBundleShortVersionString).b$(value "$filter" CFBundleVersion)"
base=${service%"$suffix"}
[[ $base != "$service" && $base =~ ^([A-Z0-9]{10}\.)?me\.sectiontn\.leash\.filter$ ]] \
  || fail "The filter Mach service name must include its version and build."
for key in CFBundleShortVersionString CFBundleVersion LSMinimumSystemVersion; do
  expected=$(value "$app" "$key")
  [[ -n $expected ]] || fail "Missing $key in the app."
  expect_value "$filter" "$key" "$expected"
done

providers=NetworkExtension:NEProviderClasses:com.apple.networkextension
for kind in data packet; do
  class=$(/usr/libexec/PlistBuddy -c "Print :$providers.filter-$kind" "$filter/Info.plist")
  case "$kind/$class" in
    data/FilterDataProvider|packet/FilterPacketProvider) ;;
    *) fail "Unexpected $kind provider class $class." ;;
  esac
done

for asset in AppIcon.icns Assets.car PrivacyInfo.xcprivacy PrivacyPolicy.txt; do
  [[ -s "$app/Resources/$asset" ]] || fail "Missing $asset."
done
plutil -lint "$manifest"
[[ $(plutil -extract NSPrivacyTracking raw -o - "$manifest") == false ]] || fail "Check the tracking declaration."
plutil -extract NSPrivacyAccessedAPITypes xml1 -o - "$manifest" | grep -F '<string>CA92.1</string>' >/dev/null \
  || fail "Missing the reason for reading app preferences."

linked=$(otool -L "$app/MacOS/$(value "$app" CFBundleExecutable)")
sparkle="$app/Frameworks/Sparkle.framework"
if [[ $channel == store ]]; then
  found=$(find "$1" -iname '*sparkle*' -print -quit)
  [[ -z $found ]] || fail "The App Store build must not contain an updater, found $found."
  if grep -qi sparkle <<< "$linked"; then fail "The App Store build links Sparkle."; fi
  keys=$(plutil -p "$app/Info.plist" | sed -nE 's/^  "(SU[A-Za-z]+)".*/\1/p' | paste -sd ' ' -)
  [[ -z $keys ]] || fail "The App Store build has updater settings: $keys."
  label="for the App Store"
else
  grep -qF '@rpath/Sparkle.framework/' <<< "$linked" || fail "The direct download build does not link Sparkle."
  for service in Downloader Installer; do
    [[ -d $sparkle/Versions/B/XPCServices/$service.xpc ]] || fail "Missing Sparkle's $service service."
  done
  expect_value "$app" SUFeedURL https://sectiontn.github.io/leash/appcast.xml
  for key in SUEnableInstallerLauncherService SUEnableDownloaderService SUVerifyUpdateBeforeExtraction \
    SURequireSignedFeed SURequireFeedBundleIdentifier; do
    expect_value "$app" "$key" true
  done
  expect_value "$app" SUAllowsPackageUpdates false
  for notice in SparklePrivacy.txt SparkleLicense.txt; do
    [[ -s "$app/Resources/$notice" ]] || fail "Missing $notice, which the direct download build must show."
  done
  if [[ $(value "$app" SUAutomaticallyUpdate 2> /dev/null) == true ]]; then
    fail "SUAutomaticallyUpdate must stay off in the direct download build."
  fi
  if value "$app" SUEnableAutomaticChecks > /dev/null 2>&1; then
    fail "SUEnableAutomaticChecks must stay out of Info.plist. Setup's Done screen asks whether to check automatically."
  fi
  key=$(value "$app" SUPublicEDKey 2> /dev/null) || key=""
  key_bytes=$(base64 -D <<< "$key" 2> /dev/null | wc -c | tr -d " ") || key_bytes=0
  [[ $key_bytes == 32 ]] \
    || fail "SUPublicEDKey must be the public key from Sparkle's generate_keys. Set it in Config/Leash-Direct-Info.plist."
  label="for direct download"
fi

printf 'Leash %s (%s) passed the bundle checks %s. Signing was not checked.\n' \
  "$(value "$app" CFBundleShortVersionString)" "$(value "$app" CFBundleVersion)" "$label"
