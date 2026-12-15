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
  activate     Install or replace the extension and verify its release and build
  enable       Turn the filter on
  disable      Turn the filter off
  deactivate   Remove the system extension
  ping         Ask the extension for its version over XPC
  configure JSON   Send a FilterConfiguration as JSON with the menu bar app closed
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
  bash scripts/check-bundle-access.sh "$app"
  echo "signed $CONFIG build, team $team"
}

cmd_install() {
  local product="build/dd/Build/Products/$CONFIG/Leash.app"
  bash scripts/check-bundle-access.sh "$product"
  rm -rf "$APP"
  ditto "$product" "$APP"
  echo "installed $APP"
}

run_app() (
  local out
  out=$(mktemp)
  trap 'rm -f "$out"' EXIT
  if ! open -g -W -n --stderr "$out" "$APP" --args "$@" --quit; then
    cat "$out" >&2
    return 1
  fi
  cat "$out"
)

# Launch Services can report success even when Leash reports an error.
expect_reply() {
  local reply
  reply=$(run_app "$1") || return 1
  printf '%s\n' "$reply"
  if ! grep -Fxq "leash: $2" <<< "$reply"; then
    echo "Leash did not confirm $1." >&2
    return 1
  fi
}

cmd_activate() {
  local info release build delay reply
  info="$APP/Contents/Library/SystemExtensions/$EXT_ID.systemextension/Contents/Info.plist"
  release=$(plutil -extract CFBundleShortVersionString raw -o - "$info") || return 1
  build=$(plutil -extract CFBundleVersion raw -o - "$info") || return 1
  if [[ -z $release || -z $build ]]; then
    echo "The embedded filter is missing its release or build number." >&2
    return 1
  fi
  expect_reply --activate "request completed" || return 1
  # macOS can finish replacing the extension before its service answers.
  for delay in 0 1 2; do
    sleep "$delay"
    if reply=$(run_app --ping) && grep -Fxq "leash: ping: Leash Filter $release ($build)" <<< "$reply"; then
      printf '%s\n' "$reply"
      return 0
    fi
  done
  printf '%s\n' "$reply" "Activation completed, but Leash Filter $release ($build) did not answer." >&2
  return 1
}

# The menu bar app could send its old settings back after a reconnect.
require_closed() {
  if pgrep -f '^/Applications/Leash[.]app/Contents/MacOS/Leash( |$)' >/dev/null; then
    echo "Quit the installed Leash app before changing its saved settings." >&2
    return 1
  elif [[ $? != 1 ]]; then
    echo "Could not check whether Leash is open." >&2
    return 1
  fi
}

cmd_disarm() {
  rm -f "$MARKER"
}

cmd_arm() (
  local seconds=${1:?arm needs a number of seconds} token
  if [[ ! $seconds =~ ^[1-9][0-9]*$ ]]; then
    echo "Use a positive whole number of seconds." >&2
    return 1
  fi
  token=$(mktemp "$MARKER.XXXXXXXX")
  trap 'rm -f "$token"' EXIT
  printf '%s\n' "$token" > "$token"
  exec 3>build/revert.log
  # Publishing one token replaces every earlier timer without signalling any process.
  mv -f "$token" "$MARKER"
  (
    sleep "$seconds"
    [[ $(cat "$MARKER" 2>/dev/null) == "$token" ]] || exit 0
    "$SELF" disable && echo "leash: reverted, filter off"
  ) >&3 2>&1 &
  echo "filter turns off in $seconds s unless scripts/dev.sh keep runs first"
)

case "${1:-}" in
  build) cmd_build ;;
  install) cmd_install ;;
  activate) cmd_activate ;;
  enable) expect_reply --enable "filter enabled" ;;
  disable) expect_reply --disable "filter disabled" ;;
  deactivate) expect_reply --deactivate "request completed" ;;
  ping) run_app --ping ;;
  configure) require_closed; run_app --configure-json "${2:?configure needs JSON}" ;;
  snapshot) run_app --snapshot ;;
  history) run_app --history "${2:-1}" ;;
  used-so-far) require_closed; run_app --used-so-far "${2:?used-so-far needs gigabytes}" ;;
  packets) require_closed; run_app --packets "${2:?packets needs on or off}" ;;
  log) /usr/bin/log stream --predicate "subsystem BEGINSWITH \"$SUBSYSTEM\"" --info ;;
  arm) cmd_arm "${2:-}" ;;
  keep) cmd_disarm; echo "kept" ;;
  *) usage ;;
esac
