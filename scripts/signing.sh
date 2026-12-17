# Signing helpers shared by dev.sh and build-appstore.sh. Source it from the repository root.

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
write_entitlements() {
  sed "s/\$(TeamIdentifierPrefix)/$3./g" "Config/$1.entitlements" > "$4"
  /usr/libexec/PlistBuddy -c "Add :com.apple.application-identifier string $3.$2" \
    -c "Add :com.apple.developer.team-identifier string $3" "$4" > /dev/null
}

# Embed the profiles and sign the filter, then the app around it.
# Arguments: app, identity, app profile, filter profile, team, directory for the entitlements.
sign_bundles() {
  local app=$1 identity=$2 app_profile=$3 filter_profile=$4 team=$5 dir=$6
  local ext="$app/Contents/Library/SystemExtensions/$LEASH_FILTER_ID.systemextension"
  write_entitlements Leash "$LEASH_APP_ID" "$team" "$dir/Leash.entitlements"
  write_entitlements LeashFilter "$LEASH_FILTER_ID" "$team" "$dir/LeashFilter.entitlements"
  # The installed copy belongs to root, so every file must stay readable by others.
  install -m 0644 "$filter_profile" "$ext/Contents/embedded.provisionprofile"
  install -m 0644 "$app_profile" "$app/Contents/embedded.provisionprofile"
  # A profile downloaded in a browser carries quarantine, which the installer package would keep.
  xattr -c "$ext/Contents/embedded.provisionprofile" "$app/Contents/embedded.provisionprofile"
  codesign --force --sign "$identity" --options runtime --entitlements "$dir/LeashFilter.entitlements" "$ext"
  codesign --force --sign "$identity" --options runtime --entitlements "$dir/Leash.entitlements" "$app"
  codesign --verify --strict --deep "$app"
  bash scripts/check-bundle-access.sh "$app"
}
