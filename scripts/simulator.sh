#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build
device="${1:-}"
if [[ -z "$device" ]]; then
 device=$(xcrun simctl list devices available -j | python3 -c 'import json,sys;print(next((d["udid"] for a in json.load(sys.stdin)["devices"].values() for d in a if d["name"]=="MIUICalendar QA"),""))')
 if [[ -z "$device" ]]; then device=$(xcrun simctl create 'MIUICalendar QA' 'iPhone 17 Pro'); fi
fi
xcrun simctl boot "$device" 2>/dev/null || xcrun simctl bootstatus "$device" -b
xcodebuild -quiet -project MIUICalendar.xcodeproj -scheme MIUICalendar -configuration Debug -destination "platform=iOS Simulator,id=$device" -derivedDataPath .build/Simulator build
xcrun simctl bootstatus "$device" -b
xcrun simctl install "$device" .build/Simulator/Build/Products/Debug-iphonesimulator/MIUICalendar.app
xcrun simctl launch --terminate-running-process "$device" com.jmmyhua.MIUICalendar -AppleLanguages '(zh-Hans)' -AppleLocale zh_CN
if [[ "${HEADLESS:-0}" != 1 ]]; then open -a Simulator --args -CurrentDeviceUDID "$device"; fi
