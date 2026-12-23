#!/bin/bash
# Exercise the development commands with a fake app and no access to the installed copy.
set -euo pipefail
cd "$(dirname "$0")"
root=$(mktemp -d)
trap 'rm -rf "$root"' EXIT
mkdir -p "$root"/{bin,scripts,build,Config}
fake_app="APP=\"\$PWD/Leash.app\""
sed "s|^APP=.*|$fake_app|" dev.sh > "$root/scripts/dev.sh"
grep -Fxq "$fake_app" "$root/scripts/dev.sh" || exit 1
cp check-bundle-access.sh check-release.sh signing.sh "$root/scripts/"
cp ../Config/Leash.entitlements ../Config/LeashFilter.entitlements "$root/Config/"
cd "$root"
cat > bin/open <<'MOCK'
#!/bin/bash
set -eu
while [[ $1 != --stderr ]]; do shift; done
out=$2
[[ $3 == "$PWD/Leash.app" && $4 == --args ]] || exit 2
echo "$5" >> calls
case "$5" in
  --activate | --activate-older) echo "leash: $ACTIVATION" > "$out" ;;
  --deactivate) echo "leash: $REMOVAL" > "$out" ;;
  --ping)
    case $PING in
      missing) echo "leash: ping failed: 4099" > "$out" ;;
      build-only) echo 'leash: ping: Leash Filter 12' > "$out" ;;
      stale) echo 'leash: ping: Leash Filter 1.1 (120)' > "$out" ;;
      previous) echo 'leash: ping: Leash Filter 1.0 (12)' > "$out" ;;
      retry)
        if [[ ! -e tried ]]; then
          touch tried
          echo 'leash: ping: Leash Filter 1.0 (12)' > "$out"
        else
          echo 'leash: ping: Leash Filter 1.1 (12)' > "$out"
        fi ;;
    esac ;;
  --disable)
    echo "$DISABLE" > "$out"
    [[ $LAUNCH == ok ]] || exit 1 ;;
  --enable) echo 'leash: filter enabled' > "$out" ;;
  --history) echo 'leash: history failed: unsupported' > "$out" ;;
  --configure-json) echo 'leash: configuration applied' > "$out" ;;
  *) exit 3 ;;
esac
MOCK
cat > bin/mktemp <<'MOCK'
#!/bin/bash
case "$*" in
  *revert-armed*)
    if [[ $TIMER == fail ]]; then exit 1; fi
    if [[ $TIMER == slow ]]; then sleep 0.3; fi ;;
esac
exec /usr/bin/mktemp "$@"
MOCK
cat > bin/plutil <<'MOCK'
#!/bin/bash
[[ $1 == -extract && $6 == "$PWD/Leash.app/Contents/Library/SystemExtensions/me.sectiontn.leash.filter.systemextension/Contents/Info.plist" ]] || exit 1
case $2 in
  CFBundleShortVersionString) echo "${RELEASE-1.1}" ;;
  CFBundleVersion) echo "${BUILD-12}" ;;
  *) exit 1 ;;
esac
MOCK
printf '%s\n' '#!/bin/bash' 'echo signal >> calls' > bin/pkill
printf '%s\n' '#!/bin/bash' 'echo "$*" >> codesign.calls' > bin/codesign
cat > bin/pgrep <<'MOCK'
#!/bin/bash
case $RUNNING in
  yes) exit 0 ;;
  no) exit 1 ;;
  *) exit 2 ;;
