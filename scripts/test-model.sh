#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/Model
cp iOS/Resources/*.json .build/Model/
swiftc -module-cache-path .build/modules -enable-bare-slash-regex iOS/Shared/Dates.swift iOS/Calendar/{DateIcon,DayLandscape,CalendarWheelModel,Events,ICS,FestivalFeed,Notifications,Ticket}.swift Tests/main.swift -o .build/Model/ModelTests
TZ=Asia/Shanghai .build/Model/ModelTests
