#!/bin/sh
# Copies the release signing key into the GitHub repository's secrets, so the
# release workflow signs every build with the same key (needed for updates
# to install over each other). Needs the GitHub CLI, signed in: gh auth login
#
# usage: tool/set_release_secrets.sh [key.properties]   (default ~/.my-day/key.properties)
set -eu
props=${1:-$HOME/.my-day/key.properties}
get() { sed -n "s/^$1=//p" "$props"; }
store=$(get storeFile)
base64 < "$store" | tr -d '\n' | gh secret set ANDROID_KEYSTORE_BASE64
get storePassword | gh secret set ANDROID_KEYSTORE_PASSWORD
get keyAlias | gh secret set ANDROID_KEY_ALIAS
get keyPassword | gh secret set ANDROID_KEY_PASSWORD
echo "Done. Run the 'Release app' workflow again to publish a build signed with this key."