esac
MOCK
chmod +x bin/* scripts/dev.sh
export PATH="$root/bin:$PATH"
export ACTIVATION='request completed' PING=missing RUNNING=no LAUNCH=ok TIMER=normal
export DISABLE='leash: filter disable failed: denied'
dev=scripts/dev.sh
fail() { echo "Failed: $*" >&2; exit 1; }

# Print each value of the array $2 in the property list $1, one per line.
plist_values() {
  local i=0 value
  while value=$(/usr/libexec/PlistBuddy -c "Print :$2:$i" "$1" 2> /dev/null); do
    echo "$value"
    i=$((i + 1))
  done
}

export CONFIG=Release
product=build/dd/Build/Products/$CONFIG/Leash.app
extension=$product/Contents/Library/SystemExtensions/me.sectiontn.leash.filter.systemextension
mkdir Leash.app
touch Leash.app/previous
(
  umask 022
  mkdir -p "$product/Contents/MacOS" "$extension/Contents/MacOS"
  touch "$product/Contents/Info.plist" "$extension/Contents/Info.plist"
  touch "$product/Contents/MacOS/Leash" "$extension/Contents/MacOS/me.sectiontn.leash.filter"
  chmod 755 "$product/Contents/MacOS/Leash" "$extension/Contents/MacOS/me.sectiontn.leash.filter"
  mkdir -p "$product/Contents/Resources/Base.lproj"
  touch "$product/Contents/embedded.provisionprofile" "$extension/Contents/embedded.provisionprofile"
  touch "$product/Contents/Resources/Base.lproj/Main.strings"
  touch "$product/Contents/Resources/helper"
  chmod 755 "$product/Contents/Resources/helper"
)
reject_permissions() {
  local path=$1 mode=$2 original
  original=$(stat -f '%Lp' "$path")
  chmod "$mode" "$path"
  if "$dev" install > install.log 2>&1; then fail "installed $path with mode $mode"; fi
  [[ -f Leash.app/previous ]] || fail "removed the installed app before checking $path"
  grep -Fq "$path" install.log || fail "install missed $path"
  if bash scripts/check-release.sh "$product" > release.log 2>&1; then fail "accepted $path with mode $mode"; fi
  grep -Fq "$path" release.log || fail "release check missed $path"
  chmod "$original" "$path"
}
reject_permissions "$extension/Contents/Info.plist" 600
reject_permissions "$extension" 700
reject_permissions "$product/Contents/Library/SystemExtensions" 750
reject_permissions "$extension/Contents/MacOS/me.sectiontn.leash.filter" 744
reject_permissions "$product/Contents/MacOS/Leash" 700
reject_permissions "$product/Contents/Info.plist" 640
reject_permissions "$product/Contents/embedded.provisionprofile" 600
reject_permissions "$extension/Contents/embedded.provisionprofile" 600
reject_permissions "$product/Contents/Resources/Base.lproj" 700
reject_permissions "$product/Contents/Resources/Base.lproj/Main.strings" 640
reject_permissions "$product/Contents/Resources/helper" 744
if CONFIG=Missing "$dev" install > install.log 2>&1; then fail "installed a missing build"; fi
[[ -f Leash.app/previous ]] || fail "removed the installed app without a replacement"
"$dev" install
[[ ! -e Leash.app/previous && -f Leash.app/Contents/Info.plist ]] || fail "valid app was not installed"
bash scripts/check-bundle-access.sh Leash.app

(umask 077; echo profile > private.provisionprofile)
xattr -w com.apple.quarantine '0081;00000000;Test;' private.provisionprofile
# Archives have no embedded profile, so sign_bundles creates both copies.
rm -f "${product:?}/Contents/embedded.provisionprofile" "${extension:?}/Contents/embedded.provisionprofile"
(
  # shellcheck source=scripts/signing.sh
  source scripts/signing.sh
  sign_bundles "$product" TESTID private.provisionprofile private.provisionprofile TEAM123456 build
)
for copy in "$product/Contents/embedded.provisionprofile" "$extension/Contents/embedded.provisionprofile"; do
  [[ $(stat -f '%Lp' "$copy") == 644 ]] || fail "embedded $copy without read access for others"
  if xattr -p com.apple.quarantine "$copy" > /dev/null 2>&1; then fail "kept quarantine on $copy"; fi
done
[[ $(grep -c -- '--sign TESTID' codesign.calls) == 2 ]] || fail "expected the filter and the app to be signed"
grep -Fq TEAM123456.me.sectiontn.leash.filter build/LeashFilter.entitlements || fail "missing the filter application identifier"
if grep -q 'spks\|temporary-exception' build/Leash.entitlements; then fail "an app without Sparkle got its exception"; fi
for target in Leash LeashFilter; do
  [[ $(plist_values "build/$target.entitlements" com.apple.developer.networking.networkextension) == content-filter-provider ]] \
    || fail "changed the store content filter value of $target"
done
if grep -q -- '--timestamp' codesign.calls; then fail "a store or development build asked for a secure timestamp"; fi

# A Developer ID build with Sparkle signs Sparkle's parts first and lets the app reach Sparkle's installer.
direct=build/direct/Leash.app
(
  umask 022
  mkdir -p build/direct
  ditto "$product" "$direct"
  sparkle="$direct/Contents/Frameworks/Sparkle.framework/Versions/B"
  mkdir -p "$sparkle/XPCServices/Installer.xpc" "$sparkle/XPCServices/Downloader.xpc" "$sparkle/Updater.app"
  touch "$sparkle/Autoupdate"
  chmod 755 "$sparkle/Autoupdate"
)
: > codesign.calls
(
  # shellcheck source=scripts/signing.sh
  source scripts/signing.sh
  sign_bundles "$direct" TESTID private.provisionprofile private.provisionprofile TEAM123456 build/direct developer-id
)
signed=$(grep -- '--sign TESTID' codesign.calls)
order='Installer.xpc Downloader.xpc Autoupdate Updater.app Sparkle.framework me.sectiontn.leash.filter.systemextension Leash.app '
[[ $(sed -E 's|.*/||' <<< "$signed" | tr '\n' ' ') == "$order" ]] || fail "the parts were not signed inside out"
[[ $(grep -c -- '--timestamp' <<< "$signed") == 7 ]] || fail "a Developer ID part was signed without a secure timestamp"
[[ $(grep -c -- '--options runtime' <<< "$signed") == 7 ]] || fail "a part was signed without the hardened runtime"
[[ $(grep -- '--preserve-metadata=entitlements' <<< "$signed" | sed -E 's|.*/||') == Downloader.xpc ]] \
  || fail "a part other than the Downloader kept Sparkle's entitlements"
