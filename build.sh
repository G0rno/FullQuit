#!/bin/zsh
# Builds FullQuit.app in this folder.
set -euo pipefail
cd "$(dirname "$0")"

swift build -c release

APP="FullQuit.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/FullQuit "$APP/Contents/MacOS/FullQuit"
cp Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"

echo "Built $PWD/$APP"
