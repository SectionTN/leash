# Signing helpers shared by dev.sh, build-appstore.sh and build-dmg.sh. Source it from the repository root.

LEASH_APP_ID=me.sectiontn.leash
LEASH_FILTER_ID=$LEASH_APP_ID.filter

# Decode the profile $1 into the property list $2.
decode_profile() { security cms -D -i "$1" > "$2" 2>/dev/null; }

# SHA-1 of every certificate the decoded profile $1 allows, uppercase, one per line.
profile_certs() {
  local i=0 data
  while data=$(plutil -extract "DeveloperCertificates.$i" raw -o - "$1" 2>/dev/null); do
    printf '%s' "$data" | base64 -D | shasum -a 1 | awk '{ print toupper($1) }'
    i=$((i + 1))
  done
}

# The keychain identity that both decoded profiles $1 and $2 allow, by SHA-1.
profile_identity() {
  local hash
  for hash in $(security find-identity -v -p codesigning | awk '/\) [0-9A-F]{40} / { print $2 }'); do
    if profile_certs "$1" | grep -x "$hash" >/dev/null && profile_certs "$2" | grep -x "$hash" >/dev/null; then
      echo "$hash"
      return
    fi
  done
}

# Write the entitlements of target $1 (Leash or LeashFilter) for bundle ID $2 and team $3 to $4.
# $5 is the app being signed and $6 the channel, developer-id outside the App Store.
write_entitlements() {
  local target=$1 id=$2 team=$3 out=$4 app=$5 channel=${6-}
  sed "s/\$(TeamIdentifierPrefix)/$team./g" "Config/$target.entitlements" > "$out"
  /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $team.$id" \
    -c "Add :com.apple.developer.team-identifier string $team" "$out" > /dev/null
  # Outside the App Store, Apple requires the system extension form of the content filter entitlement.
  if [[ $channel == developer-id ]]; then
    /usr/libexec/PlistBuddy \
      -c "Set :com.apple.developer.networking.networkextension:0 content-filter-provider-systemextension" "$out" > /dev/null
  fi
  # Sparkle's installer answers on two services that a sandboxed app reaches only through this exception.
  if [[ $target == Leash && -d $app/Contents/Frameworks/Sparkle.framework ]]; then
    local key=com.apple.security.temporary-exception.mach-lookup.global-name
    /usr/libexec/PlistBuddy -c "Add :$key array" -c "Add :$key:0 string $id-spks" -c "Add :$key:1 string $id-spki" \
      "$out" > /dev/null
  fi
}

# Sign Sparkle's parts inside out before the app, as Sparkle's sandboxing guide does.
# Only the Downloader keeps the entitlements Sparkle gave it. Arguments: app, identity, then extra codesign options.
sign_updater() {
  local app=$1 identity=$2
  shift 2
  local sparkle="$app/Contents/Frameworks/Sparkle.framework"
  local parts="$sparkle/Versions/B"
  [[ -d $sparkle ]] || return 0
  codesign --force --sign "$identity" --options runtime "$@" "$parts/XPCServices/Installer.xpc"
  codesign --force --sign "$identity" --options runtime --preserve-metadata=entitlements "$@" \
    "$parts/XPCServices/Downloader.xpc"
  codesign --force --sign "$identity" --options runtime "$@" "$parts/Autoupdate"
  codesign --force --sign "$identity" --options runtime "$@" "$parts/Updater.app"
  codesign --force --sign "$identity" --options runtime "$@" "$sparkle"
}

# Embed the profiles and sign the updater and the filter, then the app around them.
# Arguments: app, identity, app profile, filter profile, team, directory for the entitlements, and the channel.
# The developer-id channel also adds the secure timestamps that notarization requires.
sign_bundles() {
  local app=$1 identity=$2 app_profile=$3 filter_profile=$4 team=$5 dir=$6 channel=${7-}
  local ext="$app/Contents/Library/SystemExtensions/$LEASH_FILTER_ID.systemextension"
  local extra=()
  case $channel in
    '') ;;
    developer-id) extra=(--timestamp) ;;
    *)
      echo "error: unknown signing channel '$channel', expected developer-id or nothing" >&2
      return 1
      ;;
  esac
  write_entitlements Leash "$LEASH_APP_ID" "$team" "$dir/Leash.entitlements" "$app" "$channel"
  write_entitlements LeashFilter "$LEASH_FILTER_ID" "$team" "$dir/LeashFilter.entitlements" "$app" "$channel"
  # The installed copy belongs to root, so every file must stay readable by others.
  install -m 0644 "$filter_profile" "$ext/Contents/embedded.provisionprofile"
  install -m 0644 "$app_profile" "$app/Contents/embedded.provisionprofile"
  # A profile downloaded in a browser carries quarantine, which the installer package would keep.
  xattr -c "$ext/Contents/embedded.provisionprofile" "$app/Contents/embedded.provisionprofile"
  sign_updater "$app" "$identity" ${extra[@]+"${extra[@]}"}
  codesign --force --sign "$identity" --options runtime ${extra[@]+"${extra[@]}"} --entitlements "$dir/LeashFilter.entitlements" "$ext"
  codesign --force --sign "$identity" --options runtime ${extra[@]+"${extra[@]}"} --entitlements "$dir/Leash.entitlements" "$app"
  codesign --verify --strict --deep "$app"
  bash scripts/check-bundle-access.sh "$app"
}

# Fail unless every program in the app $1 has team $2's Developer ID, the hardened runtime and a secure timestamp.
check_notarizable() {
  local app=$1 team=$2 file details programs=0
  while IFS= read -r -d '' file; do
    [[ $(file -b "$file") == *Mach-O* ]] || continue
    programs=$((programs + 1))
    details=$(codesign -dvv "$file" 2>&1) || { echo "error: $file is not signed" >&2; return 1; }
    grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\(([a-z-]+,)*runtime[,)]' <<< "$details" \
      || { echo "error: $file is signed without the hardened runtime" >&2; return 1; }
    grep -q '^Timestamp=' <<< "$details" || { echo "error: $file has no secure timestamp" >&2; return 1; }
    grep -q '^Authority=Developer ID Application: ' <<< "$details" && grep -Fxq "TeamIdentifier=$team" <<< "$details" \
      || { echo "error: $file is not signed with the Developer ID of team $team" >&2; return 1; }
  done < <(find "$app" -type f -print0)
  ((programs > 0)) || { echo "error: found no program inside $app" >&2; return 1; }
}
