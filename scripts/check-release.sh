#!/bin/bash
# Inspect a local Release app without starting it or its extension.
set -euo pipefail

fail() {
  printf 'Leash release check failed. %s\n' "$*" >&2
  exit 1
}

[[ $# == 1 && $1 == *.app ]] || fail "Pass the path to Leash.app inside the archive."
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

printf 'Leash %s (%s) passed the bundle checks. Signing was not checked.\n' \
  "$(value "$app" CFBundleShortVersionString)" "$(value "$app" CFBundleVersion)"
