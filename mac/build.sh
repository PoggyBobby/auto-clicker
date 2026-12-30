#!/bin/zsh
# Builds dist/Auto-Clicker-Mac.dmg for Apple silicon and Intel Macs.
set -e
cd "${0:A:h}/.."
rm -rf build/mac && mkdir -p build/mac/dmg dist
APP="build/mac/dmg/Auto Clicker.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -target arm64-apple-macos13.0 mac/main.swift -o build/mac/arm64 & arm=$!
swiftc -O -target x86_64-apple-macos13.0 mac/main.swift -o build/mac/x86_64 & intel=$!
wait $arm; wait $intel
lipo -create build/mac/arm64 build/mac/x86_64 -output "$APP/Contents/MacOS/AutoClicker"
cp assets/icon.icns "$APP/Contents/Resources/icon.icns"
cp mac/Info.plist "$APP/Contents/Info.plist"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"
ln -s /Applications build/mac/dmg/Applications
hdiutil create -quiet -ov -volname "Auto Clicker" -srcfolder build/mac/dmg -format UDZO dist/Auto-Clicker-Mac.dmg
echo "Built dist/Auto-Clicker-Mac.dmg"
