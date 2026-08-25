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
# Stat the Dart snapshot, not the Runner executable: in a debug build the
# executable is a launcher that never changes, so its mtime would report a
# fresh build as stale and vice versa.
KERNEL="$APP/Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets/kernel_blob.bin"
echo "dart code built: $(stat -f '%Sm' "$KERNEL")"
echo "process started: $(ps -eo lstart,comm | grep '[s]tudygo_tracker' | head -1)"
