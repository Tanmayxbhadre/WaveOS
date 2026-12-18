#!/bin/zsh
set -eu
cd "$(dirname "$0")"
app=WaveOS.app
mkdir -p "$app/Contents/MacOS"
mkdir -p "$app/Contents/Resources"
cp Collection.html "$app/Contents/Resources/"
studio_build=$(mktemp -d "${TMPDIR:-/tmp}/wave-studio.XXXXXX")
trap 'rm -rf "$studio_build"' EXIT
swiftc -module-cache-path "${TMPDIR:-/tmp}/WaveOSSwiftCache" Wallpaper.swift StudioAssets.swift -o "$studio_build/assets"
"$studio_build/assets" "$app/Contents/Resources/WaveOS-Watch-Studio.html"
cp Info.plist "$app/Contents/"
swiftc -module-cache-path "${TMPDIR:-/tmp}/WaveOSSwiftCache" -target arm64-apple-macosx14.0 -O Watch.swift FaceUpload.swift StudioFace.swift Wallpaper.swift WatchStudio.swift Dashboard.swift -o "$app/Contents/MacOS/WaveOS"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ "${1:-}" != --build-only ]]; then
  open "$app" || exec "$app/Contents/MacOS/WaveOS"
fi
