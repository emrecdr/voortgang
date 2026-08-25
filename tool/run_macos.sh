#!/bin/sh
# Build, then genuinely restart the macOS app.
#
# `open` on an already-running app only brings it to the front, so without the
# kill you can spend hours testing a stale binary. That happened once; hence
# this script.
set -e
cd "$(dirname "$0")/.."
flutter build macos --debug
APP=build/macos/Build/Products/Debug/studygo_tracker.app
pkill -f "$APP" 2>/dev/null || true
sleep 1
open "$APP"
echo "relaunched: $(stat -f '%Sm' "$APP/Contents/MacOS/studygo_tracker")"
