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
  activate-older   Same, but also replace a newer installed extension (to go back to an older build)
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

# Development builds sort after the store build they follow and before the next one.
project_build() {
  local builds
  builds=$(sed -nE 's|^[[:space:]]*CURRENT_PROJECT_VERSION[[:space:]]*=[[:space:]]*([0-9]+)[[:space:]]*(//.*)?$|\1|p' Config/Leash.xcconfig)
  [[ $builds =~ ^[0-9]+$ ]] || { echo "Expected one CURRENT_PROJECT_VERSION in Config/Leash.xcconfig, found: $builds" >&2; return 1; }
  echo "$builds"
}

has_profiles() { [ -f "$PROFILES/App.provisionprofile" ] && [ -f "$PROFILES/Filter.provisionprofile" ]; }

# shellcheck source=scripts/signing.sh
source scripts/signing.sh

cmd_build() {
  has_profiles || { echo "Put App.provisionprofile and Filter.provisionprofile in $PROFILES" >&2; exit 1; }
  decode_profile "$PROFILES/App.provisionprofile" build/App.profile.plist
  decode_profile "$PROFILES/Filter.provisionprofile" build/Filter.profile.plist
  local identity team app
  identity=$(profile_identity build/App.profile.plist build/Filter.profile.plist)
  [ -n "$identity" ] || { echo "No certificate in the keychain matches the profiles" >&2; exit 1; }
  team=$(plutil -extract TeamIdentifier.0 raw -o - build/App.profile.plist)
  local base
  base=$(project_build) || exit 1
  xcodebuild -project Leash.xcodeproj -scheme Leash -configuration "$CONFIG" -arch arm64 -derivedDataPath build/dd -onlyUsePackageVersionsFromResolvedFile \
    CURRENT_PROJECT_VERSION="$base.$(date +%s)" DEVELOPMENT_TEAM="$team" TeamIdentifierPrefix="$team." \
    CODE_SIGNING_ALLOWED=NO build > build/xcodebuild.log 2>&1 \
    || { grep -E 'error:' build/xcodebuild.log | sort -u; exit 1; }
  app=build/dd/Build/Products/$CONFIG/Leash.app
  sign_bundles "$app" "$identity" "$PROFILES/App.provisionprofile" "$PROFILES/Filter.provisionprofile" "$team" build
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
  if ! reply=$(expect_reply "${1:---activate}" "request completed" 2>&1); then
    printf '%s\n' "$reply" >&2
    if grep -q '^leash: kept build ' <<< "$reply"; then
      echo "The installed extension is newer than this build. Run scripts/dev.sh activate-older to replace it." >&2
    fi
    return 1
  fi
  printf '%s\n' "$reply"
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
  activate-older) cmd_activate --activate-older ;;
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
