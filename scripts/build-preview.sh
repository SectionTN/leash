#!/bin/bash
# Prepare a Debug copy with its own preferences and no embedded system extension.
set -euo pipefail
cd "$(dirname "$0")/.."

xcodebuild -quiet -project Leash.xcodeproj -scheme Leash -configuration Debug \
  -arch "$(uname -m)" -derivedDataPath build/preview-dd -onlyUsePackageVersionsFromResolvedFile CODE_SIGNING_ALLOWED=NO build

products=build/preview-dd/Build/Products/Debug
swiftc -D DEBUG -I "$products" App/Demo.swift scripts/check-demo.swift "$products/LeashCore.o" \
  -o build/preview-dd/check-demo
build/preview-dd/check-demo

source_app="$products/Leash.app/Contents"
preview="build/Leash Preview.app/Contents"
if ! LC_ALL=C grep -aFq -- '-LeashDemo' "$source_app/MacOS/Leash"; then
  echo "Missing demo support in the Debug build." >&2
  exit 1
fi

mkdir -p "$preview"
ditto "$source_app/Resources" "$preview/Resources"
info=build/preview-dd/Preview-Info.plist
plutil -replace CFBundleIdentifier -string me.sectiontn.leash.preview -o "$info" "$source_app/Info.plist"
plutil -replace CFBundleDisplayName -string 'Leash Preview' "$info"
plutil -replace CFBundleName -string 'Leash Preview' "$info"
cp "$info" "$preview/Info.plist"
ditto "$source_app/MacOS" "$preview/MacOS"
printf 'Open %s/build/Leash Preview.app to explore the sample plans.\n' "$PWD"
