#!/bin/bash
# Check the source rules that the build configurations rely on, without building.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() {
  printf 'Leash project check failed. %s\n' "$*" >&2
  exit 1
}

# Xcode's General tab writes the version and build into the project, where they would override the shared file.
if grep -nE 'MARKETING_VERSION|CURRENT_PROJECT_VERSION' Leash.xcodeproj/project.pbxproj; then
  fail "Set the version and build in Config/Leash.xcconfig, not in the project."
fi

# Each configuration reads its xcconfig file and holds only its difference from it.
extra=$(plutil -convert json -o - Leash.xcodeproj/project.pbxproj | jq -r '
  .objects as $objects
  | ($objects[] | select(.isa == "PBXProject") | {name: "Project", list: .buildConfigurationList}),
    ($objects[] | select(.isa == "PBXNativeTarget") | {name, list: .buildConfigurationList})
  | .name as $owner
  | $objects[.list].buildConfigurations[] | $objects[.] | .name as $configuration
  | ($configuration | endswith("-Direct")) as $direct
  | (if $owner == "Project" then (if $configuration | startswith("Debug") then "Leash-Debug" else "Leash-Release" end)
     elif $owner == "Leash" then "Leash-App" else "Leash-Filter" end) as $file
  | (if $owner == "Project" then (if $direct then {SWIFT_ACTIVE_COMPILATION_CONDITIONS: "DIRECT $(inherited)"} else {} end)
     elif $owner != "Leash" then {}
     elif $direct then {INFOPLIST_FILE: "Config/Leash-Direct-Info.plist"}
     else {EXCLUDED_SOURCE_FILE_NAMES: "Sparkle*"} end) as $expected
  | $objects[.baseConfigurationReference // ""].path as $base
  | select(.buildSettings != $expected or $base != "\($file).xcconfig")
  | "\($owner) \($configuration) reads \($base) with \(.buildSettings | tojson), expected \($file).xcconfig with \($expected | tojson)."')
[[ -z $extra ]] || fail "Keep shared settings in the Config xcconfig files. $extra"

# App Store configurations exclude only App/Sparkle*.swift, so no other file may import Sparkle.
access='((public|package|internal|fileprivate|private)[[:space:]]+)?'
stray=$(grep -rlE "^[[:space:]]*(@[A-Za-z_]+(\([^)]*\))?[[:space:]]+)*${access}import[[:space:]]+([a-z]+[[:space:]]+)?Sparkle([[:space:].;]|$)" \
  --include='*.swift' App Filter Shared LeashCore | grep -vE '^App/Sparkle[^/]*\.swift$' || true)
[[ -z $stray ]] || fail "Only App/Sparkle*.swift files may import Sparkle. Found: $(paste -sd ' ' - <<< "$stray")"

echo "Leash project check passed."
