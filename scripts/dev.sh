#!/bin/bash
# Builds, signs and drives a development copy of Leash. Needs both development profiles in Config/profiles.
set -euo pipefail
SELF="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
cd "$(dirname "$0")/.."

SUBSYSTEM=me.sectiontn.leash
EXT_ID=$SUBSYSTEM.filter
APP=/Applications/Leash.app
CONFIG=${CONFIG:-Debug}
PROFILES=Config/profiles
MARKER=build/revert-armed

usage() {
  cat <<'EOF'
Usage: scripts/dev.sh <command>

  build        Build and sign with the certificate both profiles allow (CONFIG=Debug or Release)
  install      Copy the app to /Applications
  activate     Install or replace the system extension (approve it in System Settings the first time)
  enable       Turn the filter on
  disable      Turn the filter off
  deactivate   Remove the system extension
  ping         Ask the extension for its version over XPC
  configure JSON   Send a FilterConfiguration as JSON
  snapshot     Print what the extension counts right now, as JSON
  history [DAYS]  Print the saved usage of the last DAYS days (default 1, today) on the current plan, as JSON
  used-so-far GB  Correct the current plan's period total to GB (the carrier's figure)
  packets on|off   Switch packet counting
  log          Stream the extension's log
  arm SECONDS  Turn the filter off after SECONDS unless `keep` runs first
  keep         Cancel a pending `arm`
EOF
}

mkdir -p build

has_profiles() { [ -f "$PROFILES/App.provisionprofile" ] && [ -f "$PROFILES/Filter.provisionprofile" ]; }

decode_profile() { security cms -D -i "$PROFILES/$1.provisionprofile" > "build/$1.profile.plist" 2>/dev/null; }

# SHA-1 of every certificate profile $1 allows, uppercase, one per line.
profile_certs() {
  local i=0 data
  while data=$(plutil -extract "DeveloperCertificates.$i" raw -o - "build/$1.profile.plist" 2>/dev/null); do
    printf '%s' "$data" | base64 -D | shasum -a 1 | awk '{ print toupper($1) }'
    i=$((i + 1))
  done
}

# The keychain identity both profiles allow, by SHA-1.
profile_identity() {
  local hash
  for hash in $(security find-identity -v -p codesigning | awk '/\) [0-9A-F]{40} / { print $2 }'); do
    if profile_certs App | grep -x "$hash" >/dev/null && profile_certs Filter | grep -x "$hash" >/dev/null; then
      echo "$hash"
      return
    fi
  done
}

cmd_build() {
  has_profiles || { echo "Put App.provisionprofile and Filter.provisionprofile in $PROFILES" >&2; exit 1; }
  decode_profile App
  decode_profile Filter
  local identity team app ext target name id
  identity=$(profile_identity)
  [ -n "$identity" ] || { echo "No certificate in the keychain matches the profiles" >&2; exit 1; }
  team=$(plutil -extract TeamIdentifier.0 raw -o - build/App.profile.plist)
  xcodebuild -project Leash.xcodeproj -scheme Leash -configuration "$CONFIG" -arch arm64 -derivedDataPath build/dd \
    CURRENT_PROJECT_VERSION="$(date +%s)" DEVELOPMENT_TEAM="$team" TeamIdentifierPrefix="$team." \
    CODE_SIGNING_ALLOWED=NO build > build/xcodebuild.log 2>&1 \
    || { grep -E 'error:' build/xcodebuild.log | sort -u; exit 1; }
  app=build/dd/Build/Products/$CONFIG/Leash.app
  ext=$app/Contents/Library/SystemExtensions/$EXT_ID.systemextension
  for target in Leash:$SUBSYSTEM LeashFilter:$EXT_ID; do
    IFS=: read -r name id <<< "$target"
    sed "s/\$(TeamIdentifierPrefix)/$team./g" "Config/$name.entitlements" > "build/$name.entitlements"
    /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$id" \
      -c "Add :com.apple.developer.team-identifier string $team" "build/$name.entitlements" > /dev/null
  done
  cp "$PROFILES/Filter.provisionprofile" "$ext/Contents/embedded.provisionprofile"
  cp "$PROFILES/App.provisionprofile" "$app/Contents/embedded.provisionprofile"
  codesign --force --sign "$identity" --options runtime --entitlements build/LeashFilter.entitlements "$ext"
  codesign --force --sign "$identity" --options runtime --entitlements build/Leash.entitlements "$app"
  codesign --verify --strict --deep "$app"
  echo "signed $CONFIG build, team $team"
}

run_app() {
  local out; out=$(mktemp)
  if [ "$1" = --history ]; then
    open -g -W -n --stderr "$out" "$APP" --args "$@" --quit
  else
    pkill -x Leash 2>/dev/null || true
    open -W -n --stderr "$out" "$APP" --args "$@" --quit
  fi
  cat "$out"; rm -f "$out"
}

# The marker holds the pending job's PID and token, so only the latest arm can fire.
cmd_disarm() {
  [ -f "$MARKER" ] && kill "$(cut -d' ' -f1 "$MARKER")" 2>/dev/null || true
  rm -f "$MARKER"
}

cmd_arm() {
  local seconds=${1:?arm needs a number of seconds}
  local token="$RANDOM$RANDOM"
  cmd_disarm
  ( sleep "$seconds"
    [ "$(cut -d' ' -f2 "$MARKER" 2>/dev/null)" = "$token" ] \
      && { rm -f "$MARKER"; "$SELF" disable; echo "leash: reverted, filter off" >&2; } ) > build/revert.log 2>&1 &
  echo "$! $token" > "$MARKER"
  echo "filter turns off in $seconds s unless scripts/dev.sh keep runs first"
}

case "${1:-}" in
  build) cmd_build ;;
  install) rm -rf "$APP"; ditto "build/dd/Build/Products/$CONFIG/Leash.app" "$APP"; echo "installed $APP" ;;
  activate) run_app --activate ;;
  enable) run_app --enable ;;
  disable) run_app --disable ;;
  deactivate) run_app --deactivate ;;
  ping) run_app --ping ;;
  configure) run_app --configure-json "${2:?configure needs JSON}" ;;
  snapshot) run_app --snapshot ;;
  history) run_app --history "${2:-1}" ;;
  used-so-far) run_app --used-so-far "${2:?used-so-far needs gigabytes}" ;;
  packets) run_app --packets "${2:?packets needs on or off}" ;;
  log) /usr/bin/log stream --predicate "subsystem BEGINSWITH \"$SUBSYSTEM\"" --info ;;
  arm) cmd_arm "${2:-}" ;;
  keep) cmd_disarm; echo "kept" ;;
  *) usage ;;
esac
