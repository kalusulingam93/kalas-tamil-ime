#!/bin/bash
# Runs the typing tests on a simulated iPad (9th generation). The tests turn the
# keyboard on in Settings themselves.
set -euo pipefail
cd "$(dirname "$0")/.."
runtime=$(xcrun simctl list runtimes -j | python3 -c "
import json,sys
r=[x for x in json.load(sys.stdin)['runtimes'] if x['isAvailable'] and x['platform']=='iOS' and any('iPad-9th' in d['identifier'] for d in x['supportedDeviceTypes'])]
print(sorted(r,key=lambda x:[int(n) for n in x['version'].split('.')])[-1]['identifier'])")
echo "Runtime: $runtime"
udid=$(xcrun simctl create kalas-ipad com.apple.CoreSimulator.SimDeviceType.iPad-9th-generation "$runtime")
trap 'xcrun simctl spawn $udid log show --last 5m --style compact --predicate "eventMessage CONTAINS \"kalaskey\"" | tail -60; xcrun simctl delete $udid' EXIT
defaults write com.apple.iphonesimulator ConnectHardwareKeyboard -bool NO

xcodebuild build-for-testing -project KalasTamil.xcodeproj -scheme KalasTamil -destination "id=$udid" \
    -derivedDataPath build -quiet
rm -rf build/result.xcresult
xcodebuild test-without-building -project KalasTamil.xcodeproj -scheme KalasTamil -destination "id=$udid" \
    -derivedDataPath build -resultBundlePath build/result.xcresult
