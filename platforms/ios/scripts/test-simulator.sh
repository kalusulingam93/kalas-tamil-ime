#!/bin/bash
# Installs the app on a simulated iPad (9th generation), turns the keyboard on
# and runs the typing tests.
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=$(xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS' and any('iPad-9th' in d['identifier'] for d in x['supportedDeviceTypes'])]
print(sorted(r,key=lambda x:[int(n) for n in x['version'].split('.')])[-1]['identifier'])")
echo "Runtime: $runtime"
udid=$(xcrun simctl create kalas-ipad com.apple.CoreSimulator.SimDeviceType.iPad-9th-generation "$runtime")
trap 'xcrun simctl delete $udid' EXIT
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO

xcodebuild build-for-testing -project KalasTamil.xcodeproj -scheme KalasTamil -destination "id=$udid" \
    -derivedDataPath build -quiet
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b > /dev/null
xcrun simctl install "$udid" "build/Build/Products/Debug-iphonesimulator/Kalas_Tamil (OT).app"
sleep 5
xcrun simctl spawn "$udid" defaults write .GlobalPreferences AppleKeyboards -array com.kalas.TamilTypewriter.keyboard en_US@sw=QWERTY\;hw=Automatic
xcrun simctl spawn "$udid" defaults write com.apple.keyboard.preferences DidShowContinuousPathIntroduction -bool true
xcrun simctl shutdown "$udid"
xcrun simctl boot "$udid"
xcrun simctl bootstatus "$udid" -b > /dev/null
rm -rf build/result.xcresult
xcodebuild test-without-building -project KalasTamil.xcodeproj -scheme KalasTamil -destination "id=$udid" \
    -derivedDataPath build -resultBundlePath build/result.xcresult
