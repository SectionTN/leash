#!/bin/bash
# Check only the files and directories macOS needs inside the app.
set -euo pipefail

app=${1:?Pass the path to Leash.app}
extensions="$app/Contents/Library/SystemExtensions"
filter=me.sectiontn.leash.filter

check_access() {
  local path=$1 kind=$2 mask=0555 mode
  if [[ $kind == directory ]]; then
    [[ -d $path ]] || { echo "Missing directory $path." >&2; exit 1; }
  else
    [[ -f $path ]] || { echo "Missing $kind $path." >&2; exit 1; }
    if [[ $kind == file ]]; then mask=0444; fi
  fi
  mode=$(stat -Lf '%Lp' "$path")
  if (( (8#$mode & mask) != mask )); then
    echo "Access to $path is restricted (mode $mode). Rebuild with umask 022 in a private build directory." >&2
    exit 1
  fi
}

check_bundle() {
  local bundle=$1 binary=$2
  check_access "$bundle" directory
  check_access "$bundle/Contents" directory
  check_access "$bundle/Contents/Info.plist" file
  check_access "$bundle/Contents/MacOS" directory
  check_access "$bundle/Contents/MacOS/$binary" executable
}

check_bundle "$app" Leash
check_access "$app/Contents/Library" directory
check_access "$extensions" directory
check_bundle "$extensions/$filter.systemextension" "$filter"
