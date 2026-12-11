#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product Spotlite
bin="$(swift build -c release --show-bin-path)"
app="$PWD/dist/Spotlite.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
install -m 755 "$bin/Spotlite" "$app/Contents/MacOS/Spotlite"
cp Support/Info.plist "$app/Contents/"
cp Sources/SpotliteCore/Resources/* "$app/Contents/Resources/"
swift scripts/icon.swift "$PWD/.build/AppIcon.iconset"
iconutil -c icns .build/AppIcon.iconset -o "$app/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$app"
