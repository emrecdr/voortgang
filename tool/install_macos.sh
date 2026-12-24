#!/bin/sh
# Build the release app from this checkout and install it, checking the
# signature before and after the copy.
#
#   tool/install_macos.sh                # into /Applications
#   tool/install_macos.sh ~/some/folder  # somewhere else
#
# The history is not touched: it lives in the app's own container. The copy
# this replaces goes to the Trash.
set -e
cd "$(dirname "$0")/.."

FOLDER=${1:-/Applications}
INSTALLED="$FOLDER/voortgang.app"
INCOMING="$FOLDER/.voortgang-incoming.app"
BUILT=build/macos/Build/Products/Release/voortgang.app
[ -d "$FOLDER" ] || { echo "There is no folder $FOLDER."; exit 1; }

COMMIT=$(git rev-parse --short HEAD)
[ -z "$(git status --porcelain)" ] || COMMIT="$COMMIT, with uncommitted changes"

# A second release build over the first replaces the framework inside and keeps
# the signature outside, and still reports success. macOS then refuses the app.
rm -rf "$BUILT"
flutter build macos --release \
  --build-number="$(git rev-list --count HEAD)" \
  --dart-define=BUILT_FROM="$COMMIT"
codesign --verify --deep --strict "$BUILT"

rm -rf "$INCOMING"
ditto "$BUILT" "$INCOMING"
codesign --verify --deep --strict "$INCOMING" \
  || { rm -rf "$INCOMING"; echo "The copy is damaged. Nothing was replaced."; exit 1; }

# Asked to quit rather than killed: it closes its store on the way out.
running() { pgrep -f "^$INSTALLED/Contents/MacOS/" > /dev/null; }
if running; then
  echo "Voortgang is open. Asking it to quit."
  osascript -e "tell application \"$INSTALLED\" to quit" > /dev/null 2>&1 || true
  WAITED=0
  while running; do
    if [ "$WAITED" -ge 60 ]; then
      rm -rf "$INCOMING"
      echo "It is still open. Quit Voortgang and run this again. Nothing was replaced."
      exit 1
    fi
    sleep 1
    WAITED=$((WAITED + 1))
  done
fi

if [ -d "$INSTALLED" ]; then
  mv "$INSTALLED" "$HOME/.Trash/voortgang replaced $(date '+%Y-%m-%d %H.%M.%S').app"
fi
mv "$INCOMING" "$INSTALLED"
codesign --verify --deep --strict "$INSTALLED"

echo "Installed $INSTALLED, built from $COMMIT."
echo "Diagnostics shows the same."
