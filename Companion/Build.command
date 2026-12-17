#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app=WaveOS.app
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp Collection.html "$app/Contents/Resources/"
cp Info.plist "$app/Contents/"
swiftc -module-cache-path "${TMPDIR:-/tmp}/WaveOSSwiftCache" -target arm64-apple-macosx14.0 -O Watch.swift Wallpaper.swift Dashboard.swift -o "$app/Contents/MacOS/WaveOS"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" != --build-only ]]; then
  open "$app" || exec "$app/Contents/MacOS/WaveOS"
fi
