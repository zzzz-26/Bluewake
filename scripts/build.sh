#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:---native}"
case "$mode" in
    --native) architectures=("$(uname -m)") ;;
    --universal) architectures=(arm64 x86_64) ;;
    *) echo 'Usage: scripts/build.sh [--native|--universal]' >&2; exit 2 ;;
esac
version="$(tr -d '\n' < VERSION)"
mkdir -p build/module-cache build/Bluewake.iconset
sources=(Sources/*.swift)
binaries=()
for architecture in "${architectures[@]}"; do
    binary="build/Bluewake-$architecture"
    xcrun swiftc -O -target "$architecture-apple-macosx13.0" \
        -module-cache-path "$PWD/build/module-cache" "${sources[@]}" -o "$binary"
    binaries+=("$binary")
done
xcrun lipo -create "${binaries[@]}" -output build/Bluewake
xcrun swift -module-cache-path "$PWD/build/module-cache" scripts/MakeIcon.swift build/Bluewake.iconset
iconutil -c icns build/Bluewake.iconset -o build/Bluewake.icns
app="$PWD/build/Bluewake.app"
helper="$app/Contents/Helpers/Bluewake Audio.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$helper/Contents/MacOS"
cp build/Bluewake "$app/Contents/MacOS/Bluewake"
cp build/Bluewake "$helper/Contents/MacOS/BluewakeAudio"
cp Resources/Info.plist "$app/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $version" "$app/Contents/Info.plist"
cp "$app/Contents/Info.plist" "$helper/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleIdentifier dev.bluewake.Bluewake.Audio' "$helper/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleExecutable BluewakeAudio' "$helper/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Set :CFBundleName Bluewake Audio' "$helper/Contents/Info.plist"
/usr/libexec/PlistBuddy -c 'Delete :CFBundleIconFile' "$helper/Contents/Info.plist"
cp build/Bluewake.icns "$app/Contents/Resources/Bluewake.icns"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
identity="${BLUEWAKE_SIGN_IDENTITY:--}"
sign_options=(--force --sign "$identity")
if [[ "$identity" != '-' ]]; then sign_options+=(--options runtime --timestamp); fi
codesign "${sign_options[@]}" "$helper"
codesign "${sign_options[@]}" --entitlements Resources/Bluewake.entitlements "$app"
codesign --verify --deep --strict "$app"
echo "Built Bluewake $version ($mode): $app"
