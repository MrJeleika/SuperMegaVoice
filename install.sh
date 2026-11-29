#!/bin/sh
set -eu
cd "$(dirname "$0")"

built="build/Super Mega Voice.app"
installed="/Applications/Super Mega Voice.app"
binary="$installed/Contents/MacOS/SuperMegaVoice"

SIGN_IDENTITY="${SIGN_IDENTITY:-Super Mega Voice Local Signing}" ./build.sh
codesign --verify --deep --strict "$built"

pkill -U "$(id -u)" -f "^$binary" || true
# open would only activate the old process if it were still exiting.
while pgrep -U "$(id -u)" -f "^$binary" > /dev/null; do sleep 0.2; done
# Moved aside first: a delete that fails halfway would leave a broken app in /Applications.
old="build/old.app"
rm -rf "$old"
if [ -e "$installed" ]; then mv "$installed" "$old"; fi
mv "$built" "$installed"
rm -rf "$old"
open "$installed"
