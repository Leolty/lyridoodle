#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release
app="build/Lyridoodle.app"
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp App/Lyridoodle.icns "$app/Contents/Resources/"
cp App/Info.plist "$app/Contents/"
cp "$(swift build -c release --show-bin-path)/Lyridoodle" "$app/Contents/MacOS/"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
