#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next((d["udid"] for a in json.load(sys.stdin)["devices"].values() for d in a if d["name"]=="MIUICalendar QA"),""))')
if [[ -z "$device" ]]; then device=$(xcrun simctl create 'MIUICalendar QA' 'iPhone 17 Pro'); fi
xcrun simctl bootstatus "$device" -b
xcodebuild -project MIUICalendar.xcodeproj -scheme MIUICalendar -configuration Debug \
 -destination "platform=iOS Simulator,id=$device" -derivedDataPath .build/Simulator \
 -parallel-testing-enabled NO test "$@"
