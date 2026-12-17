#!/bin/sh
set -eu
cd "$(dirname "$0")"
d=WaveSimulator.app/Contents
mkdir -p "$d/MacOS" "$d/Resources"
cp WaveOS.html "$d/Resources/"
cat > "$d/Info.plist" <<'PLIST'
<plist version="1.0"><dict><key>CFBundleName</key><string>WaveSimulator</string><key>CFBundleExecutable</key><string>WaveSimulator</string><key>CFBundleIdentifier</key><string>local.waveos.simulator02</string><key>CFBundlePackageType</key><string>APPL</string><key>CFBundleVersion</key><string>1</string></dict></plist>
PLIST
swiftc -module-cache-path ${TMPDIR:-/tmp}/waveos-modules Mac.swift -o "$d/MacOS/WaveSimulator"
codesign -s - -f WaveSimulator.app
codesign --verify --strict WaveSimulator.app
