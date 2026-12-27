#!/bin/bash
# Prepare a Debug copy with its own preferences and no embedded system extension. Pass --direct for the direct download build.
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=Debug
[[ ${1-} == --direct ]] && configuration=Debug-Direct
build() {
  xcodebuild -quiet -project Leash.xcodeproj -scheme Leash -configuration "$1" -arch "$(uname -m)" \
    -derivedDataPath build/preview-dd -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build
}

# Only the Debug configuration writes LeashCore.o, so the sample check always builds from it.
build Debug
debug=build/preview-dd/Build/Products/Debug
swiftc -D DEBUG -I "$debug" App/Demo.swift scripts/check-demo.swift "$debug/LeashCore.o" -o build/preview-dd/check-demo
build/preview-dd/check-demo
[[ $configuration == Debug ]] || build "$configuration"
products=build/preview-dd/Build/Products/$configuration

source_app="$products/Leash.app/Contents"
preview="build/Leash Preview.app/Contents"
if ! LC_ALL=C grep -aFq -- '-LeashDemo' "$source_app/MacOS/Leash"; then
  echo "Missing demo support in the Debug build." >&2
  exit 1
fi

mkdir -p "$preview"
# A store preview made after a direct one must not keep its Sparkle files.
rm -rf "$preview/Resources" "$preview/MacOS" "$preview/Frameworks"
ditto "$source_app/Resources" "$preview/Resources"
info=build/preview-dd/Preview-Info.plist
plutil -replace CFBundleIdentifier -string me.sectiontn.leash.preview -o "$info" "$source_app/Info.plist"
plutil -replace CFBundleDisplayName -string 'Leash Preview' "$info"
plutil -replace CFBundleName -string 'Leash Preview' "$info"
cp "$info" "$preview/Info.plist"
ditto "$source_app/MacOS" "$preview/MacOS"
# The direct build links Sparkle from its Frameworks folder.
if [[ -d $source_app/Frameworks ]]; then ditto "$source_app/Frameworks" "$preview/Frameworks"; fi
printf 'Open %s/build/Leash Preview.app to explore the sample plans.\n' "$PWD"