exception=com.apple.security.temporary-exception.mach-lookup.global-name
[[ $(plist_values build/direct/Leash.entitlements "$exception" | tr '\n' ' ') == 'me.sectiontn.leash-spks me.sectiontn.leash-spki ' ]] \
  || fail "the app can't reach Sparkle's installer"
if grep -q 'temporary-exception' build/direct/LeashFilter.entitlements; then fail "the filter got Sparkle's exception"; fi
for target in Leash LeashFilter; do
  [[ $(plist_values "build/direct/$target.entitlements" com.apple.developer.networking.networkextension) \
    == content-filter-provider-systemextension ]] || fail "$target does not hold only the Developer ID content filter value"
done
: > codesign.calls
if (
  # shellcheck source=scripts/signing.sh
  source scripts/signing.sh
  sign_bundles "$direct" TESTID private.provisionprofile private.provisionprofile TEAM123456 build/direct developer_id
) 2> channel.log; then fail "signed with an unknown channel"; fi
[[ ! -s codesign.calls ]] || fail "an unknown channel still signed a part"
grep -Fq "unknown signing channel 'developer_id'" channel.log || fail "an unknown channel failed without saying why"

# Before an upload, every program must hold a signature that notarization accepts. These use the real codesign.
notarizable() (
  PATH=/usr/bin:/bin
  # shellcheck source=scripts/signing.sh
  source scripts/signing.sh
  check_notarizable "$@"
)
mkdir -p Notary.app/Contents/MacOS Notary.app/Contents/Resources
echo text > Notary.app/Contents/Resources/note.txt
if notarizable Notary.app TEAM123456 2> notary.log; then fail "accepted an app without a program"; fi
grep -Fq 'found no program' notary.log || fail "an app without a program failed for another reason"
cp /usr/bin/true Notary.app/Contents/MacOS/tool
/usr/bin/codesign --remove-signature Notary.app/Contents/MacOS/tool
if notarizable Notary.app TEAM123456 2> notary.log; then fail "accepted an unsigned program"; fi
grep -Fq 'tool is not signed' notary.log || fail "an unsigned program failed for another reason"
/usr/bin/codesign --force --sign - Notary.app/Contents/MacOS/tool 2> /dev/null
if notarizable Notary.app TEAM123456 2> notary.log; then fail "accepted a program without the hardened runtime"; fi
grep -Fq 'without the hardened runtime' notary.log || fail "a program without the hardened runtime failed for another reason"
/usr/bin/codesign --force --sign - --options runtime Notary.app/Contents/MacOS/tool 2> /dev/null
if notarizable Notary.app TEAM123456 2> notary.log; then fail "accepted a program without a secure timestamp"; fi
grep -Fq 'no secure timestamp' notary.log || fail "a program without a timestamp failed for another reason"
# A fake codesign answers for the certificate, which no test machine has.
signature='CodeDirectory v=20500 size=257 flags=0x10000(runtime) hashes=2+2 location=embedded
Authority=Developer ID Application: Someone (TEAM123456)
Timestamp=1 Jan 2027 at 10:00:00
TeamIdentifier=TEAM123456'
notarizable_as() (
  # shellcheck source=scripts/signing.sh
  source scripts/signing.sh
  codesign() { echo "$details_of_tool"; }
  details_of_tool=$1
  check_notarizable Notary.app TEAM123456
)
notarizable_as "$signature" 2> notary.log || fail "refused a program that notarization accepts"
for change in 's/Developer ID Application/Apple Development/' 's/^TeamIdentifier=.*/TeamIdentifier=OTHERTEAM1/'; do
  if notarizable_as "$(sed "$change" <<< "$signature")" 2> notary.log; then fail "accepted a signature changed by $change"; fi
  grep -Fq 'is not signed with the Developer ID of team TEAM123456' notary.log || fail "$change failed for another reason"
done

