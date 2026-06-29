#!/usr/bin/env bash
# One-command TestFlight: bump build → archive → export → upload.
#
# Usage:   scripts/testflight.sh
#
# Upload happens automatically IF an App Store Connect API key is configured:
#   1. Save the key file:  ~/.appstoreconnect/private_keys/AuthKey_<KeyID>.p8
#   2. export ASC_KEY_ID=<KeyID> ASC_ISSUER_ID=<IssuerID>
# Without those env vars it stops after producing the .ipa and tells you to
# upload via Transporter.app.
#
# Notes (see memory: huihui-testflight-recipe):
#   - Signing team is 973F578TP6 (set in ExportOptions.plist).
#   - Version lives in HuiHuiManao/Info.plist (pbxproj version settings are ignored).
#   - This bumps CFBundleVersion every run; commit the bump when you're happy.
set -euo pipefail
cd "$(dirname "$0")/.."

WORKSPACE="HuiHuiManao.xcworkspace"
SCHEME="HuiHuiManao"
PLIST="HuiHuiManao/Info.plist"
ARCHIVE="build/HuiHuiManao.xcarchive"
OUTPUT="build/output"
IPA="$OUTPUT/HuiHuiManao.ipa"

# 1. Bump build number (CFBundleVersion) — App Store needs a unique one per upload.
current=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$PLIST")
next=$(( current + 1 ))
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $next" "$PLIST"
version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$PLIST")
echo "▸ Building ${version} (${next})  [was build ${current}]"

# 2. Archive (dev-signed; distribution re-signing happens at export — do NOT force Apple Distribution here).
echo "▸ Archiving…"
rm -rf "$ARCHIVE"
xcodebuild archive \
  -workspace "$WORKSPACE" -scheme "$SCHEME" -configuration Release \
  -archivePath "$ARCHIVE" -destination 'generic/platform=iOS' \
  -allowProvisioningUpdates -quiet

# 3. Export App Store .ipa.
echo "▸ Exporting…"
rm -rf "$OUTPUT"
xcodebuild -exportArchive \
  -archivePath "$ARCHIVE" -exportOptionsPlist ExportOptions.plist \
  -exportPath "$OUTPUT" -allowProvisioningUpdates -quiet
echo "▸ IPA: $IPA"

# 4. Upload if an API key is configured; otherwise hand off to Transporter.
if [[ -n "${ASC_KEY_ID:-}" && -n "${ASC_ISSUER_ID:-}" ]]; then
  echo "▸ Uploading to App Store Connect via API key…"
  xcrun altool --upload-app -t ios -f "$IPA" \
    --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID" --output-format json
  echo "✓ Uploaded ${version} (${next}) — check App Store Connect → TestFlight (processing takes a few min)."
else
  echo "⚠ ASC_KEY_ID / ASC_ISSUER_ID not set — skipping upload."
  echo "  → Upload manually: open Transporter.app and drag in $IPA"
  echo "  → Or configure the API key (see header) for automatic uploads."
fi
