#!/bin/bash
# Opens each screen of the preview with sample data and saves a picture of it in the given folder.
# The pictures show the whole screen, so run this on a machine that holds nothing private.
set -euo pipefail
out=${1:?Give a folder for the pictures.}
cd "$(dirname "$0")/.."
leash="build/Leash Preview.app/Contents/MacOS/Leash"
mkdir -p "$out"
failed=0

# show NAME ARGUMENTS...: a name that starts with popover also opens the menu bar item.
show() {
  local name=$1 pid
  shift
  # The preview opens at its last size, which would hide the size asked for.
  defaults delete me.sectiontn.leash.preview "NSWindow Frame main" > /dev/null 2>&1 || true
  "$leash" "$@" > "$out/$name.log" 2>&1 &
  pid=$!
  sleep 4
  if [[ $name == popover* ]]; then
    osascript -e "tell application \"System Events\" to click menu bar item 1 of menu bar 2 of (first process whose unix id is $pid)" \
      > /dev/null 2>> "$out/$name.log" || { echo "$name: the menu bar item did not open" >&2; failed=1; }
    sleep 2
  fi
  screencapture -x "$out/$name.png"
  if ! kill "$pid" 2> /dev/null; then echo "$name: Leash quit by itself" >&2; cat "$out/$name.log" >&2; failed=1; fi
  wait "$pid" 2> /dev/null || true
}

for look in Light Dark; do
  show "popover-$look" -LeashDemoState room "-LeashDemo$look"
  show "plan-$look" -LeashDemoScreen plans "-LeashDemo$look"
  show "history-$look" -LeashDemoScreen history "-LeashDemo$look"
  show "setup-$look" -LeashDemoScreen setup "-LeashDemo$look"
done
show popover-spent -LeashDemoState spent
show plan-small -LeashDemoScreen plans -LeashDemoSize 760x520
show plan-paused -LeashDemoScreen plans -LeashDemoState paused
show plan-off -LeashDemoScreen off
show hours -LeashDemoScreen hours
show welcome -LeashDemoScreen setup -LeashDemoSetup welcome
show setup-waiting -LeashDemoScreen setup -LeashDemoSetup stillWaiting
show add -LeashDemoScreen add
show edit -LeashDemoScreen edit
show settings -LeashDemoScreen settings
show appearance -LeashDemoScreen appearance
exit "$failed"
