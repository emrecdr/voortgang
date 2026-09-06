#!/bin/sh
# Build, then genuinely restart the macOS app, and say whether what is running
# is actually the code on disk.
#
# `open` on an already-running app only brings it to the front, so without the
# kill you can spend hours testing a stale binary. That happened once; hence
# this script.
set -e
cd "$(dirname "$0")/.."

# Noise that appears on every single run: the per-package "newer version
# available" list (informational — this project's constraints do not allow
# them, nothing is missing) and the Swift Package Manager notice for
# `flutter_inappwebview_macos`, which still builds through CocoaPods.
# Warnings printed unconditionally stop being read, which is what makes a real
# one easy to miss. Everything else passes through, and `set -e` with
# `set -o pipefail` unavailable in sh means the build's own failure is caught
# by the missing app below rather than by the pipe.
flutter build macos --debug 2>&1 \
  | grep -v -E '^ +[a-z_0-9]+ [0-9][^ ]* \([0-9][^)]*available\)$' \
  | grep -v -e 'have newer versions incompatible' \
            -e 'flutter pub outdated' \
            -e 'do not support Swift Package Manager' \
            -e 'flutter_inappwebview_macos' \
            -e 'contact the plugin maintainers'

APP=build/macos/Build/Products/Debug/voortgang.app
[ -d "$APP" ] || { echo "BUILD FAILED: $APP is not there"; exit 1; }

pkill -f "$APP" 2>/dev/null || true
sleep 1
open "$APP"

# Stat the Dart snapshot, not the Runner executable: in a debug build the
# executable is a launcher that never changes, so its mtime would report a
# fresh build as stale and vice versa.
KERNEL="$APP/Contents/Frameworks/App.framework/Versions/A/Resources/flutter_assets/kernel_blob.bin"

# The question is not "did it build just now" — an unchanged tree does not
# rebuild, and that is correct. It is "is the built code newer than the newest
# source file", which is the only form of the question that catches a stale
# binary without crying wolf on a no-op build.
# An absolute path, and no `|| true`. This shell has shimmed `find` and `grep`
# before now, and a staleness check that silently passes because the command
# errored is worse than no check — it reports "fresh" with confidence.
NEWEST=$(/usr/bin/find lib -name '*.dart' -newer "$KERNEL" -print -quit)
if [ -n "$NEWEST" ]; then
  # A note, not a failure. Flutter hashes content rather than trusting
  # timestamps, so a file whose mtime moved without its bytes changing — a
  # `touch`, a checkout, a format-on-save that changed nothing — correctly
  # skips the rebuild and lands here. Exiting non-zero on that would train the
  # reader to ignore the one case that matters.
  echo "note: $NEWEST is newer than the built snapshot."
  echo "      Flutter rebuilds on content, so this is usually a touched file"
  echo "      rather than a stale build. If you did edit it, build again."
else
  echo "running: code built $(stat -f '%Sm' "$KERNEL"), newer than every file in lib/"
fi
# Matched on $APP, not on a second spelling of the app's name.
#
# **This line said "process:" and nothing else for six days.** It grepped for
# `studygo_tracker`, which is what the binary was called until b8b12af renamed
# the project — and b8b12af is also the last commit that touched this file, so
# the rename edited the script and missed the name inside it. An empty value
# after a successful build reads as "nothing to report" rather than "the check
# found nothing", which is the failure this whole script exists to prevent,
# committed by the script itself.
#
# $APP is what `pkill` already matches on, so the two cannot drift apart again;
# a rename that broke this would break the kill first, loudly.
RUNNING=$(ps -eo lstart,comm | grep "[^ ]*${APP#build/}" | head -1)
if [ -n "$RUNNING" ]; then
  echo "process: $RUNNING"
else
  # Not a build failure — the app exists, it just is not up. Said plainly,
  # because the whole point of the line is that a silence must not pass for a
  # confirmation.
  echo "process: NOT RUNNING (open failed, or it exited immediately)"
fi
