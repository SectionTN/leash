#!/bin/bash
# Lays out the installer window around the app $1 and writes the DMG $2. It signs nothing.
set -euo pipefail
cd "$(dirname "$0")/.."

[[ $# == 2 && $1 == *.app && -d $1 && $2 == *.dmg ]] || { echo "Pass the path to Leash.app and the DMG to write." >&2; exit 1; }
command -v dmgbuild > /dev/null || { echo "Install dmgbuild first: uv tool install dmgbuild" >&2; exit 1; }
[[ ! -e $2 ]] || { echo "$2 already exists." >&2; exit 1; }
dmgbuild -s scripts/dmg/settings.py -D app="$1" Leash "$2" > /dev/null
