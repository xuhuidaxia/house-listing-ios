#!/bin/bash
set -e

cd "$(dirname "$0")"

# 把 TEAMID 换成你的 Apple Developer Team ID，并在 Xcode 中登录对应账号。
# exportOptions.plist 里的 teamID 也需要同步替换。
TEAM_ID="${TEAM_ID:-TEAMID}"

EXTRA=""
if [ "$TEAM_ID" != "TEAMID" ]; then
  EXTRA="DEVELOPMENT_TEAM=$TEAM_ID"
fi

mkdir -p build
xcodebuild -project HouseApp.xcodeproj \
  -scheme HouseApp \
  -configuration Release \
  -sdk iphoneos \
  -archivePath build/HouseApp.xcarchive \
  $EXTRA \
  archive

xcodebuild -exportArchive \
  -archivePath build/HouseApp.xcarchive \
  -exportOptionsPlist exportOptions.plist \
  -exportPath build/ipa

echo "IPA 已输出到 build/ipa/"
