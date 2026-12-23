#!/bin/bash
# Build, sign and notarize a release, then upload it to GitHub as a draft:
#   ./release.sh 1.2.0 "What changed"
# Nothing reaches users until the draft is published. After that, installed copies update themselves:
#   gh release edit v1.2.0 -R designxdevelop/AWDLControlPlus --draft=false
#
# Needs, on this Mac: the Developer ID certificate, Xcode signed in to the team (Settings > Accounts),
# the update-signing key in the login keychain, and gh signed in.
set -euo pipefail
cd "$(dirname "$0")"

V=${1:?usage: ./release.sh <version> <notes>}
NOTES=${2:?usage: ./release.sh <version> <notes>}
REPO=designxdevelop/AWDLControlPlus
APP=AWDLControlPlus
ID=com.designxdevelop.AWDLControl   # also the keychain account that holds the update-signing key
TEAM=2CKK5ZNTJG
OUT=build/release
die() { echo "error: $*" >&2; exit 1; }

[[ $V =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || die "the version must look like 1.2.3"
[ -z "$(git status --porcelain)" ] || die "commit your changes first"
git fetch -q origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || die "push to main first, so the release matches the public source"
LAST=$(gh release view -R "$REPO" --json tagName -q .tagName 2>/dev/null || echo v0)
[ "$LAST" != "v$V" ] && [ "$(printf '%s\n' "$LAST" "v$V" | sort -V | tail -1)" = "v$V" ] ||
  die "$V is not newer than $LAST, so installed apps would ignore it"

rm -rf "$OUT"; mkdir -p "$OUT/feed" "$OUT/check"
echo "==> Building $V"
# One number for both version fields: Sparkle compares CFBundleVersion, so it has to go up with every release.
xcodebuild archive -quiet -project AWDLControl.xcodeproj -scheme AWDLControl -configuration Release \
  -destination 'generic/platform=macOS' -archivePath "$OUT/$APP.xcarchive" \
  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY="Developer ID Application" \
  MARKETING_VERSION="$V" CURRENT_PROJECT_VERSION="$V"

echo "==> Sending to Apple for notarization"
plutil -create xml1 "$OUT/export.plist"
for kv in method=developer-id destination=upload teamID=$TEAM signingStyle=manual "signingCertificate=Developer ID Application"; do
  plutil -insert "${kv%%=*}" -string "${kv#*=}" "$OUT/export.plist"
done
xcodebuild -exportArchive -archivePath "$OUT/$APP.xcarchive" -exportOptionsPlist "$OUT/export.plist" \
  -exportPath "$OUT/upload" -allowProvisioningUpdates

echo "==> Waiting for Apple"
for try in $(seq 80); do   # up to 20 minutes; it usually takes one
  xcodebuild -exportNotarizedApp -archivePath "$OUT/$APP.xcarchive" -exportPath "$OUT/app" >"$OUT/notary.log" 2>&1 && break
  grep -q "is processing" "$OUT/notary.log" && [ "$try" -lt 80 ] || { cat "$OUT/notary.log" >&2; die "Apple did not approve the build"; }
  sleep 15
done
ditto -c -k --keepParent --norsrc "$OUT/app/$APP.app" "$OUT/feed/$APP.zip"

echo "==> Checking the zip people will download"
ditto -x -k "$OUT/feed/$APP.zip" "$OUT/check"
A="$OUT/check/$APP.app"
xcrun stapler validate -q "$A" || die "no notarization ticket attached"
codesign --verify --deep --strict "$A"
[[ $(spctl --assess --type execute -vv "$A" 2>&1) == *"source=Notarized Developer ID"* ]] || die "Gatekeeper would block this app"
# The root helper refuses any app that fails this, and the app would then silently do nothing.
codesign --verify -R="anchor apple generic and identifier \"$ID\" and certificate leaf[subject.OU] = \"$TEAM\"" "$A"

echo "==> Signing the update feed"
printf '%s\n' "$NOTES" > "$OUT/feed/$APP.md"
KEY=$(mktemp -d); trap 'rm -rf "$KEY"' EXIT
dep/Sparkle/bin/generate_keys --account "$ID" -x "$KEY/key" >/dev/null
dep/Sparkle/bin/generate_appcast --ed-key-file "$KEY/key" --embed-release-notes --link "https://github.com/$REPO" \
  --full-release-notes-url "https://github.com/$REPO/releases" \
  --download-url-prefix "https://github.com/$REPO/releases/download/v$V/" "$OUT/feed"
# Installed apps reject a feed that is missing any of these, which would cut them off from updates.
for need in "<sparkle:bundleIdentifier>$ID<" "<sparkle:version>$V<" 'sparkle:edSignature="' '<!-- sparkle-signatures:' "/v$V/$APP.zip\""; do
  grep -qF -- "$need" "$OUT/feed/appcast.xml" || die "the update feed is missing: $need"
done

gh release create "v$V" -R "$REPO" --draft --target "$(git rev-parse HEAD)" --title "$V" --notes "$NOTES" \
  "$OUT/feed/$APP.zip" "$OUT/feed/appcast.xml"
echo "Draft uploaded. Try $OUT/app/$APP.app, then publish it with: gh release edit v$V -R $REPO --draft=false"
