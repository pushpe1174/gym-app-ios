#!/bin/zsh
# TEST ONLY — builds the app, installs it on a simulator, and launches it with sample data.
# Delete this script and Shredz/Debug/DebugSampleData.swift when no longer needed.
#
# Usage: scripts/load-sample-data.sh [screen] [simulator name]
#   screen: home (default), day, workout, rest, settings, addWorkout, addExercise
set -euo pipefail

SCREEN="${1:-home}"
SIMULATOR="${2:-iPhone 18 Pro}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="/tmp/ShredzDD"

xcodebuild -project "$ROOT/Shredz.xcodeproj" -scheme Shredz -configuration Debug \
    -destination "platform=iOS Simulator,name=$SIMULATOR" -derivedDataPath "$DERIVED" build -quiet

APP="$DERIVED/Build/Products/Debug-iphonesimulator/Shredz.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")

xcrun simctl boot "$SIMULATOR" 2>/dev/null || true
xcrun simctl install "$SIMULATOR" "$APP"
xcrun simctl launch --terminate-running-process "$SIMULATOR" "$BUNDLE_ID" -seedSampleData -openScreen "$SCREEN"
echo "Launched Shredz with sample data on $SIMULATOR ($SCREEN)."
