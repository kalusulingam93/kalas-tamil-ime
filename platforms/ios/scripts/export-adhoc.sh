#!/bin/bash
# Makes a signed .ipa for registered iPads and iPhones (Ad Hoc), valid for up to
# a year. Needs a paid Apple Developer Program account signed in to Xcode.
#   ./export-adhoc.sh TEAMID com.yourname.kalastamil
# Use an identifier of your own: one registered here cannot be used by another team.
set -euo pipefail
team=${1:?usage: export-adhoc.sh TEAMID bundle.identifier}
id=${2:?usage: export-adhoc.sh TEAMID bundle.identifier}
cd "$(dirname "$0")/.."
work=build/adhoc
rm -rf "$work"; mkdir -p "$work"
cat > "$work/options.plist" <<P
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>method</key><string>release-testing</string>
    <key>teamID</key><string>$team</string>
    <key>signingStyle</key><string>automatic</string>
</dict></plist>
P
xcodebuild archive -project KalasTamil.xcodeproj -scheme KalasTamil -destination generic/platform=iOS \
    -archivePath "$work/app.xcarchive" -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$team" KALAS_BUNDLE_ID="$id" -quiet
xcodebuild -exportArchive -archivePath "$work/app.xcarchive" -exportPath "$work/out" \
    -exportOptionsPlist "$work/options.plist" -allowProvisioningUpdates
echo "Send this file:"
ls "$PWD/$work/out/"*.ipa
