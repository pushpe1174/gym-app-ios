#!/bin/zsh
# TEST ONLY — builds the app, installs it on a simulator, and launches it with sample data.
# Delete this script and GymTracker/Debug/DebugSampleData.swift when no longer needed.
#
# Usage: scripts/load-sample-data.sh [screen] [simulator name]
#   screen: home (default), day, workout, rest, settings, addWorkout, addExercise
set -euo pipefail

SCREEN="${1:-home}"
SIMULATOR="${2:-iPhone 18 Pro}"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DERIVED="/tmp/GymTrackerDD"

xcodebuild -project "$ROOT/GymTracker.xcodeproj" -scheme GymTracker -configuration Debug \
    -destination "platform=iOS Simulator,name=$SIMULATOR" -derivedDataPath "$DERIVED" build -quiet

APP="$DERIVED/Build/Products/Debug-iphonesimulator/GymTracker.app"
BUNDLE_ID=$(/usr/libexec/PlistBuddy -c "Print CFBundleIdentifier" "$APP/Info.plist")

xcrun simctl boot "$SIMULATOR" 2>/dev/null || true
xcrun simctl install "$SIMULATOR" "$APP"
xcrun simctl launch --terminate-running-process "$SIMULATOR" "$BUNDLE_ID" -seedSampleData -openScreen "$SCREEN"
echo "Launched GymTracker with sample data on $SIMULATOR ($SCREEN)."
