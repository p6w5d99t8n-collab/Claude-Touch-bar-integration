#!/bin/sh
# Builds build/TouchPet.app. Only needs Apple's developer tools and downloads nothing.
set -e
cd "$(dirname "$0")/.."

# Put together and signed in a temporary folder: in folders synced by iCloud, macOS adds Finder info that codesign rejects.
T="$(mktemp -d -t touchpet)"
trap 'rm -rf "$T"' EXIT
APP="$T/TouchPet.app"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc -O -swift-version 5 -o "$APP/Contents/MacOS/TouchPet" Sources/*.swift -framework Cocoa
clang -O2 -Wall -Wextra -Werror -o "$APP/Contents/MacOS/touchpet-hook" Hook/touchpet-hook.c

cp -X Resources/Info.plist "$APP/Contents/"
cp -RX LICENSE LICENSES scripts/hooks.py scripts/uninstall.sh "$APP/Contents/Resources/"

codesign --force --sign - "$APP/Contents/MacOS/touchpet-hook"
codesign --force --sign - "$APP"
codesign --verify --strict "$APP"

mkdir -p build
rm -rf build/TouchPet.app
cp -RX "$APP" build/
echo "Built build/TouchPet.app"
