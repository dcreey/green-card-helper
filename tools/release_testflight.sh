#!/bin/bash
# Archive, export and upload one TestFlight build (requires clean pushed main; set NO_UPLOAD=1 to skip upload).
#   ASC_KEY_ID=... ASC_ISSUER_ID=... tools/release_testflight.sh
set -euo pipefail
: "${ASC_KEY_ID:?set ASC_KEY_ID}"; : "${ASC_ISSUER_ID:?set ASC_ISSUER_ID}"
TEAM="${TEAM_ID:-C84MKW6B2K}"
cd "$(dirname "$0")/.."

[ -z "$(git status --porcelain)" ] || { echo "Uncommitted changes: commit first." >&2; exit 1; }
[ "$(git rev-parse --abbrev-ref HEAD)" = "main" ] || { echo "Not on main." >&2; exit 1; }
git fetch --quiet origin main
[ "$(git rev-parse HEAD)" = "$(git rev-parse origin/main)" ] || { echo "main isn't synced with origin/main: push first." >&2; exit 1; }

swift test --package-path GreenCardCore

OUT="$(mktemp -d)"
AUTH=(-authenticationKeyPath "$HOME/.appstoreconnect/private_keys/AuthKey_${ASC_KEY_ID}.p8" -authenticationKeyID "$ASC_KEY_ID" -authenticationKeyIssuerID "$ASC_ISSUER_ID")
xcodegen generate
xcodebuild archive -project GreenCardHelper.xcodeproj -scheme GreenCardHelper -configuration Release -destination 'generic/platform=iOS' -archivePath "$OUT/GreenCardHelper.xcarchive" -allowProvisioningUpdates "${AUTH[@]}"
# manageAppVersionAndBuildNumber=false keeps the uploaded build number matching project.yml.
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
if [ "${NO_UPLOAD:-}" = "1" ]; then echo "Exported to $OUT/ipa (not uploaded)"; exit 0; fi
xcrun altool --upload-app -f "$OUT/ipa/GreenCardHelper.ipa" -t ios --apiKey "$ASC_KEY_ID" --apiIssuer "$ASC_ISSUER_ID"
echo "Uploaded from $OUT"