if "$dev" activate; then fail "activation without a reachable service"; fi
PING=build-only
if "$dev" activate; then fail "activation accepted a build without a release"; fi
PING=previous
if "$dev" activate; then fail "activation accepted the same build from an older release"; fi
[[ $("$dev" ping) == 'leash: ping: Leash Filter 1.0 (12)' ]] || fail "cannot query the old version before an upgrade"
PING=stale
if "$dev" activate; then fail "activation with a different build"; fi
: > calls
if RELEASE='' "$dev" activate; then fail "activation without a release"; fi
if BUILD='' "$dev" activate; then fail "activation without a build"; fi
[[ ! -s calls ]] || fail "activation started with incomplete version information"
PING=retry
"$dev" activate
[[ $(grep -cx -- '--ping' calls) == 2 ]] || fail "expected one retry after the wrong release answered"
: > calls
"$dev" activate-older
grep -qx -- --activate-older calls || fail "activate-older did not pass --activate-older to the app"
if ACTIVATION="kept build 1797375160 instead of 4.1" "$dev" activate 2> kept.log; then fail "activation accepted a kept build"; fi
grep -Fq "dev.sh activate-older" kept.log || fail "a kept build did not point to activate-older"
ACTIVATION='request completes after reboot'
if "$dev" activate; then fail "activation still waiting on a reboot"; fi
export REMOVAL='request failed: denied'
if "$dev" deactivate; then fail "deactivation denied by macOS"; fi
REMOVAL='request completes after reboot'
if "$dev" deactivate; then fail "deactivation still waiting on a reboot"; fi
REMOVAL='request completed'
"$dev" deactivate
RUNNING=yes
"$dev" history
if "$dev" configure '{}'; then fail "overwriting the open app's configuration"; fi
if "$dev" used-so-far 1; then fail "overwriting usage in the open app"; fi
if "$dev" packets off; then fail "changing the open app's packet switch"; fi
RUNNING=error
if "$dev" configure '{}'; then fail "unreadable process list"; fi
if grep -Eq -- '--configure-json|--used-so-far|--packets' calls; then fail "unsafe write"; fi
RUNNING=no
"$dev" configure '{}'
grep -qx -- '--configure-json' calls || fail "did not send configuration when closed"
RUNNING=yes
if "$dev" disable; then fail "failed to save the switch"; fi
DISABLE=''
if "$dev" disable; then fail "empty result"; fi
DISABLE='leash: filter disabled'
LAUNCH=failed
if "$dev" disable; then fail "ignoring a launch failure"; fi
LAUNCH=ok
"$dev" disable
"$dev" enable
if grep -q signal calls; then fail "signalled another app"; fi
: > calls
DISABLE='leash: filter disable failed: denied'
"$dev" arm 1
sleep 2
grep -q 'failed: denied' build/revert.log || fail "missing timer failure"
if grep -q 'reverted' build/revert.log; then fail "claimed success after timer failure"; fi
DISABLE='leash: filter disabled'
: > calls
"$dev" arm 1
"$dev" keep
sleep 2
[[ ! -s calls ]] || fail "canceled timer fired"
mv build/revert.log build/previous.log
mkdir build/revert.log
if "$dev" arm 1; then fail "armed with an unusable log"; fi
rmdir build/revert.log
TIMER=slow
"$dev" arm 1 & first=$!
"$dev" arm 1 & second=$!
wait "$first"
wait "$second"
TIMER=fail
if "$dev" arm 1; then fail "could not allocate timer"; fi
if "$dev" arm invalid; then fail "accepted an invalid delay"; fi
sleep 2
[[ $(cat calls) == --disable ]] || fail "expected one disable after rearming"
grep -q 'reverted, filter off' build/revert.log || fail "missing timer result"

# The build number is read from the shared settings file in every form Xcode accepts.
eval "$(sed -n '/^project_build()/,/^}/p' scripts/dev.sh)"
for line in 'CURRENT_PROJECT_VERSION = 5' 'CURRENT_PROJECT_VERSION=5' 'CURRENT_PROJECT_VERSION = 5 // store build' \
  '  CURRENT_PROJECT_VERSION = 5 '; do
  printf 'ARCHS = arm64\n%s\n' "$line" > Config/Leash.xcconfig
  [[ $(project_build) == 5 ]] || fail "could not read the build from: $line"
done
printf 'CURRENT_PROJECT_VERSION = 5\nCURRENT_PROJECT_VERSION = 6\n' > Config/Leash.xcconfig
if project_build 2> /dev/null; then fail "accepted two build numbers"; fi
printf '// CURRENT_PROJECT_VERSION = 5\n' > Config/Leash.xcconfig
if project_build 2> /dev/null; then fail "read a build number from a comment"; fi
echo "Development command checks passed."
