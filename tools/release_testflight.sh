#!/bin/bash
# Archive, export and upload one TestFlight build.
#
#   ASC_KEY_ID=...  ASC_ISSUER_ID=...  tools/release_testflight.sh
#
# The API key file must be in ~/.appstoreconnect/private_keys/AuthKey_<ASC_KEY_ID>.p8 (altool finds it there; nothing here reads it).
# Raise CURRENT_PROJECT_VERSION in project.yml first and commit it: Apple rejects a repeated build number.
# Runs only from a clean working tree on main, with main pushed, so every uploaded build is a commit anyone can see. The unit tests run first.
set -euo pipefail
: "${ASC_KEY_ID:?set ASC_KEY_ID}"; : "${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
TEAM="${TEAM_ID:-C84MKW6B2K}"
cd "$(dirname "$0")/.."

if [ -n "$(git status --porcelain)" ]; then echo "The working tree has uncommitted changes: commit them first." >&2; exit 1; fi
if [ "$(git rev-parse --abbrev-ref HEAD)" != "main" ]; then echo "Not on main." >&2; exit 1; fi
git fetch --quiet origin main
if [ "$(git rev-parse HEAD)" != "$(git rev-parse origin/main)" ]; then echo "main isn't pushed (or is behind origin/main): push it first." >&2; exit 1; fi

swift test --package-path GreenCardCore

OUT="$(mktemp -d)"
# The API key also signs in for provisioning, so the bundle id and its profile are made without an Xcode account.
AUTH=(-authenticationKeyPath "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
xcodegen generate
xcodebuild archive -project GreenCardHelper.xcodeproj -scheme GreenCardHelper -configuration Release -destination 'generic/platform=iOS' -archivePath "$OUT/GreenCardHelper.xcarchive" -allowProvisioningUpdates "${AUTH[@]}"
# manageAppVersionAndBuildNumber off: otherwise the export may raise the build number past project.yml's, so the upload wouldn't match the commit.
cat > "$OUT/Export.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string><key>destination</key><string>export</string>
<key>teamID</key><string>$TEAM</string><key>signingStyle</key><string>automatic</string>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$OUT/GreenCardHelper.xcarchive" -exportOptionsPlist "$OUT/Export.plist" -exportPath "$OUT/ipa" -allowProvisioningUpdates "${AUTH[@]}"
# Stop here with an exported build (to check signing) without uploading.
if [ "${NO_UPLOAD:-}" = "1" ]; then echo "Exported to $OUT/ipa (not uploaded)"; exit 0; fi
xcrun altool --upload-app -f "$OUT/ipa/GreenCardHelper.ipa" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
echo "Uploaded from $OUT"
